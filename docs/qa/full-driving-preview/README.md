# Compact driving with untimed practice

This isolated review branch combines exact #30 (`ff1ffd2b1dfa194c33a4f7a862cf85cafe8bb095`) and #31 (`76340cc21247d1307188e58f8b98ac0328f71a4d`) as parents of `4d1fafd4d3cc8121fd167b6c04cf3c863d62df81`, preserving #27/#28/#29 underneath #30. The component paths are disjoint. The component-only union tree `e1c0f7f61eec2f083bdcc27e1fe57b99d7e01422` exactly matched locally and remotely. The follow-up adds only this report, one graphical test and one screenshot. No product source, original branch, release permission or tag was modified while integrating.

![Godot screenshot: free practice is finished at 10/10 and the HUD says no score was saved](practice-finished.png)

This uncropped 640×360 Godot 4.3 viewport capture uses the normal window stretch, Mesa llvmpipe and actual collision/checkpoint events. It is not an Android handset image. `full_driving_preview_flow.gd` exercised **28/28** checks with native synthetic touches: tap the above-fold trial entry, select Crossover, switch to Free practice without auto-starting, then start, pause, resume and drive all ten gates with the on-screen joystick, zero collisions and recoveries. No synthetic teleport or checkpoint shortcuts were used.

The free-practice finish shows 10/10 and explicitly says no score was saved. It does not create a clock, penalties, splits, ghost or timed debrief. The same buttons restore the same course to timed READY, show its timer/PB/ghost/split, begin the standard countdown, and return to a stopped briefing. The four pre-seeded timed PB entries stay identical byte-for-byte through the run and abandoned countdown. These are isolated synthetic data, not a real player's records.

The same tree independently passed the existing free-practice headless checks **51/51**, native graphical checks **32/32** (Chinese, English, and desktop), and prior Crossover/ghost regressions **32/32** and **65/65**. The previous compact timed entry-to-debrief probe remains runnable in this combined tree.

## Reproduce

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
mkdir -p captures
RM_PRACTICE_CAPTURES="$PWD/captures" /path/to/Godot_v4.3-stable_linux.x86_64 \
  --path godot --audio-driver Dummy --script res://tests/training/full_driving_preview_flow.gd
```

Use an isolated HOME and real graphical display; the run shown used normal frame timing. CI/packaged-runtime checks are separate. No physical device, Windows graphical runtime, Android upgrade, or formal release is claimed.
