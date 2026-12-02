#!/usr/bin/env python3
"""Non-release paired Windows headless diagnostics under the same native runner."""
from __future__ import annotations

import argparse
import configparser
import difflib
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import time
import zipfile

import windows_runtime_gate as base

SOURCE_TREE = "e5c494c74d4dcecab5e72fd16b975ede2977fc24"
RC_COMMIT = "7c97c297793ce4711679491d34693a5719a79ebe"
FIX_MERGE = "e9f569b48dc497f641637e22be11c5b571f3bad4"
ORIGINAL_VERSION = "4.3.stable.official.77dcf97d8"
RC_VERSION = "4.8.rc1.official.7c97c2977"
RC_RELEASE = "https://github.com/godotengine/godot-builds/releases/download/4.8-rc1/"
EDITOR_STEM = "Godot_v4.8-rc1_win64"
EDITOR = EDITOR_STEM + ".exe.zip"
TEMPLATES = "Godot_v4.8-rc1_export_templates.tpz"
SUMS = "SHA512-SUMS.txt"
ASSETS = {
    SUMS: (5460, "70430d3ac390307b2eca407075396786319e5e331f67be39784f549ecaae83fe"),
    EDITOR: (67985648, "ae312371660c96c517aa0af6a20bab368a213fa130ec02b45b4c7b160f11c71f"),
    TEMPLATES: (1341831420, "eacde194977d101849d283f58bae8cdabbf138eebf010c7d6ef265f9682be134"),
}
SIGNAL = re.compile(r"Attempt to disconnect a nonexistent connection .*Signal: '(tree_entered|tree_exiting)'")
COUNTS = {"DRIVING_KEYBOARD_FOCUS_OK": 4, "DRIVING_FREE_PRACTICE_OK": 51}
FONT_IMPORT = "visual/type/pitwall-han.otf.import"
RC_FONT_DEFAULTS = {"modulate_color_glyphs": "false", "keep_rounding_remainders": "true"}


def sha(path, algorithm="sha256"):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algorithm).hexdigest()


def verify_download(path, filename):
    size, digest = ASSETS[filename]
    if path.stat().st_size != size or sha(path) != digest:
        raise ValueError(f"official asset size/SHA256 mismatch: {filename}")


def get_asset(work, filename):
    path = work / filename
    size, _ = ASSETS[filename]
    subprocess.run([
        "curl.exe", "--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--retry", "1",
        "--connect-timeout", "20", "--max-time", "180", "--max-filesize", str(size),
        "--output", str(path), RC_RELEASE + filename,
    ], check=True, timeout=210)
    verify_download(path, filename)
    return path


def official_sha512(sums, filename):
    pattern = re.compile(r"^([0-9a-fA-F]{128})[ \t]+\*?" + re.escape(filename) + r"$")
    matches = [m[1].lower() for line in sums.splitlines() if (m := pattern.fullmatch(line))]
    if len(matches) != 1:
        raise ValueError(f"missing or ambiguous official SHA512 entry: {filename}")
    return matches[0]


def verified_assets(work):
    verified = {}
    sums = get_asset(work, SUMS).read_text(encoding="utf-8")
    verified[SUMS] = {"sha256": ASSETS[SUMS][1]}
    for filename in (EDITOR, TEMPLATES):
        expected = official_sha512(sums, filename)
        path = get_asset(work, filename)
        if sha(path, "sha512") != expected:
            raise ValueError(f"official asset SHA512 mismatch: {filename}")
        verified[filename] = {"sha256": ASSETS[filename][1], "sha512": expected, "bytes": ASSETS[filename][0]}
    return verified


def copy_member(archive, name, path, cap):
    matches = [entry for entry in archive.infolist() if entry.filename == name]
    if len(matches) != 1 or matches[0].is_dir() or not 0 < matches[0].file_size <= cap:
        raise ValueError(f"missing, duplicate or excessive archive member: {name}")
    # Use only a fixed destination; no upstream ZIP paths are extracted verbatim.
    with archive.open(matches[0]) as member, path.open("xb") as out:
        shutil.copyfileobj(member, out)


