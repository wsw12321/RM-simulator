from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import windows_engine_ab as ab


class WindowsEngineABTest(unittest.TestCase):
    clean_exit = {"exit": 0, "timed_out": False}

    def runtime(self, version=ab.RC_VERSION, stdout="", append="", marker=None, run=None):
        return ab.classify_runtime(
            stdout, f"Godot Engine v{version} - https://godotengine.org\n" + append,
            run or self.clean_exit, ab.RC_VERSION, marker,
        )

    def test_candidate_version_and_clean_launch(self):
        self.assertEqual(self.runtime()["status"], "passed_headless_only")

    def test_no_cross_version_credit(self):
        self.assertEqual(self.runtime(version=ab.ORIGINAL_VERSION)["status"], "failed")
        self.assertEqual(self.runtime(version=ab.RC_VERSION + "0")["status"], "failed")

    def test_native_assertion_counts_are_checked(self):
        marker = "DRIVING_FREE_PRACTICE_OK"
        self.assertEqual(self.runtime(stdout=f"{marker} checks=51 failures=0\n", marker=marker)["checks_failures"], [(51, 0)])
        for line in ("", f"{marker} checks=1 failures=0\n", f"{marker} checks=51 failures=1\n"):
            self.assertEqual(self.runtime(stdout=line, marker=marker)["status"], "failed")

    def test_logged_user_error_is_still_red_at_exit_zero(self):
        message = "USER ERROR: Attempt to disconnect a nonexistent connection from 'x'. Signal: 'tree_entered', callable: ''.\n"
        report = self.runtime(append=message, stdout=message)
        self.assertEqual(report["status"], "failed")
        self.assertEqual(report["signal_disconnect_lines"]["engine_log"]["tree_entered"], 1)
        self.assertEqual(report["signal_disconnect_lines"]["stdout"]["tree_entered"], 1)

    def test_unrelated_errors_and_leaks_stay_red(self):
        for log in ("SCRIPT ERROR: resource failed", "WARNING: ObjectDB instances leaked", "FATAL: renderer"):
            self.assertEqual(self.runtime(append=log)["status"], "failed")

    def test_timeout_or_missing_engine_log_stays_red(self):
        self.assertEqual(self.runtime(run={"exit": 0, "timed_out": True})["status"], "failed")
        report = ab.classify_runtime(f"Godot Engine v{ab.RC_VERSION}", "", self.clean_exit, ab.RC_VERSION, None)
        self.assertIn("engine log missing or empty", report["failures"])

    def test_sha512_manifest_lookup_exact_unique(self):
        line = "a" * 128 + "  " + ab.TEMPLATES
        self.assertEqual(ab.official_sha512(line, ab.TEMPLATES), "a" * 128)
        for text in (line + ".other", line + "\n" + line, "a" * 127 + "  " + ab.TEMPLATES):
            with self.assertRaises(ValueError):
                ab.official_sha512(text, ab.TEMPLATES)

    def test_bad_official_download_never_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "wrong"
            path.write_bytes(b"bad")
            with patch.dict(ab.ASSETS, {ab.SUMS: (3, "0" * 64)}):
                with self.assertRaisesRegex(ValueError, "SHA256"):
                    ab.verify_download(path, ab.SUMS)

    def test_archive_member_uses_fixed_output_and_cap(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            with zipfile.ZipFile(root / "archive.zip", "w") as z:
                z.writestr("templates/file", b"payload")
                z.writestr("../unrelated", b"not extracted")
            with zipfile.ZipFile(root / "archive.zip") as z:
                ab.copy_member(z, "templates/file", root / "fixed-output", 7)
                with self.assertRaises(ValueError):
                    ab.copy_member(z, "templates/file", root / "oversize", 6)
            self.assertEqual((root / "fixed-output").read_bytes(), b"payload")
            self.assertEqual(sorted(p.name for p in root.iterdir()), ["archive.zip", "fixed-output"])

    def test_font_import_migration_requires_exact_new_engine_defaults(self):
        original = "[remap]\nuid=unchanged\n[deps]\nsource_file=font.otf\n[params]\nhinting=1\n"
        new_defaults = "modulate_color_glyphs=false\nkeep_rounding_remainders=true\n"
        self.assertTrue(ab.font_migration_is_official_default_addition(original, original + new_defaults))
        for changed in (
            original + new_defaults.replace("true", "false"),
            original.replace("hinting=1", "hinting=3") + new_defaults,
            original.replace("uid=unchanged", "uid=changed") + new_defaults,
            original + new_defaults + "other_default=true\n",
            original + "modulate_color_glyphs=false\n",
        ):
            self.assertFalse(ab.font_migration_is_official_default_addition(original, changed))

    def test_generated_metadata_cannot_be_new_source(self):
        project = Path("godot")
        hashes = {project / "a.gd": "somehash", project / "font.otf": "fontdigest"}
        self.assertTrue(ab.generated_import_metadata("a.gd.uid", project, hashes))
        self.assertTrue(ab.generated_import_metadata("font.otf.import", project, hashes))
        self.assertFalse(ab.generated_import_metadata("new.gd", project, hashes))
        self.assertFalse(ab.generated_import_metadata("new.gd.uid", project, hashes))

    def test_partial_variants_do_not_pass(self):
        self.assertEqual(ab.variant_status([]), "not_completed")
        self.assertEqual(ab.variant_status([{"failures": []}] * 4), "passed_headless_only")
        self.assertEqual(ab.variant_status([{"failures": []}] * 3 + [{"failures": ["error"]}]), "failed")


if __name__ == "__main__":
    unittest.main()
