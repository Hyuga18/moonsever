"""Offline headless Blender 5.3.0 generator for Moonsever's MS-30/MS-31 3D asset batch.

No Blender MCP is used. Reuses primitive helpers from tools/build_art_slice.py.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python-exit-code 1 --python tools/build_ms30_assets.py -- --out-dir /path/to/out

Convention:
    All assets use Blender +Y -> Godot -Z forward and Blender +Z -> Godot +Y up
    (export_yup=True). Note: MatronBoss._rig currently faces Godot +Z, so mount
    matron_body.glb with rotation.y = PI when wiring into scripts/boss/matron.gd.
"""

import argparse
import math
import os
import sys

sys.dont_write_bytecode = True

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(SCRIPT_DIR)
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_art_slice as bas  # noqa: E402

BUDGETS = {
    "tsukikage.glb": 600,
    "matron_body.glb": 4500,
    "matron_mask_weeping.glb": 450,
    "matron_mask_smiling.glb": 450,
    "matron_mask_child.glb": 450,
    "matron_rib.glb": 250,
    "matron_rib_left.glb": 250,
    "matron_hearth.glb": 450,
    "matron_lantern.glb": 420,
    "prop_chabudai_table.glb": 700,
    "prop_shoji_wall.glb": 850,
    "prop_torn_lantern.glb": 460,
    "prop_blackened_frame.glb": 280,
}

# Exact wooden strut tips on matron_body.glb (Blender space, +Y forward, +Z up).
# Shared with tools/render_previews.py so assembled previews never drift.
MATRON_LANTERN_MOUNTS = (
    (2.14, -0.34, 5.84),   # Upper right rafter (+X = Matron's right)
    (-2.00, -0.38, 5.72),  # Upper left rafter (-X = Matron's left)
    (2.94, 0.44, 2.94),    # Lower right elbow pole (+X)
)


def _merge_meshes(root_name: str, keep_names: tuple[str, ...] = ()):
    """Join static mesh pieces into one origin-anchored multi-material mesh."""
    to_join = [
        o for o in list(bpy.context.collection.objects)
        if o.type == "MESH" and o.name not in keep_names
    ]
    if not to_join:
        return
    # Always join into an empty carrier at world (0, 0, 0) so even a single object gets baked.
    anchor_mesh = bpy.data.meshes.new(root_name)
    anchor = bpy.data.objects.new(root_name, anchor_mesh)
    bpy.context.collection.objects.link(anchor)
    bpy.ops.object.select_all(action="DESELECT")
    anchor.select_set(True)
    for o in to_join:
        o.select_set(True)
    bpy.context.view_layer.objects.active = anchor
    bpy.ops.object.join()
    anchor.name = root_name
    anchor.data.name = root_name


def export_glb_to(out_dir: str, filename: str, keep_names: tuple[str, ...] = ()) -> dict:
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, filename)
    budget = BUDGETS[filename]
    _merge_meshes(os.path.splitext(filename)[0], keep_names=keep_names)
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


def _ortho_frame(tangent: Vector, ref_up: Vector | None = None):
    t = tangent.normalized()
    if ref_up is None or abs(t.dot(ref_up)) > 0.94:
        ref = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    else:
        ref = ref_up
    u = t.cross(ref).normalized()
    v = u.cross(t).normalized()
    return u, v


