class_name MatronBoss
extends Node3D

signal woken()
signal empty_house_entered()

const _ATTACK_INTERVAL: float = 2.8
const _SWIPE_WINDUP: float = 0.55
const _SWIPE_RANGE: float = 5.5
const _SWIPE_ARC_DEG: float = 140.0
const _CRY_WINDUP: float = 0.7
const _CRY_SPREAD_DEG: float = 48.0
const _SUMMON_WINDUP: float = 0.6
const _DOOR_LUNGE_WINDUP: float = 0.65
const _DOOR_LUNGE_SPEED: float = 16.0
const _DOOR_LUNGE_STAGGER_DELAY: float = 0.28
const _DOOR_LUNGE_RADIUS: float = 1.35
const _DOOR_COUNT: int = 8
const _EMPTY_HOUSE_RADIUS: float = 16.0
const _COPY_FORM_WINDUP: float = 0.65
const _COPY_WAVE_LEN: float = 12.0
const _COPY_WAVE_HALF_W: float = 1.8
const _PULL_SPEED: float = 4.4
const _PULL_MIN_DIST: float = Tuning.MATRON_MASK_ARC_RADIUS + 0.5
const _PULL_MAX_DIST: float = 15.0
const _MAX_SUMMONED_HUSKS: int = 9

const _CYAN_TELEGRAPH := Color(0.55, 0.96, 1.0, 0.85)
const _EMBER_GLOW := Color(0.96, 0.48, 0.18, 1.0)
const _MOON_GLOW := Color(0.58, 0.82, 1.0, 1.0)
const _GOLD_FLASH := Color(1.0, 0.88, 0.45, 1.0)
const _EMPTY_HOUSE_CORE := Color(0.83, 0.74, 0.35, 1.0)
const _PULL_COLOR := Color(0.76, 0.58, 1.0, 0.45)

var brain: MatronBrain = MatronBrain.new()
var clash_paused: bool = false
var time_scale_fn: Callable = Callable()

var _player: PlayerController
var _forms: FormRunner
var _spawner: EnemySpawner
var _rng: SeededRng = SeededRng.new(1)

var _rig: Node3D
var _core_body: StaticBody3D
var _sleep_label: Label3D
var _ribs: Array[Node3D] = []
var _using_rib_models: bool = false
var _mask_parts: Array[MatronPart] = []
var _mask_mats: Array[StandardMaterial3D] = []
var _mask_cel_mats: Array[Array] = []
var _mask_flash: Array[float] = []
var _hearth_part: MatronPart
var _hearth_mat: StandardMaterial3D
var _hearth_cel_mats: Array[ShaderMaterial] = []
var _hearth_flash: float = 0.0
var _lantern_mats: Array[StandardMaterial3D] = []
var _door_lunge_mats: Array[ShaderMaterial] = []
var _telegraph_mesh: MeshInstance3D
var _telegraph_mat: StandardMaterial3D
var _pull_ring: MeshInstance3D
var _empty_house_rig: Node3D
var _vfx: Array[Dictionary] = []
var _door_lunges: Array[Dictionary] = []
var _pending_lunge_angles: Array[float] = []
var _pending_lunge_cd: float = 0.0
var _copy_aim_xz: Vector2 = Vector2.ZERO

var _attack_cd: float = 1.6
var _active_attack: StringName = &""
var _attack_timer: float = 0.0
var _stagger_left: float = 0.0
var _hitstop_left: float = 0.0
var _rib_open: float = 0.0


func _ready() -> void:
	_build_rig()
	_sync_visuals(true)


func _exit_tree() -> void:
	_clear_vfx()
	_clear_door_lunges()


func setup(player: PlayerController, forms: FormRunner, spawner: EnemySpawner, seed_value: int) -> void:
	_player = player
	_forms = forms
	_spawner = spawner
	reset_boss(seed_value)


func reset_boss(seed_value: int) -> void:
	_clear_vfx()
	_clear_door_lunges()
	_rng = SeededRng.new(seed_value ^ 0xB055)
	brain.reset()
	clash_paused = false
	_attack_cd = 1.6
	_active_attack = &""
	_attack_timer = 0.0
	_copy_aim_xz = Vector2.ZERO
	_stagger_left = 0.0
	_hitstop_left = 0.0
	_rib_open = 0.0
	_hearth_flash = 0.0
	if _hearth_mat != null:
		_hearth_mat.albedo_color = _EMBER_GLOW
		_hearth_mat.emission = _EMBER_GLOW
		_hearth_mat.emission_energy_multiplier = 2.0
	CelMaterials.clear_flash(_hearth_cel_mats)
	for i: int in range(_mask_flash.size()):
		_mask_flash[i] = 0.0
	if is_in_group(&"boss_root"):
		remove_from_group(&"boss_root")
	if _rig != null:
		_rig.rotation.y = 0.0
		_rig.scale = Vector3.ONE
		_rig.visible = true
	if _empty_house_rig != null:
		_empty_house_rig.visible = false
	if _core_body != null:
		_core_body.collision_layer = Tuning.LAYER_ENEMY
	_sync_visuals(true)


func is_awake() -> bool:
	return (
		brain.phase == MatronBrain.PHASE_MASKS
		or brain.phase == MatronBrain.PHASE_HEARTH
		or brain.phase == MatronBrain.PHASE_EMPTY_HOUSE
	)


func is_defeated() -> bool:
	return brain.phase == MatronBrain.PHASE_DEFEATED


func is_empty_house_visible() -> bool:
	return _empty_house_rig != null and _empty_house_rig.visible


func active_door_lunge_count() -> int:
	return _door_lunges.size()


func apply_clash_result(won: bool) -> void:
	brain.apply_clash_result(won)
	clash_paused = false
	_active_attack = &""
	_attack_timer = 0.0
	_hide_telegraphs()
	if won:
		_stagger_left = maxf(_stagger_left, Tuning.CLASH_WIN_STUN)
		_attack_cd = 1.6
	else:
		_attack_cd = 1.2


func wake() -> void:
	if brain.phase != MatronBrain.PHASE_ASLEEP:
		return
	brain.wake()
	add_to_group(&"boss_root")
	_attack_cd = 1.2
	_sync_visuals(false)
	woken.emit()


func get_mask_part(index: int) -> MatronPart:
	if index < 0 or index >= _mask_parts.size():
		return null
	return _mask_parts[index]


func get_hearth_part() -> MatronPart:
	return _hearth_part


func apply_hitstop(duration: float) -> void:
	if is_finite(duration) and duration > 0.0:
		_hitstop_left = maxf(_hitstop_left, duration)


func is_in_hitstop() -> bool:
	return _hitstop_left > 0.0


