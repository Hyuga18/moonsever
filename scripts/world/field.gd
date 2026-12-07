class_name YugureField
extends Node3D

const _EnvRulesScript := preload("res://scripts/world/environment_rules.gd")

const FIELD_SIZE: float = YugureLayout.FIELD_SIZE
const FIELD_HALF: float = YugureLayout.FIELD_HALF
const GRID_RES: int = 161
const CELL_SIZE: float = 2.0
const CHUNK_GRID: int = YugureLayout.CHUNK_GRID
const CHUNK_SIZE: float = YugureLayout.CHUNK_SIZE
const CHUNK_CELLS: int = 40
const GRASS_PER_CHUNK: int = 2000

const BOSS_SQUARE_CENTER := YugureLayout.BOSS_SQUARE_CENTER
const BOSS_SQUARE_RADIUS: float = YugureLayout.BOSS_SQUARE_RADIUS
const DEFAULT_PLAYER_SPAWN := YugureLayout.DEFAULT_PLAYER_SPAWN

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
var ruin_islands: Array[Dictionary] = []
var water_zones: Array[Dictionary] = []
var boss_square: Dictionary = {"center": BOSS_SQUARE_CENTER, "radius": BOSS_SQUARE_RADIUS}
var player_spawn: Vector2 = DEFAULT_PLAYER_SPAWN
var breakables: Breakables
var interactables: WorldInteractables
var env_rules: _EnvRulesScript = _EnvRulesScript.new()
var grass_mesh: MultiMeshInstance3D
var nav_region: NavigationRegion3D

var _generated_root: Node3D
var _env_visual_root: Node3D
var _env_dynamic_root: Node3D
var _burn_mm_inst: MultiMeshInstance3D
var _char_mm_inst: MultiMeshInstance3D
var _burn_box_mesh: BoxMesh
var _char_box_mesh: BoxMesh
var _ice_unit_mesh: CylinderMesh
var _last_burned_count: int = 0
var _burn_mat: StandardMaterial3D
var _char_mat: StandardMaterial3D
var _ice_mat: StandardMaterial3D
var _shock_mat: StandardMaterial3D
var _chunks: Array[Node3D] = []
var _chunk_grass: Array[MultiMeshInstance3D] = []
var _active_chunk_flags: PackedByteArray = PackedByteArray()
var _active_chunk_count: int = 0
var _last_chunk_coord := Vector2i(-1, -1)
var _last_keep_boss: bool = false
var _shared_grass_blade: ArrayMesh
var _shared_grass_mat: ShaderMaterial
var _shared_terrain_mat: StandardMaterial3D
var _shared_water_mat: StandardMaterial3D


func _exit_tree() -> void:
	if is_instance_valid(nav_region):
		nav_region.enabled = false
	nav_region = null
	_chunks.clear()
	_chunk_grass.clear()
	grass_mesh = null


static func height_at(x: float, z: float) -> float:
	return YugureLayout.height_at(x, z)


static func compute_nest_points(seed_value: int) -> Array[Vector2]:
	var layout: Dictionary = YugureLayout.generate(seed_value)
	var raw: Array = layout["nest_points"] as Array
	var out: Array[Vector2] = []
	for p: Variant in raw:
		out.append(p as Vector2)
	return out


