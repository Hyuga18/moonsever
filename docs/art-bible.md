# Moonsever: Last Light - Early Art Bible (v0.1 Art Slice)

Compact reference derived from the approved sheets in `concept/` (`toya-turnaround.png`, `tsukikage-blade.png`, `matron-design-sheet.png`, `key-art-blight-moon.png`, `realm-empty-house.png`). Covers the stylized crisp anime low-to-mid poly slice (`MS-31` / `MS-32`).

- **Concept sheets (`MS-30`, approved 2026-12-07):** `tsukikage-blade.png` (open C-shaped silver crescent guard + pommel charm, disc guard removed from spine view), `matron-design-sheet.png` (Front + Side + Back turnaround, extra-long double-kinked crooked arms, clean anime cel-shading), and `realm-empty-house.png` (wide open tatami floor, table pushed to right wall, heightened surrealism). Previous 2026-12-04 originals archived as `*-v1.png`.
- **Single style lock:** Clean crisp anime cel-shading with dark ink outlines across both hero and Blights/bosses; convey horror on the Matron, Blights, and Empty House via twisted silhouettes, cracked masks, nails, and black-ink drips rather than heavy cross-hatching.
- **3D modeling notes:** Keep Empty House doorway mask cyan eyes mostly hollow/dim in-engine so `#8CF5FF` telegraphs remain unmistakable under ACES bloom; mirror all 3 Matron unlit paper lanterns across Front/Side/Back and add a subtle rear ember glow peek inside her back ribcage.

## 1. Color Palette

| Domain | Role | Hex | Notes |
| --- | --- | --- | --- |
| **Toya** | Haori coat and shoulder capelet | `#2E3356` | Slate indigo primary silhouette |
| **Toya** | Tunic, pants, boots, sash | `#1A1D28` | Deep charcoal base |
| **Toya** | Pauldron, bracer, piping | `#5D6475` | Gunmetal accents |
| **Toya** | Moon-phase hem trim, clasp | `#B4BCC8` | Crisp silver highlights |
| **Toya** | Forearm and shin wraps | `#7E828C` | Muted cool grey bandages |
| **Toya** | Hair / right temple streak | `#232732` / `#D6DBE0` | Streak sits on Toya's right (`+X` facing `-Z`) |
| **Toya** | Skin | `#D8A888` | Warm matte tone |
| **Toya** | Hip lantern core / highlight | `#FFAE42` / `#FFE49E` | Warm amber emissive |
| **Tsukikage** | Spine / fittings | `#2C323B` / `#6C7484` | Cool gunmetal steel; collar `#949DAE` |
| **Tsukikage** | Hilt wrap / under-wrap | `#2D3559` / `#1B1F2A` | Indigo cord diamond wrap |
| **Tsukikage** | Glowing blade bevel | `#A8E4FF` | Pale ice cyan edge glow (`#EAF9FF` core) |
| **Blights** | Void smoke body | `#0C0D12` | Ink-black silhouette |
| **Blights** | Primary mask / shoulder mask | `#8E8A7E` / `#6E727C` | Cracked pale bone / ash stone |
| **Blights** | Ember crack / core | `#FF7A26` | High-contrast orange-amber fissure |
| **Blights** | Telegraph / Wailer tear | `#8CF5FF` | Pale cyan (legible against blood moon) |
| **Village / Sky** | Night sky / mist | `#141522` / `#2A2D42` | Cool indigo night envelope |
| **Village / Sky** | Blood moon / crimson Blight | `#C82B1E` / `#E04A2B` | Boss warning and sky accent |
| **Village / Sky** | Shrine stone / torii vermilion | `#3A3D4A` / `#8F241E` | Weathered matte stone and dull lacquer |
| **Village / Sky** | Timber dark / mid / washi paper | `#2B2016` / `#4A3A28` / `#D6CEBC` | Fences, rafters, shoji doors |
| **Empty House** | Faded tatami / plaster | `#9E9158` / `#7C7448` | Sickly overhead glow `#D4BD5A`, ink `#0B0B0D` |

## 2. Cel-Shading & Outline Rules

