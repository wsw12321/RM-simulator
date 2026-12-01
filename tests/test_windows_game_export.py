"""Binary/archive and process-acceptance fixtures, runnable on any dev host."""
from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
import hashlib
from io import StringIO
import os
from pathlib import Path, PureWindowsPath
import stat
import struct
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_windows_game_export as check


def pe_fixture() -> bytearray:
    data = bytearray(0x400)
    data[:2] = b"MZ"
    struct.pack_into("<I", data, 60, 0x80)
    data[0x80:0x84] = b"PE\0\0"
    struct.pack_into("<HHIIIHH", data, 0x84, 0x8664, 1, 0, 0, 0, 0xF0, 0x0002)
    struct.pack_into("<H", data, 0x98, 0x20B)
    struct.pack_into("<H", data, 0x98 + 68, 2)
    data[0x188:0x18B] = b"pck"
    struct.pack_into("<II", data, 0x188 + 16, 0x100, 0x300)
    struct.pack_into("<4sIII", data, 0x303, b"GDPC", 2, 4, 3)
    return data


class WindowsGameExportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.extracted = self.root / "extract"
        self.extracted.mkdir()
        self.manifest = self.root / "SHA256SUMS.txt"
        self.archive = self.root / check.ZIP_NAME
        self.env = check.isolated_windows_environment(dict(os.environ), self.root / 'test-profile') if sys.platform == 'win32' else {}

    def manifest_for(self, original: bytes):
        archive_digest = hashlib.sha256(self.archive.read_bytes()).hexdigest()
        executable_digest = hashlib.sha256(original).hexdigest()
        self.manifest.write_text(f"{archive_digest}  {check.ZIP_NAME}\n{executable_digest}  {check.NAME}\n", encoding="utf-8")

    def package(self, data: bytes, entry=check.NAME, extra: str | None = None):
        with zipfile.ZipFile(self.archive, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.writestr(entry, data)
            if extra:
                archive.writestr(extra, b"unexpected")
        self.manifest_for(data)

    def test_exact_archive_checksum_and_embedded_pack(self):
        self.package(pe_fixture())
        exe = check.unpack(self.archive, self.manifest, self.extracted)
        self.assertEqual(check.inspect_pe(exe), (0x300, 0x100))
        self.assertEqual(list(self.extracted.iterdir()), [exe])

    def test_disallow_injected_paths_and_sidecars(self):
        for name, extra in [("../" + check.NAME, None), (check.NAME, "project.godot"), (check.NAME, "data.pck")]:
            with self.subTest(name=name, extra=extra):
                self.package(pe_fixture(), name, extra)
                with self.assertRaisesRegex(ValueError, "exactly the single"):
                    check.unpack(self.archive, self.manifest, self.extracted)
                self.assertEqual(list(self.extracted.iterdir()), [])

    def test_reject_symlink_member_even_under_exact_name(self):
        link = zipfile.ZipInfo(check.NAME)
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.package(pe_fixture(), link)
        with self.assertRaisesRegex(ValueError, "regular file"):
            check.unpack(self.archive, self.manifest, self.extracted)

    def test_manifest_requires_both_hashes_and_detects_mismatch(self):
        data = pe_fixture()
        self.package(data)
        original = self.manifest.read_text(encoding="utf-8")
        self.manifest.write_text(original.splitlines()[0], encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "exactly one SHA256"):
            check.unpack(self.archive, self.manifest, self.extracted)
        (self.extracted / check.NAME).unlink()
        self.manifest_for(b"not what was zipped")
        with self.assertRaisesRegex(ValueError, "executable SHA256 mismatch"):
            check.unpack(self.archive, self.manifest, self.extracted)
        (self.extracted / check.NAME).unlink()
        self.manifest.write_text("0" * 64 + original[64:], encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "archive SHA256 mismatch"):
            check.unpack(self.archive, self.manifest, self.extracted)

    def test_pe_rejects_other_architecture_or_corrupt_pack(self):
        for position, fmt, value, failure in [
            (0x84, "<H", 0xAA64, "not an x64"),
            (0x84 + 18, "<H", 0x2002, "not an x64"),
            (0x98, "<H", 0x10B, "expected a PE32"),
            (0x188 + 20, "<I", 0x550, "pck bounds"),
            (0x303, "<4s", b"FAIL", "pck header missing"),
            (0x303 + 4, "<I", 99, "not Godot 4.3/PCK v2"),
        ]:
            with self.subTest(position=position):
                data = pe_fixture()
                struct.pack_into(fmt, data, position, value)
                exe = self.root / check.NAME
                exe.write_bytes(data)
                with self.assertRaisesRegex(ValueError, failure):
                    check.inspect_pe(exe)

    def test_game_environment_excludes_host_data_godot_and_tokens(self):
        env = check.isolated_windows_environment({
            "systemroot": r"C:\Windows", "APPDATA": r"C:\Users\owner",
            "PATH": r"C:\Godot", "GITHUB_TOKEN": "not forwarded",
        }, self.root / "new profile")
        self.assertNotIn("GITHUB_TOKEN", env)
        self.assertEqual(env["PATH"].split(";"), [str(PureWindowsPath("C:/Windows/System32")), str(PureWindowsPath("C:/Windows"))])
        for key in ["APPDATA", "LOCALAPPDATA", "USERPROFILE", "HOME", "TMP", "TEMP"]:
            self.assertTrue(Path(env[key]).is_dir())
            self.assertTrue(Path(env[key]).is_relative_to(self.root))

    def test_waited_process_can_prove_success_from_log_only(self):
        probe = "import pathlib,sys; pathlib.Path(sys.argv[-1]).write_text('BOOT\\nREADY_MARKER\\n', encoding='utf-8')"
        with redirect_stdout(StringIO()):
            check.run_checked([sys.executable, "-c", probe], self.root, self.env,
                              self.root, "good", ("BOOT", "READY_MARKER"), 10)
        self.assertTrue((self.root / "good.godot.log").exists())
        self.assertEqual((self.root / "good.process.log").read_bytes(), b"")

    def test_zero_exit_never_hides_engine_error_or_lack_of_marker(self):
        for content, failure in [("BOOT\nSCRIPT ERROR: fragment", "engine or script error"), ("", "Missing success marker")]:
            with self.subTest(content=content):
                probe = f"import pathlib,sys; pathlib.Path(sys.argv[-1]).write_text({content!r}, encoding='utf-8')"
                with redirect_stderr(StringIO()), self.assertRaisesRegex(ValueError, failure):
                    check.run_checked([sys.executable, "-c", probe], self.root, self.env,
                                      self.root, "bad", ("BOOT",), 10)

    def test_fails_nonzero_exit_and_timeout(self):
        with self.assertRaisesRegex(ValueError, "exited with status 3"):
            check.run_checked([sys.executable, "-c", "raise SystemExit(3)"], self.root, self.env,
                              self.root, "bad-status", (), 10)
        with self.assertRaisesRegex(ValueError, "process deadline"):
            check.run_checked([sys.executable, "-c", "import time; time.sleep(4)"], self.root, self.env,
                              self.root, "deadline", (), 0.25)


if __name__ == "__main__":
    unittest.main()
