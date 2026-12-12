# Compact scoreboard and driving logbook

This preview combines exact #39 `68604337f6a5df026269f94c91d680bb51c38d16` and #40 `656b6ac089005d64ec842c5ceac4ff653018af87`, each above #36 `73e38ccdedfb74580a722a1e91d12fa5b0a92856`. The two sets of 6 and 9 paths do not overlap. Their remote trees were independently reconstructed from that ancestor. Combined commit `fbf466e258b74030b7974f1cdca9cf4c89290c00` preserves both parents and its tree `17cd0de8dcf21a3a30c83d493b52aff567dc4fc3` matched locally and remotely. The follow-up adds only this report and one integration test.

- **13/13 integration checks**: native 640×360 Chinese cold briefing → touch Start → readable live scoreboard → native pause → actual training UI → touch logbook → touch choose Crossover → READY and manual Start restored → stopped briefing. Four route rows, exactly two validated synthetic entries, no click-through, and the fixture remained byte-identical.
- **138/138 main UI checks** on real Godot 4.3 OpenGL: compact scoreboard 310.65×65.55 px, zero overlap with the default projected court, Chinese/English, desktop resize, narrow pause, and pointer ownership.
- **43/43 logbook checks** on the same OpenGL renderer: empty records, invalid/wrong-type values, native focus, desktop resize, and preserving selected free-practice mode and file contents. The headless keyboard routing check passed **10/10**.
- Original native evidence is in [#39 Chinese scoreboard](../../media/godot-match-scoreboard-640-zh.webp) and [#40 Chinese logbook](../driving-logbook/compact-zh.webp). Both are real renderer output, not handset evidence.

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
/path/to/Godot_v4.3-stable_linux.x86_64 --path godot --audio-driver Dummy \
  --script res://tests/training/score_logbook_preview_flow.gd
```

Use isolated HOME and X11 or another actual graphical display. The only source-test warning was software GL V-Sync support. Exact CI export and packed-runtime checks remain separate. This does not displace the earlier tested #32 Linux package before comparing the known intermittent Godot window-cleanup symptoms. No physical device, Windows graphical runtime, signing or upgrade claim.
