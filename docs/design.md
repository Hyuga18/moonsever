# Moonsever: Last Light — Design

Status: design approved 2026-12-04; pivoted to downloadable desktop Godot 4 stack on 2026-12-07. Last updated 2026-12-07.

## Intent

An original single-player 3D action roguelite for desktop (macOS and Windows). You play Kagari Tōya, the last Lightkeeper, who fights Blights with a blade and elemental magic through one night at a time. The feel draws on Jujutsu Kaisen, Demon Slayer, fantasy anime (inner energy, numbered sword forms, territory ultimates), and the pacing of Small Magic, but every name, character, technique, and visual is our own.

It is also a learning project for 3D game architecture, Godot 4, and Blender.

## Goals

- Combat that feels like an anime fight: fast blade combos, flashy elemental Forms, a timing-based critical, and a battlefield-changing ultimate.
- "One more run" replayability through randomized regions and run-by-run builds.
- Smooth desktop play (macOS and Windows) at 60+ fps using Godot's Forward+ renderer (volumetric fog, dynamic shadows, glow, and GPU particles).

## Non-goals (for now)

- Multiplayer or online duels.
- Browser/WebGL export or mobile/touch controls.
- A fully hand-made open world. Regions are compact and randomized.

## Anti-goals

- Copying any anime's or game's characters, technique names or signature look.
- A pile of systems that never comes together into a fun fight. Combat feel comes before content.

## World and story

