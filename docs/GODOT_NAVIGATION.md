# Native arena routing

The blue virtual opponent now uses Godot `NavigationAgent3D` to travel around the
actual static arena cover instead of continually driving into a wall. This is
only game locomotion. It does not operate or control real robots.

`ArenaNavigation` parses the existing `StaticBody3D` collision geometry on layer 1
and bakes a `NavigationMesh` once at startup. Rendering meshes, decorative skins,
robot bodies and projectile areas are not baked. A restart reuses the static mesh
and destroys the old agent with its actor. The player remains manually driven by
`CharacterBody3D`, and every actor still collides through `move_and_slide()`.

A native physics ray determines whether the opponent's intended stopping position
has clear space to the player. This prevents stopping behind cover just because
the straight-line distance is short. Navigation waypoints choose movement
direction, not actor positions, so acceleration and braking remain continuous.
If baking is unavailable or the navigation map has not yet synchronized, movement
falls back to the existing direct pursuit. That fallback does not bypass walls.

## Acceptance

```sh
python tools/check_godot_probe.py --godot "$GODOT_BIN" --script res://tests/navigation.gd --expect GODOT_NAVIGATION_OK
```

The probe starts the shipped main scene and checks collider-only bake, map
synchronization, native path bends, physical routes around cover in both
directions and at a second obstacle, continuous movement, basic fallback,
restart cleanup, empty-geometry handling, and routing through the unmodified live
match command loop. The movement bound is measured against actual fixed physics
ticks, not render-frame timing. It is independent of rendering.
The measured bake duration is logged, not asserted against a machine-dependent
performance number. Physical Android performance remains to be verified.

Engine references for the pinned Godot 4.3 API:
- [NavigationMesh collider source modes](https://docs.godotengine.org/en/4.3/classes/class_navigationmesh.html)
- [NavigationServer3D parsing and baking](https://docs.godotengine.org/en/4.3/classes/class_navigationserver3d.html)
- [NavigationAgent3D path following](https://docs.godotengine.org/en/4.3/classes/class_navigationagent3d.html)
