# Moonsever: Last Light - Early Art Bible (v0.1 Art Slice)

Compact reference derived from the approved sheets in `concept/` (`toya-turnaround.png`, `tsukikage-blade.png`, `key-art-blight-moon.png`, `realm-empty-house.png`). Covers the stylized crisp anime low-to-mid poly slice (`MS-31` / `MS-32`).

> Deferred `MS-30` concept updates: regenerated Gemini sheets for `tsukikage-blade.png`, `matron-design-sheet.png`, and `realm-empty-house.png` remain queued for Meinard. `tsukikage.glb` already removes the round disc guard artifact.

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

All `.glb` files are built offline via headless Blender 5.3.0 (`tools/build_art_slice.py`, `--background --factory-startup`). No Blender MCP is used.

| Asset (`assets/models/`) | Target Budget | Forward Axis | Ground Pivot | Key Notes |
| --- | --- | --- | --- | --- |
| `toya.glb` | <= 2,500 tris | `-Z` | `y = 0.0` | ~1.80 m tall; scabbard + lantern on left (`-X`), pauldron + hair streak on right (`+X`) |
| `tsukikage.glb` | <= 450 tris | `-Z` | guard origin | Clean faceted steel collar, **no disc guard**; blade midpoint at `z = -0.42` |
| `shrine_lantern.glb` | <= 300 tris | `-Z` | center top-offset | Rectangular iron-frame lantern with warm amber core |
| `husk.glb` | <= 1,200 tris | `-Z` | `y = 0.0` | Hunched, 4-clawed arms, ember chest crack, horned Oni head + left shoulder mask |
| `wailer.glb` | <= 1,200 tris | `-Z` | `y = 0.0` | Hovering hooded shroud, tapered tail, split crying mask with cyan tear |
| `prop_stone_lantern.glb` | <= 500 tris | `-Z` | `y = 0.0` | Fits `0.88 x 2.00 x 0.88 m` breakable collider |
| `prop_fence.glb` | <= 400 tris | `-Z` | `y = 0.0` | Fits `2.50 x 1.15 x 0.30 m` breakable collider |
| `prop_paper_door.glb` | <= 400 tris | `-Z` | `y = 0.0` | Fits `1.75 x 2.40 x 0.22 m` breakable collider |
| `prop_torii.glb` | <= 800 tris | `-Z` | `y = 0.0` | ~7.4 m span, 5.0 m clear passage; frames north and south boss-square entries |

- **Coordinate reminder:** `Player`, `Husk`, and `Wailer` use **`-Z` forward** (Blender `+Y` with `export_yup=True`). `MatronBoss` rig currently uses **`+Z` forward** (`scripts/boss/matron.gd`).
- **Node contract:** `Player/Visual/Tsukikage` stays at its exact path so `FormRunner` attaches the golden Resonance glint cleanly at local `(0.0, 0.0, -0.42)`.

## 4. Forward+ Environment Targets

- **Tonemap:** ACES (`tonemap_mode = 3`), exposure `1.0`, white `6.0`.
- **Glow:** enabled, `intensity = 0.55`, `bloom = 0.14`, `hdr_threshold = 1.05`, `blend_mode = Softlight/Screen`.
- **Fog:** distance fog (`density = 0.012`) plus subtle `volumetric_fog_enabled = true` (`density = 0.0085`, `anisotropy = 0.35`, `length = 64.0`), dynamically tinted by `SkyController` across Dusk -> Night -> Dawn and overridden softly during Ember Realm, Moonlight Realm, and Empty House Phase 3.
- **VFX:** lightweight `GPUParticles3D` bursts for slash sparks, Ember orbs/trails, Moonlight waves/parries, and Eclipse detonations.
