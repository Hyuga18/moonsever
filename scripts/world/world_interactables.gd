class_name WorldInteractables
extends Node3D

const KIND_SHRINE: StringName = &"shrine"
const KIND_SURVIVOR: StringName = &"survivor"
const KIND_NOTE: StringName = &"note"

var _shrines: Array[Dictionary] = []
var _ruins: Array[Dictionary] = []
var _survivor: Dictionary = {}
var _note: Dictionary = {}


func _exit_tree() -> void:
	_shrines.clear()
	_ruins.clear()
	_survivor.clear()
	_note.clear()


func clear_all() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_shrines.clear()
	_ruins.clear()
	_survivor.clear()
	_note.clear()


func build_from_layout(layout: Dictionary) -> void:
	clear_all()
	for isl_v: Variant in layout.get("ruin_islands", []) as Array:
		var isl: Dictionary = (isl_v as Dictionary).duplicate()
		isl["discovered"] = false
		_ruins.append(isl)

	for sh_v: Variant in layout.get("shrines", []) as Array:
		var sh: Dictionary = (sh_v as Dictionary).duplicate()
		sh["kindled"] = false
		sh["discovered"] = false
		var node: Node3D = _build_shrine_node(sh)
		sh["node"] = node
		_shrines.append(sh)

	var raw_surv: Dictionary = layout.get("survivor", {}) as Dictionary
	if not raw_surv.is_empty():
		_survivor = raw_surv.duplicate()
		_survivor["rescued"] = false
		_survivor["discovered"] = false
		_survivor["node"] = _build_survivor_node(_survivor)

	var raw_note: Dictionary = layout.get("teacher_note", {}) as Dictionary
	if not raw_note.is_empty():
		_note = raw_note.duplicate()
		_note["collected"] = false
		_note["discovered"] = false
		_note["node"] = _build_note_node(_note)


func shrine_count() -> int:
	return _shrines.size()


func get_shrines() -> Array[Dictionary]:
	return _shrines


func get_survivor() -> Dictionary:
	return _survivor


func get_teacher_note() -> Dictionary:
	return _note


func is_survivor_discovered() -> bool:
	return bool(_survivor.get("discovered", false))


func is_survivor_rescued() -> bool:
	return bool(_survivor.get("rescued", false))


func is_note_collected() -> bool:
	return bool(_note.get("collected", false))


func update_chunk_visibility(active_flags: PackedByteArray, grid: int) -> void:
	if active_flags.size() < grid * grid:
		return
	for sh: Dictionary in _shrines:
		var n: Node3D = sh.get("node", null) as Node3D
		if is_instance_valid(n):
			var c: Vector2i = sh["chunk"] as Vector2i
			var idx: int = c.y * grid + c.x
			if idx >= 0 and idx < active_flags.size():
				n.visible = active_flags[idx] != 0
	if not _survivor.is_empty():
		var sn: Node3D = _survivor.get("node", null) as Node3D
		if is_instance_valid(sn):
			var c: Vector2i = _survivor["chunk"] as Vector2i
			var idx: int = c.y * grid + c.x
			if idx >= 0 and idx < active_flags.size():
				sn.visible = (not bool(_survivor["rescued"])) and active_flags[idx] != 0
	if not _note.is_empty():
		var nn: Node3D = _note.get("node", null) as Node3D
		if is_instance_valid(nn):
			var c: Vector2i = _note["chunk"] as Vector2i
			var idx: int = c.y * grid + c.x
			if idx >= 0 and idx < active_flags.size():
				nn.visible = active_flags[idx] != 0


