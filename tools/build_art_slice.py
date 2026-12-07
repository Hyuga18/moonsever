"""Offline headless Blender 5.3.0 generator for Moonsever's early stylized anime art slice.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/build_art_slice.py

Exports 9 low-to-mid poly .glb assets under assets/models/ (Blender +Y -> Godot -Z forward,
Blender +Z -> Godot +Y up, grounded at y = 0.0 except blade/lantern mount origins).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models")

BUDGETS = {
    "toya.glb": 2500,
    "tsukikage.glb": 450,
    "shrine_lantern.glb": 300,
    "husk.glb": 1200,
    "wailer.glb": 1200,
    "prop_stone_lantern.glb": 500,
    "prop_fence.glb": 400,
    "prop_paper_door.glb": 400,
    "prop_torii.glb": 800,
}


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h: str, alpha: float = 1.0):
    h = h.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, hex_col: str, roughness: float = 0.82, metallic: float = 0.0,
             emit_hex: str | None = None, emit_strength: float = 0.0):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_rgba(hex_col)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emit_hex and emit_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = hex_rgba(emit_hex)
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def link_bm(name: str, bm: bmesh.types.BMesh, mat, smooth: bool = False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def make_box(name: str, size, loc=(0, 0, 0), rot_deg=(0, 0, 0), mat=None, taper_top=(1.0, 1.0), bevel: float = 0.0):
    bm = bmesh.new()
    sx, sy, sz = size
    bmesh.ops.create_cube(bm, size=1.0)
    tx, ty = taper_top
    for v in bm.verts:
        if v.co.z > 0.0:
            v.co.x *= sx * tx
            v.co.y *= sy * ty
        else:
            v.co.x *= sx
            v.co.y *= sy
        v.co.z *= sz
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    obj = link_bm(name, bm, mat, smooth=False)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj


def make_loft(name: str, rings, mat=None, cap_bottom: bool = True, cap_top: bool = True, smooth: bool = True):
    """Build a closed tubular loft from rings: list of (z, rx, ry, cx, cy, sides_or_pts)."""
    bm = bmesh.new()
    vert_rings = []
    for ring in rings:
        pts = ring
        vr = [bm.verts.new(Vector(p)) for p in pts]
        vert_rings.append(vr)
    n = len(vert_rings[0])
    for i in range(len(vert_rings) - 1):
        r0 = vert_rings[i]
        r1 = vert_rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    if cap_bottom and len(vert_rings[0]) >= 3:
        bm.faces.new(list(reversed(vert_rings[0])))
    if cap_top and len(vert_rings[-1]) >= 3:
        bm.faces.new(vert_rings[-1])
    return link_bm(name, bm, mat, smooth=smooth)


def ellipse_ring(z: float, rx: float, ry: float, sides: int = 10, cx: float = 0.0, cy: float = 0.0,
                 phase: float = 0.0, front_bias: float = 1.0):
    pts = []
    for i in range(sides):
        a = phase + (i / sides) * math.tau
        px = math.cos(a) * rx
        py = math.sin(a) * ry
        if py > 0.0:
            py *= front_bias
        pts.append((cx + px, cy + py, z))
    return pts


def make_cyl(name: str, r_bot: float, r_top: float, height: float, sides: int = 8,
             loc=(0, 0, 0), rot_deg=(0, 0, 0), mat=None, smooth: bool = False):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=sides,
        radius1=r_bot, radius2=r_top, depth=height
    )
    obj = link_bm(name, bm, mat, smooth=smooth)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj


def make_sphere(name: str, scale, loc=(0, 0, 0), rot_deg=(0, 0, 0), segs=10, rings=7, mat=None, smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    sx, sy, sz = scale
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    obj = link_bm(name, bm, mat, smooth=smooth)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj


def make_curved_panel(name: str, layers, mat=None, thickness: float = 0.03, smooth: bool = False):
    """Build a thickened curved sheet from layers of 3D points (same count per layer)."""
    bm = bmesh.new()
    rows = len(layers)
    cols = len(layers[0])
    outer = []
    inner = []
    for r in range(rows):
        o_row = []
        i_row = []
        for c in range(cols):
            p = Vector(layers[r][c])
            radial = Vector((p.x, p.y, 0.0))
            nrm = radial.normalized() if radial.length > 1e-4 else Vector((0.0, -1.0, 0.0))
            o_row.append(bm.verts.new(p + nrm * (thickness * 0.5)))
            i_row.append(bm.verts.new(p - nrm * (thickness * 0.5)))
        outer.append(o_row)
        inner.append(i_row)
    for r in range(rows - 1):
        for c in range(cols - 1):
            bm.faces.new((outer[r][c], outer[r][c + 1], outer[r + 1][c + 1], outer[r + 1][c]))
            bm.faces.new((inner[r][c + 1], inner[r][c], inner[r + 1][c], inner[r + 1][c + 1]))
    # Stitch perimeter edges
    for c in range(cols - 1):
        bm.faces.new((inner[0][c], inner[0][c + 1], outer[0][c + 1], outer[0][c]))
        bm.faces.new((outer[-1][c], outer[-1][c + 1], inner[-1][c + 1], inner[-1][c]))
    for r in range(rows - 1):
        bm.faces.new((outer[r][0], outer[r + 1][0], inner[r + 1][0], inner[r][0]))
        bm.faces.new((inner[r][-1], inner[r + 1][-1], outer[r + 1][-1], outer[r][-1]))
    return link_bm(name, bm, mat, smooth=smooth)


def scene_stats():
    tris = 0
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in bpy.context.collection.objects:
        if obj.type != 'MESH':
            continue
        eo = obj.evaluated_get(deps)
        mesh = eo.to_mesh()
        mesh.calc_loop_triangles()
        tris += len(mesh.loop_triangles)
        for v in mesh.vertices:
            wp = eo.matrix_world @ v.co
            min_v.x = min(min_v.x, wp.x)
            min_v.y = min(min_v.y, wp.y)
            min_v.z = min(min_v.z, wp.z)
            max_v.x = max(max_v.x, wp.x)
            max_v.y = max(max_v.y, wp.y)
            max_v.z = max(max_v.z, wp.z)
        eo.to_mesh_clear()
    return tris, min_v, max_v


def export_glb(filename: str):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    tris, min_v, max_v = scene_stats()
    # Blender (x, y, z) -> Godot (x, z, -y)
    size_godot = (max_v.x - min_v.x, max_v.z - min_v.z, max_v.y - min_v.y)
    budget = BUDGETS.get(filename, 9999)
    status = "OK" if tris <= budget else "OVER_BUDGET"
    print(f"[EXPORT] {filename:24s} tris={tris:4d}/{budget:4d} ({status}) "
          f"godot_size=({size_godot[0]:.2f}, {size_godot[1]:.2f}, {size_godot[2]:.2f}) "
          f"min_y={min_v.z:.3f}")
    if tris > budget:
        raise RuntimeError(f"{filename} exceeded triangle budget: {tris} > {budget}")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_texcoords=False,
        export_normals=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )


def build_toya():
    clear_scene()
    m_indigo = make_mat("Toya_Indigo", "#2E3356", 0.78)
    m_charcoal = make_mat("Toya_Charcoal", "#1A1D28", 0.85)
    m_metal = make_mat("Toya_Gunmetal", "#5D6475", 0.42, metallic=0.55)
    m_silver = make_mat("Toya_Silver", "#B4BCC8", 0.35, metallic=0.45)
    m_wrap = make_mat("Toya_Wrap", "#7E828C", 0.88)
    m_hair = make_mat("Toya_Hair", "#232732", 0.72)
    m_streak = make_mat("Toya_Streak", "#D6DBE0", 0.55)
    m_skin = make_mat("Toya_Skin", "#D8A888", 0.76)
    m_eye = make_mat("Toya_EyeGlow", "#FFE49E", 0.2, emit_hex="#FFAE42", emit_strength=1.5)

    # Legs, boots, cuffs, shin wraps (Toya grounded at z = 0.0, facing +Y -> Godot -Z)
    for sx in (-1.0, 1.0):
        lx = sx * 0.125
        # Boot foot + ankle
        make_box(f"BootFoot_{sx}", (0.11, 0.24, 0.08), (lx, 0.04, 0.04), mat=m_charcoal, taper_top=(0.88, 0.86), bevel=0.012)
        make_cyl(f"BootShaft_{sx}", 0.056, 0.064, 0.20, 8, (lx, 0.0, 0.16), mat=m_charcoal, smooth=True)
        make_cyl(f"BootCuff_{sx}", 0.072, 0.070, 0.055, 8, (lx, 0.0, 0.27), mat=m_metal, smooth=False)
        # Shin bandage wraps
        make_cyl(f"ShinWrap_{sx}", 0.062, 0.068, 0.16, 8, (lx, 0.0, 0.37), mat=m_wrap, smooth=True)
        # Trousers upper leg
        make_cyl(f"Thigh_{sx}", 0.074, 0.095, 0.44, 8, (lx, 0.0, 0.66), mat=m_charcoal, smooth=True)

    # Inner charcoal tunic torso + neck
    torso_rings = [
        ellipse_ring(0.84, 0.17, 0.115, 10),
        ellipse_ring(1.00, 0.155, 0.105, 10),
        ellipse_ring(1.22, 0.205, 0.125, 10, front_bias=1.08),
        ellipse_ring(1.37, 0.215, 0.118, 10),
        ellipse_ring(1.42, 0.085, 0.075, 10),
    ]
    make_loft("Torso", torso_rings, mat=m_charcoal, smooth=True)
    make_cyl("Neck", 0.058, 0.052, 0.10, 8, (0.0, 0.005, 1.46), mat=m_skin, smooth=True)

    # Belted waist sash + silver buckle clasp
    make_loft("ObiSash", [
        ellipse_ring(0.89, 0.175, 0.122, 10),
        ellipse_ring(1.00, 0.168, 0.116, 10),
    ], mat=m_charcoal, smooth=False)
    make_box("BeltClasp", (0.095, 0.035, 0.065), (0.0, 0.126, 0.95), mat=m_silver, bevel=0.006)
    make_box("BeltTrim", (0.34, 0.235, 0.022), (0.0, 0.0, 0.95), mat=m_metal)

    # High flared stand collar (slate indigo + gunmetal rim)
    collar_layers = []
    for z, r_scale in ((1.38, 1.0), (1.49, 1.24), (1.55, 1.38)):
        row = []
        for i in range(7):
            # Open in front (+Y = +90 deg), wrap around back (-Y)
            a = math.radians(122.0 + (i / 6.0) * 296.0)
            row.append((math.cos(a) * 0.105 * r_scale, math.sin(a) * 0.095 * r_scale, z))
        collar_layers.append(row)
    make_curved_panel("StandCollar", collar_layers, mat=m_indigo, thickness=0.022, smooth=False)

    # Open knee-length split-tail haori coat (left/right side flaps + back twin tails)
    def coat_flap(name, a_start_deg, a_end_deg, z_bot=0.38, flare=1.68):
        layers = []
        for frac in (0.0, 0.45, 1.0):
            z = 1.36 - frac * (1.36 - z_bot)
            if frac < 0.45:
                rx = 0.215 - frac * 0.08
                ry = 0.135 - frac * 0.02
            else:
                t = (frac - 0.45) / 0.55
                rx = 0.178 * (1.0 + t * (flare - 1.0))
                ry = 0.126 * (1.0 + t * (flare - 0.88))
            row = []
            for i in range(4):
                a = math.radians(a_start_deg + (i / 3.0) * (a_end_deg - a_start_deg))
                row.append((math.cos(a) * rx, math.sin(a) * ry, z))
            layers.append(row)
        make_curved_panel(name, layers, mat=m_indigo, thickness=0.026, smooth=False)

    coat_flap("CoatRightFront", -15.0, 56.0, z_bot=0.40, flare=1.55)
    coat_flap("CoatLeftFront", 124.0, 195.0, z_bot=0.40, flare=1.55)
    coat_flap("CoatBackRight", -84.0, -18.0, z_bot=0.34, flare=1.75)
    coat_flap("CoatBackLeft", 198.0, 264.0, z_bot=0.34, flare=1.75)

    # Silver moon hem trim blocks on back tails
    for sx in (-1.0, 1.0):
        make_box(f"CoatTrim_{sx}", (0.14, 0.024, 0.04), (sx * 0.14, -0.215, 0.39), (14.0, 0.0, sx * 18.0), mat=m_silver)

    # Asymmetric shoulder capelet: pinned on Toya's right (+X), sweeping down over left (-X) torso/back
    cape_layers = []
    for r_i, (frac, z_r, z_l, rad) in enumerate((
        (0.0, 1.41, 1.38, 0.235),
        (0.5, 1.18, 0.96, 0.305),
        (1.0, 0.98, 0.68, 0.355),
    )):
        row = []
        for c_i in range(7):
            u = c_i / 6.0  # 0 = right (+X), 1 = sweeping over back to left-front (-X, +Y)
            a = math.radians(28.0 - u * 230.0)
            z = z_r + (z_l - z_r) * (u ** 0.85)
            row.append((math.cos(a) * rad, math.sin(a) * rad * 0.72 - 0.03 * frac, z))
        cape_layers.append(row)
    make_curved_panel("MoonCapelet", cape_layers, mat=m_indigo, thickness=0.025, smooth=True)

    # Moon-phase silver accents along capelet lower hem (crescent, half, full dots)
    for idx, (ang_deg, sx_sz) in enumerate(((-95.0, 0.042), (-132.0, 0.056), (-168.0, 0.042))):
        a = math.radians(ang_deg)
        make_box(f"MoonPhase_{idx}", (sx_sz, 0.026, 0.055),
                 (math.cos(a) * 0.355, math.sin(a) * 0.255 - 0.03, 0.79 - idx * 0.035),
                 (0.0, 0.0, ang_deg + 90.0), mat=m_silver)

    # 3-plate gunmetal pauldron on Toya's right shoulder (+X)
    for p_i in range(3):
        make_box(
            f"Pauldron_{p_i}",
            (0.145 - p_i * 0.015, 0.165 - p_i * 0.012, 0.038),
            (0.245 + p_i * 0.026, -0.005, 1.39 - p_i * 0.055),
            (0.0, 26.0 + p_i * 12.0, 0.0),
            mat=m_metal, bevel=0.006,
        )
    make_cyl("CapePin", 0.024, 0.024, 0.022, 6, (0.185, 0.085, 1.37), (75.0, 0.0, -25.0), mat=m_silver)

    # Arms: right (+X) poised forward for Tsukikage with bracer; left (-X) relaxed near hip lantern
    # Right arm
    make_cyl("ArmUpper_R", 0.055, 0.068, 0.29, 7, (0.275, 0.03, 1.21), (18.0, -14.0, 0.0), mat=m_indigo, smooth=True)
    make_cyl("ArmLower_R", 0.044, 0.052, 0.25, 7, (0.315, 0.125, 0.98), (42.0, -6.0, 0.0), mat=m_wrap, smooth=True)
    make_box("Bracer_R", (0.095, 0.105, 0.15), (0.322, 0.125, 0.99), (42.0, -6.0, 0.0), mat=m_metal, bevel=0.008)
    make_sphere("Hand_R", (0.042, 0.048, 0.045), (0.335, 0.195, 0.87), segs=6, rings=5, mat=m_skin)
    # Left arm
    make_cyl("ArmUpper_L", 0.055, 0.068, 0.29, 7, (-0.265, -0.01, 1.21), (-8.0, 14.0, 0.0), mat=m_indigo, smooth=True)
    make_cyl("ArmLower_L", 0.044, 0.052, 0.25, 7, (-0.30, 0.04, 0.96), (20.0, 8.0, 0.0), mat=m_wrap, smooth=True)
    make_sphere("Hand_L", (0.042, 0.048, 0.045), (-0.305, 0.09, 0.83), segs=6, rings=5, mat=m_skin)

    # Katana scabbard slung diagonally at left hip (-X)
    make_box("Scabbard", (0.032, 0.86, 0.052), (-0.26, -0.14, 0.78), (-24.0, 0.0, 10.0), mat=m_charcoal, bevel=0.005)
    make_box("ScabbardMouth", (0.042, 0.07, 0.062), (-0.20, 0.21, 0.94), (-24.0, 0.0, 10.0), mat=m_metal)
    make_box("ScabbardTip", (0.036, 0.06, 0.054), (-0.32, -0.49, 0.62), (-24.0, 0.0, 10.0), mat=m_metal)

    # Head (~1:6.5 anime proportions, top around z = 1.79 m)
    head_rings = [
        ellipse_ring(1.485, 0.046, 0.054, 10, cy=0.018),
        ellipse_ring(1.545, 0.098, 0.105, 10, cy=0.012, front_bias=1.08),
        ellipse_ring(1.625, 0.114, 0.118, 10, cy=0.002),
        ellipse_ring(1.705, 0.106, 0.112, 10, cy=-0.005),
        ellipse_ring(1.755, 0.056, 0.062, 10, cy=-0.008),
    ]
    make_loft("Head", head_rings, mat=m_skin, smooth=True)

    # Subtle glowing anime eye accents facing +Y (Godot -Z)
    for sx in (-1.0, 1.0):
        make_box(f"Eye_{sx}", (0.032, 0.014, 0.016), (sx * 0.044, 0.114, 1.605), (0.0, 0.0, -sx * 8.0), mat=m_eye)

    # Tousled spiky dark hair cap + crown spikes + iconic silver streak on Toya's RIGHT (+X)
    make_sphere("HairCap", (0.128, 0.132, 0.118), (0.0, -0.018, 1.675), segs=10, rings=6, mat=m_hair, smooth=False)
    spikes = [
        ("HairBackC", (0.0, -0.14, 1.61), (-46.0, 0.0, 0.0), 0.062, 0.19, m_hair),
        ("HairBackL", (-0.085, -0.125, 1.62), (-40.0, 18.0, 14.0), 0.052, 0.17, m_hair),
        ("HairBackR", (0.085, -0.125, 1.62), (-40.0, -18.0, -14.0), 0.052, 0.17, m_hair),
        ("HairCrown1", (-0.03, -0.04, 1.77), (-18.0, 16.0, 0.0), 0.052, 0.14, m_hair),
        ("HairCrown2", (0.045, -0.02, 1.76), (-12.0, -24.0, 0.0), 0.048, 0.13, m_hair),
        ("HairSideL", (-0.118, 0.02, 1.59), (26.0, 22.0, -12.0), 0.042, 0.16, m_hair),
        ("HairBangL", (-0.055, 0.11, 1.645), (52.0, 14.0, 0.0), 0.040, 0.13, m_hair),
        ("HairBangC", (0.005, 0.118, 1.655), (58.0, -6.0, 0.0), 0.036, 0.115, m_hair),
        # Silver streak on Toya's RIGHT temple/bangs (+X)
        ("HairStreakMain", (0.078, 0.105, 1.635), (48.0, -20.0, -14.0), 0.044, 0.165, m_streak),
        ("HairStreakSide", (0.116, 0.042, 1.60), (26.0, -24.0, 10.0), 0.038, 0.145, m_streak),
    ]
    for s_name, loc, rot, rad, length, mat in spikes:
        make_cyl(s_name, rad, 0.006, length, 5, loc, rot, mat=mat, smooth=False)

    export_glb("toya.glb")


def build_tsukikage():
    """Curved katana along +Y (Godot -Z), clean rectangular steel collar (NO disc guard)."""
    clear_scene()
    m_spine = make_mat("Blade_Spine", "#2C323B", 0.34, metallic=0.72)
    m_edge = make_mat("Blade_Edge", "#A8E4FF", 0.18, metallic=0.25, emit_hex="#EAF9FF", emit_strength=1.45)
    m_collar = make_mat("Blade_Collar", "#949DAE", 0.30, metallic=0.78)
    m_guard = make_mat("Blade_Guard", "#6C7484", 0.35, metallic=0.75)
    m_wrap = make_mat("Blade_Wrap", "#2D3559", 0.80)
    m_hilt = make_mat("Blade_HiltBase", "#1B1F2A", 0.85)
    m_charm = make_mat("Blade_Charm", "#B4BCC8", 0.32, metallic=0.65)

    # Hilt extends backward along -Y (Godot +Z): y from -0.27 to 0.0
    make_box("HiltCore", (0.024, 0.25, 0.036), (0.0, -0.14, 0.0), mat=m_hilt, bevel=0.004)
    for i in range(6):
        hy = -0.045 - i * 0.038
        make_box(f"Wrap_{i}", (0.029, 0.022, 0.041), (0.0, hy, 0.0), (14.0 if i % 2 == 0 else -14.0, 0.0, 0.0), mat=m_wrap)
    make_box("Pommel", (0.030, 0.036, 0.044), (0.0, -0.275, 0.0), mat=m_guard, bevel=0.006)
    # Small dangling crescent charm beneath pommel
    make_box("CharmRing", (0.010, 0.018, 0.024), (0.0, -0.298, -0.024), (25.0, 0.0, 0.0), mat=m_charm)
    make_box("CharmHornA", (0.008, 0.030, 0.014), (0.0, -0.312, -0.046), (40.0, 0.0, 0.0), mat=m_charm)
    make_box("CharmHornB", (0.008, 0.030, 0.014), (0.0, -0.300, -0.056), (-35.0, 0.0, 0.0), mat=m_charm)

    # Clean rectangular faceted blade collar (habaki) - NO round disc guard!
    make_box("HabakiCollar", (0.034, 0.072, 0.056), (0.0, 0.032, 0.0), mat=m_collar, taper_top=(0.86, 0.94), bevel=0.004)
    # Slim angular forward-facing crescent cheek accent integrated cleanly into collar
    for sz in (-1.0, 1.0):
        make_box(f"CrescentAccent_{sz}", (0.022, 0.058, 0.020), (0.0, 0.015, sz * 0.042), (sz * -24.0, 0.0, 0.0), mat=m_guard)

    # Gently curved single-edged katana blade: y from 0.055 to 0.90 (midpoint ~0.42 -> Godot z = -0.42)
    segs = 10
    spine_bm = bmesh.new()
    edge_bm = bmesh.new()
    s_rings = []
    e_rings = []
    for i in range(segs + 1):
        u = i / segs
        y = 0.055 + u * 0.845
        curve_z = (u * u) * 0.058  # upward sori curve
        width_z = 0.046 * (1.0 - 0.36 * u)
        half_x = 0.011 * (1.0 - 0.45 * u)
        if i == segs:
            # Crisp kissaki tip
            tip = Vector((0.0, y + 0.035, curve_z + width_z * 0.42))
            s_rings.append([spine_bm.verts.new(tip)] * 4)
            e_rings.append([edge_bm.verts.new(tip)] * 3)
        else:
            z_top = curve_z + width_z * 0.55
            z_mid = curve_z + width_z * 0.02
            z_bot = curve_z - width_z * 0.48
            s_rings.append([
                spine_bm.verts.new(Vector((-half_x * 0.85, y, z_top))),
                spine_bm.verts.new(Vector((half_x * 0.85, y, z_top))),
                spine_bm.verts.new(Vector((half_x, y, z_mid))),
                spine_bm.verts.new(Vector((-half_x, y, z_mid))),
            ])
            e_rings.append([
                edge_bm.verts.new(Vector((-half_x, y, z_mid))),
                edge_bm.verts.new(Vector((half_x, y, z_mid))),
                edge_bm.verts.new(Vector((0.0, y, z_bot))),
            ])
    for i in range(segs):
        a, b = s_rings[i], s_rings[i + 1]
        if i == segs - 1:
            t = b[0]
            for j in range(4):
                jn = (j + 1) % 4
                spine_bm.faces.new((a[j], a[jn], t))
        else:
            for j in range(4):
                jn = (j + 1) % 4
                spine_bm.faces.new((a[j], a[jn], b[jn], b[j]))
        ea, eb = e_rings[i], e_rings[i + 1]
        if i == segs - 1:
            et = eb[0]
            for j in range(3):
                jn = (j + 1) % 3
                edge_bm.faces.new((ea[j], ea[jn], et))
        else:
            for j in range(3):
                jn = (j + 1) % 3
                edge_bm.faces.new((ea[j], ea[jn], eb[jn], eb[j]))
    spine_bm.faces.new(list(reversed(s_rings[0])))
    edge_bm.faces.new(list(reversed(e_rings[0])))
    link_bm("BladeSpine", spine_bm, m_spine, smooth=False)
    link_bm("BladeEdge", edge_bm, m_edge, smooth=False)

    export_glb("tsukikage.glb")


def build_shrine_lantern():
    clear_scene()
    m_iron = make_mat("Lantern_Iron", "#1A1D28", 0.55, metallic=0.6)
    m_trim = make_mat("Lantern_Trim", "#5D6475", 0.45, metallic=0.55)
    m_glow = make_mat("Lantern_Glow", "#FFE49E", 0.25, emit_hex="#FFAE42", emit_strength=2.2)

    make_box("BaseCap", (0.16, 0.16, 0.032), (0, 0, -0.105), mat=m_iron, bevel=0.004)
    make_box("TopCap", (0.19, 0.19, 0.038), (0, 0, 0.105), mat=m_iron, taper_top=(0.62, 0.62), bevel=0.004)
    make_cyl("BailFinial", 0.036, 0.018, 0.04, 6, (0, 0, 0.142), mat=m_trim)
    make_box("AmberCore", (0.118, 0.118, 0.175), (0, 0, 0.0), mat=m_glow)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            make_box(f"Rib_{sx}_{sy}", (0.018, 0.018, 0.19), (sx * 0.068, sy * 0.068, 0.0), mat=m_trim)

    export_glb("shrine_lantern.glb")


def build_husk():
    """Hunched ink-black Blight with ember chest crack, Oni mask head & left shoulder mask."""
    clear_scene()
    m_void = make_mat("Husk_Void", "#0C0D12", 0.92)
    m_smoke = make_mat("Husk_Smoke", "#181B26", 0.88)
    m_mask = make_mat("Husk_Mask", "#8E8A7E", 0.72)
    m_sh_mask = make_mat("Husk_ShoulderMask", "#6E727C", 0.76)
    m_claw = make_mat("Husk_Claw", "#3A3D4A", 0.58)
    m_ember = make_mat("Husk_Ember", "#FF7A26", 0.25, emit_hex="#FF7A26", emit_strength=2.1)

    # Tapered smoky legs grounded at z = 0.0
    for sx in (-1.0, 1.0):
        make_cyl(f"LegLower_{sx}", 0.065, 0.10, 0.52, 7, (sx * 0.19, -0.06, 0.26), (-10.0, sx * 5.0, 0.0), mat=m_void)
        make_cyl(f"LegUpper_{sx}", 0.10, 0.14, 0.42, 7, (sx * 0.18, -0.02, 0.68), (14.0, 0.0, 0.0), mat=m_void)

    # Hunched ragged torso loft
    torso_rings = [
        ellipse_ring(0.76, 0.24, 0.18, 8, cy=-0.04),
        ellipse_ring(1.06, 0.34, 0.25, 8, cy=0.04),
        ellipse_ring(1.38, 0.44, 0.31, 8, cy=0.14),
        ellipse_ring(1.56, 0.31, 0.22, 8, cy=0.16),
    ]
    make_loft("HuskTorso", torso_rings, mat=m_void, smooth=False)

    # Glowing ember chest crack facing +Y (Godot -Z)
    make_box("EmberCrackA", (0.065, 0.05, 0.28), (0.02, 0.33, 1.18), (-18.0, 0.0, 10.0), mat=m_ember)
    make_box("EmberCrackB", (0.14, 0.04, 0.045), (-0.01, 0.32, 1.24), (-14.0, 0.0, -24.0), mat=m_ember)

    # Tattered jagged smoke tendrils / back mantle
    for idx, (tx, ty, tz, rx, ry, h) in enumerate((
        (0.0, -0.26, 0.92, -16.0, 0.0, 0.62),
        (-0.26, -0.20, 0.98, -12.0, 18.0, 0.56),
        (0.26, -0.20, 0.98, -12.0, -18.0, 0.56),
        (-0.14, -0.18, 1.56, -34.0, 14.0, 0.42),
        (0.14, -0.18, 1.56, -34.0, -14.0, 0.42),
    )):
        make_cyl(f"Tendril_{idx}", 0.018, 0.11, h, 5, (tx, ty, tz), (rx, ry, 0.0), mat=m_smoke)

    # Long reaching 4-clawed arms
    for sx in (-1.0, 1.0):
        make_cyl(f"ArmUp_{sx}", 0.085, 0.12, 0.52, 6, (sx * 0.44, 0.22, 1.24), (38.0, -sx * 16.0, 0.0), mat=m_void)
        make_cyl(f"ArmLo_{sx}", 0.068, 0.085, 0.54, 6, (sx * 0.42, 0.56, 0.96), (72.0, -sx * 6.0, 0.0), mat=m_smoke)
        for ci in range(4):
            off = (ci - 1.5) * 0.036
            make_cyl(f"Claw_{sx}_{ci}", 0.016, 0.003, 0.19, 4,
                     (sx * 0.40 + off, 0.86, 0.84 - abs(off) * 0.3), (84.0, 0.0, -off * 120.0), mat=m_claw)

    # Primary horned cracked Oni mask facing +Y (Godot -Z)
    make_box("OniMask", (0.31, 0.14, 0.39), (0.0, 0.34, 1.48), (-10.0, 0.0, 0.0), mat=m_mask, taper_top=(0.82, 0.9), bevel=0.018)
    for sx in (-1.0, 1.0):
        make_cyl(f"Horn_{sx}", 0.042, 0.008, 0.24, 5, (sx * 0.11, 0.33, 1.72), (-18.0, -sx * 24.0, 0.0), mat=m_mask)
        make_box(f"EyeSlit_{sx}", (0.072, 0.03, 0.032), (sx * 0.075, 0.405, 1.50), (-10.0, 0.0, -sx * 18.0), mat=m_ember)

    # Secondary pale horned mask embedded on left shoulder (-X)
    make_box("ShoulderMask", (0.21, 0.11, 0.25), (-0.42, 0.16, 1.50), (-8.0, 28.0, 26.0), mat=m_sh_mask, taper_top=(0.84, 0.9), bevel=0.014)
    make_cyl("ShoulderHorn", 0.025, 0.005, 0.14, 4, (-0.48, 0.14, 1.66), (-14.0, 32.0, 0.0), mat=m_sh_mask)

    export_glb("husk.glb")


def build_wailer():
    """Tall hovering hooded spectral shroud with split crying mask and pale cyan tear."""
    clear_scene()
    m_shroud = make_mat("Wailer_Shroud", "#0E101E", 0.90)
    m_trim = make_mat("Wailer_Edge", "#242842", 0.82)
    m_mask = make_mat("Wailer_Mask", "#A5A193", 0.70)
    m_tear = make_mat("Wailer_Cyan", "#8CF5FF", 0.18, emit_hex="#8CF5FF", emit_strength=2.3)

    # Tapered billowing shroud from wispy bottom tail near z = 0.06 up to shoulders
    rings = [
        ellipse_ring(0.06, 0.08, 0.07, 8, cy=-0.10),
        ellipse_ring(0.48, 0.22, 0.19, 8, cy=-0.04),
        ellipse_ring(0.98, 0.31, 0.24, 8, cy=0.0),
        ellipse_ring(1.48, 0.34, 0.26, 8, cy=0.02),
        ellipse_ring(1.74, 0.26, 0.22, 8, cy=0.02),
    ]
    make_loft("WailerBody", rings, mat=m_shroud, smooth=True)

    # Grounding anchor wisps touching z = 0.0
    for sx in (-1.0, 0.0, 1.0):
        make_cyl(f"TailWisp_{sx}", 0.012, 0.065, 0.52, 5, (sx * 0.11, -0.09 - abs(sx) * 0.05, 0.26), (12.0, -sx * 10.0, 0.0), mat=m_trim)

    # High pointed hood framing mask
    hood_rings = [
        ellipse_ring(1.68, 0.27, 0.25, 8, cy=0.02),
        ellipse_ring(1.94, 0.23, 0.24, 8, cy=-0.03),
        ellipse_ring(2.12, 0.05, 0.06, 8, cy=-0.14),
    ]
    make_loft("WailerHood", hood_rings, mat=m_shroud, smooth=False)

    # Elongated split crying mask facing +Y (Godot -Z) with glowing pale-cyan fissure
    for sx in (-1.0, 1.0):
        make_box(f"MaskHalf_{sx}", (0.11, 0.09, 0.44), (sx * 0.072, 0.23, 1.72), (0.0, 0.0, sx * -8.0),
                 mat=m_mask, taper_top=(0.82, 0.9), bevel=0.014)
    make_box("CyanSplit", (0.036, 0.075, 0.40), (0.0, 0.235, 1.72), mat=m_tear)
    for sx in (-1.0, 1.0):
        make_box(f"EyeHollow_{sx}", (0.044, 0.025, 0.08), (sx * 0.072, 0.274, 1.78), mat=m_tear)

    # Spectral drifting ribbon sleeves
    for sx in (-1.0, 1.0):
        make_box(f"Sleeve_{sx}", (0.10, 0.46, 0.28), (sx * 0.36, 0.18, 1.38), (-28.0, sx * 20.0, sx * -14.0),
                 mat=m_trim, taper_top=(0.55, 0.72))
        make_cyl(f"Ribbon_{sx}", 0.014, 0.07, 0.56, 4, (sx * 0.44, 0.28, 1.06), (12.0, -sx * 16.0, 0.0), mat=m_shroud)

    export_glb("wailer.glb")


def build_prop_stone_lantern():
    """Japanese toro lantern matching 0.88 x 2.00 x 0.88 m collider."""
    clear_scene()
    m_stone = make_mat("Stone_Dark", "#3A3D4A", 0.92)
    m_stone_hi = make_mat("Stone_Hi", "#525666", 0.88)
    m_glow = make_mat("Toro_Glow", "#FFE49E", 0.2, emit_hex="#FFAE42", emit_strength=2.0)

    # Stepped hexagonal/square base (kiso)
    make_box("BaseLower", (0.80, 0.80, 0.22), (0, 0, 0.11), mat=m_stone, taper_top=(0.88, 0.88), bevel=0.018)
    make_box("BaseUpper", (0.60, 0.60, 0.18), (0, 0, 0.31), mat=m_stone_hi, taper_top=(0.76, 0.76), bevel=0.014)
    # Pillar (sao)
    make_cyl("Pillar", 0.18, 0.155, 0.72, 6, (0, 0, 0.76), mat=m_stone)
    make_cyl("RingMid", 0.195, 0.195, 0.08, 6, (0, 0, 0.76), mat=m_stone_hi)
    # Platform (chudai)
    make_box("Platform", (0.42, 0.42, 0.18), (0, 0, 1.21), mat=m_stone_hi, taper_top=(1.42, 1.42), bevel=0.012)
    # Firebox (hibukuro): amber core + 4 stone corner posts
    make_box("FireCore", (0.34, 0.34, 0.34), (0, 0, 1.47), mat=m_glow)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            make_box(f"Post_{sx}_{sy}", (0.085, 0.085, 0.37), (sx * 0.21, sy * 0.21, 1.48), mat=m_stone)
    # Curved pagoda roof cap (kasa) + finial (hoju)
    make_box("RoofLower", (0.90, 0.90, 0.14), (0, 0, 1.72), mat=m_stone, taper_top=(0.72, 0.72), bevel=0.014)
    make_box("RoofUpper", (0.62, 0.62, 0.15), (0, 0, 1.85), mat=m_stone_hi, taper_top=(0.24, 0.24))
    make_cyl("Finial", 0.085, 0.012, 0.13, 6, (0, 0, 1.98), mat=m_stone_hi)

    export_glb("prop_stone_lantern.glb")


def build_prop_fence():
    """Weathered Japanese village timber fence matching 2.50 x 1.15 x 0.30 m collider."""
    clear_scene()
    m_dark = make_mat("Wood_Dark", "#2B2016", 0.90)
    m_mid = make_mat("Wood_Mid", "#4A3A28", 0.86)
    m_rope = make_mat("Wood_Cord", "#7E745E", 0.92)

    for px in (-1.12, 0.0, 1.12):
        make_box(f"Post_{px}", (0.17, 0.19, 1.14), (px, 0.0, 0.57), mat=m_dark, bevel=0.01)
        make_box(f"PostCap_{px}", (0.21, 0.24, 0.05), (px, 0.0, 1.15), mat=m_mid, taper_top=(0.78, 0.78))
    for rz in (0.34, 0.86):
        make_box(f"Rail_{rz}", (2.46, 0.09, 0.11), (0.0, 0.0, rz), mat=m_mid)
    # 8 slightly varied upright timber slats
    offsets = [-0.90, -0.68, -0.45, -0.23, 0.23, 0.45, 0.68, 0.90]
    heights = [1.02, 1.08, 0.99, 1.06, 1.04, 0.97, 1.07, 1.01]
    for i, (sx, sh) in enumerate(zip(offsets, heights)):
        mat = m_mid if i % 2 == 0 else m_dark
        make_box(f"Slat_{i}", (0.14, 0.045, sh), (sx, 0.06 if i % 2 == 0 else -0.055, sh * 0.5 + 0.04),
                 (0.0, (i % 3 - 1) * 1.4, 0.0), mat=mat)
    for px in (-1.12, 0.0, 1.12):
        for rz in (0.34, 0.86):
            make_box(f"Tie_{px}_{rz}", (0.20, 0.22, 0.045), (px, 0.0, rz), mat=m_rope)

    export_glb("prop_fence.glb")


def build_prop_paper_door():
    """Shoji sliding door frame matching 1.75 x 2.40 x 0.22 m collider."""
    clear_scene()
    m_frame = make_mat("Shoji_Frame", "#2B2016", 0.88)
    m_kick = make_mat("Shoji_Kick", "#4A3A28", 0.86)
    m_paper = make_mat("Shoji_Paper", "#D6CEBC", 0.78, emit_hex="#D6CEBC", emit_strength=0.14)

    # Outer timber stiles and rails
    make_box("StileL", (0.13, 0.14, 2.40), (-0.81, 0.0, 1.20), mat=m_frame)
    make_box("StileR", (0.13, 0.14, 2.40), (0.81, 0.0, 1.20), mat=m_frame)
    make_box("TopRail", (1.75, 0.15, 0.13), (0.0, 0.0, 2.335), mat=m_frame)
    make_box("BotRail", (1.75, 0.15, 0.13), (0.0, 0.0, 0.065), mat=m_frame)
    # Lower kickboard (koshi-ita)
    make_box("KickPanel", (1.50, 0.075, 0.58), (0.0, 0.0, 0.42), mat=m_kick)
    make_box("MidRail", (1.56, 0.11, 0.09), (0.0, 0.0, 0.74), mat=m_frame)
    # Translucent-feeling warm parchment sheet
    make_box("WashiSheet", (1.49, 0.032, 1.50), (0.0, 0.0, 1.53), mat=m_paper)
    # Crisp kumiko lattice bars (3 vertical, 3 horizontal)
    for vx in (-0.37, 0.0, 0.37):
        make_box(f"KumikoV_{vx}", (0.036, 0.068, 1.52), (vx, 0.0, 1.53), mat=m_frame)
    for hz in (1.11, 1.49, 1.88):
        make_box(f"KumikoH_{hz}", (1.50, 0.068, 0.036), (0.0, 0.0, hz), mat=m_frame)

    export_glb("prop_paper_door.glb")


def build_prop_torii():
    """Weathered shrine torii gate (~7.4 m wide, 5.8 m tall, 5.0 m clear center passage)."""
    clear_scene()
    m_verm = make_mat("Torii_Vermilion", "#8F241E", 0.78)
    m_dark = make_mat("Torii_Cap", "#1A1D28", 0.82)
    m_stone = make_mat("Torii_Stone", "#3A3D4A", 0.92)
    m_wood = make_mat("Torii_Wood", "#2B2016", 0.88)
    m_gold = make_mat("Torii_Gold", "#D4BD5A", 0.38, metallic=0.4, emit_hex="#D4BD5A", emit_strength=0.35)

    for sx in (-1.0, 1.0):
        px = sx * 2.65
        # Stone plinths (kamebara) grounded at z = 0.0
        make_cyl(f"Plinth_{sx}", 0.44, 0.35, 0.78, 10, (px, 0.0, 0.39), mat=m_stone)
        make_cyl(f"Collar_{sx}", 0.37, 0.34, 0.14, 10, (px, 0.0, 0.84), mat=m_wood)
        # Main vermilion pillar (hashira), subtle inward lean
        make_cyl(f"Pillar_{sx}", 0.29, 0.25, 4.30, 10, (px - sx * 0.06, 0.0, 3.00), (0.0, -sx * 1.6, 0.0), mat=m_verm, smooth=True)
        # Pillar neck ring (daiwa)
        make_cyl(f"Daiwa_{sx}", 0.31, 0.31, 0.16, 10, (px - sx * 0.12, 0.0, 5.02), mat=m_dark)
        # Lower tie wedges (kusabi)
        make_box(f"Wedge_{sx}", (0.76, 0.28, 0.24), (px - sx * 0.08, 0.0, 4.18), mat=m_dark)

    # Lower horizontal tie beam (nuki)
    make_box("NukiBeam", (6.90, 0.20, 0.34), (0.0, 0.0, 4.18), mat=m_verm)
    # Upper double lintel: central straight section + upturned curved wings (kasagi & shimaki)
    make_box("ShimakiCenter", (5.50, 0.44, 0.28), (0.0, 0.0, 5.18), mat=m_verm)
    make_box("KasagiCenter", (5.64, 0.62, 0.24), (0.0, 0.0, 5.42), mat=m_dark, taper_top=(1.04, 1.08))
    for sx in (-1.0, 1.0):
        make_box(f"ShimakiWing_{sx}", (1.35, 0.44, 0.26), (sx * 3.18, 0.0, 5.34), (0.0, -sx * 16.0, 0.0), mat=m_verm)
        make_box(f"KasagiWing_{sx}", (1.50, 0.64, 0.24), (sx * 3.30, 0.0, 5.60), (0.0, -sx * 18.0, 0.0), mat=m_dark, taper_top=(1.04, 1.08))

    # Central plaque strut (gakuzuka) with gold shrine crest
    make_box("GakuzukaFrame", (0.64, 0.26, 0.88), (0.0, 0.0, 4.70), mat=m_dark, bevel=0.015)
    make_box("GakuzukaCrest", (0.28, 0.30, 0.42), (0.0, 0.0, 4.70), mat=m_gold)

    # Two small hanging paper shide / talisman banners along nuki beam
    for sx in (-1.0, 1.0):
        make_box(f"Banner_{sx}", (0.14, 0.04, 0.48), (sx * 1.35, 0.0, 3.80), (0.0, sx * 4.0, 0.0), mat=m_gold)

    export_glb("prop_torii.glb")


def main():
    builders = [
        build_toya,
        build_tsukikage,
        build_shrine_lantern,
        build_husk,
        build_wailer,
        build_prop_stone_lantern,
        build_prop_fence,
        build_prop_paper_door,
        build_prop_torii,
    ]
    for fn in builders:
        fn()
    print(f"[DONE] Exported {len(builders)} stylized .glb assets to {OUT_DIR}")


if __name__ == "__main__":
    main()
