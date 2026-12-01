#!/usr/bin/env python3
"""Check the current CI Windows ZIP, then launch only its unzipped game on Windows."""
from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path, PureWindowsPath
import platform
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile

from check_godot_probe import validate_output

NAME = "rmuc-tactics-lab-godot-windows-x86_64.exe"
ZIP_NAME = "rmuc-tactics-lab-godot-windows-x86_64.zip"
SIZE_LIMIT = 512 * 1024 * 1024
ENGINE_MARKER = "Godot Engine v4.3.stable"
READY_PROBE = "res://tests/session_safety.gd"
READY_MARKER = "GODOT_SESSION_SAFETY_OK"


def _sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def _expected(checksums: Path, name: str) -> str:
    values = []
    for line in checksums.read_text(encoding="utf-8").splitlines():
        pair = line.split(maxsplit=1)
        if len(pair) == 2 and pair[1].removeprefix("*") == name:
            values.append(pair[0])
    if len(values) != 1 or re.fullmatch(r"[0-9a-fA-F]{64}", values[0]) is None:
        raise ValueError(f"checksum manifest must contain exactly one SHA256 for {name}")
    return values[0].lower()


def inspect_pe(exe: Path) -> tuple[int, int]:
    """Require a PE32+ x64 program and a bounded, nonempty Godot 4.3 PCK section."""
    size = exe.stat().st_size
    with exe.open("rb") as stream:
        dos = stream.read(64)
        if len(dos) != 64 or dos[:2] != b"MZ":
            raise ValueError("not a Windows MZ executable")
        offset = struct.unpack_from("<I", dos, 60)[0]
        if offset < 64 or offset + 24 > size:
            raise ValueError("invalid PE header offset")
        stream.seek(offset)
        header = stream.read(24)
        if header[:4] != b"PE\0\0":
            raise ValueError("missing Windows PE signature")
        machine, sections, _, _, _, optional_size, flags = struct.unpack_from("<HHIIIHH", header, 4)
        if machine != 0x8664 or not (flags & 0x0002) or flags & 0x2000:
            raise ValueError("export is not an x64 Windows executable program")
        if not (1 <= sections <= 96 and 70 <= optional_size <= 4096):
            raise ValueError("invalid PE section or optional-header dimensions")
        table_end = offset + 24 + optional_size + sections * 40
        if table_end > size:
            raise ValueError("truncated PE section table")
        optional = stream.read(optional_size)
        if struct.unpack_from("<H", optional)[0] != 0x20B or struct.unpack_from("<H", optional, 68)[0] not in (2, 3):
            raise ValueError("expected a PE32+ GUI or console subsystem")
        pcks = []
        for _ in range(sections):
            record = stream.read(40)
            if record[:8].rstrip(b"\0") == b"pck":
                length, start = struct.unpack_from("<II", record, 16)
                pcks.append((start, length))
        if len(pcks) != 1:
            raise ValueError("expected one embedded Godot pck section, not a sidecar")
        start, length = pcks[0]
        if length < 24 or start < table_end or start + length > size:
            raise ValueError("invalid embedded Godot pck bounds")
        stream.seek(start)
        # Godot scans the first eight possible starting offsets for alignment.
        initial = stream.read(min(length, 32))
        magic = initial.find(b"GDPC", 0, 11)
        if magic < 0 or magic > 7 or len(initial) < magic + 16:
            raise ValueError("embedded Godot pck header missing")
        format_version, major, minor = struct.unpack_from("<III", initial, magic + 4)
        if format_version != 2 or (major, minor) != (4, 3):
            raise ValueError("embedded pack is not Godot 4.3/PCK v2")
        return start, length


def unpack(archive: Path, checksums: Path, folder: Path) -> Path:
    if archive.name != ZIP_NAME:
        raise ValueError("expected the player-facing Windows ZIP from the current Godot workflow")
    if _sha256(archive) != _expected(checksums, ZIP_NAME):
        raise ValueError("Windows archive SHA256 mismatch")
    exe = folder / NAME
    with zipfile.ZipFile(archive) as zipped:
        entries = zipped.infolist()
        if len(entries) != 1 or entries[0].filename != NAME:
            raise ValueError("archive must contain exactly the single exported executable at its root")
        info = entries[0]
        kind = stat.S_IFMT(info.external_attr >> 16)
        if kind not in (0, stat.S_IFREG) or not 0 < info.file_size <= SIZE_LIMIT:
            raise ValueError("Windows archive member is not a bounded regular file")
        # Stream one exact allowlisted member; never extract an arbitrary archive path.
        with zipped.open(info) as source, exe.open("xb") as target:
            shutil.copyfileobj(source, target, length=1024 * 1024)
    if _sha256(exe) != _expected(checksums, NAME):
        raise ValueError("extracted Windows executable SHA256 mismatch")
    return exe


