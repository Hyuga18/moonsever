class_name YugureField
extends Node3D

const FIELD_SIZE: float = 200.0
const FIELD_HALF: float = 100.0
const GRID_RES: int = 101
const CELL_SIZE: float = 2.0
const GRASS_COUNT: int = 20000

const BOSS_SQUARE_CENTER := Vector2(0.0, 0.0)
const BOSS_SQUARE_RADIUS: float = 15.0
const RUIN_CENTER := Vector2(-22.0, 18.0)
const DEFAULT_PLAYER_SPAWN := Vector2(0.0, 34.0)

const _GRASS_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.11, 0.14, 0.20);
uniform vec3 tip_color : source_color = vec3(0.62, 0.68, 0.78);
uniform float wind_speed = 1.7;
uniform float wind_strength = 0.22;

varying float v_tip;

void vertex() {
	v_tip = UV.y;
	vec2 world_xz = MODEL_MATRIX[3].xz;
	float phase = TIME * wind_speed + world_xz.x * 0.17 + world_xz.y * 0.13;
	float gust = sin(phase) + 0.35 * sin(phase * 2.3 + world_xz.x * 0.09);
	float bend = UV.y * UV.y * wind_strength * gust;
	mat2 inv_xz = inverse(mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz));
	VERTEX.xz += inv_xz * vec2(bend, bend * 0.45);
}

