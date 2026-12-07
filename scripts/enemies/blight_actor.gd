class_name BlightActor
extends CharacterBody3D

signal defeated(actor: Node3D, ember_reward: int, is_elite: bool)

const KIND_WARDEN: StringName = BlightRules.KIND_WARDEN
const KIND_MIMIC: StringName = BlightRules.KIND_MIMIC
const KIND_DROWNER: StringName = BlightRules.KIND_DROWNER
const KIND_SWARMLING: StringName = BlightRules.KIND_SWARMLING

var kind: StringName = KIND_WARDEN
var state: StringName = BlightRules.WARDEN_IDLE
var awake: bool = false
var stats: CombatStats = CombatStats.new(Tuning.WARDEN_HP, Tuning.WARDEN_HP, 0.0)
var armor: float = 0.0
var elite_power: StringName = &""
var is_elite: bool = false
var elite_mask_hp: float = 0.0

var _dead: bool = false
var _state_t: float = 0.0
var _cd_left: float = 0.0
var _stagger_left: float = 0.0
var _hitstop_left: float = 0.0
var _knockback := Vector2.ZERO
var _charge_dir := Vector2(0.0, -1.0)
var _attack_dealt: bool = false
var _exposed: bool = false
var _exploded: bool = false
var _vy: float = 0.0
var _elite_power_cd: float = 2.0
var _last_dmg_mult: float = 1.0
var _last_label_text: String = ""
var _col_radius: float = 0.48
var _col_height: float = 1.6
var _target_player: PlayerController
var _target_forms: FormRunner

var _visual: Node3D
var _true_body: Node3D
var _disguise_node: Node3D
var _armor_shell: Node3D
var _tether_ring: MeshInstance3D
var _elite_mask_mesh: Node3D
var _label: Label3D
var _nav_agent: EnemyNavAgent
var _vfx: Array[Dictionary] = []


func setup(p_kind: StringName, p_home: Vector2, p_elite_power: StringName = &"", hp_mult: float = 1.0) -> void:
	kind = p_kind
	var safe_home: Vector2 = p_home if p_home.is_finite() else Vector2.ZERO
	elite_power = p_elite_power if BlightRules.MASK_POWERS.has(p_elite_power) else &""
	is_elite = elite_power != &""
	var safe_hp_mult: float = clampf(hp_mult, 0.25, 4.0) if is_finite(hp_mult) else 1.0
	var elite_mult: float = Tuning.ELITE_HP_MULT if is_elite else 1.0

	var base_hp: float = Tuning.WARDEN_HP
	match kind:
		KIND_WARDEN:
			base_hp = Tuning.WARDEN_HP
			armor = Tuning.WARDEN_ARMOR
			state = BlightRules.WARDEN_IDLE
		KIND_MIMIC:
			base_hp = Tuning.MIMIC_HP
			armor = 0.0
			state = BlightRules.MIMIC_DISGUISED
		KIND_DROWNER:
			base_hp = Tuning.DROWNER_HP
			armor = 0.0
			state = BlightRules.DROWNER_SUBMERGED
		KIND_SWARMLING:
			base_hp = Tuning.SWARM_HP
			armor = 0.0
			state = BlightRules.SWARM_IDLE

	var final_hp: float = maxf(1.0, roundf(base_hp * elite_mult * safe_hp_mult))
	stats = CombatStats.new(final_hp, final_hp, 0.0)
	elite_mask_hp = Tuning.ELITE_MASK_HP * safe_hp_mult if is_elite else 0.0
	_elite_power_cd = 1.8
	position = Vector3(safe_home.x, YugureLayout.height_at(safe_home.x, safe_home.y) + 0.05, safe_home.y)


func bind_target(player: PlayerController, forms: FormRunner) -> void:
	_target_player = player
	_target_forms = forms


func _ready() -> void:
	collision_layer = Tuning.LAYER_ENEMY
	collision_mask = Tuning.LAYER_WORLD | Tuning.LAYER_PLAYER | Tuning.LAYER_ENEMY
	add_to_group(&"combat_target")
	add_to_group(&"enemy")
	set_physics_process(false)
	_build_body()
	_sync_visual_state()


func _exit_tree() -> void:
	_clear_vfx()
	_target_player = null
	_target_forms = null


func _physics_process(delta: float) -> void:
	# Enabled only after death while one-shot burst VFX finish expanding.
	_tick_vfx(delta)
	if _vfx.is_empty():
		set_physics_process(false)
		queue_free()


func is_dead() -> bool:
	return _dead or stats.hp <= 0.0 or state == BlightRules.WARDEN_DEAD or state == BlightRules.MIMIC_DEAD or state == BlightRules.DROWNER_DEAD or state == BlightRules.SWARM_DEAD