func build(seed_value: int, shrine_penalty: int = 0) -> Dictionary:
	if is_instance_valid(nav_region):
		nav_region.enabled = false
		nav_region = null
	if is_instance_valid(_generated_root):
		if _generated_root.get_parent() == self:
			remove_child(_generated_root)
		_generated_root.queue_free()

	_chunks.clear()
	_chunk_grass.clear()
	env_rules.reset()
	_env_visual_root = null
	_env_dynamic_root = null
	_burn_mm_inst = null
	_char_mm_inst = null
	_last_burned_count = 0
	_active_chunk_flags.resize(CHUNK_GRID * CHUNK_GRID)
	_active_chunk_flags.fill(1)
	_active_chunk_count = CHUNK_GRID * CHUNK_GRID
	_last_chunk_coord = Vector2i(-1, -1)
	_last_keep_boss = false
	grass_mesh = null

	_generated_root = Node3D.new()
	_generated_root.name = "Generated"
	add_child(_generated_root)

	_env_visual_root = Node3D.new()
	_env_visual_root.name = "EnvEffects"
	_generated_root.add_child(_env_visual_root)

	_env_dynamic_root = Node3D.new()
	_env_dynamic_root.name = "EnvDynamic"
	_env_visual_root.add_child(_env_dynamic_root)

	breakables = get_node_or_null("Breakables") as Breakables
	if breakables == null:
		breakables = Breakables.new()
		breakables.name = "Breakables"
		add_child(breakables)
	else:
		breakables.clear_all()

	interactables = get_node_or_null("Interactables") as WorldInteractables
	if interactables == null:
		interactables = WorldInteractables.new()
		interactables.name = "Interactables"
		add_child(interactables)
	else:
		interactables.clear_all()

	var layout: Dictionary = YugureLayout.generate(seed_value)
	if shrine_penalty > 0:
		var trimmed: Array = (layout["shrines"] as Array).duplicate()
		var drop_n: int = mini(shrine_penalty, maxi(0, trimmed.size() - 1))
		for _d: int in range(drop_n):
			trimmed.pop_back()
		layout["shrines"] = trimmed
	nest_points.clear()
	for p: Variant in layout["nest_points"] as Array:
		nest_points.append(p as Vector2)
	ruin_islands.clear()
	for isl: Variant in layout["ruin_islands"] as Array:
		ruin_islands.append(isl as Dictionary)
	water_zones.clear()
	for wz: Variant in layout["water_zones"] as Array:
		water_zones.append(wz as Dictionary)
	boss_square = layout["boss_square"] as Dictionary
	player_spawn = layout["player_spawn"] as Vector2

	_ensure_shared_resources()
	var heights: PackedFloat32Array = _build_terrain_collider()
	_build_perimeter_walls()
	_build_chunks(seed_value, heights)
	_build_boss_square()
	_build_ruin_islands(seed_value)
	_build_water_planes()
	_build_spawn_approach_props()
	interactables.build_from_layout(layout)
	_bake_navigation()
	update_active_chunks(player_spawn, false)

	return layout


func water_speed_scale_at(pos_xz: Vector2) -> float:
	return env_rules.water_speed_scale(pos_xz, water_zones)


func apply_element_impact(element: StringName, pos_3d: Vector3, radius: float) -> bool:
	return env_rules.apply_element_impact(element, Vector2(pos_3d.x, pos_3d.z), radius, water_zones)


func tick_environment(delta: float) -> void:
	env_rules.tick(delta, water_zones)
	if env_rules.visual_dirty:
		env_rules.visual_dirty = false
		_rebuild_env_visuals()


func _ensure_env_visual_nodes() -> void:
	if _burn_mat == null:
		_burn_mat = _make_env_mat(Color(0.96, 0.42, 0.14, 0.78), 2.1)
	if _char_mat == null:
		_char_mat = _make_env_mat(Color(0.10, 0.09, 0.11, 0.82), 0.15)
	if _ice_mat == null:
		_ice_mat = _make_env_mat(Color(0.58, 0.90, 0.98, 0.80), 1.0)
	if _shock_mat == null:
		_shock_mat = _make_env_mat(Color(0.76, 0.70, 1.0, 0.55), 2.2)
	if _burn_box_mesh == null:
		_burn_box_mesh = BoxMesh.new()
		_burn_box_mesh.size = Vector3(Tuning.GRASS_CELL * 0.92, 0.28, Tuning.GRASS_CELL * 0.92)
	if _char_box_mesh == null:
		_char_box_mesh = BoxMesh.new()
		_char_box_mesh.size = Vector3(Tuning.GRASS_CELL * 0.95, 0.06, Tuning.GRASS_CELL * 0.95)
	if _ice_unit_mesh == null:
		_ice_unit_mesh = CylinderMesh.new()
		_ice_unit_mesh.top_radius = 1.0
		_ice_unit_mesh.bottom_radius = 1.0
		_ice_unit_mesh.height = 0.08
		_ice_unit_mesh.radial_segments = 20
	if not is_instance_valid(_burn_mm_inst):
		var burn_mm := MultiMesh.new()
		burn_mm.transform_format = MultiMesh.TRANSFORM_3D
		burn_mm.mesh = _burn_box_mesh
		_burn_mm_inst = MultiMeshInstance3D.new()
		_burn_mm_inst.multimesh = burn_mm
		_burn_mm_inst.material_override = _burn_mat
		_burn_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_burn_mm_inst.visible = false
		_env_visual_root.add_child(_burn_mm_inst)
	if not is_instance_valid(_char_mm_inst):
		var char_mm := MultiMesh.new()
		char_mm.transform_format = MultiMesh.TRANSFORM_3D
		char_mm.mesh = _char_box_mesh
		_char_mm_inst = MultiMeshInstance3D.new()
		_char_mm_inst.multimesh = char_mm
		_char_mm_inst.material_override = _char_mat
		_char_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_char_mm_inst.visible = false
		_env_visual_root.add_child(_char_mm_inst)


