"""Offline headless Blender 5.3.0 generator for Moonsever's MS-25/MS-26 Blight & Elite models.

No Blender MCP is used. Reuses helpers from tools/build_art_slice.py and tools/build_ms30_assets.py.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python-exit-code 1 --python tools/build_blights.py -- --out-dir /path/to/out

Convention:
    All assets use Blender +Y -> Godot -Z forward and Blender +Z -> Godot +Y up
    (export_yup=True), matching BlightActor._visual.rotation.y = atan2(-dx, -dz).
    Note: bas.make_cyl places r_bot at -Z and r_top at +Z; under right-handed Rx,
    Rx(-90 deg) points local +Z forward (+Y), while Rx(+90 deg) points +Z backward (-Y).
"""

import argparse
import math
import os
import sys

sys.dont_write_bytecode = True

import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(SCRIPT_DIR)
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_art_slice as bas  # noqa: E402
import build_ms30_assets as bma  # noqa: E402

BUDGETS = {
    "warden.glb": 1400,
    "mimic.glb": 950,
    "mimic_disguise.glb": 450,
    "drowner.glb": 950,
    "swarmling.glb": 420,
    "elite_mask.glb": 380,
}


def _merge_named_group(objs, group_name: str):
    """Join a specific list of mesh objects into one origin-anchored multi-material mesh."""
    if not objs:
        return None
    anchor_mesh = bpy.data.meshes.new(group_name)
    anchor = bpy.data.objects.new(group_name, anchor_mesh)
    bpy.context.collection.objects.link(anchor)
    bpy.ops.object.select_all(action="DESELECT")
    anchor.select_set(True)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = anchor
    bpy.ops.object.join()
    anchor.name = group_name
    anchor.data.name = group_name
    return anchor


def export_blight(out_dir: str, filename: str, groups: dict[str, list] | None = None) -> dict:
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, filename)
    budget = BUDGETS[filename]
    keep = set()
    if groups:
        for g_name, g_objs in groups.items():
            merged = _merge_named_group(g_objs, g_name)
            if merged is not None:
                keep.add(merged.name)
    stem = os.path.splitext(filename)[0]
    bma._merge_meshes(stem, keep_names=tuple(keep))
    tris, min_v, max_v = bas.scene_stats()
    size_godot = (max_v.x - min_v.x, max_v.z - min_v.z, max_v.y - min_v.y)
    status = "OK" if tris <= budget else "OVER_BUDGET"
    print(
        f"[EXPORT] {filename:26s} tris={tris:4d}/{budget:4d} ({status}) "
        f"godot_size=({size_godot[0]:.2f}, {size_godot[1]:.2f}, {size_godot[2]:.2f}) "
        f"min_y={min_v.z:.3f}"
    )
    if tris > budget:
        raise RuntimeError(f"{filename} exceeded triangle budget: {tris} > {budget}")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=False,
        export_normals=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    return {"file": filename, "tris": tris, "budget": budget, "size": size_godot, "min_y": min_v.z}


