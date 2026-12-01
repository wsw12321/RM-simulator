# Pinned MinGW continuation (isolated QA only)

The first experiment in [run 46721123994](https://github.com/wsw12321/RM-simulator/actions/runs/46721123994/job/142908283028) observed the official Windows game open in headless and rendered modes, but found the same native signal-disconnect errors in both. Its alternate MSVC 14.44 compilation failed in the unchanged Godot 4.3 ThorVG unit with `C3861` errors for `_Mtx_init_in_situ` and `_Cnd_init_in_situ`; **no alternate executable was produced or run**. The matching Linux package's main, Ready probe and rendered startup exited cleanly. The Windows symptom remains consistent with [Godot #95512](https://github.com/godotengine/godot/issues/95512); source attribution is not proved by these observations alone.

The branch `work/windows-mingw-qa-1201` is a separate bounded follow-up. It
uses Ubuntu 24.04's [published Win64/POSIX compiler package](https://packages.ubuntu.com/g%2B%2B-mingw-w64) `13.2.0-6ubuntu1+26.1`, verifies the compiler's exact package and POSIX threading, and compiles a no-LTO release template from the same pinned upstream Godot 4.3 source without patching engine sources or libraries. It uses the official 4.3 Linux editor with published SHA512 for packaging the unchanged game resources. Cross-build logs, native PE/PCK validation, and source, compiler and artifact hashes are preserved.

Both ZIPs must be artifacts of the same workflow run. One native Windows
runner executes the official package and then repeats the alternative
twice, using the same startup/probe fingerprint and clean profiles. Every
error stays in the logs. Headless and rendered results are reported separately.
The alternative does not bundle the official build's separately compiled
static ANGLE SDK, so inability to render on a headless image with no
qualifying OpenGL driver cannot establish a GUI regression or a GUI pass.
A clean headless result is not physical graphics or controller certification.

This is a toolchain experiment, not a new official engine or a production
package: the game, release pipeline, main branch, and earlier comparison
branches stay unchanged. No runtime result is inferred from the compile or
static inspect step. Compiler/job timeout or availability failures end
this attempt rather than silently using a different pin.