func _rebuild_env_visuals() -> void:
	if not is_instance_valid(_env_visual_root) or not is_instance_valid(_env_dynamic_root):
		return
	_ensure_env_visual_nodes()

	# 1. Burning grass MultiMesh (reused node & mesh, <= 64 cells).
	var burn_n: int = env_rules.burning_cells.size()
	_burn_mm_inst.visible = burn_n > 0
	if burn_n > 0:
		var burn_mm: MultiMesh = _burn_mm_inst.multimesh
		burn_mm.instance_count = burn_n
		var idx: int = 0
		for key: Variant in env_rules.burning_cells.keys():
			var c: Vector2 = _EnvRulesScript.cell_center(key as Vector2i)
			burn_mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(c.x, height_at(c.x, c.y) + 0.14, c.y)))
			idx += 1

	# 2. Burned bare grass MultiMesh (only rebuilt when burned_cells count changes).
	var burned_n: int = env_rules.burned_cells.size()
	if burned_n != _last_burned_count:
		_last_burned_count = burned_n
		_char_mm_inst.visible = burned_n > 0
		if burned_n > 0:
			var char_mm: MultiMesh = _char_mm_inst.multimesh
			char_mm.instance_count = burned_n
			var c_idx: int = 0
			for key: Variant in env_rules.burned_cells.keys():
				var c: Vector2 = _EnvRulesScript.cell_center(key as Vector2i)
				char_mm.set_instance_transform(c_idx, Transform3D(Basis.IDENTITY, Vector3(c.x, height_at(c.x, c.y) + 0.03, c.y)))
				c_idx += 1

	# 3. Dynamic ice discs and electrified water rings (remove_child before queue_free avoids 1-frame double draw).
	for child: Node in _env_dynamic_root.get_children():
		_env_dynamic_root.remove_child(child)
		child.queue_free()

	for patch: Dictionary in env_rules.ice_patches:
		var c: Vector2 = patch["center"] as Vector2
		var r: float = float(patch["radius"])
		var imi := MeshInstance3D.new()
		imi.mesh = _ice_unit_mesh
		imi.scale = Vector3(r, 1.0, r)
		imi.material_override = _ice_mat
		imi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		imi.position = Vector3(c.x, _water_surface_y_at(c) + 0.06, c.y)
		_env_dynamic_root.add_child(imi)

	for zone: Dictionary in env_rules.shock_zones:
		var c: Vector2 = zone["center"] as Vector2
		var r: float = float(zone["radius"])
		var torus := TorusMesh.new()
		torus.inner_radius = maxf(0.4, r - 0.25)
		torus.outer_radius = r
		torus.rings = 24
		torus.ring_segments = 6
		var smi := MeshInstance3D.new()
		smi.mesh = torus
		smi.material_override = _shock_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.position = Vector3(c.x, _water_surface_y_at(c) + 0.14, c.y)
		_env_dynamic_root.add_child(smi)