# ---------------------------------------------------------------------------
# 1. Hollow Warden (fear of war) — armored brute with detachable ArmorShell
# ---------------------------------------------------------------------------
def build_warden(out_dir: str):
    """~2.5 m horned armored brute. Preserves separate `ArmorShell` child node."""
    bas.clear_scene()
    m_void = bas.make_mat("Warden_Void", "#0C0D12", 0.92)
    m_smoke = bas.make_mat("Warden_Smoke", "#181B26", 0.88)
    m_slate = bas.make_mat("Warden_Armor", "#3A3D4A", 0.62, metallic=0.45)
    m_slate_hi = bas.make_mat("Warden_ArmorHi", "#525666", 0.54, metallic=0.52)
    m_wood = bas.make_mat("Warden_Club", "#2B2016", 0.88)
    m_bone = bas.make_mat("Warden_Mask", "#8E8A7E", 0.72)
    m_horn = bas.make_mat("Warden_Horn", "#B8A878", 0.66)
    m_ember = bas.make_mat("Warden_Ember", "#FF7A26", 0.22, emit_hex="#FF7A26", emit_strength=1.95)

    for sx in (-1.0, 1.0):
        lx = sx * 0.34
        bas.make_box(f"Foot_{sx}", (0.28, 0.42, 0.14), (lx, 0.06, 0.07), mat=m_void, taper_top=(0.86, 0.84))
        bas.make_cyl(f"Shin_{sx}", 0.14, 0.17, 0.64, 6, (lx, -0.02, 0.44), mat=m_void)
        bas.make_cyl(f"Thigh_{sx}", 0.18, 0.23, 0.48, 6, (lx, -0.04, 0.92), (10.0, 0.0, 0.0), mat=m_smoke)

    torso_rings = [
        bas.ellipse_ring(1.00, 0.46, 0.34, 8, cy=-0.04),
        bas.ellipse_ring(1.38, 0.58, 0.42, 8, cy=0.04),
        bas.ellipse_ring(1.78, 0.66, 0.46, 8, cy=0.14),
        bas.ellipse_ring(2.02, 0.42, 0.32, 8, cy=0.12),
    ]
    bas.make_loft("WardenTorso", torso_rings, mat=m_void, smooth=False)
    # Flush inner ember fissure (dramatically revealed once ArmorShell shatters)
    bas.make_box("CoreCrackV", (0.11, 0.035, 0.42), (0.0, 0.495, 1.50), (-19.0, 0.0, 6.0), mat=m_ember)
    bas.make_box("CoreCrackH", (0.30, 0.035, 0.07), (0.0, 0.515, 1.56), (-19.0, 0.0, -14.0), mat=m_ember)
    # Tapered smoke mantle spines fanning UP-AND-BACK (r_bot thick at base, Rx > 0 tilts +Z toward -Y)
    for idx, (tx, ty, tz, rx, ry, h) in enumerate((
        (0.0, -0.32, 1.94, 32.0, 0.0, 0.62),
        (-0.32, -0.28, 1.88, 28.0, -14.0, 0.52),
        (0.32, -0.28, 1.88, 28.0, 14.0, 0.52),
    )):
        bas.make_cyl(f"BackPlume_{idx}", 0.14, 0.02, h, 4, (tx, ty, tz), (rx, ry, 0.0), mat=m_smoke)

    # Hulking arms + outward-pointing knuckle spikes (Rx=-96 puts sharp r_top forward +Y)
    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"Arm_{sx}",
            [((sx * 0.66, 0.10, 1.72), 0.19), ((sx * 0.80, 0.24, 1.24), 0.16), ((sx * 0.72, 0.54, 0.84), 0.15)],
            sides=6, mat=m_void,
        )
        bas.make_box(f"Gauntlet_{sx}", (0.26, 0.30, 0.32), (sx * 0.72, 0.58, 0.82), (48.0, 0.0, 0.0), mat=m_slate)
        for ki in (-0.07, 0.0, 0.07):
            bas.make_cyl(f"Knuckle_{sx}_{ki}", 0.028, 0.006, 0.10, 4, (sx * 0.72 + ki, 0.74, 0.76), (-96.0, 0.0, 0.0), mat=m_slate_hi)

    # Heavy studded kanabo war-club: Rx=-98 aims thick head (r_top=0.125) FORWARD & slightly down (+Y, -Z)
    club_rot = (-98.0, 0.0, -10.0)
    club_center = Vector((0.76, 0.96, 0.72))
    club_axis = Euler(tuple(math.radians(a) for a in club_rot), "XYZ").to_matrix() @ Vector((0.0, 0.0, 1.0))
    bas.make_cyl("WarClub", 0.062, 0.128, 1.18, 6, club_center, club_rot, mat=m_wood)
    for si, t_off in enumerate((0.12, 0.30, 0.48)):
        band_r = (0.062 + (0.128 - 0.062) * (t_off / 1.18 + 0.5)) * 2.08
        bas.make_box(f"ClubBand_{si}", (band_r, 0.065, band_r), club_center + club_axis * t_off, (-8.0, 0.0, -10.0), mat=m_slate_hi)

    # Raised kabuto war-mask head clearing upper torso cleanly (chin & jaw exposed)
    bas.make_sphere("HeadCore", (0.28, 0.26, 0.28), (0.0, 0.32, 2.03), segs=7, rings=5, mat=m_void, smooth=False)
    bma.make_mask_shell("WarMask", 0.46, 0.48, 0.14, 0.05, mat=m_bone, loc=(0.0, 0.54, 2.02), rot_deg=(-8.0, 0.0, 0.0), cols=5, rows=5)
    bas.make_box("VisorSlit", (0.28, 0.026, 0.048), (0.0, 0.608, 2.05), (-8.0, 0.0, 0.0), mat=m_ember)
    bas.make_box("JawSlit", (0.20, 0.026, 0.036), (0.0, 0.585, 1.90), (-8.0, 0.0, 0.0), mat=m_void)
    bas.make_box("KabutoDome", (0.56, 0.50, 0.16), (0.0, 0.34, 2.25), (-8.0, 0.0, 0.0), mat=m_slate, taper_top=(0.76, 0.76))
    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"KabutoHorn_{sx}",
            [((sx * 0.18, 0.48, 2.26), 0.042), ((sx * 0.34, 0.52, 2.40), 0.028), ((sx * 0.28, 0.46, 2.54), 0.008)],
            sides=4, mat=m_horn,
        )

    # Separate unmerged `ArmorShell` group snugly seated to torso slope (hidden on armor break)
    armor_objs = [
        bas.make_box("CuirassFrontTop", (0.94, 0.12, 0.36), (0.0, 0.57, 1.64), (-15.0, 0.0, 0.0), mat=m_slate),
        bas.make_box("CuirassFrontBot", (0.82, 0.12, 0.30), (0.0, 0.48, 1.28), (-18.0, 0.0, 0.0), mat=m_slate_hi),
        bas.make_box("ArmorSeamGlow", (0.74, 0.042, 0.044), (0.0, 0.568, 1.430), (-16.0, 0.0, 0.0), mat=m_ember),
        bas.make_box("CuirassBack", (0.94, 0.14, 0.68), (0.0, -0.37, 1.50), (-8.0, 0.0, 0.0), mat=m_slate),
    ]
    for sx in (-1.0, 1.0):
        armor_objs.append(bas.make_box(f"SodeTop_{sx}", (0.20, 0.54, 0.38), (sx * 0.78, 0.12, 1.84), (0.0, sx * -20.0, 0.0), mat=m_slate_hi))
        armor_objs.append(bas.make_box(f"SodeLow_{sx}", (0.18, 0.50, 0.30), (sx * 0.88, 0.14, 1.46), (0.0, sx * -16.0, 0.0), mat=m_slate))
        # Proud between top/low sode gap (no burial/Z-fighting)
        armor_objs.append(bas.make_box(f"SodeGlow_{sx}", (0.08, 0.42, 0.048), (sx * 0.94, 0.13, 1.64), (0.0, sx * -18.0, 0.0), mat=m_ember))
        armor_objs.append(bas.make_box(f"Kusazuri_{sx}", (0.14, 0.48, 0.44), (sx * 0.56, 0.02, 0.96), (0.0, sx * -14.0, 0.0), mat=m_slate))

    return export_blight(out_dir, "warden.glb", groups={"ArmorShell": armor_objs})


