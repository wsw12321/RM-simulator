# RM Tactics Lab · Godot 4

This is the native 3D game client. The original C++/Python/browser laboratories are separate tools at the repository root. The playable arena uses a simplified two-unit ruleset, not every rule or dimension of an official competition.

## Play

Open `project.godot` in Godot 4.3 or run:

```sh
godot --headless --editor --path godot --import
godot --path godot
```

The first screen is a driver briefing: the clock, rival and scores wait for **Start match / 开始比赛**. You can open non-combat driving trials directly instead. You control the red unit. Hold your home ring to earn points, or win by disabling the opposing unit; on time-out the score decides. The default Practice pace gives you a four-second head start and lighter hits. Choose Standard in the briefing for a three-second head start and faster, stronger hits. The blue status reads ◆ WIND-UP before the rival acts: watch for the text as well as the amber accent. The scoreboard reads live HP, score and **remaining** time from the physics game. It is not a replay or presentation mock-up.

| Action | Desktop | Touch |
| --- | --- | --- |
| Move | WASD / arrows relative to the camera | Left pad |
| Fire | Left mouse or Space | Right fire control |
| Orbit | Right or middle mouse drag; Q / E to step | Drag an open part of the field |
| Zoom | Mouse wheel | Pinch |
| Reset view | Home | No dedicated button |
| Pause | Menu, Escape or P | Menu |

Open **Menu → Driving trials** (菜单 → 驾驶试炼) for timed no-combat checkpoint courses, or use **Back to match** to return to the arena. [Driving trials](training/README.md) explains scoring and local records. The race desk can switch between English and Simplified Chinese; this setting is stored locally. Both modes share the same language. Change it at the briefing, paused race desk or trial header without resetting the selected track or timer. The in-world gate guidance, ghost/split readouts and best-time results use the selected language too. Restarting asks for confirmation and returns you to a stopped briefing. Returning from practice creates a fresh match, not a resumed score. The Android project targets landscape and scales the HUD independently of the 3D view.

In the briefing or after a finished match, open the [livery garage](../docs/GODOT_LIVERY_GARAGE.md) to rotate the actual RED-01 model, preview three distinct paints and apply a local cosmetic override. Changing the preview or leaving does not overwrite an applied finish.

## Arena selection

The driver briefing opens on **01 Pitwall Court**, the original continuous central lane. Choose **02 Tide Lock / 潮汐闸** before Start to load a fictional dock with staggered floodgates and two marked bypass lanes. The diagram shows the same obstacle footprints, dimensions and home-zone positions as the visible 3D arena. The R and B symbols identify the two objectives without relying on color.

Picking a field does not start the clock or change Practice / Standard. The choice is locked during a live or paused round. Restart keeps the chosen field for the next round; returning from another scene or relaunching starts on Pitwall Court. Use the mouse, a focused button with Enter or a touch tap; narrow landscape layouts can scroll the briefing to the two buttons.

## Arena surroundings

Pitwall Court sits over a stepped training yard with low service decks. Tide Lock retains its still water and adds recessed quays, pier platforms and small permanent wake lines. These are original, static decorative shapes, not new playing surfaces or clues about where to drive. Every new vertex is below the playable plane. No scenery collider, local light, cast shadow, animated shader, external texture or post-processing was added. Camera controls, cover and objectives are unchanged.

[See both maps before and after at the same 640 × 360 camera, plus vertical and driven/orbited views](../docs/images/rm-arena-backdrop-compare.webp).

In the Godot 4.3 Compatibility/Mesa test, toggling just the new batch at the same settled pose added one visible draw call in every sample. At the stock Ready view, Pitwall changed from 178 to 179 calls (8,436 to 9,176 visible primitives) and Tide Lock from 195 to 196 (8,732 to 9,396). Across the Ready, driven and orbited, and diagnostic direct top-down poses, 729 sampled pixels around actual units, cover, lanes and goals did not change. This measures render counters and sampled visibility, not phone FPS, battery or thermals. The vertical pose is a test fixture, not a change to the player's camera limits.

To rerun the graphical probe in an isolated profile on Linux:

```sh
mkdir -p /tmp/rm-backdrop-captures
XDG_DATA_HOME="$(mktemp -d)" RM_BACKDROP_CAPTURES=/tmp/rm-backdrop-captures \
  godot --path godot --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 640x360 --script res://tests/arena_backdrop_render.gd
```

## Touch placement

On a touch screen, open **Controls & settings → Input guide → Match touch layout**. Standard keeps movement on the left and aim/fire on the right. Left-handed swaps those two existing pads; the gameplay and camera gestures are unchanged. Make this choice on the Ready or paused desk, then tap **Apply** to save it on this device. **Back** discards unapplied changes. The setting applies to the playable match only, not keyboard, mouse, controllers or Driving Trials.

