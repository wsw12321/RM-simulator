#!/usr/bin/env python3
"""Compare two explicitly NON-SHIPPABLE Windows QA fixtures on stock engines."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import zipfile

import windows_engine_ab as ab
import windows_runtime_gate as gate

STABLE_URL = "https://github.com/godotengine/godot-builds/releases/download/4.3-stable/"
STABLE_EDITOR = "Godot_v4.3-stable_win64"
STABLE_TEMPLATE = "Godot_v4.3-stable_export_templates.tpz"
STABLE_SIZES = {ab.SUMS: 4172, STABLE_EDITOR + ".exe.zip": 57381972, STABLE_TEMPLATE: 1073228327}
FIXTURE_DIRECTORY = "_rm_qa_only"
FIXTURE_FILES = ("fixture.gd", "fixture.tscn")
PROBES = {
    "focus": ("tests/training/keyboard_focus_smoke.gd", "DRIVING_KEYBOARD_FOCUS_OK"),
    "free-practice": ("tests/training/free_practice_smoke.gd", "DRIVING_FREE_PRACTICE_OK"),
}
STABLE_LABEL = "stock-4.3"
RC_LABEL = "stock-4.8-rc1"
VERSIONS = {STABLE_LABEL: ab.ORIGINAL_VERSION, RC_LABEL: ab.RC_VERSION}


def overlay_settings(text):
    replacements = (
        ('config/name="RM Tactics Lab"', 'config/name="RM Tactics Lab [INTERNAL QA ONLY]"'),
        ('run/main_scene="res://scenes/main.tscn"', 'run/main_scene="res://_rm_qa_only/fixture.tscn"'),
    )
    lines = text.splitlines(keepends=True)
    for before, after in replacements:
        indices = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == before]
        if len(indices) != 1:
            raise ValueError("expected exactly one pinned project setting: " + before)
        i = indices[0]
        lines[i] = after + lines[i][len(before):]
    return "".join(lines)


def overlay_windows_preset(text):
    # Both QA fixtures omit cosmetic PE icon/version stamping. Stock 4.3
    # tries to spawn the optional rcedit helper on Windows otherwise.
    normalized = text.replace("\r\n", "\n")
    if normalized.count('\n[preset.1]\n\nname="Windows"\nplatform="Windows Desktop"\n') != 1:
        raise ValueError("expected the pinned Windows Desktop preset")
    header = "\n[preset.1.options]\n"
    if normalized.count(header) != 1 or re.search(r"(?m)^\s*application/modify_resources\s*=", normalized):
        raise ValueError("ambiguous cosmetic Windows resource option")
    linebreak = "\r\n" if "\r\n" in text else "\n"
    original_header = header.replace("\n", linebreak)
    return text.replace(original_header, original_header + linebreak + "application/modify_resources=false" + linebreak, 1)


def add_fixture(project, hashes, fixture):
    path = project / "project.godot"
    with path.open(encoding="utf-8", newline="") as original:
        settings = original.read()
    changes = {"project.godot_before": ab.sha(path)}
    with path.open("w", encoding="utf-8", newline="") as staged:
        staged.write(overlay_settings(settings))
    hashes[path] = ab.sha(path)
    changes["project.godot_fixture"] = hashes[path]
    preset = project / "export_presets.cfg"
    changes["export_presets.cfg_before"] = ab.sha(preset)
    with preset.open(encoding="utf-8", newline="") as original:
        settings = original.read()
    with preset.open("w", encoding="utf-8", newline="") as staged:
        staged.write(overlay_windows_preset(settings))
    hashes[preset] = ab.sha(preset)
    changes["export_presets.cfg_fixture"] = hashes[preset]
    destination = project / FIXTURE_DIRECTORY
    destination.mkdir()  # Unexpected fixture in the original package must fail.
    for name in FIXTURE_FILES:
        resource = fixture / name
        if not resource.is_file() or resource.is_symlink() or resource.stat().st_size > 16_384:
            raise ValueError("missing or invalid QA-only resource: " + name)
        path = destination / name
        path.write_bytes(resource.read_bytes())
        hashes[path] = ab.sha(path)
        changes[path.relative_to(project).as_posix()] = hashes[path]
    canonical = "\n".join(
        f"{name} {digest}" for name, digest in sorted((p.relative_to(project).as_posix(), h) for p, h in hashes.items())
    )
    changes["identical_fixture_input_sha256"] = hashlib.sha256(canonical.encode("utf-8")).hexdigest()
    changes["original_probe_sha256"] = {name: hashes[project / script] for name, (script, _) in PROBES.items()}
    return changes


def stable_asset(work, name):
    path = work / name
    size = STABLE_SIZES[name]
    subprocess.run([
        "curl.exe", "--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--retry", "1",
        "--connect-timeout", "20", "--max-time", "180", "--max-filesize", str(size),
        "--output", str(path), STABLE_URL + name,
    ], check=True, timeout=210)
    if path.stat().st_size != size:
        raise ValueError("official 4.3 asset size mismatch: " + name)
    return path


def toolchain(label, work, output, env, report):
    if label == RC_LABEL:
        report["official_assets"] = ab.verified_assets(work)
        return ab.stage_toolchain(work, env)

    manifest = stable_asset(work, ab.SUMS)
    (output / "godot-43-official-checksums.log").write_bytes(manifest.read_bytes())
    official_sums = manifest.read_text(encoding="utf-8")
    report["official_assets"] = {ab.SUMS: {"sha256": ab.sha(manifest), "bytes": manifest.stat().st_size}}
    for name in (STABLE_EDITOR + ".exe.zip", STABLE_TEMPLATE):
        expected = ab.official_sha512(official_sums, name)
        path = stable_asset(work, name)
        if ab.sha(path, "sha512") != expected:
            raise ValueError("official 4.3 SHA-512 mismatch: " + name)
        report["official_assets"][name] = {
            "sha512": expected, "sha256": ab.sha(path), "bytes": path.stat().st_size,
        }
    target = Path(env["APPDATA"]) / "Godot" / "export_templates" / "4.3.stable"
    target.mkdir(parents=True)
    editor = work / "editor"
    editor.mkdir()
    with zipfile.ZipFile(work / (STABLE_EDITOR + ".exe.zip")) as archive:
        for name in (STABLE_EDITOR + ".exe", STABLE_EDITOR + "_console.exe"):
            ab.copy_member(archive, name, editor / name, 250_000_000)
    with zipfile.ZipFile(work / STABLE_TEMPLATE) as archive:
        ab.copy_member(archive, "templates/version.txt", target / "version.txt", 64)
        if (target / "version.txt").read_text(encoding="ascii").strip() != "4.3.stable":
            raise ValueError("official template archive version is not 4.3.stable")
        for name in ("windows_release_x86_64.exe", "windows_debug_x86_64.exe"):
            ab.copy_member(archive, "templates/" + name, target / name, 250_000_000)
    return editor / (STABLE_EDITOR + "_console.exe"), target / "windows_release_x86_64.exe"


def build(label, work, output, project, hashes, report):
    env = gate.isolated_environment(work / "editor-userdata", scripted=False)
    editor, template = toolchain(label, work, output, env, report)
    report["official_template_exe_sha256"] = ab.sha(template)
    payload = work / "fixture-payload"
    payload.mkdir()
    executable = payload / ("internal-qa-only-rm-" + label + ".exe")
    font_before = (project / ab.FONT_IMPORT).read_bytes()
    report["build_steps"] = []
    for step, arguments, timeout in (
        ("editor-version", ["--version"], 25),
        ("profile-import", ["--headless", "--path", str(project), "--import"], 110),
        ("qa-only-export", ["--headless", "--path", str(project), "--export-release", "Windows", str(executable)], 110),
    ):
        log = output / (step + ".log")
        result = ab.run([str(editor), *arguments], work, env, log, timeout)
        stdout = ab.clean(log.read_text(encoding="utf-8", errors="replace"))
        errors = ab.engine_checks(stdout, result)
        if step == "editor-version" and VERSIONS[label] not in stdout.splitlines():
            errors.append("official editor version mismatch")
        errors += ab.verify_disposable_project(project, hashes, font_before, output, report, step)
        if label == STABLE_LABEL and report.get("font_import_migration"):
            errors.append("4.3 unexpectedly rewrote the tracked font metadata")
        report["build_steps"].append({"step": step, **result, "failures": errors})
        if errors:
            raise RuntimeError(step + ": " + "; ".join(errors))
    if not executable.is_file() or executable.stat().st_size <= template.stat().st_size:
        raise ValueError("QA-only EXE did not include an embedded PCK")
    sidecars = sorted(p.name for p in payload.iterdir() if p != executable)
    report["fixture_exe"] = {"sha256": ab.sha(executable), "bytes": executable.stat().st_size, "sidecars": sidecars}
    if sidecars:
        raise ValueError("QA-only fixture not a standalone executable")
    return executable


def check_fixture_launch(result, stdout, engine, version, mode):
    report = ab.classify_runtime(stdout, engine, result, version, PROBES[mode][1])
    combined = ab.clean(stdout + "\n" + engine)
    expected = re.escape("RM_WINDOWS_INTERNAL_FIXTURE " + mode)
    if not re.search(r"^" + expected + r"[ \t]*\r?$", combined, re.M):
        report["failures"].append("QA-only main-scene dispatcher marker missing")
        report["status"] = "failed"
    return report


def exercise(executable, output, label, variant):
    for mode in PROBES:
        case = output / mode
        case.mkdir()
        env = gate.isolated_environment(case / "userdata", scripted=True)
        engine_log, stdout_log = case / "engine.log", case / "stdout.log"
        result = ab.run(
            [str(executable), "--headless", "--audio-driver", "Dummy", "--log-file", str(engine_log),
             "--fixed-fps", "60", "--", mode],
            case, env, stdout_log, 35,
        )
        engine = engine_log.read_text(encoding="utf-8", errors="replace") if engine_log.is_file() else ""
        stdout = stdout_log.read_text(encoding="utf-8", errors="replace")
        verdict = check_fixture_launch(result, stdout, engine, VERSIONS[label], mode)
        variant["cases"].append({"mode": mode, **result, **verdict})


def status(variant):
    if variant.get("blocked") or len(variant["cases"]) != len(PROBES):
        return "not_completed"
    return "failed" if any(c["failures"] for c in variant["cases"]) else "passed_headless_fixture_only"


def write_report(output, report):
    lines = [
        "# Windows internal QA fixtures (not the shipped game)",
        "", "Same explicit QA-only main scene and untouched native probes. Graphics **NOT TESTED**.",
        "Earlier [normal package evidence](https://github.com/wsw12321/RM-simulator/pull/37) remains separate.",
        "",
    ]
    for name, variant in report["engines"].items():
        variant["status"] = status(variant)
        lines.append(f"- {name} / {variant['version']}: **{variant['status']}**")
        for case in variant["cases"]:
            count = sum(case["signal_disconnect_lines"]["engine_log"].values())
            lines.append(f"  - {case['mode']}: {case['status']}; exit {case['exit']}; "
                         f"assertions {case['checks_failures']}; disconnect errors {count}")
            lines.extend("    - " + error for error in case["failures"])
        if variant.get("blocked"):
            lines.append("  - " + variant["blocked"])
    if report.get("infrastructure_error"):
        lines += ["", "Infrastructure/provenance failure: " + report["infrastructure_error"]]
    lines += ["", "Any engine/log/assertion/provenance failure stays red. Only diagnostics are uploaded."]
    (output / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    (output / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("source", "fixture", "output", "work"):
        parser.add_argument("--" + option, type=Path, required=True)
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("requires a native Windows runner")
    source, fixture, work, output = (p.resolve() for p in (args.source, args.fixture, args.work, args.output))
    if output.exists() or work.exists() or output.is_relative_to(work) or work.is_relative_to(output):
        parser.error("report and work must be two distinct fresh directories")
    if work.is_relative_to(source) or output.is_relative_to(source) or fixture.is_relative_to(source):
        parser.error("keep QA fixture, work and output outside the frozen source checkout")
    work.mkdir(parents=True)
    output.mkdir(parents=True)
    engines = {label: {"version": version, "cases": []} for label, version in VERSIONS.items()}
    report = {
        "schema": 1, "source_commit": gate.COMMIT, "source_tree": ab.SOURCE_TREE,
        "kind": "standalone_internal_qa_fixture_not_the_normal_game", "graphics": "NOT_TESTED",
        "normal_package_evidence": "https://github.com/wsw12321/RM-simulator/pull/37",
        "platform": platform.platform(), "runner_image_version": os.environ.get("ImageVersion"),
        "engines": engines,
    }
    caught = (OSError, RuntimeError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile)
    try:
        ab.verify_source_checkout(source)
        projects = {}
        for label, variant in engines.items():
            builddir = work / label
            builddir.mkdir()
            project, hashes = ab.stage_project(source, builddir)
            variant["fixture_input"] = add_fixture(project, hashes, fixture)
            projects[label] = (builddir, project, hashes)
        if len({v["fixture_input"]["identical_fixture_input_sha256"] for v in engines.values()}) != 1:
            raise ValueError("engine variants did not receive the same fixture input")
        for label, variant in engines.items():
            builddir, project, hashes = projects[label]
            logs = output / label
            logs.mkdir()
            try:
                executable = build(label, builddir, logs, project, hashes, variant)
                exercise(executable, logs, label, variant)
            except caught as error:
                variant["blocked"] = f"{type(error).__name__}: {error}"
        ab.verify_source_checkout(source)
        report["original_checkout_clean_before_and_after"] = True
    except caught as error:
        report["infrastructure_error"] = f"{type(error).__name__}: {error}"
    finally:
        write_report(output, report)
    return 0 if report.get("original_checkout_clean_before_and_after") and all(
        status(v) == "passed_headless_fixture_only" for v in engines.values()
    ) else 1


if __name__ == "__main__":
    raise SystemExit(main())
