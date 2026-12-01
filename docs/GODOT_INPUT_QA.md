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

The existing CI entry now loads `tests/gameplay.gd`, instantiates the real main scene, and verifies movement, view-relative direction, bounds, robot collisions, pause, resume, reset, scene cleanup, round completion, objective accrual, and swept engine collision against both actors and cover. Success prints `GODOT_GAMEPLAY_OK` and the compatible `GODOT_SMOKE_OK` marker. Godot 4.3's dummy renderer may print its known mesh-resource cleanup errors in a headless run; script errors and the process exit code still matter, and visual verification needs an actual rendered run.

Manual entry-path verification after combining presentation changes:

1. Launch the main scene. Move in all four directions, orbit 90 degrees, and repeat. W should always move toward the top of the current view.
2. Fire without orbiting. Orbit with the right button without firing. Release a drag over the HUD and verify the camera no longer tracks the pointer.
3. Open pause during movement and an in-flight projectile. Wait, then resume. Nothing should advance while paused.
4. Open menus and click buttons. They must not shoot through the menu. Restart repeatedly and check there are exactly two active actors.
5. On touch, move and aim concurrently with separate fingers. Drag each finger outside its joystick and release. No stick should stay held. Orbit/pinch only on free arena space.
6. Finish a round. The clock and actors stop, and restarting begins a clean round.

This is a playable training slice, not certification of official RMUC rules or physical robot behavior. The probes operate solely on virtual game objects.
