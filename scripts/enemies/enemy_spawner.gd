class_name EnemySpawner
extends Node3D

signal wailer_cast_started(pos: Vector3)

const _HuskScene := preload("res://scenes/enemies/husk.tscn")
const _WailerScene := preload("res://scenes/enemies/wailer.tscn")
const _ProjectileScene := preload("res://scenes/enemies/wailer_projectile.tscn")

var _player: PlayerController
var _forms: FormRunner
var _lantern: LanternController
var time_scale_fn: Callable = Callable()
var water_speed_fn: Callable = Callable()
var enemy_damage_mult_fn: Callable = Callable()
var enemy_speed_mult_fn: Callable = Callable()

var _nests: Array[Dictionary] = []
var _husks: Array[HuskEnemy] = []
var _summoned_husks: Array[HuskEnemy] = []
var _wailers: Array[WailerEnemy] = []
var _projectiles: Array[WailerProjectile] = []
var _husk_tokens: Array[int] = []


func _exit_tree() -> void:
	_nests.clear()
	_husks.clear()
	_summoned_husks.clear()
	_wailers.clear()
	_projectiles.clear()
	_husk_tokens.clear()


func setup(player: PlayerController, forms: FormRunner, lantern: LanternController) -> void:
	_player = player
	_forms = forms
	_lantern = lantern


func clear_all() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_nests.clear()
	_husks.clear()
	_summoned_husks.clear()
	_wailers.clear()
	_projectiles.clear()
	_husk_tokens.clear()


func spawn_nests(points: Array[Vector2]) -> void:
	clear_all()
	for p: Vector2 in points:
		spawn_nest(p)


func spawn_nest(center: Vector2) -> void:
	var nest_husks: Array[HuskEnemy] = []
	var nest_wailers: Array[WailerEnemy] = []
	var beacon: MeshInstance3D = _build_nest_beacon(center)

	var total_h: int = Tuning.NESTS_HUSKS
	for i: int in range(total_h):
		var angle: float = float(i) * TAU / float(maxi(1, total_h))
		var hx: float = center.x + cos(angle) * 3.0
		var hz: float = center.y + sin(angle) * 3.0
		nest_husks.append(spawn_husk_at(Vector2(hx, hz), false, false))

	var total_w: int = Tuning.NESTS_WAILERS
	for j: int in range(total_w):
		var angle: float = float(j) * TAU / float(maxi(1, total_w)) + 0.78
		var wx: float = center.x + cos(angle) * 5.2
		var wz: float = center.y + sin(angle) * 5.2
		nest_wailers.append(spawn_wailer_at(Vector2(wx, wz), false))

	_nests.append({
		"center": center,
		"awake": false,
		"cleared": false,
		"beacon": beacon,
		"husks": nest_husks,
		"wailers": nest_wailers,
	})


func spawn_husk_at(pos: Vector2, start_awake: bool = true, is_summoned: bool = false) -> HuskEnemy:
	var husk: HuskEnemy = _HuskScene.instantiate() as HuskEnemy
	husk.position = Vector3(pos.x, YugureField.height_at(pos.x, pos.y) + 0.05, pos.y)
	add_child(husk)
	if start_awake:
		husk.wake()
	_husks.append(husk)
	if is_summoned:
		_summoned_husks.append(husk)
	return husk


func spawn_wailer_at(pos: Vector2, start_awake: bool = true) -> WailerEnemy:
	var wailer: WailerEnemy = _WailerScene.instantiate() as WailerEnemy
	wailer.position = Vector3(pos.x, YugureField.height_at(pos.x, pos.y) + 0.05, pos.y)
	add_child(wailer)
	if start_awake:
		wailer.wake()
	_wailers.append(wailer)
	return wailer


func summoned_husk_count() -> int:
	var count: int = 0
	for i: int in range(_summoned_husks.size() - 1, -1, -1):
		var h: HuskEnemy = _summoned_husks[i]
		if not is_instance_valid(h) or h.is_queued_for_deletion() or h.is_dead():
			_summoned_husks.remove_at(i)
		else:
			count += 1
	return count


