class_name Breakables
extends Node3D

const KIND_FENCE: StringName = &"fence"
const KIND_STONE_LANTERN: StringName = &"stone_lantern"
const KIND_PAPER_DOOR: StringName = &"paper_door"
const DEBRIS_LIFETIME: float = 8.0

var _props: Array[Dictionary] = []
var _debris: Array[Dictionary] = []
var _materials: Dictionary = {}


func _ready() -> void:
	_ensure_materials()


func _exit_tree() -> void:
	_props.clear()
	_debris.clear()


func _physics_process(delta: float) -> void:
	for i: int in range(_debris.size() - 1, -1, -1):
		var entry: Dictionary = _debris[i]
		var rem: float = float(entry["remaining"]) - delta
		entry["remaining"] = rem
		if rem <= 0.0:
			var body: Node = entry["body"] as Node
			if is_instance_valid(body):
				body.queue_free()
			_debris.remove_at(i)


func clear_all() -> void:
	for entry: Dictionary in _props:
		var body: StaticBody3D = entry.get("body", null) as StaticBody3D
		if is_instance_valid(body):
			body.collision_layer = 0
			if body.get_parent() == self:
				remove_child(body)
			body.queue_free()
	_props.clear()
	for entry: Dictionary in _debris:
		var body: Node = entry.get("body", null) as Node
		if is_instance_valid(body):
			if body.get_parent() == self:
				remove_child(body)
			body.queue_free()
	_debris.clear()


func active_prop_count() -> int:
	return _props.size()


func active_debris_count() -> int:
	return _debris.size()


func add_prop(kind: StringName, pos: Vector3, rot_y: float = 0.0) -> StaticBody3D:
	_ensure_materials()
	var spec: Dictionary = _prop_spec(kind)
	var body := StaticBody3D.new()
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	var col_size: Vector3 = spec["collider_size"] as Vector3
	box_shape.size = col_size
	col.shape = box_shape
	col.position = spec["collider_offset"] as Vector3
	body.add_child(col)

	var obs := NavigationObstacle3D.new()
	obs.name = "NavObstacle"
	obs.avoidance_enabled = true
	obs.affect_navigation_mesh = false
	obs.height = col_size.y
	obs.radius = float(spec["radius"])
	body.add_child(obs)

	var pieces: Array[Dictionary] = spec["pieces"] as Array[Dictionary]
	var model_path: String = String(spec.get("model", ""))
	var model: Node3D = CelMaterials.load_model(model_path) if not model_path.is_empty() else null
	if model != null:
		model.name = "PropModel"
		body.add_child(model)
		CelMaterials.apply_to_tree(model, 0.015, true, true)
	else:
		for p: Dictionary in pieces:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = p["size"] as Vector3
			mi.mesh = bm
			mi.position = p["offset"] as Vector3
			mi.material_override = _materials[p["mat"]] as Material
			body.add_child(mi)

	add_child(body)
	_props.append({
		"body": body,
		"kind": kind,
		"center_offset": spec["collider_offset"] as Vector3,
		"radius": float(spec["radius"]),
		"pieces": pieces,
		"chunk": YugureLayout.chunk_of(Vector2(pos.x, pos.z)),
	})
	return body


func update_chunk_visibility(active_flags: PackedByteArray, grid: int) -> void:
	if active_flags.size() < grid * grid:
		return
	for entry: Dictionary in _props:
		var body: StaticBody3D = entry.get("body", null) as StaticBody3D
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var c: Vector2i = entry["chunk"] as Vector2i
		var idx: int = c.y * grid + c.x
		if idx >= 0 and idx < active_flags.size():
			body.visible = active_flags[idx] != 0


func hit_at(origin: Vector3, radius: float, impulse: float) -> int:
	if not origin.is_finite() or not is_finite(radius) or not is_finite(impulse) or radius < 0.0:
		return 0
	var broken: int = 0
	var clamped_imp: float = clampf(impulse, 1.0, 20.0)
	for i: int in range(_props.size() - 1, -1, -1):
		var entry: Dictionary = _props[i]
		var body: StaticBody3D = entry["body"] as StaticBody3D
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			_props.remove_at(i)
			continue
		var center: Vector3 = body.global_transform * (entry["center_offset"] as Vector3)
		var hit_dist: float = radius + float(entry["radius"])
		if origin.distance_squared_to(center) > hit_dist * hit_dist:
			continue

		var xform: Transform3D = body.global_transform
		var pieces: Array[Dictionary] = entry["pieces"] as Array[Dictionary]
		_props.remove_at(i)
		body.collision_layer = 0
		if body.get_parent() == self:
			remove_child(body)
		body.queue_free()
		_spawn_debris(xform, pieces, origin, clamped_imp)
		broken += 1
	return broken


