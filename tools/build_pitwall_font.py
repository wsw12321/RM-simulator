#!/usr/bin/env python3
"""Build or audit the bundled Chinese fallback. Requires fonttools."""
from __future__ import annotations

import argparse
import io
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot"
OUTPUT = GODOT / "visual/type/pitwall-han.otf"
RESOURCE_SUFFIXES = {".gd", ".tscn", ".tres", ".po"}
DEVELOPMENT_SCRIPTS = {
    "http_bridge_probe.gd",
    "qa_smoke.gd",
    "rm_sim_bridge_probe.gd",
    "scripts/smoke.gd",
}
FAMILY = "Noto Sans CJK SC"


def coverage_sources() -> dict[int, Path]:
    """Keep localized copy in GDScript, scenes, resources and gettext in scope."""
    sources: dict[int, Path] = {}
    for path in sorted(GODOT.rglob("*")):
        relative = path.relative_to(GODOT)
        if (
            path.suffix not in RESOURCE_SUFFIXES
            or any(part.startswith(".") for part in relative.parts)
            or relative.parts[0] == "tests"
            or relative.as_posix() in DEVELOPMENT_SCRIPTS
        ):
            continue
        for line in path.read_text("utf-8").splitlines():
            if line.lstrip().startswith(("#", ";")):
                continue
            # Retain every printed non-ASCII sign used in the shipped UI, as
            # well as Han glyphs. The primary UI font supplies ordinary ASCII.
            for glyph in line:
                if ord(glyph) > 127 and glyph.isprintable():
                    sources.setdefault(ord(glyph), relative)
    return sources


def missing_coverage(sources: dict[int, Path], font: TTFont) -> list[str]:
    cmap = font.getBestCmap()
    return [
        f"U+{code:04X} {chr(code)} ({path.as_posix()})"
        for code, path in sorted(sources.items())
        if code not in cmap
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("noto_ttc", type=Path, nargs="?")
    parser.add_argument("--check", action="store_true", help="Check the bundled OTF without the larger source TTC.")
    args = parser.parse_args()
    if args.check == (args.noto_ttc is not None):
        parser.error("Pass a source TTC to build or --check to audit.")
    sources = coverage_sources()
    if not sources:
        parser.error("No UI characters found to subset.")
    if args.check:
        with TTFont(OUTPUT) as font:
            missing = missing_coverage(sources, font)
    else:
        with TTFont(args.noto_ttc, fontNumber=2, recalcTimestamp=False) as font:
            if font["name"].getDebugName(1) != FAMILY or font["name"].getDebugName(2) != "Regular":
                parser.error(f"Face 2 must be {FAMILY} Regular.")
            missing = missing_coverage(sources, font)
            if not missing:
                options = subset.Options()
                options.hinting = False
                options.layout_features = []
                options.name_IDs += [13, 14]  # Keep the embedded OFL statement and URL.
                worker = subset.Subsetter(options=options)
                worker.populate(unicodes=sorted(sources))
                worker.subset(font)
                # Rename the modified font and retain the original copyright.
                names = {1: "Pitwall Han", 2: "Regular", 3: "PitwallHan-Regular", 4: "Pitwall Han Regular", 6: "PitwallHan-Regular"}
                for record in font["name"].names:
                    if record.nameID in names:
                        record.string = names[record.nameID].encode(record.getEncoding())
                cff = font["CFF "].cff
                cff.fontNames[0] = names[6]
                cff.topDictIndex[0].FullName = names[4]
                cff.topDictIndex[0].FamilyName = names[1]
                # Validate the in-memory result before replacing the checked-in file.
                with io.BytesIO() as buffer:
                    font.save(buffer)
                    buffer.seek(0)
                    with TTFont(buffer) as candidate:
                        missing = missing_coverage(sources, candidate)
                    if not missing:
                        OUTPUT.write_bytes(buffer.getvalue())
    if missing:
        parser.exit(1, "Missing font coverage:\n" + "\n".join(missing) + "\n")
    print(f"PITWALL_FONT_OK codepoints={len(sources)} bytes={OUTPUT.stat().st_size:,}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
