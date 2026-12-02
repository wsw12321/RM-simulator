# Exact Windows package runtime gate (non-release)

This standalone diagnostic runs the **already exported #32 Windows executable**, not an editor, Linux binary, rebuilt package, patched engine or a newer runtime.

| Pinned provenance | Value |
| --- | --- |
| Source | `ff70ceeafc97e800471a1c6f88609ba3e77f0638` (#32) |
| Actions run | `46911184659` (CI75) |
| Artifact | `15620088633` / `rmuc-tactics-lab-godot-1` |
| Windows EXE SHA-256 | `7738a5b1871528135a857d9112ce6f54dfe6fa86210277c3836881eefe4e3b51` |
| Windows ZIP SHA-256 | `112a8aaf1051d8d8568cfefb008d40a1c0a58622f240fe9f0b7616af76194dac` |

The artifact API metadata must match its run, exact head, repository, ID and archive digest. The official download action transports that artifact. Before execution, our harness independently verifies the Windows ZIP and bare EXE against **fixed hashes**, verifies the manifest, and requires the ZIP's only file to equal the bare EXE. Merely replacing the manifest cannot change what is executed. The copy executed in a new temporary directory is also hashed. Nothing in the artifact is overwritten.

## What it establishes

On a standard `windows-2022` GitHub-hosted runner:

1. Two fresh headless starts of the executable's **unmodified main scene**, with a bounded 120-frame exit.
2. Its embedded keyboard-focus/Enter test (not an external script patched into the package).
3. Its embedded four-course free-practice test.
4. Exit status, actual Godot engine log, error/leak lines, exact Godot 4.3 startup header and script completion markers.

Each case has its own new APPDATA, LOCALAPPDATA, USERPROFILE, HOME, temporary directory and working directory. The child does not inherit CI tokens or arbitrary game environment variables. Plain entry does not set the special smoke flag. The fixed physics clock is a functional test, not a performance benchmark. Every run has a deadline; termination for timeout is failure. A zero process exit with an engine or script `ERROR:` is **failure**, as is a resource-leak warning. All case diagnostics remain in the JSON/raw log artifact even when CI turns red. No `continue-on-error` is used.

## What it does not establish

- **No graphical Windows result.** The native EXE is run headlessly; no GPU drivers, ANGLE package or display workaround is installed. A green job only means `passed_headless_only`, not graphical compatibility.
- No physical PC, Windows SmartScreen, controller, Android device, upgrade/signature, performance, or long-running session claim.
- No change to game source, existing Godot export/release workflows, engine template, tag, main branch or Release. No platform license is accepted.
- No blanket fix for a historical engine shutdown warning. If the current exact package reproduces it, this check intentionally fails and preserves the evidence rather than hiding it.

## Local reproduction and provenance expiry

On Windows with Python 3.11+ and the authorized Actions artifact, fetch its metadata separately, then:

```powershell
python -m unittest discover -s tests -p test_windows_runtime_gate.py -v
python tools/windows_runtime_gate.py --artifact C:\qa\artifact --metadata C:\qa\artifact.json --output C:\qa\new-report
```

Do not point the output at an existing report. Do not substitute a different/latest artifact without an explicit reviewed update of **all** fixed provenance values. When the pinned artifact expires, fail closed and update this one-off diagnostic deliberately; this workflow is not a permanent release approval rule.

## Upstream context, not proof of the application's cause

Godot [issue #95512](https://github.com/godotengine/godot/issues/95512) describes `tree_exiting` disconnection errors in Windows release templates built with MinGW/GCC LTO. Upstream [PR #123998](https://github.com/godotengine/godot/pull/123998), merged 2026-11-10, fixes native callable hashing that violated strict aliasing. This is a plausible engine-level match for the historical observation, **not evidence that this exact RM package is fixed or that every observed log has that cause**. The pinned export remains the official 4.3 runtime.

Official references: [Godot 4.3 command-line flags](https://docs.godotengine.org/en/4.3/tutorials/editor/command_line_tutorial.html), [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). Godot recommends headless mode in CI without GPU access; ordinary hosted runner success must not be described as a user's Windows graphics test.

Execution results will be attached to the draft PR after the exact Windows job finishes. At initial checkpoint, local tests only cover the portable validator/provenance/isolation logic; Windows runtime has not yet run.