func _water_surface_y_at(pos_xz: Vector2) -> float:
	for zone: Dictionary in water_zones:
		var c: Vector2 = zone["center"] as Vector2
		if zone.has("radius"):
			var r: float = float(zone["radius"]) + Tuning.REALM_RADIUS
			if pos_xz.distance_squared_to(c) <= r * r:
				return float(zone.get("surface_y", height_at(pos_xz.x, pos_xz.y)))
		elif zone.has("half_size"):
			var hs: Vector2 = zone["half_size"] as Vector2
			if absf(pos_xz.x - c.x) <= hs.x + Tuning.REALM_RADIUS and absf(pos_xz.y - c.y) <= hs.y + Tuning.REALM_RADIUS:
				return float(zone.get("surface_y", height_at(pos_xz.x, pos_xz.y)))
	return height_at(pos_xz.x, pos_xz.y)


static func _make_env_mat(col: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = emission_energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func chunk_count() -> int:
	return _chunks.size()


func get_active_chunk_count() -> int:
	return _active_chunk_count


func is_chunk_active(coord: Vector2i) -> bool:
	if coord.x < 0 or coord.x >= CHUNK_GRID or coord.y < 0 or coord.y >= CHUNK_GRID:
		return false
	var idx: int = coord.y * CHUNK_GRID + coord.x
	if idx < 0 or idx >= _active_chunk_flags.size():
		return false
	return _active_chunk_flags[idx] != 0


func total_grass_count() -> int:
	var total: int = 0
	for mi: MultiMeshInstance3D in _chunk_grass:
		if is_instance_valid(mi) and mi.multimesh != null:
			var mm: MultiMesh = mi.multimesh
			total += mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	return total


func update_active_chunks(player_xz: Vector2, keep_boss_square: bool = false) -> void:
	if _chunks.is_empty():
		return
	var center: Vector2i = YugureLayout.chunk_of(player_xz)
	if center == _last_chunk_coord and keep_boss_square == _last_keep_boss:
		return
	_last_chunk_coord = center
	_last_keep_boss = keep_boss_square

	var active: int = 0
	for cz: int in range(CHUNK_GRID):
		for cx: int in range(CHUNK_GRID):
			var idx: int = cz * CHUNK_GRID + cx
			var on: bool = YugureLayout.is_chunk_active_for(Vector2i(cx, cz), center, keep_boss_square)
			_active_chunk_flags[idx] = 1 if on else 0
			var node: Node3D = _chunks[idx]
			if is_instance_valid(node):
				node.visible = on
			if on:
				active += 1
	_active_chunk_count = active
	if is_instance_valid(breakables):
		breakables.update_chunk_visibility(_active_chunk_flags, CHUNK_GRID)
	if is_instance_valid(interactables):
		interactables.update_chunk_visibility(_active_chunk_flags, CHUNK_GRID)


func _ensure_shared_resources() -> void:
	if _shared_terrain_mat == null:
		_shared_terrain_mat = StandardMaterial3D.new()
		_shared_terrain_mat.vertex_color_use_as_albedo = true
		_shared_terrain_mat.roughness = 0.94

	if _shared_water_mat == null:
		_shared_water_mat = StandardMaterial3D.new()
		_shared_water_mat.albedo_color = Color(0.16, 0.34, 0.44, 0.72)
		_shared_water_mat.emission_enabled = true
		_shared_water_mat.emission = Color(0.18, 0.36, 0.48, 1.0)
		_shared_water_mat.emission_energy_multiplier = 0.25
		_shared_water_mat.roughness = 0.16
		_shared_water_mat.metallic = 0.15
		_shared_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	if _shared_grass_blade == null:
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
		_shared_grass_blade = ArrayMesh.new()
		_shared_grass_blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	if _shared_grass_mat == null:
		var shader := Shader.new()
		shader.code = _GRASS_SHADER_CODE
		_shared_grass_mat = ShaderMaterial.new()
		_shared_grass_mat.shader = shader


func _build_terrain_collider() -> PackedFloat32Array:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	_generated_root.add_child(body)

	var heights := PackedFloat32Array()
	heights.resize(GRID_RES * GRID_RES)
	for iz: int in range(GRID_RES):
		var z: float = -FIELD_HALF + float(iz) * CELL_SIZE
		for ix: int in range(GRID_RES):
			var x: float = -FIELD_HALF + float(ix) * CELL_SIZE
			heights[iz * GRID_RES + ix] = height_at(x, z)

	var hm := HeightMapShape3D.new()
	hm.map_width = GRID_RES
	hm.map_depth = GRID_RES
	hm.map_data = heights

	var col := CollisionShape3D.new()
	col.name = "TerrainCollider"
	col.shape = hm
	col.scale = Vector3(CELL_SIZE, 1.0, CELL_SIZE)
	body.add_child(col)
	return heights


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


func _build_chunks(seed_value: int, heights: PackedFloat32Array) -> void:
	var chunks_root := Node3D.new()
	chunks_root.name = "Chunks"
	_generated_root.add_child(chunks_root)

	for cz: int in range(CHUNK_GRID):
		for cx: int in range(CHUNK_GRID):
			var coord := Vector2i(cx, cz)
			var chunk := Node3D.new()
			chunk.name = "Chunk_%d_%d" % [cx, cz]
			chunks_root.add_child(chunk)
			_chunks.append(chunk)

			_build_chunk_terrain_mesh(chunk, coord, heights)
			var gm: MultiMeshInstance3D = _build_chunk_grass(chunk, coord, seed_value)
			_chunk_grass.append(gm)
			if cx == 2 and cz == 2:
				grass_mesh = gm


func _build_chunk_terrain_mesh(chunk: Node3D, coord: Vector2i, heights: PackedFloat32Array) -> void:
	var bounds: Rect2 = YugureLayout.chunk_bounds(coord)
	var verts_side: int = CHUNK_CELLS + 1
	var vert_count: int = verts_side * verts_side

	var verts := PackedVector3Array()
	verts.resize(vert_count)
	var normals := PackedVector3Array()
	normals.resize(vert_count)
	var colors := PackedColorArray()
	colors.resize(vert_count)

	var col_field := Color(0.16, 0.19, 0.24, 1.0)
	var col_hill := Color(0.21, 0.24, 0.30, 1.0)
	var col_terrace := Color(0.18, 0.23, 0.24, 1.0)
	var col_river := Color(0.25, 0.24, 0.23, 1.0)
	var col_stone := Color(0.28, 0.30, 0.35, 1.0)
	var col_ruin := Color(0.24, 0.22, 0.21, 1.0)

	var gx_base: int = coord.x * CHUNK_CELLS
	var gz_base: int = coord.y * CHUNK_CELLS
	for iz: int in range(verts_side):
		var gz: int = gz_base + iz
		var z: float = bounds.position.y + float(iz) * CELL_SIZE
		var gz_u: int = maxi(0, gz - 1)
		var gz_d: int = mini(GRID_RES - 1, gz + 1)
		var z_span: float = maxf(CELL_SIZE, float(gz_d - gz_u) * CELL_SIZE)
		for ix: int in range(verts_side):
			var gx: int = gx_base + ix
			var x: float = bounds.position.x + float(ix) * CELL_SIZE
			var idx: int = iz * verts_side + ix
			var y: float = heights[gz * GRID_RES + gx]
			verts[idx] = Vector3(x, y, z)

			var gx_l: int = maxi(0, gx - 1)
			var gx_r: int = mini(GRID_RES - 1, gx + 1)
			var x_span: float = maxf(CELL_SIZE, float(gx_r - gx_l) * CELL_SIZE)
			var dx: float = (heights[gz * GRID_RES + gx_r] - heights[gz * GRID_RES + gx_l]) / x_span
			var dz: float = (heights[gz_d * GRID_RES + gx] - heights[gz_u * GRID_RES + gx]) / z_span
			normals[idx] = Vector3(-dx, 1.0, -dz).normalized()

			var p := Vector2(x, z)
			var c: Color = col_field.lerp(col_hill, clampf((y + 2.5) / 5.0, 0.0, 1.0))
			c = c.lerp(col_terrace, YugureLayout.terrace_blend(x, z) * 0.75)
			c = c.lerp(col_river, YugureLayout.river_blend(x, z) * 0.85)
			var boss_t: float = 1.0 - smoothstep(BOSS_SQUARE_RADIUS - 1.0, BOSS_SQUARE_RADIUS + 2.0, p.distance_to(BOSS_SQUARE_CENTER))
			c = c.lerp(col_stone, boss_t)
			for isl: Dictionary in ruin_islands:
				var ic: Vector2 = isl["center"] as Vector2
				var ir: float = float(isl["radius"])
				if p.distance_squared_to(ic) < (ir + 2.0) * (ir + 2.0):
					var ruin_t: float = 1.0 - smoothstep(ir - 4.0, ir + 1.0, p.distance_to(ic))
					c = c.lerp(col_ruin, ruin_t * 0.85)
			colors[idx] = c

	var quads: int = CHUNK_CELLS * CHUNK_CELLS
	var indices := PackedInt32Array()
	indices.resize(quads * 6)
	var cursor: int = 0
	for iz: int in range(CHUNK_CELLS):
		for ix: int in range(CHUNK_CELLS):
			var tl: int = iz * verts_side + ix
			var tr: int = tl + 1
			var bl: int = tl + verts_side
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

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = _shared_terrain_mat
	chunk.add_child(mi)


func _build_chunk_grass(chunk: Node3D, coord: Vector2i, seed_value: int) -> MultiMeshInstance3D:
	var bounds: Rect2 = YugureLayout.chunk_bounds(coord)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shared_grass_blade
	mm.instance_count = GRASS_PER_CHUNK

	var chunk_seed: int = seed_value ^ ((coord.x + 1) * 73856093) ^ ((coord.y + 1) * 19349663) ^ 0x5A17
	var rng := SeededRng.new(chunk_seed)
	var boss_clear_sq: float = (BOSS_SQUARE_RADIUS + 1.4) * (BOSS_SQUARE_RADIUS + 1.4)
	var min_x: float = maxf(-FIELD_HALF + 2.0, bounds.position.x)
	var max_x: float = minf(FIELD_HALF - 2.0, bounds.end.x)
	var min_z: float = maxf(-FIELD_HALF + 2.0, bounds.position.y)
	var max_z: float = minf(FIELD_HALF - 2.0, bounds.end.y)
	var span_x: float = maxf(1.0, max_x - min_x)
	var span_z: float = maxf(1.0, max_z - min_z)

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = GRASS_PER_CHUNK * 8
	while placed < GRASS_PER_CHUNK and attempts < max_attempts:
		attempts += 1
		var gx: float = min_x + rng.next_float() * span_x
		var gz: float = min_z + rng.next_float() * span_z
		if gx * gx + gz * gz < boss_clear_sq:
			continue
		var gp := Vector2(gx, gz)
		if YugureLayout.is_in_water(gp, water_zones):
			continue
		if _inside_ruin_clearing(gp):
			continue
		_place_grass_blade(mm, placed, gx, gz, rng)
		placed += 1

	if placed < GRASS_PER_CHUNK:
		mm.visible_instance_count = placed

	var mi := MultiMeshInstance3D.new()
	mi.name = "SilverGrass"
	mi.multimesh = mm
	mi.material_override = _shared_grass_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(bounds.position.x - 0.4, -6.0, bounds.position.y - 0.4), Vector3(CHUNK_SIZE + 0.8, 16.0, CHUNK_SIZE + 0.8))
	chunk.add_child(mi)
	return mi