# ---------------------------------------------------------------------------
# 2. Mimic (fear of strangers) — lanky dual-masked ink-violet trickster
# ---------------------------------------------------------------------------
def build_mimic(out_dir: str):
    """~1.76 m eerie hunched dual-masked trickster facing +Y (Godot -Z)."""
    bas.clear_scene()
    m_void = bas.make_mat("Mimic_Void", "#120B1B", 0.88)
    m_cloth = bas.make_mat("Mimic_Cloth", "#362B47", 0.90)
    m_cloth_hi = bas.make_mat("Mimic_ClothHi", "#4C3E63", 0.86)
    m_bone = bas.make_mat("Mimic_Mask", "#A5A193", 0.68)
    m_ink = bas.make_mat("Mimic_Ink", "#0C0D12", 0.42)
    # Blood crimson per docs/art-bible.md (#C82B1E / #E04A2B) rather than hot pink
    m_crimson = bas.make_mat("Mimic_Crimson", "#C82B1E", 0.22, emit_hex="#E04A2B", emit_strength=1.65)

    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"Leg_{sx}",
            [((sx * 0.20, 0.04, 0.03), 0.052), ((sx * 0.22, -0.14, 0.44), 0.052), ((sx * 0.17, 0.02, 0.86), 0.082)],
            sides=5, mat=m_void,
        )
        bas.make_box(f"Foot_{sx}", (0.11, 0.22, 0.04), (sx * 0.20, 0.08, 0.02), mat=m_void)

    torso_rings = [
        bas.ellipse_ring(0.80, 0.20, 0.16, 7, cy=-0.02),
        bas.ellipse_ring(1.16, 0.26, 0.20, 7, cy=0.06),
        bas.ellipse_ring(1.48, 0.30, 0.23, 7, cy=0.16),
    ]
    bas.make_loft("MimicTorso", torso_rings, mat=m_void, smooth=False)
    # Asymmetric jagged crimson rib-fissure (replaces straight necktie bar)
    bas.make_box("ChestCrackA", (0.032, 0.032, 0.28), (0.02, 0.275, 1.20), (-16.0, 22.0, 0.0), mat=m_crimson)
    bas.make_box("ChestCrackB", (0.14, 0.030, 0.028), (-0.01, 0.270, 1.18), (-16.0, -34.0, 0.0), mat=m_crimson)

    # Tattered hanging shrine rags tucked cleanly inside the shoulder curve
    for idx, (rx, ry, rz, ry_deg, h, mat) in enumerate((
        (0.0, -0.15, 0.96, 0.0, 0.94, m_cloth),
        (-0.22, -0.08, 1.02, 16.0, 0.82, m_cloth_hi),
        (0.22, -0.08, 1.02, -16.0, 0.82, m_cloth_hi),
        (-0.25, 0.10, 1.08, 22.0, 0.62, m_cloth),
        (0.25, 0.10, 1.08, -22.0, 0.62, m_cloth),
    )):
        bas.make_cyl(f"Rag_{idx}", 0.015, 0.085, h, 4, (rx, ry, rz), (-12.0, ry_deg, 0.0), mat=mat)

    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"Arm_{sx}",
            [((sx * 0.28, 0.14, 1.40), 0.072), ((sx * 0.48, -0.06, 1.12), 0.050),
             ((sx * 0.44, 0.34, 0.96), 0.046), ((sx * 0.36, 0.58, 0.72), 0.036)],
            sides=5, mat=m_void,
        )
        for ci in (-1, 0, 1):
            off = ci * 0.048
            bma.make_tube_chain(
                f"Claw_{sx}_{ci}",
                [((sx * 0.36 + off * 0.5, 0.59, 0.71), 0.016),
                 ((sx * 0.35 + off, 0.72, 0.60), 0.012),
                 ((sx * 0.32 + off * 0.8, 0.68, 0.45), 0.007)],
                sides=4, mat=m_bone,
            )

    # Primary split smiling mask with creepy sideways head-tilt (Ry=10 deg) and transformed features
    bas.make_sphere("HeadCore", (0.18, 0.17, 0.20), (0.0, 0.22, 1.56), segs=6, rings=5, mat=m_void, smooth=False)
    mw, mh, mcd = 0.36, 0.44, 0.12
    m_origin = Vector((0.0, 0.36, 1.56))
    m_rot_deg = (-6.0, 10.0, 0.0)
    m_rot = Euler(tuple(math.radians(a) for a in m_rot_deg), "XYZ").to_matrix()
    bma.make_mask_shell("MainMask", mw, mh, mcd, 0.04, mat=m_bone, loc=m_origin, rot_deg=m_rot_deg, cols=6, rows=6)
    for sx in (-1.0, 1.0):
        ex, ez = sx * 0.072, 0.055
        ey = bma._mask_surface_y(ex, ez, mw, mh, mcd) + 0.006
        cyaw = bma._mask_cheek_yaw_deg(ex, ez, mw, mh, mcd, 0.62, 0.86)
        eye_obj = bas.make_box(f"Eye_{sx}", (0.072, 0.018, 0.030), m_origin + m_rot @ Vector((ex, ey, ez)), mat=m_ink)
        local_r = Euler((0.0, math.radians(-sx * 16.0), math.radians(cyaw)), "XYZ").to_matrix()
        eye_obj.rotation_euler = (m_rot @ local_r).to_euler("XYZ")
    grin_local = [(-0.105, -0.058, 0.010), (-0.052, -0.090, 0.013), (0.0, -0.102, 0.014), (0.052, -0.090, 0.013), (0.105, -0.058, 0.010)]
    bma.make_tube_chain(
        "CrimsonGrin",
        [(m_origin + m_rot @ Vector((gx, bma._mask_surface_y(gx, gz, mw, mh, mcd) + 0.005, gz)), gr) for gx, gz, gr in grin_local],
        sides=4, mat=m_crimson,
    )
    # Tucked secondary shoulder mask (+X -> outward rot_z = -48 deg) with dark iron nail
    bma._add_mini_mask("TwinMask", (0.31, 0.21, 1.44), (-8.0, 14.0, -48.0), 0.62, m_bone, m_ink, m_ink)
    return export_blight(out_dir, "mimic.glb")