func _spawn_debris(
	base_xform: Transform3D,
	pieces: Array[Dictionary],
	origin: Vector3,
	impulse: float,
) -> void:
	for idx: int in range(pieces.size()):
		var p: Dictionary = pieces[idx]
		var rb := RigidBody3D.new()
		# Debris tumbles against world geometry only so it never snags player/enemy movement or camera.
		rb.collision_layer = 0
		rb.collision_mask = Tuning.LAYER_WORLD
		rb.mass = 1.2

		var p_size: Vector3 = p["size"] as Vector3
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = p_size
		col.shape = shape
		rb.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p_size
		mi.mesh = bm
		mi.material_override = _materials[p["mat"]] as Material
		rb.add_child(mi)

		add_child(rb)
		var world_pos: Vector3 = base_xform * (p["offset"] as Vector3)
		rb.global_transform = Transform3D(base_xform.basis, world_pos)

		var outward: Vector3 = world_pos - origin
		outward.y = 0.0
		if outward.length_squared() < 1e-4:
			var angle: float = float(idx) * 2.1
			outward = Vector3(cos(angle), 0.0, sin(angle))
		var push_dir: Vector3 = (outward.normalized() + Vector3(0.0, 0.55, 0.0)).normalized()
		rb.apply_central_impulse(push_dir * (impulse * rb.mass))
		rb.angular_velocity = Vector3(
			float((idx % 3) - 1) * 3.5,
			float(((idx + 1) % 3) - 1) * 4.0,
			float(((idx + 2) % 3) - 1) * 3.5,
		)
		_debris.append({"body": rb, "remaining": DEBRIS_LIFETIME})


func _prop_spec(kind: StringName) -> Dictionary:
	if kind == KIND_STONE_LANTERN:
		var pieces: Array[Dictionary] = [
			{"offset": Vector3(0.0, 0.25, 0.0), "size": Vector3(0.75, 0.5, 0.75), "mat": &"stone"},
			{"offset": Vector3(0.0, 0.9, 0.0), "size": Vector3(0.36, 0.8, 0.36), "mat": &"stone"},
			{"offset": Vector3(0.0, 1.5, 0.0), "size": Vector3(0.56, 0.42, 0.56), "mat": &"glow"},
			{"offset": Vector3(0.0, 1.88, 0.0), "size": Vector3(0.88, 0.28, 0.88), "mat": &"stone"},
		]
		return {
			"model": CelMaterials.MODEL_STONE_LANTERN,
			"collider_size": Vector3(0.88, 2.0, 0.88),
			"collider_offset": Vector3(0.0, 1.0, 0.0),
			"radius": 0.65,
			"pieces": pieces,
		}
	if kind == KIND_PAPER_DOOR:
		var pieces: Array[Dictionary] = [
			{"offset": Vector3(-0.78, 1.2, 0.0), "size": Vector3(0.14, 2.4, 0.14), "mat": &"wood"},
			{"offset": Vector3(0.78, 1.2, 0.0), "size": Vector3(0.14, 2.4, 0.14), "mat": &"wood"},
			{"offset": Vector3(0.0, 1.7, 0.0), "size": Vector3(1.42, 1.15, 0.08), "mat": &"paper"},
			{"offset": Vector3(0.0, 0.6, 0.0), "size": Vector3(1.42, 1.0, 0.08), "mat": &"paper"},
		]
		return {
			"model": CelMaterials.MODEL_PAPER_DOOR,
			"collider_size": Vector3(1.75, 2.4, 0.22),
			"collider_offset": Vector3(0.0, 1.2, 0.0),
			"radius": 1.0,
			"pieces": pieces,
		}
	# Default: fence
	var fence_pieces: Array[Dictionary] = [
		{"offset": Vector3(-1.1, 0.55, 0.0), "size": Vector3(0.18, 1.1, 0.18), "mat": &"wood"},
		{"offset": Vector3(1.1, 0.55, 0.0), "size": Vector3(0.18, 1.1, 0.18), "mat": &"wood"},
		{"offset": Vector3(0.0, 0.82, 0.0), "size": Vector3(2.4, 0.16, 0.12), "mat": &"wood"},
		{"offset": Vector3(0.0, 0.36, 0.0), "size": Vector3(2.4, 0.16, 0.12), "mat": &"wood"},
	]
	return {
		"model": CelMaterials.MODEL_FENCE,
		"collider_size": Vector3(2.5, 1.15, 0.3),
		"collider_offset": Vector3(0.0, 0.575, 0.0),
		"radius": 1.25,
		"pieces": fence_pieces,
	}


func _ensure_materials() -> void:
	if not _materials.is_empty():
		return
	_materials[&"wood"] = CelMaterials.make_cel_or_standard(Color(0.29, 0.23, 0.16, 1.0), Color.BLACK, 0.0, 0.012, true, 0.88)
	_materials[&"stone"] = CelMaterials.make_cel_or_standard(Color(0.23, 0.24, 0.29, 1.0), Color.BLACK, 0.0, 0.012, true, 0.92)
	_materials[&"paper"] = CelMaterials.make_cel_or_standard(Color(0.84, 0.81, 0.74, 1.0), Color(0.84, 0.81, 0.74, 1.0), 0.12, 0.01, false, 0.78)
	_materials[&"glow"] = CelMaterials.make_cel_or_standard(Color(1.0, 0.89, 0.62, 1.0), Color(1.0, 0.68, 0.26, 1.0), 1.9, 0.0, false, 0.85)