func _inside_ruin_clearing(p: Vector2) -> bool:
	for isl: Dictionary in ruin_islands:
		var ic: Vector2 = isl["center"] as Vector2
		var clear_r: float = float(isl["radius"]) - 2.5
		if p.distance_squared_to(ic) < clear_r * clear_r:
			return true
	return false


func _place_grass_blade(mm: MultiMesh, idx: int, gx: float, gz: float, rng: SeededRng) -> void:
	var gy: float = height_at(gx, gz)
	var yaw: float = rng.next_float() * TAU
	var h_scale: float = lerpf(0.65, 1.35, rng.next_float())
	var w_scale: float = lerpf(0.8, 1.3, rng.next_float())
	var basis: Basis = Basis(Vector3.UP, yaw).scaled_local(Vector3(w_scale, h_scale, 1.0))
	mm.set_instance_transform(idx, Transform3D(basis, Vector3(gx, gy, gz)))


func _build_boss_square() -> void:
	var root := Node3D.new()
	root.name = "BossSquare"
	_generated_root.add_child(root)

	var curb_mat: Material = CelMaterials.make_cel_or_standard(Color(0.29, 0.31, 0.37, 1.0), Color.BLACK, 0.0, 0.0, false, 0.9)
	var post_mat: Material = CelMaterials.make_cel_or_standard(Color(0.18, 0.14, 0.12, 1.0), Color.BLACK, 0.0, 0.016, true, 0.88)
	var mask_mat: Material = CelMaterials.make_cel_or_standard(Color(0.86, 0.83, 0.76, 1.0), Color(0.75, 0.72, 0.68, 1.0), 0.35, 0.014, true, 0.85)

	var ring_count: int = 16
	for i: int in range(ring_count):
		var angle: float = float(i) * TAU / float(ring_count)
		var pos := Vector3(cos(angle) * BOSS_SQUARE_RADIUS, 0.0, sin(angle) * BOSS_SQUARE_RADIUS)
		var rot_y: float = -angle + PI * 0.5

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