func handle_part_hit(part_kind: StringName, part_index: int, event: Dictionary) -> void:
	if is_defeated():
		return
	if brain.phase == MatronBrain.PHASE_ASLEEP:
		wake()

	var prev_phase: StringName = brain.phase
	var dmg: float = float(event.get("dmg", 0.0))
	var hs: float = float(event.get("hitstop", 0.0))
	var elem: StringName = event.get("element", Arsenal.STYLE_EMBER) as StringName
	var is_big: bool = bool(event.get("resonance", false)) or bool(event.get("eclipse", false))
	var flash_col: Color = _GOLD_FLASH if is_big else (_EMBER_GLOW if elem == Arsenal.STYLE_EMBER else _CYAN_TELEGRAPH)
	var hit_applied: bool = false

	if part_kind == &"mask":
		if brain.hit_mask(part_index, dmg):
			hit_applied = true
			_mask_flash[part_index] = 0.18
			_mask_mats[part_index].albedo_color = flash_col
			_mask_mats[part_index].emission = flash_col
			_mask_mats[part_index].emission_energy_multiplier = 2.0
			_set_mask_cel_flash(part_index, flash_col, 0.85, 2.2)
			if brain.masks[part_index] <= 0.0:
				_set_mask_active(part_index, false)
	elif part_kind == &"hearth":
		if brain.phase == MatronBrain.PHASE_HEARTH:
			if brain.hit_hearth(dmg):
				hit_applied = true
				_hearth_flash = 0.18
				_hearth_mat.emission = flash_col
				_hearth_mat.emission_energy_multiplier = 3.2
				CelMaterials.set_flash(_hearth_cel_mats, flash_col, 0.85, 2.8)
				if elem == Arsenal.STYLE_EMBER and not bool(event.get("dot", false)) and brain.light_lantern():
					_sync_lantern_mats()
		elif brain.phase == MatronBrain.PHASE_EMPTY_HOUSE:
			if brain.hit_empty_house(dmg):
				hit_applied = true
				_hearth_flash = 0.18
				_hearth_mat.emission = flash_col
				_hearth_mat.emission_energy_multiplier = 3.4
				CelMaterials.set_flash(_hearth_cel_mats, flash_col, 0.85, 3.0)

	if hit_applied and hs > 0.0:
		apply_hitstop(hs)

	if brain.phase != prev_phase:
		_on_phase_transition(brain.phase)


func _physics_process(delta: float) -> void:
	step_boss(delta)


func step_boss(delta: float) -> void:
	if _hitstop_left > 0.0:
		_hitstop_left = maxf(0.0, _hitstop_left - CombatFeel.unscaled_dt(delta))
		return
	var t_scale: float = _get_time_scale()
	var eff_dt: float = delta * t_scale
	_tick_vfx(eff_dt)
	_tick_flashes(eff_dt)

	var is_open: bool = brain.phase == MatronBrain.PHASE_HEARTH or brain.phase == MatronBrain.PHASE_EMPTY_HOUSE
	var target_open: float = 1.0 if is_open else 0.0
	_rib_open = lerpf(_rib_open, target_open, 1.0 - exp(-5.0 * eff_dt))
	_apply_rib_open()

	if not is_awake() or clash_paused:
		return

	_tick_door_lunges(eff_dt)

	var prev_phase: StringName = brain.phase
	brain.tick(eff_dt)
	if brain.phase != prev_phase:
		_on_phase_transition(brain.phase)
		return

	if not is_instance_valid(_player):
		return

	if _stagger_left > 0.0:
		_stagger_left = maxf(0.0, _stagger_left - eff_dt)
		_hide_telegraphs()
		return

	var to_player := Vector2(
		_player.global_position.x - global_position.x,
		_player.global_position.z - global_position.z,
	)
	var dist: float = to_player.length()

	if _active_attack == &"":
		# Note for MS-31 Blender swap: Matron rig uses +Z forward (faces player spawn at rotation.y = 0).
		if dist > 0.1 and _rig != null:
			var desired_yaw: float = atan2(to_player.x, to_player.y)
			_rig.rotation.y = lerp_angle(_rig.rotation.y, desired_yaw, 1.0 - exp(-2.2 * eff_dt))
		_attack_cd -= eff_dt
		if _attack_cd <= 0.0:
			var can_summon: bool = _spawner == null or _spawner.summoned_husk_count() < _MAX_SUMMONED_HUSKS
			_begin_attack(brain.next_attack(Callable(_rng, &"next_float"), can_summon))
		return

	_attack_timer += eff_dt
	match _active_attack:
		MatronBrain.ATK_SWIPE:
			_update_telegraph(_attack_timer / _SWIPE_WINDUP, _EMBER_GLOW)
			if _attack_timer >= _SWIPE_WINDUP:
				execute_attack(MatronBrain.ATK_SWIPE)
				_finish_attack()
		MatronBrain.ATK_CRY:
			_update_telegraph(_attack_timer / _CRY_WINDUP, _CYAN_TELEGRAPH)
			if _attack_timer >= _CRY_WINDUP:
				execute_attack(MatronBrain.ATK_CRY)
				_finish_attack()
		MatronBrain.ATK_SUMMON:
			_update_telegraph(_attack_timer / _SUMMON_WINDUP, Color(0.88, 0.28, 0.30, 0.85))
			if _attack_timer >= _SUMMON_WINDUP:
				execute_attack(MatronBrain.ATK_SUMMON)
				_finish_attack()
		MatronBrain.ATK_PULL:
			if _pull_ring != null:
				_pull_ring.visible = true
				var pulse: float = 1.0 - fmod(_attack_timer * 1.4, 1.0)
				var s: float = lerpf(_PULL_MIN_DIST, _PULL_MAX_DIST, pulse)
				_pull_ring.scale = Vector3(s, 1.0, s)
			if dist > _PULL_MIN_DIST and dist < _PULL_MAX_DIST and not _player.is_dashing() and not _player.invulnerable(_player.sim_time):
				var pull_dir: Vector2 = -to_player / dist
				_player.external_pull += pull_dir * (_PULL_SPEED * t_scale)
			if _attack_timer >= Tuning.MATRON_PULL_TIME:
				_finish_attack()
		MatronBrain.ATK_DOOR_LUNGE:
			_update_telegraph(_attack_timer / _DOOR_LUNGE_WINDUP, _EMPTY_HOUSE_CORE)
			if _attack_timer >= _DOOR_LUNGE_WINDUP:
				execute_attack(MatronBrain.ATK_DOOR_LUNGE)
				_finish_attack()
		MatronBrain.ATK_COPY_FORM:
			var copy_col: Color = _EMBER_GLOW if brain.copied_style == Arsenal.STYLE_EMBER else _MOON_GLOW
			_update_telegraph(_attack_timer / _COPY_FORM_WINDUP, copy_col)
			if _attack_timer >= _COPY_FORM_WINDUP:
				execute_attack(MatronBrain.ATK_COPY_FORM)
				_finish_attack()


