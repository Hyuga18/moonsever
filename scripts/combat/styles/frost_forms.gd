class_name FrostForms
extends RefCounted
## Frost Style Forms: F2 Ice Wall, F3 frost dash trail, Frost Realm tick.
## FormRunner owns input, combo, Spirit, and the shared hit/VFX helpers used here.

var ice_wall: StaticBody3D = null

var _r: FormRunner
var _ice_wall_left: float = 0.0


func _init(runner: FormRunner) -> void:
	_r = runner


func clear_ice_wall() -> void:
	if is_instance_valid(ice_wall):
		ice_wall.collision_layer = 0
		ice_wall.queue_free()
	ice_wall = null
	_ice_wall_left = 0.0


func has_active_ice_wall() -> bool:
	return is_instance_valid(ice_wall) and _ice_wall_left > 0.0


func spawn_ice_wall(now: float) -> void:
	clear_ice_wall()
	var player: PlayerController = _r._player
	var dir: Vector2 = player.facing.normalized()
	var right := Vector2(-dir.y, dir.x)
	var wx: float = player.global_position.x + dir.x * Tuning.FROST_F2_WALL_DIST
	var wz: float = player.global_position.z + dir.y * Tuning.FROST_F2_WALL_DIST
	var wy: float = YugureField.height_at(wx, wz)
	var wall_center := Vector3(wx, wy + Tuning.FROST_F2_WALL_HEIGHT * 0.5, wz)

	var body := StaticBody3D.new()
	body.name = "FrostIceWall"
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	var col_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(Tuning.FROST_F2_WALL_WIDTH, Tuning.FROST_F2_WALL_HEIGHT, Tuning.FROST_F2_WALL_DEPTH)
	col_shape.shape = box_shape
	body.add_child(col_shape)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_shape.size
	mesh.mesh = box_mesh
	var fcol: Color = Arsenal.style_color(Arsenal.STYLE_FROST)
	mesh.material_override = _r._make_vfx_material(Color(fcol.r, fcol.g, fcol.b, 0.72))
	body.add_child(mesh)

	var tree: SceneTree = _r.get_tree()
	var parent_node: Node = tree.current_scene if tree.current_scene != null else tree.root
	parent_node.add_child(body)
	body.global_position = wall_center
	body.rotation.y = atan2(-dir.x, -dir.y)
	ice_wall = body
	_ice_wall_left = Tuning.FROST_F2_WALL_TIME

	_r._spawn_particle_burst(Vector3(wx, wy + 1.0, wz), fcol, 16, 5.2, 0.30)
	_r.area_impact.emit(Vector3(wx, wy + 0.8, wz), Tuning.FROST_F2_WALL_WIDTH * 0.55, 9.0)
	_r.element_impact.emit(Arsenal.STYLE_FROST, Vector3(wx, wy, wz), Tuning.FROST_F2_WALL_WIDTH * 0.5)

	var half_w: float = Tuning.FROST_F2_WALL_WIDTH * 0.5 + 0.55
	var half_d: float = Tuning.FROST_F2_WALL_DEPTH * 0.5 + 0.75
	for t: Node3D in _r._get_combat_targets():
		if not _r._is_live_target(t):
			continue
		var rel := Vector2(t.global_position.x - wx, t.global_position.z - wz)
		if absf(rel.dot(right)) <= half_w and absf(rel.dot(dir)) <= half_d:
			_r._apply_hit(t, Tuning.FROST_F2_DMG, Arsenal.STYLE_FROST, now, {"heavy": true, "kb_origin": Vector3(wx, wy, wz)})


func tick_ice_wall(delta: float) -> void:
	if not is_instance_valid(ice_wall):
		ice_wall = null
		_ice_wall_left = 0.0
		return
	_ice_wall_left -= delta
	if _ice_wall_left <= 0.0:
		clear_ice_wall()


func form3(dir: Vector2) -> void:
	var player: PlayerController = _r._player
	var fcol: Color = Arsenal.style_color(Arsenal.STYLE_FROST)
	player.dash_to(dir, Tuning.FROST_F3_DIST, Tuning.FROST_F3_TIME)
	_r._spawn_particle_burst(player.global_position + Vector3(0.0, 0.5, 0.0), fcol, 12, 4.4, 0.26)
	_r._start_trail(Arsenal.STYLE_FROST, Tuning.FROST_F3_TIME)
	_r.element_impact.emit(Arsenal.STYLE_FROST, player.global_position, 2.0)


func realm_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _r._player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg < 0.0:
		return 0
	var r_sq: float = radius * radius
	var hit_count: int = 0
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	for t: Node3D in _r._get_combat_targets():
		if not _r._is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		if dx * dx + dz * dz <= r_sq:
			if _r._apply_hit(t, tick_dmg, Arsenal.STYLE_FROST, now, dot_opts):
				hit_count += 1
	var gy: float = YugureField.height_at(center_xz.x, center_xz.y)
	_r.element_impact.emit(Arsenal.STYLE_FROST, Vector3(center_xz.x, gy, center_xz.y), radius)
	return hit_count