func is_disguised() -> bool:
	return kind == KIND_MIMIC and state == BlightRules.MIMIC_DISGUISED and not _exposed


func is_revealed() -> bool:
	return not is_disguised()


func has_elite_mask() -> bool:
	return is_elite and elite_mask_hp > 0.001 and elite_power != &""


func is_in_hitstop() -> bool:
	return _hitstop_left > 0.0


func active_vfx_count() -> int:
	return _vfx.size()


func wake() -> void:
	if is_dead():
		return
	awake = true
	if kind == KIND_WARDEN and state == BlightRules.WARDEN_IDLE:
		state = BlightRules.WARDEN_STALK
	elif kind == KIND_SWARMLING and state == BlightRules.SWARM_IDLE:
		state = BlightRules.SWARM_RUSH


func expose_mimic(stagger_sec: float = 0.0) -> bool:
	if kind != KIND_MIMIC or is_dead():
		return false
	var was_disguised: bool = is_disguised()
	_exposed = true
	awake = true
	var safe_stag: float = clampf(stagger_sec, 0.0, 10.0) if is_finite(stagger_sec) else 0.0
	if safe_stag > 0.0:
		_stagger_left = maxf(_stagger_left, safe_stag)
		state = BlightRules.MIMIC_STAGGER
	elif state == BlightRules.MIMIC_DISGUISED:
		state = BlightRules.MIMIC_AMBUSH
		_state_t = 0.0
		_attack_dealt = false
	_sync_visual_state()
	return was_disguised


func interrupt_charge(parried: bool = true) -> void:
	if kind != KIND_WARDEN or is_dead():
		return
	if state == BlightRules.WARDEN_WINDUP or state == BlightRules.WARDEN_CHARGE:
		if parried and armor > 0.0:
			armor = maxf(0.0, armor * 0.5)
		_stagger_left = maxf(_stagger_left, 2.0)
		state = BlightRules.WARDEN_STAGGER
		_state_t = 0.0
		_cd_left = Tuning.WARDEN_CHARGE_CD
		_sync_visual_state()


func apply_flare(push: Vector2, blind: float) -> void:
	if is_dead():
		return
	wake()
	if push.is_finite():
		_knockback = push
	var safe_blind: float = clampf(blind, 0.0, 10.0) if is_finite(blind) else 0.0
	if kind == KIND_MIMIC:
		expose_mimic(maxf(2.2, safe_blind))
		return
	if kind == KIND_DROWNER:
		_stagger_left = maxf(_stagger_left, maxf(2.0, safe_blind))
		state = BlightRules.DROWNER_STAGGER
		_state_t = 0.0
		_cd_left = Tuning.DROWNER_PULL_CD
		_sync_visual_state()
		return
	_stagger_left = maxf(_stagger_left, safe_blind)
	if kind == KIND_WARDEN:
		state = BlightRules.WARDEN_STAGGER
	_sync_visual_state()


func take_hit(event: Dictionary) -> void:
	if is_dead():
		return
	wake()
	if kind == KIND_MIMIC and is_disguised():
		expose_mimic(0.4)

	var dmg: float = float(event.get("dmg", 0.0))
	var elem: StringName = event.get("element", Arsenal.STYLE_EMBER) as StringName
	var is_heavy: bool = bool(event.get("heavy", false))
	var is_res: bool = bool(event.get("resonance", false))
	var is_ecl: bool = bool(event.get("eclipse", false))
	var is_shatter: bool = bool(event.get("shatter", false))

	if has_elite_mask():
		var m_res: Dictionary = BlightRules.mask_take_hit(elite_mask_hp, dmg, is_heavy, is_res, is_ecl)
		elite_mask_hp = float(m_res["mask_hp"])
		dmg = float(m_res["overflow_dmg"])
		if elite_power == BlightRules.MASK_IRONHIDE and not bool(m_res["broke"]):
			dmg *= Tuning.ELITE_IRONHIDE_MULT
		if bool(m_res["broke"]):
			elite_power = &""
			_stagger_left = maxf(_stagger_left, 1.4)
			_spawn_burst(global_position + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.85, 0.40, 0.85), 2.2)

	if kind == KIND_WARDEN:
		if BlightRules.warden_can_interrupt(state, elem, false):
			interrupt_charge(false)
		var a_res: Dictionary = BlightRules.warden_apply_armor(armor, dmg, elem, is_heavy, is_ecl, is_shatter)
		armor = float(a_res["armor"])
		dmg = float(a_res["body_dmg"])
		if bool(a_res["armor_broke"]):
			_stagger_left = maxf(_stagger_left, 1.6)
			state = BlightRules.WARDEN_STAGGER
			_spawn_burst(global_position + Vector3(0.0, 1.2, 0.0), Color(0.95, 0.68, 0.30, 0.80), 2.4)
	elif kind == KIND_DROWNER and BlightRules.drowner_is_countered(elem, false):
		_stagger_left = maxf(_stagger_left, 2.0)
		state = BlightRules.DROWNER_STAGGER
		_state_t = 0.0
		_cd_left = Tuning.DROWNER_PULL_CD
	elif kind == KIND_SWARMLING and (elem == &"void" or elem == &"gale" or is_heavy):
		dmg *= 1.5

	var kb: Variant = event.get("knockback", Vector2.ZERO)
	if kb is Vector2:
		var kb_v: Vector2 = kb as Vector2
		if kb_v.is_finite() and kb_v.length_squared() > 0.0:
			_knockback = kb_v * (0.45 if kind == KIND_WARDEN else 1.0)
	var hs: float = float(event.get("hitstop", 0.0))
	if is_finite(hs) and hs > 0.0:
		_hitstop_left = maxf(_hitstop_left, hs)

	var killed: bool = stats.damage(dmg)
	_sync_visual_state()
	if killed:
		_die()