func _build_ruin_islands(seed_value: int) -> void:
	var col_root := Node3D.new()
	col_root.name = "RuinColliders"
	_generated_root.add_child(col_root)

	var rng := SeededRng.new(seed_value ^ 0x3C6E)
	for isl: Dictionary in ruin_islands:
		var chunk_coord: Vector2i = isl["chunk"] as Vector2i
		var chunk_node: Node3D = _chunks[chunk_coord.y * CHUNK_GRID + chunk_coord.x]
		YugureRuinBuilders.build_island(isl, col_root, chunk_node, breakables, rng)


func _build_water_planes() -> void:
	for zone: Dictionary in water_zones:
		var chunk_coord: Vector2i = zone["chunk"] as Vector2i
		var chunk_node: Node3D = _chunks[chunk_coord.y * CHUNK_GRID + chunk_coord.x]
		var center: Vector2 = zone["center"] as Vector2
		var surface_y: float = float(zone["surface_y"])

		var mi := MeshInstance3D.new()
		mi.name = "Water_%s" % [String(zone["kind"])]
		mi.material_override = _shared_water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if zone.has("radius"):
			var disc := CylinderMesh.new()
			var r: float = float(zone["radius"])
			disc.top_radius = r
			disc.bottom_radius = r
			disc.height = 0.04
			disc.radial_segments = 28
			mi.mesh = disc
			mi.position = Vector3(center.x, surface_y, center.y)
		else:
			var hs: Vector2 = zone["half_size"] as Vector2
			var plane := PlaneMesh.new()
			plane.size = hs * 2.0
			mi.mesh = plane
			mi.position = Vector3(center.x, surface_y, center.y)
		chunk_node.add_child(mi)


