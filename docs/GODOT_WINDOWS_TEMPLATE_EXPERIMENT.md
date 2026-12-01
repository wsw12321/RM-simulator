# Isolated Windows template experiment

The strict first Windows run on the official Godot 4.3 release template
([run 46719122853](https://github.com/wsw12321/RM-simulator/actions/runs/46719122853),
job 142901208064) opened the same-run executable from the player ZIP,
then logged four native `CharacterBody3D` signal-disconnect errors on normal
headless shutdown. The job failed instead of filtering the diagnostics.
The matching Linux release did not emit these errors with the same arguments.

This is consistent with [Godot issue #95512](https://github.com/godotengine/godot/issues/95512),
but one Windows run does not establish compiler causality. The lab branch
compares two Windows templates on the same hosted runner with the same game
source, test fingerprint, profile isolation, and launch flags:

- The official 4.3 release artifact from this workflow run, before and
  after compiling the comparison template.
- An MSVC `template_release`, built from unchanged Godot `4.3-stable`
  commit `77dcf97d82cbfe4e4615475fa52ca03da645dbd8` with
  `production=yes lto=none`, exported using the original official 4.3 editor.
  Since both the compiler and LTO setting differ, a pass would show that the
  combination avoids the failure in this workload, not isolate one factor.

Each side runs the canonical main scene without a script, the shipped
Ready/start/pause/reset probe, and a normal GL Compatibility startup attempt.
Per-mode outcomes and unfiltered stdout/engine logs are saved, including
failures in the official template and unavailable GPU contexts. The
experimental artifact must pass both headless modes twice. The renderer is
reported separately and is never inferred from a headless pass.

This workflow runs only for the dedicated experiment branch
`work/windows-template-qa-1201`. It does not alter the game source, upgrade
Godot, replace the regular build outputs, publish a release, or choose a
production toolchain. It uses public source and release assets, the hosted
runner's existing Visual Studio, bounded job/process timeouts, and a
read-only repository token.
