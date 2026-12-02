# Windows headless engine A/B (non-release)

One Windows-2022 runner exercises the **original** #32 Godot 4.3 official
artifact (CI75 run 46911184659, artifact 15620088633) and an **experimental new
export** of precisely the same source commit
`ff70ceeafc97e800471a1c6f88609ba3e77f0638`, tree
`e5c494c74d4dcecab5e72fd16b975ede2977fc24`. The existing strict original
diagnostic and its red result remain in [#35](https://github.com/wsw12321/RM-simulator/pull/35).

- [Godot #95512](https://github.com/godotengine/godot/issues/95512) reports
  similar signal-disconnect messages in Windows exports.
- [Godot #123998](https://github.com/godotengine/godot/pull/123998) fixes native
  callable method-pointer hashing and closes that issue. Its merge
  [e9f569b](https://github.com/godotengine/godot/commit/e9f569b48dc497f641637e22be11c5b571f3bad4)
  is [an ancestor](https://github.com/godotengine/godot/compare/e9f569b48dc497f641637e22be11c5b571f3bad4...7c97c297793ce4711679491d34693a5719a79ebe)
  of 4.8 rc1 commit 7c97c297793ce4711679491d34693a5719a79ebe, named by the
  [upstream announcement](https://godotengine.org/article/release-candidate-godot-4-8-rc-1/).
- Only the standard editor and templates from the [official archive](https://godotengine.org/download/archive/4.8-rc1/)
  / [official release assets](https://github.com/godotengine/godot-builds/releases/tag/4.8-rc1)
  are used. Pin GitHub's asset sizes and SHA-256 values, verify the official
  SHA-512 manifest before reading it, and verify editor/template assets
  against both. The public full templates archive is approximately 1.34 GB;
  only the Windows x86-64 members are extracted. No drivers or SDKs installed.

The new export uses the existing Windows preset of a separate, exact source
checkout. Import/export runs against a disposable copy, with the original
tracked files hashed and checked for any change. Both packages use the same
two clean startup exits, keyboard focus (4 checks) and free practice (51
checks), fixed FPS, dummy audio and a fresh profile for each process. Report
stdout and engine logs independently; either can expose errors, while only
the engine-log signal counts are used in the compact summary. The workflow
fails for any strict runtime error/leak, missing assertion, incorrect binary
identity or incompatible candidate import/export. A scripted marker or exit
zero is not sufficient. Only diagnostics are uploaded.

**Not tested**: Windows graphics/drivers, desktop interaction on a physical
machine, Android, full engine compatibility. Even if rc1 removes a symptom
in this workload, the A/B does not isolate one commit from the other engine
changes and is not a recommendation to change the production engine pin.
No new Release is created and no package is published by this comparison.