- **Shader files (Godot 4 Forward+):**
  - `shaders/spatial_toon_cel.gdshader`: 2-band stepped diffuse terminator (`cel_threshold = 0.08`, soft crisp band width `0.045`), night-indigo shadow tint (`#1A2147` mixed into shadow band), subtle Fresnel moon rim (`rim_strength = 0.28`, `rim_power = 3.2`), flat emission slot, and per-instance `flash_color` / `flash_amount` for combat hit-flashes without replacing materials.
  - `shaders/spatial_toon_outline.gdshader`: backface inverted-hull (`cull_front`, `unshaded`), ink color `#0A0C14`, distance-scaled extrusion clamped between `0.65x` and `1.75x` (`~0.012 m` to `0.032 m` at `outline_width = 0.018` characters, `0.015` props) so silhouettes stay sharp without ballooning up close.
- **Emissive discipline:** keep emissive accents (`emission_energy` `1.2` to `2.6`) on lantern cores, blade bevel, eye slits, telegraph rings, and Ember/Moonlight bursts so ACES bloom pops only gameplay-relevant cues.

## 3. Polygon Budgets & Export Conventions

All `.glb` files are built offline via headless Blender 5.3.0 (`--background --factory-startup --python-exit-code 1`). No Blender MCP is used:
- `tools/build_art_slice.py`: base hero, early Blights, and Yūgure village props (delegates `tsukikage.glb` to `tools/build_ms30_assets.py` so the blade has one canonical builder).
- `tools/build_ms30_assets.py`: canonical `tsukikage.glb` plus modular Hundred-Mask Matron (incl. positive-scale `matron_rib_left.glb`) and Empty House Realm assets (supports `--out-dir` and `--only`).
- `tools/build_blights.py`: remaining `MS-25`/`MS-26` Blight and Masked Elite models (`warden.glb`, `mimic.glb`, `mimic_disguise.glb`, `drowner.glb`, `swarmling.glb`, `elite_mask.glb`).
- `tools/render_previews.py`: offline Cycles CPU `2×2` turntable contact-sheet preview generator (supports `--composite-matron`).