func step_ai(
	delta: float,
	player: PlayerController,
	forms: FormRunner,
	time_scale: float = 1.0,
	water_scale: float = 1.0,
	speed_mult: float = 1.0,
	damage_mult: float = 1.0,
) -> void:
	_tick_vfx(delta)
	if is_dead() or not is_instance_valid(player):
		return
	_target_player = player
	_target_forms = forms
	_last_dmg_mult = clampf(damage_mult, 0.25, 3.0) if is_finite(damage_mult) else 1.0

	if _hitstop_left > 0.0:
		_hitstop_left = maxf(0.0, _hitstop_left - CombatFeel.unscaled_dt(delta))
		if _nav_agent != null:
			_nav_agent.stop()
		return

	var ts: float = clampf(time_scale, 0.05, 4.0) if is_finite(time_scale) else 1.0
	var ws: float = clampf(water_scale, 0.25, 2.0) if is_finite(water_scale) else 1.0
	var sm: float = clampf(speed_mult, 0.25, 2.5) if is_finite(speed_mult) else 1.0
	var eff_dt: float = delta * ts
	var move_scale: float = ws * sm

	if _stagger_left > 0.0:
		_stagger_left = maxf(0.0, _stagger_left - eff_dt)
	if _cd_left > 0.0:
		_cd_left = maxf(0.0, _cd_left - eff_dt)

	var to_player := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / dist if dist > 0.001 else Vector2(0.0, -1.0)

	var move_xz := Vector2.ZERO
	match kind:
		KIND_WARDEN:
			move_xz = _step_warden(eff_dt, dist, dir, player, forms, move_scale, ts)
		KIND_MIMIC:
			move_xz = _step_mimic(eff_dt, dist, dir, player, forms, move_scale, ts)
		KIND_DROWNER:
			move_xz = _step_drowner(eff_dt, dist, dir, player, forms, move_scale, ts)
		KIND_SWARMLING:
			move_xz = _step_swarmling(eff_dt, dist, dir, player, move_scale, ts)

	if has_elite_mask() and awake and _stagger_left <= 0.0 and not is_dead():
		_step_elite_power(eff_dt, dist, player, forms)

	if is_dead():
		return

	var face_xz: Vector2 = move_xz
	if _knockback.length_squared() > 0.04:
		move_xz += _knockback
		_knockback = _knockback.move_toward(Vector2.ZERO, 18.0 * eff_dt)
	else:
		_knockback = Vector2.ZERO

	if is_on_floor():
		_vy = 0.0
	else:
		_vy -= Tuning.PLAYER_GRAVITY * eff_dt

	velocity = Vector3(move_xz.x * ts, _vy * ts, move_xz.y * ts)
	move_and_slide()
	if face_xz.length_squared() > 0.05 and _visual != null and not is_disguised():
		_visual.rotation.y = atan2(-face_xz.x, -face_xz.y)
	_sync_visual_state()