Both choices use the same lower-corner safe areas. They stay clear of the match menu and the optional field guide. Applying a different placement clears any previous touch contacts; a new gesture is needed after returning to the match.

[Compare native 640 × 360 and wide views plus English and Chinese settings](../docs/images/rm-touch-placement.webp). The raw touch and desk probes also run headlessly in CI. Run the desk probe on a graphical host with `RM_TOUCH_LAYOUT_CAPTURES` set to an existing writable directory to regenerate the views.

## Field guide

Tap **Map / 小地图** or press **M** during a live match to open a small, fixed-orientation court plan. The arrow shows where the current camera is looking; the red square represents the player, the blue diamond the CPU. The guide shows the existing cover and scoring zones. It only marks live units whose chassis is inside the current camera view and has a clear sampled line of sight; a unit behind cover or outside the view is omitted rather than shown at its previous location.

The guide starts collapsed. It collapses on pause, finish, reset or a new arena, and stops collecting live samples when not open. In wide windows it sits below the game mark; in compact touch layouts it stays in the left safe area, clear of the scoreboard and sticks. If a window is too small for a separate touch area it stays hidden. The plan itself accepts no input, so the normal camera gesture still works through it. There is no separate moving background or reveal animation, and no extra viewport, network access or gameplay prediction.

[See native 640 × 360 English and Chinese touch views, before and after turning, and the default collapsed state](../docs/images/rm-field-guide-640.webp). The headless model and UI probes are registered in CI; the same UI probe can save screenshots on a graphical host with `RM_FIELD_GUIDE_CAPTURES` set to an existing writable directory.

## Reading the live field

During play the team cards distinguish **Scoring** from **Outside** using a filled or hollow dot and text. The active home-zone brackets use the same Area3D check as actual scoring and turn off when the match is paused. On the first active second, the small live cue says **Match live**; Start is immediate, not a new countdown. When the blue unit actually winds up or a unit loses health, the cue uses a separate symbol and a concrete text label. Blue wind-up takes priority over recent HP feedback.

These cues do not shake, flash, change the speed of play or alter the camera easing preference. The live robot's visible body stays the same size when hit. The field brackets use two shared mesh instances and no post-processing; the scene does not collect or send analytics. To test the brighter scene at 640 × 360 on a graphical Linux session, run `res://tests/match_cue_ui.gd` without `--headless`. The probe samples the painted contrast on both arenas and optionally captures images via `RM_CUE_CAPTURES`.

## Match result

The arena opens a native result when the round ends. The result names the winner or draw and shows elapsed game time, final scores and each unit's actual final HP. A time-limit win uses the higher score; equal scores at the time limit are a draw. A disabled unit decides the result regardless of the scores shown. Elapsed time is not the scoreboard's remaining clock.

**Back to race desk** (or Escape) keeps the finished round in place and preserves the garage, trials, input guide, and language controls. You can reopen the same result there. **Set up rematch** resets to a stopped briefing on the same arena and waits for an explicit start. Results are session-only; the match view does not create driving records or send telemetry. Narrow views support touch scrolling or Page Up / Page Down.

## Controls and settings

Open **Controls & settings / 操作与设置** in the briefing or paused menu. Camera settings let you adjust look speed in 25% steps, reverse either orbit direction, or reduce camera easing. Apply saves the settings locally without changing zoom controls or gameplay speed. Back or Escape discards un-applied edits and returns to the menu, not to live play. Restore camera defaults also requires Apply. The original settings remain the default, and these settings affect the arena camera, not the separate driving-trials scene.

Input guide shows mouse/keyboard and touch separately. The scoreboard labels the player and computer opponent in text. On desktop, press Y / △ at the briefing with a connected controller to enable it and focus **Start match**. The input guide also offers a toggle. Controller support is off by default and resets when you leave the arena scene. With a standard mapped controller, use the left stick to drive and the right stick to aim. The small diamond shows the aim direction and stays pointed there after you release the stick. Use RT / R2 to fire. Hold LB / L1 while moving the right stick to orbit, and center the right stick when changing between aiming and orbiting. During play, D-pad up and down zoom and Y / △ resets the camera. Use the D-pad, A and B to navigate menus. Start pauses or resumes an existing round. For a new round, select **Start match** and press A.

Pointing with the mouse or touching the aim pad takes control of aim back from the controller. A trigger held through a menu, window switch, input change or disconnect needs to be released before it can fire again. The controller probe sends raw joypad input to the game and checks a real projectile's direction. Physical controller models still need testing.

## Match audio

