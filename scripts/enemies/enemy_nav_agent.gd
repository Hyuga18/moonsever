class_name EnemyNavAgent
extends NavigationAgent3D

@export var repath_interval: float = 0.20

var _nav_repath_left: float = 0.0
var _last_nav_target := Vector3(INF, INF, INF)
var _safe_vel_xz := Vector2.ZERO
var _has_safe_vel: bool = false
var _nav_active: bool = false

static var _cached_map_rid: RID
static var _cached_iter_id: int = -1
static var _cached_has_regions: bool = false


func _ready() -> void:
	if not velocity_computed.is_connected(_on_velocity_computed):
		velocity_computed.connect(_on_velocity_computed)


func has_active_nav() -> bool:
	if not is_inside_tree():
		return false
	var parent_3d: Node3D = get_parent() as Node3D
	if parent_3d == null:
		return false
	var world: World3D = parent_3d.get_world_3d()
	if world == null:
		return false
	var map_rid: RID = world.navigation_map
	if not map_rid.is_valid():
		return false
	var iter_id: int = NavigationServer3D.map_get_iteration_id(map_rid)
	if iter_id <= 0:
		return false
	if map_rid != _cached_map_rid or iter_id != _cached_iter_id:
		_cached_map_rid = map_rid
		_cached_iter_id = iter_id
		_cached_has_regions = not NavigationServer3D.map_get_regions(map_rid).is_empty()
	return _cached_has_regions


func steer(
	from_pos: Vector3,
	goal_pos: Vector3,
	fallback_dir: Vector2,
	speed: float,
	eff_dt: float,
	rvo_time_scale: float = 1.0,
) -> Vector2:
	_nav_active = true
	_nav_repath_left -= eff_dt
	if _nav_repath_left <= 0.0 or not _last_nav_target.is_finite() or _last_nav_target.distance_squared_to(goal_pos) > 1.44:
		target_position = goal_pos
		_last_nav_target = goal_pos
		_nav_repath_left = repath_interval

	var next_pt: Vector3 = get_next_path_position()
	var to_next := Vector2(next_pt.x - from_pos.x, next_pt.z - from_pos.z)
	var steer_dir: Vector2 = to_next.normalized() if to_next.length_squared() > 0.04 else fallback_dir
	var desired: Vector2 = steer_dir * speed

	if avoidance_enabled:
		var rvo_ts: float = clampf(rvo_time_scale, 0.05, 4.0) if is_finite(rvo_time_scale) else 1.0
		max_speed = maxf(0.1, speed * rvo_ts)
		set_velocity(Vector3(desired.x * rvo_ts, 0.0, desired.y * rvo_ts))
		if _has_safe_vel and _safe_vel_xz.length_squared() > 0.0004 and steer_dir.dot(_safe_vel_xz.normalized()) > -0.25:
			return (_safe_vel_xz / rvo_ts).limit_length(speed)
	return desired


func stop() -> void:
	_nav_active = false
	_has_safe_vel = false
	_safe_vel_xz = Vector2.ZERO
	if avoidance_enabled and is_inside_tree():
		set_velocity(Vector3.ZERO)


func disable() -> void:
	stop()
	avoidance_enabled = false


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not _nav_active:
		return
	if safe_velocity.is_finite():
		_safe_vel_xz = Vector2(safe_velocity.x, safe_velocity.z)
		_has_safe_vel = true
