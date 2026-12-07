class_name HuskEnemy
extends CharacterBody3D

signal defeated(actor: Node3D)

const _IDLE_COLOR := Color(0.11, 0.11, 0.14, 1.0)
const _GRAB_COLOR := Color(0.55, 0.18, 0.24, 1.0)
const _EMBER_FLASH := Color(0.96, 0.45, 0.16, 1.0)
const _MOON_FLASH := Color(0.58, 0.78, 1.0, 1.0)
const _GOLD_FLASH := Color(1.0, 0.88, 0.45, 1.0)
const _GRAB_COOLDOWN: float = 0.6
const _GRAB_CLING_DIST: float = 0.95
const _GRAB_CLING_SPEED: float = Tuning.PLAYER_WALK * 0.40

var stats: CombatStats = CombatStats.new(Tuning.HUSK_HP, Tuning.HUSK_HP, 0.0)
var state: StringName = EnemyAI.HUSK_IDLE
var awake: bool = false

var _grab_t: float = 0.0
var _dead: bool = false
var _grab_cd: float = 0.0
var _stagger_left: float = 0.0
var _flash_left: float = 0.0
var _hitstop_left: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _vy: float = 0.0
var _body_mat: StandardMaterial3D
var _cel_mats: Array[ShaderMaterial] = []

@onready var _visual: Node3D = $Visual
@onready var _body_mesh: MeshInstance3D = $Visual/Body
@onready var _label: Label3D = $Label3D
@onready var _nav_agent: EnemyNavAgent = get_node_or_null("NavAgent") as EnemyNavAgent


func _ready() -> void:
	collision_layer = Tuning.LAYER_ENEMY
	collision_mask = Tuning.LAYER_WORLD | Tuning.LAYER_PLAYER | Tuning.LAYER_ENEMY
	add_to_group(&"combat_target")
	add_to_group(&"enemy")
	if _visual != null:
		_cel_mats = CelMaterials.replace_with_model(_visual, CelMaterials.MODEL_HUSK, "HuskModel", [], 0.020, true, false)
	if _cel_mats.is_empty() and _body_mesh != null:
		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = _IDLE_COLOR
		_body_mat.roughness = 0.88
		_body_mesh.material_override = _body_mat
		for arm_name: String in ["ArmL", "ArmR"]:
			var arm: MeshInstance3D = _visual.get_node_or_null(arm_name) as MeshInstance3D
			if arm != null:
				arm.material_override = _body_mat
	_update_label()


func wake() -> void:
	if not is_dead():
		awake = true
		if state == EnemyAI.HUSK_IDLE:
			state = EnemyAI.HUSK_CHASE


func is_dead() -> bool:
	return state == EnemyAI.HUSK_DEAD or stats.hp <= 0.0


func is_token_eligible() -> bool:
	return awake and not is_dead() and _stagger_left <= 0.0


func apply_hitstop(duration: float) -> void:
	if is_finite(duration) and duration > 0.0:
		_hitstop_left = maxf(_hitstop_left, duration)


func is_in_hitstop() -> bool:
	return _hitstop_left > 0.0


func take_hit(event: Dictionary) -> void:
	if is_dead():
		return
	wake()
	var dmg: float = float(event.get("dmg", 0.0))
	var killed: bool = stats.damage(dmg)
	var kb: Variant = event.get("knockback", Vector2.ZERO)
	if kb is Vector2:
		var kb_v: Vector2 = kb as Vector2
		if kb_v.is_finite() and kb_v.length_squared() > 0.0:
			_knockback = kb_v
	var hs: float = float(event.get("hitstop", 0.0))
	if hs > 0.0:
		apply_hitstop(hs)

	var is_res: bool = bool(event.get("resonance", false))
	var is_ecl: bool = bool(event.get("eclipse", false))
	var elem: StringName = event.get("element", Arsenal.STYLE_EMBER) as StringName
	var col: Color = _GOLD_FLASH if (is_res or is_ecl) else (_EMBER_FLASH if elem == Arsenal.STYLE_EMBER else _MOON_FLASH)
	_flash(col, 0.18)
	_update_label()

	if killed:
		_die()


