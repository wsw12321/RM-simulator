# Windows x64 release acceptance

The Godot workflow has an **opt-in native Windows** job. The branch
`work/windows-startup-qa-1201` also runs it automatically as an isolated QA
branch. On a branch where the workflow can be run manually, select **Run workflow**
and enable `verify_windows`. Enable `verify_windows_window` as well only if
you want to require a working GL Compatibility window on that runner.
Ordinary PRs, default-branch pushes and release tags do not run this optional job.

The verifier operates on the **existing player Windows ZIP uploaded by this
same workflow run**, not the editor or an alternate build. It checks both SHA-256
entries, extracts the one allowed executable, and verifies the native x64
PE and embedded Godot 4.3 PCK. In a clean temporary working directory, with
only Windows system paths and separate profile/temp folders, it starts:

1. The normal exported main entry, headless, for a bounded number of frames.
2. The bundled native main-scene probe, which checks the idle Ready state,
   explicit Start, pause and safe reset.
3. Only on request, the normal main entry with GL Compatibility enabled.

The job waits for each process, checks exit codes and captures both process
and Godot log output. Engine/script errors or missing success markers fail
the job. Logs upload separately and are not part of the player ZIP. Python
runs the QA wrapper; **players only need to unzip and run the EXE**.

To repeat with an existing artifact bundle on Windows x64, from the repository:

```powershell
python tools/check_windows_game_export.py path/to/rmuc-tactics-lab-godot-windows-x86_64.zip path/to/SHA256SUMS.txt --logs path/to/qa-logs
```

On another host add `--inspect-only` to validate the archive format and hashes.
This does **not** certify Windows startup. `GODOT_WINDOWS_RUNTIME_OK` is the
native headless acceptance marker; `GODOT_WINDOWS_RENDERER_OK` is separate and
requires the requested graphics context. Neither claims physical controller,
GPU-driver, SmartScreen, or antivirus coverage.

References: [GitHub manual workflow runs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
and [Godot 4.3 release command-line switches](https://docs.godotengine.org/en/4.3/tutorials/editor/command_line_tutorial.html).