func execute_attack(kind: StringName) -> void:
	if not is_instance_valid(_player):
		return
	var origin_xz := Vector2(global_position.x, global_position.z)
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var facing_xz := Vector2(sin(_rig.rotation.y), cos(_rig.rotation.y)).normalized()

	match kind:
		MatronBrain.ATK_SWIPE:
			# Size the cleave VFX to cover the actual 5.5 m / 140 deg melee hitbox.
			var arc_pos: Vector3 = global_position + Vector3(facing_xz.x * 3.55, 1.35, facing_xz.y * 3.55)
			_spawn_box_vfx(arc_pos, Vector3(9.0, 0.25, 3.9), _EMBER_GLOW, 0.24, facing_xz)
			if Targeting.in_arc(origin_xz, facing_xz, player_xz, _SWIPE_RANGE, _SWIPE_ARC_DEG):
				_resolve_boss_melee(Tuning.MATRON_SWIPE_DMG)
		MatronBrain.ATK_CRY:
			if _spawner == null:
				return
			var shot_origin: Vector3 = global_position + Vector3(0.0, 2.0, 0.0)
			var to_target: Vector3 = (_player.global_position + Vector3(0.0, 1.0, 0.0)) - shot_origin
			if to_target.length_squared() < 1e-4:
				to_target = Vector3(0.0, 0.0, 1.0)
			var base_dir: Vector3 = to_target.normalized()
			var count: int = Tuning.MATRON_CRY_SHOTS
			var spread_rad: float = deg_to_rad(_CRY_SPREAD_DEG)
			var reflect_target: Node3D = _pick_reflect_target()
			for i: int in range(count):
				var frac: float = (float(i) / float(maxi(1, count - 1))) - 0.5
				var rot := Basis(Vector3.UP, frac * spread_rad)
				_spawner.spawn_wailer_projectile(reflect_target, shot_origin, rot * base_dir)
		MatronBrain.ATK_SUMMON:
			if _spawner == null:
				return
			var room: int = maxi(0, _MAX_SUMMONED_HUSKS - _spawner.summoned_husk_count())
			var spawn_n: int = mini(Tuning.MATRON_SUMMON_HUSKS, room)
			for i: int in range(spawn_n):
				var ang: float = _rig.rotation.y + (float(i) - 1.0) * 0.9
				var pos := Vector2(global_position.x + sin(ang) * 4.8, global_position.z + cos(ang) * 4.8)
				_spawner.spawn_husk_at(pos, true, true)
		MatronBrain.ATK_DOOR_LUNGE:
			var rel_p: Vector2 = player_xz - origin_xz
			var p_ang: float = atan2(rel_p.y, rel_p.x) if rel_p.length_squared() > 0.01 else 0.0
			var candidates: Array[Dictionary] = []
			for d_i: int in range(_DOOR_COUNT):
				var d_ang: float = float(d_i) * TAU / float(_DOOR_COUNT)
				candidates.append({"ang": d_ang, "diff": absf(angle_difference(p_ang, d_ang))})
			candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["diff"]) < float(b["diff"])
			)
			_pending_lunge_angles.clear()
			var count: int = mini(Tuning.MATRON_DOOR_LUNGE_COUNT, candidates.size())
			for k: int in range(count):
				_pending_lunge_angles.append(float(candidates[k]["ang"]))
			if not _pending_lunge_angles.is_empty():
				_spawn_door_lunge(_pending_lunge_angles.pop_front() as float)
				_pending_lunge_cd = _DOOR_LUNGE_STAGGER_DELAY
		MatronBrain.ATK_COPY_FORM:
			var aim_xz: Vector2 = _copy_aim_xz if _copy_aim_xz.length_squared() > 0.01 else (player_xz - origin_xz)
			var dir_xz: Vector2 = aim_xz.normalized() if aim_xz.length_squared() > 0.01 else facing_xz
			if brain.copied_style == Arsenal.STYLE_EMBER:
				if brain.copied_form == 3:
					var mid: Vector3 = global_position + Vector3(dir_xz.x * 5.5, 0.85, dir_xz.y * 5.5)
					_spawn_box_vfx(mid, Vector3(2.8, 0.35, 11.0), _EMBER_GLOW, 0.32, dir_xz)
					_hit_player_in_strip(origin_xz, dir_xz, 11.0, 1.55, Tuning.MATRON_COPY_DMG)
				elif brain.copied_form == 2 and _spawner != null:
					var o_pos: Vector3 = global_position + Vector3(0.0, 1.8, 0.0)
					var base_d: Vector3 = Vector3(dir_xz.x, 0.0, dir_xz.y).normalized()
					var refl_t: Node3D = _pick_reflect_target()
					for s_i: int in range(-1, 2):
						var r_b := Basis(Vector3.UP, float(s_i) * deg_to_rad(18.0))
						_spawner.spawn_wailer_projectile(refl_t, o_pos, r_b * base_d)
				else:
					var arc_p: Vector3 = global_position + Vector3(dir_xz.x * 3.2, 1.25, dir_xz.y * 3.2)
					_spawn_box_vfx(arc_p, Vector3(6.8, 0.3, 3.4), _EMBER_GLOW, 0.24, dir_xz)
					if Targeting.in_arc(origin_xz, dir_xz, player_xz, 5.5, 120.0):
						_resolve_boss_melee(Tuning.MATRON_COPY_DMG)
			else:
				if brain.copied_form == 2 and _spawner != null:
					var m_origin: Vector3 = global_position + Vector3(0.0, 1.6, 0.0)
					_spawn_box_vfx(global_position + Vector3(0.0, 1.4, 0.0), Vector3(3.2, 0.3, 3.2), _MOON_GLOW, 0.22, dir_xz)
					_spawner.spawn_wailer_projectile(_pick_reflect_target(), m_origin, Vector3(dir_xz.x, 0.0, dir_xz.y))
				else:
					var w_mid: Vector3 = global_position + Vector3(dir_xz.x * (_COPY_WAVE_LEN * 0.5), 1.05, dir_xz.y * (_COPY_WAVE_LEN * 0.5))
					_spawn_box_vfx(w_mid, Vector3(_COPY_WAVE_HALF_W * 1.9, 0.22, _COPY_WAVE_LEN), _MOON_GLOW, 0.28, dir_xz)
					var hit_main: bool = _hit_player_in_strip(origin_xz, dir_xz, _COPY_WAVE_LEN, _COPY_WAVE_HALF_W, Tuning.MATRON_COPY_DMG)
					if brain.copied_form == 3:
						var side_dir := Vector2(-dir_xz.y, dir_xz.x)
						var s_mid: Vector3 = global_position + Vector3(0.0, 1.05, 0.0)
						_spawn_box_vfx(s_mid, Vector3(1.8, 0.22, 12.0), _CYAN_TELEGRAPH, 0.24, side_dir)
						if not hit_main:
							_hit_player_in_strip(origin_xz - side_dir * 6.0, side_dir, 12.0, 1.1, Tuning.MATRON_COPY_DMG)


