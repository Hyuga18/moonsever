class_name CameraRig
extends Node3D

const BASE_SPRING_LENGTH: float = 4.2
const BOSS_SPRING_MULT: float = 2.0
const BOSS_PULLBACK_RANGE: float = 28.0
const LOCK_ON_RANGE: float = 24.0
const MIN_PITCH: float = -1.134464 # -65 deg
const MAX_PITCH: float = 0.610865  # +35 deg
const MOUSE_SENSITIVITY: float = 0.0025
const SHOULDER_OFFSET_X: float = 0.65
const SHOULDER_OFFSET_Y: float = 0.2
const SHOULDER_WALL_MARGIN: float = 0.25

var yaw: float = 0.0
var pitch: float = -0.30
var lock_target: Node3D = null

var _shake_trauma: float = 0.0
var _shake_phase: float = 0.0

@onready var _spring_arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	if _spring_arm != null:
		_spring_arm.spring_length = BASE_SPRING_LENGTH
	rotation = Vector3(pitch, yaw, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not is_instance_valid(lock_target):
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			yaw -= motion.relative.x * MOUSE_SENSITIVITY
			pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, MIN_PITCH, MAX_PITCH)


func forward_xz() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw)).normalized()


static func is_lockable(node: Node3D) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or not node.visible:
		return false
	if node.has_method(&"is_revealed") and not bool(node.call(&"is_revealed")):
		return false
	return true


func toggle_lock_on(player_pos: Vector3, facing: Vector2, candidates: Array[Node3D]) -> void:
	if is_instance_valid(lock_target):
		lock_target = null
		return

	var target_dicts: Array[Dictionary] = []
	var by_id: Dictionary = {}
	for node: Node3D in candidates:
		if not is_lockable(node):
			continue
		var id: int = node.get_instance_id()
		by_id[id] = node
		target_dicts.append({
			"id": id,
			"pos": Vector2(node.global_position.x, node.global_position.z),
		})

	var origin := Vector2(player_pos.x, player_pos.z)
	var picked_id: int = Targeting.soft_target(origin, facing, target_dicts, LOCK_ON_RANGE)
	if picked_id == -1:
		# Fallback to nearest candidate in full 360 if nothing sits in front cone
		var best_dist_sq: float = LOCK_ON_RANGE * LOCK_ON_RANGE
		for id_key: int in by_id:
			var n: Node3D = by_id[id_key] as Node3D
			var d_sq: float = origin.distance_squared_to(Vector2(n.global_position.x, n.global_position.z))
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				picked_id = id_key

	if picked_id != -1 and by_id.has(picked_id):
		lock_target = by_id[picked_id] as Node3D


func add_shake(amount: float) -> void:
	if is_finite(amount) and amount > 0.0:
		_shake_trauma = minf(Tuning.SHAKE_MAX, maxf(_shake_trauma, amount))


func current_shake() -> float:
	return _shake_trauma


func update_camera(delta: float, player_pos: Vector3) -> void:
	var target_length: float = BASE_SPRING_LENGTH
	if is_instance_valid(lock_target):
		var dist: float = player_pos.distance_to(lock_target.global_position)
		if not is_lockable(lock_target) or dist > LOCK_ON_RANGE * 1.35:
			lock_target = null
		else:
			var to_target: Vector3 = (lock_target.global_position + Vector3(0.0, 1.0, 0.0)) - global_position
			var desired_yaw: float = atan2(-to_target.x, -to_target.z)
			var horiz: float = maxf(Vector2(to_target.x, to_target.z).length(), 0.001)
			var desired_pitch: float = clampf(atan2(to_target.y, horiz) - 0.12, MIN_PITCH, MAX_PITCH)
			var blend: float = 1.0 - exp(-10.0 * delta)
			yaw = lerp_angle(yaw, desired_yaw, blend)
			pitch = lerpf(pitch, desired_pitch, blend)
			if lock_target.is_in_group(&"boss"):
				target_length = BASE_SPRING_LENGTH * BOSS_SPRING_MULT

	if target_length <= BASE_SPRING_LENGTH and get_tree() != null:
		for n: Node in get_tree().get_nodes_in_group(&"boss_root"):
			if n is Node3D and is_instance_valid(n) and not n.is_queued_for_deletion():
				var boss_node := n as Node3D
				if player_pos.distance_to(boss_node.global_position) <= BOSS_PULLBACK_RANGE:
					target_length = BASE_SPRING_LENGTH * BOSS_SPRING_MULT
					break

	rotation = Vector3(pitch, yaw, 0.0)
	if _spring_arm != null:
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_length, 1.0 - exp(-8.0 * delta))
		_update_shoulder_clearance(delta)
	_tick_shake(delta)


func _tick_shake(delta: float) -> void:
	if _camera == null:
		return
	if _shake_trauma <= 0.002 or not is_finite(_shake_trauma):
		_shake_trauma = 0.0
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		return
	var dt: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	_shake_phase += dt
	_camera.h_offset = sin(_shake_phase * 57.0) * _shake_trauma
	_camera.v_offset = cos(_shake_phase * 71.0) * _shake_trauma * 0.75
	_shake_trauma *= exp(-Tuning.SHAKE_DECAY * dt)
	if _shake_trauma <= 0.002:
		_shake_trauma = 0.0
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func _update_shoulder_clearance(delta: float) -> void:
	if _camera == null or get_world_3d() == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var center_local := Vector3(0.0, SHOULDER_OFFSET_Y, _camera.position.z)
	var from_world: Vector3 = _spring_arm.to_global(center_local)
	var right_world: Vector3 = _spring_arm.global_transform.basis.x.normalized()
	var probe_dist: float = SHOULDER_OFFSET_X + SHOULDER_WALL_MARGIN
	var ray := PhysicsRayQueryParameters3D.create(from_world, from_world + right_world * probe_dist, Tuning.LAYER_WORLD)
	ray.hit_from_inside = true
	var hit: Dictionary = space.intersect_ray(ray)
	var target_x: float = SHOULDER_OFFSET_X
	if not hit.is_empty():
		var hit_dist: float = from_world.distance_to(hit["position"] as Vector3)
		target_x = maxf(0.0, hit_dist - SHOULDER_WALL_MARGIN)
	if target_x < _camera.position.x:
		_camera.position.x = target_x
	else:
		_camera.position.x = lerpf(_camera.position.x, target_x, 1.0 - exp(-12.0 * delta))


func reset_camera() -> void:
	lock_target = null
	yaw = 0.0
	pitch = -0.30
	rotation = Vector3(pitch, yaw, 0.0)
	if _spring_arm != null:
		_spring_arm.spring_length = BASE_SPRING_LENGTH
	if _camera != null:
		_camera.position.x = SHOULDER_OFFSET_X
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
	_shake_trauma = 0.0
	_shake_phase = 0.0


func get_camera() -> Camera3D:
	return _camera
