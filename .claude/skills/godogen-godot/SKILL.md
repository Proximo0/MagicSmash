---
name: godogen-godot
description: |
  Godot 4 GDScript traps that fail silently: typing rules the parser enforces, building .tscn scenes from scripts (owner chain, pack validation), headless build gates, and deterministic capture with the movie writer. Use when generating scenes from code, chasing a node or value that vanished from a saved scene, or capturing frames or video of a Godot project.
---

# Godot (GDScript) guide, from godogen

Read `godot-gdscript.md` next to this file: the build gate, typing rules, the scene-builder pattern and its
silent-failure rules, a short list of engine quirks, and movie-writer capture.

This repo's own rules come first. When the guide and `CLAUDE.md` disagree, follow `CLAUDE.md`. In particular:

- The engine is pinned: Godot version in `tools/versions.env`. Use the `godot` on PATH (or `GODOT_PATH`); never
  download or install another Godot, .NET or other toolchain on your own. If one is missing, tell the user.
- Imports go through `tools/import.sh`; checks are `tools/run_tests.sh`, `tools/lint.sh` and `tools/check_all.sh`.
- The guide says only `screenshots/` should hold a `.gdignore`. Here `docs/` and `tools/` hold one on purpose; leave them.
- The scene-builder pattern is a technique, not a house rule: use it for new generated scenes, do not convert
  existing hand-made scenes.

Source: godogen by Alex Ermolov, MIT (`LICENSE.md`), `skills/engine-guide/` at
https://github.com/htdt/godogen commit 07eaa1d11e82dc15bfdee1fcda994ec09cb6d965. See `NOTICE` for what was left out.
