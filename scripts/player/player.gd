class_name PlayerController
extends CharacterBody3D

var stats: CombatStats = CombatStats.new(Tuning.PLAYER_HP, Tuning.PLAYER_HP, Tuning.SPIRIT_START)
var sim_time: float = 0.0
var facing: Vector2 = Vector2(0.0, -1.0)
var has_free_resonance: bool = false
var grabbed: bool = false
var external_pull: Vector2 = Vector2.ZERO
var allow_dodge_cancel: bool = false
var water_speed_fn: Callable = Callable()

const _GRAB_SPEED_SCALE: float = 0.35

var _dodge_start: float = -100.0
var _dash_remaining: float = 0.0
var _dash_velocity: Vector2 = Vector2.ZERO
var _dash_pass_through: bool = false
var _slowmo_remaining: float = 0.0
var _hitstop_left: float = 0.0
var _froze_this_tick: bool = false
var _buf_dodge: bool = false
var _buf_jump: bool = false
var _buf_lock: bool = false

@onready var camera_rig: CameraRig = $CameraRig
@onready var visual: Node3D = $Visual


func _ready() -> void:
	collision_layer = Tuning.LAYER_PLAYER
	collision_mask = Tuning.LAYER_WORLD | Tuning.LAYER_ENEMY
	add_to_group(&"player")
	_apply_stylized_visuals()


func _apply_stylized_visuals() -> void:
	if visual == null:
		return
	CelMaterials.replace_with_model(
		visual,
		CelMaterials.MODEL_TOYA,
		"ToyaModel",
		["Body", "Head", "MoonCape"],
		0.016,
		true,
		true,
	)
	var blade_node: MeshInstance3D = visual.get_node_or_null("Tsukikage") as MeshInstance3D
	if blade_node != null:
		var blade_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_TSUKIKAGE)
		if blade_model != null:
			blade_node.mesh = null
			blade_node.position = Vector3(0.335, 0.87, -0.195)
			blade_model.name = "TsukikageModel"
			blade_node.add_child(blade_model)
			CelMaterials.apply_to_tree(blade_model, 0.008, true, true)
	var lantern_node: MeshInstance3D = visual.get_node_or_null("LanternHip") as MeshInstance3D
	if lantern_node != null:
		var lantern_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_LANTERN)
		if lantern_model != null:
			lantern_node.mesh = null
			lantern_node.position = Vector3(-0.30, 0.86, -0.14)
			lantern_model.name = "ShrineLanternModel"
			lantern_node.add_child(lantern_model)
			CelMaterials.apply_to_tree(lantern_model, 0.009, true, true)


func _exit_tree() -> void:
	restore_time_scale()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_input_buffer()


func _clear_input_buffer() -> void:
	_buf_dodge = false
	_buf_jump = false
	_buf_lock = false


func apply_hitstop(duration: float) -> void:
	if is_finite(duration) and duration > 0.0:
		_hitstop_left = maxf(_hitstop_left, duration)


func is_in_hitstop() -> bool:
	return _hitstop_left > 0.0


func is_frozen_this_tick() -> bool:
	return _hitstop_left > 0.0 or _froze_this_tick


