# Moonsever: Last Light

A single-player 3D action roguelite for desktop (macOS and Windows). You play Kagari Tōya, the last Lightkeeper, and fight the Blights through the night with a blade and elemental magic, until dawn.

Status: v0.10 (Godot 4). Playable so far: the Yugure region with shrines and a map, Blights and elites, the Hinomori hub, the Matron boss, a sandbox mode, and combat feel (audio, regen). Read [docs/design.md](docs/design.md); implementation plans live in [docs/superpowers/plans/](docs/superpowers/plans/) (latest: [Storm + Frost](docs/superpowers/plans/2026-12-07-ms28-batch-a-storm-frost.md)). Concept art lives in [concept/](concept/).

Stack: Godot 4 (strictly typed GDScript, built-in Jolt Physics, Forward+ renderer), GUT for headless unit tests, Blender (`bpy` scripts) for 3D art.

## Running tests

```sh
godot --headless --import   # first run only: builds the class_name cache
godot --headless -s addons/gut/gut_cmdln.gd
```

The same commands run in CI (`.github/workflows/tests.yml`) on pushes and pull requests to `develop` and `main`.