# ---------------------------------------------------------------------------
# 3. Mimic Disguise — weathered stone hokora shrine with subtle crimson crack
# ---------------------------------------------------------------------------
def build_mimic_disguise(out_dir: str):
    """~1.54 m roadside stone shrine decoy with subtle broken crimson base-crack tell."""
    bas.clear_scene()
    m_stone = bas.make_mat("Hokora_Stone", "#3A3D4A", 0.92)
    m_stone_hi = bas.make_mat("Hokora_StoneHi", "#525666", 0.88)
    m_wood = bas.make_mat("Hokora_Wood", "#2B2016", 0.90)
    m_void = bas.make_mat("Hokora_Alcove", "#0C0D12", 0.95)
    m_crack = bas.make_mat("Hokora_Tell", "#C82B1E", 0.25, emit_hex="#E04A2B", emit_strength=1.30)

    # Stepped plinth with recessed overlapping crimson crack seam broken by 4 stone corner wedges
    bas.make_box("PlinthBot", (1.14, 1.14, 0.16), (0.0, 0.0, 0.08), mat=m_stone)
    bas.make_box("CrimsonTell", (0.98, 0.98, 0.046), (0.0, 0.0, 0.180), mat=m_crack)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bas.make_box(f"CornerWedge_{sx}_{sy}", (0.14, 0.14, 0.052), (sx * 0.46, sy * 0.46, 0.180), mat=m_stone)
    bas.make_box("PlinthTop", (1.08, 1.08, 0.14), (0.0, 0.0, 0.270), mat=m_stone_hi, taper_top=(0.90, 0.90))

    # Shrine body chamber + dark recessed offering alcove with subtle lurking eye slits
    bas.make_box("BodyBack", (0.86, 0.56, 0.72), (0.0, -0.14, 0.70), mat=m_stone)
    for sx in (-1.0, 1.0):
        bas.make_box(f"BodyWall_{sx}", (0.20, 0.28, 0.72), (sx * 0.33, 0.28, 0.70), mat=m_stone)
    bas.make_box("AlcoveVoid", (0.46, 0.08, 0.58), (0.0, 0.18, 0.665), mat=m_void)
    for sx in (-1.0, 1.0):
        bas.make_box(f"InnerEye_{sx}", (0.052, 0.02, 0.022), (sx * 0.085, 0.228, 0.705), mat=m_crack)
    bas.make_box("BodyLintel", (0.92, 0.90, 0.10), (0.0, 0.02, 1.11), mat=m_wood)

    # Flared upturned stone gable roof rotated around shared base pivot (zero floating wedge gap)
    pivot = Vector((0.0, 0.02, 1.15))
    tilt_rad = math.radians(3.2)
    rot_m = Euler((0.0, tilt_rad, 0.0), "XYZ").to_matrix()
    for r_name, r_size, dz, r_mat, r_taper in (
        ("RoofBase", (1.30, 1.24, 0.14), 0.065, m_stone, (0.76, 0.74)),
        ("RoofUpper", (0.98, 0.92, 0.18), 0.222, m_stone_hi, (0.82, 0.18)),
        ("RoofRidge", (0.86, 0.16, 0.08), 0.342, m_stone, (1.0, 1.0)),
    ):
        bas.make_box(r_name, r_size, pivot + rot_m @ Vector((0.0, 0.0, dz)), (0.0, 3.2, 0.0), mat=r_mat, taper_top=r_taper)
    return export_blight(out_dir, "mimic_disguise.glb")


