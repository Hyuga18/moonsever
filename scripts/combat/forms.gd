class_name FormRunner
extends Node3D

signal spirit_refused()
signal hit_landed(event: Dictionary)
signal area_impact(pos: Vector3, radius: float, impulse: float)
signal style_switched(active: StringName)
signal swing_started(element: StringName)
signal form_cast(style: StringName, form: int)
signal resonance_window_opened()
signal parry_landed(reflected: bool)
signal attack_resolved(outcome: StringName)
signal element_impact(element: StringName, pos: Vector3, radius: float)

const _EMBER_COLOR := Color(0.96, 0.45, 0.16, 0.85)
const _MOON_COLOR := Color(0.58, 0.78, 1.0, 0.85)
const _GOLD_COLOR := Color(1.0, 0.88, 0.45, 0.95)
const _STEAM_COLOR := Color(0.86, 0.94, 0.98, 0.82)
const _ORB_MAX_LIFE: float = 1.6
const _ORB_HIT_RADIUS: float = 0.75
const _WAVE_HALF_WIDTH: float = 1.2

var arsenal: Arsenal = Arsenal.new()
var marks: Dictionary = {}
var light_mult_fn: Callable = Callable()
var realm_charge_fn: Callable = Callable()
var damage_mult_fn: Callable = Callable()
var last_light_fn: Callable = Callable()
var spirit_gain_mult: float = 1.0
var realm_gain_mult: float = 1.0
var resonance_window_mult: float = 1.0

var _player: PlayerController
var _combo_index: int = 0
var _last_swing_start: float = -100.0
var _last_swing_duration: float = 0.0
var _resonance_cue_fired: bool = true
var _glint_mesh: MeshInstance3D
var _buf_switch: bool = false
var _buf_form1: bool = false
var _buf_form2: bool = false
var _buf_form3: bool = false

var _charging_orb: bool = false
var _charge_time: float = 0.0
var _charge_mesh: MeshInstance3D

var _guarding: bool = false
var _guard_start: float = -100.0
var _guard_mesh: MeshInstance3D

var _trail_emit_left: float = 0.0
var _trail_emit_element: StringName = &""
var _trail_step_accum: float = 0.0
var _has_last_patch: bool = false
var _last_patch_pos: Vector3 = Vector3.ZERO
var _trail_patches: Array[Dictionary] = []
var _tornadoes: Array[Dictionary] = []
var _ice_wall: StaticBody3D = null
var _ice_wall_left: float = 0.0
var _thunder_dash_left: float = 0.0
var _thunder_dash_prev: Vector3 = Vector3.ZERO
var _thunder_dash_impact_pos: Vector3 = Vector3.ZERO
var _thunder_dash_hit_ids: Dictionary = {}
var _prune_accum: float = 0.0
var _projectiles: Array[Dictionary] = []
var _vfx: Array[Dictionary] = []
var _spark_mesh: BoxMesh
var _spark_mats: Dictionary = {}


func _ready() -> void:
	if get_parent() is PlayerController:
		_player = get_parent() as PlayerController
	_build_persistent_vfx()


func _exit_tree() -> void:
	_clear_spawned_nodes()
	if is_instance_valid(_glint_mesh) and _glint_mesh.get_parent() != self:
		_glint_mesh.queue_free()
	_glint_mesh = null


func reset_state() -> void:
	cancel_held_actions()
	_clear_spawned_nodes()
	arsenal = Arsenal.new()
	marks.clear()
	spirit_gain_mult = 1.0
	realm_gain_mult = 1.0
	_last_swing_start = -100.0
	reset_swing_state()
	_clear_input_buffer()
	_trail_emit_left = 0.0
	_trail_emit_element = &""
	_trail_step_accum = 0.0
	_has_last_patch = false
	_thunder_dash_left = 0.0
	_thunder_dash_hit_ids.clear()
	_prune_accum = 0.0


func reset_swing_state() -> void:
	_combo_index = 0
	_last_swing_duration = 0.0
	_resonance_cue_fired = true
	_set_glint_visible(false)


func _clear_spawned_nodes() -> void:
	for entry: Dictionary in _vfx:
		var n: Node = entry.get("node", null) as Node
		if is_instance_valid(n):
			n.queue_free()
	_vfx.clear()
	for proj: Dictionary in _projectiles:
		var m: Node = proj.get("mesh", null) as Node
		if is_instance_valid(m):
			m.queue_free()
	_projectiles.clear()
	for patch: Dictionary in _trail_patches:
		var pm: Node = patch.get("mesh", null) as Node
		if is_instance_valid(pm):
			pm.queue_free()
	_trail_patches.clear()
	for torn: Dictionary in _tornadoes:
		var tm: Node = torn.get("mesh", null) as Node
		if is_instance_valid(tm):
			tm.queue_free()
	_tornadoes.clear()
	_clear_ice_wall()


func _clear_ice_wall() -> void:
	if is_instance_valid(_ice_wall):
		_ice_wall.collision_layer = 0
		_ice_wall.queue_free()
	_ice_wall = null
	_ice_wall_left = 0.0


func has_active_ice_wall() -> bool:
	return is_instance_valid(_ice_wall) and _ice_wall_left > 0.0


func active_tornado_count() -> int:
	return _tornadoes.size()


func status_key_for(target: Node3D) -> int:
	if target is MatronPart:
		var mp: MatronPart = target as MatronPart
		if is_instance_valid(mp.owner_boss):
			return mp.owner_boss.get_instance_id()
	return target.get_instance_id()


func freeze_duration_for(target: Node3D) -> float:
	if target is MatronPart or target is MatronBoss:
		return 0.0
	if target is BlightActor and (target as BlightActor).is_elite:
		return Tuning.FROST_FREEZE_TIME_ELITE
	return Tuning.FROST_FREEZE_TIME


func status_of_target(target: Node3D) -> StringName:
	if _player == null or not is_instance_valid(target):
		return &""
	return Reactions.status_of(marks, status_key_for(target), _player.sim_time)


func is_target_frozen(target: Node3D) -> bool:
	return status_of_target(target) == Reactions.STATUS_FROZEN


func target_time_scale(target: Node3D) -> float:
	if _player == null or not is_instance_valid(target):
		return 1.0
	return Reactions.time_scale(marks, status_key_for(target), _player.sim_time)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_held_actions()


func start_guard(now: float) -> void:
	_guarding = true
	_guard_start = now


func cancel_held_actions() -> void:
	_cancel_charge()
	_stop_guard()
	_clear_input_buffer()


func _clear_input_buffer() -> void:
	_buf_switch = false
	_buf_form1 = false
	_buf_form2 = false
	_buf_form3 = false


func is_guarding() -> bool:
	return _guarding


func is_charging_orb() -> bool:
	return _charging_orb


func is_resonance_glint_visible() -> bool:
	return is_instance_valid(_glint_mesh) and _glint_mesh.visible


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	var now: float = _player.sim_time
	if _player.is_frozen_this_tick():
		if Input.is_action_just_pressed(InputActions.SWITCH_STYLE):
			_buf_switch = true
		if Input.is_action_just_pressed(InputActions.FORM1):
			_buf_form1 = true
		if Input.is_action_just_pressed(InputActions.FORM2):
			_buf_form2 = true
		if Input.is_action_just_pressed(InputActions.FORM3):
			_buf_form3 = true
		# Keep active world-space projectiles, trails, tornadoes, ice wall, and VFX ticking during player hitstop.
		_tick_trails(delta, now)
		_tick_tornadoes(delta, now)
		_tick_ice_wall(delta)
		_tick_projectiles(delta, now)
		_tick_vfx(delta)
		return

	var want_switch: bool = _buf_switch
	var want_form1: bool = _buf_form1
	var want_form2: bool = _buf_form2
	var want_form3: bool = _buf_form3
	_clear_input_buffer()

	_handle_style_switch(now, want_switch)
	if _guarding and not Input.is_action_pressed(InputActions.FORM2):
		_stop_guard()
	_handle_form1(now, want_form1)
	_tick_resonance_cue(now)
	_handle_form2(delta, now, want_form2)
	_handle_form3(now, want_form3)
	_tick_thunder_dash(delta, now)
	_tick_trails(delta, now)
	_tick_tornadoes(delta, now)
	_tick_ice_wall(delta)
	_tick_projectiles(delta, now)
	_tick_vfx(delta)
	_prune_accum += delta
	if _prune_accum >= 5.0:
		_prune_accum = 0.0
		Reactions.prune_expired(marks, now)


