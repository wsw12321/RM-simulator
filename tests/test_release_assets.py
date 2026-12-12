#!/usr/bin/env python3
"""Offline fixtures for the same-run release handoff and safe publisher."""

import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import call, patch


from tools.release import release_assets as release


TOOL = Path(__file__).resolve().parents[1] / "tools/release/release_assets.py"
TAG_ENV = {
    "GITHUB_EVENT_NAME": "push",
    "GITHUB_REPOSITORY": "test-owner/example",
    "GITHUB_REF": "refs/tags/v1.0",
    "GITHUB_REF_NAME": "v1.0",
}


class ReleaseAssetsTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name)
        for platform, suffix in release.LEGACY.items():
            folder = self.stage / "legacy" / platform
            folder.mkdir(parents=True)
            archive = folder / f"{release.PREFIX}-v1.0-{platform}{suffix}"
            archive.write_bytes(f"archive fixture for {platform}".encode())
            # The Windows packaging runner writes text-mode CRLF manifests.
            newline = "\r\n" if platform.startswith("windows") else "\n"
            archive.with_name(archive.name + ".sha256").write_bytes(
                f"{release.hash_file(archive)}  {archive.name}{newline}".encode()
            )
        self.godot = self.stage / "godot"
        self.godot.mkdir()
        for name in release.GODOT_FILES:
            (self.godot / name).write_bytes(f"artifact body for {name}".encode())
        (self.godot / release.GODOT_SUMS).write_text(
            "".join(f"{release.hash_file(self.godot / name)}  {name}\n" for name in sorted(release.GODOT_FILES)),
            encoding="ascii",
        )

    def files(self):
        return sorted(path for path in self.stage.rglob("*") if path.is_file())

    def cli(self, project, *flags):
        return subprocess.run(
            [sys.executable, str(TOOL), "--staged", str(self.stage), "--godot-project", project, *flags],
            env={**os.environ, "GITHUB_EVENT_NAME": "workflow_dispatch"},
            text=True, capture_output=True, timeout=10,
        )

    @staticmethod
    def asset(path, **overrides):
        return {
            "name": path.name, "state": "uploaded", "size": path.stat().st_size,
            "digest": f"sha256:{release.hash_file(path)}", **overrides,
        }

    def exercise_publisher(self, metadata, *extra):
        with patch.dict(os.environ, TAG_ENV, clear=True), \
                patch.object(release, "existing_assets", return_value=metadata) as lookup, \
                patch.object(release.subprocess, "run", side_effect=extra or None) as run:
            release.publish(self.files())
            lookup.assert_called_once_with("test-owner/example", "v1.0")
            return [args.args[0] for args in run.call_args_list]

    def test_no_tag_cli_verifies_both_kinds_and_cannot_publish(self):
        result = self.cli("true")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("12 staged release files (6 Godot)", result.stdout)
        result = self.cli("true", "--publish")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("only permitted on a valid v* tag push", result.stderr)

    def test_legacy_only_revision_still_valid(self):
        for path in self.godot.iterdir():
            path.unlink()
        self.godot.rmdir()
        result = self.cli("false")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("6 staged release files (0 Godot)", result.stdout)
        self.assertIn("Expected an artifact directory", self.cli("true").stderr)

    def test_legacy_only_revision_rejects_an_unexpected_godot_payload(self):
        self.assertIn("Unexpected Godot artifact", self.cli("false").stderr)

    def test_tampered_apk_rejected_even_if_name_and_size_are_right(self):
        apk = next(self.godot.glob("*.apk"))
        apk.write_bytes(b"x" * apk.stat().st_size)
        result = self.cli("true")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(f"Checksum mismatch: {apk.name}", result.stderr)

    def test_checksum_coverage_and_duplicate_rejected(self):
        sums = self.godot / release.GODOT_SUMS
        lines = sums.read_text().splitlines()
        for malformed in [lines[:-1], lines + lines[:1], [*lines[:-1], lines[-1].replace("  ", "  ../")]]:
            with self.subTest(malformed=malformed):
                sums.write_text("\n".join(malformed) + "\n")
                result = self.cli("true")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Unexpected checksum coverage or duplicate", result.stderr)

    def test_godot_bundle_prevalidates_checksum_paths_for_platform_diagnostics(self):
        original = release.verify_godot_bundle(self.godot)
        self.assertEqual(set(original), release.GODOT_FILES)
        for name, digest in original.items():
            self.assertEqual(digest, release.hash_file(self.godot / name))
        sums = self.godot / release.GODOT_SUMS
        sums.write_text(sums.read_text().replace("  ", "  outside/", 1))
        with patch.object(release, "hash_file") as read_file:
            with self.assertRaisesRegex(ValueError, "Unexpected checksum coverage"):
                release.verify_godot_bundle(self.godot)
            read_file.assert_not_called()

    def test_extra_legacy_file_or_godot_symlink_is_not_published(self):
        junk = self.stage / "legacy/linux-x86_64/unexpected.txt"
        junk.write_text("no")
        self.assertIn("Expected one legacy package", self.cli("true").stderr)
        junk.unlink()
        apk = next(self.godot.glob("*.apk"))
        apk.unlink()
        apk.symlink_to(next(self.godot.glob("*.zip")))
        self.assertIn("nonempty regular file", self.cli("true").stderr)

    def test_existing_android_signature_sidecar_must_match_the_same_payload(self):
        sidecar = self.godot / release.GODOT_IDSIG
        sidecar.write_bytes(b"apk v4 signature fixture")
        self.assertIn("Unexpected checksum coverage", self.cli("true").stderr)
        sums = self.godot / release.GODOT_SUMS
        sums.write_text(sums.read_text() + f"{release.hash_file(sidecar)}  {sidecar.name}\n")
        result = self.cli("true")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("13 staged release files (7 Godot)", result.stdout)
        metadata = self.asset(sidecar)
        sidecar.write_bytes(b"not the verified sidecar")
        self.assertIn(f"Checksum mismatch: {sidecar.name}", self.cli("true").stderr)
        sidecar.unlink()
        with patch.dict(os.environ, TAG_ENV, clear=True), \
                patch.object(release, "existing_assets", return_value=[metadata]), \
                patch.object(release.subprocess, "run") as gh:
            with self.assertRaisesRegex(ValueError, r"Will not replace or mix.*\.idsig"):
                release.publish(self.files())
            gh.assert_not_called()

    def test_unexpected_godot_asset_not_allowed(self):
        junk = self.godot / f"{release.PREFIX}-godot-unexpected.txt"
        junk.write_text("no")
        self.assertIn(f"unexpected ['{junk.name}']", self.cli("true").stderr)

    def test_mixed_legacy_versions_rejected(self):
        folder = self.stage / "legacy/linux-x86_64"
        archive = next(folder.glob("*.tar.gz"))
        new_archive = archive.with_name(archive.name.replace("v1.0", "v1.1"))
        archive.rename(new_archive)
        next(folder.glob("*.sha256")).unlink()
        new_archive.with_name(new_archive.name + ".sha256").write_text(
            f"{release.hash_file(new_archive)}  {new_archive.name}\n"
        )
        self.assertIn("Legacy artifact versions do not match", self.cli("true").stderr)

    def test_new_release_verifies_tag_and_preserves_the_full_asset_set(self):
        commands = self.exercise_publisher(None)
        self.assertEqual(len(commands), 1)
        command = commands[0]
        self.assertEqual(command[:4], ["gh", "release", "create", "v1.0"])
        self.assertIn("--verify-tag", command)
        self.assertIn("--generate-notes", command)
        self.assertNotIn("--clobber", command)
        self.assertEqual(command[-12:], [str(path) for path in self.files()])

    def test_complete_matching_rerun_and_unrelated_assets_are_noops(self):
        found = [self.asset(path) for path in self.files()] + [{"name": "user-notes.pdf"}]
        self.assertEqual(self.exercise_publisher(found), [])

    def test_matching_partial_attach_uploads_only_missing_binaries_then_checksums(self):
        apk = next(self.godot.glob("*.apk"))
        sums = self.godot / release.GODOT_SUMS
        matching = [self.asset(path) for path in self.files() if path not in {apk, sums}]
        commands = self.exercise_publisher(matching)
        self.assertEqual(len(commands), 2)
        self.assertEqual([cmd[-1] for cmd in commands], [str(apk), str(sums)])
        for command in commands:
            self.assertEqual(command[:4], ["gh", "release", "upload", "v1.0"])
            self.assertNotIn("--clobber", command)

    def test_existing_conflicting_or_unverified_asset_prevents_any_upload(self):
        for path in [next(self.godot.glob("*.apk")), self.godot / release.GODOT_SUMS]:
            for bad in [
                [self.asset(path, digest="sha256:" + "0" * 64)],
                [self.asset(path, digest=None)],
                [self.asset(path, state="starter")],
                [self.asset(path, size=0)],
                [self.asset(path), self.asset(path)],
            ]:
                with self.subTest(path=path.name, bad=bad), patch.dict(os.environ, TAG_ENV, clear=True), \
                        patch.object(release, "existing_assets", return_value=bad), \
                        patch.object(release.subprocess, "run") as gh:
                    with self.assertRaisesRegex(ValueError, r"Will not replace or mix"):
                        release.publish(self.files())
                    gh.assert_not_called()

    def test_api_failure_and_partial_upload_failure_stop_before_checksums(self):
        api_fail = subprocess.CalledProcessError(1, ["gh", "api"])
        upload_fail = subprocess.CalledProcessError(1, ["gh", "release", "upload"])
        with patch.dict(os.environ, TAG_ENV, clear=True), \
                patch.object(release, "existing_assets", side_effect=api_fail), \
                patch.object(release.subprocess, "run") as run:
            with self.assertRaises(subprocess.CalledProcessError):
                release.publish(self.files())
            run.assert_not_called()
        with patch.dict(os.environ, TAG_ENV, clear=True), \
                patch.object(release, "existing_assets", return_value=[]), \
                patch.object(release.subprocess, "run", side_effect=upload_fail) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                release.publish(self.files())
            run.assert_called_once()
            self.assertTrue(all(not arg.endswith((".sha256", release.GODOT_SUMS)) for arg in run.call_args.args[0]))

    def test_existing_draft_lookup_and_paginated_json(self):
        rows = [
            {"id": 2, "tag_name": "v2.0", "draft": False},
            {"id": 1, "tag_name": "v1.0", "draft": True},
        ]
        with patch.object(release, "gh_json_rows", side_effect=[rows, []]) as query:
            self.assertEqual(release.existing_assets("test-owner/example", "v1.0"), [])
            self.assertEqual(query.call_args_list, [
                call("repos/test-owner/example/releases?per_page=100"),
                call("repos/test-owner/example/releases/1/assets?per_page=100"),
            ])
        output = subprocess.CompletedProcess([], 0, stdout="\n".join(map(json.dumps, rows)) + "\n")
        with patch.object(release.subprocess, "run", return_value=output) as gh:
            self.assertEqual(release.gh_json_rows("fake"), rows)
            self.assertEqual(gh.call_args.args[0], ["gh", "api", "--paginate", "--jq", ".[]", "fake"])
            self.assertTrue(gh.call_args.kwargs["check"])


if __name__ == "__main__":
    unittest.main()