func _build_spawn_approach_props() -> void:
	for x_sign: float in [-1.0, 1.0]:
		var fx: float = x_sign * 4.5
		var fz: float = 27.0
		breakables.add_prop(Breakables.KIND_FENCE, Vector3(fx, height_at(fx, fz), fz), PI * 0.5)
		var lx: float = x_sign * 4.2
		var lz: float = 22.5
		breakables.add_prop(Breakables.KIND_STONE_LANTERN, Vector3(lx, height_at(lx, lz), lz), 0.0)


func _bake_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = Tuning.LAYER_WORLD
	# Exact integer voxel ratios matching project.godot map cell_size (0.6) and cell_height (0.25) avoid edge/precision warnings.
	nav_mesh.cell_size = 0.6
	nav_mesh.cell_height = 0.25
	nav_mesh.agent_radius = 0.6
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.5
	nav_mesh.agent_max_slope = 45.0
	nav_mesh.region_min_size = 8.0
	nav_mesh.region_merge_size = 20.0
	_generated_root.add_child(nav_region)

	if not is_inside_tree():
		nav_region.navigation_mesh = nav_mesh
		return
	var world: World3D = get_world_3d()
	if world == null:
		nav_region.navigation_mesh = nav_mesh
		return
	var map_rid: RID = world.navigation_map
	if map_rid.is_valid():
		NavigationServer3D.map_set_cell_size(map_rid, nav_mesh.cell_size)
		NavigationServer3D.map_set_cell_height(map_rid, nav_mesh.cell_height)
	var source_geom := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source_geom, _generated_root)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source_geom)
	nav_region.navigation_mesh = nav_mesh