def stage_toolchain(work, env):
    editor_dir = work / "editor"
    editor_dir.mkdir()
    with zipfile.ZipFile(work / EDITOR) as archive:
        for name in (EDITOR_STEM + ".exe", EDITOR_STEM + "_console.exe"):
            copy_member(archive, name, editor_dir / name, 250_000_000)
    target = Path(env["APPDATA"]) / "Godot" / "export_templates" / "4.8.rc1"
    target.mkdir(parents=True)
    with zipfile.ZipFile(work / TEMPLATES) as archive:
        copy_member(archive, "templates/version.txt", target / "version.txt", 64)
        if (target / "version.txt").read_text(encoding="ascii").strip() != "4.8.rc1":
            raise ValueError("official template archive version is not 4.8.rc1")
        for name in ("windows_release_x86_64.exe", "windows_debug_x86_64.exe"):
            copy_member(archive, "templates/" + name, target / name, 250_000_000)
    return editor_dir / (EDITOR_STEM + "_console.exe"), target / "windows_release_x86_64.exe"


def git(source, *arguments):
    return subprocess.check_output(["git", "-C", str(source), *arguments], text=True, timeout=30).strip()


def verify_source_checkout(source):
    if git(source, "rev-parse", "HEAD") != base.COMMIT or git(source, "rev-parse", "HEAD^{tree}") != SOURCE_TREE:
        raise ValueError("separate checkout is not the exact #32 source commit and tree")
    if git(source, "status", "--porcelain=v1", "--untracked-files=all"):
        raise ValueError("original exact-source checkout is not clean")


def stage_project(source, work):
    archive = work / "project.zip"
    git(source, "archive", "--format=zip", "--output", str(archive), base.COMMIT, "godot")
    destination = work / "project"
    destination.mkdir()
    hashes = {}
    with zipfile.ZipFile(archive) as zipped:
        for entry in zipped.infolist():
            path = (destination / entry.filename).resolve()
            if not path.is_relative_to(destination.resolve() / "godot"):
                raise ValueError("unexpected path in the exact source archive")
            if entry.is_dir():
                path.mkdir(parents=True, exist_ok=True)
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                copy_member(zipped, entry.filename, path, 100_000_000)
                hashes[path] = sha(path)
    project = destination / "godot"
    if not (project / "export_presets.cfg").is_file() or not (project / "project.godot").is_file():
        raise ValueError("pinned project or original Windows export preset missing")
    return project, hashes


def run(command, cwd, env, log, timeout):
    started = time.monotonic()
    with log.open("xb") as output:
        process = subprocess.Popen(command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT)
        timed_out = False
        try:
            process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            subprocess.run(
                ["taskkill.exe", "/PID", str(process.pid), "/T", "/F"],
                stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT, check=False, timeout=15,
            )
            process.wait(timeout=10)
    return {
        "exit": process.returncode, "timed_out": timed_out,
        "elapsed_seconds": round(time.monotonic() - started, 3),
    }


def clean(text):
    return base.ANSI.sub("", text)


def engine_checks(text, result):
    failures = []
    if result["timed_out"]:
        failures.append("deadline exceeded")
    if result["exit"] != 0:
        failures.append(f"expected zero exit, got {result['exit']!r}")
    if base.ERROR.search(text):
        failures.append("recorded engine/script error")
    if base.LEAK.search(text):
        failures.append("recorded engine shutdown leak")
    return failures


def classify_runtime(stdout, engine, result, version, marker):
    stdout, engine = clean(stdout), clean(engine)
    combined = stdout + "\n" + engine
    failures = engine_checks(combined, result)
    if not engine.strip():
        failures.append("engine log missing or empty")
    banner = re.compile(r"^Godot Engine v" + re.escape(version) + r"(?:[ \t-]|$)", re.M)
    if not banner.search(combined):
        failures.append(f"expected startup version {version}")
    matches = []
    if marker:
        completion = re.compile(r"^" + re.escape(marker) + r" checks=(\d+) failures=(\d+)\s*$", re.M)
        matches = sorted({(int(checks), int(errors)) for checks, errors in completion.findall(combined)})
        if matches != [(COUNTS[marker], 0)]:
            failures.append(f"expected {marker} checks={COUNTS[marker]} failures=0")
    # Channels may duplicate lines. Report them separately rather than summing them.
    selected = {
        channel: {signal: SIGNAL.findall(text).count(signal) for signal in ("tree_entered", "tree_exiting")}
        for channel, text in (("engine_log", engine), ("stdout", stdout))
    }
    return {
        "status": "failed" if failures else "passed_headless_only",
        "failures": failures, "marker": marker, "checks_failures": matches,
        "signal_disconnect_lines": selected,
        "warnings": [line for line in engine.splitlines() if "WARNING:" in line],
    }


