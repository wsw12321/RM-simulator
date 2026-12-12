#!/usr/bin/env python3
"""Build portable Godot desktop/Android artifacts from the checked-out project.

The script deliberately discovers the Godot project and export preset names instead
of assuming a particular repository layout.  This lets the simulator keep its
native C++ tools alongside the game while the game migrates between a root project
and a dedicated `godot/` directory.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from check_godot_probe import validate_output


KNOWN_MARKERS = {
    "qa_smoke.gd": ["GODOT_QA_SMOKE_OK"],
    "scripts/smoke.gd": ["GODOT_GAMEPLAY_OK", "GODOT_SMOKE_OK"],
    "tests/smoke.gd": ["GODOT_RM_SIM_SMOKE_OK"],
}


def project_root(repo: Path) -> Path:
    candidates = [repo / "project.godot", repo / "godot" / "project.godot"]
    candidates += sorted(repo.glob("*/project.godot"))
    for candidate in candidates:
        if candidate.is_file():
            return candidate.parent
    raise SystemExit("Godot project.godot was not found")


def presets(root: Path) -> dict[str, str]:
    cfg = root / "export_presets.cfg"
    if not cfg.is_file():
        raise SystemExit(f"missing export presets: {cfg}")
    current: str | None = None
    result: dict[str, str] = {}
    for line in cfg.read_text(encoding="utf-8").splitlines():
        match = re.fullmatch(r"\[preset\.(\d+)\]", line.strip())
        if match:
            current = match.group(1)
            continue
        if current is None:
            continue
        match = re.match(r'\s*name\s*=\s*"([^"]+)"', line)
        if match:
            result[match.group(1).lower()] = match.group(1)
    return result


def find_preset(names: dict[str, str], *needles: str) -> str:
    for key, value in names.items():
        if all(needle in key for needle in needles):
            return value
    raise SystemExit(f"export preset containing {needles!r} was not found; available: {sorted(names.values())}")


def run(cmd: list[str], *, cwd: Path, markers: list[str] | None = None) -> None:
    print("+", " ".join(cmd), flush=True)
    result = subprocess.run(cmd, cwd=cwd, env={**os.environ, "RM_HEADLESS_SMOKE": "1"},
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding="utf-8", errors="replace", timeout=120)
    print(result.stdout, end="", flush=True)
    failures = validate_output(result.stdout, result.returncode, markers or [])
    if failures:
        raise ValueError("; ".join(failures))


def zip_file(source: Path, destination: Path, *, root_name: str) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        archive.write(source, f"{root_name}/{source.name}")
        readme = source.parent / "QUICKSTART.md"
        if readme.is_file():
            archive.write(readme, f"{root_name}/QUICKSTART.md")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def package(root: Path, output: Path, godot: str, version: str, skip_android: bool) -> list[str]:
    names = presets(root)
    linux_preset = find_preset(names, "linux")
    windows_preset = find_preset(names, "windows")
    android_preset = None if skip_android else find_preset(names, "android")
    headless = [godot, "--headless", "--path", str(root), "--audio-driver", "Dummy"]

    # Stage all exports and checksums before touching previously built packages.
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".godot-build-", dir=output) as temp:
        stage = Path(temp)
        build = stage / "build"
        build.mkdir()
        run([*headless, "--editor", "--quit"], cwd=root)
        for folder in (root, root / "scripts", root / "tests"):
            for probe in sorted(folder.glob("*smoke*.gd")):
                relative = probe.relative_to(root).as_posix()
                run([*headless, "--script", f"res://{relative}"], cwd=root,
                    markers=KNOWN_MARKERS.get(relative))

        exports = [
            ("linux-x86_64", linux_preset, "rm-simulator-linux-x86_64", "--export-release"),
            ("windows-x86_64", windows_preset, "rm-simulator-windows-x86_64.exe", "--export-release"),
        ]
        if android_preset:
            exports.append(("android-arm64", android_preset, "rm-simulator-android-arm64.apk", "--export-debug"))

        artifacts = []
        for label, preset, filename, flag in exports:
            executable = build / filename
            run([*headless, flag, preset, str(executable)], cwd=root)
            if not executable.is_file() or executable.stat().st_size == 0:
                raise ValueError(f"{preset} export did not produce a nonempty {filename}")
            if label == "linux-x86_64":
                executable.chmod(executable.stat().st_mode | 0o111)
            name = f"rm-simulator-godot-{version}-{label}"
            archive = stage / (name + ".zip")
            zip_file(executable, archive, root_name=name)
            artifacts.append(archive)

        manifest = stage / "SHA256SUMS.txt"
        manifest.write_text("".join(f"{sha256(path)}  {path.name}\n" for path in artifacts), encoding="utf-8")
        for path in [*artifacts, manifest]:
            path.replace(output / path.name)
    return [path.name for path in artifacts]


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--version", default=os.environ.get("GITHUB_REF_NAME", "dev"))
    parser.add_argument("--output", type=Path, default=Path("dist/godot-local"))
    parser.add_argument("--skip-android", action="store_true")
    args = parser.parse_args(argv)
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._+-]*", args.version):
        parser.error("--version must be a single filename component (for example, dev or 1.2.3)")
    try:
        repo = args.repo.resolve()
        godot = str(Path(args.godot).resolve()) if "/" in args.godot or "\\" in args.godot else args.godot
        artifacts = package(project_root(repo), (repo / args.output).resolve(), godot,
                            args.version, args.skip_android)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"GODOT_RELEASE_FAIL: {error}\n")
    print("GODOT_RELEASE_OK", " ".join(artifacts), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
