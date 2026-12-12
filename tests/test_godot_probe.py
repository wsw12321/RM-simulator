"""The CI wrapper must not turn a Godot error + exit(0) into a green check."""
import importlib.util
import os
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

_spec = importlib.util.spec_from_file_location("godot_probe", Path(__file__).resolve().parents[1] / "tools/check_godot_probe.py")
probe = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(probe)


class ProbeValidationTests(unittest.TestCase):
    def test_success(self):
        self.assertEqual(probe.validate_output("Godot\nPASS\n", 0, ["PASS"]), [])

    def test_error_despite_zero_exit(self):
        self.assertTrue(probe.validate_output("ERROR: Invalid call\nPASS\n", 0, ["PASS"]))

    def test_script_error(self):
        self.assertTrue(probe.validate_output("SCRIPT ERROR: Parse Error\n", 0, []))

    def test_ansi_script_error(self):
        self.assertTrue(probe.validate_output("\x1b[31mSCRIPT ERROR:\x1b[0m Failed\nPASS", 0, ["PASS"]))

    def test_nonzero_and_missing_markers(self):
        self.assertEqual(len(probe.validate_output("FIRST", 2, ["FIRST", "SECOND"])), 2)

    def test_normal_warning_is_not_fatal(self):
        self.assertEqual(probe.validate_output("WARNING: diagnostic\nPASS", 0, ["PASS"]), [])

    @patch.object(probe.subprocess, "run")
    def test_opt_in_simulation_clock(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, stdout="PASS")
        self.assertEqual(probe.main(["--script", "res://long.gd", "--fixed-fps", "60"]), 0)
        self.assertEqual(run.call_args.args[0][-2:], ["--fixed-fps", "60"])

    @patch.object(probe.subprocess, "run")
    def test_timeout_is_failure(self, run):
        run.side_effect = subprocess.TimeoutExpired(["godot"], 1, output=b"partial log\n")
        self.assertEqual(probe.main(["--script", "res://probe.gd", "--timeout", "1"]), 1)

    @patch.object(probe.subprocess, "run")
    def test_launch_error_is_failure(self, run):
        run.side_effect = FileNotFoundError("no godot")
        self.assertEqual(probe.main(["--script", "res://probe.gd"]), 1)

    @patch.object(probe.subprocess, "run")
    def test_scene_command_retains_arguments_and_marker(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, stdout="PASS\n")
        self.assertEqual(probe.main(["--godot", "/tmp/godot editor", "--scene", "res://main.tscn", "--frames", "12", "--expect", "PASS"]), 0)
        self.assertEqual(run.call_args.args[0][0], "/tmp/godot editor")
        self.assertEqual(run.call_args.args[0][-2:], ["--quit-after", "12"])
        self.assertEqual(run.call_args.kwargs["env"]["RM_HEADLESS_SMOKE"], "1")

    @patch.dict(os.environ, {"RM_HEADLESS_SMOKE": "1"})
    @patch.object(probe.subprocess, "run")
    def test_standalone_graphical_uses_embedded_project(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, stdout="PASS\n")
        self.assertEqual(probe.main([
            "--godot", "/tmp/standalone-game", "--standalone", "--graphical",
            "--script", "res://tests/probe.gd", "--expect", "PASS",
        ]), 0)
        self.assertEqual(run.call_args.args[0], [
            "/tmp/standalone-game", "--audio-driver", "Dummy", "--script", "res://tests/probe.gd",
        ])
        self.assertNotIn("RM_HEADLESS_SMOKE", run.call_args.kwargs["env"])

    def test_import_requires_the_headless_editor(self):
        for option in ("--standalone", "--graphical"):
            with self.subTest(option=option), self.assertRaises(SystemExit) as error:
                probe.main([option, "--import-only"])
            self.assertEqual(error.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
