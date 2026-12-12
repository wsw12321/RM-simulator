# Compact driving preview integration

This is a reviewable combination, not a Release or a merge to `main`.

## Exact component provenance

- Crossover: PR #27, `0974348e5ef87f8e9f0f4e1b788d7ad0b9bfda6f`.
- First-view briefing: PR #28, `fe7fa129aa46ef4dc4f504f97c4af3686e0aad55`.
- Driving cockpit/debrief: PR #29, `5a147e61f9cacaaaa0815fbf852ab287e800d589`, whose ancestry includes #27.
- Integration commit `9e35ac0df8663aec5308c9e753a346b2b8ab861c` has #29 and #28 as ordered parents. Its tree `65ce16d81c5b889c83f415a66514e3d17cd04250` was matched byte-for-byte in the isolated local checkout. The component file sets are disjoint; no product file was edited while combining them. This follow-up adds only the integration test and its evidence.
- The separate untimed free-practice feature is not included. Source branches were not updated.

## Actual compact entry → measured finish → return

These are uncropped native Godot 4.3 (`77dcf97d8`) viewport captures from the combined tree, using Linux Xorg/Mesa llvmpipe and the normal project canvas scaling. They are not mockups or Android handset images.

![Chinese main entry, three primary actions above the fold](integration-briefing.png)
![Fourth course in a 640 by 360 native cockpit](integration-ready.png)
![Measured result reached by actual keyboard movement through ten native gates](integration-debrief.png)

`compact_preview_flow.gd` uses synthetic native screen touches to enter training, choose the fourth course, close the measured debrief and return. Focused Enter starts a countdown; ordinary WASD events drive through all ten `Area3D` gates. It never teleports the driver or calls gate-completion methods. The resulting elapsed time, 12.883 seconds in this run, is a software-simulated drive, not a human record or performance benchmark. All ten gates were passed with zero contacts or recoveries.

The dedicated integration probe passed **52/52** checks, including physical-window visibility, manual start gating, compact layout, debrief, return to the stopped first-view briefing, three unchanged previous-route best times, and desktop keyboard entry/return. It uses disposable record and language paths. The existing compact HUD graphical probe also passed **90/90**, exercising both locales, window resize, pause/resume, two independent synthetic touch pointers, and the full ten-gate drive.

The same tree also passed the existing graphical main-briefing probe **86/86** and the Crossover pixel-direction probe **23/23** (capture writes disabled); both crossing directions retained a **0.514** green-channel contrast difference.

Headless regressions use the repository's error-scanning/exit-code/success-marker wrapper. The thirty-six independent script invocations from the workflow and three livery invocations with the same fixture setup all passed. The eight driving suites still total **426** checks, including previous course IDs, personal-best and ghost isolation.

## Reproduce

Use an empty HOME/XDG data directory, an actual graphical display and the pinned engine. The graphical integration test intentionally rejects a headless display; do not mistake an editor import or headless run for visual acceptance.

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
mkdir -p captures
RM_HUD_CAPTURES="$PWD/captures" /path/to/Godot_v4.3-stable_linux.x86_64 \
  --path godot --audio-driver Dummy --script res://tests/training/compact_preview_flow.gd
/path/to/Godot_v4.3-stable_linux.x86_64 --path godot --audio-driver Dummy \
  --script res://tests/training/race_hud_render.gd
```

The two commands above use normal frame timing, not `--fixed-fps`. To rerun the old route/record regression separately:

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 \
  --script res://tests/training/ghost_smoke.gd --expect DRIVING_GHOST_OK --fixed-fps 60
```

## Scope and remaining evidence

- This source integration does not change package configuration, signing, workflow publishing or release permissions. Exact CI, exported-archive and native-binary checks must refer to the final integration head, not the green checks of any individual source PR.
- No Windows graphical session, Android physical device, mobile performance or signature-continuous upgrade was tested.
- Match HUD/settings typography beyond the first-view briefing was not changed. One historical immediate-exit cleanup warning on the #28 native package was not reproduced in baseline/candidate immediate and delayed comparisons; this integration does not claim to fix or exclude that intermittent engine warning.
- The only warning in these graphical source runs was the software driver not supporting V-Sync changes. Source-checkout acceptance is distinct from the exported-package check reported on the draft PR.
