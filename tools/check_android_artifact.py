#!/usr/bin/env python3
"""Guard the *exported* offline ARM64 game, not just its export preset."""
import argparse
from pathlib import Path
import re
import zipfile
from xml.etree import ElementTree as ET

from check_android_launcher import verify as verify_launcher

ANDROID = "{http://schemas.android.com/apk/res/android}"
PACKAGE = "com.wsw12321.rmsimulator"
# Intentional product policy: adding even a non-dangerous permission requires
# a reviewed list update explaining which offline feature now needs it.
EXPECTED_USES_PERMISSIONS = frozenset()
EXPECTED_ABI = "arm64-v8a"

def verify(apk, manifest, signature_report):
    if manifest.get("package") != PACKAGE:
        raise ValueError("unexpected Android package id")
    verify_launcher(manifest)
    permissions = {e.get(ANDROID + "name", "<unnamed>") for e in manifest if e.tag.startswith("uses-permission")}
    if permissions != EXPECTED_USES_PERMISSIONS:
        raise ValueError(f"requested permissions changed: {sorted(permissions)}; expected {sorted(EXPECTED_USES_PERMISSIONS)}")
    # Verify output is from apksigner verify --verbose (the tool must exit
    # successfully first). We do not pin a personal or machine-specific cert.
    if not re.search(r"(?m)^Verified using v[23] scheme [^\n]*: true\s*$", signature_report):
        raise ValueError("no verified v2 or v3 APK signature")
    with zipfile.ZipFile(apk) as z:
        if z.testzip() is not None:
            raise ValueError("APK member failed CRC")
        libs = [n for n in z.namelist() if n.startswith("lib/") and n.endswith(".so")]
        if len(libs) != len(set(libs)):
            raise ValueError("duplicate native library entry")
        for path in libs:
            parts = path.split("/")
            if len(parts) != 3 or parts[1] != EXPECTED_ABI:
                raise ValueError(f"unexpected native library ABI/path: {path}")
            with z.open(path) as stream:
                header = stream.read(20)
            if (len(header) < 20 or header[:6] != b"\x7fELF\x02\x01" or
                    int.from_bytes(header[16:18], "little") != 3 or int.from_bytes(header[18:20], "little") != 183):
                raise ValueError(f"{path} is not an AArch64 ELF64 little-endian shared object")
        if f"lib/{EXPECTED_ABI}/libgodot_android.so" not in libs:
            raise ValueError("native Godot runtime missing")
        for required in ["assets/project.binary", "assets/visual/type/OFL.txt"]:
            if required not in z.namelist() or z.getinfo(required).file_size == 0:
                raise ValueError("embedded game asset missing: " + required)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("manifest", type=Path, help="apkanalyzer manifest print APK")
    parser.add_argument("signature", type=Path, help="apksigner verify --verbose APK (exit 0)")
    args = parser.parse_args()
    verify(args.apk, ET.parse(args.manifest).getroot(), args.signature.read_text("utf-8"))
    print("ANDROID_GAME_ARTIFACT_OK abi=arm64-v8a permissions=none signature=v2-or-newer")

if __name__ == "__main__":
    main()