func _physics_process(delta: float) -> void:
	if _hitstop_left > 0.0:
		_froze_this_tick = true
		if Input.is_action_just_pressed(InputActions.DODGE):
			_buf_dodge = true
		if Input.is_action_just_pressed(InputActions.JUMP):
			_buf_jump = true
		if Input.is_action_just_pressed(InputActions.LOCK_ON):
			_buf_lock = true
		external_pull = Vector2.ZERO
		var unscaled_dt: float = CombatFeel.unscaled_dt(delta)
		_hitstop_left = maxf(0.0, _hitstop_left - unscaled_dt)
		if camera_rig != null:
			camera_rig.update_camera(unscaled_dt, global_position)
		return
	_froze_this_tick = false

	sim_time += delta
	_tick_slowmo(delta)

	var want_lock: bool = Input.is_action_just_pressed(InputActions.LOCK_ON) or _buf_lock
	var want_dodge: bool = Input.is_action_just_pressed(InputActions.DODGE) or _buf_dodge
	var want_jump: bool = Input.is_action_just_pressed(InputActions.JUMP) or _buf_jump
	_clear_input_buffer()

	if want_lock and camera_rig != null:
		camera_rig.toggle_lock_on(global_position, camera_rig.forward_xz(), _get_lock_candidates())

	var move_input: Vector2 = Input.get_vector(
		InputActions.MOVE_L,
		InputActions.MOVE_R,
		InputActions.MOVE_F,
		InputActions.MOVE_B,
	)
	var cam_fwd: Vector2 = camera_rig.forward_xz() if camera_rig != null else Vector2(0.0, -1.0)
	var cam_right := Vector2(-cam_fwd.y, cam_fwd.x)
	var wish_dir: Vector2 = cam_right * move_input.x - cam_fwd * move_input.y
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	if want_dodge and (allow_dodge_cancel or not is_dashing()):
		var dodge_dir: Vector2 = wish_dir.normalized() if wish_dir.length_squared() > 0.01 else facing
		start_dodge(dodge_dir)

	if _dash_remaining > 0.0:
		_dash_remaining = maxf(0.0, _dash_remaining - delta)
		velocity.x = _dash_velocity.x
		velocity.z = _dash_velocity.y
	else:
		var walk_speed: float = Tuning.PLAYER_WALK * (_GRAB_SPEED_SCALE if grabbed else 1.0) * _water_speed_scale()
		velocity.x = wish_dir.x * walk_speed + external_pull.x
		velocity.z = wish_dir.y * walk_speed + external_pull.y
	external_pull = Vector2.ZERO

	if not is_on_floor():
		velocity.y -= Tuning.PLAYER_GRAVITY * delta
	elif want_jump:
		velocity.y = Tuning.PLAYER_JUMP_VEL
	else:
		velocity.y = 0.0

	if is_instance_valid(camera_rig) and is_instance_valid(camera_rig.lock_target):
		var to_lock: Vector2 = Vector2(
			camera_rig.lock_target.global_position.x - global_position.x,
			camera_rig.lock_target.global_position.z - global_position.z,
		)
		if to_lock.length_squared() > 0.001:
			facing = to_lock.normalized()
	elif wish_dir.length_squared() > 0.01 and not is_dashing():
		facing = wish_dir.normalized()

	move_and_slide()
	if _dash_remaining <= 0.0 and _dash_pass_through:
		_end_dash_pass_through()
	_sync_visual(delta)
	if camera_rig != null:
		camera_rig.update_camera(delta, global_position)


func reset_state(spawn_pos: Vector3) -> void:
	stats = CombatStats.new(Tuning.PLAYER_HP, Tuning.PLAYER_HP, Tuning.SPIRIT_START)
	sim_time = 0.0
	facing = Vector2(0.0, -1.0)
	has_free_resonance = false
	grabbed = false
	external_pull = Vector2.ZERO
	allow_dodge_cancel = false
	_dodge_start = -100.0
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_end_dash_pass_through()
	_hitstop_left = 0.0
	_froze_this_tick = false
	_clear_input_buffer()
	velocity = Vector3.ZERO
	global_position = spawn_pos
	restore_time_scale()
	if visual != null:
		visual.rotation.y = 0.0
	if camera_rig != null:
		camera_rig.reset_camera()
	reset_physics_interpolation()


func start_dodge(dir: Vector2) -> void:
	_dodge_start = sim_time
	dash_to(dir, Tuning.PLAYER_DODGE_DIST, Tuning.PLAYER_DODGE_TIME)