func resolve_incoming_attack(
	incoming_dmg: float,
	is_projectile: bool,
	shooter: Node3D,
	now: float,
) -> Dictionary:
	if _player == null:
		return {"outcome": &"hit", "damage_taken": incoming_dmg, "stagger": 0.0}

	if _player.invulnerable(now):
		if _player.is_in_perfect_dodge_window(now):
			_player.trigger_perfect_dodge()
			attack_resolved.emit(&"perfect_dodge")
			return {"outcome": &"perfect_dodge", "damage_taken": 0.0, "stagger": 0.0}
		attack_resolved.emit(&"dodge")
		return {"outcome": &"dodge", "damage_taken": 0.0, "stagger": 0.0}

	if not _guarding or arsenal.active != Arsenal.STYLE_MOON:
		attack_resolved.emit(&"hit")
		return {"outcome": &"hit", "damage_taken": incoming_dmg, "stagger": 0.0}

	var res: StringName = Arsenal.guard_result(now - _guard_start)
	if res == &"parry":
		_spawn_box_vfx(_player.global_position + Vector3(0.0, 1.1, 0.0), Vector3(1.8, 1.8, 0.2), _GOLD_COLOR, 0.18, _player.facing)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 1.1, 0.0), _GOLD_COLOR, 14, 5.8, 0.28)
		if is_projectile:
			var spawn_pos: Vector3 = _player.global_position + Vector3(0.0, 1.1, 0.0)
			var aim_3d := Vector3(_player.facing.x, 0.0, _player.facing.y)
			var aim_target: Node3D = shooter
			if is_instance_valid(aim_target) and not aim_target.visible and aim_target.has_method(&"fallback_target"):
				aim_target = aim_target.call(&"fallback_target") as Node3D
			if is_instance_valid(aim_target) and aim_target.visible:
				var to_s: Vector3 = (aim_target.global_position + Vector3(0.0, 1.1, 0.0)) - spawn_pos
				if to_s.length_squared() > 0.001:
					aim_3d = to_s.normalized()
			_spawn_projectile(
				spawn_pos,
				aim_3d * Tuning.EMBER_F2_SPEED,
				incoming_dmg * Tuning.MOON_GUARD_REFLECT_MULT,
				_ORB_HIT_RADIUS,
				Arsenal.STYLE_MOON,
				true,
			)
			parry_landed.emit(true)
			attack_resolved.emit(&"parry_reflect")
			return {"outcome": &"parry_reflect", "damage_taken": 0.0, "stagger": 0.0}
		parry_landed.emit(false)
		attack_resolved.emit(&"parry")
		return {"outcome": &"parry", "damage_taken": 0.0, "stagger": Tuning.MOON_GUARD_STAGGER_TIME}

	if _player.stats.spend(Tuning.MOON_GUARD_BLOCK_COST):
		attack_resolved.emit(&"block")
		return {
			"outcome": &"block",
			"damage_taken": incoming_dmg * (1.0 - Tuning.MOON_GUARD_BLOCK_REDUCE),
			"stagger": 0.0,
		}
	spirit_refused.emit()
	_stop_guard()
	attack_resolved.emit(&"guard_break")
	return {"outcome": &"guard_break", "damage_taken": incoming_dmg, "stagger": 0.0}


func _handle_style_switch(now: float, buffered: bool = false) -> void:
	if not buffered and not Input.is_action_just_pressed(InputActions.SWITCH_STYLE):
		return
	if arsenal.switch_style(now):
		cancel_held_actions()
		reset_swing_state()
		var col: Color = Arsenal.style_color(arsenal.active)
		_spawn_box_vfx(_player.global_position + Vector3(0.0, 1.0, 0.0), Vector3(1.2, 0.25, 1.2), col, 0.16, _player.facing)
		style_switched.emit(arsenal.active)


func _handle_form1(now: float, buffered: bool = false) -> void:
	if not buffered and not Input.is_action_just_pressed(InputActions.FORM1):
		return
	if _guarding or _charging_orb:
		return

	var since_last: float = now - _last_swing_start
	if not arsenal.zero_cooldowns and _last_swing_duration > 0.0 and since_last < _last_swing_duration * 0.55:
		return

	var style: StringName = arsenal.active
	var swing_dur: float = Arsenal.form1_swing(style)
	var max_hits: int = 1
	if style == Arsenal.STYLE_EMBER:
		max_hits = Tuning.EMBER_F1_HITS
	elif style == Arsenal.STYLE_MOON:
		max_hits = Tuning.MOON_F1_HITS
	elif style == Arsenal.STYLE_FROST:
		max_hits = Tuning.FROST_F1_HITS

	var is_res: bool = false
	if _player.has_free_resonance:
		_player.has_free_resonance = false
		is_res = true
	elif _last_swing_duration > 0.0 and CombatStats.is_resonance(since_last, _last_swing_duration, resonance_window_mult):
		is_res = true

	if since_last > _last_swing_duration + 0.45:
		_combo_index = 0

	_combo_index = (_combo_index % max_hits) + 1
	_last_swing_start = now
	_last_swing_duration = swing_dur
	_resonance_cue_fired = false
	_set_glint_visible(false)
	swing_started.emit(style)
	form_cast.emit(style, 1)

	var targets: Array[Node3D] = _get_combat_targets()
	var origin := Vector2(_player.global_position.x, _player.global_position.z)
	var vfx_color: Color = _GOLD_COLOR if is_res else Arsenal.style_color(style)

	# Storm F1: Lightning Strike snaps to nearest target within 10 m, interrupts charging Wardens.
	if style == Arsenal.STYLE_STORM:
		var bolt_target: Node3D = _pick_lightning_target(targets, Tuning.STORM_F1_RANGE)
		var strike_pos: Vector3
		var landed_storm: bool = false
		if bolt_target != null:
			var to_b := Vector2(bolt_target.global_position.x - origin.x, bolt_target.global_position.z - origin.y)
			if to_b.length_squared() > 0.001:
				_player.facing = to_b.normalized()
			strike_pos = bolt_target.global_position
			landed_storm = _apply_hit(bolt_target, Tuning.STORM_F1_DMG, Arsenal.STYLE_STORM, now, {"res": is_res})
		else:
			var aim_pt: Vector2 = origin + _player.facing.normalized() * 5.0
			strike_pos = Vector3(aim_pt.x, YugureField.height_at(aim_pt.x, aim_pt.y), aim_pt.y)
			element_impact.emit(Arsenal.STYLE_STORM, strike_pos, 2.0)
		_spawn_lightning_bolt_vfx(strike_pos, vfx_color)
		area_impact.emit(strike_pos, 2.2, 7.0)
		if is_res and landed_storm:
			_player.stats.gain_spirit(Tuning.SPIRIT_RESONANCE_REFUND)
		return

	var atk_range: float = Tuning.FROST_F1_RANGE if style == Arsenal.STYLE_FROST else (Tuning.EMBER_F1_RANGE if style == Arsenal.STYLE_EMBER else Tuning.MOON_F1_RANGE)
	_snap_soft_target(targets, atk_range * 1.8)

	var arc_deg: float = Tuning.FROST_F1_ARC_DEG if style == Arsenal.STYLE_FROST else (Tuning.EMBER_F1_ARC_DEG if style == Arsenal.STYLE_EMBER else Tuning.MOON_F1_ARC_DEG)
	if _is_last_light():
		arc_deg *= Tuning.LAST_LIGHT_ARC_MULT
	var base_dmg: float = Tuning.FROST_F1_DMG if style == Arsenal.STYLE_FROST else (Tuning.EMBER_F1_DMG if style == Arsenal.STYLE_EMBER else Tuning.MOON_F1_DMG)

	var slash_pos: Vector3 = _player.global_position + Vector3(_player.facing.x * 1.35, 1.05, _player.facing.y * 1.35)
	_spawn_box_vfx(slash_pos, Vector3(atk_range * 0.95, 0.14, 0.7), vfx_color, 0.16, _player.facing)
	area_impact.emit(slash_pos, atk_range * 0.65, 6.0)
	if style == Arsenal.STYLE_EMBER or style == Arsenal.STYLE_FROST:
		element_impact.emit(style, slash_pos, 1.8)

	var hit_ids: Dictionary = {}
	var landed_any: bool = false
	for t: Node3D in targets:
		if not _is_live_target(t):
			continue
		var t_pos := Vector2(t.global_position.x, t.global_position.z)
		if Targeting.in_arc(origin, _player.facing, t_pos, atk_range, arc_deg):
			var tid: int = t.get_instance_id()
			if _apply_hit(t, base_dmg, style, now, {"res": is_res}):
				landed_any = true
				hit_ids[tid] = true

	# Moonlight 2nd combo hit fires a 12 m crescent wave along facing
	if style == Arsenal.STYLE_MOON and _combo_index == 2:
		if _fire_moonlight_wave(targets, is_res, now, hit_ids):
			landed_any = true

	if is_res and landed_any:
		_player.stats.gain_spirit(Tuning.SPIRIT_RESONANCE_REFUND)


