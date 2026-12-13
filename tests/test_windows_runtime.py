from pathlib import Path
import json
import os
import subprocess
import stat
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_windows_runtime as qa
from release.release_assets import GODOT_FILES, GODOT_SUMS


BANNER = "Godot Engine v4.3.stable.official.77dcf97d8 - https://godotengine.org\n"
MARKER = "DRIVING_KEYBOARD_FOCUS_OK"
SUCCESS = BANNER + MARKER + " checks=4 failures=0\n"


class PackageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.bundle = self.root / "bundle"
        self.bundle.mkdir()
        for name in GODOT_FILES:
            (self.bundle / name).write_bytes(b"same-run package contents")
        self.exe = self.root / qa.EXE
        self.make_zip([(qa.EXE, (self.bundle / qa.EXE).read_bytes())])

    def make_zip(self, entries):
        with zipfile.ZipFile(self.bundle / qa.ARCHIVE, "w") as archive:
            for name, payload in entries:
                archive.writestr(name, payload)
        manifest = self.bundle / GODOT_SUMS
        manifest.write_text("".join(f"{qa.hash_file(path)}  {path.name}\n"
                                     for path in sorted(self.bundle.iterdir()) if path != manifest),
                            encoding="ascii")

    def test_verified_zip_member_is_the_executed_file(self):
        result = qa.stage_windows_executable(self.bundle, self.exe)
        self.assertEqual(result["exe_sha256"], qa.hash_file(self.exe))
        self.assertEqual(self.exe.read_bytes(), (self.bundle / qa.EXE).read_bytes())

    def test_changed_inputs_fail_before_extraction(self):
        (self.bundle / qa.EXE).write_bytes(b"x")
        with self.assertRaisesRegex(ValueError, "Checksum mismatch"):
            qa.stage_windows_executable(self.bundle, self.exe)
        self.assertFalse(self.exe.exists())

    def test_rebuilt_archive_with_matching_manifest_but_different_member(self):
        self.make_zip([(qa.EXE, b"x" * (self.bundle / qa.EXE).stat().st_size)])
        with self.assertRaisesRegex(ValueError, "differs"):
            qa.stage_windows_executable(self.bundle, self.exe)

    def test_unexpected_archive_paths_are_rejected(self):
        self.make_zip([("../" + qa.EXE, (self.bundle / qa.EXE).read_bytes())])
        with self.assertRaisesRegex(ValueError, "exactly one matching"):
            qa.stage_windows_executable(self.bundle, self.exe)
        self.assertFalse(self.exe.exists())

    def test_nonregular_zip_member_is_rejected(self):
        link = zipfile.ZipInfo(qa.EXE)
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.make_zip([(link, (self.bundle / qa.EXE).read_bytes())])
        with self.assertRaisesRegex(ValueError, "must be a regular"):
            qa.stage_windows_executable(self.bundle, self.exe)
        self.assertFalse(self.exe.exists())

    def test_extra_artifact_path_is_rejected(self):
        (self.bundle / "unexpected.exe").touch()
        with self.assertRaisesRegex(ValueError, "Invalid Godot asset set"):
            qa.stage_windows_executable(self.bundle, self.exe)


class RuntimeTests(unittest.TestCase):
    def test_headless_requires_engine_banner_and_clean_result(self):
        self.assertEqual(qa.inspect_logs("", BANNER, 0, ""), [])
        self.assertEqual(qa.inspect_logs("", SUCCESS, 0, MARKER), [])
        self.assertTrue(qa.inspect_logs(BANNER, "", 0, ""))
        self.assertTrue(qa.inspect_logs("", "other-version\n", 0, ""))
        self.assertTrue(qa.inspect_logs("", SUCCESS, 3, MARKER))
        self.assertTrue(qa.inspect_logs("", SUCCESS.replace("failures=0", "failures=1"), 0, MARKER))
        self.assertTrue(qa.inspect_logs("", SUCCESS.replace(MARKER, "prefixed_" + MARKER), 0, MARKER))

    def test_engine_failures_are_not_hidden_by_zero_exit(self):
        for error in ("\x1b[31mERROR: signal disconnect.\x1b[0m",
                      "SCRIPT ERROR: broken probe", "USER ERROR: shader failure",
                      "WARNING: ObjectDB instances leaked at exit.",
                      "ERROR: 1 resources still in use at exit.",
                      "CrashHandlerException: engine crashed"):
            with self.subTest(error=error):
                self.assertTrue(qa.inspect_logs(error, SUCCESS, 0, MARKER))

    @patch.dict(os.environ, {"GITHUB_TOKEN": "hidden", "APPDATA": "personal", "RM_HEADLESS_SMOKE": "from-user"})
    def test_each_case_has_a_new_profile_and_no_token(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            env = qa.fresh_environment(root / "plain", scripted=False)
            script_env = qa.fresh_environment(root / "scripted", scripted=True)
            self.assertNotIn("GITHUB_TOKEN", env)
            self.assertNotIn("RM_HEADLESS_SMOKE", env)
            self.assertEqual(Path(env["APPDATA"]), root / "plain" / "appdata")
            self.assertEqual(Path(script_env["APPDATA"]), root / "scripted" / "appdata")
            self.assertTrue(Path(script_env["TEMP"]).is_dir())
            self.assertEqual(script_env["RM_HEADLESS_SMOKE"], "1")

    @patch.object(qa.subprocess, "run")
    def test_timeout_preserves_partial_stdout_and_fails(self, run):
        run.side_effect = subprocess.TimeoutExpired([qa.EXE], 1, output=BANNER.encode())
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            result = qa.run_case(root / qa.EXE, root / "execution", root, "plain-start", 1)
            self.assertIn("runtime deadline exceeded after 1s", result["issues"])
            self.assertEqual((root / "plain-start" / "stdout.log").read_text("utf-8"), BANNER)
            command = run.call_args.args[0]
            self.assertEqual(command[-2:], ["--quit-after", "120"])
            self.assertNotIn("--path", command)

    @patch.object(qa.subprocess, "run")
    def test_concurrent_record_case_requires_packaged_probe_success(self, run):
        def fake_process(command, **_kwargs):
            engine_log = Path(command[command.index("--log-file") + 1])
            engine_log.write_text(BANNER + "DRIVING_CONCURRENT_RECORDS_OK checks=44 failures=0\n", encoding="utf-8")
            return subprocess.CompletedProcess(command, returncode=0, stdout=BANNER)

        run.side_effect = fake_process
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            result = qa.run_case(root / qa.EXE, root / "execution", root, "concurrent-records", 10)
            self.assertEqual(result["status"], "passed", result["issues"])
            command = run.call_args.args[0]
            self.assertEqual(command[-2:], ["--script", "res://tests/training/concurrent_records.gd"])
            self.assertNotIn("--path", command)

    @unittest.skipIf(os.name == "nt", "only non-Windows hosts can check the platform guard")
    def test_platform_guard_never_reports_linux_as_a_windows_pass(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            self.assertEqual(qa.main(["--bundle", str(root), "--output", str(root / "new-report")]), 1)
            report = json.loads((root / "new-report" / "report.json").read_text("utf-8"))
            self.assertEqual(report["error"], "this runtime probe requires Windows")
            self.assertEqual(report["cases"], [])


if __name__ == "__main__":
    unittest.main()
