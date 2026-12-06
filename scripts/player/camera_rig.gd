class_name CameraRig
extends Node3D

const BASE_SPRING_LENGTH: float = 4.2
const BOSS_SPRING_MULT: float = 2.0
const LOCK_ON_RANGE: float = 24.0
const MIN_PITCH: float = -1.134464 # -65 deg
const MAX_PITCH: float = 0.610865  # +35 deg
const MOUSE_SENSITIVITY: float = 0.0025

var yaw: float = 0.0
var pitch: float = -0.30
var lock_target: Node3D = null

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


func toggle_lock_on(player_pos: Vector3, facing: Vector2, candidates: Array[Node3D]) -> void:
	if is_instance_valid(lock_target):
		lock_target = null
		return

	var target_dicts: Array[Dictionary] = []
	var by_id: Dictionary = {}
	for node: Node3D in candidates:
		if not is_instance_valid(node) or not node.visible:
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


func update_camera(delta: float, player_pos: Vector3) -> void:
	var target_length: float = BASE_SPRING_LENGTH
	if is_instance_valid(lock_target):
		var dist: float = player_pos.distance_to(lock_target.global_position)
		if not lock_target.visible or dist > LOCK_ON_RANGE * 1.35:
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

	rotation = Vector3(pitch, yaw, 0.0)
	if _spring_arm != null:
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, target_length, 1.0 - exp(-8.0 * delta))


func get_camera() -> Camera3D:
	return _camera
