# 紧凑驾驶舱 / Compact driving cockpit

These are unmodified Godot 4.3 viewport captures on Linux/Mesa llvmpipe at 640×360, using the normal project stretch, without forcing a fixed frame rate. Touch controls are displayed and exercised by synthetic screen events. They are not handset screenshots or an Android/Windows device certification.

| #27 before | Compact cockpit |
|---|---|
| ![Old Chinese cockpit, 640×360](before-cockpit-zh.png) | ![New Chinese cockpit, 640×360](cockpit-zh.png) |
| ![English single-line controls](cockpit-en.png) | ![Chinese result after a real ten-gate drive](debrief-zh.png) |

- At 640×360, the game still uses its original 1100×700 design canvas with the default expanded aspect. The HUD alone lays out and samples fonts for the physical window. No native window settings, race physics, timing, checkpoint logic, or route materials are changed.
- Original start/pause row height: **22.6 physical px**; compact action targets: **at least 44×44 px**. Original timer **15.4 px**, checkpoint text **8.7 px**, split **7.7 px**; now **22 / 14 / 14 px**. Course selector, previous/next buttons and metrics remain visible together. The center keeps at least **178 px** between top and bottom bands in both tested locales at 640×360, with joystick and brake on opposite sides.
- The finish report now lays out as a readable, scrollable single column on the same window, rather than downscaling the desktop report. Close/Retry were **24.7 physical px** high at #27; they now stay **48 px** high while the split table scrolls. Desktop at 1280×800 retains the full control captions, tutorial/keyboard hints and shortcut labels.
- The compact English “Brake” fits one line. Full camera control names remain available as native tooltips. Existing touch emulation, native Button focus and the separate raw joystick/brake ownership still handle the actions. No second set of touch targets was added.
- The screenshot's time is a measured synthetic drive, not a target score or physical-device benchmark.

## Reproduce

Import once with the 4.3 editor, then use a graphical display (not headless). Provide an empty writable capture directory only if screenshots are wanted:

```sh
godot --headless --editor --import --path godot
RM_HUD_CAPTURES=/path/to/captures godot --path godot --audio-driver Dummy --script res://tests/training/race_hud_render.gd
godot --path godot --audio-driver Dummy --script res://tests/training/crossover_render.gd
```

The first probe enters through the main briefing, chooses Crossover by a native screen tap, switches languages, starts with focused Enter, pauses/resumes via touch, steers and brakes with different fingers, drives all ten native gates on keyboard with zero contacts, checks the measured result, scrolls to the last split, closes/reopens/retries, then checks 1280×800 and a return resize. On this run it reported **90 checks** with captures enabled. The existing Crossover render probe still distinguished both legs at the physical crossing (**+0.514 green-channel contrast in each direction**). All eight existing headless driving suites passed (**426 checks**). This feature does not change release settings or assert physical-device pass/fail.
