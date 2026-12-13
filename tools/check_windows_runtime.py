#!/usr/bin/env python3
"""Run the exact Godot bundle executable headlessly on Windows and retain diagnostics."""
from __future__ import annotations

import argparse
import os
import json
from pathlib import Path
import platform
import re
import shutil
import stat
import subprocess
import tempfile
import time
import zipfile

from check_godot_probe import ANSI_ESCAPE, validate_output
from release.release_assets import hash_file, verify_godot_bundle

EXE = "rmuc-tactics-lab-godot-windows-x86_64.exe"
ARCHIVE = "rmuc-tactics-lab-godot-windows-x86_64.zip"
BANNER = re.compile(r"(?m)^Godot Engine v4\.3\.stable\.official\.[0-9a-f]+(?: |$)")
ENGINE_FAILURE = re.compile(
    r"(?im)^\s*(?:USER ERROR:|FATAL\b|CrashHandlerException:)|"
    r"ObjectDB instances leaked|resources still in use at exit"
)
CASES = {
    "plain-start": ("", ""),
    "second-plain-start": ("", ""),
    "keyboard-focus": ("res://tests/training/keyboard_focus_smoke.gd", "DRIVING_KEYBOARD_FOCUS_OK"),
    "free-practice": ("res://tests/training/free_practice_smoke.gd", "DRIVING_FREE_PRACTICE_OK"),
    "concurrent-records": ("res://tests/training/concurrent_records.gd", "DRIVING_CONCURRENT_RECORDS_OK"),
}


def stage_windows_executable(bundle: Path, destination: Path) -> dict[str, str]:
    checksums = verify_godot_bundle(bundle)
    reference = bundle / EXE
    exe_hash = checksums[EXE]
    with zipfile.ZipFile(bundle / ARCHIVE) as archive:
        items = archive.infolist()
        if len(items) != 1 or items[0].filename != EXE or items[0].file_size != reference.stat().st_size:
            raise ValueError("Windows ZIP must contain exactly one matching game executable")
        member = items[0]
        unix_type = stat.S_IFMT(member.external_attr >> 16) if member.create_system == 3 else 0
        if unix_type not in (0, stat.S_IFREG) or member.flag_bits & 1 or member.external_attr & 0x10:
            raise ValueError("Windows ZIP executable must be a regular, unencrypted file")
        # Extract to our own exact temporary path. Never extract archive-provided paths.
        with archive.open(member) as source, destination.open("xb") as out:
            shutil.copyfileobj(source, out)
    if hash_file(destination) != exe_hash:
        raise ValueError("Windows ZIP executable differs from the same-run standalone executable")
    return {"exe_sha256": exe_hash, "zip_sha256": checksums[ARCHIVE]}


def inspect_logs(stdout: str, engine_log: str, exit_code: int, marker: str) -> list[str]:
    combined = ANSI_ESCAPE.sub("", stdout + "\n" + engine_log)
    failures = validate_output(combined, exit_code, ())
    if not BANNER.search(combined):
        failures.append("official Godot 4.3 startup banner missing")
    if not engine_log.strip():
        failures.append("engine log missing or empty")
    if ENGINE_FAILURE.search(combined):
        failures.append("engine reports an error, crash or resource leak")
    if marker and not re.search(r"(?m)^" + re.escape(marker) + r" checks=[1-9][0-9]* failures=0\s*$", combined):
        failures.append(f"packaged probe marker missing: {marker}")
    return failures


def fresh_environment(profile: Path, scripted: bool) -> dict[str, str]:
    # Godot 4.3 on Windows reads APPDATA for user:// and LOCALAPPDATA for cache.
    allowed = {"SYSTEMROOT", "WINDIR", "COMSPEC", "PATH", "PATHEXT", "PROCESSOR_ARCHITECTURE"}
    env = {name: value for name, value in os.environ.items() if name.upper() in allowed}
    for variable, directory in {"APPDATA": "appdata", "LOCALAPPDATA": "local",
                                "USERPROFILE": "home", "HOME": "home",
                                "TEMP": "temp", "TMP": "temp"}.items():
        path = profile / directory
        path.mkdir(parents=True, exist_ok=True)
        env[variable] = str(path.resolve())
    if scripted:
        env["RM_HEADLESS_SMOKE"] = "1"
    return env


def run_case(executable: Path, temp: Path, report: Path, name: str, timeout: int) -> dict:
    script, marker = CASES[name]
    raw = report / name
    raw.mkdir()
    profile = temp / name
    env = fresh_environment(profile, bool(script))
    engine = raw / "engine.log"
    arguments = ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--log-file", str(engine)]
    arguments += ["--script", script] if script else ["--quit-after", "120"]
    stdout, status, problems = "", None, []
    start = time.monotonic()
    try:
        proc = subprocess.run([str(executable), *arguments], cwd=profile, env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              timeout=timeout, encoding="utf-8", errors="replace")
        stdout, status = proc.stdout, proc.returncode
    except subprocess.TimeoutExpired as error:
        data = error.stdout or b""
        stdout = data.decode("utf-8", errors="replace") if isinstance(data, bytes) else data
        problems.append(f"runtime deadline exceeded after {timeout}s")
    except OSError as error:
        problems.append(f"could not launch Windows executable: {error}")
    (raw / "stdout.log").write_text(stdout, encoding="utf-8")
    engine_log = engine.read_text(encoding="utf-8", errors="replace") if engine.is_file() else ""
    problems.extend(inspect_logs(stdout, engine_log, status if status is not None else -1, marker))
    return {"name": name, "exit_code": status, "elapsed_seconds": round(time.monotonic() - start, 2),
            "issues": problems, "status": "failed" if problems else "passed"}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle", type=Path, required=True, help="Same-run Godot Actions artifact directory")
    parser.add_argument("--output", type=Path, required=True, help="New directory for logs and JSON")
    parser.add_argument("--timeout", type=int, default=75, help="Seconds allowed per probe")
    args = parser.parse_args(argv)
    if args.timeout <= 0:
        parser.error("timeout must be positive")
    report = {
        "schema": 1, "status": "failed", "mode": "windows_headless_only",
        "os": platform.platform(), "runner_image": os.environ.get("ImageOS"),
        "runner_image_version": os.environ.get("ImageVersion"),
        "github_run_id": os.environ.get("GITHUB_RUN_ID"), "built_commit": os.environ.get("GITHUB_SHA"),
        "artifact_id": os.environ.get("GODOT_ARTIFACT_ID"), "cases": [],
    }
    out = args.output.absolute()
    try:
        out.mkdir(parents=True)
    except OSError as error:
        parser.exit(1, f"WINDOWS_RUNTIME_FAIL: {error}\n")
    try:
        if os.name != "nt":
            raise ValueError("this runtime probe requires Windows")
        with tempfile.TemporaryDirectory(prefix="rm-windows-qa-") as tmp:
            temp = Path(tmp).resolve()
            exe = temp / EXE
            report["provenance"] = stage_windows_executable(args.bundle.absolute(), exe)
            for name in CASES:
                report["cases"].append(run_case(exe, temp, out, name, args.timeout))
        if all(case["status"] == "passed" for case in report["cases"]):
            report["status"] = "passed_headless_only"
    except (OSError, RuntimeError, ValueError, zipfile.BadZipFile) as error:
        report["error"] = str(error)
    finally:
        (out / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "passed_headless_only" else 1


if __name__ == "__main__":
    raise SystemExit(main())
