"""Exercise the legacy desktop/Android packaging CLI with an inert Godot stub."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest
import zipfile

HELPER = Path(__file__).resolve().parents[1] / "tools" / "package_godot_release.py"
STUB = """\
import json
from pathlib import Path
import sys

args = sys.argv[1:]
repo = Path.cwd()
destination = repo / "dist" / "qa-pack" / "build"
with (repo / "calls.jsonl").open("a", encoding="utf-8") as log:
    print(json.dumps(args), file=log)
if "--script" in args:
    project = Path(args[args.index("--path") + 1])
    assert (project / args[args.index("--script") + 1]).is_file()
for mode in ("--export-release", "--export-debug"):
    if mode not in args:
        continue
    name, out = args[args.index(mode) + 1:]
    target = Path(out)
    assert target.parent == destination
    target.write_bytes(("QA stub: " + name).encode())
"""


class PackageGodotReleaseTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="godot package qa ")
        self.addCleanup(directory.cleanup)
        self.repo = Path(directory.name).resolve()
        project = self.repo / "godot"
        (project / "scripts").mkdir(parents=True)
        (project / "tests").mkdir()
        (project / "project.godot").write_text("[application]\nconfig/name=\"Pack QA\"\n", encoding="utf-8")
        (project / "export_presets.cfg").write_text(textwrap.dedent("""\
            [preset.0]
            name="Linux"
            [preset.1]
            name="Windows Desktop"
            [preset.2]
            name="Android"
            """), encoding="utf-8")
        for probe in ("qa_smoke.gd", "scripts/game_smoke.gd", "tests/platform_smoke.gd"):
            (project / probe).write_text("extends SceneTree\n", encoding="utf-8")
        py = self.repo / "fake_godot.py"
        py.write_text("#!" + sys.executable + "\n" + STUB, encoding="utf-8")
        if os.name == "nt":
            # Explicitly quote only the trusted temp paths we control.
            self.stub = self.repo / "fake_godot.cmd"
            self.stub.write_text(f'@echo off\n"{sys.executable}" "{py}" %*\nexit /b %errorlevel%\n', encoding="utf-8")
        else:
            self.stub = py
            py.chmod(0o755)

    def run_package(self, *flags):
        result = subprocess.run(
            [sys.executable, str(HELPER), "--repo", str(self.repo),
             "--godot", str(self.stub), "--version", "qa", "--output", "dist/qa-pack", *flags],
            cwd=self.repo, capture_output=True, text=True, timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("GODOT_RELEASE_OK", result.stdout)
        calls = [json.loads(line) for line in (self.repo / "calls.jsonl").read_text(encoding="utf-8").splitlines()]
        return calls, self.repo / "dist" / "qa-pack"

    def test_import_probes_and_three_archive_checksums(self):
        calls, output = self.run_package()
        self.assertIn("--editor", calls[0])
        self.assertEqual([args[args.index("--script") + 1].replace("\\", "/") for args in calls if "--script" in args],
                         ["qa_smoke.gd", "scripts/game_smoke.gd", "tests/platform_smoke.gd"])
        self.assertEqual([args[-2] for args in calls if "--export-release" in args], ["Linux", "Windows Desktop"])
        self.assertEqual([args[-2] for args in calls if "--export-debug" in args], ["Android"])
        entries = {
            "linux-x86_64": ("rm-simulator-linux-x86_64", b"QA stub: Linux"),
            "windows-x86_64": ("rm-simulator-windows-x86_64.exe", b"QA stub: Windows Desktop"),
            "android-arm64": ("rm-simulator-android-arm64.apk", b"QA stub: Android"),
        }
        manifest = (output / "SHA256SUMS.txt").read_text(encoding="utf-8")
        self.assertEqual(len(manifest.splitlines()), 3)
        for label, (name, data) in entries.items():
            root = f"rm-simulator-godot-qa-{label}"
            archive = output / (root + ".zip")
            with zipfile.ZipFile(archive) as bundle:
                self.assertEqual(bundle.namelist(), [f"{root}/{name}"])
                self.assertEqual(bundle.read(f"{root}/{name}"), data)
            self.assertIn(f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n", manifest)

    def test_desktop_only_never_calls_android_export(self):
        calls, output = self.run_package("--skip-android")
        self.assertFalse(any("--export-debug" in args for args in calls))
        self.assertEqual(len(list(output.glob("*.zip"))), 2)
        self.assertNotIn("android", (output / "SHA256SUMS.txt").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
