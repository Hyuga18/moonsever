"""Offline headless Blender 5.3.0 turntable preview contact-sheet renderer.

No Blender MCP is used. Renders 2x2 multi-angle PNG contact sheets (Front, Side,
Back, 3/4 — plus specialized Top-Down Spine & Guard Close-Ups for tsukikage.glb
and an assembled boss sheet via --composite-matron) using Cycles CPU.

Note on Matron left ribs: preview mirrors matron_rib.glb with scale (-1, 1, 1);
when wiring in Godot 4 verify spatial_toon_cel.gdshader backface culling or bake
a positive-scale mirrored mesh variant if outlines invert.

Usage:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python-exit-code 1 --python tools/render_previews.py -- \
        --in-dir /path/to/glbs --out-dir /path/to/previews --composite-matron
"""

import argparse
import math
import os
import sys
import tempfile

sys.dont_write_bytecode = True

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from build_ms30_assets import MATRON_LANTERN_MOUNTS  # noqa: E402


def _clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _configure_render(res: int, samples: int, bg_rgb=(0.095, 0.110, 0.145)):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.cycles.diffuse_bounces = 1
    scene.cycles.glossy_bounces = 1
    scene.cycles.transmission_bounces = 0
    scene.cycles.transparent_max_bounces = 1
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    if bpy.app.version < (5, 0, 0):
        world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes.get("Background") if nt is not None else None
    if bg is not None:
        bg.inputs["Color"].default_value = (bg_rgb[0], bg_rgb[1], bg_rgb[2], 1.0)
        bg.inputs["Strength"].default_value = 0.85


def _add_sun(name: str, rot_deg: tuple[float, float, float], energy: float, color=(1.0, 1.0, 1.0)):
    data = bpy.data.lights.new(name, type="SUN")
    data.energy = energy
    data.color = color
    data.angle = math.radians(6.0)
    obj = bpy.data.objects.new(name, data)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    bpy.context.collection.objects.link(obj)
    return obj


def _setup_lights():
    _add_sun("KeySun", (-42.0, 18.0, -32.0), 2.8, (1.0, 0.98, 0.94))
    _add_sun("RimSun", (38.0, -16.0, 148.0), 1.35, (0.62, 0.72, 1.0))
    _add_sun("FillSun", (-24.0, -28.0, 128.0), 0.75, (0.78, 0.84, 0.96))


def _scene_bounds(objs):
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    found = False
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in objs:
        if obj.type != "MESH":
            continue
        eo = obj.evaluated_get(deps)
        mesh = eo.to_mesh()
        for v in mesh.vertices:
            wp = eo.matrix_world @ v.co
            min_v.x = min(min_v.x, wp.x)
            min_v.y = min(min_v.y, wp.y)
            min_v.z = min(min_v.z, wp.z)
            max_v.x = max(max_v.x, wp.x)
            max_v.y = max(max_v.y, wp.y)
            max_v.z = max(max_v.z, wp.z)
            found = True
        eo.to_mesh_clear()
    if not found:
        raise ValueError("Cannot compute preview bounds: imported GLB contains no mesh vertices.")
    return min_v, max_v, (min_v + max_v) * 0.5, max_v - min_v