def exercise(exe, variant, output, version):
    variant_dir = output / variant
    variant_dir.mkdir()
    cases = []
    for name, arguments, marker in base.CASES:
        case = variant_dir / name
        case.mkdir()
        env = base.isolated_environment(case / "userdata", scripted=marker is not None)
        log = case / "engine.log"
        stdout = case / "stdout.log"
        result = run(
            [str(exe), "--headless", "--audio-driver", "Dummy", "--log-file", str(log), *arguments],
            case, env, stdout, 60,
        )
        cases.append({"name": name, **result, **classify_runtime(
            stdout.read_text(encoding="utf-8", errors="replace"),
            log.read_text(encoding="utf-8", errors="replace") if log.is_file() else "",
            result, version, marker,
        )})
    return cases


def import_config(text):
    config = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=True)
    config.optionxform = str
    config.read_string(text)
    if config.defaults() or set(config.sections()) != {"remap", "deps", "params"}:
        raise ValueError("unexpected font importer sections")
    return {section: dict(config[section]) for section in config.sections()}


def font_migration_is_official_default_addition(original, current):
    # Do not allow removal, replacement, or any other new key.
    expected = import_config(original)
    if RC_FONT_DEFAULTS.keys() & expected["params"].keys():
        return False
    expected["params"].update(RC_FONT_DEFAULTS)
    return import_config(current) == expected


def generated_import_metadata(relative, project, hashes):
    for suffix in (".import", ".uid"):
        if relative.endswith(suffix) and project / relative.removesuffix(suffix) in hashes:
            return True
    return False


def verify_disposable_project(project, hashes, font_before, output, report, phase):
    errors = []
    for path, digest in hashes.items():
        relative = path.relative_to(project).as_posix()
        if path.is_file() and sha(path) == digest:
            continue
        if relative != FONT_IMPORT or phase == "editor-version" or not path.is_file() or path.stat().st_size > 8192:
            errors.append("changed source file: " + relative)
            continue
        after = path.read_bytes()
        before_text = font_before.decode("utf-8")
        after_text = after.decode("utf-8")
        delta = "".join(difflib.unified_diff(
            before_text.splitlines(keepends=True), after_text.splitlines(keepends=True),
            fromfile="pinned/" + FONT_IMPORT, tofile="disposable/" + FONT_IMPORT,
        ))
        (output / ("font-import-" + phase + ".log")).write_text(delta, encoding="utf-8")
        activity = {
            "path": relative, "before_sha256": digest, "after_sha256": sha(path), "diff": delta,
            "font_sha256": hashes[project / relative.removesuffix(".import")],
        }
        report.setdefault("font_import_migration", {})[phase] = activity
        try:
            accepted = font_migration_is_official_default_addition(before_text, after_text)
        except (ValueError, configparser.Error):
            accepted = False
        activity["official_defaults_only"] = accepted
        if not accepted:
            errors.append("font import generated settings changed beyond the two documented rc1 defaults")
    generated = []
    for path in project.rglob("*"):
        relative = path.relative_to(project).as_posix()
        if relative.startswith(".godot/") or not path.is_file() or path in hashes:
            continue
        if not generated_import_metadata(relative, project, hashes):
            errors.append("new non-import project file: " + relative)
        else:
            generated.append(relative)
    report["generated_metadata"] = sorted(generated)
    return errors


def build_candidate(source, work, output, report):
    verify_source_checkout(source)
    try:
        return _build_candidate(source, work, output, report)
    finally:
        verify_source_checkout(source)
        report["original_checkout_clean_before_and_after"] = True


def _build_candidate(source, work, output, report):
    project, hashes = stage_project(source, work)
    font_before = (project / FONT_IMPORT).read_bytes()
    report["source_file_count"] = len(hashes)
    report["official_assets"] = verified_assets(work)
    env = base.isolated_environment(work / "editor-userdata", scripted=False)
    editor, template = stage_toolchain(work, env)
    report["template_exe_sha256"] = sha(template)
    candidate = work / "candidate"
    candidate.mkdir()
    executable = candidate / "rmuc-tactics-lab-windows-rc1-diagnostic.exe"
    builds = []
    report["build_steps"] = builds
    for name, flags, timeout in (
        ("editor-version", ["--version"], 20),
        ("project-import", ["--headless", "--path", str(project), "--import"], 100),
        ("windows-export", ["--headless", "--path", str(project), "--export-release", "Windows", str(executable)], 100),
    ):
        log = output / (name + ".log")
        result = run([str(editor), *flags], work, env, log, timeout)
        text = clean(log.read_text(encoding="utf-8", errors="replace"))
        errors = engine_checks(text, result)
        if RC_VERSION not in text and name == "editor-version":
            errors.append("unexpected editor version")
        errors.extend(verify_disposable_project(project, hashes, font_before, output, report, name))
        builds.append({"name": name, **result, "failures": errors})
        if errors:
            raise RuntimeError(f"candidate stopped at {name}: {', '.join(errors)}")
    if not executable.is_file() or executable.stat().st_size <= template.stat().st_size:
        raise ValueError("candidate is missing an embedded payload")
    report["candidate_payload"] = {
        "exe_sha256": sha(executable), "bytes": executable.stat().st_size,
        "sidecars": sorted(p.name for p in candidate.iterdir() if p != executable),
    }
    if report["candidate_payload"]["sidecars"]:
        raise ValueError("candidate is not a comparable standalone Windows executable")
    return executable