func apply_flare(push: Vector2, blind: float) -> void:
	if is_dead():
		return
	wake()
	_knockback = push
	_stagger_left = maxf(_stagger_left, blind)
	_grab_t = 0.0
	_flash(_GOLD_FLASH, 0.25)


func step_ai(
	delta: float,
	player: PlayerController,
	forms: FormRunner,
	has_token: bool = true,
	time_scale: float = 1.0,
	water_scale: float = 1.0,
	speed_mult: float = 1.0,
	damage_mult: float = 1.0,
) -> void:
	if is_dead() or not is_instance_valid(player):
		return
	if _hitstop_left > 0.0:
		_hitstop_left = maxf(0.0, _hitstop_left - CombatFeel.unscaled_dt(delta))
		if _nav_agent != null:
			_nav_agent.stop()
		return

	var ts: float = clampf(time_scale, 0.05, 4.0) if is_finite(time_scale) else 1.0
	var ws: float = clampf(water_scale, 0.25, 2.0) if is_finite(water_scale) else 1.0
	var sm: float = clampf(speed_mult, 0.25, 2.5) if is_finite(speed_mult) else 1.0
	var dm: float = clampf(damage_mult, 0.25, 3.0) if is_finite(damage_mult) else 1.0
	var move_scale: float = ws * sm
	var eff_dt: float = delta * ts

	if _stagger_left > 0.0:
		_stagger_left = maxf(0.0, _stagger_left - eff_dt)
	if _grab_cd > 0.0:
		_grab_cd = maxf(0.0, _grab_cd - eff_dt)
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - eff_dt)
		if _flash_left <= 0.0:
			_apply_state_color()

	var to_player := Vector2(
		player.global_position.x - global_position.x,
		player.global_position.z - global_position.z,
	)
	var dist: float = to_player.length()
	var dodging: bool = player.is_dodging()

	var prev_state: StringName = state
	if prev_state == EnemyAI.HUSK_GRAB:
		_grab_t += eff_dt

	var next_state: StringName = EnemyAI.husk_next(prev_state, {
		"hp": stats.hp,
		"staggered": _stagger_left > 0.0,
		"dist": dist,
		"player_dodging": dodging,
		"grab_ready": _grab_cd <= 0.0 and has_token,
		"t": _grab_t,
	})
	if next_state != EnemyAI.HUSK_IDLE:
		awake = true

	if prev_state == EnemyAI.HUSK_GRAB and next_state != EnemyAI.HUSK_GRAB:
		var completed: bool = (
			next_state == EnemyAI.HUSK_CHASE
			and not dodging
			and _grab_t >= Tuning.HUSK_GRAB_TIME
			and dist <= Tuning.HUSK_GRAB_RANGE * 1.5
		)
		_grab_t = 0.0
		_grab_cd = _GRAB_COOLDOWN
		if completed:
			var grab_dmg: float = Tuning.HUSK_GRAB_DMG * dm
			if forms != null:
				var res: Dictionary = forms.resolve_incoming_attack(grab_dmg, false, self, player.sim_time)
				if res.get("outcome", &"") == &"parry":
					_stagger_left = maxf(_stagger_left, float(res.get("stagger", Tuning.MOON_GUARD_STAGGER_TIME)))
					next_state = EnemyAI.HUSK_STAGGER
				else:
					var taken: float = float(res.get("damage_taken", 0.0))
					if taken > 0.0:
						player.stats.damage(taken)
			else:
				player.stats.damage(grab_dmg)
	elif next_state == EnemyAI.HUSK_GRAB and prev_state != EnemyAI.HUSK_GRAB:
		_grab_t = 0.0

	state = next_state
	if _flash_left <= 0.0 and prev_state != state:
		_apply_state_color()

	var move_xz := Vector2.ZERO
	var used_nav: bool = false
	if state == EnemyAI.HUSK_CHASE and dist > 0.05:
		var dir: Vector2 = to_player / dist
		if has_token or dist > Tuning.HUSK_CIRCLE_MAX:
			var chase_speed: float = Tuning.HUSK_SPEED * move_scale
			if _nav_agent != null and _nav_agent.has_active_nav() and dist > Tuning.HUSK_GRAB_RANGE * 1.2:
				move_xz = _nav_agent.steer(global_position, player.global_position, dir, chase_speed, eff_dt, ts)
				used_nav = true
			else:
				move_xz = dir * chase_speed
		else:
			var strafe_sign: float = 1.0 if (get_instance_id() & 1) == 0 else -1.0
			var orbit: Vector2 = Vector2(-dir.y, dir.x) * strafe_sign
			if dist < Tuning.HUSK_CIRCLE_MIN:
				orbit = (orbit - dir * 0.45).normalized()
			move_xz = orbit * (Tuning.HUSK_SPEED * Tuning.HUSK_CIRCLE_SPEED_SCALE * move_scale)
		var face_vec: Vector2 = move_xz.normalized() if move_xz.length_squared() > 0.04 else dir
		_face_dir(face_vec, eff_dt)
	elif state == EnemyAI.HUSK_GRAB and dist > 0.05:
		var dir: Vector2 = to_player / dist
		# Cling slightly faster than grabbed walk speed so only dodge, movement Forms, parry, or Flare break the hold.
		if dist > _GRAB_CLING_DIST:
			move_xz = dir * (_GRAB_CLING_SPEED * move_scale)
		_face_dir(dir, eff_dt)

	if not used_nav and _nav_agent != null:
		_nav_agent.stop()

	_knockback = _knockback.lerp(Vector2.ZERO, 1.0 - exp(-6.0 * eff_dt))
	if not is_on_floor():
		_vy -= Tuning.PLAYER_GRAVITY * eff_dt
	else:
		_vy = 0.0
	velocity = Vector3((move_xz.x + _knockback.x) * ts, _vy * ts, (move_xz.y + _knockback.y) * ts)
	move_and_slide()
	_vy = 0.0 if is_on_floor() else (velocity.y / ts)