func spawn_wailer_projectile(
	shooter: Node3D,
	origin: Vector3,
	dir_3d: Vector3,
	p_damage: float = Tuning.WAILER_SHOT_DMG,
) -> WailerProjectile:
	var proj: WailerProjectile = _ProjectileScene.instantiate() as WailerProjectile
	add_child(proj)
	proj.launch(origin, dir_3d, shooter, p_damage)
	_projectiles.append(proj)
	return proj


func get_nest_statuses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nest: Dictionary in _nests:
		out.append({
			"center": nest["center"],
			"awake": bool(nest["awake"]),
			"cleared": bool(nest["cleared"]),
		})
	return out


func alive_count() -> int:
	var count: int = 0
	for h: HuskEnemy in _husks:
		if is_instance_valid(h) and not h.is_queued_for_deletion() and not h.is_dead():
			count += 1
	for w: WailerEnemy in _wailers:
		if is_instance_valid(w) and not w.is_queued_for_deletion() and not w.is_dead():
			count += 1
	return count


func active_projectile_count() -> int:
	var count: int = 0
	for p: WailerProjectile in _projectiles:
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			count += 1
	return count


func notify_wailer_cast(pos: Vector3) -> void:
	wailer_cast_started.emit(pos)


func active_husk_token_count() -> int:
	return _husk_tokens.size()


func is_nest_awake(index: int) -> bool:
	if index < 0 or index >= _nests.size():
		return false
	return bool(_nests[index]["awake"])


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)

	for nest: Dictionary in _nests:
		var nest_husks: Array[HuskEnemy] = nest["husks"] as Array[HuskEnemy]
		var nest_wailers: Array[WailerEnemy] = nest["wailers"] as Array[WailerEnemy]
		var any_alive: bool = false
		var any_awake: bool = bool(nest["awake"])
		if not any_awake and player_xz.distance_to(nest["center"] as Vector2) < Tuning.NESTS_WAKE_DIST:
			any_awake = true

		for h: HuskEnemy in nest_husks:
			if is_instance_valid(h) and not h.is_queued_for_deletion() and not h.is_dead():
				any_alive = true
				if h.awake:
					any_awake = true
			else:
				any_awake = true
		for w: WailerEnemy in nest_wailers:
			if is_instance_valid(w) and not w.is_queued_for_deletion() and not w.is_dead():
				any_alive = true
				if w.awake:
					any_awake = true
			else:
				any_awake = true

		if any_awake and not bool(nest["awake"]):
			nest["awake"] = true
			for h: HuskEnemy in nest_husks:
				if is_instance_valid(h) and not h.is_queued_for_deletion():
					h.wake()
			for w: WailerEnemy in nest_wailers:
				if is_instance_valid(w) and not w.is_queued_for_deletion():
					w.wake()

		if not any_alive and not bool(nest["cleared"]):
			nest["cleared"] = true
			var beacon: MeshInstance3D = nest["beacon"] as MeshInstance3D
			if is_instance_valid(beacon):
				beacon.visible = false

	var token_candidates: Array[Dictionary] = []
	for i: int in range(_husks.size() - 1, -1, -1):
		var h: HuskEnemy = _husks[i]
		if not is_instance_valid(h) or h.is_queued_for_deletion() or h.is_dead():
			_husks.remove_at(i)
			continue
		var h_dist: float = player_xz.distance_to(Vector2(h.global_position.x, h.global_position.z))
		var grabbing: bool = h.state == EnemyAI.HUSK_GRAB and h_dist <= Tuning.HUSK_GRAB_RANGE * 1.5
		token_candidates.append({
			"id": h.get_instance_id(),
			"dist": h_dist,
			"grabbing": grabbing,
			"eligible": h.is_token_eligible() and (grabbing or h_dist <= Tuning.HUSK_TOKEN_MAX_DIST),
		})
	_husk_tokens = EnemyAI.assign_husk_tokens(token_candidates, _husk_tokens)

	var dmg_mult: float = _enemy_damage_mult()
	var spd_mult: float = _enemy_speed_mult()

	var any_grabbing: bool = false
	for h: HuskEnemy in _husks:
		if not is_instance_valid(h) or h.is_dead():
			continue
		if not h.awake and not h.is_in_hitstop():
			var sleep_d: float = player_xz.distance_to(Vector2(h.global_position.x, h.global_position.z))
			if sleep_d >= Tuning.NESTS_WAKE_DIST:
				continue
		var has_token: bool = _husk_tokens.has(h.get_instance_id())
		h.step_ai(delta, _player, _forms, has_token, _time_scale_at(h.global_position), _water_scale_at(h.global_position), spd_mult, dmg_mult)
		if is_instance_valid(h) and not h.is_dead() and h.state == EnemyAI.HUSK_GRAB:
			any_grabbing = true
	_player.grabbed = any_grabbing

	for i: int in range(_wailers.size() - 1, -1, -1):
		var w: WailerEnemy = _wailers[i]
		if not is_instance_valid(w) or w.is_queued_for_deletion() or w.is_dead():
			_wailers.remove_at(i)
			continue
		var in_light: bool = (
			_lantern.is_point_in_light(w.global_position)
			if is_instance_valid(_lantern)
			else LanternRules.in_light(player_xz, Vector2(w.global_position.x, w.global_position.z))
		)
		if not w.awake and not in_light and not w.is_in_hitstop():
			var sleep_w: float = player_xz.distance_to(Vector2(w.global_position.x, w.global_position.z))
			if sleep_w >= Tuning.NESTS_WAKE_DIST:
				continue
		w.step_ai(delta, _player, in_light, self, _time_scale_at(w.global_position), _water_scale_at(w.global_position), spd_mult, dmg_mult)

	tick_projectiles(delta)