func update_discovery(player_xz: Vector2) -> void:
	if not player_xz.is_finite():
		return
	var r_sq: float = Tuning.DISCOVERY_RADIUS * Tuning.DISCOVERY_RADIUS
	for isl: Dictionary in _ruins:
		if not bool(isl["discovered"]) and player_xz.distance_squared_to(isl["center"] as Vector2) <= r_sq:
			isl["discovered"] = true
	for sh: Dictionary in _shrines:
		if not bool(sh["discovered"]) and player_xz.distance_squared_to(sh["center"] as Vector2) <= r_sq:
			sh["discovered"] = true
	if not _survivor.is_empty() and not bool(_survivor["discovered"]):
		if player_xz.distance_squared_to(_survivor["center"] as Vector2) <= r_sq:
			_survivor["discovered"] = true
	if not _note.is_empty() and not bool(_note["discovered"]):
		if player_xz.distance_squared_to(_note["center"] as Vector2) <= r_sq:
			_note["discovered"] = true


func is_in_safe_shrine(pos_xz: Vector2) -> bool:
	if not pos_xz.is_finite():
		return false
	for sh: Dictionary in _shrines:
		if not bool(sh["kindled"]):
			continue
		var r: float = float(sh.get("safe_radius", Tuning.SHRINE_SAFE_RADIUS))
		if pos_xz.distance_squared_to(sh["center"] as Vector2) <= r * r:
			return true
	return false


func nearest_interactable(player_xz: Vector2) -> Dictionary:
	if not player_xz.is_finite():
		return {}
	var best_d_sq: float = Tuning.INTERACT_RADIUS * Tuning.INTERACT_RADIUS
	var best: Dictionary = {}

	for i: int in range(_shrines.size()):
		var sh: Dictionary = _shrines[i]
		if bool(sh["kindled"]):
			continue
		var d_sq: float = player_xz.distance_squared_to(sh["center"] as Vector2)
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best = {
				"kind": KIND_SHRINE,
				"index": i,
				"label": "Kindle %s" % String(sh["name"]),
				"center": sh["center"],
			}

	if not _survivor.is_empty() and not bool(_survivor["rescued"]):
		var sd_sq: float = player_xz.distance_squared_to(_survivor["center"] as Vector2)
		if sd_sq <= best_d_sq:
			best_d_sq = sd_sq
			best = {
				"kind": KIND_SURVIVOR,
				"id": _survivor["id"],
				"label": "Rescue %s" % String(_survivor["name"]),
				"center": _survivor["center"],
			}

	if not _note.is_empty():
		var nd_sq: float = player_xz.distance_squared_to(_note["center"] as Vector2)
		if nd_sq <= best_d_sq:
			best_d_sq = nd_sq
			var verb: String = "Re-read" if bool(_note["collected"]) else "Read"
			best = {
				"kind": KIND_NOTE,
				"id": _note["id"],
				"label": "%s %s" % [verb, String(_note["title"])],
				"center": _note["center"],
			}

	return best


func kindle_shrine(index: int) -> Dictionary:
	if index < 0 or index >= _shrines.size():
		return {}
	var sh: Dictionary = _shrines[index]
	if bool(sh["kindled"]):
		return {}
	sh["kindled"] = true
	sh["discovered"] = true
	var root: Node3D = sh.get("node", null) as Node3D
	if is_instance_valid(root):
		var flame: MeshInstance3D = root.get_node_or_null("HearthFlame") as MeshInstance3D
		if flame != null:
			flame.visible = true
		var safe_ring: MeshInstance3D = root.get_node_or_null("SafeRing") as MeshInstance3D
		if safe_ring != null:
			safe_ring.visible = true
		var beacon: MeshInstance3D = root.get_node_or_null("DeadBeacon") as MeshInstance3D
		if beacon != null:
			beacon.visible = false
		var light: OmniLight3D = root.get_node_or_null("ShrineLight") as OmniLight3D
		if light != null:
			light.light_color = Color(1.0, 0.72, 0.32, 1.0)
			light.light_energy = 3.2
			light.omni_range = Tuning.SHRINE_SAFE_RADIUS + 2.0
	return sh


func rescue_survivor() -> Dictionary:
	if _survivor.is_empty() or bool(_survivor["rescued"]):
		return {}
	_survivor["rescued"] = true
	_survivor["discovered"] = true
	var root: Node3D = _survivor.get("node", null) as Node3D
	if is_instance_valid(root):
		root.visible = false
	return _survivor