def _add_ground_disc(z_level: float, radius: float):
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, radius=radius, segments=24)
    mesh = bpy.data.meshes.new("GroundDisc")
    bm.to_mesh(mesh)
    bm.free()
    mat = bpy.data.materials.new("GroundMat")
    if bpy.app.version < (5, 0, 0):
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree is not None else None
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (0.065, 0.075, 0.098, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.95
    obj = bpy.data.objects.new("GroundDisc", mesh)
    obj.location = (0.0, 0.0, z_level - 0.002)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def _make_camera():
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def _render_tile(cam_obj, pos, target, ortho_scale=None, roll_euler=None, lens=45.0, tmp_path="") -> np.ndarray:
    cam_obj.location = Vector(pos)
    if roll_euler is not None:
        cam_obj.rotation_euler = roll_euler
    else:
        direction = Vector(target) - Vector(pos)
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler("XYZ")
    if ortho_scale is not None:
        cam_obj.data.type = "ORTHO"
        cam_obj.data.ortho_scale = ortho_scale
    else:
        cam_obj.data.type = "PERSP"
        cam_obj.data.lens = lens
    cam_obj.data.clip_start = 0.01
    cam_obj.data.clip_end = 500.0
    bpy.context.scene.render.filepath = tmp_path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(tmp_path, check_existing=False)
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape((h, w, 4))


def _save_2x2(tiles, out_path: str):
    """Compose [top_left, top_right, bottom_left, bottom_right] into a crisp 2x2 PNG."""
    h, w, _ = tiles[0].shape
    pad = 4
    out = np.zeros((h * 2 + pad, w * 2 + pad, 4), dtype=np.float32)
    out[:, :, :3] = 0.08
    out[:, :, 3] = 1.0
    # Blender image buffers are bottom-up (row 0 = bottom edge)
    out[h + pad:, :w, :] = tiles[0]
    out[h + pad:, w + pad:, :] = tiles[1]
    out[:h, :w, :] = tiles[2]
    out[:h, w + pad:, :] = tiles[3]
    out_img = bpy.data.images.new("Sheet", width=w * 2 + pad, height=h * 2 + pad, alpha=False)
    out_img.pixels.foreach_set(out.ravel())
    out_img.filepath_raw = out_path
    out_img.file_format = "PNG"
    out_img.save()
    bpy.data.images.remove(out_img)


def _render_turntable_4(cam, center: Vector, span: float, out_path: str, tmp_path: str,
                        ortho_pad: float = 1.22, hero_vec=(0.68, 0.78, 0.34), hero_dist: float = 1.95, lens: float = 42.0):
    """Shared Front (+Y) / Right Side (+X) / Back (-Y) / 3/4 Hero 2x2 sheet helper."""
    dist = span * 2.2
    ortho = span * ortho_pad
    t_front = _render_tile(cam, center + Vector((0.0, dist, 0.0)), center, ortho_scale=ortho, tmp_path=tmp_path)
    t_side = _render_tile(cam, center + Vector((dist, 0.0, 0.0)), center, ortho_scale=ortho, tmp_path=tmp_path)
    t_back = _render_tile(cam, center + Vector((0.0, -dist, 0.0)), center, ortho_scale=ortho, tmp_path=tmp_path)
    hero_dir = Vector(hero_vec).normalized()
    t_34 = _render_tile(cam, center + hero_dir * (span * hero_dist), center, lens=lens, tmp_path=tmp_path)
    _save_2x2([t_front, t_side, t_back, t_34], out_path)


def _import_glb(path: str, name_prefix: str = ""):
    before = set(bpy.context.collection.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.context.collection.objects if o not in before]
    if not added:
        raise ValueError(f"Imported GLB contained no objects: {path}")
    root = bpy.data.objects.new(name_prefix or os.path.basename(path), None)
    bpy.context.collection.objects.link(root)
    for o in added:
        if o.parent is None:
            o.parent = root
    return root, added


def _instance_template(template_root, template_objs, name_prefix: str):
    """Duplicate an imported GLB hierarchy sharing mesh datablocks (avoids repeat glTF I/O)."""
    root = bpy.data.objects.new(name_prefix, None)
    bpy.context.collection.objects.link(root)
    mapping = {template_root: root}
    clones = []
    for o in template_objs:
        c = o.copy()
        c.name = f"{name_prefix}_{o.name}"
        bpy.context.collection.objects.link(c)
        mapping[o] = c
        clones.append(c)
    for o, c in zip(template_objs, clones):
        c.parent = mapping.get(o.parent, root)
        c.matrix_local = o.matrix_local.copy()
    return root, clones


def render_single_glb(glb_path: str, out_path: str, tile_res: int, samples: int, tmp_path: str):
    stem = os.path.splitext(os.path.basename(glb_path))[0]
    _clear_scene()
    bg = (0.58, 0.60, 0.65) if stem == "tsukikage" else (0.11, 0.125, 0.165)
    _configure_render(tile_res, samples, bg_rgb=bg)
    _setup_lights()
    _, added = _import_glb(glb_path, stem)
    min_v, _, center, size = _scene_bounds(added)
    cam = _make_camera()

    if stem == "tsukikage":
        # Blade (+Y) points screen-LEFT in BOTH Full Side (TL) and Top-Down Spine (BL).
        full_scale = max(size.y, size.z) * 1.15
        t_side = _render_tile(
            cam, (center.x - 2.5, center.y, center.z), center,
            ortho_scale=full_scale, tmp_path=tmp_path,
        )
        guard_c = Vector((0.0, -0.10, -0.005))
        t_guard = _render_tile(
            cam, (-1.8, guard_c.y, guard_c.z), guard_c,
            ortho_scale=0.52, tmp_path=tmp_path,
        )
        # roll = -90 deg around Z sends camera +X (screen-right) to -Y (hilt), so blade +Y is screen-LEFT
        t_spine = _render_tile(
            cam, (0.0, center.y, center.z + 2.5), center,
            ortho_scale=full_scale, roll_euler=Euler((0.0, 0.0, -math.pi * 0.5), "XYZ"),
            tmp_path=tmp_path,
        )
        t_34 = _render_tile(
            cam, (-0.36, 0.24, 0.16), Vector((0.0, -0.04, 0.0)),
            lens=52.0, tmp_path=tmp_path,
        )
        _save_2x2([t_side, t_guard, t_spine, t_34], out_path)
    else:
        span = max(size.x, size.y, size.z, 0.25)
        if abs(min_v.z) < 0.08:
            _add_ground_disc(min_v.z, max(size.x, size.y) * 0.95 + 0.5)
        _render_turntable_4(cam, center, span, out_path, tmp_path)

    print(f"[PREVIEW] {os.path.basename(out_path):34s} ({tile_res*2+4}x{tile_res*2+4})")


def render_composite_matron(in_dir: str, out_path: str, tile_res: int, samples: int, tmp_path: str):
    """Assemble full Hundred-Mask Matron (body + 6 ribs + hearth + 3 lanterns + 6 arc masks)."""
    req = [
        "matron_body.glb", "matron_rib.glb", "matron_hearth.glb",
        "matron_lantern.glb", "matron_mask_weeping.glb",
        "matron_mask_smiling.glb", "matron_mask_child.glb",
    ]
    missing = [f for f in req if not os.path.exists(os.path.join(in_dir, f))]
    if missing:
        raise SystemExit(f"--composite-matron missing required file(s): {', '.join(missing)}")

    _clear_scene()
    _configure_render(tile_res, samples, bg_rgb=(0.11, 0.125, 0.165))
    _setup_lights()

    all_objs = []
    _, b_add = _import_glb(os.path.join(in_dir, "matron_body.glb"), "Body")
    all_objs.extend(b_add)

    h_root, h_add = _import_glb(os.path.join(in_dir, "matron_hearth.glb"), "Hearth")
    h_root.location = (0.0, 0.34, 2.48)
    all_objs.extend(h_add)

    # Import reusable parts once, then share mesh datablocks across instances
    rib_r_tpl = _import_glb(os.path.join(in_dir, "matron_rib.glb"), "Rib_0")
    rib_l_path = os.path.join(in_dir, "matron_rib_left.glb")
    rib_l_tpl = _import_glb(rib_l_path, "Rib_3") if os.path.exists(rib_l_path) else None
    for i in range(6):
        side = 1.0 if i < 3 else -1.0
        row = i % 3
        if side > 0.0:
            r_root, r_add = rib_r_tpl if i == 0 else _instance_template(rib_r_tpl[0], rib_r_tpl[1], f"Rib_{i}")
        elif rib_l_tpl is not None:
            r_root, r_add = rib_l_tpl if i == 3 else _instance_template(rib_l_tpl[0], rib_l_tpl[1], f"Rib_{i}")
        else:
            r_root, r_add = _instance_template(rib_r_tpl[0], rib_r_tpl[1], f"Rib_{i}")
            r_root.scale = (-1.0, 1.0, 1.0)
        r_root.location = (side * 0.92, -0.44, 2.22 + row * 0.72)
        r_root.rotation_euler = (0.0, 0.0, math.radians(-side * 26.0))
        all_objs.extend(r_add)

    lant_tpl = _import_glb(os.path.join(in_dir, "matron_lantern.glb"), "Lantern_0")
    for li, lpos in enumerate(MATRON_LANTERN_MOUNTS):
        l_root, l_add = lant_tpl if li == 0 else _instance_template(lant_tpl[0], lant_tpl[1], f"Lantern_{li}")
        l_root.location = lpos
        all_objs.extend(l_add)

    mask_files = ["matron_mask_weeping.glb", "matron_mask_smiling.glb", "matron_mask_child.glb"]
    mask_tpls = [_import_glb(os.path.join(in_dir, mf), f"ArcMask_{k}") for k, mf in enumerate(mask_files)]
    arc_r = 2.05
    for mi in range(6):
        ang = math.radians(-74.0 + (mi / 5.0) * 148.0)
        k = mi % 3
        m_root, m_add = mask_tpls[k] if mi < 3 else _instance_template(mask_tpls[k][0], mask_tpls[k][1], f"ArcMask_{mi}")
        m_root.location = (math.sin(ang) * arc_r, math.cos(ang) * arc_r, 1.48 + (mi % 2) * 0.46)
        m_root.rotation_euler = (0.0, 0.0, -ang)
        all_objs.extend(m_add)

    bpy.context.view_layer.update()
    min_v, _, center, size = _scene_bounds(all_objs)
    _add_ground_disc(min_v.z, 4.2)
    cam = _make_camera()
    _render_turntable_4(
        cam, center, max(size.x, size.y, size.z), out_path, tmp_path,
        ortho_pad=1.18, hero_vec=(0.58, 0.80, 0.24), hero_dist=1.85, lens=40.0,
    )
    print(f"[PREVIEW] {os.path.basename(out_path):34s} ({tile_res*2+4}x{tile_res*2+4})")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description="Render 2x2 turntable preview PNGs for .glb assets.")
    parser.add_argument("--in-dir", required=True, help="Folder containing .glb files.")
    parser.add_argument("--out-dir", required=True, help="Folder for output preview PNGs.")
    parser.add_argument("--only", default="", help="Optional comma-separated stems to render.")
    parser.add_argument("--tile-res", type=int, default=384, help="Per-view tile size (64..2048 px).")
    parser.add_argument("--samples", type=int, default=12, help="Cycles CPU samples per view (1..256).")
    parser.add_argument("--composite-matron", action="store_true", help="Also render assembled Matron boss.")
    args = parser.parse_args(argv)
    if not (64 <= args.tile_res <= 2048):
        raise SystemExit(f"--tile-res must be in 64..2048, got {args.tile_res}")
    if not (1 <= args.samples <= 256):
        raise SystemExit(f"--samples must be in 1..256, got {args.samples}")
    return args