# ---------------------------------------------------------------------------
# 4. Drowner (fear of deep water) — kelp-draped abyssal pull specter
# ---------------------------------------------------------------------------
def build_drowner(out_dir: str):
    """~1.84 m waterlogged specter with twisted skirt, kelp fronds, and forward claws."""
    bas.clear_scene()
    m_deep = bas.make_mat("Drowner_Deep", "#0D1E2C", 0.72)
    m_wet = bas.make_mat("Drowner_Wet", "#18364A", 0.52)
    m_kelp = bas.make_mat("Drowner_Kelp", "#1F444A", 0.78)
    m_claw = bas.make_mat("Drowner_Claw", "#6B808C", 0.62)
    m_mask = bas.make_mat("Drowner_Mask", "#9BA6AA", 0.66)
    m_ink = bas.make_mat("Drowner_Ink", "#091018", 0.45)
    m_cyan = bas.make_mat("Drowner_Cyan", "#5EE8FF", 0.18, emit_hex="#5EE8FF", emit_strength=1.90)

    # Helically twisted water-column skirt (cap_bottom=False avoids coplanar overlap with BaseRipple)
    body_rings = [
        bas.ellipse_ring(0.00, 0.44, 0.40, 8, phase=0.00),
        bas.ellipse_ring(0.36, 0.30, 0.28, 8, cy=-0.04, phase=0.25),
        bas.ellipse_ring(0.82, 0.34, 0.28, 8, cy=0.02, phase=0.50),
        bas.ellipse_ring(1.24, 0.43, 0.33, 8, cy=0.08, phase=0.70),
        bas.ellipse_ring(1.48, 0.30, 0.26, 8, cy=0.06, phase=0.85),
    ]
    bas.make_loft("WaterBody", body_rings, mat=m_deep, cap_bottom=False, smooth=False)
    bas.make_cyl("ChestCore", 0.12, 0.085, 0.055, 6, (0.0, 0.382, 1.06), (-104.0, 0.0, 0.0), mat=m_cyan)
    bas.make_cyl("BaseRipple", 0.50, 0.46, 0.04, 10, (0.0, 0.0, 0.02), mat=m_wet)

    # Overhanging wet cowl hood tucked behind mask face (y<=0.30) and overhanging brow at z=1.80
    hood_rings = [
        bas.ellipse_ring(1.32, 0.35, 0.28, 8, cy=0.02),
        bas.ellipse_ring(1.60, 0.33, 0.28, 8, cy=0.01),
        bas.ellipse_ring(1.72, 0.30, 0.30, 8, cy=0.03),
        bas.ellipse_ring(1.80, 0.23, 0.28, 8, cy=0.12),
        bas.ellipse_ring(1.88, 0.07, 0.09, 8, cy=-0.08),
    ]
    bas.make_loft("WetHood", hood_rings, mat=m_wet, smooth=False)

    # Soaked kelp ribbons seated cleanly inside shoulder contour (no horizontal side shelves)
    for idx, (kx, ky, kz, h, mat) in enumerate((
        (-0.27, -0.12, 0.90, 0.86, m_kelp), (0.27, -0.12, 0.86, 0.92, m_kelp),
        (0.0, -0.20, 0.82, 0.96, m_wet), (-0.15, -0.18, 0.94, 0.76, m_kelp), (0.15, -0.18, 0.92, 0.80, m_kelp),
    )):
        bas.make_cyl(f"Kelp_{idx}", 0.016, 0.075, h, 4, (kx, ky, kz), (-10.0, kx * 26.0, 0.0), mat=mat)

    # Outstretched pulling drowned arms + anchored FORWARD-pointing pale claws (Rx=-94 -> +Z forward)
    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"Arm_{sx}",
            [((sx * 0.42, 0.12, 1.24), 0.11), ((sx * 0.46, 0.44, 1.02), 0.085), ((sx * 0.36, 0.78, 0.94), 0.065)],
            sides=5, mat=m_deep,
        )
        bas.make_cyl(f"ElbowKelp_{sx}", 0.012, 0.062, 0.56, 4, (sx * 0.46, 0.44, 0.74), mat=m_kelp)
        for ci in (-1, 0, 1):
            off = ci * 0.044
            bas.make_cyl(
                f"Claw_{sx}_{ci}", 0.019, 0.005, 0.22, 4,
                (sx * 0.36 + off, 0.855, 0.928 - abs(off) * 0.22),
                (-94.0, 0.0, -off * 110.0), mat=m_claw,
            )

    # Raised weathered drowned mask with surface-hugged curved cyan tears & exposed mouth
    mw, mh, mcd = 0.36, 0.42, 0.12
    m_org = Vector((0.0, 0.36, 1.54))
    bma.make_mask_shell("DrownerMask", mw, mh, mcd, 0.04, mat=m_mask, loc=m_org, cols=6, rows=6)
    yf = lambda x, z: m_org.y + bma._mask_surface_y(x, z, mw, mh, mcd)
    yaw = lambda x, z: bma._mask_cheek_yaw_deg(x, z, mw, mh, mcd, 0.62, 0.86)
    for sx in (-1.0, 1.0):
        ex, ez = sx * 0.070, 0.052
        bas.make_box(f"Eye_{sx}", (0.068, 0.018, 0.052), (ex, yf(ex, ez) + 0.006, m_org.z + ez), (0.0, sx * 14.0, yaw(ex, ez)), mat=m_ink)
        bma.make_tube_chain(
            f"Tear_{sx}",
            [((ex, yf(ex, 0.025) + 0.007, m_org.z + 0.025), 0.013),
             ((ex * 1.04, yf(ex * 1.04, -0.040) + 0.007, m_org.z - 0.040), 0.011),
             ((ex * 0.96, yf(ex * 0.96, -0.110) + 0.006, m_org.z - 0.110), 0.007)],
            sides=4, mat=m_cyan,
        )
    bas.make_cyl("Mouth", 0.044, 0.040, 0.020, 6, (0.0, yf(0.0, -0.105) + 0.006, m_org.z - 0.105), (-90.0, 0.0, 0.0), mat=m_ink)
    return export_blight(out_dir, "drowner.glb")


