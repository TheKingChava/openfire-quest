#!/usr/bin/env python3
"""Install the pinned OpenXR Vendors addon for Quest exports."""

import hashlib
import shutil
import tempfile
import urllib.request
import zipfile
from pathlib import Path

VERSION = "5.2.1-stable"
SHA256 = "feeac18cae3274b007607ddd032bdf4aaf3f1f60cba13619b7d7e02019dee2f8"
URL = (
    "https://github.com/GodotVR/godot_openxr_vendors/releases/download/"
    f"{VERSION}/godotopenxrvendorsaddon.zip"
)
PREFIX = "asset/addons/godotopenxrvendors/"
ADDONS = Path(__file__).resolve().parent.parent / "addons"
DESTINATION = ADDONS / "godotopenxrvendors"


def main():
    if DESTINATION.exists():
        raise SystemExit(f"{DESTINATION} already exists; move it before installing.")
    ADDONS.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="openxr-vendors-", dir=ADDONS) as temp:
        temp = Path(temp)
        archive = temp / "addon.zip"
        urllib.request.urlretrieve(URL, archive)
        with archive.open("rb") as downloaded:
            digest = hashlib.file_digest(downloaded, "sha256").hexdigest()
        if digest != SHA256:
            raise SystemExit(f"OpenXR Vendors checksum mismatch: {digest}")
        with zipfile.ZipFile(archive) as source:
            for entry in source.infolist():
                if not entry.filename.startswith(PREFIX):
                    continue
                relative = Path(entry.filename.removeprefix(PREFIX))
                if relative.is_absolute() or ".." in relative.parts:
                    raise SystemExit(f"Invalid archive path: {entry.filename}")
                target = temp / "addon" / relative
                if entry.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with source.open(entry) as src, target.open("wb") as dst:
                        shutil.copyfileobj(src, dst)
        (temp / "addon").rename(DESTINATION)
    print(f"Installed OpenXR Vendors {VERSION} in {DESTINATION}")


if __name__ == "__main__":
    main()
