# Moonsever v0.1 "First Night" Implementation Plan (Godot 4)

> **Supersedes:** [2026-12-04-first-night-v0.1.md](2026-12-04-first-night-v0.1.md) after the 2026-12-07 pivot to a full downloadable desktop 3D indie game in Godot 4.

**Goal:** A gray-box desktop slice in Godot 4 where Tōya fights Husks and Wailers across one rolling field with Ember and Moonlight and beats the Matron's phases 1 and 2 at 60+ fps, to prove the combat is fun.

**Architecture:** Godot 4 (latest stable 4.x) on the **Forward+** renderer with built-in **Jolt Physics**, 60 Hz fixed `_physics_process`, and physics interpolation enabled. Gameplay rules (stats, timing windows, targeting, reactions, AI states, boss phases, night timer, key bindings) live in pure `RefCounted` GDScript classes with headless **GUT** tests and zero scene-tree dependencies. Thin scene scripts wire those pure rules to `CharacterBody3D`, `Area3D`, `RigidBody3D`, `MultiMeshInstance3D`, and `CanvasLayer` UI. All tunable numbers live in one file: `scripts/tuning.gd`.

**Tech Stack:** Godot 4 stable, strictly typed GDScript, built-in Jolt Physics, Forward+ renderer, GUT (Godot Unit Testing).

**Spec:** `docs/design.md` (sections "First playable", "Controls and camera", "Combat", "Blights", "First region").

## Global Constraints

- Original IP only: no names, looks, or techniques from existing anime or games.
- Desktop-first (macOS and Windows), keyboard and mouse in v0.1 (gamepad later on the same `InputMap` actions); steady 60+ fps.
- Every gameplay key goes through Godot's `InputMap` actions (`scripts/input/actions.gd`). No gameplay script reads raw `KEY_*` scancodes directly except the rebind capture dialog in `scripts/ui/controls_menu.gd`.
- Default bindings match `docs/design.md` Controls table.
- Gray boxes only (Godot primitive meshes) in v0.1; Blender `.glb` art comes in `MS-31`.
- Version `0.1.0` in `project.godot` (`config/version="0.1.0"`).
- Git: Meinard commits. Agents never run `git commit`, create branches, or push.
- Skills during execution: `ponytail` (full), TDD (failing GUT test first), and for HUD/Controls UI: `design-taste-frontend` -> `ui-ux-pro-max` -> `apple-design` -> `impeccable`.

## Tuning values (confirmed in MS-07, all in `scripts/tuning.gd`)

Same starting numbers as the confirmed plan, translated cleanly into `Tuning` constants:
- Player: HP `100`, walk `6.0`, jump velocity `7.0`, gravity `24.0`, dodge time `0.35`, dodge i-frames `0.25`, dodge dist `5.0`, perfect dodge window `0.15`, slow-mo scale `0.5`, slow-mo time `1.0`.
- Spirit: max `100`, start `50`, per hit `4`, Resonance refund `10`.
- Resonance: window start `0.7` (fraction of swing), window length `0.12` s, mult `2.0`.
- Ember: F1 (`dmg: 10`, `swing: 0.35`, `range: 2.5`, `arc_deg: 100`, `hits: 3`, `mark_time: 4.0`), F2 (`min_charge: 0.3`, `max_charge: 1.2`, `dmg_min: 25`, `dmg_max: 50`, `speed: 20`, `radius: 3.0`, `cost: 20`, `cd: 2.0`), F3 (`dist: 8.0`, `time: 0.25`, `trail_time: 3.0`, `trail_dps: 5.0`, `cost: 15`, `cd: 1.5`).
- Moonlight: F1 (`dmg: 9`, `swing: 0.3`, `range: 2.5`, `arc_deg: 90`, `hits: 2`, `wave_len: 12.0`, `wave_dmg: 8`), Mirror Guard (`parry_window: 0.2`, `reflect_mult: 1.5`, `stagger_time: 1.0`, `block_reduce: 0.5`, `block_cost: 5`), F3 (`dist: 6.0`, `cost: 15`, `cd: 1.5`).
- Eclipse: `mult: 2.0` (Moonlight hit or reflected shot on Ember-marked target consumes mark and deals 2x).
- Switch cooldown: `0.2` s.
- Lantern: radius `8.0`, in-light mult `1.25`, Flare radius `6.0`, push `8.0`, blind time `2.0`, charges `3`.
- Husk: HP `40`, speed `3.0`, grab range `1.5`, grab time `1.5`, grab dmg `15`.
- Wailer: HP `30`, keep min `10.0`, keep max `14.0`, cast time `1.2`, shot dmg `10`, shot speed `12.0`, cd `3.0`.
- Matron: `6` masks (`40` HP each), opens hearth at `4` broken masks, hearth HP `300`, `3` dead lanterns (`10` dps each), swipe `20`, cry `5` shots, pull `2.0` s, summon `3` Husks (`15.0` s cd).
- Nests: `3` nests (`4` Husks + `2` Wailers each), wake distance `25.0`.
- Night: length `600.0` s, boss wakes at `420.0` s (timer freezes during boss; player wins same-tick death ties; v0.1 ends after Matron phase 2 with "Dawn breaks - to be continued (Phase 3)").