func _face_dir(dir: Vector2, delta: float) -> void:
	if _visual == null:
		return
	var target_yaw: float = atan2(-dir.x, -dir.y)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-10.0 * delta))


func _flash(col: Color, duration: float) -> void:
	_flash_left = duration
	if not _cel_mats.is_empty():
		CelMaterials.set_flash(_cel_mats, col, 0.92, 1.8)
	elif _body_mat != null:
		_body_mat.albedo_color = col
		_body_mat.emission_enabled = true
		_body_mat.emission = col
		_body_mat.emission_energy_multiplier = 1.6


func _apply_state_color() -> void:
	if not _cel_mats.is_empty():
		if state == EnemyAI.HUSK_GRAB:
			CelMaterials.set_flash(_cel_mats, _GRAB_COLOR, 0.55, 1.1)
		else:
			CelMaterials.clear_flash(_cel_mats)
		return
	if _body_mat == null:
		return
	if state == EnemyAI.HUSK_GRAB:
		_body_mat.albedo_color = _GRAB_COLOR
		_body_mat.emission_enabled = true
		_body_mat.emission = _GRAB_COLOR
		_body_mat.emission_energy_multiplier = 1.1
	else:
		_body_mat.albedo_color = _IDLE_COLOR
		_body_mat.emission_enabled = false


func _update_label() -> void:
	if _label != null:
		_label.text = "Husk %d" % [int(ceilf(stats.hp))]


func _die() -> void:
	if _dead:
		return
	_dead = true
	state = EnemyAI.HUSK_DEAD
	if _nav_agent != null:
		_nav_agent.disable()
	remove_from_group(&"combat_target")
	remove_from_group(&"enemy")
	collision_layer = 0
	collision_mask = 0
	defeated.emit(self)
	queue_free()