def main():
    args = parse_args()
    in_dir = os.path.abspath(args.in_dir)
    out_dir = os.path.abspath(args.out_dir)
    if not os.path.isdir(in_dir):
        raise SystemExit(f"--in-dir does not exist or is not a directory: {in_dir}")
    os.makedirs(out_dir, exist_ok=True)

    available = {
        os.path.splitext(fn)[0]: os.path.join(in_dir, fn)
        for fn in sorted(os.listdir(in_dir))
        if fn.lower().endswith(".glb") and os.path.isfile(os.path.join(in_dir, fn))
    }
    if args.only.strip():
        requested = [s.strip() for s in args.only.split(",") if s.strip()]
        unknown = [s for s in requested if s not in available]
        if unknown:
            raise SystemExit(f"Unknown --only stem(s): {', '.join(unknown)}. Found: {', '.join(sorted(available))}")
        glb_paths = [available[s] for s in requested]
    else:
        glb_paths = list(available.values())
    if not glb_paths and not args.composite_matron:
        raise SystemExit(f"No .glb files found in {in_dir}")

    with tempfile.TemporaryDirectory(prefix="moonsever_preview_") as tmp_dir:
        tmp_path = os.path.join(tmp_dir, "tile.png")
        for glb_path in glb_paths:
            stem = os.path.splitext(os.path.basename(glb_path))[0]
            render_single_glb(glb_path, os.path.join(out_dir, f"preview_{stem}.png"), args.tile_res, args.samples, tmp_path)
        if args.composite_matron:
            comp_res = max(args.tile_res, 512)
            render_composite_matron(in_dir, os.path.join(out_dir, "preview_matron_assembled.png"), comp_res, max(args.samples, 16), tmp_path)
    print(f"[DONE] Saved preview contact sheets to {out_dir}")


if __name__ == "__main__":
    main()
