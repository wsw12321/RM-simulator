#!/usr/bin/env python3
"""Validate same-run release payloads; publish only missing, non-conflicting assets."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess


LEGACY = {"linux-x86_64": ".tar.gz", "macos-universal": ".tar.gz", "windows-x86_64": ".zip"}
PREFIX = "rmuc-tactics-lab"
GODOT_FILES = {f"{PREFIX}-godot-{suffix}" for suffix in (
    "linux-x86_64", "linux-x86_64.tar.gz",
    "windows-x86_64.exe", "windows-x86_64.zip", "android-arm64.apk",
)}
GODOT_SUMS = "SHA256SUMS.txt"
# Current Android signing tools also emit this incremental-install signature.
# Keep it covered by the same manifest when present; never publish an unknown extra.
GODOT_IDSIG = f"{PREFIX}-godot-android-arm64.apk.idsig"
SUM_LINE = re.compile(r"([0-9a-f]{64})  (\S+)")


def real_dir(path):
    if path.is_symlink() or not path.is_dir():
        raise ValueError(f"Expected an artifact directory: {path}")
    return path


def hash_file(path):
    if path.is_symlink() or not path.is_file() or not path.stat().st_size:
        raise ValueError(f"Expected a nonempty regular file: {path}")
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_checksums(manifest, expected):
    if manifest.is_symlink() or not manifest.is_file() or manifest.stat().st_size > 8192:
        raise ValueError(f"Invalid checksum file: {manifest.name}")
    lines = [SUM_LINE.fullmatch(line) for line in manifest.read_text(encoding="ascii").splitlines()]
    if any(line is None for line in lines):
        raise ValueError(f"Invalid checksum line: {manifest.name}")
    entries = {line[2]: line[1] for line in lines}
    if len(entries) != len(lines) or set(entries) != expected:
        raise ValueError(f"Unexpected checksum coverage or duplicate in {manifest.name}")
    for name, digest in entries.items():
        if hash_file(manifest.parent / name) != digest:
            raise ValueError(f"Checksum mismatch: {name}")
    return entries


def verify_godot_bundle(godot):
    """Return digests only after validating the expected Godot artifact set."""
    real_dir(godot)
    required = GODOT_FILES | {GODOT_SUMS}
    names = {path.name for path in godot.iterdir()}
    missing = required - names
    unexpected = names - (required | {GODOT_IDSIG})
    if missing or unexpected:
        raise ValueError(f"Invalid Godot asset set (missing {sorted(missing)!r}; unexpected {sorted(unexpected)!r})")
    return verify_checksums(godot / GODOT_SUMS, names - {GODOT_SUMS})


def read_payload(staged, has_godot):
    legacy = real_dir(staged / "legacy")
    if {path.name for path in legacy.iterdir()} != set(LEGACY):
        raise ValueError("Expected exactly the three legacy platform artifacts")
    payload, versions = [], set()
    for platform, suffix in LEGACY.items():
        folder = real_dir(legacy / platform)
        names = {path.name for path in folder.iterdir()}
        files = names - {name for name in names if name.endswith(".sha256")}
        if len(files) != 1:
            raise ValueError(f"Expected one legacy package for {platform}")
        archive = next(iter(files))
        match = re.fullmatch(
            rf"{PREFIX}-([A-Za-z0-9][A-Za-z0-9._+-]*)-{platform}{re.escape(suffix)}", archive,
        )
        if not match or names != {archive, archive + ".sha256"}:
            raise ValueError(f"Unexpected legacy assets for {platform}")
        versions.add(match[1])
        manifest = folder / (archive + ".sha256")
        verify_checksums(manifest, files)
        payload.extend([folder / archive, manifest])
    if len(versions) != 1:
        raise ValueError("Legacy artifact versions do not match")

    godot = staged / "godot"
    godot_count = 0
    if has_godot:
        names = set(verify_godot_bundle(godot)) | {GODOT_SUMS}
        payload.extend(godot / name for name in sorted(names))
        godot_count = len(names)
    elif godot.exists() or godot.is_symlink():
        raise ValueError("Unexpected Godot artifact for a revision without Godot")
    print(f"Verified {len(payload)} staged release files ({godot_count} Godot).")
    return payload


def gh_json_rows(endpoint):
    result = subprocess.run(
        ["gh", "api", "--paginate", "--jq", ".[]", endpoint],
        check=True, stdout=subprocess.PIPE, text=True, timeout=180,
    )
    rows = [json.loads(line) for line in result.stdout.splitlines() if line.strip()]
    if not all(isinstance(row, dict) for row in rows):
        raise ValueError("Unexpected GitHub release API response")
    return rows


def existing_assets(repository, tag):
    endpoint = f"repos/{repository}/releases"
    # Listing includes drafts visible to the write token, unlike lookup by published tag alone.
    # API errors are never interpreted as a missing release.
    releases = [row for row in gh_json_rows(endpoint + "?per_page=100") if row.get("tag_name") == tag]
    if not releases:
        return None
    if len(releases) != 1 or type(releases[0].get("id")) is not int or releases[0]["id"] <= 0:
        raise ValueError(f"Ambiguous release for {tag}")
    return gh_json_rows(f"{endpoint}/{releases[0]['id']}/assets?per_page=100")


def missing_assets(payload, existing):
    by_name = {path.name: path for path in payload}
    accepted, conflicts = set(), set()
    for asset in existing:
        name = asset.get("name")
        if not isinstance(name, str):
            raise ValueError("Invalid GitHub release asset name")
        if name not in by_name:
            if GODOT_SUMS in by_name and name == GODOT_IDSIG:
                conflicts.add(name)  # A stale sidecar must not be paired with this run's APK.
            continue  # Leave manually attached, unrelated files alone.
        path = by_name[name]
        if (name in accepted or asset.get("state") != "uploaded"
                or asset.get("size") != path.stat().st_size
                or asset.get("digest") != f"sha256:{hash_file(path)}"):
            conflicts.add(name)
        accepted.add(name)
    if conflicts:
        raise ValueError(f"Will not replace or mix existing release assets: {', '.join(sorted(conflicts))}")
    return [path for path in payload if path.name not in accepted]


def publish(payload):
    repository = os.environ.get("GITHUB_REPOSITORY", "")
    tag = os.environ.get("GITHUB_REF_NAME", "")
    if (os.environ.get("GITHUB_EVENT_NAME") != "push"
            or os.environ.get("GITHUB_REF") != f"refs/tags/{tag}"
            or not re.fullmatch(r"v[A-Za-z0-9._+-]*", tag)
            or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository)):
        raise ValueError("Publishing is only permitted on a valid v* tag push")

    def mutate(command, paths, *flags):
        subprocess.run(
            ["gh", "release", command, tag, "--repo", repository, *flags, *(str(path) for path in paths)],
            check=True, timeout=600,
        )

    existing = existing_assets(repository, tag)
    if existing is None:
        # gh uploads to a draft before publishing a new release. Never create a missing tag.
        mutate("create", payload, "--verify-tag", "--title", f"RMUC Tactics Lab {tag}", "--generate-notes")
        return
    missing = missing_assets(payload, existing)  # Complete preflight before any mutation.
    if not missing:
        print("All existing release assets match; nothing uploaded.")
        return
    sums = {path for path in missing if path.name == GODOT_SUMS or path.suffix == ".sha256"}
    for batch in ([path for path in missing if path not in sums], [path for path in missing if path in sums]):
        if batch:
            mutate("upload", batch)  # No clobber: even a race with a manual upload cannot replace bytes.


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staged", type=Path, default=Path(os.environ.get("RUNNER_TEMP", ".")) / "rm-release")
    parser.add_argument("--godot-project", choices=("true", "false"), required=True)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    try:
        payload = read_payload(args.staged, args.godot_project == "true")
        if args.publish:
            publish(payload)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Release asset check failed: {error}\n")


if __name__ == "__main__":
    main()