func _pick_lightning_target(targets: Array[Node3D], max_range: float) -> Node3D:
	var origin := Vector2(_player.global_position.x, _player.global_position.z)
	var dicts: Array[Dictionary] = []
	var by_id: Dictionary = {}
	var nearest: Node3D = null
	var nearest_d_sq: float = INF
	for t: Node3D in targets:
		if not _is_live_target(t):
			continue
		var p := Vector2(t.global_position.x, t.global_position.z)
		var d_sq: float = origin.distance_squared_to(p)
		if d_sq <= max_range * max_range:
			var id: int = t.get_instance_id()
			by_id[id] = t
			dicts.append({"id": id, "pos": p})
			if d_sq < nearest_d_sq:
				nearest_d_sq = d_sq
				nearest = t
	var soft: int = Targeting.soft_target(origin, _player.facing, dicts, max_range)
	if soft != -1 and by_id.has(soft):
		return by_id[soft] as Node3D
	return nearest


func _spawn_lightning_bolt_vfx(pos: Vector3, col: Color) -> void:
	_spawn_box_vfx(pos + Vector3(0.0, 3.2, 0.0), Vector3(0.28, 6.4, 0.28), col, 0.22, Vector2(0.0, -1.0))
	_spawn_particle_burst(pos + Vector3(0.0, 1.0, 0.0), col, 12, 5.4, 0.24)


func _fire_moonlight_wave(targets: Array[Node3D], is_res: bool, now: float, hit_ids: Dictionary) -> bool:
	var origin := Vector2(_player.global_position.x, _player.global_position.z)
	var dir: Vector2 = _player.facing.normalized()
	var wave_mid: Vector3 = _player.global_position + Vector3(dir.x * (Tuning.MOON_F1_WAVE_LEN * 0.5), 1.0, dir.y * (Tuning.MOON_F1_WAVE_LEN * 0.5))
	var col: Color = _GOLD_COLOR if is_res else _MOON_COLOR
	_spawn_box_vfx(wave_mid, Vector3(1.4, 0.12, Tuning.MOON_F1_WAVE_LEN), col, 0.22, dir)
	_spawn_particle_burst(_player.global_position + Vector3(dir.x * 2.0, 1.0, dir.y * 2.0), col, 10, 5.2, 0.24)

	var landed: bool = false
	for t: Node3D in targets:
		if not _is_live_target(t):
			continue
		if hit_ids.has(t.get_instance_id()):
			continue
		var rel := Vector2(t.global_position.x - origin.x, t.global_position.z - origin.y)
		var along: float = rel.dot(dir)
		if along < 0.0 or along > Tuning.MOON_F1_WAVE_LEN:
			continue
		var perp: float = absf(rel.x * (-dir.y) + rel.y * dir.x)
		if perp <= _WAVE_HALF_WIDTH:
			var tid: int = t.get_instance_id()
			if _apply_hit(t, Tuning.MOON_F1_WAVE_DMG, Arsenal.STYLE_MOON, now, {"res": is_res, "heavy": true}):
				landed = true
				hit_ids[tid] = true
	return landed


func _handle_form2(delta: float, now: float, buffered: bool = false) -> void:
	if arsenal.active == Arsenal.STYLE_MOON:
		_cancel_charge()
		if Input.is_action_pressed(InputActions.FORM2):
			if not _guarding:
				start_guard(now)
				form_cast.emit(Arsenal.STYLE_MOON, 2)
			if _guard_mesh != null:
				_guard_mesh.visible = true
				var mat: StandardMaterial3D = _guard_mesh.material_override as StandardMaterial3D
				if mat != null:
					var is_parry: bool = Arsenal.guard_result(now - _guard_start) == &"parry"
					var guard_rgb: Color = _GOLD_COLOR if is_parry else _MOON_COLOR
					mat.albedo_color = Color(guard_rgb.r, guard_rgb.g, guard_rgb.b, 0.32)
					mat.emission = Color(guard_rgb.r, guard_rgb.g, guard_rgb.b, 1.0)
		elif _guarding:
			_stop_guard()
		return

	_stop_guard()
	if arsenal.active == Arsenal.STYLE_STORM or arsenal.active == Arsenal.STYLE_FROST:
		_cancel_charge()
		if not buffered and not Input.is_action_just_pressed(InputActions.FORM2):
			return
		if arsenal.cooldown_left(2, now) > 0.0:
			return
		if not arsenal.try_form(2, now, _player.stats):
			spirit_refused.emit()
			return
		form_cast.emit(arsenal.active, 2)
		if arsenal.active == Arsenal.STYLE_STORM:
			_spawn_tornado()
		else:
			_spawn_ice_wall(now)
		return
	if Input.is_action_pressed(InputActions.FORM2):
		if not _charging_orb:
			if arsenal.cooldown_left(2, now) > 0.0:
				return
			if not _player.stats.infinite_spirit and _player.stats.spirit < arsenal.form_cost(Arsenal.STYLE_EMBER, 2):
				if Input.is_action_just_pressed(InputActions.FORM2):
					spirit_refused.emit()
				return
			_charging_orb = true
			_charge_time = 0.0
		_charge_time = minf(Tuning.EMBER_F2_MAX_CHARGE, _charge_time + delta)
		if _charge_mesh != null:
			_charge_mesh.visible = true
			var s: float = lerpf(0.25, 0.65, _charge_time / Tuning.EMBER_F2_MAX_CHARGE)
			_charge_mesh.scale = Vector3.ONE * s
			_charge_mesh.position = Vector3(_player.facing.x * 1.1, 1.15, _player.facing.y * 1.1)
	elif _charging_orb:
		var held_time: float = _charge_time
		_cancel_charge()
		if held_time < Tuning.EMBER_F2_MIN_CHARGE:
			return
		if arsenal.cooldown_left(2, now) > 0.0:
			return
		if not arsenal.try_form(2, now, _player.stats):
			spirit_refused.emit()
			return
		var charge_ratio: float = clampf(
			(held_time - Tuning.EMBER_F2_MIN_CHARGE) / (Tuning.EMBER_F2_MAX_CHARGE - Tuning.EMBER_F2_MIN_CHARGE),
			0.0,
			1.0,
		)
		var orb_dmg: float = lerpf(Tuning.EMBER_F2_DMG_MIN, Tuning.EMBER_F2_DMG_MAX, charge_ratio)
		var aim: Vector2 = _player.facing.normalized()
		form_cast.emit(Arsenal.STYLE_EMBER, 2)
		var orb_radius: float = Tuning.EMBER_F2_RADIUS + (Tuning.LAST_LIGHT_EMBER_F2_BONUS_R if _is_last_light() else 0.0)
		_spawn_projectile(
			_player.global_position + Vector3(aim.x * 1.1, 1.15, aim.y * 1.1),
			Vector3(aim.x, 0.0, aim.y) * Tuning.EMBER_F2_SPEED,
			orb_dmg,
			orb_radius,
			Arsenal.STYLE_EMBER,
			false,
		)


