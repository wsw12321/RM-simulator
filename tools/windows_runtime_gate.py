#!/usr/bin/env python3
"""Read-only Windows headless QA of the exact #32 Actions package, not a rebuild.

Never converts a logged engine error into success just because the EXE exits 0.
This is NOT a display-driver, Windows GPU, handset or production-release gate.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import time
import zipfile
from pathlib import Path

REPO = "wsw12321/RM-simulator"
COMMIT = "ff70ceeafc97e800471a1c6f88609ba3e77f0638"
RUN_ID = 46911184659
ARTIFACT_ID = 15620088633
ARTIFACT_NAME = "rmuc-tactics-lab-godot-1"
ARTIFACT_DIGEST = "sha256:59b041604482d7ccbb308f702829b56ccdeacea70825876138050ffa207230db"
EXE = "rmuc-tactics-lab-godot-windows-x86_64.exe"
ZIP = "rmuc-tactics-lab-godot-windows-x86_64.zip"
PINNED = {
    EXE: "7738a5b1871528135a857d9112ce6f54dfe6fa86210277c3836881eefe4e3b51",
    ZIP: "112a8aaf1051d8d8568cfefb008d40a1c0a58622f240fe9f0b7616af76194dac",
}
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
ERROR = re.compile(r"^\s*(?:(?:SCRIPT|USER)\s+)?ERROR:|\bFATAL(?:\s+ERROR)?\b", re.M)
LEAK = re.compile(r"ObjectDB instances leaked|resources still in use at exit", re.I)
BANNER = re.compile(r"Godot Engine v4\.3\.stable\.official")
CASES = (
    ("main-first-launch", ["--quit-after", "120", "--fixed-fps", "60"], None),
    ("main-second-launch", ["--quit-after", "120", "--fixed-fps", "60"], None),
    ("packaged-keyboard-focus", ["--script", "res://tests/training/keyboard_focus_smoke.gd", "--fixed-fps", "60"], "DRIVING_KEYBOARD_FOCUS_OK"),
    ("packaged-free-practice", ["--script", "res://tests/training/free_practice_smoke.gd", "--fixed-fps", "60"], "DRIVING_FREE_PRACTICE_OK"),
)


def sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify_metadata(metadata: dict) -> None:
    workflow = metadata.get("workflow_run") or {}
    expected = {
        "id": ARTIFACT_ID, "name": ARTIFACT_NAME,
        "expired": False, "digest": ARTIFACT_DIGEST,
    }
    for key, value in expected.items():
        if metadata.get(key) != value:
            raise ValueError(f"artifact metadata mismatch: {key}")
    if workflow.get("id") != RUN_ID or workflow.get("head_sha") != COMMIT:
        raise ValueError("artifact does not belong to the pinned source/run")
    if workflow.get("repository_id") != 1446695049 or workflow.get("head_repository_id") != 1446695049:
        raise ValueError("artifact is from a different repository")


def verify_package(directory: Path, metadata: dict) -> dict:
    verify_metadata(metadata)
    manifest = directory / "SHA256SUMS.txt"
    if manifest.is_symlink() or not manifest.is_file() or manifest.stat().st_size > 8192:
        raise ValueError("missing or excessive checksum manifest")
    sums: dict[str, str] = {}
    for line in manifest.read_text(encoding="utf-8").splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})  ([a-zA-Z0-9_.-]+)", line)
        if not match or match[2] in sums:
            raise ValueError("invalid or duplicate checksum manifest entry")
        sums[match[2]] = match[1]
    for filename, digest in PINNED.items():
        path = directory / filename
        if path.is_symlink() or not path.is_file() or path.stat().st_size > 100_000_000:
            raise ValueError(f"missing, linked or excessive payload: {filename}")
        if sums.get(filename) != digest or sha256(path) != digest:
            raise ValueError(f"pinned payload mismatch: {filename}")
    with zipfile.ZipFile(directory / ZIP) as package:
        entries = package.infolist()
        if len(entries) != 1 or entries[0].filename != EXE:
            raise ValueError("Windows ZIP has unexpected paths or duplicate members")
        if entries[0].file_size != (directory / EXE).stat().st_size:
            raise ValueError("Windows ZIP/executable size mismatch")
        with package.open(entries[0]) as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if digest != PINNED[EXE]:
            raise ValueError("Windows ZIP executable mismatch")
    return {"executable_sha256": PINNED[EXE], "windows_zip_sha256": PINNED[ZIP],
            "metadata_archive_digest": ARTIFACT_DIGEST,
            "archive_download_note": "actions/download-artifact transports the archive; this harness strictly hashes both Windows payloads"}


def classify(output: str, returncode: int | None, timed_out: bool,
             marker: str | None, *, log_present: bool) -> list[str]:
    text = ANSI.sub("", output)
    failures = []
    if timed_out:
        failures.append("runtime deadline exceeded")
    if returncode != 0:
        failures.append(f"process exit was {returncode!r}, expected zero")
    if not log_present:
        failures.append("engine log file missing or empty")
    if not BANNER.search(text):
        failures.append("pinned Godot 4.3 official startup banner missing")
    if ERROR.search(text):
        failures.append("engine/script error recorded (even if exit is zero)")
    if LEAK.search(text):
        failures.append("engine reports shutdown object/resource leakage")
    if marker and not re.search(r"^" + re.escape(marker) + r"(?:\s|$)", text, re.M):
        failures.append(f"packaged probe completion marker missing: {marker}")
    return failures


def isolated_environment(root: Path, *, scripted: bool) -> dict[str, str]:
    # Do not hand any CI tokens or inherited GODOT/RM controls to the game.
    allowed = ("SystemRoot", "WINDIR", "COMSPEC", "PATHEXT", "PATH", "PROCESSOR_ARCHITECTURE")
    env = {key: os.environ[key] for key in allowed if key in os.environ}
    paths = {"APPDATA": "roaming", "LOCALAPPDATA": "local", "USERPROFILE": "profile",
             "HOME": "profile", "TEMP": "temp", "TMP": "temp"}
    for key, relative in paths.items():
        path = root / relative
        path.mkdir(parents=True, exist_ok=True)
        env[key] = str(path.resolve())
    if scripted:
        env["RM_HEADLESS_SMOKE"] = "1"
    return env


def run_case(executable: Path, out: Path, name: str, args: list[str],
             marker: str | None, timeout: float) -> dict:
    directory = out / name
    directory.mkdir()
    engine_log = directory / "engine.log"
    env = isolated_environment(directory / "userdata", scripted=marker is not None)
    command = [str(executable), "--headless", "--audio-driver", "Dummy", "--log-file", str(engine_log), *args]
    started = time.monotonic()
    process = subprocess.Popen(command, cwd=directory, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    timed_out = False
    try:
        stdout, _ = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        # A deadline is always a failed case, never a successful "quit".
        if os.name == "nt":
            subprocess.run(["taskkill.exe", "/PID", str(process.pid), "/T", "/F"], stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT, check=False, timeout=15)
        else:
            process.kill()
        stdout, _ = process.communicate(timeout=10)
    output = stdout.decode("utf-8", errors="replace")
    (directory / "stdout.log").write_text(output, encoding="utf-8")
    logfile = engine_log.read_text(encoding="utf-8", errors="replace") if engine_log.is_file() else ""
    combined = output + "\n" + logfile
    failures = classify(combined, process.returncode, timed_out, marker, log_present=bool(logfile.strip()))
    return {"name": name, "command_arguments": command[1:], "returncode": process.returncode,
            "timed_out": timed_out, "elapsed_seconds": round(time.monotonic() - started, 3),
            "status": "failed" if failures else "passed", "failures": failures,
            "warnings": [line for line in ANSI.sub("", logfile).splitlines() if "WARNING:" in line],
            "engine_log": f"{name}/engine.log", "stdout_log": f"{name}/stdout.log"}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifact", required=True, type=Path)
    parser.add_argument("--metadata", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path, help="New empty report directory outside source/payload")
    args = parser.parse_args(argv)
    artifact = args.artifact.resolve()
    output = args.output.resolve()
    if output.exists():
        parser.error("output must be new, so no old log can count as current evidence")
    output.mkdir(parents=True)
    report = {"schema": 1, "source_commit": COMMIT, "source_run": RUN_ID,
              "artifact_id": ARTIFACT_ID, "repository": REPO, "platform": platform.platform(),
              "python": platform.python_version(), "runner_image": os.environ.get("ImageOS"),
              "runner_image_version": os.environ.get("ImageVersion"),
              "graphics": "NOT_TESTED: headless only; no display/GPU/Windows-user certification",
              "package_rebuilt": False, "status": "failed", "cases": []}
    try:
        metadata = json.loads(args.metadata.read_text(encoding="utf-8-sig"))
        report["provenance"] = verify_package(artifact, metadata)
        if os.name != "nt":
            raise RuntimeError("the Windows runtime gate must actually run on Windows")
        # No project.godot, editor cache or modified script beside this byte-identical executable.
        payload = output / "payload"
        payload.mkdir()
        exe = payload / EXE
        shutil.copyfile(artifact / EXE, exe)
        if sha256(exe) != PINNED[EXE]:
            raise ValueError("payload copy checksum mismatch")
        for name, arguments, marker in CASES:
            report["cases"].append(run_case(exe, output, name, arguments, marker, 75.0))
        if all(case["status"] == "passed" for case in report["cases"]):
            report["status"] = "passed_headless_only"
    except Exception as error:
        report["infrastructure_error"] = f"{type(error).__name__}: {error}"
    finally:
        (output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        lines = ["# Exact Windows package: headless runtime QA", "", f"Status: **{report['status']}**", "",
                 "This is not Windows graphical compatibility or approval to publish a Release.", "",
                 f"Source `{COMMIT}` / run `{RUN_ID}` / artifact `{ARTIFACT_ID}`.", ""]
        for case in report["cases"]:
            lines.append(f"- {case['name']}: {case['status']}; process exit {case['returncode']}")
            lines.extend(f"  - {failure}" for failure in case["failures"])
        if report.get("infrastructure_error"):
            lines += ["", "Infrastructure/provenance failure: " + report["infrastructure_error"]]
        lines += ["", "The process and engine logs are preserved. Error lines are not suppressed."]
        (output / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(json.dumps({"status": report["status"], "cases": report["cases"]}, ensure_ascii=False))
    return 0 if report["status"] == "passed_headless_only" else 1


if __name__ == "__main__":
    raise SystemExit(main())
