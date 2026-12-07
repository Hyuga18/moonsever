class_name YugureRuinBuilders
extends RefCounted

const _BAMBOO_STALK_COUNT: int = 128


static func build_island(
	island: Dictionary,
	nav_colliders_parent: Node3D,
	visual_parent: Node3D,
	breakables: Breakables,
	rng: SeededRng,
) -> void:
	var island_type: StringName = island["type"] as StringName
	var center: Vector2 = island["center"] as Vector2
	var pad_y: float = float(island["pad_y"])
	var yaw: float = float(island["yaw"])
	var origin := Vector3(center.x, pad_y, center.y)

	var col_root := Node3D.new()
	col_root.position = origin
	col_root.rotation.y = yaw
	var vis_root := Node3D.new()
	vis_root.position = origin
	vis_root.rotation.y = yaw

	match island_type:
		YugureLayout.ISLAND_FARMHOUSE:
			col_root.name = "FarmhouseClusterColliders"
			vis_root.name = "FarmhouseClusterVisual"
			nav_colliders_parent.add_child(col_root)
			visual_parent.add_child(vis_root)
			_build_farmhouse_cluster(col_root, vis_root, origin, yaw, breakables)
		YugureLayout.ISLAND_GRAVEYARD:
			col_root.name = "GraveyardColliders"
			vis_root.name = "GraveyardVisual"
			nav_colliders_parent.add_child(col_root)
			visual_parent.add_child(vis_root)
			_build_graveyard(col_root, vis_root, origin, yaw, breakables, rng)
		YugureLayout.ISLAND_POND_SHRINE:
			col_root.name = "PondShrineColliders"
			vis_root.name = "PondShrineVisual"
			nav_colliders_parent.add_child(col_root)
			visual_parent.add_child(vis_root)
			_build_pond_shrine(col_root, vis_root, origin, yaw, breakables)
		_:
			col_root.name = "BambooGroveColliders"
			vis_root.name = "BambooGroveVisual"
			nav_colliders_parent.add_child(col_root)
			visual_parent.add_child(vis_root)
			_build_bamboo_grove(col_root, vis_root, origin, yaw, breakables, rng)


static func _build_farmhouse_cluster(
	col_root: Node3D,
	vis_root: Node3D,
	origin: Vector3,
	yaw: float,
	breakables: Breakables,
) -> void:
	var wall_mat: Material = CelMaterials.make_cel_or_standard(Color(0.24, 0.21, 0.19, 1.0), Color.BLACK, 0.0, 0.016, true, 0.92)
	var beam_mat: Material = CelMaterials.make_cel_or_standard(Color(0.17, 0.13, 0.10, 1.0), Color.BLACK, 0.0, 0.014, true, 0.88)

	var walls := _make_static_body("FarmhouseWalls", col_root)
	# Main 10x8 m farmhouse with non-overlapping corners and 2.55 m nav-safe doorway openings + secondary 5x4 m shed.
	var wall_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 1.6, 4.0), "size": Vector3(9.55, 3.2, 0.45)},
		{"pos": Vector3(-5.0, 1.6, 0.0), "size": Vector3(0.45, 3.2, 8.45)},
		{"pos": Vector3(-3.025, 1.6, -4.0), "size": Vector3(3.5, 3.2, 0.45)},
		{"pos": Vector3(3.025, 1.6, -4.0), "size": Vector3(3.5, 3.2, 0.45)},
		{"pos": Vector3(5.0, 1.6, -2.75), "size": Vector3(0.45, 3.2, 2.95)},
		{"pos": Vector3(5.0, 1.6, 2.75), "size": Vector3(0.45, 3.2, 2.95)},
		# Collapsed side shed
		{"pos": Vector3(-7.6, 1.3, -6.2), "size": Vector3(4.6, 2.6, 0.4)},
		{"pos": Vector3(-9.7, 1.3, -4.0), "size": Vector3(0.4, 2.6, 4.0)},
		{"pos": Vector3(-5.5, 1.3, -4.0), "size": Vector3(0.4, 2.6, 4.0)},
	]
	for spec: Dictionary in wall_specs:
		_add_box_collider(walls, spec["pos"] as Vector3, spec["size"] as Vector3)
		_add_box_mesh(vis_root, spec["pos"] as Vector3, spec["size"] as Vector3, wall_mat)

	# Visual-only wooden doorjamb trim framing the 1.75 m paper doors inside the 2.55 m nav-safe openings.
	for sx: float in [-1.08, 1.08]:
		_add_box_mesh(vis_root, Vector3(sx, 1.3, -4.0), Vector3(0.36, 2.6, 0.36), beam_mat)
		_add_box_mesh(vis_root, Vector3(5.0, 1.3, sx), Vector3(0.36, 2.6, 0.36), beam_mat)

	for rx: float in [-3.5, 0.0, 3.5]:
		_add_box_mesh(vis_root, Vector3(rx, 3.35, 0.0), Vector3(0.28, 0.28, 9.2), beam_mat)
	_add_box_mesh(vis_root, Vector3(-7.6, 2.72, -4.2), Vector3(4.8, 0.22, 0.24), beam_mat)

	var basis := Basis(Vector3.UP, yaw)
	_add_local_breakable(breakables, Breakables.KIND_PAPER_DOOR, origin, basis, yaw, Vector3(0.0, 0.0, -4.0), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_PAPER_DOOR, origin, basis, yaw, Vector3(5.0, 0.0, 0.0), PI * 0.5)
	for fx: float in [-6.8, -4.0, 4.0, 6.8]:
		_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(fx, 0.0, -8.2), 0.0)
	for fz: float in [-5.2, 5.2]:
		_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(8.5, 0.0, fz), PI * 0.5)
	_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(-1.8, 0.0, -8.4), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(1.8, 0.0, -8.4), 0.0)