The **Match audio / 比赛音效** tab has a volume slider, mute, and a short sample. Default cue volume is 25%. Use a touch tap or horizontal drag on the slider, or focus it and use the left/right arrows. A vertical swipe still scrolls the panel. The sample auditions the draft; **Apply** writes and activates it on this device, independently of camera settings. Back or Escape stops the sample and discards unapplied changes. Muting keeps the previous volume setting. All matching on-screen cues remain visible if the sound is off.

Quiet cues play at actual match start, when your own scoring-zone state changes and settles, and on a completed match with an official rule result. Pause, focus loss and leaving the arena stop the sound; resuming does not replay the start cue. There is no background music, voice, haptic output, device-volume change, new permission or external audio download.

The five WAVs under `audio/` are original mono PCM synthesized from this project's [waveform score](../tools/generate_match_audio.py), with smooth envelopes and no third-party sounds, voice or samples. There are no additional third-party audio license notices. Run `python tools/generate_match_audio.py --check` to verify the shipped files. A graphical Linux run of `res://tests/match_audio_desk.gd` with `RM_AUDIO_MIX_CHECK=1` samples the native mixer to verify mute and gain; it does not measure physical speakers.

## Unit art

The red pilot unit uses the **Rook** body: wide round shoulders, paired cream strokes and square deck marks. The blue CPU unit uses the **Kite** body: a swept nose, tapered wings and diamond deck marks. The fixed deck symbols remain on the chassis when the sensor head turns. Callsigns and HP remain on-screen. The livery garage and the arena share the same red Rook with Factory, Ivory or Graphite paint; changing paint does not recolor the team signature or alter gameplay.

These are original fictional visual meshes, not physical equipment drawings. The geometry shares two opaque mesh instances per unit (chassis and turning sensor head), grouped by material with no extra live lights or effects. Collision volumes, movement and scoring stay separate. In the same 640 × 360 Godot 4.3 Compatibility/Mesa software-rendered benchmark with arena camera and lighting fixed and HUD hidden, Pitwall Court changed from 410 to 178 reported draw calls and Tide Lock from 427 to 195. Visible primitive counts changed from 16,350 to 8,436 and 16,646 to 8,732 respectively. This is a renderer counter comparison, not an FPS, physical phone or thermal measurement.

To render the two game maps and the three existing liveries locally on a graphical Linux host, run this from the repository root with the official Godot 4.3 editor command in `PATH`:

```sh
mkdir -p /tmp/rm-unit-captures
XDG_DATA_HOME="$(mktemp -d)" RM_UNIT_ART_CAPTURES=/tmp/rm-unit-captures \
  godot --path godot --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 640x360 --script res://tests/unit_art_render.gd
```

The graphical probe uses a fresh profile and shows the median of five settled frames per view.

[Before and after: both native cameras and the same neutral portrait in grayscale](../docs/images/rm-unit-art-compare.webp).

## What owns gameplay?

* CharacterBody3D owns unit movement, StaticBody3D owns the floor and obstacles, and Area3D handles projectiles and objective overlap.
* The live game's CameraRig is the only active camera. Team skins are children of actual actors; scene changes and restarts cannot leave phantom robots on the field.
* The standalone visual showcase is a concept scene, not the player entry point.

## Acceptance

```sh
python tools/check_godot_probe.py --godot godot --import-only
python tools/check_godot_probe.py --godot godot --script res://scripts/smoke.gd --expect GODOT_GAMEPLAY_OK
python tools/check_godot_probe.py --godot godot --script res://tests/desktop_input.gd --expect GODOT_DESKTOP_INPUT_OK
python tools/check_godot_probe.py --godot godot --script res://tests/gamepad.gd --expect GODOT_GAMEPAD_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/pitwall_qa.gd --expect GODOT_PITWALL_OK
python tools/check_godot_probe.py --godot godot --script res://tests/training/smoke.gd --expect DRIVING_TRIALS_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/training/concurrent_records.gd --expect DRIVING_CONCURRENT_RECORDS_OK
python tools/check_godot_probe.py --godot godot --script res://tests/training/ghost_smoke.gd --expect DRIVING_GHOST_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/camera_gestures.gd --expect GODOT_CAMERA_GESTURES_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/arena_layouts.gd --expect GODOT_ARENA_LAYOUTS_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/arena_picker.gd --expect GODOT_ARENA_PICKER_OK --fixed-fps 60
```

Headless probes cover logical layout, menu clicks, keyboard and touch routing, scoring, mode transitions and stale actors after reset. They do not prove GPU rendering or physical phone ergonomics. For screenshots on a real display, run the pitwall probe without `--headless` and set `RM_HUD_CAPTURE_DIR` to a writable directory. Use a fresh test user-data directory for diagnostic runs; the pitwall probe uses a private temporary language preference and removes it on completion.