func _step_warden(
	eff_dt: float,
	dist: float,
	dir: Vector2,
	player: PlayerController,
	forms: FormRunner,
	move_scale: float,
	ts: float,
) -> Vector2:
	var prev: StringName = state
	state = BlightRules.warden_next(state, {
		"hp": stats.hp,
		"dist": dist,
		"awake": awake,
		"staggered": _stagger_left > 0.0,
		"charge_ready": _cd_left <= 0.0,
		"state_t": _state_t,
	})
	if state != BlightRules.WARDEN_IDLE and state != BlightRules.WARDEN_DEAD:
		awake = true
	if state != prev:
		_state_t = 0.0
		_attack_dealt = false
		if state == BlightRules.WARDEN_WINDUP:
			_charge_dir = dir
		elif state == BlightRules.WARDEN_RECOVER:
			_cd_left = Tuning.WARDEN_CHARGE_CD
	else:
		_state_t += eff_dt

	if state == BlightRules.WARDEN_STALK:
		var spd: float = Tuning.WARDEN_SPEED * move_scale
		if _nav_agent != null and _nav_agent.has_active_nav():
			return _nav_agent.steer(global_position, player.global_position, dir, spd, eff_dt, ts)
		return dir * spd
	if _nav_agent != null:
		_nav_agent.stop()
	if state == BlightRules.WARDEN_CHARGE:
		if not _attack_dealt and dist <= 2.2:
			_attack_dealt = true
			var outcome: StringName = _deal_melee(player, forms, Tuning.WARDEN_CHARGE_DMG * _last_dmg_mult)
			if outcome == &"parry":
				interrupt_charge(true)
				return Vector2.ZERO
		return _charge_dir * Tuning.WARDEN_CHARGE_SPEED * move_scale
	return Vector2.ZERO


func _step_mimic(
	eff_dt: float,
	dist: float,
	dir: Vector2,
	player: PlayerController,
	forms: FormRunner,
	move_scale: float,
	ts: float,
) -> Vector2:
	var prev: StringName = state
	state = BlightRules.mimic_next(state, {
		"hp": stats.hp,
		"dist": dist,
		"exposed": _exposed,
		"staggered": _stagger_left > 0.0,
		"lunge_ready": _cd_left <= 0.0,
		"state_t": _state_t,
	})
	if state != prev:
		_state_t = 0.0
		_attack_dealt = false
		if state == BlightRules.MIMIC_AMBUSH:
			_exposed = true
			awake = true
		elif state == BlightRules.MIMIC_LUNGE:
			_charge_dir = dir
			_cd_left = 2.0
	else:
		_state_t += eff_dt

	if state == BlightRules.MIMIC_AMBUSH:
		if not _attack_dealt and dist <= 2.6:
			_attack_dealt = true
			_deal_melee(player, forms, Tuning.MIMIC_AMBUSH_DMG * _last_dmg_mult)
		return dir * Tuning.MIMIC_SPEED * 1.15 * move_scale
	if state == BlightRules.MIMIC_CHASE:
		var spd: float = Tuning.MIMIC_SPEED * move_scale
		if _nav_agent != null and _nav_agent.has_active_nav():
			return _nav_agent.steer(global_position, player.global_position, dir, spd, eff_dt, ts)
		return dir * spd
	if _nav_agent != null:
		_nav_agent.stop()
	if state == BlightRules.MIMIC_LUNGE:
		if not _attack_dealt and dist <= 2.1:
			_attack_dealt = true
			_deal_melee(player, forms, Tuning.MIMIC_LUNGE_DMG * _last_dmg_mult)
		return _charge_dir * Tuning.MIMIC_SPEED * 1.45 * move_scale
	return Vector2.ZERO


func _step_drowner(
	eff_dt: float,
	dist: float,
	dir: Vector2,
	player: PlayerController,
	forms: FormRunner,
	move_scale: float,
	ts: float,
) -> Vector2:
	var prev: StringName = state
	state = BlightRules.drowner_next(state, {
		"hp": stats.hp,
		"dist": dist,
		"staggered": _stagger_left > 0.0,
		"pull_ready": _cd_left <= 0.0,
		"state_t": _state_t,
	})
	if state != prev:
		_state_t = 0.0
		_attack_dealt = false
		if state == BlightRules.DROWNER_PULL or state == BlightRules.DROWNER_STRIKE:
			awake = true
		if prev == BlightRules.DROWNER_PULL or prev == BlightRules.DROWNER_STRIKE:
			_cd_left = Tuning.DROWNER_PULL_CD
	else:
		_state_t += eff_dt

	if _nav_agent != null:
		_nav_agent.stop()
	if state == BlightRules.DROWNER_PULL:
		var pull_dir := Vector2(global_position.x - player.global_position.x, global_position.z - player.global_position.z)
		if pull_dir.length_squared() > 0.01:
			player.external_pull += pull_dir.normalized() * Tuning.DROWNER_PULL_SPEED * ts
		return Vector2.ZERO
	if state == BlightRules.DROWNER_STRIKE:
		if not _attack_dealt and dist <= 2.6:
			_attack_dealt = true
			_deal_melee(player, forms, Tuning.DROWNER_STRIKE_DMG * _last_dmg_mult)
		return dir * Tuning.DROWNER_SPEED * 0.6 * move_scale
	return Vector2.ZERO


