# Bundled Chinese fallback

Pitwall Han is a renamed subset of Adobe’s Noto Sans CJK SC Regular. The [SIL Open Font License](OFL.txt) stays with the font and goes into the exported game.

Run the coverage check with Python and fonttools. It reads the actual committed font and reports the first game source for each missing glyph. It scans GDScript game code, scenes, resources and gettext strings. Tests, development probes, import caches and documentation are excluded.

```sh
python3 tools/build_pitwall_font.py --check
```

To rebuild, use the Noto Sans CJK Regular collection. The source used for this build is Noto Sans CJK 2.004, face 2 in Ubuntu’s `fonts-noto-cjk` package `1:20230817+repack1-3`. Its `NotoSansCJK-Regular.ttc` has SHA-256 `b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a`. This build used fonttools 4.46.0. Two consecutive builds from the same inputs produced identical output.

```sh
python3 tools/build_pitwall_font.py /usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc
python3 tools/build_pitwall_font.py --check
```