func _handle_form3(now: float, buffered: bool = false) -> void:
	if not buffered and not Input.is_action_just_pressed(InputActions.FORM3):
		return
	if arsenal.cooldown_left(3, now) > 0.0:
		return
	if not arsenal.try_form(3, now, _player.stats):
		spirit_refused.emit()
		return
	cancel_held_actions()
	form_cast.emit(arsenal.active, 3)
	var dir: Vector2 = _player.facing.normalized()
	if arsenal.active == Arsenal.STYLE_EMBER:
		_player.dash_to(dir, Tuning.EMBER_F3_DIST, Tuning.EMBER_F3_TIME)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 0.7, 0.0), _EMBER_COLOR, 12, 4.6, 0.28)
		_start_trail(Arsenal.STYLE_EMBER, Tuning.EMBER_F3_TIME)
	elif arsenal.active == Arsenal.STYLE_MOON:
		_spawn_box_vfx(_player.global_position + Vector3(0.0, 0.9, 0.0), Vector3(0.7, 1.6, 0.7), _MOON_COLOR, 0.2, dir)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 0.9, 0.0), _MOON_COLOR, 10, 4.4, 0.24)
		_player.blink_to(dir, Tuning.MOON_F3_DIST)
		_spawn_box_vfx(_player.global_position + Vector3(0.0, 0.9, 0.0), Vector3(0.9, 1.6, 0.9), _GOLD_COLOR, 0.16, dir)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 0.9, 0.0), _GOLD_COLOR, 10, 4.8, 0.24)
	elif arsenal.active == Arsenal.STYLE_STORM:
		var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
		_thunder_dash_prev = _player.global_position
		_thunder_dash_impact_pos = _player.global_position
		_thunder_dash_left = Tuning.STORM_F3_TIME
		_thunder_dash_hit_ids.clear()
		_player.dash_to(dir, Tuning.STORM_F3_DIST, Tuning.STORM_F3_TIME, true)
		_spawn_box_vfx(_player.global_position + Vector3(dir.x * 2.0, 1.0, dir.y * 2.0), Vector3(0.6, 1.4, 4.0), scol, 0.2, dir)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 0.9, 0.0), scol, 14, 5.6, 0.24)
		element_impact.emit(Arsenal.STYLE_STORM, _player.global_position, 1.8)
	elif arsenal.active == Arsenal.STYLE_FROST:
		var fcol: Color = Arsenal.style_color(Arsenal.STYLE_FROST)
		_player.dash_to(dir, Tuning.FROST_F3_DIST, Tuning.FROST_F3_TIME)
		_spawn_particle_burst(_player.global_position + Vector3(0.0, 0.5, 0.0), fcol, 12, 4.4, 0.26)
		_start_trail(Arsenal.STYLE_FROST, Tuning.FROST_F3_TIME)
		element_impact.emit(Arsenal.STYLE_FROST, _player.global_position, 2.0)


func _start_trail(element: StringName, duration: float) -> void:
	_trail_emit_element = element
	_trail_emit_left = duration
	_trail_step_accum = 0.0
	_has_last_patch = false


func _spawn_tornado() -> void:
	var dir: Vector2 = _player.facing.normalized()
	var cx: float = _player.global_position.x + dir.x * Tuning.STORM_F2_DIST
	var cz: float = _player.global_position.z + dir.y * Tuning.STORM_F2_DIST
	var center := Vector3(cx, YugureField.height_at(cx, cz), cz)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.9
	cyl.bottom_radius = 0.65
	cyl.height = 4.2
	var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
	var mesh: MeshInstance3D = _create_vfx_mesh(cyl, Vector3.ONE, Color(scol.r, scol.g, scol.b, 0.42))
	mesh.global_position = center + Vector3(0.0, 2.1, 0.0)
	_spawn_particle_burst(center + Vector3(0.0, 1.0, 0.0), scol, 14, 5.0, 0.30)
	_tornadoes.append({
		"pos": center,
		"remaining": Tuning.STORM_F2_TIME,
		"tick_accum": 0.45,
		"mesh": mesh,
	})
	element_impact.emit(Arsenal.STYLE_STORM, center, Tuning.STORM_F2_PULL_RADIUS * 0.5)
	area_impact.emit(center, Tuning.STORM_F2_PULL_RADIUS * 0.6, 8.0)


func _tick_tornadoes(delta: float, now: float) -> void:
	if _tornadoes.is_empty():
		return
	var targets: Array[Node3D] = _get_combat_targets()
	for i: int in range(_tornadoes.size() - 1, -1, -1):
		var torn: Dictionary = _tornadoes[i]
		torn["remaining"] = float(torn["remaining"]) - delta
		torn["tick_accum"] = float(torn["tick_accum"]) + delta
		var center: Vector3 = torn["pos"] as Vector3
		var mesh: MeshInstance3D = torn["mesh"] as MeshInstance3D
		if is_instance_valid(mesh):
			mesh.rotation.y += delta * 6.5
		for t: Node3D in targets:
			if not _is_live_target(t) or t is MatronPart or is_target_frozen(t):
				continue
			if not (t is CharacterBody3D):
				continue
			var to_c := Vector2(center.x - t.global_position.x, center.z - t.global_position.z)
			var dist: float = to_c.length()
			if dist > 0.6 and dist <= Tuning.STORM_F2_PULL_RADIUS:
				var step: float = minf(dist - 0.5, Tuning.STORM_F2_PULL_SPEED * delta)
				var d_xz: Vector2 = to_c / dist
				(t as CharacterBody3D).move_and_collide(Vector3(d_xz.x * step, 0.0, d_xz.y * step))
		if float(torn["tick_accum"]) >= 0.5:
			torn["tick_accum"] = 0.0
			for t: Node3D in targets:
				if not _is_live_target(t):
					continue
				var flat_d: float = Vector2(t.global_position.x - center.x, t.global_position.z - center.z).length()
				if flat_d <= Tuning.STORM_F2_PULL_RADIUS:
					_apply_hit(t, Tuning.STORM_F2_DPS * 0.5, Arsenal.STYLE_STORM, now, {"dot": true, "attacker_hitstop": false, "kb_origin": center})
			element_impact.emit(Arsenal.STYLE_STORM, center, Tuning.STORM_F2_PULL_RADIUS * 0.5)
		if float(torn["remaining"]) <= 0.0:
			if is_instance_valid(mesh):
				mesh.queue_free()
			_tornadoes.remove_at(i)