func _begin_attack(kind: StringName) -> void:
	_active_attack = kind
	_attack_timer = 0.0
	_copy_aim_xz = Vector2.ZERO
	if kind == MatronBrain.ATK_COPY_FORM and is_instance_valid(_player):
		var to_p := Vector2(_player.global_position.x - global_position.x, _player.global_position.z - global_position.z)
		if to_p.length_squared() > 0.01:
			_copy_aim_xz = to_p.normalized()
	_hide_telegraphs()


func _finish_attack() -> void:
	_active_attack = &""
	_attack_timer = 0.0
	_copy_aim_xz = Vector2.ZERO
	_attack_cd = _ATTACK_INTERVAL
	_hide_telegraphs()


func get_live_reflect_target() -> Node3D:
	return _pick_reflect_target()


func _pick_reflect_target() -> Node3D:
	if is_defeated():
		return null
	if brain.phase == MatronBrain.PHASE_EMPTY_HOUSE:
		return _hearth_part if is_instance_valid(_hearth_part) else null
	for i: int in range(Tuning.MATRON_MASKS):
		if MatronBrain.mask_type(i) == MatronBrain.ATK_CRY and brain.masks[i] > 0.0:
			return _mask_parts[i]
	if brain.phase == MatronBrain.PHASE_HEARTH and is_instance_valid(_hearth_part):
		return _hearth_part
	for i: int in range(Tuning.MATRON_MASKS):
		if brain.masks[i] > 0.0:
			return _mask_parts[i]
	return null


func _on_phase_transition(next_phase: StringName) -> void:
	if next_phase == MatronBrain.PHASE_EMPTY_HOUSE:
		_active_attack = &""
		_attack_timer = 0.0
		_attack_cd = 1.6
		_clear_door_lunges()
		if _hearth_mat != null:
			_hearth_mat.albedo_color = _EMPTY_HOUSE_CORE
			_hearth_mat.emission = _EMPTY_HOUSE_CORE
			_hearth_mat.emission_energy_multiplier = 2.4
		CelMaterials.set_flash(_hearth_cel_mats, _EMPTY_HOUSE_CORE, 0.35, 1.8)
		_sync_visuals(false)
		empty_house_entered.emit()
		return
	if next_phase == MatronBrain.PHASE_DEFEATED:
		_active_attack = &""
		clash_paused = false
		_clear_door_lunges()
		if is_in_group(&"boss_root"):
			remove_from_group(&"boss_root")
		if _core_body != null:
			_core_body.collision_layer = 0
		if _rig != null:
			_rig.visible = false
	_sync_visuals(false)


func _sync_visuals(force_ribs: bool) -> void:
	if _sleep_label != null:
		_sleep_label.visible = (brain.phase == MatronBrain.PHASE_ASLEEP)
	var in_empty_house: bool = (brain.phase == MatronBrain.PHASE_EMPTY_HOUSE)
	if _empty_house_rig != null:
		_empty_house_rig.visible = in_empty_house
	for i: int in range(_mask_parts.size()):
		var alive: bool = brain.masks[i] > 0.0 and brain.phase != MatronBrain.PHASE_DEFEATED and not in_empty_house
		_set_mask_active(i, alive)
	_set_hearth_active(brain.phase == MatronBrain.PHASE_HEARTH or in_empty_house)
	_sync_lantern_mats()
	_hide_telegraphs()
	if force_ribs:
		_rib_open = 1.0 if (brain.phase == MatronBrain.PHASE_HEARTH or in_empty_house) else 0.0
		_apply_rib_open()


func _set_mask_active(index: int, active: bool) -> void:
	var part: MatronPart = _mask_parts[index]
	part.visible = active
	part.collision_layer = Tuning.LAYER_ENEMY if active else 0
	if active and not part.is_in_group(&"combat_target"):
		part.add_to_group(&"combat_target")
	elif not active and part.is_in_group(&"combat_target"):
		part.remove_from_group(&"combat_target")
	if active:
		_reset_mask_color(index)


func _set_hearth_active(active: bool) -> void:
	if _hearth_part == null:
		return
	_hearth_part.visible = active
	_hearth_part.collision_layer = Tuning.LAYER_ENEMY if active else 0
	if active and not _hearth_part.is_in_group(&"combat_target"):
		_hearth_part.add_to_group(&"combat_target")
	elif not active and _hearth_part.is_in_group(&"combat_target"):
		_hearth_part.remove_from_group(&"combat_target")


func _apply_rib_open() -> void:
	# Start GLB curved ribs slightly parted so opposing tips meet cleanly without overlapping.
	var angle: float = lerpf(0.36, 1.15, _rib_open) if _using_rib_models else _rib_open * 1.15
	for i: int in range(_ribs.size()):
		var side: float = -1.0 if i < 3 else 1.0
		var rib: Node3D = _ribs[i]
		rib.rotation.y = side * angle


func _sync_lantern_mats() -> void:
	for i: int in range(_lantern_mats.size()):
		var lit: bool = i < brain.lit_lanterns
		var mat: StandardMaterial3D = _lantern_mats[i]
		mat.albedo_color = _EMBER_GLOW if lit else Color(0.18, 0.19, 0.24, 1.0)
		mat.emission_enabled = lit
		if lit:
			mat.emission = _EMBER_GLOW
			mat.emission_energy_multiplier = 2.6


func _reset_mask_color(index: int) -> void:
	var kind: StringName = MatronBrain.mask_type(index)
	var mat: StandardMaterial3D = _mask_mats[index]
	mat.albedo_color = Color(0.92, 0.90, 0.86, 1.0)
	mat.emission_enabled = true
	if kind == MatronBrain.ATK_CRY:
		mat.emission = Color(0.42, 0.78, 0.95, 1.0)
	elif kind == MatronBrain.ATK_PULL:
		mat.emission = Color(0.85, 0.66, 0.34, 1.0)
	else:
		mat.emission = Color(0.82, 0.28, 0.30, 1.0)
	mat.emission_energy_multiplier = 0.45
	_set_mask_cel_flash(index, Color.BLACK, 0.0, 0.0)


func _set_mask_cel_flash(index: int, col: Color, amount: float, energy: float) -> void:
	if index < 0 or index >= _mask_cel_mats.size():
		return
	var mats: Array[ShaderMaterial] = _mask_cel_mats[index] as Array[ShaderMaterial]
	if amount <= 0.0:
		CelMaterials.clear_flash(mats)
	else:
		CelMaterials.set_flash(mats, col, amount, energy)


