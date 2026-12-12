#!/usr/bin/env python3
"""Run a Godot probe with a deadline and fail on engine/script errors.

Godot may report a script error yet return zero from --quit/--quit-after, so a
successful subprocess is necessary but not sufficient. This wrapper preserves
its complete log and requires every explicitly requested success marker.
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import Sequence

ERROR_LINE = re.compile(r"^\s*(?:SCRIPT\s+)?ERROR:", re.MULTILINE)
ANSI_ESCAPE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


def validate_output(output: str, returncode: int, markers: Sequence[str]) -> list[str]:
    plain = ANSI_ESCAPE.sub("", output)
    failures: list[str] = []
    if returncode != 0:
        failures.append(f"Godot exited with status {returncode}")
    if ERROR_LINE.search(plain):
        failures.append("Godot emitted an engine or script error")
    for marker in markers:
        if marker not in plain:
            failures.append(f"Missing success marker: {marker}")
    return failures


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--project", type=Path, default=Path("godot"))
    parser.add_argument("--standalone", action="store_true", help="Run an export with its embedded project")
    parser.add_argument("--graphical", action="store_true", help="Use the active display and renderer")
    entry = parser.add_mutually_exclusive_group(required=True)
    entry.add_argument("--script")
    entry.add_argument("--scene")
    entry.add_argument("--import-only", action="store_true")
    parser.add_argument("--expect", action="append", default=[])
    parser.add_argument("--timeout", type=float, default=60.0)
    parser.add_argument("--frames", type=int, help="Quit a scene after this many rendered frames")
    parser.add_argument("--fixed-fps", type=int, help="Use a fixed simulation clock for long physics probes (not a real-time pacing measurement)")
    args = parser.parse_args(argv)
    if args.fixed_fps is not None and (args.fixed_fps <= 0 or args.import_only):
        parser.error("--fixed-fps requires a positive rate and a runnable script/scene")
    if args.timeout <= 0 or (args.frames is not None and args.frames <= 0):
        parser.error("timeout and frame count must be positive")
    if args.import_only and (args.standalone or args.graphical):
        parser.error("--import-only requires the headless editor")
    command = [args.godot]
    if not args.graphical:
        command.append("--headless")
    if not args.standalone:
        command += ["--path", str(args.project)]
    command += ["--audio-driver", "Dummy"]
    if args.import_only:
        command += ["--editor", "--quit"]
    else:
        command += ["--script", args.script] if args.script else ["--scene", args.scene]
    if args.fixed_fps is not None:
        command += ["--fixed-fps", str(args.fixed_fps)]
    if args.frames is not None:
        command += ["--quit-after", str(args.frames)]
    environment = dict(os.environ)
    if args.graphical:
        environment.pop("RM_HEADLESS_SMOKE", None)
    else:
        environment["RM_HEADLESS_SMOKE"] = "1"
    try:
        result = subprocess.run(command, env=environment, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, timeout=args.timeout,
                                check=False)
    except subprocess.TimeoutExpired as error:
        output = error.stdout or ""
        print(output.decode(errors="replace") if isinstance(output, bytes) else output, end="")
        print(f"GODOT_PROBE_FAIL: timeout after {args.timeout:g}s", file=sys.stderr)
        return 1
    except OSError as error:
        print(f"GODOT_PROBE_FAIL: unable to run Godot: {error}", file=sys.stderr)
        return 1
    print(result.stdout, end="", flush=True)
    failures = validate_output(result.stdout, result.returncode, args.expect)
    for failure in failures:
        print(f"GODOT_PROBE_FAIL: {failure}", file=sys.stderr)
    if failures:
        return 1
    print("GODOT_PROBE_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