# ---------------------------------------------------------------------------
# 5. Swarmling (fear of crowds & sickness) — tiny volatile exploding mite
# ---------------------------------------------------------------------------
def build_swarmling(out_dir: str):
    """~0.72 m skittering ink-mite with glowing volatile ember sac on its back."""
    bas.clear_scene()
    m_void = bas.make_mat("Swarm_Void", "#140A10", 0.90)
    m_bone = bas.make_mat("Swarm_Mask", "#8E8A7E", 0.72)
    m_ink = bas.make_mat("Swarm_Ink", "#0C0D12", 0.45)
    m_sac = bas.make_mat("Swarm_Sac", "#FF5428", 0.24, emit_hex="#FF5428", emit_strength=2.0)
    m_hot = bas.make_mat("Swarm_Hot", "#FFE49E", 0.20, emit_hex="#FFAE42", emit_strength=2.3)

    bas.make_sphere("Thorax", (0.24, 0.28, 0.18), (0.0, 0.02, 0.30), segs=7, rings=5, mat=m_void, smooth=False)
    bas.make_sphere("VolatileSac", (0.21, 0.24, 0.21), (0.0, -0.10, 0.49), segs=7, rings=5, mat=m_sac, smooth=False)
    bas.make_sphere("SacCrest", (0.11, 0.12, 0.10), (0.0, -0.12, 0.63), segs=5, rings=4, mat=m_hot, smooth=False)
    # 4-point curved ink vein ribs hugging the sac sphere cleanly (zero chord dip)
    for sx in (-1.0, 1.0):
        bma.make_tube_chain(
            f"VeinRib_{sx}",
            [((sx * 0.15, 0.04, 0.38), 0.022),
             ((sx * 0.215, -0.06, 0.48), 0.018),
             ((sx * 0.195, -0.21, 0.54), 0.014),
             ((sx * 0.11, -0.29, 0.59), 0.009)],
            sides=4, mat=m_void,
        )

    # 4 bent skittering legs embedded inside thorax and grounded at z = 0.000
    for sx in (-1.0, 1.0):
        for sy, y_off in ((1.0, 0.14), (-1.0, -0.14)):
            bma.make_tube_chain(
                f"Leg_{sx}_{sy}",
                [((sx * 0.15, y_off * 0.88, 0.28), 0.042),
                 ((sx * 0.34, y_off * 1.45, 0.34), 0.030),
                 ((sx * 0.30, y_off * 1.75, 0.002), 0.012)],
                sides=4, mat=m_void,
            )

    bma.make_mask_shell("SwarmMask", 0.28, 0.28, 0.09, 0.035, mat=m_bone, loc=(0.0, 0.29, 0.32), rot_deg=(8.0, 0.0, 0.0), cols=5, rows=5)
    for sx in (-1.0, 1.0):
        bas.make_box(f"Eye_{sx}", (0.050, 0.016, 0.042), (sx * 0.056, 0.330, 0.34), (8.0, 0.0, -sx * 18.0), mat=m_ink)
    bas.make_box("Mouth", (0.066, 0.016, 0.026), (0.0, 0.335, 0.26), (8.0, 0.0, 0.0), mat=m_ink)
    return export_blight(out_dir, "swarmling.glb")


