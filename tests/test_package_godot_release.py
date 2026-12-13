from contextlib import redirect_stderr
import hashlib
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import package_godot_release as packager


class PackageGodotReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / "godot"
        self.root.mkdir()
        (self.root / "project.godot").touch()
        (self.root / "export_presets.cfg").write_text(
            '[preset.0]\nname="Linux"\n[preset.1]\nname="Windows"\n[preset.2]\nname="Android"\n',
            encoding="utf-8",
        )
        for probe in packager.KNOWN_MARKERS:
            path = self.root / probe
            path.parent.mkdir(exist_ok=True)
            path.touch()
        self.output = self.root.parent / "packages"
        self.output.mkdir()
        self.note = self.output / "personal-note.txt"
        self.note.write_text("Keep it", encoding="utf-8")

    @staticmethod
    def fake_export(command, **_kwargs):
        if "--export-release" in command or "--export-debug" in command:
            Path(command[-1]).write_bytes(("export " + command[-2]).encode())

    @patch.object(packager, "run")
    def test_lifecycle_and_archives(self, run):
        run.side_effect = self.fake_export
        names = packager.package(self.root, self.output, "fake-godot", "1.2.3", False)
        self.assertEqual(self.note.read_text(encoding="utf-8"), "Keep it")
        self.assertEqual(sorted(names), sorted(p.name for p in self.output.glob("*.zip")))
        self.assertFalse((self.output / "build").exists())
        calls = run.call_args_list
        self.assertIn("--editor", calls[0].args[0])
        for call, (path, markers) in zip(calls[1:4], packager.KNOWN_MARKERS.items(), strict=True):
            self.assertEqual(call.args[0][-2:], ["--script", f"res://{path}"])
            self.assertEqual(call.kwargs["markers"], markers)
        expected = ("rm-simulator-linux-x86_64", "rm-simulator-windows-x86_64.exe", "rm-simulator-android-arm64.apk")
        for name, filename in zip(names, expected, strict=True):
            path = self.output / name
            with zipfile.ZipFile(path) as archive:
                self.assertEqual(archive.namelist(), [f"{path.stem}/{filename}"])
                self.assertIsNone(archive.testzip())
                if name.endswith("-linux-x86_64.zip"):
                    self.assertTrue(archive.infolist()[0].external_attr >> 16 & 0o111)
        sums = (self.output / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines()
        self.assertEqual(sums, [f"{hashlib.sha256((self.output / name).read_bytes()).hexdigest()}  {name}"
                                for name in names])

    @patch.object(packager, "run")
    def test_late_failure_preserves_previous_package_and_manifest(self, run):
        old = self.output / "rm-simulator-godot-dev-linux-x86_64.zip"
        old.write_bytes(b"old package")
        manifest = self.output / "SHA256SUMS.txt"
        manifest.write_text("old manifest", encoding="utf-8")

        def missing_windows(command, **kwargs):
            if command[-2] != "Windows":
                self.fake_export(command, **kwargs)

        run.side_effect = missing_windows
        with self.assertRaisesRegex(ValueError, "Windows export did not produce"):
            packager.package(self.root, self.output, "fake-godot", "dev", True)
        self.assertEqual(old.read_bytes(), b"old package")
        self.assertEqual(manifest.read_text(encoding="utf-8"), "old manifest")
        self.assertEqual(set(self.output.iterdir()), {self.note, old, manifest})

    @patch.object(packager, "run")
    def test_skip_android(self, run):
        run.side_effect = self.fake_export
        names = packager.package(self.root, self.output, "fake-godot", "dev", True)
        self.assertEqual(len(names), 2)
        self.assertNotIn("--export-debug", {part for call in run.call_args_list for part in call.args[0]})

    def test_version_must_not_make_directories(self):
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            packager.main(["--version", "codex/dev"])
        self.assertEqual(error.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