func _step_swarmling(
	eff_dt: float,
	dist: float,
	dir: Vector2,
	player: PlayerController,
	move_scale: float,
	ts: float,
) -> Vector2:
	var prev: StringName = state
	state = BlightRules.swarm_next(state, {
		"hp": stats.hp,
		"dist": dist,
		"awake": awake,
		"state_t": _state_t,
	})
	if state != BlightRules.SWARM_IDLE and state != BlightRules.SWARM_DEAD:
		awake = true
	if state != prev:
		_state_t = 0.0
		if state == BlightRules.SWARM_DEAD:
			stats.hp = 0.0
			_die()
			return Vector2.ZERO
	else:
		_state_t += eff_dt

	if state == BlightRules.SWARM_RUSH:
		var spd: float = Tuning.SWARM_SPEED * move_scale
		if _nav_agent != null and _nav_agent.has_active_nav():
			return _nav_agent.steer(global_position, player.global_position, dir, spd, eff_dt, ts)
		return dir * spd
	if _nav_agent != null:
		_nav_agent.stop()
	return Vector2.ZERO


func _step_elite_power(eff_dt: float, dist: float, player: PlayerController, forms: FormRunner) -> void:
	if kind == KIND_WARDEN and (state == BlightRules.WARDEN_WINDUP or state == BlightRules.WARDEN_CHARGE):
		return
	_elite_power_cd -= eff_dt
	if _elite_power_cd > 0.0:
		return
	if elite_power == BlightRules.MASK_FLAMEBOUND:
		if dist > 16.0:
			return
		_elite_power_cd = Tuning.ELITE_FLAME_CD
		_spawn_burst(global_position + Vector3(0.0, 0.8, 0.0), Color(0.96, 0.36, 0.14, 0.65), Tuning.ELITE_FLAME_RADIUS)
		if dist <= Tuning.ELITE_FLAME_RADIUS:
			_deal_melee(player, forms, Tuning.ELITE_FLAME_DMG * _last_dmg_mult)
	elif elite_power == BlightRules.MASK_SHADOWSTEP and dist > 3.0 and dist < 24.0:
		var dest: Variant = _find_safe_shadowstep_pos(player)
		if dest is Vector3:
			_elite_power_cd = Tuning.ELITE_SHADOWSTEP_CD
			global_position = dest as Vector3
			reset_physics_interpolation()
			_spawn_burst(global_position + Vector3(0.0, 1.0, 0.0), Color(0.68, 0.42, 0.96, 0.72), 1.8)
		else:
			_elite_power_cd = 0.6


func _find_safe_shadowstep_pos(player: PlayerController) -> Variant:
	var back: Vector2 = -player.facing.normalized() if player.facing.length_squared() > 0.01 else Vector2(0.0, 1.0)
	var right := Vector2(-back.y, back.x)
	var offsets: Array[Vector2] = [back * 3.0, right * 3.0, -right * 3.0, back * 1.8]
	var limit: float = YugureLayout.FIELD_HALF - 4.0
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() != null else null
	var player_mid: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var cap := CapsuleShape3D.new()
	cap.radius = _col_radius * 0.92
	cap.height = _col_height * 0.9

	for off: Vector2 in offsets:
		var cand_xz := Vector2(
			clampf(player.global_position.x + off.x, -limit, limit),
			clampf(player.global_position.z + off.y, -limit, limit),
		)
		var cand_pos := Vector3(cand_xz.x, YugureLayout.height_at(cand_xz.x, cand_xz.y) + 0.05, cand_xz.y)
		if space_state == null:
			return cand_pos
		var ray := PhysicsRayQueryParameters3D.create(player_mid, cand_pos + Vector3(0.0, 1.0, 0.0), Tuning.LAYER_WORLD)
		if not space_state.intersect_ray(ray).is_empty():
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.collision_mask = Tuning.LAYER_WORLD
		q.transform = Transform3D(Basis.IDENTITY, cand_pos + Vector3(0.0, _col_height * 0.5 + 0.15, 0.0))
		if space_state.intersect_shape(q, 1).is_empty():
			return cand_pos
	return null


