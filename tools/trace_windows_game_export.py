#!/usr/bin/env python3
"""Record identical Windows launcher workloads with file and process logs."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from time import monotonic

from check_windows_game_export import (
    ENGINE_MARKER, READY_MARKER, READY_PROBE, inspect_pe,
    isolated_windows_environment, run_checked, unpack,
)

WORKLOADS = (
    ("main-headless", ("--headless", "--quit-after", "30"), (ENGINE_MARKER,)),
    ("ready-probe", ("--headless", "--fixed-fps", "60", "--script", READY_PROBE), (ENGINE_MARKER, READY_MARKER)),
    ("main-rendered", ("--rendering-method", "gl_compatibility", "--quit-after", "60"),
     (ENGINE_MARKER, "OpenGL API")),
)


def file_error_log(directory: Path, label: str) -> bool:
    # A GUI-subsystem executable may only forward an error to Godot's file
    # logger, where native errors may have an additional "USER" prefix.
    engine_log = directory / (label + ".godot.log")
    if not engine_log.exists():
        return False
    content = engine_log.read_text(encoding="utf-8", errors="replace")
    return bool(re.search(r"(?m)^\s*USER ERROR:", content))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("template", choices=["official-before", "official-after", "msvc-nolto", "mingw-nolto"])
    parser.add_argument("archive", type=Path)
    parser.add_argument("checksums", type=Path)
    parser.add_argument("--logs", type=Path, required=True)
    parser.add_argument("--repeat", type=int, choices=(1, 2), default=1)
    parser.add_argument("--observe", action="store_true", help="Record failures without blocking a comparison build")
    args = parser.parse_args()
    if sys.platform != "win32":
        parser.error("native Windows is required")
    logs = args.logs.resolve()
    logs.mkdir(parents=True, exist_ok=True)
    probe_file = Path(__file__).resolve().parents[1] / "godot/tests/session_safety.gd"
    workload_description = json.dumps(WORKLOADS, ensure_ascii=True, separators=(",", ":")).encode()
    probe_sha = hashlib.sha256(probe_file.read_bytes()).hexdigest()
    fingerprint = hashlib.sha256(workload_description + probe_sha.encode()).hexdigest()
    outcomes = []
    required_failed = False
    with tempfile.TemporaryDirectory(prefix="rm-template-observation-") as temp:
        work = Path(temp)
        extracted = work / "extracted"
        extracted.mkdir()
        exe = unpack(args.archive, args.checksums, extracted)
        pck_offset, pck_size = inspect_pe(exe)
        with exe.open("rb") as stream:
            exe_sha = hashlib.file_digest(stream, "sha256").hexdigest()
        print(f"WINDOWS_TEMPLATE_ID label={args.template} executable_sha={exe_sha} workload_sha={fingerprint} ready_probe_sha={probe_sha} pck={pck_offset}+{pck_size}", flush=True)
        for trial in range(1, args.repeat + 1):
            for mode, flags, markers in WORKLOADS:
                label = f"{args.template}-{trial}-{mode}"
                env = isolated_windows_environment(dict(os.environ), work / label)
                started = monotonic()
                failure = ""
                try:
                    run_checked([str(exe), "--audio-driver", "Dummy", *flags], extracted,
                                env, logs, label, markers, timeout=35)
                    if file_error_log(logs, label):
                        failure = "Godot file log contains USER ERROR"
                except (OSError, ValueError) as error:
                    failure = str(error)
                passed = not failure
                outcomes.append({"trial": trial, "mode": mode, "passed": passed, "detail": failure})
                if mode != "main-rendered" and not passed:
                    required_failed = True
                print(f"WINDOWS_TEMPLATE_OBSERVATION {label} {'PASS' if passed else 'FAIL'} seconds={monotonic() - started:.3f} {failure}", flush=True)
    (logs / f"{args.template}.json").write_text(json.dumps({
        "label": args.template, "executable_sha": exe_sha, "workload_sha": fingerprint,
        "ready_probe_sha": probe_sha, "outcomes": outcomes,
    }, indent=2) + "\n", encoding="utf-8")
    if required_failed and not args.observe:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
