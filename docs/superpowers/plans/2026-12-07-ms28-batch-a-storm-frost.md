# MS-28 Batch A: Storm + Frost (v0.11.0)

Confirmed with Meinard in grilling Rounds 1–2 (2026-12-07). Stack: Godot 4.7.2, strictly typed GDScript, headless GUT.

## Batches

| Batch | Scope |
|---|---|
| **A (this plan)** | Storm + Frost Styles (3 Forms + Realm each), Steam Burst / Plasma / Shatter, burning grass, frozen water, electrified water, Style drop/swap, Sandbox options |
| B | Stone, Magma, toppling pillars, rocks as Stone ammo |
| C | Void + Bloom, Collapse + Overgrowth |
| D | Tide + Gale (reactions to design) |
| E | Crimson (teacher mystery, MS-29) |

One branch and one version bump per batch. Batch A bumps `0.10.0 -> 0.11.0` only after the v0.10.0 art checkpoint is merged.

## Ownership limits

The art track owns `concept/`, `tools/`, `docs/art-bible.md`, `assets/models/`, `scripts/art/cel_materials.gd`, `scripts/boss/matron.gd`, `scripts/enemies/blight_actor.gd`. Batch A does not edit them. Hollow Warden and Drowner counters reuse the existing `take_hit` event fields (`element`, `shatter`) and `apply_flare`.

## Rules

### Element status (one mark per target, `Reactions`)

- Ember hit: Ember mark (4 s).
- Storm hit: **Charged** mark.
- Frost hit: +1 **Chill** (enemy moves at 0.7×). 3 Chill = **Frozen** 1.5 s (Masked elites 0.75 s), time scale 0. Then 3 s refreeze immunity. The Matron is never Frozen, only Chilled.
- One reaction per hit, consumes the mark, never chains into another reaction.

| Hit | On | Reaction |
|---|---|---|
| Ember | Chill / Frozen | **Steam Burst**: 30 dmg, r 3.5 m, 1.5 s blind, 4 m push |
| Frost | Ember mark | **Steam Burst** |
| Ember | Charged | **Plasma**: chain to ≤3 enemies within 6 m, 50% dmg (min 8), Ember mark |
| Storm | Ember mark | **Plasma** |
| Storm | **Frozen** | **Shatter**: ×3 dmg, `shatter: true` (breaks Warden armor), ends the freeze |
| Moonlight | any mark | **Eclipse** |

### Forms

| Style | F1 | F2 (tap) | F3 |
|---|---|---|---|
| Storm | Lightning Strike: snaps to nearest target ≤10 m, 12 dmg, free, 0.45 s; Charged + Warden interrupt | Tornado: 6 m ahead, 2.5 s, pulls within 5 m, 6 dps; 25 SP, 6 s | Thunder Dash: 7 m, 10 dmg + Charged to enemies passed; 15 SP, 1.5 s |
| Frost | Frost Cuts: 3-hit melee, 8 dmg, +1 Chill each | Ice Wall: 6 × 2.5 m, 3 m ahead, 6 s, blocks enemies + projectiles, 15 dmg + Chill on erupt, one at a time; 25 SP, 8 s | Ice Slide: 9 m slide, chilling ice trail, freezes water crossed; 15 SP, 1.5 s |

Storm and Frost defend with the existing perfect dodge. Right click is their F2.

### Realms (same radius and duration as Ember / Moonlight)

- **Thunderhead (Storm):** strike every 1.0 s, 14 dmg to the nearest enemy inside, jumps to 1 more.
- **Stillwater (Frost):** +1 Chill to every enemy inside every 0.67 s (Frozen after ~2 s); water inside turns to ice.

### Style drops (Monk-gated)

- Runs start with Ember + Moonlight.
- The first dead shrine kindled each night offers one Style, seeded from learned and implemented Styles not carried. Choice: Replace Ember slot / Replace Moonlight slot / Leave it. No learned Styles: no offer.
- Monk: Stone stays visible but disabled ("not yet taught") until Batch B.
- Sandbox: an "All Styles" toggle bypasses Monk gating; a carried-pair picker equips any implemented pair. Sandbox already blocks Embers and unlocks.

### Environment (A2, `EnvironmentRules`)

- Grass: ~2 m cells. Ember hits / F3 trail / Plasma ignite; spread on a timer, ≤64 burning; burn 4 s then bare for the night; burning cells damage + Ember-mark enemies, never Tōya; Frost extinguishes.
- Ice: Frost hits / Ice Slide / Stillwater freeze a 3 m water patch for 10 s (no water slowdown); Ember melts. A Drowner inside gets a small Frost hit.
- Electrified water: Storm hit in water electrifies 5 m for 3 s; enemies inside take damage + Charged; Tōya is safe.

### Visuals

Gray-box meshes and bursts from code. Storm pale violet-white, Frost / ice pale cyan, burnt grass charcoal with ember sparks. HUD shows active + carried Style names in colour and a status pip over Chilled / Frozen / Charged enemies.

## Checkpoints

1. **A1 combat:** `Reactions` status + reactions, `Arsenal` registry + style offer, `RealmState` Storm / Frost, `SandboxState` All Styles, Forms wiring, spawner / Matron time scale, HUD, shrine offer overlay, Monk gating.
2. **A2 environment:** `EnvironmentRules` + `YugureField` visuals and hooks.

Each step: failing GUT test first, then code, then the full headless suite (`HOME=/tmp/ms28home godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit`).