func _spawn_ice_wall(now: float) -> void:
	_clear_ice_wall()
	var dir: Vector2 = _player.facing.normalized()
	var right := Vector2(-dir.y, dir.x)
	var wx: float = _player.global_position.x + dir.x * Tuning.FROST_F2_WALL_DIST
	var wz: float = _player.global_position.z + dir.y * Tuning.FROST_F2_WALL_DIST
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
	mesh.material_override = _make_vfx_material(Color(fcol.r, fcol.g, fcol.b, 0.72))
	body.add_child(mesh)

	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(body)
	body.global_position = wall_center
	body.rotation.y = atan2(-dir.x, -dir.y)
	_ice_wall = body
	_ice_wall_left = Tuning.FROST_F2_WALL_TIME

	_spawn_particle_burst(Vector3(wx, wy + 1.0, wz), fcol, 16, 5.2, 0.30)
	area_impact.emit(Vector3(wx, wy + 0.8, wz), Tuning.FROST_F2_WALL_WIDTH * 0.55, 9.0)
	element_impact.emit(Arsenal.STYLE_FROST, Vector3(wx, wy, wz), Tuning.FROST_F2_WALL_WIDTH * 0.5)

	var half_w: float = Tuning.FROST_F2_WALL_WIDTH * 0.5 + 0.55
	var half_d: float = Tuning.FROST_F2_WALL_DEPTH * 0.5 + 0.75
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var rel := Vector2(t.global_position.x - wx, t.global_position.z - wz)
		if absf(rel.dot(right)) <= half_w and absf(rel.dot(dir)) <= half_d:
			_apply_hit(t, Tuning.FROST_F2_DMG, Arsenal.STYLE_FROST, now, {"heavy": true, "kb_origin": Vector3(wx, wy, wz)})


func _tick_ice_wall(delta: float) -> void:
	if not is_instance_valid(_ice_wall):
		_ice_wall = null
		_ice_wall_left = 0.0
		return
	_ice_wall_left -= delta
	if _ice_wall_left <= 0.0:
		_clear_ice_wall()


func _tick_thunder_dash(delta: float, now: float) -> void:
	if _thunder_dash_left <= 0.0:
		return
	_thunder_dash_left = maxf(0.0, _thunder_dash_left - delta)
	var p0 := Vector2(_thunder_dash_prev.x, _thunder_dash_prev.z)
	var p1 := Vector2(_player.global_position.x, _player.global_position.z)
	var seg: Vector2 = p1 - p0
	var seg_len_sq: float = seg.length_squared()
	var w_sq: float = Tuning.STORM_F3_WIDTH * Tuning.STORM_F3_WIDTH
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var tid: int = t.get_instance_id()
		if _thunder_dash_hit_ids.has(tid):
			continue
		var pt := Vector2(t.global_position.x, t.global_position.z)
		var closest: Vector2 = p0
		if seg_len_sq > 0.0001:
			var u: float = clampf((pt - p0).dot(seg) / seg_len_sq, 0.0, 1.0)
			closest = p0 + seg * u
		if pt.distance_squared_to(closest) <= w_sq:
			_thunder_dash_hit_ids[tid] = true
			_apply_hit(t, Tuning.STORM_F3_DMG, Arsenal.STYLE_STORM, now, {"attacker_hitstop": false})
	if _player.global_position.distance_squared_to(_thunder_dash_impact_pos) >= 1.5 * 1.5:
		_thunder_dash_impact_pos = _player.global_position
		element_impact.emit(Arsenal.STYLE_STORM, _player.global_position, 1.8)
	_thunder_dash_prev = _player.global_position


func _tick_trails(delta: float, now: float) -> void:
	if _trail_emit_left > 0.0:
		_trail_emit_left = maxf(0.0, _trail_emit_left - delta)
		_trail_step_accum += delta
		if _trail_step_accum >= 0.06:
			_trail_step_accum = 0.0
			var is_frost: bool = (_trail_emit_element == Arsenal.STYLE_FROST)
			var spacing: float = 1.3 if is_frost else 1.2
			var patch_pos := Vector3(_player.global_position.x, _player.global_position.y + 0.05, _player.global_position.z)
			if not _has_last_patch or patch_pos.distance_to(_last_patch_pos) >= spacing:
				_has_last_patch = true
				_last_patch_pos = patch_pos
				var base_col: Color = Arsenal.style_color(_trail_emit_element)
				var col: Color = Color(base_col.r, base_col.g, base_col.b, 0.65) if is_frost else _EMBER_COLOR
				var mesh_scale: Vector3 = Vector3(1.2, 0.06, 1.2) if is_frost else Vector3(1.1, 0.08, 1.1)
				var patch_mesh: MeshInstance3D = _create_vfx_mesh(BoxMesh.new(), mesh_scale, col)
				patch_mesh.global_position = patch_pos
				_trail_patches.append({
					"element": _trail_emit_element,
					"pos": patch_pos,
					"remaining": Tuning.FROST_F3_TRAIL_TIME if is_frost else Tuning.EMBER_F3_TRAIL_TIME,
					"tick_accum": 0.35 if is_frost else 0.25,
					"dmg": Tuning.FROST_F3_TRAIL_DMG if is_frost else Tuning.EMBER_F3_TRAIL_DPS * 0.5,
					"hit_radius": 1.25 if is_frost else 1.1,
					"attacker_hitstop": not is_frost,
					"mesh": patch_mesh,
				})
				element_impact.emit(_trail_emit_element, patch_pos, 1.8 if is_frost else 1.4)

	if _trail_patches.is_empty():
		return
	var targets: Array[Node3D] = _get_combat_targets()
	for i: int in range(_trail_patches.size() - 1, -1, -1):
		var p: Dictionary = _trail_patches[i]
		p["remaining"] = float(p["remaining"]) - delta
		p["tick_accum"] = float(p["tick_accum"]) + delta
		if float(p["tick_accum"]) >= 0.5:
			p["tick_accum"] = 0.0
			var p_pos: Vector3 = p["pos"] as Vector3
			var p_elem: StringName = p["element"] as StringName
			var p_dmg: float = float(p["dmg"])
			var p_rad: float = float(p["hit_radius"])
			var hit_opts: Dictionary = {"dot": true, "attacker_hitstop": bool(p["attacker_hitstop"])}
			for t: Node3D in targets:
				if not _is_live_target(t):
					continue
				var flat_d: float = Vector2(t.global_position.x - p_pos.x, t.global_position.z - p_pos.z).length()
				if flat_d <= p_rad:
					_apply_hit(t, p_dmg, p_elem, now, hit_opts)
		if float(p["remaining"]) <= 0.0:
			var m: Node = p["mesh"] as Node
			if is_instance_valid(m):
				m.queue_free()
			_trail_patches.remove_at(i)


func _spawn_projectile(
	pos: Vector3,
	vel_3d: Vector3,
	dmg: float,
	burst_radius: float,
	element: StringName,
	reflected: bool,
) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	var col: Color = _GOLD_COLOR if reflected else Arsenal.style_color(element)
	var mesh: MeshInstance3D = _create_vfx_mesh(sphere, Vector3.ONE, col)
	mesh.global_position = pos
	_projectiles.append({
		"pos": pos,
		"vel": vel_3d,
		"dmg": dmg,
		"radius": burst_radius,
		"remaining": _ORB_MAX_LIFE,
		"element": element,
		"reflected": reflected,
		"mesh": mesh,
	})


