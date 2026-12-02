import hashlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

spec = importlib.util.spec_from_file_location("windows_gate", Path(__file__).parents[1] / "tools/windows_runtime_gate.py")
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)


def metadata():
    return {"id": gate.ARTIFACT_ID, "name": gate.ARTIFACT_NAME, "expired": False,
            "digest": gate.ARTIFACT_DIGEST, "workflow_run": {"id": gate.RUN_ID,
            "head_sha": gate.COMMIT, "repository_id": 1446695049, "head_repository_id": 1446695049}}


class LogGateTests(unittest.TestCase):
    clean = "Godot Engine v4.3.stable.official.77dcf97d8 - https://godotengine.org\nDRIVING_KEYBOARD_FOCUS_OK checks=3 failures=0\n"

    def check(self, log=None, code=0, timeout=False, present=True):
        return gate.classify(self.clean if log is None else log, code, timeout, "DRIVING_KEYBOARD_FOCUS_OK", log_present=present)

    def test_clean_passes(self): self.assertEqual(self.check(), [])
    def test_exit_zero_engine_error_fails(self): self.assertTrue(self.check(self.clean+"ERROR: Attempt to disconnect a nonexistent connection\n"))
    def test_script_error_fails(self): self.assertTrue(self.check(self.clean+"\x1b[31mSCRIPT ERROR: Parse Error\x1b[0m"))
    def test_shutdown_leak_fails(self): self.assertTrue(self.check(self.clean+"WARNING: ObjectDB instances leaked at exit"))
    def test_nonzero_fails(self): self.assertTrue(self.check(code=1))
    def test_timeout_even_zero_fails(self): self.assertTrue(self.check(timeout=True))
    def test_missing_engine_file_fails(self): self.assertTrue(self.check(present=False))
    def test_wrong_version_fails(self): self.assertTrue(self.check(self.clean.replace("4.3", "4.7")))
    def test_success_substring_cannot_pass(self): self.assertTrue(self.check(self.clean.replace("DRIVING_KEYBOARD_FOCUS_OK", "notDRIVING_KEYBOARD_FOCUS_OK")))
    def test_missing_success_marker_fails(self): self.assertTrue(self.check(self.clean.splitlines()[0]))
    def test_unrelated_warning_preserved_not_failure(self): self.assertEqual(self.check(self.clean+"WARNING: No V-Sync available"), [])


class ProvenanceTests(unittest.TestCase):
    def test_exact_metadata(self): gate.verify_metadata(metadata())
    def test_mismatched_identity(self):
        for key, value in (("id", 1), ("name", "wrong"), ("expired", True), ("digest", "sha256:bad")):
            with self.subTest(key=key):
                m=metadata(); m[key]=value
                with self.assertRaises(ValueError): gate.verify_metadata(m)
    def test_wrong_source(self):
        for key, value in (("id", 1), ("head_sha", "0"*40), ("repository_id", 2), ("head_repository_id", 3)):
            with self.subTest(key=key):
                m=metadata(); m["workflow_run"][key]=value
                with self.assertRaises(ValueError): gate.verify_metadata(m)
    def test_payload_fails_without_manifest(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(ValueError): gate.verify_package(Path(d), metadata())
    def test_checksum_pin_cannot_be_replaced_by_manifest(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)
            for name in gate.PINNED: (p/name).write_bytes(b"replacement")
            (p/"SHA256SUMS.txt").write_text("".join(f"{hashlib.sha256(b'replacement').hexdigest()}  {n}\n" for n in gate.PINNED))
            with self.assertRaisesRegex(ValueError, "pinned payload mismatch"): gate.verify_package(p, metadata())
    def test_zip_payload_and_duplicate_paths_checked(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); data=b"synthetic-not-executable"; (p/gate.EXE).write_bytes(data)
            with zipfile.ZipFile(p/gate.ZIP,"w") as z: z.writestr(gate.EXE,data)
            pins={n:gate.sha256(p/n) for n in gate.PINNED}
            (p/"SHA256SUMS.txt").write_text("".join(f"{h}  {n}\n" for n,h in pins.items()))
            with patch.object(gate,"PINNED",pins): self.assertEqual(gate.verify_package(p,metadata())["executable_sha256"],pins[gate.EXE])
            with zipfile.ZipFile(p/gate.ZIP,"w") as z: z.writestr("../unexpected",data)
            pins[gate.ZIP]=gate.sha256(p/gate.ZIP)
            (p/"SHA256SUMS.txt").write_text("".join(f"{h}  {n}\n" for n,h in pins.items()))
            with patch.object(gate,"PINNED",pins):
                with self.assertRaisesRegex(ValueError,"unexpected paths"): gate.verify_package(p,metadata())
    def test_duplicate_manifest_fails(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); (p/"SHA256SUMS.txt").write_text(("a"*64+"  duplicated\n")*2)
            with self.assertRaisesRegex(ValueError,"duplicate"): gate.verify_package(p,metadata())


class IsolationTests(unittest.TestCase):
    def test_environment_isolates_files_and_never_copies_tokens(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(os.environ,{"GITHUB_TOKEN":"synthetic-secret","APPDATA":"old-user","RM_CUSTOM":"old","GODOT_PATH":"old"}):
            env=gate.isolated_environment(Path(d),scripted=False)
            for key in ("GITHUB_TOKEN","RM_CUSTOM","GODOT_PATH","RM_HEADLESS_SMOKE"): self.assertNotIn(key,env)
            for key in ("APPDATA","LOCALAPPDATA","USERPROFILE","HOME","TEMP","TMP"):
                # Windows temp paths can use 8.3 short names; compare canonical paths.
                self.assertTrue(Path(env[key]).resolve().is_relative_to(Path(d).resolve())); self.assertTrue(Path(env[key]).is_dir())
    def test_plain_boot_does_not_use_probe_environment(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertNotIn("RM_HEADLESS_SMOKE",gate.isolated_environment(Path(d),scripted=False))
            self.assertEqual(gate.isolated_environment(Path(d),scripted=True)["RM_HEADLESS_SMOKE"],"1")
    def test_provenance_failure_still_writes_report(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); (p/"metadata.json").write_text(json.dumps(metadata()))
            code=gate.main(["--artifact",str(p),"--metadata",str(p/"metadata.json"),"--output",str(p/"report")])
            self.assertEqual(code,1)
            r=json.loads((p/"report/report.json").read_text()); self.assertEqual(r["status"],"failed"); self.assertFalse(r["cases"])
            self.assertIn("NOT_TESTED",r["graphics"])


if __name__ == "__main__": unittest.main()