void fragment() {
	ALBEDO = mix(base_color, tip_color, smoothstep(0.0, 1.0, v_tip));
	ROUGHNESS = 0.85;
}
"""

var nest_points: Array[Vector2] = []
var boss_square: Dictionary = {"center": BOSS_SQUARE_CENTER, "radius": BOSS_SQUARE_RADIUS}
var player_spawn: Vector2 = DEFAULT_PLAYER_SPAWN
var breakables: Breakables
var grass_mesh: MultiMeshInstance3D

var _generated_root: Node3D


static func height_at(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return 0.0
	var raw: float = sin(x * 0.055) * cos(z * 0.048) * 2.1 + sin((x + z) * 0.032) * 1.1
	var p := Vector2(x, z)
	var boss_blend: float = smoothstep(BOSS_SQUARE_RADIUS + 2.0, BOSS_SQUARE_RADIUS + 13.0, p.distance_to(BOSS_SQUARE_CENTER))
	var ruin_blend: float = smoothstep(10.5, 18.0, p.distance_to(RUIN_CENTER))
	return raw * boss_blend * ruin_blend


static func compute_nest_points(seed_value: int) -> Array[Vector2]:
	var rng := SeededRng.new(seed_value)
	var out: Array[Vector2] = []
	var base_angle: float = rng.next_float() * TAU
	var sector_span: float = TAU / float(Tuning.NESTS_COUNT)
	var min_spawn_dist: float = Tuning.NESTS_WAKE_DIST + 8.0

	for i: int in range(Tuning.NESTS_COUNT):
		var chosen := Vector2.ZERO
		var found: bool = false
		for _attempt: int in range(20):
			var angle: float = base_angle + (float(i) + 0.15 + rng.next_float() * 0.7) * sector_span
			var radius: float = lerpf(44.0, 76.0, rng.next_float())
			var cand := Vector2(cos(angle) * radius, sin(angle) * radius)
			if absf(cand.x) > FIELD_HALF - 14.0 or absf(cand.y) > FIELD_HALF - 14.0:
				continue
			if cand.distance_to(DEFAULT_PLAYER_SPAWN) < min_spawn_dist:
				continue
			if cand.distance_to(RUIN_CENTER) < 18.0:
				continue
			chosen = cand
			found = true
			break
		if not found:
			var fallback_angle: float = float(i) * sector_span - PI * 0.5
			chosen = Vector2(cos(fallback_angle) * 62.0, sin(fallback_angle) * 62.0)
			if chosen.distance_to(DEFAULT_PLAYER_SPAWN) < min_spawn_dist:
				chosen = Vector2(cos(fallback_angle + 0.6) * 76.0, sin(fallback_angle + 0.6) * 76.0)
		out.append(chosen)
	return out


func build(seed_value: int) -> Dictionary:
	if is_instance_valid(_generated_root):
		if _generated_root.get_parent() == self:
			remove_child(_generated_root)
		_generated_root.queue_free()
	_generated_root = Node3D.new()
	_generated_root.name = "Generated"
	add_child(_generated_root)

	breakables = get_node_or_null("Breakables") as Breakables
	if breakables == null:
		breakables = Breakables.new()
		breakables.name = "Breakables"
		add_child(breakables)
	else:
		breakables.clear_all()

	nest_points = compute_nest_points(seed_value)
	boss_square = {"center": BOSS_SQUARE_CENTER, "radius": BOSS_SQUARE_RADIUS}
	player_spawn = DEFAULT_PLAYER_SPAWN

	_build_terrain()
	_build_perimeter_walls()
	_build_boss_square()
	_build_ruin_island()
	_build_spawn_approach_props()
	_build_grass(seed_value)

	return {
		"nest_points": nest_points,
		"boss_square": boss_square,
		"player_spawn": player_spawn,
	}


func _build_terrain() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	_generated_root.add_child(body)

	var vert_count: int = GRID_RES * GRID_RES
	var heights := PackedFloat32Array()
	heights.resize(vert_count)
	var verts := PackedVector3Array()
	verts.resize(vert_count)
	var normals := PackedVector3Array()
	normals.resize(vert_count)
	var colors := PackedColorArray()
	colors.resize(vert_count)

	var col_field := Color(0.16, 0.19, 0.24, 1.0)
	var col_hill := Color(0.21, 0.24, 0.30, 1.0)
	var col_stone := Color(0.28, 0.30, 0.35, 1.0)
	var col_ruin := Color(0.24, 0.22, 0.21, 1.0)

	for iz: int in range(GRID_RES):
		var z: float = -FIELD_HALF + float(iz) * CELL_SIZE
		for ix: int in range(GRID_RES):
			var x: float = -FIELD_HALF + float(ix) * CELL_SIZE
			var idx: int = iz * GRID_RES + ix
			var y: float = height_at(x, z)
			heights[idx] = y
			verts[idx] = Vector3(x, y, z)

			var dx: float = height_at(x + 0.5, z) - height_at(x - 0.5, z)
			var dz: float = height_at(x, z + 0.5) - height_at(x, z - 0.5)
			normals[idx] = Vector3(-dx, 1.0, -dz).normalized()

			var p := Vector2(x, z)
			var c: Color = col_field.lerp(col_hill, clampf((y + 2.5) / 5.0, 0.0, 1.0))
			var boss_t: float = 1.0 - smoothstep(BOSS_SQUARE_RADIUS - 1.0, BOSS_SQUARE_RADIUS + 2.0, p.distance_to(BOSS_SQUARE_CENTER))
			c = c.lerp(col_stone, boss_t)
			var ruin_t: float = 1.0 - smoothstep(7.0, 11.5, p.distance_to(RUIN_CENTER))
			c = c.lerp(col_ruin, ruin_t)
			colors[idx] = c

	var quads: int = (GRID_RES - 1) * (GRID_RES - 1)
	var indices := PackedInt32Array()
	indices.resize(quads * 6)
	var cursor: int = 0
	for iz: int in range(GRID_RES - 1):
		for ix: int in range(GRID_RES - 1):
			var tl: int = iz * GRID_RES + ix
			var tr: int = tl + 1
			var bl: int = tl + GRID_RES
			var br: int = bl + 1
			indices[cursor] = tl
			indices[cursor + 1] = tr
			indices[cursor + 2] = br
			indices[cursor + 3] = tl
			indices[cursor + 4] = br
			indices[cursor + 5] = bl
			cursor += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)

	var hm := HeightMapShape3D.new()
	hm.map_width = GRID_RES
	hm.map_depth = GRID_RES
	hm.map_data = heights

	var col := CollisionShape3D.new()
	col.name = "TerrainCollider"
	col.shape = hm
	col.scale = Vector3(CELL_SIZE, 1.0, CELL_SIZE)
	body.add_child(col)


func _build_perimeter_walls() -> void:
	var wall_body := StaticBody3D.new()
	wall_body.name = "PerimeterWalls"
	wall_body.collision_layer = Tuning.LAYER_WORLD
	wall_body.collision_mask = 0
	_generated_root.add_child(wall_body)

	var specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 6.0, -FIELD_HALF), "size": Vector3(FIELD_SIZE, 18.0, 2.0)},
		{"pos": Vector3(0.0, 6.0, FIELD_HALF), "size": Vector3(FIELD_SIZE, 18.0, 2.0)},
		{"pos": Vector3(-FIELD_HALF, 6.0, 0.0), "size": Vector3(2.0, 18.0, FIELD_SIZE)},
		{"pos": Vector3(FIELD_HALF, 6.0, 0.0), "size": Vector3(2.0, 18.0, FIELD_SIZE)},
	]
	for spec: Dictionary in specs:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec["size"] as Vector3
		col.shape = box
		col.position = spec["pos"] as Vector3
		wall_body.add_child(col)


func _build_boss_square() -> void:
	var root := Node3D.new()
	root.name = "BossSquare"
	_generated_root.add_child(root)

	var curb_mat: Material = CelMaterials.make_cel(Color(0.29, 0.31, 0.37, 1.0), Color.BLACK, 0.0, 0.0, false)
	if curb_mat == null:
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color(0.38, 0.40, 0.46, 1.0)
		cm.roughness = 0.9
		curb_mat = cm

	var post_mat: Material = CelMaterials.make_cel(Color(0.18, 0.14, 0.12, 1.0), Color.BLACK, 0.0, 0.016, true)
	if post_mat == null:
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.20, 0.16, 0.15, 1.0)
		pm.roughness = 0.88
		post_mat = pm

	var mask_mat: Material = CelMaterials.make_cel(Color(0.86, 0.83, 0.76, 1.0), Color(0.75, 0.72, 0.68, 1.0), 0.35, 0.014, true)
	if mask_mat == null:
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.88, 0.86, 0.82, 1.0)
		mm.emission_enabled = true
		mm.emission = Color(0.75, 0.72, 0.68, 1.0)
		mm.emission_energy_multiplier = 0.45
		mask_mat = mm

	var ring_count: int = 16
	for i: int in range(ring_count):
		var angle: float = float(i) * TAU / float(ring_count)
		var pos := Vector3(cos(angle) * BOSS_SQUARE_RADIUS, 0.0, sin(angle) * BOSS_SQUARE_RADIUS)
		var rot_y: float = -angle + PI * 0.5

		# Low curb block marking the 30 m diameter circle
		var curb := MeshInstance3D.new()
		var curb_box := BoxMesh.new()
		curb_box.size = Vector3(5.6, 0.18, 0.45)
		curb.mesh = curb_box
		curb.position = pos + Vector3(0.0, 0.09, 0.0)
		curb.rotation.y = rot_y
		curb.material_override = curb_mat
		root.add_child(curb)

		if i == 4 or i == 12:
			var gate_name: String = "ToriiGateSouth" if i == 4 else "ToriiGateNorth"
			_add_torii_gate(root, gate_name, Vector3(0.0, 0.0, sin(angle) * (BOSS_SQUARE_RADIUS + 0.9)), 0.0 if i == 4 else PI)
		elif i % 2 == 0:
			var lantern_pos := Vector3(cos(angle) * (BOSS_SQUARE_RADIUS + 0.9), 0.0, sin(angle) * (BOSS_SQUARE_RADIUS + 0.9))
			breakables.add_prop(Breakables.KIND_STONE_LANTERN, lantern_pos, rot_y)
		else:
			var post_body := StaticBody3D.new()
			post_body.collision_layer = Tuning.LAYER_WORLD
			post_body.collision_mask = 0
			post_body.position = Vector3(cos(angle) * (BOSS_SQUARE_RADIUS + 0.9), 0.0, sin(angle) * (BOSS_SQUARE_RADIUS + 0.9))
			post_body.rotation.y = rot_y

			var p_col := CollisionShape3D.new()
			var p_shape := BoxShape3D.new()
			p_shape.size = Vector3(0.32, 3.4, 0.32)
			p_col.shape = p_shape
			p_col.position = Vector3(0.0, 1.7, 0.0)
			post_body.add_child(p_col)

			var post_mesh := MeshInstance3D.new()
			var post_box := BoxMesh.new()
			post_box.size = Vector3(0.28, 3.4, 0.28)
			post_mesh.mesh = post_box
			post_mesh.position = Vector3(0.0, 1.7, 0.0)
			post_mesh.material_override = post_mat
			post_body.add_child(post_mesh)

			var arm := MeshInstance3D.new()
			var arm_box := BoxMesh.new()
			arm_box.size = Vector3(1.1, 0.16, 0.16)
			arm.mesh = arm_box
			arm.position = Vector3(0.0, 3.25, 0.0)
			arm.material_override = post_mat
			post_body.add_child(arm)

			var mask := MeshInstance3D.new()
			var mask_box := BoxMesh.new()
			mask_box.size = Vector3(0.42, 0.56, 0.16)
			mask.mesh = mask_box
			mask.position = Vector3(0.0, 2.75, -0.14)
			mask.material_override = mask_mat
			post_body.add_child(mask)

			root.add_child(post_body)


func _add_torii_gate(parent: Node3D, gate_name: String, pos: Vector3, rot_y: float) -> void:
	var gate_body := StaticBody3D.new()
	gate_body.name = gate_name
	gate_body.collision_layer = Tuning.LAYER_WORLD
	gate_body.collision_mask = 0
	gate_body.position = pos
	gate_body.rotation.y = rot_y
	for sx: float in [-1.0, 1.0]:
		var p_col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.36
		cyl.height = 5.2
		p_col.shape = cyl
		p_col.position = Vector3(sx * 2.65, 2.6, 0.0)
		gate_body.add_child(p_col)
	var model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_TORII)
	if model != null:
		model.name = "ToriiModel"
		gate_body.add_child(model)
		CelMaterials.apply_to_tree(model, 0.020, true, true)
	parent.add_child(gate_body)
	for sx: float in [-1.0, 1.0]:
		var l_pos: Vector3 = pos + Vector3(sx * 4.2, 0.0, 0.0)
		breakables.add_prop(Breakables.KIND_STONE_LANTERN, Vector3(l_pos.x, height_at(l_pos.x, l_pos.z), l_pos.z), rot_y)


func _build_ruin_island() -> void:
	var root := Node3D.new()
	root.name = "RuinIsland"
	root.position = Vector3(RUIN_CENTER.x, 0.0, RUIN_CENTER.y)
	_generated_root.add_child(root)

	var wall_mat: Material = CelMaterials.make_cel(Color(0.24, 0.21, 0.19, 1.0), Color.BLACK, 0.0, 0.016, true)
	if wall_mat == null:
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.25, 0.23, 0.22, 1.0)
		wm.roughness = 0.92
		wall_mat = wm

	var beam_mat: Material = CelMaterials.make_cel(Color(0.17, 0.13, 0.10, 1.0), Color.BLACK, 0.0, 0.014, true)
	if beam_mat == null:
		var bm_std := StandardMaterial3D.new()
		bm_std.albedo_color = Color(0.18, 0.14, 0.12, 1.0)
		bm_std.roughness = 0.88
		beam_mat = bm_std

	var walls := StaticBody3D.new()
	walls.name = "FarmhouseWalls"
	walls.collision_layer = Tuning.LAYER_WORLD
	walls.collision_mask = 0
	root.add_child(walls)

	# 10x8 m gray-box farmhouse with north and east doorway gaps for breakable paper doors
	var wall_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 1.6, 4.0), "size": Vector3(10.0, 3.2, 0.45)},    # south wall
		{"pos": Vector3(-5.0, 1.6, 0.0), "size": Vector3(0.45, 3.2, 8.0)},    # west wall
		{"pos": Vector3(-2.95, 1.6, -4.0), "size": Vector3(4.1, 3.2, 0.45)},  # north-west
		{"pos": Vector3(2.95, 1.6, -4.0), "size": Vector3(4.1, 3.2, 0.45)},   # north-east
		{"pos": Vector3(5.0, 1.6, -2.45), "size": Vector3(0.45, 3.2, 3.1)},   # east-north
		{"pos": Vector3(5.0, 1.6, 2.45), "size": Vector3(0.45, 3.2, 3.1)},    # east-south
	]
	for spec: Dictionary in wall_specs:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = spec["size"] as Vector3
		col.shape = shape
		col.position = spec["pos"] as Vector3
		walls.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec["size"] as Vector3
		mi.mesh = bm
		mi.position = spec["pos"] as Vector3
		mi.material_override = wall_mat
		walls.add_child(mi)

	# Overhead broken rafter beams
	for rx: float in [-3.5, 0.0, 3.5]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.28, 0.28, 9.2)
		beam.mesh = bm
		beam.position = Vector3(rx, 3.35, 0.0)
		beam.material_override = beam_mat
		root.add_child(beam)

	# Breakable paper doors inside the two doorway gaps
	var base := Vector3(RUIN_CENTER.x, 0.0, RUIN_CENTER.y)
	breakables.add_prop(Breakables.KIND_PAPER_DOOR, base + Vector3(0.0, 0.0, -4.0), 0.0)
	breakables.add_prop(Breakables.KIND_PAPER_DOOR, base + Vector3(5.0, 0.0, 0.0), PI * 0.5)

	# Yard fence lines + gate stone lanterns
	for fx: float in [-6.8, -4.0, 4.0, 6.8]:
		breakables.add_prop(Breakables.KIND_FENCE, base + Vector3(fx, 0.0, -8.0), 0.0)
	for fz: float in [-5.2, 5.2]:
		breakables.add_prop(Breakables.KIND_FENCE, base + Vector3(8.5, 0.0, fz), PI * 0.5)
	breakables.add_prop(Breakables.KIND_STONE_LANTERN, base + Vector3(-1.8, 0.0, -8.2), 0.0)
	breakables.add_prop(Breakables.KIND_STONE_LANTERN, base + Vector3(1.8, 0.0, -8.2), 0.0)


func _build_spawn_approach_props() -> void:
	# Line the southern path from player_spawn (0, 34) toward the boss square so breakables are immediately reachable.
	for x_sign: float in [-1.0, 1.0]:
		var fx: float = x_sign * 4.5
		var fz: float = 27.0
		breakables.add_prop(Breakables.KIND_FENCE, Vector3(fx, height_at(fx, fz), fz), PI * 0.5)
		var lx: float = x_sign * 4.2
		var lz: float = 22.5
		breakables.add_prop(Breakables.KIND_STONE_LANTERN, Vector3(lx, height_at(lx, lz), lz), 0.0)


func _build_grass(seed_value: int) -> void:
	var blade_verts := PackedVector3Array([
		Vector3(-0.045, 0.0, 0.0),
		Vector3(0.045, 0.0, 0.0),
		Vector3(0.0, 0.85, 0.0),
	])
	var blade_normals := PackedVector3Array([
		Vector3(0.0, 0.35, 0.94).normalized(),
		Vector3(0.0, 0.35, 0.94).normalized(),
		Vector3(0.0, 0.35, 0.94).normalized(),
	])
	var blade_uvs := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(0.5, 1.0),
	])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = blade_verts
	arrays[Mesh.ARRAY_NORMAL] = blade_normals
	arrays[Mesh.ARRAY_TEX_UV] = blade_uvs

	var blade_mesh := ArrayMesh.new()
	blade_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = blade_mesh
	mm.instance_count = GRASS_COUNT

	var rng := SeededRng.new(seed_value ^ 0x5A17)
	var boss_clear_sq: float = (BOSS_SQUARE_RADIUS + 1.4) * (BOSS_SQUARE_RADIUS + 1.4)
	var ruin_clear_sq: float = 8.2 * 8.2
	var placed: int = 0
	var span: float = FIELD_SIZE - 4.0

	while placed < GRASS_COUNT:
		var gx: float = -FIELD_HALF + 2.0 + rng.next_float() * span
		var gz: float = -FIELD_HALF + 2.0 + rng.next_float() * span
		if gx * gx + gz * gz < boss_clear_sq:
			continue
		var rx: float = gx - RUIN_CENTER.x
		var rz: float = gz - RUIN_CENTER.y
		if rx * rx + rz * rz < ruin_clear_sq:
			continue

		var gy: float = height_at(gx, gz)
		var yaw: float = rng.next_float() * TAU
		var h_scale: float = lerpf(0.65, 1.35, rng.next_float())
		var w_scale: float = lerpf(0.8, 1.3, rng.next_float())
		var basis: Basis = Basis(Vector3.UP, yaw).scaled_local(Vector3(w_scale, h_scale, 1.0))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(gx, gy, gz)))
		placed += 1

	var shader := Shader.new()
	shader.code = _GRASS_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader

	grass_mesh = MultiMeshInstance3D.new()
	grass_mesh.name = "SilverGrass"
	grass_mesh.multimesh = mm
	grass_mesh.material_override = mat
	grass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass_mesh.custom_aabb = AABB(Vector3(-FIELD_HALF, -6.0, -FIELD_HALF), Vector3(FIELD_SIZE, 16.0, FIELD_SIZE))
	_generated_root.add_child(grass_mesh)