- A land of shrine towns, each one protected by a sacred flame. Ten years ago the **Blight moon** rose red, and **Blights** (monsters born from people's fears, made of black smoke and cracked masks) started coming out every night. The shrine flames went out one by one.
- **Kagari Tōya** (灯夜 "lamp in the night", 篝 "watch-fire"), age 18, is the last Kagari Lightkeeper. His shrine town, **Hinomori**, is the only one still standing. He was still an apprentice when his teacher went out one night and never came back.
- **The lantern** holds the last shrine flame. The Blights fear its light. He carries it out every night.
- **The blade, Tsukikage** ("moon shadow"), is forged from a shard of the old moon. It glows brighter as dawn gets closer. His teacher left it behind.
- **Main thread:** retake the fallen regions, find out what happened to his teacher, and eventually cut down the Blight moon ("Moonsever").

## Combat (blade + magic)

- **Spirit:** the energy bar. Techniques spend it, and landing hits fills it back up.
- **Styles:** carry 2 elemental styles at a time (for example Flame, Frost, Storm, Void, Bloom). Each style has 3 numbered **Forms**: quick, heavy, and movement. Switching styles in the middle of a combo is the skill to master.
- **Resonance:** a perfectly timed hit lands a critical and refunds Spirit.
- **Realm (ultimate):** when its meter is full, you pull nearby enemies into your own space for a few seconds. The Realm changes with the active style (a Flame Realm turns the ground to lava, a Frost Realm freezes enemies in place). Bosses can open Realms too, and you have to break them or survive them.
- Basics: move, jump, dash/dodge, lock-on, and a few ranged spells.

### Styles (10, confirmed 2026-12-04)

Tōya always starts with **Ember + Moonlight**. The other Styles drop during runs and replace one of the two.

| Style | Form 1 (quick) | Form 2 (heavy) | Form 3 (movement) | Realm |
|---|---|---|---|---|
| Ember (lantern, starting) | flame-edged slash combo | charged fire orb that bursts on landing | dash that leaves a burning trail | ground turns to embers |
| Moonlight (blade, starting) | crescent wave that cuts along a line | Mirror Guard: well-timed parry that reflects | blink step through enemies | time slows for all but Tōya |
| Storm | lightning strike that interrupts a charging Blight | tornado that pulls enemies together | thunder dash | Thunderhead: lightning strikes enemies inside every second |
| Frost | slowing frost cuts | ice wall from the ground | ice slide | Stillwater: enemies inside freeze solid, water turns to ice |
| Stone | quaking strikes | rip up a boulder and throw it | ground-slam leap | — |
| Void (rare) | gravity cuts | singularity pull | rewind to where he was 3 s ago | — |
| Bloom (support) | thorn lash | roots that pin | healing petal step | — |
| Tide | water whip combo | sweeping wave | surf dash | flooded arena |
| Gale | rapid air cuts | vacuum pull | air step (double jump) | hurricane wall that traps |
| Crimson (cursed) | very strong, but drains HP and speeds up the Blight moon; tied to the teacher mystery | | | |

Realms not listed yet get designed with their Style. Deliberately excluded: a dome that slices everything inside it (Jujutsu Kaisen's Malevolent Shrine).

### Element reactions

Ember+Frost = Steam Burst (explodes, blinds) · Ember+Storm = Plasma (chain fire) · Frost+Storm = Shatter (frozen enemy takes ×3 from lightning) · Stone+Ember = Magma (lava pools) · Void+any = Collapse (absorbs the element and detonates) · Bloom+Storm = Overgrowth (roots spread) · Moonlight+any = Eclipse (reflected attacks come back with the element, doubled). Tide and Gale reactions are still to be designed.

### Lantern (a second weapon)

Light radius (Blights inside take more damage; hidden Blights are revealed) · Flare (spend oil to blind and push back, an escape) · Kindle dead shrines (safe zone, heal, slow the Blight moon) · Running out of oil makes the Blights stronger.

### Other systems

- **Dawn power:** Tsukikage's damage rises through the night. At **Last Light** (the final minutes), the Forms upgrade for the boss.
- **Environment:** burn grass, freeze water into bridges, electrify puddles, topple pillars, use rocks as Stone ammo; breakable ruins.
- **Defense:** Mirror Guard parry and reflect, Storm interrupt, walls for cover, a perfect dodge that slows time and gives a free Resonance hit.
- **Realm clash:** when a boss opens its Realm, open yours at the same moment for a timing minigame. Win and the boss is stunned; lose and you take its full Realm.
- **Run upgrades:** Form mutations at shrines, Charms (passives), and the final ultimate **Moonfall** (calls down a moon shard).

### Build in layers

First playable: Ember + Moonlight, the lantern light radius, parry, dodge, 1 reaction, gray-box Blights. Then more Styles, reactions, Realms, environment effects and so on, layer by layer.

## Run structure ("One Night")

1. A run is one night in a randomized cursed region, from dusk to dawn.
2. You explore freely: Blight nests (fights), shrines (pick a new Form or upgrade), wandering elites, secrets.
3. The Blight moon rises over the night, so enemies keep getting stronger. Exploring pays off, but it costs you.
4. The region's boss wakes near dawn. Win and the region is cleared. Die and the run ends.
5. Between runs you return to the **Hinomori hub**. Survivors rescued during runs move in and unlock things (a blacksmith for blades, a monk for Styles, a scholar for lore).

## Tech (updated 2026-12-07)

- Godot 4 (latest stable 4.x) with strictly typed GDScript and the **Forward+** desktop renderer (macOS and Windows; distributed via itch.io / GitHub Releases).
- Built-in **Jolt Physics** for `CharacterBody3D` movement, `HeightMapShape3D` terrain, hitboxes (`Area3D`), and `RigidBody3D` breakable debris.
- Built-in `NavigationServer3D` (for full-region enemy pathing in v0.3+), `WorldEnvironment` (volumetric fog, ACES tonemapping, glow), `MultiMeshInstance3D` (instanced grass), and `AnimationTree` + `GPUParticles3D` (when upgrading past gray boxes).
- **GUT** (Godot Unit Testing) running headlessly from the CLI for pure logic (damage, Spirit, cooldowns, seeded RNG, AI states, boss phases, bindings, night timer).
- *(Supersedes the 2026-12-04 browser Three.js + Rapier stack; decided 2026-12-07 to prioritize full 3D indie game quality and iteration speed.)*

## Art pipeline

- Style: anime cel-shaded, simple readable shapes, limited colors (indigo, black, steel, silver, with amber and pale-blue glows).
- Blender (installed; Meinard knows the basics). Claude drives it with headless `bpy` scripts and checks rendered previews. No Blender MCP: it was rejected over security issues (see the vault Decision Log, 2026-12-04).
- Gray boxes first to tune combat. Then CC0 bases plus Mixamo animations, customized in Blender and exported as compressed `.glb`.
- Concept references in `concept/`:
  - `toya-turnaround.png`: the approved modeling reference (A-pose, empty hands, sword sheathed at the left hip).
  - `tsukikage-blade.png`: approved blade sheet (updated 2026-12-07; oval disc guard removed from middle spine view, open C-shaped crescent guard + pommel charm locked; previous pass archived as `tsukikage-blade-v1.png`).
  - `key-art-blight-moon.png`: the mood and the Blight look.
  - `toya-turnaround-v1-armed.png`: the first pass, superseded.
  - `matron-design-sheet.png`, `realm-empty-house.png`: approved first boss and Phase 3 Realm concepts (updated 2026-12-07 in unified crisp anime cel-shading; Matron sheet adds full back view and longer, more crooked arms; Empty House clears ~70–75% of center tatami floor with table pushed right; originals archived as `*-v1.png`).
  - `key-art-toya-vs-matron.png`: mood key art (note: hero cape is drawn silver here; canonical cape is dark indigo per `toya-turnaround.png`).

## Blights (confirmed 2026-12-04)

Each type comes from one specific fear, and that fear decides how it fights and how you counter it.

| Blight | Fear | How it fights | Counter |
|---|---|---|---|
| Husk (basic) | being forgotten | slow swarms, grabs and holds | crowd-clear Forms (Ember 2, Gale 2) |
| Wailer (ranged) | the dark | screams projectiles from the shadows, hides outside the light | lantern light reveals it; Mirror Guard reflects |
| Hollow Warden (brute) | war | armored, heavy charged attacks | Storm interrupt; Shatter breaks the armor |
| Mimic (trickster) | strangers | poses as a villager or shrine, ambushes | the lantern's Flare exposes it |
| Drowner (control) | deep water | pulls you into pools, rises from below | freeze the water (Frost) or drain it (Stone) |
| Swarmlings (pack) | crowds and sickness | many tiny and fast, explode on death | Void singularity, Gale vacuum |

**Elites:** "Masked" versions of any Blight. A cracked mask gives one extra power; break it to remove the power. (Renamed from "Hollow Knight" to avoid the Team Cherry game.)

### First boss: the Hundred-Mask Matron (fear of losing family)

A collapsed family house come alive: rafter ribs, roof-tile shoulders, beam-and-rope arms, a cluster of masks for a head, and a glowing hearth for a heart. Concept: `concept/matron-design-sheet.png` (updated 2026-12-07 with full back view and extra-long crooked arms; unified anime cel-shading).

1. **Masks:** each mask is an attack (the crying mask screams projectiles, the smiling mask lures you in, the child mask summons Husks). Break the masks to take those attacks away.
2. **Hearth:** with enough masks broken, the ribs open and the hearth is exposed. Hit it, or light her dead lanterns with Ember so she burns from the inside.
3. **The Empty House:** her Realm and the first Realm clash. Masks lunge out of the door gaps, and she copies Tōya's last Form. The arena needs open floor space (the table pushed to one side). Concept: `concept/realm-empty-house.png`.

## First region: Yūgure Village (confirmed 2026-12-04)

Hinomori's sister town (*yūgure* = dusk), the last one to fall. The Matron was born here.

- **Open fields:** rolling ground with rice terraces, tall silver grass, a dry riverbed and scattered farmhouses. Ruins sit in islands (farmhouse cluster, graveyard, pond shrine, bamboo grove). The village square boss arena is always in the center.
- **Visibility:** nests are visible from far away (black smoke, red glow), so you choose your fights. Night and fog limit the view; the lantern light is the safe circle; the moon and distant fires are the landmarks.
- **Cover and terrain:** tall grass hides Wailers and Swarmlings; Ember burns grass (clears cover, makes a fire wall); Frost turns rice terraces to ice; water is there for Frost, Storm, Tide and the Drowner.
- **Randomization:** the ground shape is fixed; each run's seed places the ruin islands, 4–6 nests, 2–3 dead shrines, 1 Masked elite, 1 survivor and 1 teacher note. A night lasts about 20–30 minutes.
- **Breakables:** paper doors, fences, stone lanterns, roof tiles, bamboo, barrels, farmhouse walls.
- **Getting around (option 2):** no separate travel ability. You travel with the Form-3 movement moves of the Styles you carry (Ember flame dash, Moonlight blink, Gale air step, Tide surf, Stone leap), which cost Spirit. The map is medium-sized to match.
- **Tech:** instanced grass, fog, and chunks that load as you approach, to hold 60 fps.

## Controls and camera (confirmed 2026-12-04)

Default keyboard and mouse:

| Action | Key | Action | Key |
|---|---|---|---|
| Move | WASD | Camera | Mouse |
| Jump | Space | Dodge (perfect dodge = slow-mo + free Resonance hit) | Shift |
| Form 1 quick | Left click | Form 2 heavy (hold to charge) | Right click |
| Form 3 movement | E | Switch Style | Q |
| Lantern Flare | R | Realm (meter full) | X |
| Lock-on | Middle click / Tab | Interact (kindle, rescue, read) | F |
| Map | M | Pause | Esc |

- With Moonlight equipped, Right click is Mirror Guard (parry/reflect). Other Styles defend with the perfect dodge.
- Soft targeting: slashes snap toward the nearest Blight you're facing. Lock-on keeps the camera on one target.
- Camera: free third person over the shoulder while exploring; frames Tōya and the target when locked on; pulls back for the Matron. No first-person toggle.
- **Rebindable keys (required):** a Controls screen in the settings where every action can be remapped, including mouse buttons, backed by Godot's `InputMap`. Press "rebind", then press the new key. It warns about conflicts and lets you swap or cancel. Reset to defaults. Saved in `user://bindings.cfg`. The game reads `InputMap` actions, never raw keys, so key prompts in the HUD and tutorials always show the current binding. Gamepad bindings come later on the same `InputMap` actions.

## Hub and progression (confirmed 2026-12-04)

- **Hinomori shrine:** starts dark and nearly empty. Each rescued survivor moves in, and the town visibly grows (lanterns lit, stalls open, survivors talk about what they saw).
- **Survivors:** Blacksmith (blade upgrades, Form mutations into the shrine pool) · Monk (new Styles into the drop pool; Styles must be learned before they drop) · Herbalist (lantern oil, healing items) · Scholar (reads teacher notes, story, map hints) · Cook (a meal buff before each run) · Old Lightkeeper, rare (Realm training: unlocks Realms and the Realm clash).
- **Embers:** a currency earned from Blights, nests and shrines. You keep it when you die, and spend it in the hub on permanent max HP, Spirit, starting Charms and cosmetics.
- **After the Matron:** Blood Moon levels (harder rule-twisting versions of the region with better rewards). The teacher thread points to region 2.

## First playable: "First Night" (v0.1, confirmed 2026-12-04)

Goal: find out whether the fighting is fun.

**In:** gray-box Tōya (turnaround for proportions only) · a small piece of Yūgure (one open field, one ruin island, the boss square) · Ember + Moonlight with all 3 Forms each and Style switching · Spirit, Resonance (with visible/audible cue and configurable window), perfect dodge, Mirror Guard · 1 reaction (Ember → Moonlight Eclipse) · lantern light radius + Flare · Husk (max 2 attack tokens, others circle) + Wailer (pale cyan telegraph + wind-up audio) · out-of-combat regen after 4 s (`+4` HP/s paused while Matron is awake, `+8` Spirit/s) · hitstop (`40-80 ms`), camera shake, knockback, placeholder procedural SFX · the Matron, phases 1–2 (Masks, Hearth) · night timer with dusk → dawn lighting · basic HUD (HP, Spirit, Style, cooldowns) · rebindable keys · Pause-menu Sandbox mode · breakable fences, stone lanterns and paper doors.

**Later:** Realm + Realm clash, Matron phase 3, the full seeded map, the other Blights and elites, the other Styles and reactions, kindling shrines and oil risk, Blight moon scaling and Dawn power, map, survivors and notes, the hub and Embers, gamepad, the Blender art pass.

**Done:** start a night, fight Husks and Wailers across one field with Ember and Moonlight, beat Matron phases 1–2, at a steady 60+ fps on desktop.

**After v0.1 (updated 2026-12-07):** early stylized crisp anime vertical-slice art pass (1-page Art Bible + concept fixes + headless Blender `bpy` / cel-shading + Forward+ fog/glow/particles) → Realm + Matron phase 3 → full Yūgure map with seeds → other Blights → hub + Embers → more Styles.

## Open questions (next planning steps)

1. ~~Styles and Forms~~ (done 2026-12-04, above).
2. ~~Blight roster and first boss~~ (done 2026-12-04, above).
3. ~~First region~~ (done 2026-12-04, above).
4. ~~Controls and camera~~ (done 2026-12-04, above).
5. ~~Hub and progression~~ (done 2026-12-04, above).
6. ~~Scope of the first playable~~ (done 2026-12-04, above). Next: the implementation plan for v0.1.

## Left to the builder

Folder layout, the small game-loop architecture, and asset optimization details, all inside the decisions above.
