#!/usr/bin/env python3
"""Install the pinned public webrtc-native GDExtension, including Android arm64."""

import hashlib
import shutil
import tempfile
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

VERSION = "1.2.2-stable"
SHA256 = "98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5"
URL = (
    "https://github.com/godotengine/webrtc-native/releases/download/"
    f"{VERSION}/godot-extension-webrtc_native.zip"
)
PREFIX = "addons/webrtc_native/"
ADDONS = Path(__file__).resolve().parent.parent / "addons"
DESTINATION = ADDONS / "webrtc_native"


def main():
    if DESTINATION.exists():
        raise SystemExit(f"{DESTINATION} already exists; move it before installing.")
    ADDONS.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="webrtc-native-", dir=ADDONS) as work:
        work = Path(work)
        archive = work / "addon.zip"
        urllib.request.urlretrieve(URL, archive)
        with archive.open("rb") as downloaded:
            digest = hashlib.file_digest(downloaded, "sha256").hexdigest()
        if digest != SHA256:
            raise SystemExit(f"webrtc-native checksum mismatch: {digest}")
        with zipfile.ZipFile(archive) as source:
            for entry in source.infolist():
                if not entry.filename.startswith(PREFIX):
                    continue
                relative = PurePosixPath(entry.filename[len(PREFIX):])
                if relative.is_absolute() or ".." in relative.parts:
                    raise SystemExit(f"Invalid archive path: {entry.filename}")
                target = work / "addon" / relative
                if entry.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with source.open(entry) as src, target.open("wb") as dst:
                        shutil.copyfileobj(src, dst)
        for required in ("webrtc_native.gdextension",
                         "lib/libwebrtc_native.android.template_debug.arm64.so",
                         "lib/libwebrtc_native.android.template_release.arm64.so"):
            if not (work / "addon" / required).is_file():
                raise SystemExit(f"webrtc-native archive is missing {required}")
        (work / "addon").rename(DESTINATION)
    print(f"Installed webrtc-native {VERSION} in {DESTINATION}")


if __name__ == "__main__":
    main()
