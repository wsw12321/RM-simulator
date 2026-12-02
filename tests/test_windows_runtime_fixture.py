from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import windows_runtime_fixture as fixture


class WindowsFixtureTests(unittest.TestCase):
    project = '''[application]
config/name="RM Tactics Lab"
run/main_scene="res://scenes/main.tscn"
config/disable_project_settings_override=true
[arbitrary]
other="untouched"
'''
    preset = '''[preset.0]

name="Linux"

[preset.1]

name="Windows"
platform="Windows Desktop"

[preset.1.options]

custom_template/release=""
binary_format/embed_pck=true

[preset.2]

name="Android"
'''
    result = {"exit": 0, "timed_out": False}
    version = fixture.VERSIONS[fixture.RC_LABEL]
    banner = "Godot Engine v" + version + " - https://godotengine.org\n"
    marker = "DRIVING_KEYBOARD_FOCUS_OK checks=4 failures=0\n"
    dispatch = "RM_WINDOWS_INTERNAL_FIXTURE focus\n"

    def test_patch_exactly_two_settings_without_touching_security(self):
        actual = fixture.overlay_settings(self.project.replace("\n", "\r\n"))
        self.assertEqual(actual, self.project.replace(
            '"RM Tactics Lab"', '"RM Tactics Lab [INTERNAL QA ONLY]"',
        ).replace("scenes/main.tscn", "_rm_qa_only/fixture.tscn").replace("\n", "\r\n"))

    def test_unknown_or_ambiguous_project_fails(self):
        for text in (self.project.replace("RM Tactics Lab", "Other project"), self.project * 2):
            with self.assertRaises(ValueError):
                fixture.overlay_settings(text)

    def test_windows_preset_only_adds_one_cosmetic_flag(self):
        raw = self.preset.replace("\n", "\r\n")
        updated = fixture.overlay_windows_preset(raw)
        self.assertEqual(updated.replace("\r\napplication/modify_resources=false\r\n", "", 1), raw)
        self.assertEqual(updated.count("application/modify_resources=false"), 1)
        with self.assertRaises(ValueError):
            fixture.overlay_windows_preset(updated)
        with self.assertRaises(ValueError):
            fixture.overlay_windows_preset(raw.replace('name="Windows"', 'name="Changed"'))

    def test_fixture_inputs_are_hash_identical_across_fresh_overlays(self):
        with tempfile.TemporaryDirectory() as d:
            fixture_dir = Path(d) / "fixtures"
            fixture_dir.mkdir()
            for definition in fixture.FIXTURE_FILES:
                (fixture_dir / definition).write_text("diagnostic", encoding="utf-8")
            inputs = []
            for engine in fixture.VERSIONS:
                project = Path(d) / engine
                project.mkdir()
                conf = project / "project.godot"
                conf.write_text(self.project, encoding="utf-8")
                windows = project / "export_presets.cfg"
                windows.write_text(self.preset, encoding="utf-8")
                files = {conf: fixture.ab.sha(conf), windows: fixture.ab.sha(windows)}
                for relative, _ in fixture.PROBES.values():
                    probe = project / relative
                    probe.parent.mkdir(parents=True, exist_ok=True)
                    probe.write_text("pre-existing test", encoding="utf-8")
                    files[probe] = fixture.ab.sha(probe)
                originals = {p: p.read_bytes() for p in files if p not in (conf, windows)}
                inputs.append(fixture.add_fixture(project, files, fixture_dir))
                self.assertTrue(all(p.read_bytes() == content for p, content in originals.items()))
            self.assertEqual(inputs[0], inputs[1])

    def test_normal_program_exit_and_probe_marker_cannot_masquerade_as_fixture(self):
        check = fixture.check_fixture_launch(self.result, self.banner + self.marker, self.banner, self.version, "focus")
        self.assertEqual(check["status"], "failed")
        self.assertIn("QA-only main-scene dispatcher marker missing", check["failures"])

    def test_dispatcher_never_replaces_assertion_or_log_requirements(self):
        for out, engine in ((self.banner + self.dispatch, self.banner),
                            (self.banner + self.dispatch + self.marker, ""),
                            (self.banner + self.dispatch + self.marker, self.banner + "USER ERROR: disconnect")):
            check = fixture.check_fixture_launch(self.result, out, engine, self.version, "focus")
            self.assertEqual(check["status"], "failed")

    def test_strict_fixture_status_is_not_a_normal_package_pass(self):
        check = fixture.check_fixture_launch(
            self.result, self.banner + self.dispatch + self.marker, self.banner, self.version, "focus",
        )
        self.assertEqual(check["status"], "passed_headless_only")
        self.assertEqual(fixture.status({"cases": [check]}), "not_completed")
        self.assertEqual(fixture.status({"cases": [check] * 2}), "passed_headless_fixture_only")


if __name__ == "__main__":
    unittest.main()
