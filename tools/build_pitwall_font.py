#!/usr/bin/env python3
"""Regenerate the small exported CJK fallback. Requires fonttools + Noto Sans CJK SC TTC."""
import argparse
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
FILES = ["godot/scripts/hud.gd", "godot/ui/zh_CN.po", "godot/training/trial_hud.gd", "godot/garage/livery_garage.gd"]
OUTPUT = ROOT / "godot/visual/type/pitwall-han.otf"

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("noto_ttc", type=Path)
    args = parser.parse_args()
    f = TTFont(args.noto_ttc, fontNumber=2, recalcTimestamp=False)
    if f["name"].getDebugName(1) != "Noto Sans CJK SC":
        parser.error("Face 2 must be Noto Sans CJK SC Regular.")
    chars = sorted({ord(ch) for item in FILES for ch in (ROOT / item).read_text("utf-8") if ord(ch) > 127})
    options = subset.Options()
    options.hinting = False
    options.layout_features = []
    worker = subset.Subsetter(options=options)
    worker.populate(unicodes=chars)
    worker.subset(f)
    # Rename the subset; keep the original embedded copyrights and OFL notice.
    names = {1: "Pitwall Han", 2: "Regular", 3: "PitwallHan-Regular", 4: "Pitwall Han Regular", 6: "PitwallHan-Regular"}
    for record in f["name"].names:
        if record.nameID in names:
            record.string = names[record.nameID].encode(record.getEncoding())
    cff = f["CFF "].cff
    cff.fontNames[0] = names[6]
    cff.topDictIndex[0].FullName = names[4]
    cff.topDictIndex[0].FamilyName = names[1]
    f.save(OUTPUT)
    print(f"{len(f.getBestCmap())} codepoints → {OUTPUT.name} ({OUTPUT.stat().st_size:,} bytes)")

if __name__ == "__main__":
    main()