func dash_to(dir: Vector2, dist: float, duration: float, pass_through_enemies: bool = false) -> void:
	if duration <= 0.0 or dist <= 0.0:
		return
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else facing
	facing = d
	_dash_remaining = duration
	_dash_velocity = d * (dist / duration)
	if pass_through_enemies:
		_dash_pass_through = true
		collision_mask = collision_mask & ~Tuning.LAYER_ENEMY
	else:
		_end_dash_pass_through()


func _end_dash_pass_through() -> void:
	if _dash_pass_through:
		_dash_pass_through = false
		collision_mask = collision_mask | Tuning.LAYER_ENEMY


const _BLINK_STEP_LEN: float = 2.0
const _BLINK_SUBSTEP_UP: float = 0.6


func blink_to(dir: Vector2, dist: float) -> void:
	if dist <= 0.0 or not is_finite(dist) or not dir.is_finite():
		return
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else facing
	facing = d
	_dash_remaining = 0.0
	_dash_velocity = Vector2.ZERO
	_end_dash_pass_through()
	var grounded: bool = is_on_floor() or test_move(global_transform, Vector3.DOWN * 0.15)
	var steps: int = maxi(1, int(ceilf(dist / _BLINK_STEP_LEN)))
	var step_vec := Vector3(d.x * (dist / float(steps)), 0.0, d.y * (dist / float(steps)))
	var prev_mask: int = collision_mask
	# Ignore enemies during Moonlight blink; step up only when grounded so hills climb smoothly without mid-air fence vaulting.
	collision_mask = prev_mask & ~Tuning.LAYER_ENEMY
	for _i: int in range(steps):
		var rose: float = 0.0
		if grounded:
			var before_y: float = global_position.y
			move_and_collide(Vector3.UP * _BLINK_SUBSTEP_UP)
			rose = global_position.y - before_y
		var hit: KinematicCollision3D = move_and_collide(step_vec)
		if grounded:
			var floor_hit: KinematicCollision3D = move_and_collide(Vector3.DOWN * (rose + _BLINK_SUBSTEP_UP))
			grounded = floor_hit != null
		if hit != null:
			break
	collision_mask = prev_mask


func is_dashing() -> bool:
	return _dash_remaining > 0.0


func is_dodging() -> bool:
	return _dodge_start >= 0.0 and sim_time >= _dodge_start and (sim_time - _dodge_start) <= Tuning.PLAYER_DODGE_TIME


func invulnerable(now: float) -> bool:
	return _dodge_start >= 0.0 and now >= _dodge_start and (now - _dodge_start) <= Tuning.PLAYER_DODGE_IFRAMES


func is_in_perfect_dodge_window(now: float) -> bool:
	return _dodge_start >= 0.0 and CombatStats.is_perfect_dodge(now - _dodge_start)


func trigger_perfect_dodge() -> void:
	has_free_resonance = true
	_slowmo_remaining = Tuning.PLAYER_SLOWMO_TIME
	Engine.time_scale = Tuning.PLAYER_SLOWMO_SCALE


func restore_time_scale() -> void:
	_slowmo_remaining = 0.0
	Engine.time_scale = 1.0


func _tick_slowmo(delta: float) -> void:
	if _slowmo_remaining <= 0.0:
		return
	_slowmo_remaining -= CombatFeel.unscaled_dt(delta)
	if _slowmo_remaining <= 0.0:
		restore_time_scale()


func _sync_visual(delta: float) -> void:
	if visual == null:
		return
	var target_yaw: float = atan2(-facing.x, -facing.y)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-16.0 * delta))


func _water_speed_scale() -> float:
	if not water_speed_fn.is_valid():
		return 1.0
	var s: float = float(water_speed_fn.call(Vector2(global_position.x, global_position.z)))
	if not is_finite(s):
		return 1.0
	return clampf(s, 0.25, 2.0)


func _get_lock_candidates() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node in get_tree().get_nodes_in_group(&"combat_target"):
		if n is Node3D and CameraRig.is_lockable(n as Node3D):
			out.append(n as Node3D)
	return out