func _deal_melee(player: PlayerController, forms: FormRunner, dmg: float) -> StringName:
	if is_instance_valid(forms):
		var res: Dictionary = forms.resolve_incoming_attack(dmg, false, self, player.sim_time)
		var outcome: StringName = res.get("outcome", &"hit") as StringName
		if outcome == &"parry":
			_stagger_left = maxf(_stagger_left, float(res.get("stagger", Tuning.MOON_GUARD_STAGGER_TIME)))
		else:
			var taken: float = float(res.get("damage_taken", 0.0))
			if taken > 0.0:
				player.stats.damage(taken)
		return outcome
	player.stats.damage(dmg)
	return &"hit"


func _ember_reward() -> int:
	if is_elite:
		return Tuning.EMBER_ELITE
	match kind:
		KIND_WARDEN:
			return Tuning.EMBER_WARDEN
		KIND_MIMIC:
			return Tuning.EMBER_MIMIC
		KIND_DROWNER:
			return Tuning.EMBER_DROWNER
		KIND_SWARMLING:
			return Tuning.EMBER_SWARM
		_:
			return Tuning.EMBER_HUSK


func _die() -> void:
	if _dead:
		return
	_dead = true
	match kind:
		KIND_WARDEN:
			state = BlightRules.WARDEN_DEAD
		KIND_MIMIC:
			state = BlightRules.MIMIC_DEAD
		KIND_DROWNER:
			state = BlightRules.DROWNER_DEAD
		KIND_SWARMLING:
			state = BlightRules.SWARM_DEAD
			if not _exploded:
				_exploded = true
				_detonate_swarmling()

	if _nav_agent != null:
		_nav_agent.disable()
	remove_from_group(&"combat_target")
	remove_from_group(&"enemy")
	collision_layer = 0
	collision_mask = 0
	visible = false
	defeated.emit(self, _ember_reward(), is_elite)
	if _vfx.is_empty():
		queue_free()
	else:
		set_physics_process(true)


func _detonate_swarmling() -> void:
	_spawn_burst(global_position + Vector3(0.0, 0.5, 0.0), Color(0.98, 0.34, 0.16, 0.78), Tuning.SWARM_EXPLODE_RADIUS)
	var player: PlayerController = _target_player
	var forms: FormRunner = _target_forms
	if not is_instance_valid(player) and is_inside_tree():
		player = get_tree().get_first_node_in_group(&"player") as PlayerController
		if is_instance_valid(player):
			forms = player.get_node_or_null("FormRunner") as FormRunner
	if not is_instance_valid(player):
		return
	var d: float = Vector2(
		player.global_position.x - global_position.x,
		player.global_position.z - global_position.z,
	).length()
	var dmg: float = BlightRules.swarm_explosion_damage(d, _last_dmg_mult)
	if dmg > 0.0:
		_deal_melee(player, forms, dmg)


func _spawn_burst(pos: Vector3, col: Color, radius: float) -> void:
	if not is_inside_tree():
		return
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	if parent_node == null:
		return
	var inst := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	inst.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	inst.scale = Vector3.ONE * 0.35
	parent_node.add_child(inst)
	inst.global_position = pos
	_vfx.append({"node": inst, "mat": mat, "rem": 0.28, "max_r": radius, "alpha": col.a})


func _tick_vfx(delta: float) -> void:
	for i: int in range(_vfx.size() - 1, -1, -1):
		var e: Dictionary = _vfx[i]
		var rem: float = float(e["rem"]) - delta
		e["rem"] = rem
		var node: Node3D = e["node"] as Node3D
		if rem <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_vfx.remove_at(i)
		elif is_instance_valid(node):
			var p: float = 1.0 - (rem / 0.28)
			node.scale = Vector3.ONE * lerpf(0.35, float(e["max_r"]), p)
			var mat: StandardMaterial3D = e["mat"] as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = float(e["alpha"]) * (1.0 - p)


func _clear_vfx() -> void:
	for e: Dictionary in _vfx:
		var node: Node = e.get("node", null) as Node
		if is_instance_valid(node):
			node.queue_free()
	_vfx.clear()


func _sync_visual_state() -> void:
	if _disguise_node != null:
		_disguise_node.visible = is_disguised()
	if _true_body != null:
		_true_body.visible = not is_disguised()
		if kind == KIND_DROWNER:
			_true_body.position.y = -0.85 if state == BlightRules.DROWNER_SUBMERGED else 0.0
	if _armor_shell != null:
		_armor_shell.visible = armor > 0.001
	if _tether_ring != null:
		_tether_ring.visible = (kind == KIND_DROWNER and state == BlightRules.DROWNER_PULL) or (kind == KIND_WARDEN and state == BlightRules.WARDEN_WINDUP)
	if _elite_mask_mesh != null:
		_elite_mask_mesh.visible = has_elite_mask()
	if _label != null:
		var next_text: String = ""
		if not is_disguised():
			var tag: String = String(kind).capitalize()
			if has_elite_mask():
				tag = "[MASKED · %s] %s" % [BlightRules.elite_power_label(elite_power), tag]
			elif is_elite:
				tag = "[Elite] %s" % tag
			if kind == KIND_WARDEN and armor > 0.0:
				next_text = "%s\nHP %d · Armor %d" % [tag, int(ceilf(stats.hp)), int(ceilf(armor))]
			else:
				next_text = "%s\nHP %d" % [tag, int(ceilf(stats.hp))]
		if next_text != _last_label_text:
			_last_label_text = next_text
			_label.text = next_text