def make_tube_chain(
    name: str,
    points_radii,
    sides: int = 6,
    mat=None,
    smooth: bool = False,
    cap_start: bool = True,
    cap_end: bool = True,
    flat_scale: tuple[float, float] = (1.0, 1.0),
):
    """Build a closed multi-segment tapered loft along 3D (pos, radius) nodes."""
    if len(points_radii) < 2:
        raise ValueError(f"make_tube_chain({name}) requires >= 2 points")
    bm = bmesh.new()
    rings = []
    n_pts = len(points_radii)
    prev_v = None
    su, sv = flat_scale
    for i, (pos_t, rad) in enumerate(points_radii):
        p = Vector(pos_t)
        if i == 0:
            tang = Vector(points_radii[1][0]) - p
        elif i == n_pts - 1:
            tang = p - Vector(points_radii[i - 1][0])
        else:
            tang = Vector(points_radii[i + 1][0]) - Vector(points_radii[i - 1][0])
        if tang.length < 1e-6:
            tang = Vector((0.0, 0.0, 1.0))
        u, v = _ortho_frame(tang, prev_v)
        prev_v = v
        ring = [
            bm.verts.new(p + u * (math.cos(s / sides * math.tau) * rad * su)
                         + v * (math.sin(s / sides * math.tau) * rad * sv))
            for s in range(sides)
        ]
        rings.append(ring)
    for i in range(n_pts - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    if cap_start:
        bm.faces.new(list(reversed(rings[0])))
    if cap_end:
        bm.faces.new(rings[-1])
    return bas.link_bm(name, bm, mat, smooth=smooth)


def make_crescent_yz(
    name: str,
    center_yz: tuple[float, float],
    r_outer: float,
    max_width: float,
    half_thick_center: float,
    half_thick_tip: float,
    arc_half_deg: float = 118.0,
    segs: int = 12,
    mat=None,
    x_offset: float = 0.0,
    nicks: tuple[tuple[float, float], ...] = (),
    smooth: bool = False,
):
    """Build a crisp hollow open C-shaped crescent in the Y-Z plane (horns point +Y)."""
    if segs < 2:
        raise ValueError(f"make_crescent_yz({name}) requires segs >= 2")
    bm = bmesh.new()
    cy, cz = center_yz
    arc_half = math.radians(arc_half_deg)
    tip_start = tip_end = None
    quad_rings = []

    for i in range(segs + 1):
        u = i / segs
        a = -arc_half + u * (2.0 * arc_half)
        dy, dz = -math.cos(a), math.sin(a)
        ro = r_outer
        for nu, nd in nicks:
            if abs(u - nu) < 0.045:
                ro -= nd
        if i == 0 or i == segs:
            pt = Vector((x_offset, cy + dy * ro, cz + dz * ro))
            pair = (
                bm.verts.new(pt + Vector((-half_thick_tip, 0.0, 0.0))),
                bm.verts.new(pt + Vector((half_thick_tip, 0.0, 0.0))),
            )
            if i == 0:
                tip_start = pair
            else:
                tip_end = pair
            continue
        ri = ro - max_width * (math.sin(math.pi * u) ** 0.72)
        hx = half_thick_tip + (half_thick_center - half_thick_tip) * (math.sin(math.pi * u) ** 0.55)
        po = Vector((x_offset, cy + dy * ro, cz + dz * ro))
        pi_ = Vector((x_offset, cy + dy * ri, cz + dz * ri))
        quad_rings.append([
            bm.verts.new(po + Vector((-hx, 0.0, 0.0))),
            bm.verts.new(po + Vector((hx, 0.0, 0.0))),
            bm.verts.new(pi_ + Vector((hx * 0.85, 0.0, 0.0))),
            bm.verts.new(pi_ + Vector((-hx * 0.85, 0.0, 0.0))),
        ])

    tl, tr = tip_start
    r0 = quad_rings[0]
    bm.faces.new((tl, tr, r0[1], r0[0]))
    bm.faces.new((tr, tl, r0[3], r0[2]))
    bm.faces.new((tl, r0[0], r0[3]))
    bm.faces.new((tr, r0[2], r0[1]))
    for i in range(len(quad_rings) - 1):
        a, b = quad_rings[i], quad_rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((a[j], a[jn], b[jn], b[j]))
    rl = quad_rings[-1]
    el, er = tip_end
    bm.faces.new((rl[0], rl[1], er, el))
    bm.faces.new((rl[2], rl[3], el, er))
    bm.faces.new((rl[0], el, rl[3]))
    bm.faces.new((rl[1], rl[2], er))
    return bas.link_bm(name, bm, mat, smooth=smooth)


def _mask_half_width(z: float, width: float, height: float, chin_taper: float, brow_taper: float) -> float:
    v = max(0.0, min(1.0, z / height + 0.5))
    zn = (v - 0.5) * 2.0
    oval_w = math.sqrt(max(0.04, 1.0 - (zn * zn) * 0.94))
    taper = chin_taper + (1.0 - chin_taper) * min(1.0, v * 1.85)
    if v > 0.62:
        taper *= 1.0 - (1.0 - brow_taper) * ((v - 0.62) / 0.38)
    return width * 0.5 * oval_w * taper


def _mask_surface_y(
    x: float,
    z: float,
    width: float,
    height: float,
    curve_depth: float,
    chin_taper: float = 0.62,
    brow_taper: float = 0.86,
) -> float:
    """Analytic front face Y coordinate of make_mask_shell so features seat flush."""
    hw_z = max(1e-4, _mask_half_width(z, width, height, chin_taper, brow_taper))
    xn = max(-1.0, min(1.0, x / hw_z))
    zn = max(-1.0, min(1.0, z / (height * 0.5)))
    dome = max(0.0, 1.0 - 0.72 * (xn * xn) - 0.36 * (zn * zn))
    cheek = 0.14 * math.exp(-((abs(xn) - 0.45) ** 2) * 8.0 - ((zn + 0.05) ** 2) * 6.0)
    return (dome + cheek) * curve_depth - curve_depth * 0.45


def _mask_cheek_yaw_deg(x: float, z: float, width: float, height: float, curve_depth: float,
                        chin_taper: float, brow_taper: float) -> float:
    """Exact yaw angle around Z so a +Y-facing feature matches the mask cheek tangent."""
    eps = 0.015
    y_l = _mask_surface_y(x - eps, z, width, height, curve_depth, chin_taper, brow_taper)
    y_r = _mask_surface_y(x + eps, z, width, height, curve_depth, chin_taper, brow_taper)
    dydx = (y_r - y_l) / (2.0 * eps)
    # Normal in X-Y plane is (-dydx, 1); Rz(rz) maps (0,1) -> (-sin rz, cos rz)
    return math.degrees(math.atan2(dydx, 1.0))


def make_mask_shell(
    name: str,
    width: float,
    height: float,
    curve_depth: float,
    thickness: float,
    mat=None,
    loc=(0.0, 0.0, 0.0),
    rot_deg=(0.0, 0.0, 0.0),
    chin_taper: float = 0.62,
    brow_taper: float = 0.86,
    cols: int = 8,
    rows: int = 8,
    smooth: bool = False,
):
    """Build a sculpted oval curved Noh mask shell facing +Y, centered at origin."""
    bm = bmesh.new()
    front, back = [], []
    hh = height * 0.5
    for r in range(rows):
        v = r / (rows - 1)
        zn = (v - 0.5) * 2.0
        z_base = zn * hh
        hw_z = _mask_half_width(z_base, width, height, chin_taper, brow_taper)
        f_row, b_row = [], []
        for c in range(cols):
            xn = (c / (cols - 1) - 0.5) * 2.0
            x = xn * hw_z
            z = z_base * (1.0 - 0.06 * (xn * xn))
            dome = max(0.0, 1.0 - 0.72 * (xn * xn) - 0.36 * (zn * zn))
            cheek = 0.14 * math.exp(-((abs(xn) - 0.45) ** 2) * 8.0 - ((zn + 0.05) ** 2) * 6.0)
            y_f = (dome + cheek) * curve_depth - curve_depth * 0.45
            f_row.append(bm.verts.new(Vector((x, y_f, z))))
            b_row.append(bm.verts.new(Vector((x, y_f - thickness, z))))
        front.append(f_row)
        back.append(b_row)

    for r in range(rows - 1):
        for c in range(cols - 1):
            bm.faces.new((front[r][c], front[r][c + 1], front[r + 1][c + 1], front[r + 1][c]))
            bm.faces.new((back[r][c + 1], back[r][c], back[r + 1][c], back[r + 1][c + 1]))
    for c in range(cols - 1):
        bm.faces.new((back[0][c], back[0][c + 1], front[0][c + 1], front[0][c]))
        bm.faces.new((front[-1][c], front[-1][c + 1], back[-1][c + 1], back[-1][c]))
    for r in range(rows - 1):
        bm.faces.new((front[r][0], front[r + 1][0], back[r + 1][0], back[r][0]))
        bm.faces.new((back[r][-1], back[r + 1][-1], front[r + 1][-1], front[r][-1]))

    obj = bas.link_bm(name, bm, mat, smooth=smooth)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj


def _add_iron_nail(prefix: str, embed_pos, out_dir, length: float, shaft_r: float, head_r: float, mat):
    """Build a straight coaxial iron nail whose head aligns strictly along the shaft axis."""
    p0 = Vector(embed_pos)
    d = Vector(out_dir).normalized()
    p_tip = p0 + d * length
    p_head_end = p_tip + d * (head_r * 0.55)
    make_tube_chain(
        prefix,
        [(p0, shaft_r * 0.9), (p_tip, shaft_r), (p_tip + d * 0.002, head_r), (p_head_end, head_r * 0.9)],
        sides=5,
        mat=mat,
    )


def _add_mini_mask(prefix: str, loc, rot_deg, scale: float, mat_bone, mat_ink, mat_nail,
                   cyan_mat=None, grid: int = 4):
    """Low-poly Noh mask embedded on Matron's head/limbs/skirt or shoji gap (+Y local front)."""
    make_mask_shell(
        f"{prefix}_Shell",
        width=0.42 * scale,
        height=0.52 * scale,
        curve_depth=0.14 * scale,
        thickness=0.05 * scale,
        mat=mat_bone,
        loc=loc,
        rot_deg=rot_deg,
        cols=grid,
        rows=grid,
        smooth=False,
    )
    rot_m = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix()
    base = Vector(loc)

    def place_box(suffix, size_s, off_s, mat, extra_rot=(0.0, 0.0, 0.0)):
        wp = base + rot_m @ (Vector(off_s) * scale)
        obj = bas.make_box(f"{prefix}_{suffix}", tuple(v * scale for v in size_s), wp, mat=mat)
        er = Euler(tuple(math.radians(a) for a in extra_rot), "XYZ").to_matrix()
        obj.rotation_euler = (rot_m @ er).to_euler("XYZ")
        return obj

    for sx in (-1.0, 1.0):
        place_box(f"Eye_{sx}", (0.082, 0.026, 0.052), (sx * 0.084, 0.058, 0.052), mat_ink, (0.0, sx * 8.0, 0.0))
        if cyan_mat is not None:
            place_box(f"Tear_{sx}", (0.030, 0.024, 0.125), (sx * 0.082, 0.064, -0.025), cyan_mat)
    place_box("Mouth", (0.110, 0.024, 0.048), (0.0, 0.060, -0.105), mat_ink)
    place_box("Nail", (0.026, 0.062, 0.026), (0.062, 0.072, 0.155), mat_nail)


# ---------------------------------------------------------------------------
# 1. Canonical Tsukikage katana (open C-shaped crescent guard + charm, NO disc)
# ---------------------------------------------------------------------------
def build_tsukikage(out_dir: str):
    """Curved katana along +Y (Godot -Z), open C-shaped silver crescent guard (NO disc tsuba).

    Guard centered at origin; blade spans y = 0.060..0.946 (FormRunner mounts Resonance
    glint on the lower-mid blade at local y = 0.42 -> Godot z = -0.42).
    """
    bas.clear_scene()
    m_spine = bas.make_mat("Blade_Spine", "#2C323B", 0.34, metallic=0.72)
    m_edge = bas.make_mat("Blade_Edge", "#A8E4FF", 0.18, metallic=0.25, emit_hex="#8CD8FF", emit_strength=1.10)
    m_collar = bas.make_mat("Blade_Collar", "#949DAE", 0.30, metallic=0.78)
    m_guard = bas.make_mat("Blade_Guard", "#6C7484", 0.32, metallic=0.78)
    m_silver = bas.make_mat("Blade_SilverHi", "#B4BCC8", 0.28, metallic=0.72)
    m_wrap = bas.make_mat("Blade_Wrap", "#2D3559", 0.80)
    m_hilt = bas.make_mat("Blade_HiltBase", "#1B1F2A", 0.85)

    # Indigo cord-wrapped hilt (y = -0.285..-0.018): 8 flush wraps, no gap before pommel
    bas.make_box("HiltCore", (0.022, 0.255, 0.034), (0.0, -0.150, -0.002), mat=m_hilt)
    for i in range(8):
        hy = -0.042 - i * 0.0305
        bas.make_box(
            f"ItoWrap_{i}",
            (0.026, 0.019, 0.035),
            (0.0, hy, -0.002),
            (15.0 if i % 2 == 0 else -15.0, 0.0, 0.0),
            mat=m_wrap,
        )
    bas.make_box("FuchiCollar", (0.027, 0.022, 0.040), (0.0, -0.024, 0.0), mat=m_guard)
    bas.make_box("PommelCap", (0.027, 0.034, 0.041), (0.0, -0.288, -0.002), mat=m_guard)

    # Vertical silver drop-link + hanging crescent moon charm directly under pommel
    bas.make_cyl("CharmRing", 0.007, 0.007, 0.006, 6, (0.0, -0.288, -0.025), (0.0, 90.0, 0.0), mat=m_silver)
    bas.make_box("CharmLink", (0.005, 0.005, 0.014), (0.0, -0.288, -0.035), mat=m_silver)
    make_crescent_yz(
        "PommelCrescentCharm",
        center_yz=(-0.278, -0.062),
        r_outer=0.026,
        max_width=0.011,
        half_thick_center=0.004,
        half_thick_tip=0.0012,
        arc_half_deg=124.0,
        segs=8,
        mat=m_silver,
    )

    # Slim faceted silver-steel habaki (narrower in X than guard 0.028 -> zero overhang)
    bas.make_box("HabakiCollar", (0.025, 0.062, 0.048), (0.0, 0.031, 0.001), mat=m_collar, taper_top=(0.88, 0.94))
    bas.make_box("HabakiNotch", (0.026, 0.010, 0.050), (0.0, 0.006, 0.001), mat=m_silver)

    # Open C-shaped silver crescent moon guard in Y-Z plane (NO flat oval/disc tsuba).
    # Matching segs=12 and shared battle nicks keep outer silver bevel rim aligned cleanly.
    guard_nicks = ((0.25, 0.005), (0.75, 0.004))
    make_crescent_yz(
        "CrescentGuard",
        center_yz=(0.052, 0.001),
        r_outer=0.078,
        max_width=0.027,
        half_thick_center=0.014,
        half_thick_tip=0.0025,
        arc_half_deg=118.0,
        segs=12,
        mat=m_guard,
        nicks=guard_nicks,
    )
    # Matching outer silver bevel spine highlight with identical arc/nicks
    make_crescent_yz(
        "CrescentGuardRim",
        center_yz=(0.052, 0.001),
        r_outer=0.0805,
        max_width=0.006,
        half_thick_center=0.007,
        half_thick_tip=0.0015,
        arc_half_deg=118.0,
        segs=12,
        mat=m_silver,
        nicks=guard_nicks,
    )

    # Gently curved single-edged katana blade (y = 0.060..0.946)
    segs = 10
    spine_bm, edge_bm = bmesh.new(), bmesh.new()
    s_rings, e_rings = [], []
    for i in range(segs + 1):
        u = i / segs
        y = 0.060 + u * 0.848
        curve_z = (u * u) * 0.062
        width_z = 0.047 * (1.0 - 0.34 * u)
        half_x = 0.0105 * (1.0 - 0.45 * u)
        if i == segs:
            tip = Vector((0.0, y + 0.038, curve_z + width_z * 0.48))
            s_rings.append([spine_bm.verts.new(tip)] * 4)
            e_rings.append([edge_bm.verts.new(tip)] * 3)
        else:
            z_top = curve_z + width_z * 0.56
            z_mid = curve_z + width_z * 0.04
            z_bot = curve_z - width_z * 0.48
            s_rings.append([
                spine_bm.verts.new(Vector((-half_x * 0.80, y, z_top))),
                spine_bm.verts.new(Vector((half_x * 0.80, y, z_top))),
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
        ea, eb = e_rings[i], e_rings[i + 1]
        if i == segs - 1:
            for j in range(4):
                spine_bm.faces.new((a[j], a[(j + 1) % 4], b[0]))
            for j in range(3):
                edge_bm.faces.new((ea[j], ea[(j + 1) % 3], eb[0]))
        else:
            for j in range(4):
                jn = (j + 1) % 4
                spine_bm.faces.new((a[j], a[jn], b[jn], b[j]))
            for j in range(3):
                jn = (j + 1) % 3
                edge_bm.faces.new((ea[j], ea[jn], eb[jn], eb[j]))
    spine_bm.faces.new(list(reversed(s_rings[0])))
    edge_bm.faces.new(list(reversed(e_rings[0])))
    bas.link_bm("BladeSpine", spine_bm, m_spine, smooth=False)
    bas.link_bm("BladeEdge", edge_bm, m_edge, smooth=False)
    return export_glb_to(out_dir, "tsukikage.glb")


# ---------------------------------------------------------------------------
# 2. Hundred-Mask Matron Body (decomposed section helpers)
# ---------------------------------------------------------------------------
def _matron_legs_and_skirt(mats):
    for sx in (-1.0, 1.0):
        lx = sx * 0.56
        make_tube_chain(
            f"Leg_{sx}",
            [((lx, -0.05, 0.12), 0.16), ((lx * 1.05, -0.10, 0.85), 0.19),
             ((lx * 1.02, -0.02, 1.55), 0.24), ((lx * 0.92, -0.18, 2.20), 0.28)],
            sides=7, mat=mats["wood"],
        )
        bas.make_box(f"FootSole_{sx}", (0.30, 0.62, 0.13), (lx, 0.12, 0.065), mat=mats["wood"], taper_top=(0.86, 0.88))
        bas.make_box(f"FootHeel_{sx}", (0.28, 0.22, 0.16), (lx, -0.14, 0.08), mat=mats["timber"])
        for ti, tx in enumerate((-0.09, 0.0, 0.09)):
            bas.make_box(
                f"Toe_{sx}_{ti}", (0.078, 0.17, 0.085),
                (lx + tx, 0.44 - abs(tx) * 0.25, 0.043), mat=mats["wood"], taper_top=(0.8, 0.72),
            )

    skirt_specs = [
        ("SkirtBackC", -125.0, -55.0, 0.52, 1.38, mats["robe"]),
        ("SkirtBackR", -52.0, -8.0, 0.78, 1.32, mats["robe_sh"]),
        ("SkirtBackL", 188.0, 232.0, 0.70, 1.34, mats["robe_sh"]),
        ("SkirtSideR", -4.0, 38.0, 0.84, 1.24, mats["robe"]),
        ("SkirtSideL", 142.0, 184.0, 0.74, 1.26, mats["robe"]),
        ("SkirtFrontR", 42.0, 72.0, 0.96, 1.18, mats["robe"]),
        ("SkirtFrontL", 108.0, 138.0, 0.90, 1.18, mats["robe"]),
    ]
    for name, a0, a1, z_bot, flare, mat in skirt_specs:
        layers = []
        for frac in (0.0, 0.5, 1.0):
            z = 2.40 - frac * (2.40 - z_bot)
            rx = (0.98 + frac * 0.42) * flare * 0.78
            ry = (0.72 + frac * 0.34) * flare * 0.72
            layers.append([
                (math.cos(math.radians(a0 + ci / 3.0 * (a1 - a0))) * rx,
                 math.sin(math.radians(a0 + ci / 3.0 * (a1 - a0))) * ry - 0.26,
                 z + (-0.18 * (ci % 2) if frac == 1.0 else 0.0))
                for ci in range(4)
            ])
        bas.make_curved_panel(name, layers, mat=mat, thickness=0.065, smooth=False)

    for idx, (rx, ry, rz, h) in enumerate((
        (0.76, 0.36, 0.74, 0.58), (-0.82, 0.30, 0.68, 0.62),
        (0.44, -0.96, 0.54, 0.54), (-0.38, -0.98, 0.48, 0.60), (0.0, -1.04, 0.44, 0.52),
    )):
        bas.make_cyl(f"ShroudTatter_{idx}", 0.02, 0.16, h, 4, (rx, ry, rz), (0.0, 0.0, idx * 25.0), mat=mats["robe_sh"])


def _matron_spine_and_cavity(mats):
    # Pronounced forward hunch toward +Y in upper back/neck matching concept profile
    make_tube_chain(
        "SpinePost",
        [((0.0, -0.56, 1.35), 0.22), ((0.0, -0.92, 2.55), 0.21),
         ((0.0, -0.90, 3.70), 0.21), ((0.0, -0.34, 4.68), 0.19), ((0.0, 0.28, 5.18), 0.16)],
        sides=6, mat=mats["timber"],
    )
    for sx in (-1.0, 1.0):
        make_tube_chain(
            f"BackStud_{sx}",
            [((sx * 0.72, -0.56, 1.50), 0.12), ((sx * 0.90, -0.86, 2.85), 0.13),
             ((sx * 0.86, -0.62, 4.25), 0.12)],
            sides=5, mat=mats["wood"],
        )
    # Recessed black void cavity pulled forward (y_back >= -0.74) so RearEmberPeek & RearRib read cleanly
    cavity_rings = [
        bas.ellipse_ring(1.45, 0.80, 0.42, 8, cy=-0.24),
        bas.ellipse_ring(2.55, 0.92, 0.44, 8, cy=-0.28),
        bas.ellipse_ring(3.65, 0.94, 0.44, 8, cy=-0.24),
        bas.ellipse_ring(4.45, 0.66, 0.42, 8, cy=0.06),
    ]
    bas.make_loft("HollowInkCavity", cavity_rings, mat=mats["ink"], smooth=False)

    # Rear rib cross-bars clearing the cavity back wall; RearEmberPeek sits visibly between them
    for rz in (2.36, 2.74, 3.12, 3.52, 3.92):
        bas.make_box(f"RearRib_{rz:.2f}", (1.82, 0.14, 0.12), (0.0, -0.96, rz), mat=mats["timber"])
    # Subtle recessed lower hearth ember peek strictly above SkirtBackC (2.40) & BackHipTile (2.35)
    bas.make_box("RearEmberPeek", (0.86, 0.10, 0.44), (0.0, -0.77, 2.58), mat=mats["ember"])

    for idx, (ix, iy, iz, rad, h) in enumerate((
        (0.0, 0.12, 0.96, 0.12, 0.92), (0.32, 0.08, 1.12, 0.085, 0.72),
        (-0.34, 0.04, 1.06, 0.09, 0.78), (0.16, -0.58, 1.02, 0.08, 0.68),
        (-0.22, -0.60, 0.94, 0.09, 0.76), (0.0, 0.56, 4.16, 0.11, 0.74),
        (0.24, 0.50, 4.22, 0.07, 0.62), (-0.26, 0.48, 4.20, 0.075, 0.66),
    )):
        bas.make_cyl(f"InkDrip_{idx}", rad * 0.14, rad, h, 5, (ix, iy, iz), mat=mats["ink"])


def _matron_tiles_and_rafters(mats):
    for sx in (-1.0, 1.0):
        # Upper kimono shoulder shawl + hanging torn upper-arm sleeve drape
        bas.make_box(
            f"Shawl_{sx}", (0.94, 0.82, 0.58), (sx * 0.96, -0.06, 3.98),
            (12.0, sx * 18.0, 0.0), mat=mats["robe"], taper_top=(0.85, 0.85),
        )
        bas.make_cyl(
            f"UpperSleeve_{sx}", 0.44, 0.24, 0.92, 5,
            (sx * 1.88, -0.18, 3.74), (-16.0, sx * 24.0, 0.0), mat=mats["robe_sh"],
        )
        for tier in range(2):
            tw, td = 1.72 - tier * 0.28, 1.48 - tier * 0.22
            px, pz = sx * (1.28 + tier * 0.42), 4.66 - tier * 0.34
            bas.make_box(
                f"RoofPauldron_{sx}_{tier}", (tw, td, 0.16),
                (px, 0.02 - tier * 0.04, pz), (12.0, sx * (22.0 + tier * 10.0), 0.0),
                mat=mats["tile"] if tier == 0 else mats["tile_hi"],
            )
            for ri in (-1, 0, 1):
                bas.make_cyl(
                    f"TileRidge_{sx}_{tier}_{ri}", 0.065, 0.065, td * 0.98, 5,
                    (px + ri * 0.42, 0.02, pz + 0.09 - ri * sx * 0.16), (100.0, 0.0, 0.0),
                    mat=mats["tile_hi"] if tier == 0 else mats["tile"],
                )
        # Lowered slightly to z=1.94 so lowest swinging rib (z=2.22) clears cleanly
        bas.make_box(
            f"HipTasset_{sx}", (0.30, 1.06, 0.78), (sx * 1.12, -0.18, 1.94),
            (0.0, sx * -16.0, 0.0), mat=mats["tile"], taper_top=(0.82, 0.86),
        )
    for bi, bx in enumerate((-0.62, 0.0, 0.62)):
        by = -1.14 if bi == 1 else -1.02
        bas.make_box(
            f"BackHipTile_{bi}", (0.54, 0.18, 0.78), (bx, by, 1.96),
            (-14.0, 0.0, bx * 14.0), mat=mats["tile"] if bi % 2 == 0 else mats["tile_hi"],
            taper_top=(0.84, 0.90),
        )

    # Asymmetric crossed roof-rafter frame leaning subtly back for hunched silhouette
    p_ro0, p_ro1 = Vector((0.52, -0.66, 3.85)), Vector((1.92, -1.16, 6.36))
    p_ri0, p_ri1 = Vector((0.14, -0.62, 4.05)), Vector((1.32, -1.12, 6.44))
    make_tube_chain("RafterLadderOuter_R", [(p_ro0, 0.11), (p_ro0.lerp(p_ro1, 0.55), 0.10), (p_ro1, 0.085)], sides=4, mat=mats["timber"])
    make_tube_chain("RafterLadderInner_R", [(p_ri0, 0.10), (p_ri0.lerp(p_ri1, 0.55), 0.095), (p_ri1, 0.08)], sides=4, mat=mats["wood"])
    for rung_i, u_t in enumerate((0.35, 0.66, 0.92)):
        make_tube_chain(f"LadderRung_R_{rung_i}", [(p_ri0.lerp(p_ri1, u_t), 0.055), (p_ro0.lerp(p_ro1, u_t), 0.055)], sides=4, mat=mats["wood"])
    make_tube_chain("LanternStrut_UpperR", [(p_ro0.lerp(p_ro1, 0.77), 0.055), (MATRON_LANTERN_MOUNTS[0], 0.042)], sides=4, mat=mats["timber"])

    p_l0, p_l1 = Vector((0.22, -0.72, 3.92)), Vector((-1.88, -1.18, 6.16))
    make_tube_chain("RafterBeam_L", [(p_l0, 0.12), (p_l0.lerp(p_l1, 0.52), 0.105), (p_l1, 0.085)], sides=4, mat=mats["timber"])
    make_tube_chain("LanternStrut_UpperL", [(p_l0.lerp(p_l1, 0.78), 0.055), (MATRON_LANTERN_MOUNTS[1], 0.042)], sides=4, mat=mats["timber"])
    bas.make_box("RafterRopeX", (0.64, 0.34, 0.34), (0.08, -0.76, 4.35), (12.0, 28.0, 0.0), mat=mats["rope"])
    bas.make_box("RafterRopeY", (0.62, 0.32, 0.30), (0.08, -0.76, 4.35), (-10.0, -32.0, 0.0), mat=mats["rope"])


def _matron_masks(mats):
    # Compact ink core so all 10 head masks protrude clearly as a stacked Noh bouquet
    bas.make_sphere("NeckVoidCore", (0.42, 0.38, 0.48), (0.0, 0.42, 4.96), segs=8, rings=6, mat=mats["ink"], smooth=False)
    # Note: Rz(+theta) rotates local +Y toward -X (Matron's LEFT); Rz(-theta) toward +X (RIGHT).
    head_masks = [
        ("HeadF_Center", (0.00, 0.88, 5.00), (-8.0, 0.0, 0.0), 1.40, mats["bone_hi"], None),
        ("HeadF_TopL", (-0.38, 0.78, 5.42), (-12.0, -10.0, 24.0), 1.18, mats["bone"], None),
        ("HeadF_TopR", (0.38, 0.78, 5.40), (-12.0, 10.0, -22.0), 1.18, mats["bone_hi"], mats["cyan"]),
        ("HeadF_MidL", (-0.54, 0.56, 4.94), (-4.0, -12.0, 52.0), 1.16, mats["bone"], None),
        ("HeadF_MidR", (0.54, 0.56, 4.92), (-4.0, 12.0, -54.0), 1.16, mats["bone"], None),
        ("HeadF_LowL", (-0.32, 0.80, 4.50), (10.0, -8.0, 18.0), 1.10, mats["bone_hi"], None),
        ("HeadF_LowR", (0.32, 0.80, 4.52), (10.0, 8.0, -16.0), 1.10, mats["bone"], None),
        ("HeadCrown", (0.00, 0.58, 5.68), (22.0, 0.0, -4.0), 1.10, mats["bone"], None),
        # 2 backward-facing masks clearing NeckVoidCore rear (y = 0.04) cleanly in Back view
        ("HeadB_L", (-0.36, -0.06, 5.06), (-6.0, -10.0, 152.0), 1.22, mats["bone_hi"], mats["cyan"]),
        ("HeadB_R", (0.36, -0.06, 5.04), (-8.0, 10.0, -154.0), 1.20, mats["bone"], None),
    ]
    for m_name, m_loc, m_rot, m_sc, m_mat, c_mat in head_masks:
        _add_mini_mask(m_name, m_loc, m_rot, m_sc, m_mat, mats["ink"], mats["nail"], cyan_mat=c_mat)
    bas.make_cyl("HeadTwine", 0.44, 0.44, 0.09, 8, (0.0, 0.42, 4.68), (10.0, 0.0, 0.0), mat=mats["rope"])

    # Outward-facing stray masks nailed to hip, shoulder, front skirt, and rear skirt
    _add_mini_mask("BodyMask_HipR", (1.30, -0.06, 2.02), (0.0, 10.0, -82.0), 0.86, mats["bone"], mats["ink"], mats["nail"])
    _add_mini_mask("BodyMask_ShldR", (1.90, 0.80, 4.42), (-10.0, 18.0, -34.0), 0.80, mats["bone_hi"], mats["ink"], mats["nail"])
    _add_mini_mask("BodyMask_SkirtR", (0.80, 0.58, 1.38), (8.0, 6.0, -32.0), 0.88, mats["bone"], mats["ink"], mats["nail"])
    _add_mini_mask("BodyMask_SkirtB", (-0.46, -1.24, 1.18), (-10.0, -8.0, 162.0), 0.92, mats["bone_hi"], mats["ink"], mats["nail"])


def _matron_arms(mats):
    for sx in (-1.0, 1.0):
        tag = "R" if sx > 0 else "L"
        pts = [
            ((sx * 1.66, -0.04, 4.24), 0.22),
            ((sx * 2.28, -0.34, 3.38), 0.165),
            ((sx * 2.12, 0.16, 2.66), 0.175),
            ((sx * 2.48, 0.38, 1.88), 0.135),
            ((sx * 2.24, 0.60, 1.02), 0.125),
        ]
        make_tube_chain(f"ArmMain_{tag}", pts, sides=6, mat=mats["timber"])
        make_tube_chain(
            f"ArmSlat_{tag}",
            [((sx * 2.22, 0.04, 2.70), 0.078), ((sx * 2.58, 0.26, 1.90), 0.068), ((sx * 2.34, 0.50, 1.04), 0.062)],
            sides=4, mat=mats["wood"],
        )
        for r_i, (rp, rr) in enumerate((
            ((sx * 2.14, 0.14, 2.66), 0.215),
            ((sx * 2.46, 0.36, 1.88), 0.170),
            ((sx * 2.24, 0.58, 1.08), 0.170),
        )):
            bas.make_cyl(f"ArmRope_{tag}_{r_i}", rr, rr * 1.04, 0.18, 6, rp, (14.0, sx * 16.0, 0.0), mat=mats["rope"])
        bas.make_cyl(
            f"StrawCuff_{tag}", 0.26, 0.16, 0.26, 7,
            (sx * 2.23, 0.61, 0.94), (12.0, sx * -10.0, 0.0), mat=mats["straw"],
        )
        bas.make_box(f"Palm_{tag}", (0.22, 0.25, 0.22), (sx * 2.22, 0.64, 0.78), (12.0, sx * -10.0, 0.0), mat=mats["wood"])
        for fi in range(5):
            spread = (fi - 2.0) * 0.084
            flen_z = 0.50 if fi in (1, 2, 3) else 0.38
            f_base = Vector((sx * 2.22 + spread * 0.65, 0.66 + spread * 0.55, 0.69))
            f_knuck = f_base + Vector((sx * 0.04 + spread * 0.42, 0.14, -flen_z * 0.48))
            f_tip = f_knuck + Vector((-sx * 0.09 + spread * 0.20, 0.04, -flen_z * 0.56))
            make_tube_chain(
                f"Claw_{tag}_{fi}", [(f_base, 0.044), (f_knuck, 0.031), (f_tip, 0.009)],
                sides=4, mat=mats["timber"] if fi % 2 == 0 else mats["wood"],
            )
            bas.make_box(f"ClawNail_{tag}_{fi}", (0.025, 0.042, 0.025), f_knuck, mat=mats["nail"])

    # Left (-X) outer forearm nailed mask facing outward (-X -> rot_z = +86 deg)
    _add_mini_mask("BodyMask_ArmL", (-2.64, 0.36, 2.02), (0.0, -12.0, 86.0), 0.80, mats["bone_hi"], mats["ink"], mats["nail"])
    make_tube_chain("LanternStrut_ElbowR", [((2.12, 0.14, 2.74), 0.055), (MATRON_LANTERN_MOUNTS[2], 0.040)], sides=4, mat=mats["timber"])


def build_matron_body(out_dir: str):
    """Towering ~6.4 m hunched collapsed-house boss matching matron-design-sheet.png."""
    bas.clear_scene()
    mats = {
        "timber": bas.make_mat("Matron_TimberDark", "#2B2016", 0.90),
        "wood": bas.make_mat("Matron_TimberMid", "#4A3A28", 0.86),
        "tile": bas.make_mat("Matron_RoofTile", "#3A3D4A", 0.84),
        "tile_hi": bas.make_mat("Matron_RoofTileHi", "#525666", 0.80),
        "robe": bas.make_mat("Matron_Robe", "#CFC7B4", 0.88),
        "robe_sh": bas.make_mat("Matron_RobeShade", "#A89F8B", 0.90),
        "ink": bas.make_mat("Matron_VoidInk", "#0C0D12", 0.35),
        "rope": bas.make_mat("Matron_Rope", "#9A8A6A", 0.92),
        "straw": bas.make_mat("Matron_Straw", "#B8A878", 0.92),
        "bone": bas.make_mat("Matron_MaskBone", "#8E8A7E", 0.72),
        "bone_hi": bas.make_mat("Matron_MaskPale", "#A5A193", 0.70),
        "nail": bas.make_mat("Matron_IronNail", "#5D6475", 0.42, metallic=0.68),
        "ember": bas.make_mat("Matron_RearEmber", "#D95314", 0.28, emit_hex="#D95314", emit_strength=0.95),
        "cyan": bas.make_mat("Matron_WeepCyan", "#8CF5FF", 0.20, emit_hex="#8CF5FF", emit_strength=1.80),
    }
    _matron_legs_and_skirt(mats)
    _matron_spine_and_cavity(mats)
    _matron_tiles_and_rafters(mats)
    _matron_masks(mats)
    _matron_arms(mats)
    return export_glb_to(out_dir, "matron_body.glb")


# ---------------------------------------------------------------------------
# 3–5. Three Phase-1 Breakable Noh Masks (7x7 oval shell, analytic surface seating)
# ---------------------------------------------------------------------------
def build_matron_mask_weeping(out_dir: str):
    bas.clear_scene()
    m_bone = bas.make_mat("Mask_Bone", "#8E8A7E", 0.70)
    m_ink = bas.make_mat("Mask_Ink", "#0C0D12", 0.40)
    m_nail = bas.make_mat("Mask_Nail", "#5D6475", 0.38, metallic=0.72)
    m_cyan = bas.make_mat("Mask_CyanTear", "#8CF5FF", 0.18, emit_hex="#8CF5FF", emit_strength=1.95)

    w, h, cd, th, ct, bt = 0.66, 0.84, 0.20, 0.058, 0.58, 0.88
    yf = lambda x, z: _mask_surface_y(x, z, w, h, cd, ct, bt)
    yaw = lambda x, z: _mask_cheek_yaw_deg(x, z, w, h, cd, ct, bt)

    make_mask_shell("WeepingShell", w, h, cd, th, mat=m_bone, chin_taper=ct, brow_taper=bt, cols=7, rows=7, smooth=False)
    bas.make_box("Nose", (0.072, 0.056, 0.20), (0.0, yf(0.0, 0.02) + 0.018, 0.02), (10.0, 0.0, 0.0), mat=m_bone, taper_top=(0.68, 0.65))
    for sx in (-1.0, 1.0):
        bx, bz = sx * 0.125, 0.195
        bas.make_box(f"Brow_{sx}", (0.135, 0.020, 0.030), (bx, yf(bx, bz) + 0.008, bz), (0.0, sx * 18.0, yaw(bx, bz)), mat=m_ink)
        ex, ez = sx * 0.128, 0.112
        bas.make_box(f"Eye_{sx}", (0.122, 0.022, 0.068), (ex, yf(ex, ez) + 0.007, ez), (0.0, sx * 15.0, yaw(ex, ez)), mat=m_ink)
        bas.make_box(f"EyeGlint_{sx}", (0.068, 0.018, 0.018), (ex, yf(ex, ez - 0.026) + 0.012, ez - 0.026), (0.0, sx * 12.0, yaw(ex, ez)), mat=m_cyan)
        make_tube_chain(
            f"Tear_{sx}",
            [((sx * 0.125, yf(sx * 0.125, 0.078) + 0.008, 0.078), 0.018),
             ((sx * 0.132, yf(sx * 0.132, -0.045) + 0.008, -0.045), 0.015),
             ((sx * 0.118, yf(sx * 0.118, -0.190) + 0.007, -0.190), 0.010)],
            sides=4, mat=m_cyan,
        )
    # Downward-arched sorrowful frown seated strictly on front face (zero back poke-through)
    frown_xz = [(-0.125, -0.220), (-0.065, -0.172), (0.0, -0.155), (0.065, -0.172), (0.125, -0.220)]
    make_tube_chain(
        "FrownMouth",
        [((x, yf(x, z) + 0.007, z), 0.026 if abs(x) < 0.08 else 0.018) for x, z in frown_xz],
        sides=4, mat=m_ink,
    )
    # 2 opposing upper-temple coaxial iron nails matching matron-design-sheet.png
    for sx in (-1.0, 1.0):
        nx, nz = sx * 0.155, 0.280
        _add_iron_nail(f"Nail_{sx}", (nx, yf(nx, nz) - 0.018, nz), (sx * 0.42, 0.84, 0.34), 0.135, 0.015, 0.034, m_nail)
    # Thin diagonal hairline crack near upper bridge
    make_tube_chain(
        "Crack",
        [((0.02, yf(0.02, 0.31) + 0.005, 0.31), 0.006),
         ((-0.02, yf(-0.02, 0.23) + 0.005, 0.23), 0.007),
         ((0.01, yf(0.01, 0.15) + 0.005, 0.15), 0.005)],
        sides=4, mat=m_ink,
    )
    return export_glb_to(out_dir, "matron_mask_weeping.glb")


def build_matron_mask_smiling(out_dir: str):
    bas.clear_scene()
    m_bone = bas.make_mat("Mask_BonePale", "#A5A193", 0.68)
    m_ink = bas.make_mat("Mask_Ink", "#0C0D12", 0.40)
    m_amber = bas.make_mat("Mask_AmberCrack", "#FF7A26", 0.22, emit_hex="#FF7A26", emit_strength=1.55)

    w, h, cd, th, ct, bt = 0.66, 0.84, 0.20, 0.058, 0.58, 0.88
    yf = lambda x, z: _mask_surface_y(x, z, w, h, cd, ct, bt)
    yaw = lambda x, z: _mask_cheek_yaw_deg(x, z, w, h, cd, ct, bt)

    make_mask_shell("SmilingShell", w, h, cd, th, mat=m_bone, chin_taper=ct, brow_taper=bt, cols=7, rows=7, smooth=False)
    bas.make_box("Nose", (0.066, 0.054, 0.19), (0.0, yf(0.0, 0.02) + 0.018, 0.02), (8.0, 0.0, 0.0), mat=m_bone, taper_top=(0.65, 0.62))
    # High oval Noh brow spots + serene upward-arched squinting eyes (^ ^)
    for sx in (-1.0, 1.0):
        bx, bz = sx * 0.115, 0.250
        bas.make_box(f"Brow_{sx}", (0.075, 0.016, 0.032), (bx, yf(bx, bz) + 0.006, bz), (0.0, 0.0, yaw(bx, bz)), mat=m_ink)
        e_pts = [(sx * 0.072, 0.100), (sx * 0.132, 0.128), (sx * 0.188, 0.102)]
        make_tube_chain(
            f"EyeArch_{sx}",
            [((x, yf(x, z) + 0.007, z), 0.014 if i == 1 else 0.010) for i, (x, z) in enumerate(e_pts)],
            sides=4, mat=m_ink,
        )
        # Subtle parted dark Noh hairline curving along crown border
        hl_pts = [(sx * 0.02, 0.375), (sx * 0.12, 0.340), (sx * 0.20, 0.255)]
        make_tube_chain(
            f"Hairline_{sx}",
            [((x, yf(x, z) + 0.006, z), 0.014) for x, z in hl_pts],
            sides=4, mat=m_ink,
        )
    # Wide unsettling smile snapped cleanly onto lower cheek curve
    smile_xz = [(-0.185, -0.105), (-0.105, -0.182), (0.0, -0.205), (0.105, -0.182), (0.185, -0.105)]
    make_tube_chain(
        "WideSmile",
        [((x, yf(x, z) + 0.007, z), 0.028 if abs(x) < 0.05 else (0.022 if abs(x) < 0.14 else 0.014)) for x, z in smile_xz],
        sides=4, mat=m_ink,
    )
    # Fine jagged amber-gold hairline crack on -X (viewer's RIGHT in Front view!), strictly inside silhouette
    raw_crack = [(-0.145, 0.255), (-0.215, 0.115), (-0.175, -0.040), (-0.135, -0.220)]
    clamped = []
    for cx, cz in raw_crack:
        lim = _mask_half_width(cz, w, h, ct, bt) * 0.84
        x_c = max(-lim, min(lim, cx))
        clamped.append(((x_c, yf(x_c, cz) + 0.006, cz), 0.008))
    make_tube_chain("AmberCrack", clamped, sides=4, mat=m_amber)
    return export_glb_to(out_dir, "matron_mask_smiling.glb")


def build_matron_mask_child(out_dir: str):
    bas.clear_scene()
    m_bone = bas.make_mat("Mask_BoneChild", "#9B968A", 0.72)
    m_ink = bas.make_mat("Mask_Ink", "#0C0D12", 0.40)
    m_nail = bas.make_mat("Mask_Nail", "#5D6475", 0.38, metallic=0.72)

    w, h, cd, th, ct, bt = 0.68, 0.78, 0.20, 0.058, 0.72, 0.92
    yf = lambda x, z: _mask_surface_y(x, z, w, h, cd, ct, bt)
    yaw = lambda x, z: _mask_cheek_yaw_deg(x, z, w, h, cd, ct, bt)

    make_mask_shell("ChildShell", w, h, cd, th, mat=m_bone, chin_taper=ct, brow_taper=bt, cols=7, rows=7, smooth=False)
    bas.make_box("Nose", (0.058, 0.048, 0.13), (0.0, yf(0.0, -0.01) + 0.016, -0.01), (12.0, 0.0, 0.0), mat=m_bone, taper_top=(0.75, 0.70))
    # Cheek-yawed thin circular eyes seated on front face (zero back poke-through!)
    for sx in (-1.0, 1.0):
        ex, ez = sx * 0.132, 0.088
        bas.make_cyl(f"Eye_{sx}", 0.066, 0.066, 0.020, 8, (ex, yf(ex, ez) + 0.006, ez), (90.0, 0.0, yaw(ex, ez)), mat=m_ink)
    bas.make_cyl("Mouth", 0.054, 0.054, 0.020, 8, (0.0, yf(0.0, -0.180) + 0.006, -0.180), (90.0, 0.0, 0.0), mat=m_ink)
    # Single coaxial iron nail on -X upper temple (viewer's RIGHT in Front view)
    nx, nz = -0.165, 0.245
    _add_iron_nail("Nail", (nx, yf(nx, nz) - 0.018, nz), (-0.38, 0.86, 0.34), 0.135, 0.015, 0.034, m_nail)
    # Separate fine hairline cracks radiating from the -X temple nail + tiny lower +X cheek crack
    make_tube_chain(
        "CrackTempleA",
        [((nx, yf(nx, nz) + 0.005, nz), 0.006), ((-0.11, yf(-0.11, 0.19) + 0.005, 0.19), 0.005)],
        sides=4, mat=m_ink,
    )
    make_tube_chain(
        "CrackTempleB",
        [((nx, yf(nx, nz) + 0.005, nz), 0.006), ((-0.22, yf(-0.22, 0.18) + 0.005, 0.18), 0.004)],
        sides=4, mat=m_ink,
    )
    make_tube_chain(
        "CrackCheek",
        [((0.19, yf(0.19, -0.10) + 0.005, -0.10), 0.005), ((0.14, yf(0.14, -0.18) + 0.005, -0.18), 0.004)],
        sides=4, mat=m_ink,
    )
    return export_glb_to(out_dir, "matron_mask_child.glb")


# ---------------------------------------------------------------------------
# 6–8. Swinging Rib, Irori Hearth, Cutout Torn Chochin Lanterns
# ---------------------------------------------------------------------------
def _build_matron_rib_side(out_dir: str, filename: str, mirror_x: bool = False):
    """Curved dark-timber rafter rib (pivot at outer hinge origin, sweeps inward / +Y).

    Positive-scale mirrored variant (`mirror_x=True`) avoids negative scale determinant
    under Godot 4 inverted-hull outline shaders (`cull_front`).
    """
    bas.clear_scene()
    m_timber = bas.make_mat("Rib_Timber", "#2B2016", 0.90)
    m_wood = bas.make_mat("Rib_Wood", "#4A3A28", 0.86)
    m_rope = bas.make_mat("Rib_Rope", "#9A8A6A", 0.92)
    m_nail = bas.make_mat("Rib_Nail", "#5D6475", 0.42, metallic=0.68)
    sx = -1.0 if mirror_x else 1.0

    make_tube_chain(
        "CurvedRib",
        [((0.0, 0.0, 0.0), 0.145), ((sx * -0.14, 0.46, 0.03), 0.135), ((sx * -0.44, 0.84, 0.02), 0.120),
         ((sx * -0.88, 1.02, -0.01), 0.095), ((sx * -1.26, 1.06, -0.02), 0.032)],
        sides=5, mat=m_timber, flat_scale=(0.85, 1.15),
    )
    bas.make_box("SplinterEdge", (0.30, 0.06, 0.055), (sx * -0.94, 1.03, 0.02), (0.0, sx * 4.0, sx * 6.0), mat=m_wood, taper_top=(0.55, 0.65))
    bas.make_cyl("JointRope", 0.172, 0.172, 0.19, 6, (sx * -0.06, 0.18, 0.01), (93.6, 0.0, sx * 16.9), mat=m_rope)
    bas.make_cyl("NailStud", 0.020, 0.018, 0.14, 5, (sx * -0.58, 0.96, 0.04), (60.0, 0.0, sx * -32.0), mat=m_nail)
    return export_glb_to(out_dir, filename)


def build_matron_rib(out_dir: str):
    return _build_matron_rib_side(out_dir, "matron_rib.glb", mirror_x=False)


def build_matron_rib_left(out_dir: str):
    return _build_matron_rib_side(out_dir, "matron_rib_left.glb", mirror_x=True)


def build_matron_hearth(out_dir: str):
    """Square axis-aligned stone irori hearth cradling charred logs & ember core (~1.5 m span)."""
    bas.clear_scene()
    m_stone = bas.make_mat("Hearth_Stone", "#3A3D4A", 0.90)
    m_stone_hi = bas.make_mat("Hearth_StoneHi", "#525666", 0.86)
    m_timber = bas.make_mat("Hearth_Rim", "#2B2016", 0.92)
    m_ash = bas.make_mat("Hearth_Ash", "#1A1D28", 0.96)
    m_ember = bas.make_mat("Hearth_Ember", "#FF7A26", 0.22, emit_hex="#FF7A26", emit_strength=2.2)
    m_hot = bas.make_mat("Hearth_HotCore", "#FFE49E", 0.18, emit_hex="#FFAE42", emit_strength=2.5)

    # Non-overlapping butt joints on stone & wood frames (zero coplanar corner Z-fighting)
    for sx in (-1.0, 1.0):
        bas.make_box(f"StoneSide_{sx}", (0.24, 0.92, 0.88), (sx * 0.58, 0.0, 0.0), mat=m_stone)
    for sz in (-1.0, 1.0):
        bas.make_box(f"StoneBar_{sz}", (1.42, 0.96, 0.24), (0.0, 0.0, sz * 0.56), mat=m_stone_hi)
    for sx in (-1.0, 1.0):
        bas.make_box(f"WoodLip_{sx}", (0.10, 0.22, 1.24), (sx * 0.72, 0.42, 0.0), mat=m_timber)
    for sz in (-1.0, 1.0):
        bas.make_box(f"WoodBar_{sz}", (1.54, 0.22, 0.12), (0.0, 0.42, sz * 0.68), mat=m_timber)

    bas.make_box("AshBed", (0.96, 0.30, 0.88), (0.0, -0.24, 0.0), mat=m_ash)
    # Recessed ember bed cradled cleanly BEHIND the crossed charred logs inside y = 0.53 rim
    bas.make_sphere("EmberCore", (0.44, 0.28, 0.40), (0.0, 0.04, 0.0), segs=8, rings=6, mat=m_ember, smooth=False)
    bas.make_sphere("HotCrest", (0.24, 0.22, 0.22), (0.0, 0.14, 0.02), segs=6, rings=4, mat=m_hot, smooth=False)
    for fi, (fx, fz, h) in enumerate(((-0.14, 0.18, 0.26), (0.12, 0.22, 0.24))):
        bas.make_cyl(f"FlameTongue_{fi}", 0.08, 0.01, h, 4, (fx, 0.20, fz), (10.0, fx * 60.0, 0.0), mat=m_hot)
    bas.make_cyl("LogA", 0.075, 0.068, 0.92, 6, (0.0, 0.34, -0.18), (0.0, 74.0, 12.0), mat=m_ash)
    bas.make_cyl("LogB", 0.072, 0.064, 0.86, 6, (0.02, 0.34, 0.18), (0.0, -72.0, -10.0), mat=m_ash)
    return export_glb_to(out_dir, "matron_hearth.glb")


def _make_cutout_lantern_drum(name: str, mat_paper, mat_inner, sides: int = 10):
    """Build pleated chochin drum with real open tear windows exposing inner EmberCore."""
    # (row_idx, col_idx) quads omitted on front (+Y ~ col 2), side (-X ~ col 5), and back (-Y ~ col 7)
    holes = {(1, 2), (2, 2), (1, 5), (2, 7)}
    profile = [(-0.69, 0.20), (-0.54, 0.246), (-0.40, 0.260), (-0.26, 0.246), (-0.12, 0.20)]
    phase = math.pi / sides  # half-step offset placing tear windows slightly off-center for organic look
    bm_out, bm_in = bmesh.new(), bmesh.new()
    o_rings, i_rings = [], []
    for z, rad in profile:
        o_rings.append([
            bm_out.verts.new(Vector((math.cos(phase + s / sides * math.tau) * rad,
                                     math.sin(phase + s / sides * math.tau) * rad, z)))
            for s in range(sides)
        ])
        ri = rad - 0.014
        i_rings.append([
            bm_in.verts.new(Vector((math.cos(phase + s / sides * math.tau) * ri,
                                    math.sin(phase + s / sides * math.tau) * ri, z)))
            for s in range(sides)
        ])
    for r in range(len(profile) - 1):
        for s in range(sides):
            if (r, s) in holes:
                continue
            sn = (s + 1) % sides
            bm_out.faces.new((o_rings[r][s], o_rings[r][sn], o_rings[r + 1][sn], o_rings[r + 1][s]))
            # Reverse winding on inner lining so interior faces seen through tear windows shade outward
            bm_in.faces.new((i_rings[r][sn], i_rings[r][s], i_rings[r + 1][s], i_rings[r + 1][sn]))
    bm_out.normal_update()
    bm_in.normal_update()
    for f in bm_out.faces:
        c = f.calc_center_median()
        if f.normal.x * c.x + f.normal.y * c.y < 0.0:
            f.normal_flip()
    for f in bm_in.faces:
        c = f.calc_center_median()
        if f.normal.x * c.x + f.normal.y * c.y > 0.0:
            f.normal_flip()
    for label, bm, mat in ((name, bm_out, mat_paper), (f"{name}_Inner", bm_in, mat_inner)):
        mesh = bpy.data.meshes.new(label)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(label, mesh)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(mat)


def _populate_torn_lantern(with_slack_cord: bool = False):
    m_wood = bas.make_mat("Chochin_Rim", "#2B2016", 0.88)
    m_paper = bas.make_mat("Chochin_Paper", "#D6CEBC", 0.82)
    m_rib = bas.make_mat("Chochin_Rib", "#8E8470", 0.88)
    m_inner = bas.make_mat("Chochin_VoidInside", "#0C0D12", 0.85)
    m_metal = bas.make_mat("Chochin_Wire", "#5D6475", 0.45, metallic=0.6)
    m_core = bas.make_mat("Chochin_Core", "#4A3A28", 0.72)

    if with_slack_cord:
        make_tube_chain(
            "SlackCord",
            [((0.0, 0.0, 0.72), 0.013), ((0.014, 0.008, 0.56), 0.013), ((0.006, 0.004, 0.40), 0.013),
             ((-0.012, -0.006, 0.24), 0.013), ((-0.005, -0.003, 0.10), 0.013), ((0.0, 0.0, 0.0), 0.013)],
            sides=4, mat=m_rib,
        )
    # Open wire U-arch bail hook (replaces solid hex puck)
    make_tube_chain(
        "BailArch",
        [((-0.055, 0.0, -0.058), 0.009), ((-0.045, 0.0, -0.012), 0.009),
         ((0.0, 0.0, 0.004), 0.009), ((0.045, 0.0, -0.012), 0.009), ((0.055, 0.0, -0.058), 0.009)],
        sides=4, mat=m_metal,
    )
    bas.make_cyl("TopRim", 0.215, 0.175, 0.072, 10, (0.0, 0.0, -0.09), mat=m_wood)
    bas.make_cyl("BotRim", 0.175, 0.215, 0.072, 10, (0.0, 0.0, -0.72), mat=m_wood)
    _make_cutout_lantern_drum("PaperDrum", m_paper, m_inner, sides=10)
    # Two outer bamboo hoops bracketing the tear zone cleanly without bridging across the holes
    for rz, rr in ((-0.54, 0.252), (-0.26, 0.252)):
        bas.make_cyl(f"Pleat_{rz:.2f}", rr, rr, 0.016, 10, (0.0, 0.0, rz), mat=m_rib)
    # Named internal core clearly visible through all 3 cutout tear windows for Phase-2 Ember glow
    bas.make_box("EmberCore", (0.16, 0.16, 0.26), (0.0, 0.0, -0.40), mat=m_core)


def build_matron_lantern(out_dir: str):
    bas.clear_scene()
    _populate_torn_lantern(with_slack_cord=False)
    return export_glb_to(out_dir, "matron_lantern.glb", keep_names=("EmberCore",))


def build_prop_torn_lantern(out_dir: str):
    bas.clear_scene()
    _populate_torn_lantern(with_slack_cord=True)
    return export_glb_to(out_dir, "prop_torn_lantern.glb", keep_names=("EmberCore",))


# ---------------------------------------------------------------------------
# 9–11. Empty House Realm Props (zero Z-fighting, outward splayed legs)
# ---------------------------------------------------------------------------
def build_prop_chabudai_table(out_dir: str):
    """Low Japanese dining table + 3 zabuton cushions + abandoned meal (~2.8 x 0.62 x 1.5 m)."""
    bas.clear_scene()
    m_dark = bas.make_mat("Table_WoodDark", "#2B2016", 0.84)
    m_mid = bas.make_mat("Table_WoodMid", "#4A3A28", 0.80)
    m_cush = bas.make_mat("Table_Cushion", "#7C7448", 0.92)
    m_trim = bas.make_mat("Table_CushionTrim", "#3A3624", 0.94)
    m_lacq = bas.make_mat("Table_Lacquer", "#1A1D28", 0.42)
    m_ceram = bas.make_mat("Table_Ceramic", "#A5A193", 0.56)
    m_spoil = bas.make_mat("Table_Spoiled", "#6A7342", 0.86)

    bas.make_box("TableTop", (2.80, 1.50, 0.11), (0.0, 0.0, 0.565), mat=m_dark, bevel=0.012)
    bas.make_box("TableInlay", (2.52, 1.24, 0.02), (0.0, 0.0, 0.618), mat=m_mid)
    bas.make_box("Apron", (2.34, 1.08, 0.10), (0.0, 0.0, 0.47), mat=m_mid)
    # Outward-splayed legs (/  \) grounded flush near z = 0.0
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bas.make_box(
                f"Leg_{sx}_{sy}", (0.14, 0.14, 0.52), (sx * 1.10, sy * 0.49, 0.270),
                (sy * 5.0, sx * -5.0, 0.0), mat=m_dark, taper_top=(1.18, 1.18),
            )
    for ci, (cx, cy, rot_z) in enumerate(((-0.68, 1.14, 14.0), (0.62, 1.16, -18.0), (-0.12, -1.14, 8.0))):
        bas.make_box(f"Cushion_{ci}", (0.76, 0.76, 0.095), (cx, cy, 0.048), (0.0, 0.0, rot_z), mat=m_cush, taper_top=(0.90, 0.90))
        bas.make_box(f"CushionPiping_{ci}", (0.79, 0.79, 0.024), (cx, cy, 0.042), (0.0, 0.0, rot_z), mat=m_trim)

    bas.make_cyl("BowlA", 0.09, 0.15, 0.095, 8, (-0.56, 0.22, 0.675), mat=m_lacq)
    bas.make_cyl("BowlB", 0.085, 0.14, 0.09, 8, (0.48, -0.18, 0.672), mat=m_lacq)
    bas.make_cyl("BowlSpoil", 0.11, 0.12, 0.02, 7, (-0.56, 0.22, 0.715), mat=m_spoil)
    bas.make_cyl("Plate", 0.17, 0.22, 0.032, 8, (0.04, 0.06, 0.642), mat=m_ceram)
    bas.make_sphere("SpoilMound", (0.14, 0.11, 0.045), (0.04, 0.06, 0.665), segs=6, rings=4, mat=m_spoil, smooth=False)
    bas.make_cyl("TippedCup", 0.055, 0.068, 0.11, 7, (0.78, 0.30, 0.692), (84.0, 0.0, 36.0), mat=m_ceram)
    # Pale ivory/ceramic chopsticks for clear contrast against dark timber inlay
    bas.make_box("ChopstickA", (0.014, 0.29, 0.012), (-0.28, 0.34, 0.635), (0.0, 0.0, 22.0), mat=m_ceram)
    bas.make_box("ChopstickB", (0.014, 0.29, 0.012), (-0.24, 0.33, 0.635), (0.0, 0.0, 34.0), mat=m_ceram)
    return export_glb_to(out_dir, "prop_chabudai_table.glb")


def build_prop_shoji_wall(out_dir: str):
    """Empty House perimeter ajar sliding shoji wall (~11.6 x 4.6 x 0.46 m, +Y inward).

    Includes 4 stacked pale Noh masks inside the central ajar vertical seam; only mask #2
    has dim pale-cyan tear strips (emit 0.65) to keep #8CF5FF boss telegraphs readable.
    """
    bas.clear_scene()
    m_timber = bas.make_mat("EH_Timber", "#2B2016", 0.90)
    m_wood = bas.make_mat("EH_WoodMid", "#4A3A28", 0.86)
    m_plaster = bas.make_mat("EH_Plaster", "#7C7448", 0.90)
    m_paper = bas.make_mat("EH_Washi", "#B8AD7F", 0.80, emit_hex="#9E9158", emit_strength=0.14)
    m_ink = bas.make_mat("EH_VoidInk", "#0B0B0D", 0.38)
    m_bone = bas.make_mat("EH_MaskBone", "#8E8A7E", 0.72)
    m_nail = bas.make_mat("EH_Nail", "#5D6475", 0.45, metallic=0.6)
    m_dim_cyan = bas.make_mat("EH_DimCyan", "#8CF5FF", 0.25, emit_hex="#8CF5FF", emit_strength=0.65)

    # Non-overlapping butt joints between Posts (+-5.36 inner faces) and Lintel/Sill (no Z-fighting)
    bas.make_box("TopLintel", (10.72, 0.46, 0.44), (0.0, 0.0, 4.38), mat=m_timber)
    bas.make_box("BotSill", (10.72, 0.46, 0.16), (0.0, 0.0, 0.08), mat=m_timber)
    for sx in (-1.0, 1.0):
        bas.make_box(f"Post_{sx}", (0.44, 0.46, 4.60), (sx * 5.58, 0.0, 2.30), mat=m_timber)

    for sx in (-1.0, 1.0):
        cx, cy = sx * 2.86, sx * 0.07
        bas.make_box(f"DoorKick_{sx}", (4.86, 0.10, 1.14), (cx, cy, 0.76), mat=m_plaster)
        bas.make_box(f"DoorPaper_{sx}", (4.86, 0.05, 2.66), (cx, cy, 2.72), mat=m_paper)
        for ox in (-2.50, 2.50):
            bas.make_box(f"Stile_{sx}_{ox}", (0.14, 0.15, 4.04), (cx + ox, cy, 2.18), mat=m_wood)
        # Butt flush inside Stiles (width 4.86, zero corner Z-fighting)
        for rz in (0.20, 1.36, 4.10):
            bas.make_box(f"Rail_{sx}_{rz}", (4.86, 0.15, 0.13), (cx, cy, rz), mat=m_wood)
        for vx in (-1.26, 0.0, 1.26):
            bas.make_box(f"LatV_{sx}_{vx}", (0.055, 0.085, 2.62), (cx + vx, cy, 2.72), mat=m_wood)
        for hz in (2.05, 2.74, 3.42):
            bas.make_box(f"LatH_{sx}_{hz}", (4.84, 0.075, 0.055), (cx, cy, hz), mat=m_wood)

    bas.make_box("VoidGapBack", (0.78, 0.10, 4.02), (0.0, -0.22, 2.18), mat=m_ink)
    for mi, (mx, mz, rz) in enumerate(((-0.04, 0.96, 8.0), (0.05, 1.78, -6.0), (-0.03, 2.58, 10.0), (0.04, 3.36, -9.0))):
        _add_mini_mask(
            f"GapMask_{mi}", (mx, -0.02, mz), (0.0, 0.0, rz), 1.12,
            m_bone, m_ink, m_nail, cyan_mat=m_dim_cyan if mi == 2 else None, grid=3,
        )

    # Track-hugging perimeter ink tendrils (stay flush inside TopLintel y <= 0.23, zero float shadow)
    for di, (dx, dz, h, up) in enumerate((
        (-3.6, 3.70, 0.96, False), (-1.1, 3.84, 0.68, False),
        (2.4, 3.64, 1.08, False), (4.3, 3.86, 0.64, False),
        (-4.2, 0.56, 0.80, True), (3.1, 0.62, 0.92, True),
    )):
        ty = 0.140 if dx > 0.0 else 0.008
        r_bot, r_top = (0.072, 0.012) if up else (0.012, 0.072)
        bas.make_cyl(f"InkTendril_{di}", r_bot, r_top, h, 4, (dx, ty, dz), mat=m_ink)
    return export_glb_to(out_dir, "prop_shoji_wall.glb")


def build_prop_blackened_frame(out_dir: str):
    """Broken, ink-obliterated family portrait frame (~0.78 x 0.96 m; +Y front, -X screen-right)."""
    bas.clear_scene()
    m_wood = bas.make_mat("Frame_Wood", "#2B2016", 0.88)
    m_paper = bas.make_mat("Frame_Paper", "#9E9158", 0.86)
    m_ink = bas.make_mat("Frame_Ink", "#0B0B0D", 0.30)
    m_glass = bas.make_mat("Frame_Glass", "#B8C4D4", 0.08, metallic=0.35)

    # Non-overlapping butt joints on unbroken corners (no coplanar Z-fighting)
    for sx in (-1.0, 1.0):
        bas.make_box(f"RailV_{sx}", (0.075, 0.055, 0.96), (sx * 0.35, 0.0, 0.0), mat=m_wood)
    bas.make_box("RailBot", (0.625, 0.055, 0.075), (0.0, 0.0, -0.44), mat=m_wood)
    # Broken corner sits on -X (viewer's TOP-RIGHT in Front view)
    bas.make_box("RailTopUnbroken", (0.435, 0.055, 0.075), (0.095, 0.0, 0.44), mat=m_wood)
    bas.make_box("RailTopBroken_R", (0.215, 0.052, 0.070), (-0.215, 0.006, 0.405), (0.0, -16.0, 0.0), mat=m_wood)
    bas.make_box("Backing", (0.625, 0.020, 0.81), (0.0, -0.012, 0.0), mat=m_paper)

    # Flat jagged ink splatter & streaks strictly inside frame recess (y <= 0.014, z >= -0.39)
    bas.make_sphere("InkBlobMain", (0.19, 0.007, 0.21), (0.0, 0.004, 0.06), segs=7, rings=5, mat=m_ink, smooth=False)
    for si, (sw, sh, sx, sz, ry) in enumerate((
        (0.40, 0.075, 0.02, 0.14, 28.0), (0.36, 0.065, -0.04, -0.02, -24.0),
        (0.28, 0.045, -0.08, 0.19, -46.0), (0.26, 0.042, 0.10, -0.08, 42.0),
    )):
        bas.make_box(f"InkSlash_{si}", (sw, 0.007, sh), (sx, 0.006 + si * 0.0006, sz), (0.0, ry, 0.0), mat=m_ink)
    for di, (dx, top_z, bot_z) in enumerate(((-0.11, -0.02, -0.32), (0.02, 0.00, -0.385), (0.13, -0.04, -0.28))):
        h = top_z - bot_z
        bas.make_box(
            f"InkDrip_{di}", (0.044, 0.006, h), (dx, 0.007, (top_z + bot_z) * 0.5),
            (0.0, 180.0, 0.0), mat=m_ink, taper_top=(0.24, 1.0),
        )

    # Sharp triangular wedge glass shards tucked cleanly in outer corners clear of ink
    def add_shard(name, p0, p1, p2, y_front=0.015, thick=0.005):
        bm = bmesh.new()
        f = [bm.verts.new(Vector((p[0], y_front, p[1]))) for p in (p0, p1, p2)]
        b = [bm.verts.new(Vector((p[0], y_front - thick, p[1]))) for p in (p0, p1, p2)]
        bm.faces.new(f)
        bm.faces.new(list(reversed(b)))
        for i in range(3):
            in_ = (i + 1) % 3
            bm.faces.new((f[i], f[in_], b[in_], b[i]))
        bas.link_bm(name, bm, m_glass, smooth=False)

    add_shard("GlassShard_TL", (0.31, 0.40), (0.15, 0.40), (0.31, 0.21))
    add_shard("GlassShard_BR", (-0.31, -0.40), (-0.13, -0.40), (-0.31, -0.20))
    add_shard("GlassShard_TR", (-0.31, 0.36), (-0.21, 0.36), (-0.31, 0.25))
    return export_glb_to(out_dir, "prop_blackened_frame.glb")


BUILDERS = {
    "tsukikage": build_tsukikage,
    "matron_body": build_matron_body,
    "matron_mask_weeping": build_matron_mask_weeping,
    "matron_mask_smiling": build_matron_mask_smiling,
    "matron_mask_child": build_matron_mask_child,
    "matron_rib": build_matron_rib,
    "matron_rib_left": build_matron_rib_left,
    "matron_hearth": build_matron_hearth,
    "matron_lantern": build_matron_lantern,
    "prop_chabudai_table": build_prop_chabudai_table,
    "prop_shoji_wall": build_prop_shoji_wall,
    "prop_torn_lantern": build_prop_torn_lantern,
    "prop_blackened_frame": build_prop_blackened_frame,
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description="Build Moonsever MS-30/MS-31 3D assets headlessly.")
    parser.add_argument("--out-dir", default=os.path.join(REPO_ROOT, "assets", "models"),
                        help="Destination folder for exported .glb assets.")
    parser.add_argument("--only", default="",
                        help="Comma-separated list of asset stems to build (default: all 12).")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    if args.only.strip():
        selected = [s.strip() for s in args.only.split(",") if s.strip()]
        unknown = [s for s in selected if s not in BUILDERS]
        if unknown:
            raise SystemExit(f"Unknown asset stem(s): {', '.join(unknown)}. Valid: {', '.join(BUILDERS)}")
    else:
        selected = list(BUILDERS.keys())

    results = [BUILDERS[stem](out_dir) for stem in selected]
    total_tris = sum(r["tris"] for r in results)
    print(f"[DONE] Exported {len(results)} .glb asset(s) ({total_tris} total tris) to {out_dir}")


if __name__ == "__main__":
    main()