func collect_teacher_note() -> Dictionary:
	if _note.is_empty():
		return {}
	_note["collected"] = true
	_note["discovered"] = true
	var root: Node3D = _note.get("node", null) as Node3D
	if is_instance_valid(root):
		var light: OmniLight3D = root.get_node_or_null("NoteLight") as OmniLight3D
		if light != null:
			light.light_energy = 0.6
	return _note


func get_map_snapshot() -> Dictionary:
	return {
		"ruins": _ruins,
		"shrines": _shrines,
		"survivor": _survivor,
		"teacher_note": _note,
	}


func _build_shrine_node(sh: Dictionary) -> Node3D:
	var c: Vector2 = sh["center"] as Vector2
	var y: float = float(sh["pad_y"])
	var root := Node3D.new()
	root.name = "Shrine_%d" % int(sh["index"])
	root.position = Vector3(c.x, y, c.y)
	add_child(root)

	var stone_mat: Material = CelMaterials.make_cel_or_standard(Color(0.28, 0.30, 0.36, 1.0), Color.BLACK, 0.0, 0.015, true, 0.92)
	var roof_mat: Material = CelMaterials.make_cel_or_standard(Color(0.16, 0.19, 0.27, 1.0), Color.BLACK, 0.0, 0.016, true, 0.86)

	var base := MeshInstance3D.new()
	var base_box := BoxMesh.new()
	base_box.size = Vector3(2.2, 0.45, 2.2)
	base.mesh = base_box
	base.position = Vector3(0.0, 0.225, 0.0)
	base.material_override = stone_mat
	root.add_child(base)

	var altar := MeshInstance3D.new()
	var altar_box := BoxMesh.new()
	altar_box.size = Vector3(1.1, 1.4, 1.1)
	altar.mesh = altar_box
	altar.position = Vector3(0.0, 1.15, 0.0)
	altar.material_override = stone_mat
	root.add_child(altar)

	var roof := MeshInstance3D.new()
	var roof_box := BoxMesh.new()
	roof_box.size = Vector3(2.5, 0.32, 2.5)
	roof.mesh = roof_box
	roof.position = Vector3(0.0, 2.15, 0.0)
	roof.material_override = roof_mat
	root.add_child(roof)

	# Unlit faint pale-blue wisp pillar visible before kindling.
	var dead_beacon := MeshInstance3D.new()
	dead_beacon.name = "DeadBeacon"
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.14
	b_cyl.bottom_radius = 0.24
	b_cyl.height = 4.5
	dead_beacon.mesh = b_cyl
	dead_beacon.position = Vector3(0.0, 2.4, 0.0)
	var db_mat := StandardMaterial3D.new()
	db_mat.albedo_color = Color(0.50, 0.72, 0.95, 0.34)
	db_mat.emission_enabled = true
	db_mat.emission = Color(0.55, 0.78, 1.0, 1.0)
	db_mat.emission_energy_multiplier = 1.4
	db_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	db_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dead_beacon.material_override = db_mat
	dead_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dead_beacon)

	# Warm amber flame and 10 m safe-zone ring enabled once kindled.
	var flame := MeshInstance3D.new()
	flame.name = "HearthFlame"
	var f_sphere := SphereMesh.new()
	f_sphere.radius = 0.36
	f_sphere.height = 0.72
	flame.mesh = f_sphere
	flame.position = Vector3(0.0, 1.65, 0.0)
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_color = Color(1.0, 0.78, 0.32, 1.0)
	f_mat.emission_enabled = true
	f_mat.emission = Color(1.0, 0.62, 0.18, 1.0)
	f_mat.emission_energy_multiplier = 2.8
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.material_override = f_mat
	flame.visible = false
	root.add_child(flame)

	var safe_ring := MeshInstance3D.new()
	safe_ring.name = "SafeRing"
	var torus := TorusMesh.new()
	torus.inner_radius = Tuning.SHRINE_SAFE_RADIUS - 0.18
	torus.outer_radius = Tuning.SHRINE_SAFE_RADIUS + 0.08
	torus.rings = 32
	torus.ring_segments = 6
	safe_ring.mesh = torus
	safe_ring.position = Vector3(0.0, 0.16, 0.0)
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(1.0, 0.72, 0.28, 0.68)
	r_mat.emission_enabled = true
	r_mat.emission = Color(1.0, 0.66, 0.24, 1.0)
	r_mat.emission_energy_multiplier = 1.9
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	safe_ring.material_override = r_mat
	safe_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	safe_ring.visible = false
	root.add_child(safe_ring)

	var light := OmniLight3D.new()
	light.name = "ShrineLight"
	light.position = Vector3(0.0, 1.9, 0.0)
	light.light_color = Color(0.55, 0.76, 1.0, 1.0)
	light.light_energy = 1.0
	light.omni_range = 4.5
	light.shadow_enabled = false
	root.add_child(light)
	return root