## Review Focus

1. **Window focus loss while holding keys:** release all held actions on `NOTIFICATION_APPLICATION_FOCUS_OUT` so movement or charging never sticks. Test in `MS-09`.
2. **Physics stability on frame hitch:** Godot runs `_physics_process` at fixed 60 Hz with `max_physics_steps_per_frame = 5` and physics interpolation enabled so hitches never tunnel or explode.
3. **Corrupt or partial `user://bindings.cfg`:** fall back to defaults, keep valid entries, never crash, never allow duplicate keys across actions, and never break `pause` (`Escape`). Test in `MS-09`.
4. **Not enough Spirit for a Form:** Form does not fire, Spirit never goes negative, HUD flashes the bar. Test in `MS-11` / `MS-18`.
5. **Rebinding to `Escape` or a key another action uses:** `Escape` is reserved for `pause`; conflicts prompt Swap or Cancel and never leave two actions sharing one input. Test in `MS-09` / `MS-10`.

## File Structure

```text
project.godot                     Godot 4 project config (Forward+, Jolt, 60 Hz, interpolation, version 0.1.0)
addons/gut/                       GUT headless test runner
scenes/
  main.tscn                       Root scene wiring sky, lighting, field, player, enemies, boss, HUD
  player/player.tscn              CharacterBody3D + gray-box Tōya + Lantern OmniLight3D + CameraRig
  world/field.tscn                HeightMapShape3D terrain, 20k MultiMesh grass, ruin island, boss square
  enemies/husk.tscn               Husk gray-box CharacterBody3D
  enemies/wailer.tscn             Wailer gray-box CharacterBody3D + projectile scene
  boss/matron.tscn                Matron gray-box boss (6 mask Area3Ds, rib cage, hearth, 3 lanterns)
  ui/controls_menu.tscn           Pause and rebindable Controls menu
  ui/hud.tscn                     HUD overlay + win/lose screens
scripts/
  tuning.gd                       All numeric tuning values
  core/rng.gd                     Deterministic seeded RNG helper
  input/actions.gd                Action constants and DEFAULT_BINDINGS
  input/bindings.gd               Pure rebind, conflict, swap, ConfigFile persistence, InputMap sync
  combat/stats.gd                 Pure Fighter health, Spirit, damage, Resonance, perfect dodge
  combat/targeting.gd             Pure in_arc and soft_target (120-degree cone)
  combat/reactions.gd             Pure Ember mark + Eclipse
  combat/arsenal.gd               Pure Style switching, cooldowns, Spirit gate, guard_result
  combat/forms.gd                 Form execution, hitboxes, projectiles, trails, gray-box VFX
  lantern/lantern_rules.gd        Pure light radius, light_mult, Flare charges and push vectors
  lantern/lantern.gd              Warm OmniLight3D + Flare VFX attached to player
  player/player.gd                CharacterBody3D walk, jump, dodge i-frames, Form-3 dash/blink
  player/camera_rig.gd            SpringArm3D third-person orbit + lock-on framing
  world/sky_controller.gd         Dusk -> night -> dawn ProceduralSkyMaterial, fog, and moon light
  world/field.gd                  Seeded heightfield, MultiMesh grass + wind shader, ruin island, boss square
  world/breakables.gd             Pre-split props -> dynamic Jolt RigidBody3D debris with 8s despawn
  enemies/ai.gd                   Pure Husk and Wailer FSMs
  enemies/enemy_spawner.gd        Nest wake (25 m), direct steering, Wailer dark stealth
  boss/matron_brain.gd            Pure Matron phase machine (asleep/masks/hearth/defeated)
  boss/matron.gd                  Matron 3D rig, mask hitboxes, swipe/cry/pull/summon attacks
  run/night.gd                    Pure night timer, boss wake, freeze during boss, tie resolution
  ui/controls_menu.gd             Controls rebinding UI
  ui/hud.gd                       HUD + end screens
tests/
  test_*.gd                       Headless GUT unit test suites matching every pure module
```