static func _build_graveyard(
	col_root: Node3D,
	vis_root: Node3D,
	origin: Vector3,
	yaw: float,
	breakables: Breakables,
	rng: SeededRng,
) -> void:
	var stone_mat: Material = CelMaterials.make_cel_or_standard(Color(0.26, 0.28, 0.33, 1.0), Color.BLACK, 0.0, 0.015, true, 0.94)
	var moss_mat: Material = CelMaterials.make_cel_or_standard(Color(0.20, 0.24, 0.26, 1.0), Color.BLACK, 0.0, 0.014, true, 0.92)
	var body := _make_static_body("GraveyardWalls", col_root)

	# Low perimeter stone walls with 4 wide cardinal gateways.
	var wall_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.6, 0.85, -9.2), "size": Vector3(6.4, 1.7, 0.55)},
		{"pos": Vector3(5.6, 0.85, -9.2), "size": Vector3(6.4, 1.7, 0.55)},
		{"pos": Vector3(-5.6, 0.85, 9.2), "size": Vector3(6.4, 1.7, 0.55)},
		{"pos": Vector3(5.6, 0.85, 9.2), "size": Vector3(6.4, 1.7, 0.55)},
		{"pos": Vector3(-9.2, 0.85, -5.6), "size": Vector3(0.55, 1.7, 6.4)},
		{"pos": Vector3(-9.2, 0.85, 5.6), "size": Vector3(0.55, 1.7, 6.4)},
		{"pos": Vector3(9.2, 0.85, -5.6), "size": Vector3(0.55, 1.7, 6.4)},
		{"pos": Vector3(9.2, 0.85, 5.6), "size": Vector3(0.55, 1.7, 6.4)},
	]
	for spec: Dictionary in wall_specs:
		_add_box_collider(body, spec["pos"] as Vector3, spec["size"] as Vector3)
		_add_box_mesh(vis_root, spec["pos"] as Vector3, spec["size"] as Vector3, moss_mat)

	# Central memorial stele + 10 staggered stone headstones.
	_add_box_collider(body, Vector3(0.0, 1.35, 0.0), Vector3(1.5, 2.7, 1.5))
	_add_box_mesh(vis_root, Vector3(0.0, 0.35, 0.0), Vector3(1.8, 0.7, 1.8), moss_mat)
	_add_box_mesh(vis_root, Vector3(0.0, 1.6, 0.0), Vector3(0.95, 2.2, 0.55), stone_mat)

	var headstone_coords: Array[Vector2] = [
		Vector2(-5.4, -5.0), Vector2(-2.6, -5.4), Vector2(2.8, -5.2), Vector2(5.6, -4.8),
		Vector2(-5.6, 0.2), Vector2(5.6, -0.2),
		Vector2(-5.2, 5.0), Vector2(-2.4, 5.4), Vector2(2.6, 5.2), Vector2(5.4, 4.8),
	]
	for hc: Vector2 in headstone_coords:
		var h_tall: float = lerpf(1.25, 1.85, rng.next_float())
		_add_box_collider(body, Vector3(hc.x, h_tall * 0.5, hc.y), Vector3(0.75, h_tall, 0.5))
		var stone: MeshInstance3D = _add_box_mesh(vis_root, Vector3(hc.x, h_tall * 0.5, hc.y), Vector3(0.62, h_tall, 0.34), stone_mat)
		stone.rotation.z = lerpf(-0.09, 0.09, rng.next_float())
		stone.rotation.y = lerpf(-0.18, 0.18, rng.next_float())

	var basis := Basis(Vector3.UP, yaw)
	for sx: float in [-2.2, 2.2]:
		_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(sx, 0.0, 9.6), 0.0)
		_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(sx, 0.0, -9.6), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(0.0, 0.0, 9.2), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(9.2, 0.0, 0.0), PI * 0.5)


