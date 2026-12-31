param(
    [Parameter(Mandatory = $true)]
    [string] $Game,
    [string] $Godot = "godot",
    [string] $Adb = "adb",
    [int] $AdbServerPort = 5037,
    [string] $DataDir = (Join-Path $env:LOCALAPPDATA "OpenFire\QuestImport")
)

$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$package = "io.github.returnfire.openfire"
$adbExecutable = (Get-Command $Adb -ErrorAction Stop).Source

if (-not (Test-Path -LiteralPath $Game)) {
    throw "Cannot find the PC game copy: $Game"
}
$adbPrefix = @("-P", "$AdbServerPort")
$devices = & $Adb @adbPrefix devices
if ($LASTEXITCODE -ne 0) { throw "Connect and authorize one Quest with Android developer mode enabled." }
$connected = @($devices | Select-String "^\S+\s+device$" | ForEach-Object { ($_ -split "\s+")[0] })
if ($connected.Count -ne 1) { throw "Connect exactly one authorized Quest for this transfer." }
$serial = $connected[0]
$adbPrefix += @("-s", $serial)
$installed = & $Adb @adbPrefix shell pm path $package
if ($LASTEXITCODE -ne 0 -or -not ($installed -match "^package:")) {
    throw "Install the Open Fire Quest APK first."
}
& $Adb @adbPrefix shell run-as $package test -e files/original
if ($LASTEXITCODE -eq 0) {
    throw "The Quest already has a private original data folder. Move or remove it before transferring another copy."
}
if ($LASTEXITCODE -ne 1) { throw "Could not check the Quest app's private storage. Is this a debuggable APK?" }

New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$DataDir = (Resolve-Path -LiteralPath $DataDir).Path
$Game = (Resolve-Path -LiteralPath $Game).Path
& $Godot --headless --path $project -- --prepare "--game=$Game" "--data=$DataDir"
if ($LASTEXITCODE -ne 0) { throw "The PC game import failed; nothing was transferred to the Quest." }
$source = Join-Path $DataDir "original"
if (-not (Test-Path -LiteralPath (Join-Path $source "original.json"))) {
    throw "The PC import did not produce its manifest."
}
New-Item -ItemType File -Path (Join-Path $source ".ready") -Force | Out-Null

& $Adb @adbPrefix shell am force-stop $package
if ($LASTEXITCODE -ne 0) { throw "Could not stop Open Fire on the Quest." }
$staging = "files/original.importing"
$archive = Join-Path $env:TEMP ("openfire-quest-import-" + [Guid]::NewGuid().ToString("N") + ".tar")
try {
    & $Adb @adbPrefix shell run-as $package rm -rf $staging
    if ($LASTEXITCODE -ne 0) { throw "Could not clear the incomplete private import folder." }
    & $Adb @adbPrefix shell run-as $package mkdir $staging
    if ($LASTEXITCODE -ne 0) { throw "Could not create the private import folder; existing game files were not changed." }

    $max_batch_bytes = 8MB
    $max_batch_files = 100
    $batch = New-Object 'System.Collections.Generic.List[string]'
    $batches = New-Object 'System.Collections.Generic.List[object]'
    $batchBytes = [long] 0
    $files = @(Get-ChildItem -LiteralPath $source -Recurse -File | Where-Object { $_.Name -ne ".ready" } | ForEach-Object {
        [PSCustomObject] @{
            Path = $_.FullName.Substring($source.Length + 1).Replace('\', '/')
            Length = $_.Length
        }
    })
    $batchNumber = 0
    $transferredFileCount = 0
    foreach ($file in $files) {
        if ($batch.Count -gt 0 -and ($batch.Count -ge $max_batch_files -or $batchBytes + $file.Length -gt $max_batch_bytes)) {
            $batches.Add($batch.ToArray())
            $batch.Clear()
            $batchBytes = 0
        }
        $batch.Add($file.Path)
        $batchBytes += $file.Length
    }
    if ($batch.Count -gt 0) {
        $batches.Add($batch.ToArray())
    }
    $batches.Add([string[]] @(".ready"))
    foreach ($batchPaths in $batches) {
        $isCompletionMarker = $batchPaths.Count -eq 1 -and $batchPaths[0] -eq ".ready"
        if ($isCompletionMarker) {
            Write-Host "Transferring completion marker..."
        }
        else {
            $batchNumber++
            Write-Host "Transferring data batch $batchNumber..."
            $transferredFileCount += $batchPaths.Count
        }
        & tar.exe -cf $archive -C $source @batchPaths
        if ($LASTEXITCODE -ne 0) { throw "Could not package Quest data batch $batchNumber." }

        # cmd redirects the archive itself: .NET's redirected stdin prepends a UTF-8 byte-order mark that breaks tar.
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = $env:ComSpec
        $startInfo.Arguments = "/d /s /c `"`"$adbExecutable`" -P $AdbServerPort -s $serial exec-in run-as $package tar -x -f - -C $staging < `"$archive`"`""
        $startInfo.UseShellExecute = $false
        $process = [System.Diagnostics.Process]::Start($startInfo)
        $null = $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "The Quest rejected a data-transfer batch." }

        $remoteFiles = @(& $Adb @adbPrefix shell run-as $package find $staging -type f)
        $remoteFileCount = $remoteFiles.Count
        $expectedFileCount = $transferredFileCount
        if ($isCompletionMarker) { $expectedFileCount++ }
        if ($LASTEXITCODE -ne 0 -or $remoteFileCount -ne $expectedFileCount) {
            throw "Quest data batch $batchNumber did not transfer all expected files: expected $expectedFileCount, found $remoteFileCount."
        }
    }

    & $Adb @adbPrefix shell run-as $package test -f "$staging/original.json"
    if ($LASTEXITCODE -ne 0) { throw "The transferred files are missing their import manifest." }
    & $Adb @adbPrefix shell run-as $package test -f "$staging/.ready"
    if ($LASTEXITCODE -ne 0) { throw "The transferred files are missing their completion marker." }
    $remoteFiles = @(& $Adb @adbPrefix shell run-as $package find $staging -type f)
    $remoteFileCount = $remoteFiles.Count
    if ($LASTEXITCODE -ne 0 -or $remoteFileCount -ne ($transferredFileCount + 1)) {
        throw "The Quest import file count does not match the prepared PC data."
    }
    & $Adb @adbPrefix shell run-as $package mv $staging files/original
    if ($LASTEXITCODE -ne 0) {
        throw "Could not activate the imported files; existing game files were not changed."
    }
}
finally {
    if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
}
Write-Host "Transfer complete. Start Open Fire on the Quest."
Write-Host "The PC files are in app-private storage; your source archive was not changed."