# ---------------------------------------------------------------------------
# 6. Masked Elite Breakable Power Mask (with unmerged `PowerCrest` for tinting)
# ---------------------------------------------------------------------------
def build_elite_mask(out_dir: str):
    """~0.65 x 0.81 m horned oni-crown mask floating above Masked elites (centered)."""
    bas.clear_scene()
    m_bone = bas.make_mat("Elite_Bone", "#EDE9DF", 0.62)
    m_horn = bas.make_mat("Elite_Horn", "#CFC7B4", 0.68)
    m_ink = bas.make_mat("Elite_Ink", "#0C0D12", 0.42)
    m_power = bas.make_mat("Elite_Power", "#FF7A26", 0.18, emit_hex="#FF7A26", emit_strength=2.2)

    w, h, cd, th, ct, bt = 0.64, 0.62, 0.18, 0.055, 0.64, 0.94
    yf = lambda x, z: bma._mask_surface_y(x, z, w, h, cd, ct, bt)
    yaw = lambda x, z: bma._mask_cheek_yaw_deg(x, z, w, h, cd, ct, bt)

    bma.make_mask_shell("EliteShell", w, h, cd, th, mat=m_bone, chin_taper=ct, brow_taper=bt, cols=7, rows=7, smooth=False)
    for sx in (-1.0, 1.0):
        ex, ez = sx * 0.135, 0.065
        # Compose Rz(brow_yaw) @ Rx(18) @ Ry(-sx*22) so fierce brow hugs sloped forehead cleanly
        brow_m = (
            Euler((0.0, 0.0, math.radians(yaw(ex, ez + 0.08))), "XYZ").to_matrix()
            @ Euler((math.radians(18.0), math.radians(-sx * 22.0), 0.0), "XYZ").to_matrix()
        )
        brow_obj = bas.make_box(f"Brow_{sx}", (0.140, 0.020, 0.034), (ex, yf(ex, ez + 0.08) + 0.002, ez + 0.08), mat=m_ink)
        brow_obj.rotation_euler = brow_m.to_euler("XYZ")
        bas.make_box(f"EyeSock_{sx}", (0.132, 0.018, 0.062), (ex, yf(ex, ez) + 0.003, ez), (7.0, -sx * 18.0, yaw(ex, ez)), mat=m_ink)
        bma.make_tube_chain(
            f"Horn_{sx}",
            [((sx * 0.17, yf(sx * 0.17, 0.24) - 0.01, 0.24), 0.048),
             ((sx * 0.30, 0.08, 0.38), 0.032),
             ((sx * 0.26, 0.16, 0.50), 0.009)],
            sides=4, mat=m_horn,
        )
    # Scowling fanged oni snarl hugging chin shell (zero floating corner overhang)
    mouth_xz = [(-0.14, -0.165, 0.016), (-0.07, -0.128, 0.024), (0.0, -0.152, 0.022), (0.07, -0.128, 0.024), (0.14, -0.165, 0.016)]
    bma.make_tube_chain(
        "Mouth",
        [((mx, yf(mx, mz) + 0.003, mz), mr) for mx, mz, mr in mouth_xz],
        sides=4, mat=m_ink,
    )

    # Symmetric vertical diamond sigil: roll 45 deg around Y FIRST, then pitch +17 deg onto forehead
    sigil_m = Euler((math.radians(17.0), 0.0, 0.0), "XYZ").to_matrix() @ Euler((0.0, math.radians(45.0), 0.0), "XYZ").to_matrix()
    sigil = bas.make_box("ForeheadSigil", (0.102, 0.022, 0.102), (0.0, yf(0.0, 0.20) + 0.004, 0.20), mat=m_power)
    sigil.rotation_euler = sigil_m.to_euler("XYZ")
    crest_objs = [
        sigil,
        bas.make_box("EyeGlow_L", (0.085, 0.016, 0.026), (-0.135, yf(-0.135, 0.065) + 0.011, 0.065), (7.0, 18.0, yaw(-0.135, 0.065)), mat=m_power),
        bas.make_box("EyeGlow_R", (0.085, 0.016, 0.026), (0.135, yf(0.135, 0.065) + 0.011, 0.065), (7.0, -18.0, yaw(0.135, 0.065)), mat=m_power),
    ]
    return export_blight(out_dir, "elite_mask.glb", groups={"PowerCrest": crest_objs})