func _build_survivor_node(surv: Dictionary) -> Node3D:
	var c: Vector2 = surv["center"] as Vector2
	var y: float = float(surv["pad_y"])
	var root := Node3D.new()
	root.name = "Survivor_%s" % String(surv["id"])
	root.position = Vector3(c.x, y, c.y)
	add_child(root)

	var cloak_mat: Material = CelMaterials.make_cel_or_standard(Color(0.24, 0.36, 0.33, 1.0), Color.BLACK, 0.0, 0.015, true, 0.88)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.34
	cap.height = 1.35
	body.mesh = cap
	body.position = Vector3(0.0, 0.68, 0.0)
	body.material_override = cloak_mat
	root.add_child(body)

	var lantern := MeshInstance3D.new()
	var l_box := BoxMesh.new()
	l_box.size = Vector3(0.26, 0.34, 0.26)
	lantern.mesh = l_box
	lantern.position = Vector3(0.45, 0.38, 0.2)
	lantern.material_override = CelMaterials.make_cel_or_standard(Color(0.68, 0.96, 0.80, 1.0), Color(0.45, 0.92, 0.68, 1.0), 2.2, 0.0, false, 0.7)
	root.add_child(lantern)

	var light := OmniLight3D.new()
	light.position = Vector3(0.45, 0.8, 0.2)
	light.light_color = Color(0.55, 0.95, 0.75, 1.0)
	light.light_energy = 1.8
	light.omni_range = 6.5
	light.shadow_enabled = false
	root.add_child(light)
	return root


func _build_note_node(note: Dictionary) -> Node3D:
	var c: Vector2 = note["center"] as Vector2
	var y: float = float(note["pad_y"])
	var root := Node3D.new()
	root.name = "TeacherNote_%s" % String(note["id"])
	root.position = Vector3(c.x, y, c.y)
	add_child(root)

	var post := MeshInstance3D.new()
	var post_box := BoxMesh.new()
	post_box.size = Vector3(0.24, 1.15, 0.24)
	post.mesh = post_box
	post.position = Vector3(0.0, 0.575, 0.0)
	post.material_override = CelMaterials.make_cel_or_standard(Color(0.24, 0.18, 0.14, 1.0), Color.BLACK, 0.0, 0.014, true, 0.9)
	root.add_child(post)

	var scroll := MeshInstance3D.new()
	var s_box := BoxMesh.new()
	s_box.size = Vector3(0.48, 0.06, 0.34)
	scroll.mesh = s_box
	scroll.position = Vector3(0.0, 1.22, 0.0)
	scroll.rotation.x = 0.28
	scroll.material_override = CelMaterials.make_cel_or_standard(Color(0.96, 0.91, 0.78, 1.0), Color(0.95, 0.86, 0.55, 1.0), 1.6, 0.0, false, 0.75)
	root.add_child(scroll)

	var light := OmniLight3D.new()
	light.name = "NoteLight"
	light.position = Vector3(0.0, 1.5, 0.0)
	light.light_color = Color(0.98, 0.88, 0.62, 1.0)
	light.light_energy = 1.6
	light.omni_range = 5.5
	light.shadow_enabled = false
	root.add_child(light)
	return root