| Asset (`assets/models/`) | Target Budget | Forward Axis | Ground Pivot | Key Notes |
| --- | --- | --- | --- | --- |
| `toya.glb` | <= 2,500 tris | `-Z` | `y = 0.0` | ~1.80 m tall; scabbard + lantern on left (`-X`), pauldron + hair streak on right (`+X`) |
| `tsukikage.glb` | <= 600 tris | `-Z` | guard origin | Open C-shaped silver crescent guard + faceted collar (**no disc guard**) + hanging crescent pommel charm; blade spans `z = -0.06..-0.95` (glint mounted at `z = -0.42`) |
| `shrine_lantern.glb` | <= 300 tris | `-Z` | center top-offset | Rectangular iron-frame lantern with warm amber core |
| `husk.glb` | <= 1,200 tris | `-Z` | `y = 0.0` | Hunched, 4-clawed arms, ember chest crack, horned Oni head + left shoulder mask |
| `wailer.glb` | <= 1,200 tris | `-Z` | `y = 0.0` | Hovering hooded shroud, tapered tail, split crying mask with cyan tear |
| `prop_stone_lantern.glb` | <= 500 tris | `-Z` | `y = 0.0` | Fits `0.88 x 2.00 x 0.88 m` breakable collider |
| `prop_fence.glb` | <= 400 tris | `-Z` | `y = 0.0` | Fits `2.50 x 1.15 x 0.30 m` breakable collider |
| `prop_paper_door.glb` | <= 400 tris | `-Z` | `y = 0.0` | Fits `1.75 x 2.40 x 0.22 m` breakable collider |
| `prop_torii.glb` | <= 800 tris | `-Z` | `y = 0.0` | ~7.4 m span, 5.0 m clear passage; frames north and south boss-square entries |
| `matron_body.glb` | <= 4,500 tris | `-Z` | `y = 0.0` | ~6.4 m tall modular boss body; crooked ankle-length arms, rafters, tiles, rear ember peek, 10 head masks |
| `matron_mask_weeping.glb` | <= 450 tris | `-Z` | center origin | Phase-1 breakable mask (`~0.66 x 0.84 m`), 2 temple nails, glowing `#8CF5FF` tears |
| `matron_mask_smiling.glb` | <= 450 tris | `-Z` | center origin | Phase-1 breakable mask (`~0.66 x 0.84 m`), serene squint, wide smile, fine `#FF7A26` cheek crack |
| `matron_mask_child.glb` | <= 450 tris | `-Z` | center origin | Phase-1 breakable mask (`~0.68 x 0.78 m`), wide hollow eyes, O-mouth, 1 temple nail |
| `matron_rib.glb` | <= 250 tris | `-Z` | outer hinge | Swinging curved rafter rib (right side, 3 instances) |
| `matron_rib_left.glb` | <= 250 tris | `-Z` | outer hinge | Positive-scale mirrored left rafter rib (3 instances; avoids negative scale culling) |
| `matron_hearth.glb` | <= 450 tris | `-Z` | center origin | Square stone `irori` hearth with charred logs and glowing ember core (`~1.5 m`) |
| `matron_lantern.glb` | <= 420 tris | `-Z` | top bail | Cutout torn paper `chochin` lantern with unmerged `EmberCore` child for Phase-2 lighting |
| `prop_chabudai_table.glb` | <= 700 tris | `-Z` | `y = 0.0` | Empty House side dining table (`~2.8 x 0.62 x 1.5 m`), 3 `zabuton` cushions, abandoned meal |
| `prop_shoji_wall.glb` | <= 850 tris | `-Z` | `y = 0.0` | Empty House ajar shoji wall (`~11.6 x 4.6 m`), 4 gap masks (1 dim cyan tear strip, `emit 0.65`) |
| `prop_torn_lantern.glb` | <= 460 tris | `-Z` | top bail | Cutout torn `chochin` lantern with slack hanging cord (`EmberCore` preserved) |
| `prop_blackened_frame.glb` | <= 280 tris | `-Z` | center origin | Empty House broken alcove frame with flat ink splatter and corner glass shards |
| `warden.glb` | <= 1,400 tris | `-Z` | `y = 0.0` | Hollow Warden brute (`~2.5 m` w/ horns); preserves unmerged `ArmorShell` child |
| `mimic.glb` | <= 950 tris | `-Z` | `y = 0.0` | Dual-masked violet trickster (`~1.76 m`), blood-crimson `#C82B1E` grin & rib cracks |
| `mimic_disguise.glb` | <= 450 tris | `-Z` | `y = 0.0` | Weathered stone `hokora` shrine decoy (`~1.56 m`), broken crimson base-crack tell |
| `drowner.glb` | <= 950 tris | `-Z` | `y = 0.0` | Waterlogged kelp-draped specter (`~1.86 m`), overhanging wet cowl, forward claws |
| `swarmling.glb` | <= 420 tris | `-Z` | `y = 0.0` | Skittering volatile mite (`~0.73 m`), glowing ember back sac with curved vein ribs |
| `elite_mask.glb` | <= 380 tris | `-Z` | center origin | Horned oni-crown power mask (`~0.65 x 0.81 m`); preserves unmerged `PowerCrest` child |

- **Coordinate reminder:** All exported `.glb` assets use **`-Z` forward** (Blender `+Y` with `export_yup=True`). Because `MatronBoss._rig` (`scripts/boss/matron.gd`) faces **`+Z` forward**, its mounted `.glb` children (`MatronBodyModel`, ribs, hearth, masks, lanterns) apply `rotation.y = PI`.
- **Node contract:** `Player/Visual/Tsukikage` stays at its exact path so `FormRunner` attaches the golden Resonance glint cleanly at local `(0.0, 0.0, -0.42)`.

## 4. Forward+ Environment Targets

- **Tonemap:** ACES (`tonemap_mode = 3`), exposure `1.0`, white `6.0`.
- **Glow:** enabled, `intensity = 0.55`, `bloom = 0.14`, `hdr_threshold = 1.05`, `blend_mode = Softlight/Screen`.
- **Fog:** distance fog (`density = 0.012`) plus subtle `volumetric_fog_enabled = true` (`density = 0.0085`, `anisotropy = 0.35`, `length = 64.0`), dynamically tinted by `SkyController` across Dusk -> Night -> Dawn and overridden softly during Ember Realm, Moonlight Realm, and Empty House Phase 3.
- **VFX:** lightweight `GPUParticles3D` bursts for slash sparks, Ember orbs/trails, Moonlight waves/parries, and Eclipse detonations.