BUILDERS = {
    "warden": build_warden,
    "mimic": build_mimic,
    "mimic_disguise": build_mimic_disguise,
    "drowner": build_drowner,
    "swarmling": build_swarmling,
    "elite_mask": build_elite_mask,
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description="Build Moonsever MS-25/MS-26 Blight & Elite .glb assets.")
    parser.add_argument("--out-dir", default=os.path.join(REPO_ROOT, "assets", "models"),
                        help="Destination folder for exported .glb assets.")
    parser.add_argument("--only", default="",
                        help="Comma-separated list of asset stems to build (default: all 6).")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    if args.only.strip():
        selected = [s.strip() for s in args.only.split(",") if s.strip()]
        if not selected:
            raise SystemExit(f"--only contained no valid asset stems. Valid: {', '.join(BUILDERS)}")
        unknown = [s for s in selected if s not in BUILDERS]
        if unknown:
            raise SystemExit(f"Unknown asset stem(s): {', '.join(unknown)}. Valid: {', '.join(BUILDERS)}")
    else:
        selected = list(BUILDERS.keys())
    results = [BUILDERS[stem](out_dir) for stem in selected]
    total_tris = sum(r["tris"] for r in results)
    print(f"[DONE] Exported {len(results)} Blight/Elite .glb asset(s) ({total_tris} total tris) to {out_dir}")


if __name__ == "__main__":
    main()