func _build_body() -> void:
	var col_shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	match kind:
		KIND_WARDEN:
			cap.radius = 0.72
			cap.height = 2.2
		KIND_SWARMLING:
			cap.radius = 0.34
			cap.height = 0.72
		_:
			cap.radius = 0.48
			cap.height = 1.6
	_col_radius = cap.radius
	_col_height = cap.height
	col_shape.shape = cap
	col_shape.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col_shape)

	_nav_agent = EnemyNavAgent.new()
	_nav_agent.name = "NavAgent"
	_nav_agent.radius = cap.radius + 0.1
	_nav_agent.avoidance_enabled = true
	add_child(_nav_agent)

	_visual = Node3D.new()
	_visual.name = "Visual"
	if is_elite:
		_visual.scale = Vector3.ONE * 1.22
	add_child(_visual)

	_true_body = Node3D.new()
	_true_body.name = "TrueBody"
	_visual.add_child(_true_body)

	match kind:
		KIND_WARDEN:
			var w_model: Node3D = _mount_model(_true_body, CelMaterials.MODEL_WARDEN, "WardenModel", 0.022)
			if w_model != null:
				_armor_shell = w_model.find_child("ArmorShell", true, false) as Node3D
			else:
				var body := MeshInstance3D.new()
				var bx := BoxMesh.new()
				bx.size = Vector3(1.3, 1.9, 1.0)
				body.mesh = bx
				body.position = Vector3(0.0, 1.05, 0.0)
				body.material_override = CelMaterials.make_cel_or_standard(Color(0.12, 0.12, 0.16, 1.0), Color.BLACK, 0.0, 0.02, true, 0.85)
				_true_body.add_child(body)
				var fallback_armor := MeshInstance3D.new()
				var abx := BoxMesh.new()
				abx.size = Vector3(1.55, 1.35, 1.22)
				fallback_armor.mesh = abx
				fallback_armor.position = Vector3(0.0, 1.25, 0.0)
				fallback_armor.material_override = CelMaterials.make_cel_or_standard(Color(0.32, 0.34, 0.42, 1.0), Color(0.95, 0.62, 0.24, 1.0), 0.35, 0.02, true, 0.65)
				_true_body.add_child(fallback_armor)
				_armor_shell = fallback_armor
			_add_telegraph_ring(Color(0.94, 0.34, 0.22, 0.72), 1.65)
		KIND_MIMIC:
			if _mount_model(_true_body, CelMaterials.MODEL_MIMIC, "MimicModel", 0.018) == null:
				var m_body := MeshInstance3D.new()
				var mc := CapsuleMesh.new()
				mc.radius = 0.42
				mc.height = 1.65
				m_body.mesh = mc
				m_body.position = Vector3(0.0, 0.88, 0.0)
				m_body.material_override = CelMaterials.make_cel_or_standard(Color(0.14, 0.08, 0.18, 1.0), Color(0.86, 0.22, 0.36, 1.0), 0.7, 0.018, true, 0.8)
				_true_body.add_child(m_body)
			# Disguised dead-shrine hokora look with subtle crimson base crack tell.
			_disguise_node = Node3D.new()
			_disguise_node.name = "Disguise"
			_visual.add_child(_disguise_node)
			if _mount_model(_disguise_node, CelMaterials.MODEL_MIMIC_DISGUISE, "DisguiseModel", 0.015) == null:
				var altar := MeshInstance3D.new()
				var ab := BoxMesh.new()
				ab.size = Vector3(1.1, 1.5, 1.1)
				altar.mesh = ab
				altar.position = Vector3(0.0, 0.75, 0.0)
				altar.material_override = CelMaterials.make_cel_or_standard(Color(0.28, 0.30, 0.36, 1.0), Color.BLACK, 0.0, 0.015, true, 0.9)
				_disguise_node.add_child(altar)
				var crack := MeshInstance3D.new()
				var cb := BoxMesh.new()
				cb.size = Vector3(1.16, 0.12, 1.16)
				crack.mesh = cb
				crack.position = Vector3(0.0, 0.18, 0.0)
				crack.material_override = CelMaterials.make_cel_or_standard(Color(0.82, 0.18, 0.26, 1.0), Color(0.92, 0.22, 0.30, 1.0), 1.6, 0.0, false, 0.7)
				_disguise_node.add_child(crack)
			var wisp := MeshInstance3D.new()
			var wc := CylinderMesh.new()
			wc.top_radius = 0.14
			wc.bottom_radius = 0.24
			wc.height = 4.2
			wisp.mesh = wc
			wisp.position = Vector3(0.0, 2.2, 0.0)
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.55, 0.70, 0.95, 0.32)
			wm.emission_enabled = true
			wm.emission = Color(0.68, 0.58, 0.98, 1.0)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			wisp.material_override = wm
			_disguise_node.add_child(wisp)
		KIND_DROWNER:
			if _mount_model(_true_body, CelMaterials.MODEL_DROWNER, "DrownerModel", 0.018) == null:
				var d_body := MeshInstance3D.new()
				var dc := CapsuleMesh.new()
				dc.radius = 0.44
				dc.height = 1.55
				d_body.mesh = dc
				d_body.position = Vector3(0.0, 0.85, 0.0)
				d_body.material_override = CelMaterials.make_cel_or_standard(Color(0.09, 0.22, 0.32, 1.0), Color(0.32, 0.82, 0.95, 1.0), 0.55, 0.018, true, 0.7)
				_true_body.add_child(d_body)
			_add_telegraph_ring(Color(0.42, 0.88, 0.98, 0.75), 1.8)
		KIND_SWARMLING:
			if _mount_model(_true_body, CelMaterials.MODEL_SWARMLING, "SwarmlingModel", 0.015) == null:
				var s_body := MeshInstance3D.new()
				var ss := SphereMesh.new()
				ss.radius = 0.34
				ss.height = 0.68
				s_body.mesh = ss
				s_body.position = Vector3(0.0, 0.42, 0.0)
				s_body.material_override = CelMaterials.make_cel_or_standard(Color(0.14, 0.07, 0.10, 1.0), Color(0.96, 0.34, 0.18, 1.0), 1.2, 0.015, true, 0.75)
				_true_body.add_child(s_body)

	if is_elite:
		var m_col: Color = Color(0.96, 0.40, 0.16, 1.0)
		if elite_power == BlightRules.MASK_SHADOWSTEP:
			m_col = Color(0.72, 0.46, 0.98, 1.0)
		elif elite_power == BlightRules.MASK_IRONHIDE:
			m_col = Color(0.95, 0.84, 0.46, 1.0)
		var em_model: Node3D = _mount_model(_visual, CelMaterials.MODEL_ELITE_MASK, "EliteMask", 0.018)
		if em_model != null:
			em_model.position = Vector3(0.0, cap.height + 0.58, -0.10)
			var crest: MeshInstance3D = em_model.find_child("PowerCrest", true, false) as MeshInstance3D
			if crest != null and crest.mesh != null and crest.mesh.get_surface_count() > 0:
				crest.set_surface_override_material(0, CelMaterials.make_cel_or_standard(m_col, m_col, 2.4, 0.0, false, 0.3))
			_elite_mask_mesh = em_model
		else:
			var fallback_mask := MeshInstance3D.new()
			fallback_mask.name = "EliteMask"
			var mb := BoxMesh.new()
			mb.size = Vector3(0.72, 0.62, 0.28)
			fallback_mask.mesh = mb
			fallback_mask.position = Vector3(0.0, cap.height + 0.48, -0.15)
			fallback_mask.material_override = CelMaterials.make_cel_or_standard(Color(0.94, 0.92, 0.88, 1.0), m_col, 2.2, 0.018, true, 0.6)
			_visual.add_child(fallback_mask)
			_elite_mask_mesh = fallback_mask

	_label = Label3D.new()
	_label.name = "Label3D"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0.0, (cap.height + 0.95) * (1.22 if is_elite else 1.0), 0.0)
	_label.font_size = 28
	_label.outline_size = 6
	add_child(_label)


func _mount_model(parent: Node3D, model_path: String, node_name: String, outline_width: float) -> Node3D:
	var model: Node3D = CelMaterials.load_model(model_path)
	if model == null:
		return null
	model.name = node_name
	parent.add_child(model)
	CelMaterials.apply_to_tree(model, outline_width, true, true)
	return model


func _add_telegraph_ring(col: Color, radius: float) -> void:
	_tether_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.16
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 6
	_tether_ring.mesh = torus
	_tether_ring.position = Vector3(0.0, 0.16, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tether_ring.material_override = mat
	_tether_ring.visible = false
	_visual.add_child(_tether_ring)