func _tick_flashes(delta: float) -> void:
	for i: int in range(_mask_flash.size()):
		if _mask_flash[i] > 0.0:
			_mask_flash[i] = maxf(0.0, _mask_flash[i] - delta)
			if _mask_flash[i] <= 0.0:
				_reset_mask_color(i)
	if _hearth_flash > 0.0:
		_hearth_flash = maxf(0.0, _hearth_flash - delta)
		if _hearth_flash <= 0.0 and _hearth_mat != null:
			var base_col: Color = _EMPTY_HOUSE_CORE if brain.phase == MatronBrain.PHASE_EMPTY_HOUSE else _EMBER_GLOW
			_hearth_mat.emission = base_col
			_hearth_mat.emission_energy_multiplier = 2.4 if brain.phase == MatronBrain.PHASE_EMPTY_HOUSE else 2.0
			if brain.phase == MatronBrain.PHASE_EMPTY_HOUSE:
				CelMaterials.set_flash(_hearth_cel_mats, _EMPTY_HOUSE_CORE, 0.35, 1.8)
			else:
				CelMaterials.clear_flash(_hearth_cel_mats)


func _update_telegraph(frac: float, col: Color) -> void:
	if _telegraph_mesh == null or _telegraph_mat == null:
		return
	_telegraph_mesh.visible = true
	_telegraph_mat.albedo_color = col
	_telegraph_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_telegraph_mesh.scale = Vector3.ONE * lerpf(0.5, 2.2, clampf(frac, 0.0, 1.0))


func _hide_telegraphs() -> void:
	if _telegraph_mesh != null:
		_telegraph_mesh.visible = false
	if _pull_ring != null:
		_pull_ring.visible = false


func _spawn_box_vfx(pos: Vector3, size: Vector3, col: Color, duration: float, dir: Vector2) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var inst := MeshInstance3D.new()
	inst.mesh = box
	inst.material_override = mat
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(inst)
	inst.global_position = pos
	inst.rotation.y = atan2(dir.x, dir.y)
	_vfx.append({"node": inst, "remaining": duration})


func _tick_vfx(delta: float) -> void:
	for i: int in range(_vfx.size() - 1, -1, -1):
		var entry: Dictionary = _vfx[i]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			var n: Node = entry["node"] as Node
			if is_instance_valid(n):
				n.queue_free()
			_vfx.remove_at(i)


func _clear_vfx() -> void:
	for entry: Dictionary in _vfx:
		var n: Node = entry.get("node", null) as Node
		if is_instance_valid(n):
			n.queue_free()
	_vfx.clear()


func _get_time_scale() -> float:
	if not time_scale_fn.is_valid():
		return 1.0
	var s: float = float(time_scale_fn.call(Vector2(global_position.x, global_position.z)))
	if not is_finite(s):
		return 1.0
	return clampf(s, 0.05, 4.0)


func _resolve_boss_melee(dmg: float) -> void:
	if not is_instance_valid(_player):
		return
	if _forms != null:
		var res: Dictionary = _forms.resolve_incoming_attack(dmg, false, self, _player.sim_time)
		if res.get("outcome", &"") == &"parry":
			_stagger_left = maxf(_stagger_left, float(res.get("stagger", Tuning.MOON_GUARD_STAGGER_TIME)))
		else:
			var taken: float = float(res.get("damage_taken", 0.0))
			if taken > 0.0:
				_player.stats.damage(taken)
	else:
		_player.stats.damage(dmg)


func _hit_player_in_strip(origin_xz: Vector2, dir_xz: Vector2, length: float, half_w: float, dmg: float) -> bool:
	if not is_instance_valid(_player):
		return false
	var rel := Vector2(_player.global_position.x - origin_xz.x, _player.global_position.z - origin_xz.y)
	var along: float = rel.dot(dir_xz)
	if along < 0.0 or along > length:
		return false
	var perp: float = absf(rel.x * (-dir_xz.y) + rel.y * dir_xz.x)
	if perp <= half_w:
		_resolve_boss_melee(dmg)
		return true
	return false


func _spawn_door_lunge(door_angle: float) -> void:
	if not is_instance_valid(_player) or get_tree() == null:
		return
	var start_xz := Vector2(
		global_position.x + cos(door_angle) * (_EMPTY_HOUSE_RADIUS - 0.8),
		global_position.z + sin(door_angle) * (_EMPTY_HOUSE_RADIUS - 0.8),
	)
	var target_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var delta_xz: Vector2 = target_xz - start_xz
	var dir_xz: Vector2 = delta_xz.normalized() if delta_xz.length_squared() > 0.01 else (-Vector2(cos(door_angle), sin(door_angle)))
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var inst: Node3D = CelMaterials.load_model(CelMaterials.MODEL_MATRON_MASK_WEEPING)
	var is_model: bool = inst != null
	if is_model:
		inst.name = "DoorLungeMask"
		inst.scale = Vector3.ONE * 1.3
		parent_node.add_child(inst)
		_apply_door_lunge_mats(inst)
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.95, 1.15, 0.36)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.90, 0.87, 0.78, 0.95)
		mat.emission_enabled = true
		mat.emission = _CYAN_TELEGRAPH
		mat.emission_energy_multiplier = 2.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var fallback := MeshInstance3D.new()
		fallback.mesh = box
		fallback.material_override = mat
		inst = fallback
		parent_node.add_child(inst)
	inst.global_position = Vector3(start_xz.x, global_position.y + 1.25, start_xz.y)
	# Exported mask model faces -Z; fallback BoxMesh aligns +Z with travel direction.
	inst.rotation.y = atan2(-dir_xz.x, -dir_xz.y) if is_model else atan2(dir_xz.x, dir_xz.y)
	_door_lunges.append({
		"node": inst,
		"pos": start_xz,
		"dir": dir_xz,
		"remaining": 1.65,
		"hit": false,
	})


