param(
    [Parameter(Mandatory = $true)] [string] $Apk,
    [Parameter(Mandatory = $true)] [string] $PreviousApk,
    [Parameter(Mandatory = $true)] [string] $Zip,
    [Parameter(Mandatory = $true)] [string] $Tag,
    [string] $Aapt = "aapt",
    [string] $Apksigner = "apksigner",
    [string] $PublishedJson = "",
    [switch] $AllowDraft
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Read-Package([string] $Path) {
    $badging = & $Aapt dump badging $Path
    if ($LASTEXITCODE -ne 0) { throw "Cannot read the Android manifest: $Path" }
    $match = [regex]::Match(($badging -join "`n"), "package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'")
    if (-not $match.Success) { throw "Missing Android package version: $Path" }
    return @{ Name = $match.Groups[1].Value; Code = [int] $match.Groups[2].Value; Version = $match.Groups[3].Value }
}

function Read-Certificate([string] $Path) {
    $result = & $Apksigner verify --print-certs $Path
    if ($LASTEXITCODE -ne 0) { throw "Invalid APK signature: $Path" }
    $match = [regex]::Match(($result -join "`n"), 'Signer #1 certificate SHA-256 digest: ([a-fA-F0-9]{64})')
    if (-not $match.Success) { throw "Missing APK signing certificate: $Path" }
    return $match.Groups[1].Value.ToLowerInvariant()
}

function Entry-Hash($Entry) {
    $stream = $Entry.Open()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace("-", "").ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}

$Apk = (Resolve-Path -LiteralPath $Apk).Path
$PreviousApk = (Resolve-Path -LiteralPath $PreviousApk).Path
$Zip = (Resolve-Path -LiteralPath $Zip).Path
if ([IO.Path]::GetFileName($Apk) -cne "OpenFire-Quest-MR.apk" -or
    [IO.Path]::GetFileName($Zip) -cne "OpenFire-Quest-APK.zip") {
    throw "Release asset names must match the headset updater."
}

$archive = [IO.Compression.ZipFile]::OpenRead($Apk)
try {
    $entry = $archive.GetEntry("assets/quest_version.json")
    if ($null -eq $entry) { throw "The APK has no exported Quest version; do not publish it." }
    $reader = New-Object IO.StreamReader($entry.Open())
    try { $metadata = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
} finally { $archive.Dispose() }

$package = Read-Package $Apk
$previous = Read-Package $PreviousApk
$presets = [IO.File]::ReadAllText((Join-Path (Split-Path -Parent $PSScriptRoot) "export_presets.cfg"))
$quest = @([regex]::Matches($presets, '(?ms)^\[(preset\.\d+)\]\r?\n(.*?)(?=^\[|\z)') |
    Where-Object { $_.Groups[2].Value -match '(?m)^name="Meta Quest"\r?$' })
if ($quest.Count -ne 1) { throw "Exactly one Meta Quest export preset is required." }
$section = [regex]::Escape($quest[0].Groups[1].Value + ".options")
$options = [regex]::Match($presets, "(?ms)^\[$section\]\r?\n(.*?)(?=^\[|\z)").Groups[1].Value
$version = [regex]::Match($options, '(?m)^version/name="([^"]+)"\r?$').Groups[1].Value
$code = [regex]::Match($options, '(?m)^version/code=(\d+)\r?$').Groups[1].Value
if ($package.Name -cne "io.github.returnfire.openfire" -or $package.Name -cne $previous.Name) {
    throw "The update changes the existing Android package."
}
if ($metadata.version -notmatch '^\d+\.\d+\.\d+$' -or
    $metadata.version -cne $package.Version -or $metadata.code -ne $package.Code -or
    $metadata.version -cne $version -or $metadata.code -ne [int]$code -or
    $Tag -cne ("quest-v" + $metadata.version)) {
    throw "Android, in-game/updater version metadata and release tag do not agree."
}
if ($package.Code -ne ($previous.Code + 1) -or [version]$package.Version -le [version]$previous.Version) {
    throw "The correction must be newer than the previous release, with the next Android versionCode."
}
if ((Read-Certificate $Apk) -cne (Read-Certificate $PreviousApk)) {
    throw "The APK signing key changed; it cannot update the existing installation."
}

$apkHash = (Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant()
$zipHash = (Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash.ToLowerInvariant()
$archive = [IO.Compression.ZipFile]::OpenRead($Zip)
try {
    if ($archive.Entries.Count -ne 1 -or $archive.Entries[0].FullName -cne "OpenFire-Quest-MR.apk" -or
        (Entry-Hash $archive.Entries[0]) -cne $apkHash) {
        throw "The ZIP must contain only the exact verified release APK."
    }
} finally { $archive.Dispose() }

if ($PublishedJson -ne "") {
    $release = Get-Content -LiteralPath $PublishedJson -Raw | ConvertFrom-Json
    if ($release.tag_name -cne $Tag -or ($release.draft -and -not $AllowDraft) -or $release.prerelease) {
        throw "The published release tag/status does not match the verified APK."
    }
    foreach ($asset in @(
        @{ Name = "OpenFire-Quest-MR.apk"; Path = $Apk; Hash = $apkHash },
        @{ Name = "OpenFire-Quest-APK.zip"; Path = $Zip; Hash = $zipHash }
    )) {
        $found = @($release.assets | Where-Object { $_.name -ceq $asset.Name })
        if ($found.Count -ne 1 -or $found[0].size -ne (Get-Item -LiteralPath $asset.Path).Length -or
            $found[0].digest -cne ("sha256:" + $asset.Hash)) {
            throw "The published asset differs from the verified build: $($asset.Name)"
        }
    }
}

Write-Output "Verified $Tag : Android and Quest UI/updater $($package.Version)/code$($package.Code), same package/signature, exact ZIP."
Write-Output "APK SHA256 $apkHash"
Write-Output "ZIP SHA256 $zipHash"