def isolated_windows_environment(host: dict[str, str], profile: Path) -> dict[str, str]:
    normalized = {key.upper(): value for key, value in host.items()}
    system_root = normalized.get("SYSTEMROOT") or normalized.get("WINDIR")
    if not system_root or not PureWindowsPath(system_root).is_absolute():
        raise ValueError("Windows SystemRoot is required")
    root = PureWindowsPath(system_root)
    dirs = {key: str(profile / name) for key, name in {
        "APPDATA": "roaming", "LOCALAPPDATA": "local", "HOME": "home",
        "USERPROFILE": "user", "TEMP": "temp",
    }.items()}
    for path in dirs.values():
        Path(path).mkdir(parents=True, exist_ok=True)
    return {
        "SystemRoot": str(root), "WINDIR": str(root),
        "PATH": ";".join(map(str, (root / "System32", root))),
        **dirs, "TMP": dirs["TEMP"],
    }


def run_checked(command: list[str], cwd: Path, env: dict[str, str], log_dir: Path,
                label: str, markers: tuple[str, ...], timeout: float) -> None:
    engine_log = log_dir / (label + ".godot.log")
    engine_log.unlink(missing_ok=True)
    log = log_dir / (label + ".process.log")
    args = [*command, "--log-file", str(engine_log)]
    try:
        result = subprocess.run(args, cwd=cwd, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=timeout, check=False)
    except subprocess.TimeoutExpired as error:
        log.write_bytes(error.stdout or b"")
        raise ValueError(f"{label} exceeded the {timeout:g}s process deadline") from error
    log.write_bytes(result.stdout)
    engine = engine_log.read_text(encoding="utf-8", errors="replace") if engine_log.exists() else ""
    received = result.stdout.decode("utf-8", errors="replace") + "\n" + engine
    errors = validate_output(received, result.returncode, markers)
    if errors:
        print(received[-6000:].strip(), file=sys.stderr)
        raise ValueError(f"{label}: " + "; ".join(errors))
    print(f"GODOT_WINDOWS_LAUNCH_STEP_OK {label}", flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("checksums", type=Path)
    parser.add_argument("--logs", type=Path, required=True)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--inspect-only", action="store_true", help="Static ZIP/PE/PCK checks only; no executable launch")
    mode.add_argument("--rendered", action="store_true", help="Also require a real GL Compatibility renderer on this host")
    parser.add_argument("--timeout", type=float, default=45)
    args = parser.parse_args()
    if not 0 < args.timeout <= 180:
        parser.error("--timeout must be in (0, 180] seconds")
    if not args.inspect_only and (sys.platform != "win32" or platform.machine().lower() not in {"amd64", "x86_64"}):
        parser.error("a native x64 Windows host is required for launch; use --inspect-only elsewhere")
    logs = args.logs.resolve()
    logs.mkdir(parents=True, exist_ok=True)
    try:
        with tempfile.TemporaryDirectory(prefix="rm-windows-acceptance-") as temp:
            workspace = Path(temp).resolve()
            extracted = workspace / "extracted"
            extracted.mkdir()
            exe = unpack(args.archive, args.checksums, extracted)
            pck_offset, pck_size = inspect_pe(exe)
            print(f"GODOT_WINDOWS_ARTIFACT_OK pe=x86_64 offset={pck_offset} pck_bytes={pck_size}", flush=True)
            if args.inspect_only:
                print("GODOT_WINDOWS_INSPECT_ONLY: no Windows runtime was executed", flush=True)
                return 0
            env = isolated_windows_environment(dict(os.environ), workspace / "profile")
            if shutil.which("godot", path=env["PATH"]) or shutil.which("godot4", path=env["PATH"]):
                raise ValueError("restricted Windows system PATH unexpectedly contains Godot")
            game = [str(exe), "--audio-driver", "Dummy"]
            # One startup uses the real main entry, not an editor or external script.
            run_checked([*game, "--headless", "--quit-after", "30"], extracted, env, logs,
                        "main-headless", (ENGINE_MARKER,), args.timeout)
            # A separate bundled probe instantiates that same main scene, checks
            # the delayed idle state, explicit Start, pause and controlled reset.
            run_checked([*game, "--headless", "--fixed-fps", "60", "--script", READY_PROBE],
                        extracted, env, logs, "ready-probe", (ENGINE_MARKER, READY_MARKER), args.timeout)
            print("GODOT_WINDOWS_RUNTIME_OK startup=headless canonical_scene=ready", flush=True)
            if args.rendered:
                run_checked([*game, "--rendering-method", "gl_compatibility", "--quit-after", "60"],
                            extracted, env, logs, "main-rendered", (ENGINE_MARKER, "OpenGL API"), args.timeout)
                print("GODOT_WINDOWS_RENDERER_OK mode=GLCompatibility", flush=True)
    except (OSError, RuntimeError, ValueError, zipfile.BadZipFile) as error:
        print(f"GODOT_WINDOWS_ACCEPTANCE_FAIL: {error}", file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