func _apply_door_lunge_mats(root: Node3D) -> void:
	if _door_lunge_mats.is_empty():
		_door_lunge_mats = CelMaterials.apply_to_tree(root, 0.020, true, false)
		CelMaterials.set_flash(_door_lunge_mats, _CYAN_TELEGRAPH, 0.48, 2.0)
		return
	var mi: MeshInstance3D = root.find_child("*", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null and mi.mesh.get_surface_count() == _door_lunge_mats.size():
		for s: int in range(_door_lunge_mats.size()):
			mi.set_surface_override_material(s, _door_lunge_mats[s])
		return
	var fresh: Array[ShaderMaterial] = CelMaterials.apply_to_tree(root, 0.020, true, false)
	CelMaterials.set_flash(fresh, _CYAN_TELEGRAPH, 0.48, 2.0)


func _tick_door_lunges(dt: float) -> void:
	if not _pending_lunge_angles.is_empty():
		_pending_lunge_cd -= dt
		if _pending_lunge_cd <= 0.0:
			_spawn_door_lunge(_pending_lunge_angles.pop_front() as float)
			_pending_lunge_cd = _DOOR_LUNGE_STAGGER_DELAY
	if _door_lunges.is_empty():
		return
	var p_xz := Vector2(_player.global_position.x, _player.global_position.z) if is_instance_valid(_player) else Vector2.ZERO
	var r_sq: float = _DOOR_LUNGE_RADIUS * _DOOR_LUNGE_RADIUS
	for i: int in range(_door_lunges.size() - 1, -1, -1):
		var lunge: Dictionary = _door_lunges[i]
		var pos: Vector2 = (lunge["pos"] as Vector2) + (lunge["dir"] as Vector2) * (_DOOR_LUNGE_SPEED * dt)
		lunge["pos"] = pos
		lunge["remaining"] = float(lunge["remaining"]) - dt
		var n: Node3D = lunge["node"] as Node3D
		if is_instance_valid(n):
			n.global_position = Vector3(pos.x, global_position.y + 1.25, pos.y)
		var done: bool = float(lunge["remaining"]) <= 0.0
		if not done and not bool(lunge["hit"]) and is_instance_valid(_player):
			if pos.distance_squared_to(p_xz) <= r_sq:
				lunge["hit"] = true
				_resolve_boss_melee(Tuning.MATRON_DOOR_LUNGE_DMG)
				done = true
		if done:
			if is_instance_valid(n):
				n.queue_free()
			_door_lunges.remove_at(i)


func _clear_door_lunges() -> void:
	_pending_lunge_angles.clear()
	_pending_lunge_cd = 0.0
	for lunge: Dictionary in _door_lunges:
		var n: Node = lunge.get("node", null) as Node
		if is_instance_valid(n):
			n.queue_free()
	_door_lunges.clear()


func _build_rig() -> void:
	_core_body = StaticBody3D.new()
	_core_body.name = "CoreBody"
	_core_body.collision_layer = Tuning.LAYER_ENEMY
	_core_body.collision_mask = 0
	var core_col := CollisionShape3D.new()
	var core_cyl := CylinderShape3D.new()
	core_cyl.radius = 1.4
	core_cyl.height = 6.2
	core_col.shape = core_cyl
	core_col.position = Vector3(0.0, 3.1, 0.0)
	_core_body.add_child(core_col)
	add_child(_core_body)

	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var timber_mat: Material = CelMaterials.make_cel(Color(0.16, 0.12, 0.11, 1.0), Color.BLACK, 0.0, 0.024, true)
	if timber_mat == null:
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.14, 0.11, 0.12, 1.0)
		tm.roughness = 0.92
		timber_mat = tm

	var roof_mat: Material = CelMaterials.make_cel(Color(0.19, 0.21, 0.29, 1.0), Color.BLACK, 0.0, 0.024, true)
	if roof_mat == null:
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.18, 0.20, 0.27, 1.0)
		rm.roughness = 0.85
		roof_mat = rm

	# Spine pillar & collapsed-house roof-tile shoulders (hidden when matron_body.glb loads)
	var body_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_MATRON_BODY)
	if body_model != null:
		body_model.name = "MatronBodyModel"
		# Exported .glb uses unified -Z forward; _rig faces +Z forward.
		body_model.rotation.y = PI
		_rig.add_child(body_model)
		CelMaterials.apply_to_tree(body_model, 0.024, true, true)
	else:
		var spine := MeshInstance3D.new()
		var spine_box := BoxMesh.new()
		spine_box.size = Vector3(2.2, 5.8, 1.2)
		spine.mesh = spine_box
		spine.position = Vector3(0.0, 2.9, -0.75)
		spine.material_override = timber_mat
		_rig.add_child(spine)

		for s: float in [-1.0, 1.0]:
			var roof := MeshInstance3D.new()
			var roof_box := BoxMesh.new()
			roof_box.size = Vector3(3.1, 0.5, 2.6)
			roof.mesh = roof_box
			roof.position = Vector3(s * 1.9, 5.6, -0.2)
			roof.rotation.z = -s * 0.38
			roof.material_override = roof_mat
			_rig.add_child(roof)

			var arm := MeshInstance3D.new()
			var arm_box := BoxMesh.new()
			arm_box.size = Vector3(0.5, 4.4, 0.5)
			arm.mesh = arm_box
			arm.position = Vector3(s * 3.1, 3.3, 0.35)
			arm.rotation.z = s * 0.18
			arm.rotation.x = 0.25
			arm.material_override = timber_mat
			_rig.add_child(arm)

	# 6 swinging rafter ribs enclosing the hearth (positive-scale mirrored left/right GLBs)
	for i: int in range(6):
		var side: float = -1.0 if i < 3 else 1.0
		var row: int = i % 3
		var pivot := Node3D.new()
		pivot.name = "RibPivot%d" % i
		var rib_path: String = CelMaterials.MODEL_MATRON_RIB if side < 0.0 else CelMaterials.MODEL_MATRON_RIB_LEFT
		var rib_model: Node3D = CelMaterials.load_model(rib_path)
		if rib_model != null:
			_using_rib_models = true
			pivot.position = Vector3(side * 0.92, 2.22 + float(row) * 0.72, -0.44)
			rib_model.name = "RibModel"
			rib_model.rotation.y = PI
			pivot.add_child(rib_model)
			CelMaterials.apply_to_tree(rib_model, 0.020, true, true)
		else:
			pivot.position = Vector3(side * 1.35, 1.55 + float(row) * 1.05, 0.25)
			var rib_mesh := MeshInstance3D.new()
			var rib_box := BoxMesh.new()
			rib_box.size = Vector3(1.3, 0.24, 0.28)
			rib_mesh.mesh = rib_box
			rib_mesh.position = Vector3(-side * 0.62, 0.0, 0.95)
			rib_mesh.material_override = timber_mat
			pivot.add_child(rib_mesh)
		_rig.add_child(pivot)
		_ribs.append(pivot)

	# Exposed hearth Area3D + irori hearth .glb (fallback sphere hidden when loaded)
	_hearth_part = MatronPart.new()
	_hearth_part.name = "Hearth"
	_hearth_part.owner_boss = self
	_hearth_part.part_kind = &"hearth"
	_hearth_part.position = Vector3(0.0, 1.8, 1.35)
	var h_col := CollisionShape3D.new()
	var h_shape := SphereShape3D.new()
	h_shape.radius = 0.9
	h_col.shape = h_shape
	_hearth_part.add_child(h_col)
	var h_mesh := MeshInstance3D.new()
	var h_sphere := SphereMesh.new()
	h_sphere.radius = 0.78
	h_sphere.height = 1.56
	_hearth_mat = StandardMaterial3D.new()
	_hearth_mat.albedo_color = _EMBER_GLOW
	_hearth_mat.emission_enabled = true
	_hearth_mat.emission = _EMBER_GLOW
	_hearth_mat.emission_energy_multiplier = 2.0
	h_mesh.mesh = h_sphere
	h_mesh.material_override = _hearth_mat
	_hearth_part.add_child(h_mesh)
	var hearth_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_MATRON_HEARTH)
	if hearth_model != null:
		h_mesh.visible = false
		hearth_model.name = "HearthModel"
		hearth_model.position = Vector3(0.0, 0.42, -0.75)
		hearth_model.rotation.y = PI
		_hearth_part.add_child(hearth_model)
		_hearth_cel_mats = CelMaterials.apply_to_tree(hearth_model, 0.020, true, false)
	_rig.add_child(_hearth_part)

	# 6 breakable mask Area3Ds arranged around the front/sides within melee reach
	for i: int in range(Tuning.MATRON_MASKS):
		var angle: float = deg_to_rad(lerpf(-105.0, 105.0, float(i) / float(Tuning.MATRON_MASKS - 1)))
		var part := MatronPart.new()
		part.name = "Mask%d" % i
		part.owner_boss = self
		part.part_kind = &"mask"
		part.part_index = i
		part.position = Vector3(
			sin(angle) * Tuning.MATRON_MASK_ARC_RADIUS,
			1.45 + float(i % 2) * 0.45,
			cos(angle) * Tuning.MATRON_MASK_ARC_RADIUS,
		)
		part.rotation.y = angle

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.75, 0.92, 0.32)
		col.shape = shape
		part.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.68, 0.84, 0.24)
		var m_mat := StandardMaterial3D.new()
		m_mat.roughness = 0.48
		m_mat.next_pass = CelMaterials.get_outline_pass(0.022)
		mi.mesh = bm
		mi.material_override = m_mat
		part.add_child(mi)

		var m_kind: StringName = MatronBrain.mask_type(i)
		var m_path: String = CelMaterials.MODEL_MATRON_MASK_CHILD
		if m_kind == MatronBrain.ATK_CRY:
			m_path = CelMaterials.MODEL_MATRON_MASK_WEEPING
		elif m_kind == MatronBrain.ATK_PULL:
			m_path = CelMaterials.MODEL_MATRON_MASK_SMILING
		var m_model: Node3D = CelMaterials.load_model(m_path)
		var m_cel: Array[ShaderMaterial] = []
		if m_model != null:
			mi.visible = false
			m_model.name = "MaskModel"
			m_model.rotation.y = PI
			part.add_child(m_model)
			m_cel = CelMaterials.apply_to_tree(m_model, 0.018, true, false)

		_rig.add_child(part)
		_mask_parts.append(part)
		_mask_mats.append(m_mat)
		_mask_cel_mats.append(m_cel)
		_mask_flash.append(0.0)

	# 3 dead torn chochin lanterns matching MATRON_LANTERN_MOUNTS rotated into +Z rig space
	var lantern_offsets: Array[Vector3] = [
		Vector3(-2.14, 5.84, -0.34),
		Vector3(2.00, 5.72, -0.38),
		Vector3(-2.94, 2.94, 0.44),
	]
	for li: int in range(lantern_offsets.size()):
		var off: Vector3 = lantern_offsets[li]
		var l_mat := StandardMaterial3D.new()
		l_mat.roughness = 0.6
		var l_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_MATRON_LANTERN)
		if l_model != null:
			l_model.name = "LanternModel%d" % li
			l_model.position = off
			l_model.rotation.y = PI
			_rig.add_child(l_model)
			CelMaterials.apply_to_tree(l_model, 0.016, true, true)
			var core: MeshInstance3D = l_model.find_child("EmberCore", true, false) as MeshInstance3D
			if core != null and core.mesh != null and core.mesh.get_surface_count() > 0:
				core.set_surface_override_material(0, l_mat)
		else:
			var l_mesh := MeshInstance3D.new()
			var l_box := BoxMesh.new()
			l_box.size = Vector3(0.45, 0.65, 0.45)
			l_mesh.mesh = l_box
			l_mesh.material_override = l_mat
			l_mesh.position = off
			_rig.add_child(l_mesh)
		_lantern_mats.append(l_mat)

	# Cast / swipe telegraph orb
	_telegraph_mesh = MeshInstance3D.new()
	var t_sphere := SphereMesh.new()
	t_sphere.radius = 0.8
	t_sphere.height = 1.6
	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_telegraph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission_energy_multiplier = 2.4
	_telegraph_mesh.mesh = t_sphere
	_telegraph_mesh.material_override = _telegraph_mat
	_telegraph_mesh.position = Vector3(0.0, 4.1, 1.3)
	_telegraph_mesh.visible = false
	_rig.add_child(_telegraph_mesh)

	# Pull ring indicator
	_pull_ring = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.14
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = _PULL_COLOR
	p_mat.emission_enabled = true
	p_mat.emission = Color(_PULL_COLOR.r, _PULL_COLOR.g, _PULL_COLOR.b, 1.0)
	p_mat.emission_energy_multiplier = 1.6
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pull_ring.mesh = cyl
	_pull_ring.material_override = p_mat
	_pull_ring.position = Vector3(0.0, 0.15, 0.0)
	_pull_ring.visible = false
	add_child(_pull_ring)

	_sleep_label = Label3D.new()
	_sleep_label.position = Vector3(0.0, 7.6, 0.0)
	_sleep_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sleep_label.font_size = 42
	_sleep_label.modulate = Color(0.95, 0.91, 0.84, 0.9)
	_sleep_label.text = "Hundred-Mask Matron (strike a mask to wake early)"
	add_child(_sleep_label)
	_build_empty_house_rig()


