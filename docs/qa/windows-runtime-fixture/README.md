# Internal Windows headless fixtures

This is **not the game package**. See [#35](https://github.com/wsw12321/RM-simulator/pull/35)
for the exact original package and [#37](https://github.com/wsw12321/RM-simulator/pull/37)
for normal startup/quit findings. Neither is changed here. In #37 the stock
Godot 4.8 rc1 package did not produce native probe markers via `--script`.
The [official export configuration](https://github.com/godotengine/godot/blob/7c97c297793ce4711679491d34693a5719a79ebe/SConstruct#L286-L293)
normally disables that mode; the comparison must not re-enable it.

For each engine, start from an archive of the same fixed simulator source,
`ff70ceeafc97e800471a1c6f88609ba3e77f0638`. Overlay the two files in this
directory and set the disposable project's main scene to the fixture, with an
unmistakable internal app name. Neither build stamps cosmetic PE icon/version
metadata: the sole test-only export preset overlay sets `application/modify_resources=false`
for both engines (supported in the [4.3 exporter](https://github.com/godotengine/godot/blob/4.3-stable/platform/windows/export/export_plugin.cpp#L167-L176)
and [4.8 rc1 exporter](https://github.com/godotengine/godot/blob/7c97c297793ce4711679491d34693a5719a79ebe/platform/windows/export/export_plugin.cpp#L192-L205)).
The original 4.3 Windows run required an unconfigured rcedit helper to stamp metadata.
No other game files, export options or settings change. Both
variants assert the same project-input fingerprint, and the original checkout
must stay clean. Preserve import/export logs, raw font hashes and known
metadata migration checks from #37.

Export the disposable project using the existing Windows preset plus that cosmetic-only overlay under
the official Godot [4.3 stable](https://godotengine.org/download/archive/4.3-stable/)
or [4.8 rc1](https://godotengine.org/download/archive/4.8-rc1/) editor and
matching stock templates. Verify compressed sizes and published SHA-512
checksums before execution; rc1 also uses independent SHA-256 pins. Record
both produced executable checksums, with **no executable uploads**. The
4.3 asset records predate GitHub's SHA-256 metadata, so verify their official
release manifest over HTTPS and record the actual manifest and hashes.

The scene is the main scene of these fixture executables: they run in the
ordinary launch flow, not with `--script`, `--scene` or a modified template.
The fixture accepts only a named test after the standard `--` user-argument
separator and only in an isolated headless test environment. It attaches
the original test script to the running SceneTree, removes itself from that
tree and invokes the probe's own initializer. No game logic or assertion is
rewritten. Each mode gets a fresh profile, fixed FPS and a bounded deadline.
Only the documented marker and expected assertion count, exit zero, nonempty
log and no engine errors/resource leaks pass. Expected errors in one engine
still leave the overall diagnostic red.

A success means the exercised **QA-only headless entry** passed. It does
not transfer to a production binary, new engine pin, full compatibility,
graphics, OS graphics-driver/SmartScreen behavior or a physical device.
The fixture files live outside the game's project tree, with no release,
`main` or tag changes.
