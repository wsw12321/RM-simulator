# Arena visuals and course atlas integration

This is an isolated review candidate, not a Release. It keeps #33 `794ff27c5cd8cd20f68abb9236bce9b5306751c0` and #34 `d60ee35d89b97e541b28ed90b9fa170ecc23711c` as parents of merge `1edc53eac0ba99533a90803aa8fdae970f92fede`. Their exact #32 ancestor and released-preview branch were not modified. Their 20 changed paths are disjoint. The component-only combined tree `13abbf6ee81fcab59a247000432e253260b4b2f3` matched locally and remotely; this follow-up adds only the integration probe and its evidence. No Windows QA branch, product edits, or release changes are included.

![Actual 640×360 Chinese match immediately after starting from the first-page briefing](match-640-zh.webp)
![Actual 640×360 selected Crossover atlas focused on leg 03→04](atlas-640-zh.webp)

Both shots are uncropped native Godot 4.3 frames, losslessly converted from PNG to WebP. The integration probe passed **18/18** with ordinary frame timing, Mesa llvmpipe and Xorg: Chinese cold briefing → touch Start → real active arena with its shader and original 8 solid bodies → keyboard pause and entry to training → touch-select Crossover → open modal atlas and inspect leg 03→04 → resize to actual 1280×800 and return → touch Close with focus restored and no auto-start → explicit untimed Start → return to a stopped briefing. A synthetic timed record stayed byte-identical. No real record or device was used.

The existing atlas graphical probe passed **63/63** in the combined tree. It checks native 44px targets, all four layouts, modal control/focus, the two opposing route highlight directions by sampled pixels, desktop resize and independence of the Ready/Free practice controls. The existing full-drive integration probe also reruns the complete native ten-gate free-practice and timed-reset checks.

The material A/B probe passed **60/60**. It compared #32 shaders in otherwise identical frozen graphical frames and verified old collision-floor dimensions, 8/9 original solid objects, two original score zones and unchanged sampled HUD/state. At 640×360 the active frames changed 38,371 Pitwall pixels and 34,301 Tide Lock pixels; at 1280×800 orbit they changed 227,054 and 200,858 respectively. The A/B draw-call and primitive counts were equal per view; this is not a mobile performance benchmark.

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
mkdir -p captures
RM_PRACTICE_CAPTURES="$PWD/captures" /path/to/Godot_v4.3-stable_linux.x86_64 \
  --path godot --audio-driver Dummy --script res://tests/training/visual_atlas_preview_flow.gd
```

Use an isolated HOME, actual graphical display, and pinned engine. The only graphical warning was that software GL does not support changing V-Sync. Windows graphical use, Android handset performance, signing and upgrades are not covered. The packaged Linux test is separate from these exact source checks.
