class_name LanternController
extends Node3D

signal flare_triggered(origin: Vector3, hits: Array[Dictionary])
signal flare_empty()
signal area_impact(pos: Vector3, radius: float, impulse: float)

const _BASE_ENERGY: float = 2.6
const _FLARE_PEAK_ENERGY: float = 8.5
const _FLARE_VFX_DURATION: float = 0.35
const _LIGHT_COLOR := Color(1.0, 0.72, 0.36, 1.0)

var rules: LanternRules = LanternRules.new()
var radius_mult_fn: Callable = Callable()
var safe_zone_fn: Callable = Callable()

var _player: PlayerController
var _light: OmniLight3D
var _pulse_left: float = 0.0
var _vfx: Array[Dictionary] = []


func _ready() -> void:
	if get_parent() is PlayerController:
		_player = get_parent() as PlayerController
		var forms: FormRunner = _player.get_node_or_null("FormRunner") as FormRunner
		if forms != null:
			forms.light_mult_fn = Callable(self, &"get_light_mult_3d")

	_light = get_node_or_null("OmniLight3D") as OmniLight3D
	if _light == null:
		_light = OmniLight3D.new()
		_light.name = "OmniLight3D"
		_light.position = Vector3(0.0, 1.0, 0.0)
		add_child(_light)
	_light.light_color = _LIGHT_COLOR
	_light.light_energy = _BASE_ENERGY
	_light.omni_range = Tuning.LANTERN_RADIUS
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false


func _exit_tree() -> void:
	_clear_vfx()


func reset_state() -> void:
	_clear_vfx()
	rules = LanternRules.new()
	_pulse_left = 0.0
	if _light != null:
		_light.light_energy = _BASE_ENERGY
		_light.omni_range = Tuning.LANTERN_RADIUS


func _clear_vfx() -> void:
	for entry: Dictionary in _vfx:
		var node: Node = entry.get("node", null) as Node
		if is_instance_valid(node):
			node.queue_free()
	_vfx.clear()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(InputActions.FLARE):
		var now: float = _player.sim_time if _player != null else 0.0
		try_flare(now)
	if _light != null:
		_light.omni_range = Tuning.LANTERN_RADIUS * _current_radius_mult()
	_tick_vfx(delta)


func _current_radius_mult() -> float:
	if not radius_mult_fn.is_valid():
		return 1.0
	var rm: float = float(radius_mult_fn.call())
	return clampf(rm, 0.25, 2.0) if is_finite(rm) else 1.0


func get_light_mult_3d(player_pos: Vector3, point: Vector3) -> float:
	if safe_zone_fn.is_valid() and bool(safe_zone_fn.call(Vector2(point.x, point.z))):
		return Tuning.LANTERN_IN_LIGHT_MULT
	return LanternRules.light_mult_3d(player_pos, point, _current_radius_mult())


func is_point_in_light(world_pos: Vector3) -> bool:
	var target_xz := Vector2(world_pos.x, world_pos.z)
	if safe_zone_fn.is_valid() and bool(safe_zone_fn.call(target_xz)):
		return true
	var origin: Vector3 = _player.global_position if _player != null else global_position
	return LanternRules.in_light(Vector2(origin.x, origin.z), target_xz, _current_radius_mult())


func try_flare(now: float) -> bool:
	if not rules.flare(now):
		flare_empty.emit()
		return false

	var origin: Vector3 = _player.global_position if _player != null else global_position
	var origin_xz := Vector2(origin.x, origin.z)
	var by_id: Dictionary = {}
	var candidates: Array[Dictionary] = []
	for n: Node in get_tree().get_nodes_in_group(&"combat_target"):
		if n is Node3D and is_instance_valid(n) and not n.is_queued_for_deletion():
			var target := n as Node3D
			if not target.visible:
				continue
			var id: int = target.get_instance_id()
			by_id[id] = target
			candidates.append({
				"id": id,
				"pos": Vector2(target.global_position.x, target.global_position.z),
			})

	var hits: Array[Dictionary] = LanternRules.flare_hits(origin_xz, candidates)
	for hit: Dictionary in hits:
		var id: int = int(hit["id"])
		var target: Node3D = by_id.get(id, null) as Node3D
		if is_instance_valid(target) and not target.is_queued_for_deletion() and target.has_method(&"apply_flare"):
			target.call(&"apply_flare", hit["push"] as Vector2, float(hit["blind"]))

	_spawn_flare_vfx(origin + Vector3(0.0, 1.0, 0.0))
	_pulse_left = _FLARE_VFX_DURATION
	if _light != null:
		_light.light_energy = _FLARE_PEAK_ENERGY

	area_impact.emit(origin, Tuning.LANTERN_FLARE_RADIUS, Tuning.LANTERN_FLARE_PUSH)
	flare_triggered.emit(origin, hits)
	return true


func _spawn_flare_vfx(pos: Vector3) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.45, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.35, 1.0)
	mat.emission_energy_multiplier = 2.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var inst := MeshInstance3D.new()
	inst.mesh = sphere
	inst.material_override = mat
	inst.scale = Vector3.ONE * 0.4
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(inst)
	inst.global_position = pos
	_vfx.append({"node": inst, "mat": mat, "remaining": _FLARE_VFX_DURATION})


func _tick_vfx(delta: float) -> void:
	if _pulse_left > 0.0:
		_pulse_left = maxf(0.0, _pulse_left - delta)
		if _light != null:
			var t: float = _pulse_left / _FLARE_VFX_DURATION
			_light.light_energy = lerpf(_BASE_ENERGY, _FLARE_PEAK_ENERGY, t * t)

	for i: int in range(_vfx.size() - 1, -1, -1):
		var entry: Dictionary = _vfx[i]
		var rem: float = float(entry["remaining"]) - delta
		entry["remaining"] = rem
		var node: Node3D = entry["node"] as Node3D
		if rem <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_vfx.remove_at(i)
		elif is_instance_valid(node):
			var progress: float = 1.0 - (rem / _FLARE_VFX_DURATION)
			var r: float = lerpf(0.4, Tuning.LANTERN_FLARE_RADIUS, progress)
			node.scale = Vector3.ONE * r
			var mat: StandardMaterial3D = entry["mat"] as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = 0.45 * (1.0 - progress)