func _build_empty_house_rig() -> void:
	_empty_house_rig = Node3D.new()
	_empty_house_rig.name = "EmptyHouseRig"
	_empty_house_rig.visible = false
	add_child(_empty_house_rig)

	var mat_tatami: Material = CelMaterials.make_cel(Color(0x9e9158ff), Color(0x4a4326ff), 0.10, 0.0, false)
	var mat_wood: Material = CelMaterials.make_cel(Color(0x2b2016ff), Color.BLACK, 0.0, 0.018, true)
	var mat_plaster: Material = CelMaterials.make_cel(Color(0x7c7448ff), Color(0x4a4326ff), 0.08, 0.014, true)
	var mat_ink: Material = CelMaterials.make_cel(Color(0x0b0b0dff), Color.BLACK, 0.0, 0.0, false)
	var mat_mask: Material = CelMaterials.make_cel(Color(0xa5a193ff), Color(0xd4bd5aff), 0.35, 0.012, true)
	var mat_crack := StandardMaterial3D.new()
	mat_crack.albedo_color = _EMPTY_HOUSE_CORE
	mat_crack.emission_enabled = true
	mat_crack.emission = _EMPTY_HOUSE_CORE
	mat_crack.emission_energy_multiplier = 2.2
	mat_crack.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Open dark-wood tatami floor disc (y = 0.03 to avoid z-fighting on the flat boss square)
	var floor_mi := MeshInstance3D.new()
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = _EMPTY_HOUSE_RADIUS
	floor_cyl.bottom_radius = _EMPTY_HOUSE_RADIUS
	floor_cyl.height = 0.06
	floor_cyl.radial_segments = 24
	floor_mi.mesh = floor_cyl
	floor_mi.position = Vector3(0.0, 0.03, 0.0)
	floor_mi.material_override = mat_tatami
	_empty_house_rig.add_child(floor_mi)

	# Dark timber tatami border cross strips
	for rot_idx: int in range(4):
		var strip := MeshInstance3D.new()
		var s_box := BoxMesh.new()
		s_box.size = Vector3(_EMPTY_HOUSE_RADIUS * 1.92, 0.07, 0.22)
		strip.mesh = s_box
		strip.position = Vector3(0.0, 0.035, 0.0)
		strip.rotation.y = float(rot_idx) * PI * 0.25
		strip.material_override = mat_wood
		_empty_house_rig.add_child(strip)

	# Subtle black ink puddles matching realm-empty-house.png
	for p_spec: Array in [[5.5, 4.2, 1.9], [-4.8, 7.2, 2.3], [8.2, -5.0, 1.7], [-6.2, -2.5, 1.4]]:
		var puddle := MeshInstance3D.new()
		var p_cyl := CylinderMesh.new()
		p_cyl.top_radius = float(p_spec[2])
		p_cyl.bottom_radius = float(p_spec[2])
		p_cyl.height = 0.02
		puddle.mesh = p_cyl
		puddle.position = Vector3(float(p_spec[0]), 0.068, float(p_spec[1]))
		puddle.material_override = mat_ink
		_empty_house_rig.add_child(puddle)

	# 8 perimeter sliding fusuma door frames with glowing gap cracks & stacked pale Noh masks (shared BoxMeshes)
	var l_box := BoxMesh.new()
	l_box.size = Vector3(11.6, 0.45, 0.45)
	var p_box := BoxMesh.new()
	p_box.size = Vector3(0.45, 4.6, 0.45)
	var f_box := BoxMesh.new()
	f_box.size = Vector3(4.6, 4.1, 0.16)
	var c_box := BoxMesh.new()
	c_box.size = Vector3(0.56, 4.05, 0.08)
	var pm_box := BoxMesh.new()
	pm_box.size = Vector3(0.44, 0.58, 0.18)
	for i: int in range(_DOOR_COUNT):
		var ang: float = float(i) * TAU / float(_DOOR_COUNT)
		var door_root := Node3D.new()
		door_root.name = "FusumaDoor%d" % i
		door_root.position = Vector3(cos(ang) * _EMPTY_HOUSE_RADIUS, 0.0, sin(ang) * _EMPTY_HOUSE_RADIUS)
		door_root.rotation.y = -ang + PI * 0.5
		_empty_house_rig.add_child(door_root)

		var lintel := MeshInstance3D.new()
		lintel.mesh = l_box
		lintel.position = Vector3(0.0, 4.45, 0.0)
		lintel.material_override = mat_wood
		door_root.add_child(lintel)

		for sx: float in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			post.mesh = p_box
			post.position = Vector3(sx * 5.6, 2.3, 0.0)
			post.material_override = mat_wood
			door_root.add_child(post)

			var panel := MeshInstance3D.new()
			panel.mesh = f_box
			panel.position = Vector3(sx * 2.95, 2.1, sx * 0.08)
			panel.material_override = mat_plaster
			door_root.add_child(panel)

		# Local -Z faces inward toward arena center; place masks in front of the glowing crack backing.
		var crack := MeshInstance3D.new()
		crack.name = "Crack"
		crack.mesh = c_box
		crack.position = Vector3(0.0, 2.08, 0.18)
		crack.material_override = mat_crack
		door_root.add_child(crack)

		for m_row: int in range(3):
			var peek := MeshInstance3D.new()
			peek.name = "PeekMask%d" % m_row
			peek.mesh = pm_box
			peek.position = Vector3((m_row % 2) * 0.08 - 0.04, 1.05 + float(m_row) * 0.95, -0.02)
			peek.material_override = mat_mask
			door_root.add_child(peek)
		CelMaterials.replace_with_model(door_root, CelMaterials.MODEL_SHOJI_WALL, "ShojiWallModel", [], 0.014, true, true)

	# Low dining table + zabuton cushions pushed cleanly to (-9.5, 0, -6.5) leaving center open
	var table_root := Node3D.new()
	table_root.name = "SideDiningTable"
	table_root.position = Vector3(-9.5, 0.0, -6.5)
	table_root.rotation.y = 0.42
	_empty_house_rig.add_child(table_root)

	var top := MeshInstance3D.new()
	var top_box := BoxMesh.new()
	top_box.size = Vector3(2.8, 0.14, 1.5)
	top.mesh = top_box
	top.position = Vector3(0.0, 0.56, 0.0)
	top.material_override = mat_wood
	table_root.add_child(top)
	for lx: float in [-1.15, 1.15]:
		for lz: float in [-0.55, 0.55]:
			var leg := MeshInstance3D.new()
			var leg_box := BoxMesh.new()
			leg_box.size = Vector3(0.14, 0.54, 0.14)
			leg.mesh = leg_box
			leg.position = Vector3(lx, 0.27, lz)
			leg.material_override = mat_wood
			table_root.add_child(leg)
	for c_pos: Vector3 in [Vector3(-0.7, 0.12, 1.25), Vector3(0.85, 0.12, -1.2)]:
		var cushion := MeshInstance3D.new()
		var cu_box := BoxMesh.new()
		cu_box.size = Vector3(0.75, 0.14, 0.75)
		cushion.mesh = cu_box
		cushion.position = c_pos
		cushion.rotation = Vector3(0.12, 0.3, -0.08)
		cushion.material_override = mat_plaster
		table_root.add_child(cushion)
	CelMaterials.replace_with_model(table_root, CelMaterials.MODEL_CHABUDAI_TABLE, "ChabudaiModel", [], 0.014, true, true)

	# Perimeter atmospheric Empty House props (keeps center combat floor unobstructed)
	for hl_i: int in range(2):
		var hl_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_TORN_LANTERN)
		if hl_model != null:
			hl_model.name = "HangingLantern%d" % hl_i
			hl_model.position = Vector3(-7.6, 4.7, 6.2) if hl_i == 0 else Vector3(8.4, 4.6, -5.8)
			hl_model.rotation = Vector3(0.08, float(hl_i) * 1.4, -0.11 if hl_i == 0 else 0.09)
			_empty_house_rig.add_child(hl_model)
			CelMaterials.apply_to_tree(hl_model, 0.014, true, true)
	for fr_i: int in range(2):
		var fr_model: Node3D = CelMaterials.load_model(CelMaterials.MODEL_BLACKENED_FRAME)
		if fr_model != null:
			fr_model.name = "BlackenedFrame%d" % fr_i
			fr_model.position = Vector3(-13.8, 2.55, -7.2) if fr_i == 0 else Vector3(13.8, 2.75, 7.2)
			fr_model.rotation = Vector3(0.0, -2.05 if fr_i == 0 else 1.08, 0.14 if fr_i == 0 else -0.18)
			fr_model.scale = Vector3.ONE * 1.4
			_empty_house_rig.add_child(fr_model)
			CelMaterials.apply_to_tree(fr_model, 0.012, true, true)
