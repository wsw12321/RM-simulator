# Ready before play

A fresh arena and every restart now enter `ready`, not a running round. The user
can read the controls, inspect the view, or leave the app open without losing
health, match time, or position. The pitwall's explicit Start action calls
`start_match()`; `set_running(true)` only resumes a previously started round.

`get_match_phase()` exposes `ready`, `active`, `paused`, or `finished` to the HUD.
Finished rounds cannot resume. Restart removes old actors and projectiles,
clears held commands and scores, and restores ready. Switching back from driving
trials creates the same safe entry state.

Each keyboard direction that is held when you start or resume must be
released before it can move the robot. A different direction can be used
immediately. Losing window focus pauses the match and applies the same rule
when you resume.

The default **Practice** preset gives a 4-second opening window, an opponent
shot interval of 1.4 seconds, and 8 damage per opponent hit. The player still
fires ordinary 28-damage projectiles. **Standard**, selectable explicitly before
Start, uses a 3-second opening, 1.2-second interval, and 28 damage per hit. The
selected pace cannot change during an active, paused, or finished round; restart
returns to ready and keeps the selection.

Both presets expose a 0.55-second pre-shot wind-up and lock the opponent's aim
when that warning starts. Moving in response can evade the shot. Pausing freezes
the warning and opening window along with match time. These are deliberately
approachable virtual game presets, not official RoboMaster timing or a real-world
robotics controller. Native swept projectile collision is unchanged.

## Regression check

```sh
python tools/check_godot_probe.py --godot "$GODOT_BIN" --script res://tests/session_safety.gd --expect GODOT_SESSION_SAFETY_OK
python tools/check_godot_probe.py --godot "$GODOT_BIN" --script res://tests/practice_pace.gd --expect GODOT_PRACTICE_PACE_OK
python tools/check_godot_probe.py --godot "$GODOT_BIN" --script res://tests/desktop_input.gd --expect GODOT_DESKTOP_INPUT_OK --fixed-fps 60
```

The probe loads the shipped main scene, waits 600 native physics ticks without
input, verifies explicit start, pause/resume and the opening reaction window,
lets Standard gameplay resolve the round, and verifies safe reset. The Practice
probe measures at least 20 seconds of stationary survival and then sends an
actual physical-key event through the viewport to dodge a telegraphed projectile.
These probes cannot prove physical-device performance or replace rendered packaged-app acceptance.
