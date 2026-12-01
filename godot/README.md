# RM Tactics Lab · Godot 4

This is the native 3D game client. The original C++/Python/browser laboratories are separate tools at the repository root. The playable arena uses a simplified two-unit ruleset, not every rule or dimension of an official competition.

## Play

Open `project.godot` in Godot 4.3 or run:

```sh
godot --headless --editor --path godot --import
godot --path godot
```

You control the red unit. Hold your home ring to earn points, or win by disabling the opposing unit; on time-out the score decides. The scoreboard reads live HP, score and **remaining** time from the physics game. It is not a replay or presentation mock-up.

| Action | Desktop | Touch |
| --- | --- | --- |
| Move | WASD / arrows relative to the camera | Left pad |
| Fire | Left mouse or Space | Right fire control |
| Orbit | Right or middle mouse drag; Q / E to step | Drag an open part of the field |
| Zoom | Mouse wheel | Pinch |
| Reset view | Home | No dedicated button |
| Pause | Menu, Escape or P | Menu |

Open **Menu → Driving trials** (菜单 → 驾驶试炼) for timed no-combat checkpoint courses, or use **Back to match** to return to the arena. [Driving trials](training/README.md) explains scoring and local records. The race desk can switch between English and Simplified Chinese; this setting is stored locally. The training-mode interface currently uses English. Restarting an active match from the race desk asks for confirmation. The Android project targets landscape and scales the HUD independently of the 3D view.

## What owns gameplay?

* CharacterBody3D owns unit movement, StaticBody3D owns the floor and obstacles, and Area3D handles projectiles and objective overlap.
* The live game's CameraRig is the only active camera. Team skins are children of actual actors; scene changes and restarts cannot leave phantom robots on the field.
* The standalone visual showcase is a concept scene, not the player entry point.

## Acceptance

```sh
python tools/check_godot_probe.py --godot godot --import-only
python tools/check_godot_probe.py --godot godot --script res://scripts/smoke.gd --expect GODOT_GAMEPLAY_OK
python tools/check_godot_probe.py --godot godot --script res://tests/desktop_input.gd --expect GODOT_DESKTOP_INPUT_OK
python tools/check_godot_probe.py --godot godot --script res://tests/pitwall_qa.gd --expect GODOT_PITWALL_OK
python tools/check_godot_probe.py --godot godot --script res://tests/training/smoke.gd --expect DRIVING_TRIALS_OK
```

Headless probes cover logical layout, menu clicks, keyboard and touch routing, scoring, mode transitions and stale actors after reset. They do not prove GPU rendering or physical phone ergonomics. For screenshots on a real display, run the pitwall probe without `--headless` and set `RM_HUD_CAPTURE_DIR` to a writable directory. Use a fresh test user-data directory for diagnostic runs; the language toggle writes a local preference.