static func _build_pond_shrine(
	col_root: Node3D,
	vis_root: Node3D,
	origin: Vector3,
	yaw: float,
	breakables: Breakables,
) -> void:
	var stone_mat: Material = CelMaterials.make_cel_or_standard(Color(0.28, 0.30, 0.36, 1.0), Color.BLACK, 0.0, 0.015, true, 0.9)
	var wood_mat: Material = CelMaterials.make_cel_or_standard(Color(0.22, 0.14, 0.12, 1.0), Color.BLACK, 0.0, 0.014, true, 0.86)
	var roof_mat: Material = CelMaterials.make_cel_or_standard(Color(0.14, 0.17, 0.24, 1.0), Color.BLACK, 0.0, 0.016, true, 0.85)
	var body := _make_static_body("PondShrineStructure", col_root)

	# Low walkable central pavilion dais (0.22 m step) with 4 corner pillars and cel-shaded roof.
	_add_box_mesh(vis_root, Vector3(0.0, 0.11, 0.0), Vector3(4.6, 0.22, 4.6), stone_mat)
	for sx: float in [-1.85, 1.85]:
		for sz: float in [-1.85, 1.85]:
			_add_cyl_collider(body, Vector3(sx, 1.6, sz), 0.24, 3.2)
			_add_box_mesh(vis_root, Vector3(sx, 1.6, sz), Vector3(0.32, 3.2, 0.32), wood_mat)
	_add_box_mesh(vis_root, Vector3(0.0, 3.35, 0.0), Vector3(5.6, 0.42, 5.6), roof_mat)
	_add_box_mesh(vis_root, Vector3(0.0, 3.72, 0.0), Vector3(3.8, 0.34, 3.8), roof_mat)

	# Pond perimeter stone rim blocks (0.65 m > agent_max_climb) with colliders and 4 cardinal wading entries.
	var ring_n: int = 12
	for i: int in range(ring_n):
		if i % 3 == 0:
			continue
		var ang: float = float(i) * TAU / float(ring_n)
		var pos := Vector3(cos(ang) * YugureLayout.POND_SHRINE_WATER_RADIUS, 0.325, sin(ang) * YugureLayout.POND_SHRINE_WATER_RADIUS)
		var rot_y: float = -ang + PI * 0.5
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.4, 0.65, 0.55)
		col.shape = shape
		col.position = pos
		col.rotation.y = rot_y
		body.add_child(col)
		var curb: MeshInstance3D = _add_box_mesh(vis_root, pos, Vector3(3.4, 0.65, 0.55), stone_mat)
		curb.rotation.y = rot_y

	# Reuse prop_torii.glb at the southern pond approach.
	var torii_pos := Vector3(0.0, 0.0, 8.8)
	for sx: float in [-1.0, 1.0]:
		_add_cyl_collider(body, torii_pos + Vector3(sx * 2.65, 2.6, 0.0), 0.36, 5.2)
	var torii_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_TORII)
	if torii_model != null:
		torii_model.name = "ToriiModel"
		torii_model.position = torii_pos
		vis_root.add_child(torii_model)
		CelMaterials.apply_to_tree(torii_model, 0.020, true, true)

	var basis := Basis(Vector3.UP, yaw)
	for sx: float in [-4.0, 4.0]:
		_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(sx, 0.0, 8.8), 0.0)
		_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(sx, 0.0, -8.8), 0.0)