func tick_projectiles(delta: float) -> void:
	for i: int in range(_projectiles.size() - 1, -1, -1):
		var p: WailerProjectile = _projectiles[i]
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			_projectiles.remove_at(i)
			continue
		var p_dt: float = delta * _time_scale_at(p.global_position)
		if not p.step(p_dt, _player, _forms):
			_projectiles.remove_at(i)


func _time_scale_at(pos: Vector3) -> float:
	if not time_scale_fn.is_valid():
		return 1.0
	var s: float = float(time_scale_fn.call(Vector2(pos.x, pos.z)))
	if not is_finite(s):
		return 1.0
	return clampf(s, 0.05, 4.0)


func _water_scale_at(pos: Vector3) -> float:
	if not water_speed_fn.is_valid():
		return 1.0
	var s: float = float(water_speed_fn.call(Vector2(pos.x, pos.z)))
	if not is_finite(s):
		return 1.0
	return clampf(s, 0.25, 2.0)


func _enemy_damage_mult() -> float:
	if not enemy_damage_mult_fn.is_valid():
		return 1.0
	var m: float = float(enemy_damage_mult_fn.call())
	return clampf(m, 0.25, 3.0) if is_finite(m) else 1.0


func _enemy_speed_mult() -> float:
	if not enemy_speed_mult_fn.is_valid():
		return 1.0
	var m: float = float(enemy_speed_mult_fn.call())
	return clampf(m, 0.25, 2.5) if is_finite(m) else 1.0


func _build_nest_beacon(center: Vector2) -> MeshInstance3D:
	var y: float = YugureField.height_at(center.x, center.y)
	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.6
	disc.bottom_radius = 2.8
	disc.height = 0.14
	base.mesh = disc
	base.position = Vector3(center.x, y + 0.05, center.y)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.08, 0.06, 0.09, 1.0)
	base_mat.roughness = 0.95
	base.material_override = base_mat
	add_child(base)

	var pillar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.45, 5.5, 0.45)
	pillar.mesh = box
	pillar.position = Vector3(center.x, y + 2.75, center.y)
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = Color(0.75, 0.16, 0.18, 0.55)
	p_mat.emission_enabled = true
	p_mat.emission = Color(0.85, 0.18, 0.2, 1.0)
	p_mat.emission_energy_multiplier = 1.8
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pillar.material_override = p_mat
	add_child(pillar)
	return pillar