def variant_status(cases):
    if len(cases) != len(base.CASES):
        return "not_completed"
    return "failed" if any(c["failures"] for c in cases) else "passed_headless_only"


def write_report(output, report):
    for variant in report["variants"].values():
        variant["status"] = variant_status(variant["cases"])
    (output / "comparison.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# Windows comparison: exact original vs experimental 4.8 rc1",
        "", f"Same application source: {base.COMMIT}; graphics: **NOT TESTED**.",
        "The original is not superseded. The candidate is not an upgrade or a release.",
        "",
    ]
    for label, variant in report["variants"].items():
        lines.append(f"- {label} ({variant['version']}): **{variant['status']}**")
        for case in variant["cases"]:
            counts = case["signal_disconnect_lines"]["engine_log"]
            lines.append(f"  - {case['name']}: exit {case['exit']}, {case['status']}, "
                         f"signal disconnects (engine.log): {sum(counts.values())}; "
                         f"assertion counts: {case['checks_failures']}")
            for error in case["failures"]:
                lines.append("    - " + error)
        if variant.get("blocked"):
            lines.append("  - " + variant["blocked"])
    lines.extend(["", "Strict failures in either side fail this job. Raw errors and warnings are preserved.",
                  "Even a difference does not isolate the upstream change from other engine changes."])
    (output / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("source", "artifact", "metadata", "output", "work"):
        parser.add_argument("--" + option, type=Path, required=True)
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("requires the native Windows runner")
    work, output = args.work.resolve(), args.output.resolve()
    if output.exists() or work.exists() or output.is_relative_to(work) or work.is_relative_to(output):
        parser.error("choose two distinct fresh directories")
    work.mkdir(parents=True)
    output.mkdir(parents=True)
    original = {"version": ORIGINAL_VERSION, "rebuilt": False, "cases": []}
    candidate = {"version": RC_VERSION, "rebuilt": False, "cases": []}
    report = {
        "schema": 1, "source_commit": base.COMMIT, "source_tree": SOURCE_TREE,
        "candidate_engine_commit": RC_COMMIT, "upstream_fix_merge": FIX_MERGE,
        "platform": platform.platform(), "runner_image_version": os.environ.get("ImageVersion"),
        "graphics": "NOT_TESTED", "variants": {"original-official-4.3": original, "experimental-official-4.8-rc1": candidate},
    }
    try:
        try:
            original["provenance"] = base.verify_package(
                args.artifact.resolve(), json.loads(args.metadata.read_text(encoding="utf-8-sig")),
            )
            exe = work / base.EXE
            shutil.copyfile(args.artifact / base.EXE, exe)
            if sha(exe) != base.PINNED[base.EXE]:
                raise ValueError("original approved artifact copy differs")
            original["cases"] = exercise(exe, "original-43", output, ORIGINAL_VERSION)
        except (OSError, RuntimeError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
            original["blocked"] = f"{type(error).__name__}: {error}"
            candidate["blocked"] = "original provenance/runtime infrastructure failed; no comparable candidate"
        else:
            try:
                exe = build_candidate(args.source.resolve(), work, output, candidate)
                candidate["rebuilt"] = True
                candidate["cases"] = exercise(exe, "experimental-48rc1", output, RC_VERSION)
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
                candidate["blocked"] = f"{type(error).__name__}: {error}"
    finally:
        write_report(output, report)
    return 0 if all(variant_status(v["cases"]) == "passed_headless_only" for v in (original, candidate)) else 1


if __name__ == "__main__":
    raise SystemExit(main())
