from itertools import count
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_android_runtime as runtime


LAUNCHER = f"{runtime.PACKAGE}/com.godot.game.GodotApp"
RESUMED = f"    topResumedActivity=ActivityRecord{{2fd3 u0 {LAUNCHER} t8}}\n"
SURFACE = f"SurfaceView[{LAUNCHER}](BLAST)#131\n"
MARKERS = (
    "I/godot   ( 4321): Godot Engine v4.3.stable.official.77dcf97d8 - https://godotengine.org\n"
    "I/godot   ( 4321): OpenGL API OpenGL ES 3.1 - Compatibility - Using Device: ANGLE\n"
    f"I/godot   ( 4321): {runtime.BRIEFING}\n"
)
BASE_APK = f"/data/app/~~Abc123+M==/{runtime.PACKAGE}-AbA2_===/base.apk"


def png_header(width, height):
    return (
        b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
        + width.to_bytes(4, "big") + height.to_bytes(4, "big")
        + bytes(9) + b"\x00\x00\x00\x00IEND\xaeB\x60\x82"
    )


class RuntimeTests(unittest.TestCase):
    def test_renderer_and_exact_briefing_message_required(self):
        ready, renderer, errors = runtime.inspect_log(MARKERS)
        self.assertTrue(ready)
        self.assertIn("ANGLE", renderer)
        self.assertEqual(errors, [])
        self.assertFalse(runtime.inspect_log(MARKERS.replace(runtime.BRIEFING, runtime.BRIEFING + "_BAD"))[0])
        self.assertFalse(runtime.inspect_log("V/Godot   ( 1): OnGodotMainLoopStarted")[0])

    def test_zero_exit_does_not_hide_shader_failure_or_crash(self):
        bad = (
            "E/godot  ( 4321): USER ERROR: SceneShaderGLES3: Program linking failed:\n"
            "E/godot  ( 4321): USER WARNING: shader failed to compile\n"
            "E/AndroidRuntime( 4321): FATAL EXCEPTION: GLThread 103\n"
        )
        self.assertEqual(len(runtime.inspect_log(MARKERS + bad)[2]), 3)
        self.assertEqual(runtime.inspect_log(MARKERS + "E/SurfaceSyncGroup( 4321): failed to sync")[2], [])

    def test_foreground_game_surface_excludes_other_tasks_and_splash(self):
        self.assertTrue(runtime.visible_game(RESUMED, SURFACE, LAUNCHER))
        self.assertFalse(runtime.visible_game(RESUMED, f"Splash Screen {runtime.PACKAGE}", LAUNCHER))
        background = f"topResumedActivity=ActivityRecord{{4a u0 other/game}}\n  ResumedActivity: {LAUNCHER} "
        self.assertFalse(runtime.visible_game(background, SURFACE, LAUNCHER))
        self.assertFalse(runtime.visible_game("baseIntent=" + LAUNCHER, SURFACE, LAUNCHER))

    def test_manifest_launch_and_package_manager_parsing(self):
        self.assertEqual(runtime.launcher_from("priority=0\n" + LAUNCHER), LAUNCHER)
        with self.assertRaises(runtime.RuntimeFailure):
            runtime.launcher_from("other/com.godot.game.GodotApp")
        self.assertEqual(runtime.parse_package_path("package:" + BASE_APK), BASE_APK)
        for bad in ("", f"package:{BASE_APK}\npackage:/second.apk",
                    "package:/data/app/../../local/tmp/base.apk",
                    "package:/data/app/app;bad/base.apk"):
            with self.subTest(bad=bad), self.assertRaises(runtime.RuntimeFailure):
                runtime.parse_package_path(bad)

    def test_landscape_requires_complete_png(self):
        self.assertEqual(runtime.screen_size(png_header(1280, 720)), (1280, 720))
        for bad in (b"error:", png_header(720, 1280), png_header(1280, 720)[:-3]):
            with self.assertRaises(runtime.RuntimeFailure):
                runtime.screen_size(bad)

    @unittest.skipUnless(shutil.which("bash") and shutil.which("sha256sum"), "requires Linux emulator tools")
    def test_emulator_preflights_digest_before_needing_sdk(self):
        runner = Path(runtime.__file__).parent / "run_android_emulator_probe.sh"
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            apk = root / "preview.apk"
            apk.write_bytes(b"preview fixture")
            for bad, reason in (("", "Expected a SHA-256 digest"), ("0" * 64, "does not match")):
                with self.subTest(bad=bad):
                    result = subprocess.run(
                        ["bash", str(runner), str(apk), bad, str(root / "report")],
                        capture_output=True, text=True, timeout=5,
                    )
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(reason, result.stderr)
                    self.assertFalse((root / "report").exists())

    @patch.object(runtime.subprocess, "run")
    def test_adb_uses_explicit_device_and_install_error_is_visible(self, run):
        run.return_value = subprocess.CompletedProcess([], 1, b"", b"Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE]")
        with self.assertRaisesRegex(runtime.RuntimeFailure, "INSTALL_FAILED_UPDATE_INCOMPATIBLE"):
            runtime.Device("fake adb", "qa-serial", 60).text("install", "file.apk")
        self.assertEqual(run.call_args.args[0], ["fake adb", "-s", "qa-serial", "install", "file.apk"])
        self.assertLessEqual(run.call_args.kwargs["timeout"], 60)


class InstallTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.apk = self.root / "preview.apk"
        self.apk.write_bytes(b"tested APK")
        self.digest = hashlib.sha256(self.apk.read_bytes()).hexdigest()
        self.set_installed(False)
        self.report = {}
        self.dev = Mock()
        self.dev.deadline = 999
        self.dev.app_pid.return_value = "4321"
        self.dev.run.return_value = png_header(1280, 720)
        self.dev.text.side_effect = self.response
        self.installed_digest = self.digest
        self.log = MARKERS

    def set_installed(self, installed):
        self.installed = installed

    def response(self, *args, **_kwargs):
        match args:
            case ("get-state",):
                return "device"
            case ("shell", "getprop", name):
                return {"sys.boot_completed": "1", "ro.product.cpu.abilist": "x86_64,arm64-v8a"}.get(name, "")
            case ("shell", "cmd", "package", "path", _):
                return "package:" + BASE_APK if self.installed else ""
            case ("install", "--no-streaming", *opt):
                self.assertEqual(("-r" in opt), self.installed)
                self.set_installed(True)
                return "Performing Push Install\nSuccess"
            case ("shell", "sha256sum", path) if path == BASE_APK:
                return f"{self.installed_digest}  {BASE_APK}"
            case ("shell", "dumpsys", "package", _):
                return "summary:\n    primaryCpuAbi=arm64-v8a"
            case ("shell", "cmd", "package", "resolve-activity", *_remaining):
                return LAUNCHER
            case ("shell", "am", "start", *_remaining):
                return "Starting: Intent { cmp=" + LAUNCHER + " }"
            case ("logcat", *_remaining):
                return self.log
            case ("shell", "dumpsys", "activity", "activities"):
                return RESUMED
            case ("shell", "dumpsys", "SurfaceFlinger", "--list"):
                return SURFACE
            case _:
                self.fail(f"Unexpected adb command: {args!r}")

    @patch.object(runtime.time, "sleep", lambda _time: None)
    def verify(self, replace=False, sha256=None):
        with patch.object(runtime.time, "monotonic", side_effect=count()):
            runtime.verify_launch(self.dev, self.apk, sha256 or self.digest, replace, self.report, self.root)

    def test_fresh_and_update_installations_produce_evidence(self):
        self.verify()
        self.assertEqual(self.report["operation"], "fresh_install")
        self.verify(replace=True)
        self.assertEqual(self.report["operation"], "replace_in_place")
        self.assertEqual(self.report["installed_sha256"], self.digest)
        self.assertEqual(self.report["screen_size"], [1280, 720])
        self.assertEqual(self.report["installed_abi"], "arm64-v8a")
        self.assertTrue((self.root / "briefing.png").is_file())

    def test_invalid_local_sha_never_contacts_device(self):
        with self.assertRaisesRegex(runtime.RuntimeFailure, "does not match"):
            self.verify(sha256="0" * 64)
        self.dev.text.assert_not_called()

    def test_in_place_mode_required_for_existing_data(self):
        self.set_installed(True)
        with self.assertRaisesRegex(runtime.RuntimeFailure, "already installed"):
            self.verify()
        self.assertNotIn("install", [call.args[0] for call in self.dev.text.call_args_list])

    def test_hash_mismatch_on_device_stops_before_launch(self):
        self.installed_digest = "0" * 64
        with self.assertRaisesRegex(runtime.RuntimeFailure, "installed base APK does not match"):
            self.verify()
        self.assertNotIn(("shell", "am"), [call.args[:2] for call in self.dev.text.call_args_list])

    def test_render_failure_preserves_engine_log(self):
        self.log += "E/godot   ( 4321): USER ERROR: SceneShaderGLES3: Program linking failed:\n"
        with self.assertRaisesRegex(runtime.RuntimeFailure, "SceneShaderGLES3"):
            self.verify()
        self.assertIn("Program linking failed:", (self.root / "game.log").read_text(encoding="utf-8"))
        self.assertFalse((self.root / "briefing.png").exists())


if __name__ == "__main__":
    unittest.main()