static func _build_bamboo_grove(
	col_root: Node3D,
	vis_root: Node3D,
	origin: Vector3,
	yaw: float,
	breakables: Breakables,
	rng: SeededRng,
) -> void:
	var rock_mat: Material = CelMaterials.make_cel_or_standard(Color(0.22, 0.25, 0.28, 1.0), Color.BLACK, 0.0, 0.015, true, 0.94)
	var body := _make_static_body("BambooGroveBoulders", col_root)

	# Five mossy boulders / dense root clumps baked into navmesh around the central clearing.
	var clump_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.8, 0.95, -4.6), "size": Vector3(2.4, 1.9, 2.1)},
		{"pos": Vector3(6.2, 0.85, -5.0), "size": Vector3(2.2, 1.7, 2.4)},
		{"pos": Vector3(-6.4, 0.90, 5.2), "size": Vector3(2.5, 1.8, 2.0)},
		{"pos": Vector3(5.6, 1.05, 5.6), "size": Vector3(2.3, 2.1, 2.3)},
		{"pos": Vector3(0.0, 0.80, -7.8), "size": Vector3(2.8, 1.6, 1.9)},
	]
	for spec: Dictionary in clump_specs:
		_add_box_collider(body, spec["pos"] as Vector3, spec["size"] as Vector3)
		_add_box_mesh(vis_root, spec["pos"] as Vector3, spec["size"] as Vector3, rock_mat)

	# Instanced cel-shaded bamboo stalks around the clearing (single draw call, shadow off).
	var stalk_mesh := CylinderMesh.new()
	stalk_mesh.top_radius = 0.065
	stalk_mesh.bottom_radius = 0.095
	stalk_mesh.height = 1.0
	stalk_mesh.radial_segments = 6
	stalk_mesh.rings = 1

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stalk_mesh
	mm.instance_count = _BAMBOO_STALK_COUNT
	var placed: int = 0
	var attempts: int = 0
	while placed < _BAMBOO_STALK_COUNT and attempts < _BAMBOO_STALK_COUNT * 8:
		attempts += 1
		var ang: float = rng.next_float() * TAU
		var rad: float = lerpf(4.2, 11.4, sqrt(rng.next_float()))
		var sx: float = cos(ang) * rad
		var sz: float = sin(ang) * rad
		var inside_clump: bool = false
		for spec: Dictionary in clump_specs:
			var cp: Vector3 = spec["pos"] as Vector3
			var cs: Vector3 = spec["size"] as Vector3
			if absf(sx - cp.x) <= cs.x * 0.5 + 0.3 and absf(sz - cp.z) <= cs.z * 0.5 + 0.3:
				inside_clump = true
				break
		if inside_clump:
			continue
		var h: float = lerpf(3.8, 7.2, rng.next_float())
		var tilt_x: float = lerpf(-0.08, 0.08, rng.next_float())
		var tilt_z: float = lerpf(-0.08, 0.08, rng.next_float())
		var b: Basis = Basis.from_euler(Vector3(tilt_x, rng.next_float() * TAU, tilt_z)).scaled_local(Vector3(1.0, h, 1.0))
		mm.set_instance_transform(placed, Transform3D(b, Vector3(sx, h * 0.5, sz)))
		placed += 1
	if placed < _BAMBOO_STALK_COUNT:
		mm.visible_instance_count = placed

	var bamboo_mi := MultiMeshInstance3D.new()
	bamboo_mi.name = "BambooStalks"
	bamboo_mi.multimesh = mm
	bamboo_mi.material_override = CelMaterials.make_cel_or_standard(Color(0.18, 0.30, 0.25, 1.0), Color.BLACK, 0.0, 0.012, false, 0.85)
	bamboo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis_root.add_child(bamboo_mi)

	var basis := Basis(Vector3.UP, yaw)
	_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(-3.0, 0.0, 8.0), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_FENCE, origin, basis, yaw, Vector3(3.0, 0.0, 8.0), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(-2.4, 0.0, 4.0), 0.0)
	_add_local_breakable(breakables, Breakables.KIND_STONE_LANTERN, origin, basis, yaw, Vector3(2.4, 0.0, -4.0), 0.0)


static func _make_static_body(body_name: String, parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	parent.add_child(body)
	return body


static func _add_box_collider(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)


static func _add_cyl_collider(body: StaticBody3D, pos: Vector3, radius: float, height: float) -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	col.position = pos
	body.add_child(col)


static func _add_box_mesh(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _add_local_breakable(
	breakables: Breakables,
	kind: StringName,
	origin: Vector3,
	basis: Basis,
	yaw: float,
	local_pos: Vector3,
	local_rot_y: float,
) -> void:
	if breakables == null:
		return
	var world_pos: Vector3 = origin + basis * local_pos
	world_pos.y = YugureLayout.height_at(world_pos.x, world_pos.z)
	breakables.add_prop(kind, world_pos, yaw + local_rot_y)