func _tick_projectiles(delta: float, now: float) -> void:
	if _projectiles.is_empty():
		return
	var targets: Array[Node3D] = _get_combat_targets()
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() != null else null
	for i: int in range(_projectiles.size() - 1, -1, -1):
		var proj: Dictionary = _projectiles[i]
		var vel: Vector3 = proj["vel"] as Vector3
		var prev_pos: Vector3 = proj["pos"] as Vector3
		var pos: Vector3 = prev_pos + vel * delta
		proj["pos"] = pos
		proj["remaining"] = float(proj["remaining"]) - delta
		var mesh: MeshInstance3D = proj["mesh"] as MeshInstance3D
		if is_instance_valid(mesh):
			mesh.global_position = pos

		var radius: float = float(proj["radius"])
		var hit_radius: float = minf(_ORB_HIT_RADIUS, radius) + 0.55
		var detonated: bool = float(proj["remaining"]) <= 0.0

		if not detonated and space_state != null and prev_pos.distance_squared_to(pos) > 0.0001:
			var ray := PhysicsRayQueryParameters3D.create(prev_pos, pos, Tuning.LAYER_WORLD)
			var wall_hit: Dictionary = space_state.intersect_ray(ray)
			if not wall_hit.is_empty():
				pos = wall_hit["position"] as Vector3
				proj["pos"] = pos
				if is_instance_valid(mesh):
					mesh.global_position = pos
				detonated = true

		if not detonated:
			for t: Node3D in targets:
				if not _is_live_target(t):
					continue
				var flat_dist: float = Vector2(t.global_position.x - pos.x, t.global_position.z - pos.z).length()
				if flat_dist <= hit_radius:
					detonated = true
					break

		if detonated:
			var dmg: float = float(proj["dmg"])
			var elem: StringName = proj["element"] as StringName
			var refl: bool = bool(proj["reflected"])
			var burst_sphere := SphereMesh.new()
			burst_sphere.radius = maxf(radius, 0.8)
			burst_sphere.height = burst_sphere.radius * 2.0
			var burst_col: Color = _GOLD_COLOR if refl else Arsenal.style_color(elem)
			var burst_node: MeshInstance3D = _create_vfx_mesh(burst_sphere, Vector3.ONE, burst_col)
			burst_node.global_position = pos
			_vfx.append({"node": burst_node, "remaining": 0.2})
			_spawn_particle_burst(pos, burst_col, 16, 6.4, 0.30)
			area_impact.emit(pos, radius, 10.0)
			element_impact.emit(elem, pos, radius)
			var blast_r_sq: float = (radius + 0.55) * (radius + 0.55)
			var mask_hits: Array[Dictionary] = []
			var other_hits: Array[Node3D] = []
			for t: Node3D in targets:
				if not _is_live_target(t):
					continue
				var dx: float = t.global_position.x - pos.x
				var dz: float = t.global_position.z - pos.z
				var d_sq: float = dx * dx + dz * dz
				if not (d_sq <= blast_r_sq):
					continue
				if t is MatronPart and (t as MatronPart).part_kind == &"mask":
					mask_hits.append({"part": t, "dist_sq": d_sq, "idx": (t as MatronPart).part_index})
				else:
					other_hits.append(t)
			mask_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: float = float(a["dist_sq"])
				var db: float = float(b["dist_sq"])
				if da != db:
					return da < db
				return int(a["idx"]) < int(b["idx"])
			)
			var max_masks: int = 1 if refl else Tuning.MATRON_MAX_AOE_MASKS
			var masks_per_boss: Dictionary = {}
			var proj_opts: Dictionary = {"reflected": refl, "heavy": true, "attacker_hitstop": false, "kb_origin": pos}
			for mh: Dictionary in mask_hits:
				var mp: MatronPart = mh["part"] as MatronPart
				var boss_key: int = mp.owner_boss.get_instance_id() if is_instance_valid(mp.owner_boss) else 0
				var used: int = int(masks_per_boss.get(boss_key, 0))
				if used >= max_masks:
					continue
				masks_per_boss[boss_key] = used + 1
				_apply_hit(mp, dmg, elem, now, proj_opts)
			for ot: Node3D in other_hits:
				_apply_hit(ot, dmg, elem, now, proj_opts)
			if is_instance_valid(mesh):
				mesh.queue_free()
			_projectiles.remove_at(i)


func _apply_hit(
	target: Node3D,
	base_dmg: float,
	element: StringName,
	now: float,
	opts: Dictionary = {},
) -> bool:
	if not _is_live_target(target):
		return false
	var is_res: bool = bool(opts.get("res", false))
	var reflected: bool = bool(opts.get("reflected", false))
	var is_dot: bool = bool(opts.get("dot", false))
	var is_heavy: bool = bool(opts.get("heavy", false))
	var apply_attacker_hitstop: bool = bool(opts.get("attacker_hitstop", true))
	var kb_origin: Variant = opts.get("kb_origin", null)
	var allow_reaction: bool = bool(opts.get("allow_reaction", true))
	var is_env: bool = bool(opts.get("env", false))

	var pre_mult_dmg: float = base_dmg
	if is_res:
		pre_mult_dmg *= Tuning.RESONANCE_MULT

	var target_id: int = target.get_instance_id()
	var status_id: int = status_key_for(target)
	var freeze_dur: float = freeze_duration_for(target)
	var r_res: Dictionary = Reactions.resolve_hit(marks, status_id, element, now, freeze_dur, allow_reaction)
	var reaction: StringName = r_res["reaction"] as StringName
	var triggered_eclipse: bool = (reaction == Reactions.REACT_ECLIPSE)
	var triggered_shatter: bool = (reaction == Reactions.REACT_SHATTER)
	var triggered_any: bool = (reaction != Reactions.REACT_NONE)
	pre_mult_dmg *= float(r_res["mult"])

	var dmg: float = pre_mult_dmg
	if light_mult_fn.is_valid():
		dmg *= float(light_mult_fn.call(_player.global_position, target.global_position))
	dmg *= _damage_mult()

	var sp_mult: float = clampf(spirit_gain_mult, 0.25, 3.0) if is_finite(spirit_gain_mult) else 1.0
	if allow_reaction:
		_player.stats.gain_spirit(Tuning.SPIRIT_PER_HIT * sp_mult)
	# Charge Realm meter before take_hit so a finishing blow that hits 100% can trigger a Realm Clash.
	if not is_dot and allow_reaction and realm_charge_fn.is_valid():
		var gain: float = Tuning.REALM_GAIN_SPECIAL if (is_res or triggered_any) else Tuning.REALM_GAIN_HIT
		var rm_mult: float = clampf(realm_gain_mult, 0.25, 3.0) if is_finite(realm_gain_mult) else 1.0
		realm_charge_fn.call(gain * rm_mult)

	var weight: Dictionary = CombatFeel.hit_weight(is_heavy, is_res, triggered_any, is_dot)
	var hitstop: float = float(weight["hitstop"])
	var shake: float = float(weight["shake"])
	var kb_speed: float = float(weight["knockback"])
	var kb_vec := Vector2.ZERO
	if kb_speed > 0.0:
		var origin_3d: Vector3 = kb_origin as Vector3 if kb_origin is Vector3 else _player.global_position
		var delta_xz := Vector2(
			target.global_position.x - origin_3d.x,
			target.global_position.z - origin_3d.z,
		)
		var push_dir: Vector2 = delta_xz.normalized() if delta_xz.length_squared() > 0.0001 else _player.facing.normalized()
		kb_vec = push_dir * kb_speed
	if hitstop > 0.0 and apply_attacker_hitstop:
		_player.apply_hitstop(hitstop)

	var hit_pos: Vector3 = target.global_position
	var event: Dictionary = {
		"target": target,
		"target_id": target_id,
		"dmg": dmg,
		"resonance": is_res,
		"eclipse": triggered_eclipse,
		"shatter": triggered_shatter,
		"reaction": reaction,
		"froze": bool(r_res["froze"]),
		"element": element,
		"reflected": reflected,
		"dot": is_dot,
		"env": is_env,
		"heavy": is_heavy,
		"hitstop": hitstop,
		"shake": shake,
		"knockback": kb_vec,
		"pos": hit_pos,
	}
	if target.has_method(&"take_hit"):
		target.call(&"take_hit", event)
	if not is_dot:
		var spark_col: Color = _GOLD_COLOR if (is_res or triggered_any) else Arsenal.style_color(element)
		var spark_n: int = 16 if triggered_any else (12 if is_res else 7)
		_spawn_particle_burst(hit_pos + Vector3(0.0, 1.0, 0.0), spark_col, spark_n, 5.2 if triggered_any else 3.8, 0.26)
	hit_landed.emit(event)

	if allow_reaction:
		element_impact.emit(element, hit_pos, 1.6)
		if reaction == Reactions.REACT_STEAM:
			_trigger_steam_burst(hit_pos, now)
		elif reaction == Reactions.REACT_PLASMA:
			_trigger_plasma_chain(target, hit_pos, pre_mult_dmg, now)
		elif reaction == Reactions.REACT_SHATTER:
			_spawn_particle_burst(hit_pos + Vector3(0.0, 1.2, 0.0), Arsenal.style_color(Arsenal.STYLE_FROST), 18, 6.2, 0.30)
	return true


