#!/usr/bin/env python3
"""Install and launch the exact ARM64 preview APK on an explicit adb device."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import time

from check_android_artifact import EXPECTED_ABI, PACKAGE
from release.release_assets import hash_file

BRIEFING = "RM_ANDROID_BRIEFING_READY"
BANNER = re.compile(r"^Godot Engine v4\.3\.stable\.official\.[\da-f]+(?: |$)")
GAME_ACTIVITY = re.compile(re.escape(PACKAGE) + r"/[.A-Za-z][.A-Za-z0-9_]*")
INSTALL_PATH = re.compile(r"package:(/data/app/(?:[A-Za-z0-9_~+=-][A-Za-z0-9_.~+=-]*/)+base\.apk)")
GODOT_LOG_LINE = re.compile(r"^[A-Z]/godot\s*\(\s*\d+\): (.*)", re.IGNORECASE)
GAME_ERROR = re.compile(
    r"^(?:(?:SCRIPT |USER )?ERROR:|USER WARNING: shader failed)|"
    r"ObjectDB instances leaked|resources still in use at exit", re.IGNORECASE,
)
CRASH_LINE = re.compile(r"^F/|^E/AndroidRuntime\s*\(\s*\d+\): FATAL EXCEPTION|Fatal signal")
TOP_ACTIVITY = re.compile(r"^\s*(?:topResumedActivity=|mResumedActivity:|ResumedActivity:)")


class RuntimeFailure(Exception):
    pass


def launcher_from(output: str) -> str:
    components = [line for line in output.splitlines() if GAME_ACTIVITY.fullmatch(line)]
    if len(components) != 1:
        raise RuntimeFailure("could not resolve one game launcher activity")
    return components[0]


def parse_package_path(output: str) -> str:
    match = INSTALL_PATH.fullmatch(output.strip())
    if match is None:
        raise RuntimeFailure("expected a single installed base APK from Package Manager")
    return match[1]


def visible_game(activity_dump: str, surface_dump: str, launcher: str) -> bool:
    # Only inspect the current foreground activity and a real game SurfaceView.
    front = [line for line in activity_dump.splitlines() if TOP_ACTIVITY.match(line)]
    top = [line for line in front if line.lstrip().startswith("topResumedActivity=")]
    surface_prefix = f"SurfaceView[{launcher}]"
    return any(launcher + " " in line for line in (top or front)) and any(
        line.startswith(surface_prefix) for line in surface_dump.splitlines()
    )


def inspect_log(log: str) -> tuple[bool, str | None, list[str]]:
    messages = [m[1] for line in log.splitlines() if (m := GODOT_LOG_LINE.match(line))]
    renderer = next((line for line in messages if line.startswith("OpenGL API OpenGL ES ")), None)
    errors = list(dict.fromkeys(
        [line for line in messages if GAME_ERROR.search(line)]
        + [line for line in log.splitlines() if CRASH_LINE.search(line)]
    ))
    ready = BRIEFING in messages and any(BANNER.match(line) for line in messages)
    return ready, renderer, errors


def screen_size(data: bytes) -> tuple[int, int]:
    if (len(data) < 45 or not data.startswith(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR")
            or not data.endswith(b"\x00\x00\x00\x00IEND\xaeB\x60\x82")):
        raise RuntimeFailure("adb did not return a complete PNG")
    width = int.from_bytes(data[16:20], "big")
    height = int.from_bytes(data[20:24], "big")
    if not 0 < height < width:
        raise RuntimeFailure(f"expected landscape screenshot, got {width}x{height}")
    return width, height


class Device:
    def __init__(self, adb: str, serial: str, timeout: float):
        self.command = [adb, "-s", serial]
        self.deadline = time.monotonic() + timeout

    def run(self, *args: str, allowed=(0,)) -> bytes:
        timeout = min(60, self.deadline - time.monotonic())
        if timeout <= 0:
            raise RuntimeFailure("runtime deadline exceeded")
        result = subprocess.run([*self.command, *args], capture_output=True, timeout=timeout)
        if result.returncode not in allowed:
            detail = (result.stdout + result.stderr).decode(errors="replace").strip()
            # ADB succeeds at transport even when Android's package manager rejects install.
            # Preserve the install error (including any signer mismatch) without changing data.
            raise RuntimeFailure(f"adb {args[0]} exited {result.returncode}: {detail[:1000]}")
        return result.stdout

    def text(self, *args: str, allowed=(0,)) -> str:
        return self.run(*args, allowed=allowed).decode(errors="replace").strip()

    def app_pid(self) -> str:
        pid = self.text("shell", "pidof", PACKAGE, allowed=(0, 1))
        return pid if re.fullmatch(r"[1-9][0-9]*", pid) else ""


def verify_launch(device: Device, apk: Path, sha256: str, replace: bool, report: dict, out: Path) -> None:
    if hash_file(apk) != sha256:
        raise RuntimeFailure("APK does not match the supplied SHA-256")
    if device.text("get-state") != "device" or device.text("shell", "getprop", "sys.boot_completed") != "1":
        raise RuntimeFailure("selected Android device is not connected and fully booted")
    properties = {
        name: device.text("shell", "getprop", name)
        for name in ("ro.build.version.sdk", "ro.build.fingerprint", "ro.kernel.qemu",
                     "ro.product.cpu.abilist", "ro.dalvik.vm.native.bridge")
    }
    report["device"] = properties
    if EXPECTED_ABI not in properties["ro.product.cpu.abilist"].split(","):
        raise RuntimeFailure("device does not advertise support for the ARM64-only APK")
    existing = device.text("shell", "cmd", "package", "path", PACKAGE, allowed=(0, 1))
    if existing:
        parse_package_path(existing)
        if not replace:
            raise RuntimeFailure("game is already installed; --replace is required to preserve and reuse this installation")
    elif replace:
        raise RuntimeFailure("--replace requires an existing game installation")
    report["operation"] = "replace_in_place" if replace else "fresh_install"
    options = ["-r"] if replace else []
    install = device.text("install", "--no-streaming", *options, str(apk))
    (out / "install.log").write_text(install + "\n", encoding="utf-8")
    if "Success" not in install.splitlines():
        raise RuntimeFailure(f"package manager did not confirm install: {install}")
    installed = parse_package_path(device.text("shell", "cmd", "package", "path", PACKAGE))
    installed_digest = device.text("shell", "sha256sum", installed).split()
    if installed_digest != [sha256, installed]:
        raise RuntimeFailure("installed base APK does not match the verified local file")
    pkg = device.text("shell", "dumpsys", "package", PACKAGE)
    abi = re.search(r"(?m)^\s+primaryCpuAbi=(\S+)$", pkg)
    if abi is None or abi[1] != EXPECTED_ABI:
        raise RuntimeFailure("Package Manager did not select the expected ARM64 ABI")
    report["installed_sha256"] = sha256
    report["installed_abi"] = abi[1]

    launcher = launcher_from(device.text(
        "shell", "cmd", "package", "resolve-activity", "--brief",
        "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", PACKAGE,
    ))
    report["launcher"] = launcher
    launch = device.text(
        "shell", "am", "start", "-a", "android.intent.action.MAIN",
        "-c", "android.intent.category.LAUNCHER", "-n", launcher,
    )
    (out / "launch.log").write_text(launch + "\n", encoding="utf-8")
    if not launch.startswith("Starting: Intent") or re.search(r"(?m)^\s*(?:Error|Exception|Warning)\b", launch):
        raise RuntimeFailure("Activity Manager did not dispatch the launcher")
    # Verify readiness ourselves. Waiting inside am start -W can stall on a stale Android task.

    pid = ""
    stable_since = None
    while time.monotonic() < device.deadline:
        current = device.app_pid()
        if pid and current != pid:
            raise RuntimeFailure("game process exited or restarted during startup")
        pid = current
        if pid:
            log = device.text("logcat", "-d", "-b", "main", "-b", "crash", f"--pid={pid}", "-v", "brief")
            (out / "game.log").write_text(log + "\n", encoding="utf-8")
            ready, renderer, errors = inspect_log(log)
            if errors:
                # Preserve the graphics failure even if Android accepted the Activity start.
                report["engine_errors"] = errors
                raise RuntimeFailure(f"engine startup failed: {errors[0]}")
            foreground = False
            if ready and renderer:
                # These raw dumps may mention background programs. Save only the game log.
                foreground = visible_game(
                    device.text("shell", "dumpsys", "activity", "activities"),
                    device.text("shell", "dumpsys", "SurfaceFlinger", "--list"),
                    launcher,
                )
            if foreground:
                now = time.monotonic()
                if stable_since is None:
                    stable_since = now
                elif now - stable_since >= 1:
                    screenshot = device.run("exec-out", "screencap", "-p")
                    width, height = screen_size(screenshot)
                    if device.app_pid() != pid:
                        raise RuntimeFailure("game process exited while capturing the briefing")
                    (out / "briefing.png").write_bytes(screenshot)
                    report.update(renderer=renderer, screen_size=[width, height])
                    return
            else:
                stable_since = None
        time.sleep(0.25)
    raise RuntimeFailure("timed out waiting for the game briefing and its foreground surface")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial", required=True, help="adb device serial (emulator or opted-in physical device)")
    parser.add_argument("--apk", type=Path, required=True)
    parser.add_argument("--sha256", required=True, help="Expected SHA-256 for the unmodified APK")
    parser.add_argument("--output", type=Path, required=True, help="New directory for the report and app-scoped evidence")
    parser.add_argument("--timeout", type=int, default=90, help="Maximum runtime check duration in seconds")
    parser.add_argument("--replace", action="store_true", help="Update an existing same-signed installation without clearing it")
    args = parser.parse_args(argv)
    digest = args.sha256.lower()
    if not re.fullmatch(r"[0-9a-f]{64}", digest) or args.timeout <= 0 or not args.serial or args.serial.startswith("-"):
        parser.error("expected a SHA-256 digest, positive timeout and a device serial")
    try:
        args.output.mkdir(parents=True)
    except OSError as error:
        parser.exit(1, f"ANDROID_RUNTIME_FAIL: {error}\n")
    report = {"schema": 1, "result": "failed", "package": PACKAGE, "expected_sha256": digest}
    try:
        verify_launch(Device(args.adb, args.serial, args.timeout), args.apk.absolute(), digest, args.replace,
                      report, args.output)
        report["result"] = "passed_debug_preview_launch"
        print(f"ANDROID_RUNTIME_OK abi={EXPECTED_ABI} operation={report['operation']}")
        return 0
    except (OSError, RuntimeFailure, ValueError, subprocess.SubprocessError) as error:
        report["error"] = str(error)
        print(f"ANDROID_RUNTIME_FAIL: {error}")
        return 1
    finally:
        (args.output / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    raise SystemExit(main())
