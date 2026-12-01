# Native gameplay input and regression checks

The shipped `godot/scenes/main.tscn` uses one camera, native `CharacterBody3D` movement, and engine collision shapes. Controls:

| Device | Action |
| --- | --- |
| Keyboard | WASD / arrows move relative to the view, with acceleration and braking |
| Mouse | Pointer aims; left button fires; right or middle drag orbits; wheel zooms |
| Keyboard view | Q / E rotate 15 degrees; Home restores the overview |
| Round | Escape / P opens pause; R restarts a finished round |
| Android | Left stick moves; right stick aims and fires; drag free space to orbit, pinch to zoom |

Clicking UI is not a shot. A drag that ends over UI still releases its held state. Camera movement remains available while the simulation is paused. Losing application focus pauses the match. Pause freezes robots, projectiles, cooldowns, and clock. Restart removes old actors and projectiles without duplicating controls.

The Android sticks appear on mobile/touch-capable devices. Set `RM_FORCE_TOUCH=1` for desktop test presentation. Synthetic input checks are not a substitute for physical Android testing.

## Reproducible checks

Run with the same Godot **4.3** version as CI:

```sh
RM_HEADLESS_SMOKE=1 godot --headless --path godot --script res://scripts/smoke.gd
```

The existing CI entry now loads `tests/gameplay.gd`, instantiates the real main scene, and verifies movement, view-relative direction, bounds, robot collisions, pause, resume, reset, scene cleanup, round completion, objective accrual, and swept engine collision against both actors and cover. Success prints `GODOT_GAMEPLAY_OK` and the compatible `GODOT_SMOKE_OK` marker. Headless runs skip display-only primitive meshes while retaining the real physics nodes, collisions, and GUI input routing. Any script or engine error in the probe must be investigated; visual verification separately needs an actual rendered run.

Manual entry-path verification after combining presentation changes:

1. Launch the main scene. Move in all four directions, orbit 90 degrees, and repeat. W should always move toward the top of the current view.
2. Fire without orbiting. Orbit with the right button without firing. Release a drag over the HUD and verify the camera no longer tracks the pointer.
3. Open pause during movement and an in-flight projectile. Wait, then resume. Nothing should advance while paused.
4. Open menus and click buttons. They must not shoot through the menu. Restart repeatedly and check there are exactly two active actors.
5. On touch, move and aim concurrently with separate fingers. Drag each finger outside its joystick and release. No stick should stay held. Orbit/pinch only on free arena space.
6. Finish a round. The clock and actors stop, and restarting begins a clean round.

This is a playable training slice, not certification of official RMUC rules or physical robot behavior. The probes operate solely on virtual game objects.

## Fail-closed CI probe runner

Prefer the wrapper when a build must fail on runtime errors, missing completion
markers, or a hung script:

```sh
python tools/check_godot_probe.py --godot "$GODOT_BIN" --script res://scripts/smoke.gd --expect GODOT_GAMEPLAY_OK --expect GODOT_SMOKE_OK
python tools/check_godot_probe.py --godot "$GODOT_BIN" --scene res://scenes/main.tscn --frames 8
python -m unittest discover -s tests -p test_godot_probe.py
```

`--import-only` performs the initial editor import and applies the same error
checks. `--timeout` defaults to 60 seconds. A headless showcase instantiation is
only a parser/lifecycle check, **not** a rendered visual acceptance test.