func _build_chain_candidates(
	targets: Array[Node3D],
	origin_xz: Vector2,
	exclude_status_key: int,
) -> Dictionary:
	# Keep at most one (closest) target per status_key so multi-part bosses (Matron masks) never self-chain.
	var best_per_key: Dictionary = {}
	for t: Node3D in targets:
		if not _is_live_target(t):
			continue
		var skey: int = status_key_for(t)
		if skey == exclude_status_key:
			continue
		var pos := Vector2(t.global_position.x, t.global_position.z)
		var d_sq: float = origin_xz.distance_squared_to(pos)
		if not best_per_key.has(skey) or d_sq < float((best_per_key[skey] as Dictionary)["d_sq"]):
			best_per_key[skey] = {"node": t, "pos": pos, "d_sq": d_sq}
	var cands: Array[Dictionary] = []
	var by_id: Dictionary = {}
	for entry_v: Variant in best_per_key.values():
		var entry: Dictionary = entry_v as Dictionary
		var t: Node3D = entry["node"] as Node3D
		var tid: int = t.get_instance_id()
		by_id[tid] = t
		cands.append({"id": tid, "pos": entry["pos"] as Vector2})
	return {"cands": cands, "by_id": by_id}


func _trigger_steam_burst(origin: Vector3, now: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = Tuning.STEAM_BURST_RADIUS
	sphere.height = Tuning.STEAM_BURST_RADIUS * 2.0
	var node: MeshInstance3D = _create_vfx_mesh(sphere, Vector3.ONE, Color(_STEAM_COLOR.r, _STEAM_COLOR.g, _STEAM_COLOR.b, 0.35))
	node.global_position = origin + Vector3(0.0, 0.8, 0.0)
	_vfx.append({"node": node, "remaining": 0.28})
	_spawn_particle_burst(origin + Vector3(0.0, 1.0, 0.0), _STEAM_COLOR, 18, 6.0, 0.32)
	var r_sq: float = Tuning.STEAM_BURST_RADIUS * Tuning.STEAM_BURST_RADIUS
	var steam_opts: Dictionary = {"dot": true, "heavy": true, "attacker_hitstop": false, "kb_origin": origin, "allow_reaction": false}
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var dx: float = t.global_position.x - origin.x
		var dz: float = t.global_position.z - origin.z
		if dx * dx + dz * dz > r_sq:
			continue
		# Neutral element (&"") ensures Steam Burst consumes the triggering mark without re-marking or thawing bystanders.
		_apply_hit(t, Tuning.STEAM_BURST_DMG, &"", now, steam_opts)
		if is_instance_valid(t) and t.has_method(&"apply_flare"):
			var delta_xz := Vector2(dx, dz)
			var push_dir: Vector2 = delta_xz.normalized() if delta_xz.length_squared() > 0.0001 else _player.facing.normalized()
			t.call(&"apply_flare", push_dir * Tuning.STEAM_BURST_PUSH, Tuning.STEAM_BURST_BLIND)


func _trigger_plasma_chain(primary: Node3D, origin: Vector3, pre_mult_dmg: float, now: float) -> void:
	var origin_xz := Vector2(origin.x, origin.z)
	var built: Dictionary = _build_chain_candidates(_get_combat_targets(), origin_xz, status_key_for(primary))
	var cands: Array[Dictionary] = built["cands"] as Array[Dictionary]
	var by_id: Dictionary = built["by_id"] as Dictionary
	var picked: Array[int] = Reactions.chain_targets(
		origin_xz,
		cands,
		-1,
		Tuning.PLASMA_CHAIN_COUNT,
		Tuning.PLASMA_CHAIN_RADIUS,
	)
	var chain_dmg: float = maxf(Tuning.PLASMA_CHAIN_MIN_DMG, pre_mult_dmg * Tuning.PLASMA_CHAIN_MULT)
	var plasma_opts: Dictionary = {"dot": true, "attacker_hitstop": false, "kb_origin": origin, "allow_reaction": false}
	for tid: int in picked:
		var t: Node3D = by_id.get(tid, null) as Node3D
		if not _is_live_target(t):
			continue
		var mid: Vector3 = (origin + t.global_position) * 0.5 + Vector3(0.0, 1.0, 0.0)
		var span_xz := Vector2(t.global_position.x - origin.x, t.global_position.z - origin.z)
		var span_len: float = maxf(0.4, span_xz.length())
		var span_dir: Vector2 = span_xz / span_len if span_len > 0.001 else Vector2(0.0, -1.0)
		_spawn_box_vfx(mid, Vector3(0.22, 0.22, span_len), _GOLD_COLOR, 0.22, span_dir)
		_apply_hit(t, chain_dmg, Arsenal.STYLE_EMBER, now, plasma_opts)
		element_impact.emit(Arsenal.STYLE_EMBER, t.global_position, 1.5)


func apply_realm_ember_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg <= 0.0:
		return 0
	var r_sq: float = radius * radius
	var hit_count: int = 0
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		if dx * dx + dz * dz <= r_sq:
			if _apply_hit(t, tick_dmg, Arsenal.STYLE_EMBER, now, dot_opts):
				hit_count += 1
	return hit_count


func apply_realm_storm_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg <= 0.0:
		return 0
	var r_sq: float = radius * radius
	var inside: Array[Node3D] = []
	var nearest: Node3D = null
	var nearest_d_sq: float = r_sq
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		var d_sq: float = dx * dx + dz * dz
		if d_sq <= r_sq:
			inside.append(t)
			if d_sq <= nearest_d_sq:
				nearest_d_sq = d_sq
				nearest = t
	if nearest == null:
		return 0
	var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
	var hit_count: int = 0
	var primary_pos: Vector3 = nearest.global_position
	var primary_key: int = status_key_for(nearest)
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	_spawn_lightning_bolt_vfx(primary_pos, scol)
	if _apply_hit(nearest, tick_dmg, Arsenal.STYLE_STORM, now, dot_opts):
		hit_count += 1
	var primary_xz := Vector2(primary_pos.x, primary_pos.z)
	var built: Dictionary = _build_chain_candidates(inside, primary_xz, primary_key)
	var cands: Array[Dictionary] = built["cands"] as Array[Dictionary]
	var by_id: Dictionary = built["by_id"] as Dictionary
	var jumps: Array[int] = Reactions.chain_targets(
		primary_xz,
		cands,
		-1,
		Tuning.REALM_STORM_CHAIN,
		Tuning.REALM_STORM_CHAIN_RADIUS,
	)
	for jid: int in jumps:
		var jt: Node3D = by_id.get(jid, null) as Node3D
		if not _is_live_target(jt):
			continue
		_spawn_lightning_bolt_vfx(jt.global_position, scol)
		if _apply_hit(jt, tick_dmg, Arsenal.STYLE_STORM, now, dot_opts):
			hit_count += 1
	return hit_count


func apply_realm_frost_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg < 0.0:
		return 0
	var r_sq: float = radius * radius
	var hit_count: int = 0
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	for t: Node3D in _get_combat_targets():
		if not _is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		if dx * dx + dz * dz <= r_sq:
			if _apply_hit(t, tick_dmg, Arsenal.STYLE_FROST, now, dot_opts):
				hit_count += 1
	var gy: float = YugureField.height_at(center_xz.x, center_xz.y)
	element_impact.emit(Arsenal.STYLE_FROST, Vector3(center_xz.x, gy, center_xz.y), radius)
	return hit_count


func apply_environment_hit(target: Node3D, dmg: float, element: StringName, now: float) -> bool:
	if _player == null or not _is_live_target(target) or not is_finite(dmg) or dmg <= 0.0:
		return false
	return _apply_hit(target, dmg, element, now, {"dot": true, "attacker_hitstop": false, "allow_reaction": false, "env": true})


func _tick_resonance_cue(now: float) -> void:
	if _last_swing_duration <= 0.0:
		_set_glint_visible(false)
		return
	var since: float = now - _last_swing_start
	if CombatStats.is_resonance(since, _last_swing_duration, resonance_window_mult):
		if not _resonance_cue_fired:
			_resonance_cue_fired = true
			_set_glint_visible(true)
			resonance_window_opened.emit()
	else:
		_set_glint_visible(false)


func _set_glint_visible(vis: bool) -> void:
	if is_instance_valid(_glint_mesh):
		_glint_mesh.visible = vis


func _snap_soft_target(targets: Array[Node3D], snap_range: float) -> void:
	var dicts: Array[Dictionary] = []
	var by_id: Dictionary = {}
	for t: Node3D in targets:
		if not _is_live_target(t):
			continue
		var id: int = t.get_instance_id()
		by_id[id] = t
		dicts.append({"id": id, "pos": Vector2(t.global_position.x, t.global_position.z)})
	var origin := Vector2(_player.global_position.x, _player.global_position.z)
	var picked: int = Targeting.soft_target(origin, _player.facing, dicts, snap_range)
	if picked != -1 and by_id.has(picked):
		var target_node: Node3D = by_id[picked] as Node3D
		if _is_live_target(target_node):
			var to_t := Vector2(target_node.global_position.x - origin.x, target_node.global_position.z - origin.y)
			if to_t.length_squared() > 0.001:
				_player.facing = to_t.normalized()


func _cancel_charge() -> void:
	_charging_orb = false
	_charge_time = 0.0
	if _charge_mesh != null:
		_charge_mesh.visible = false


func _stop_guard() -> void:
	_guarding = false
	if _guard_mesh != null:
		_guard_mesh.visible = false


func _build_persistent_vfx() -> void:
	_charge_mesh = MeshInstance3D.new()
	var charge_sphere := SphereMesh.new()
	charge_sphere.radius = 0.5
	charge_sphere.height = 1.0
	_charge_mesh.mesh = charge_sphere
	_charge_mesh.material_override = _make_vfx_material(_EMBER_COLOR)
	_charge_mesh.visible = false
	add_child(_charge_mesh)

	_guard_mesh = MeshInstance3D.new()
	var guard_cyl := CylinderMesh.new()
	guard_cyl.top_radius = 1.05
	guard_cyl.bottom_radius = 1.05
	guard_cyl.height = 1.6
	_guard_mesh.mesh = guard_cyl
	_guard_mesh.position = Vector3(0.0, 0.95, 0.0)
	_guard_mesh.material_override = _make_vfx_material(Color(0.58, 0.78, 1.0, 0.32))
	_guard_mesh.visible = false
	add_child(_guard_mesh)

	_glint_mesh = MeshInstance3D.new()
	var glint_box := BoxMesh.new()
	glint_box.size = Vector3(0.24, 0.24, 0.24)
	_glint_mesh.mesh = glint_box
	_glint_mesh.rotation = Vector3(PI * 0.25, PI * 0.25, 0.0)
	var glint_mat: StandardMaterial3D = _make_vfx_material(_GOLD_COLOR)
	glint_mat.emission_energy_multiplier = 3.4
	_glint_mesh.material_override = glint_mat
	_glint_mesh.visible = false
	var blade: Node3D = _player.get_node_or_null("Visual/Tsukikage") as Node3D if _player != null else null
	if blade != null:
		_glint_mesh.position = Vector3(0.0, 0.0, -0.42)
		blade.add_child(_glint_mesh)
	else:
		_glint_mesh.position = Vector3(0.0, 1.15, -0.5)
		add_child(_glint_mesh)


func _make_vfx_material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _create_vfx_mesh(mesh: Mesh, scl: Vector3, col: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.scale = scl
	inst.material_override = _make_vfx_material(col)
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(inst)
	return inst


func _spawn_box_vfx(pos: Vector3, size: Vector3, col: Color, duration: float, dir: Vector2) -> void:
	var box := BoxMesh.new()
	box.size = size
	var inst: MeshInstance3D = _create_vfx_mesh(box, Vector3.ONE, col)
	inst.global_position = pos
	inst.rotation.y = atan2(-dir.x, -dir.y)
	_vfx.append({"node": inst, "remaining": duration})


func _spawn_particle_burst(pos: Vector3, col: Color, amount: int, speed: float, life: float) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.11, 0.11, 0.11)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(1, amount)
	p.lifetime = maxf(0.08, life)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 180.0
	proc.initial_velocity_min = speed * 0.45
	proc.initial_velocity_max = speed
	proc.gravity = Vector3(0.0, -5.2, 0.0)
	proc.scale_min = 0.65
	proc.scale_max = 1.25
	p.process_material = proc
	p.draw_pass_1 = _spark_mesh
	var mat_key: String = col.to_html(false)
	var draw_mat: StandardMaterial3D = _spark_mats.get(mat_key, null) as StandardMaterial3D
	if draw_mat == null:
		draw_mat = _make_vfx_material(Color(col.r, col.g, col.b, 0.95))
		draw_mat.emission_energy_multiplier = 2.6
		_spark_mats[mat_key] = draw_mat
	p.material_override = draw_mat
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(p)
	p.global_position = pos
	p.emitting = true
	_vfx.append({"node": p, "remaining": p.lifetime + 0.08})


func _tick_vfx(delta: float) -> void:
	for i: int in range(_vfx.size() - 1, -1, -1):
		var entry: Dictionary = _vfx[i]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			var n: Node = entry["node"] as Node
			if is_instance_valid(n):
				n.queue_free()
			_vfx.remove_at(i)


func _damage_mult() -> float:
	if not damage_mult_fn.is_valid():
		return 1.0
	var m: float = float(damage_mult_fn.call())
	return clampf(m, 0.25, 4.0) if is_finite(m) else 1.0


func _is_last_light() -> bool:
	if not last_light_fn.is_valid():
		return false
	return bool(last_light_fn.call())


func _is_live_target(t: Node3D) -> bool:
	return is_instance_valid(t) and not t.is_queued_for_deletion() and t.visible


func _get_combat_targets() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node in get_tree().get_nodes_in_group(&"combat_target"):
		if n is Node3D and _is_live_target(n as Node3D):
			out.append(n as Node3D)
	return out