## Task Mapping (Kanban `MS-08` to `MS-19`)

- **Task 1 (`MS-08`):** Godot 4 project scaffold (`project.godot` with Forward+, Jolt Physics, 60 Hz + physics interpolation, `max_physics_steps_per_frame = 5`, `config/version="0.1.0"`), GUT setup, `scripts/tuning.gd`, `scripts/core/rng.gd` + `tests/test_rng.gd`, `scripts/world/sky_controller.gd`, and `scenes/main.tscn` with lit ground plane and dusk -> night -> dawn sky/fog/moon cycle.
- **Task 2 (`MS-09`):** `scripts/input/actions.gd`, `scripts/input/bindings.gd`, `tests/test_bindings.gd` (defaults, rebind, conflict, swap, reserved `Escape`, corrupt/partial `ConfigFile` recovery, round-trip, `InputMap` sync, focus-out release).
- **Task 3 (`MS-10`):** `scenes/ui/controls_menu.tscn` and `scripts/ui/controls_menu.gd` opened from `Esc` pause menu (rebind keyboard/mouse, `Esc` cancel, conflict Swap/Cancel, Reset to defaults, immediate save to `user://bindings.cfg`, keyboard focusable).
- **Task 4 (`MS-11`):** Pure combat rules `scripts/combat/stats.gd`, `scripts/combat/targeting.gd`, `scripts/combat/reactions.gd` with GUT suites `tests/test_stats.gd`, `tests/test_targeting.gd`, `tests/test_reactions.gd`.
- **Task 5 (`MS-12`):** `scenes/player/player.tscn`, `scripts/player/player.gd` (`CharacterBody3D` walk/jump/gravity/dodge i-frames/`dash_to`/`blink_to`), `scripts/player/camera_rig.gd` (`SpringArm3D` third-person orbit + lock-on + 2x Matron pullback).
- **Task 6 (`MS-13`):** `scripts/combat/arsenal.gd` + `tests/test_arsenal.gd` (Style switching, cooldowns, Spirit gate, `guard_result`), and `scripts/combat/forms.gd` (all 6 Ember + Moonlight Forms, Mirror Guard reflect/stagger/block, Resonance, Eclipse, gray-box VFX).
- **Task 7 (`MS-14`):** `scripts/lantern/lantern_rules.gd` + `tests/test_lantern.gd` and `scripts/lantern/lantern.gd` (warm `OmniLight3D`, 1.25x in-light damage multiplier, 3 Flare charges with 6 m push/blind).
- **Task 8 (`MS-15`):** `scenes/world/field.tscn`, `scripts/world/field.gd` (200x200 m `HeightMapShape3D`, ~20k `MultiMeshInstance3D` silver grass with wind shader, ruin island, 30 m boss square, seeded nests) and `scripts/world/breakables.gd` (fences, stone lanterns, paper doors shattering into Jolt `RigidBody3D` debris with 8 s despawn).
- **Task 9 (`MS-16`):** `scripts/enemies/ai.gd` + `tests/test_ai.gd`, `scenes/enemies/husk.tscn`, `scenes/enemies/wailer.tscn`, `scripts/enemies/enemy_spawner.gd` (direct steering, 25 m nest wake, Wailer dark stealth + red cast telegraph).
- **Task 10 (`MS-17`):** `scripts/boss/matron_brain.gd` + `tests/test_matron.gd`, `scenes/boss/matron.tscn`, `scripts/boss/matron.gd` (6 breakable masks, opening rib cage at 4 masks, exposed hearth, 3 Ember-lit dead lanterns, swipe/cry/pull/summon).
- **Task 11 (`MS-18`):** `scripts/run/night.gd` + `tests/test_night.gd`, `scenes/ui/hud.tscn`, `scripts/ui/hud.gd` (night timer driving sky, boss wake at 420 s, timer freeze during boss, live HUD with keybinding prompts, Spirit flash on refusal, win/lose + retry with new seed).
- **Task 12 (`MS-19`):** Full headless GUT suite, 3 playable runs on macOS at 60+ fps in the heaviest fight (Matron + Husks), manual Review Focus walkthrough, independent read-only code review, and tuning report for `scripts/tuning.gd`.
