class_name WailerEnemy
extends CharacterBody3D

signal defeated(actor: Node3D)

const _IDLE_COLOR := Color(0.09, 0.10, 0.19, 1.0)
const _EMBER_FLASH := Color(0.96, 0.45, 0.16, 1.0)
const _MOON_FLASH := Color(0.58, 0.78, 1.0, 1.0)
const _GOLD_FLASH := Color(1.0, 0.88, 0.45, 1.0)
# Pale cyan telegraph per MS-36 so casts stay legible against the red Blight moon.
const _TELEGRAPH_COLOR := Color(0.55, 0.96, 1.0, 0.85)
const _MOVE_SPEED: float = 3.6

var stats: CombatStats = CombatStats.new(Tuning.WAILER_HP, Tuning.WAILER_HP, 0.0)
var state: StringName = EnemyAI.WAILER_IDLE
var awake: bool = false

var _cast_t: float = 0.0
var _dead: bool = false
var _cd_left: float = 0.0
var _blind_left: float = 0.0
var _flash_left: float = 0.0
var _hitstop_left: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _vy: float = 0.0
var _body_mat: StandardMaterial3D
var _cel_mats: Array[ShaderMaterial] = []

@onready var _visual: Node3D = $Visual
@onready var _body_mesh: MeshInstance3D = $Visual/Body
@onready var _telegraph: MeshInstance3D = $TelegraphMesh
@onready var _label: Label3D = $Label3D
@onready var _nav_agent: EnemyNavAgent = get_node_or_null("NavAgent") as EnemyNavAgent


func _ready() -> void:
	collision_layer = Tuning.LAYER_ENEMY
	collision_mask = Tuning.LAYER_WORLD | Tuning.LAYER_PLAYER | Tuning.LAYER_ENEMY
	add_to_group(&"combat_target")
	add_to_group(&"enemy")
	if _visual != null:
		_cel_mats = CelMaterials.replace_with_model(_visual, CelMaterials.MODEL_WAILER, "WailerModel", [], 0.020, true, false)
	if _cel_mats.is_empty() and _body_mesh != null:
		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = _IDLE_COLOR
		_body_mat.roughness = 0.85
		_body_mesh.material_override = _body_mat
	if _telegraph != null:
		var t_mat := StandardMaterial3D.new()
		t_mat.albedo_color = _TELEGRAPH_COLOR
		t_mat.emission_enabled = true
		t_mat.emission = Color(_TELEGRAPH_COLOR.r, _TELEGRAPH_COLOR.g, _TELEGRAPH_COLOR.b, 1.0)
		t_mat.emission_energy_multiplier = 2.6
		t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_telegraph.material_override = t_mat
		_telegraph.visible = false
	if _visual != null:
		_visual.visible = false
	if _label != null:
		_label.visible = false
	_update_label()


func wake() -> void:
	if not is_dead():
		awake = true
		if state == EnemyAI.WAILER_IDLE:
			state = EnemyAI.WAILER_REPOSITION


func is_revealed() -> bool:
	return _visual != null and _visual.visible


func is_dead() -> bool:
	return state == EnemyAI.WAILER_DEAD or stats.hp <= 0.0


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
	_flash(col, 0.22)
	_update_label()

	if killed:
		_die()


func apply_flare(push: Vector2, blind: float) -> void:
	if is_dead():
		return
	wake()
	_knockback = push
	_blind_left = maxf(_blind_left, blind)
	_cast_t = 0.0
	if _telegraph != null:
		_telegraph.visible = false
	_flash(_GOLD_FLASH, 0.25)


func step_ai(
	delta: float,
	player: PlayerController,
	in_light: bool,
	spawner: EnemySpawner,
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

	if _blind_left > 0.0:
		_blind_left = maxf(0.0, _blind_left - eff_dt)
	if _cd_left > 0.0:
		_cd_left = maxf(0.0, _cd_left - eff_dt)
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - eff_dt)
		if _flash_left <= 0.0:
			if not _cel_mats.is_empty():
				CelMaterials.clear_flash(_cel_mats)
			elif _body_mat != null:
				_body_mat.albedo_color = _IDLE_COLOR
				_body_mat.emission_enabled = false

	# Keep root node visible so reflected shots and waves hit in the dark; toggle only the visual mesh.
	var show_mesh: bool = in_light or _flash_left > 0.0
	if _visual != null:
		_visual.visible = show_mesh
	if _label != null:
		_label.visible = show_mesh

	var to_player := Vector2(
		player.global_position.x - global_position.x,
		player.global_position.z - global_position.z,
	)
	var dist: float = to_player.length()

	var prev_state: StringName = state
	if prev_state == EnemyAI.WAILER_CAST:
		_cast_t += eff_dt

	var next_state: StringName = EnemyAI.wailer_next(prev_state, {
		"hp": stats.hp,
		"blinded": _blind_left > 0.0,
		"dist": dist,
		"in_light": in_light,
		"awake": awake,
		"cast_t": _cast_t,
		"cd_ready": _cd_left <= 0.0,
	})
	if next_state != EnemyAI.WAILER_IDLE:
		awake = true

	if prev_state == EnemyAI.WAILER_CAST and next_state == EnemyAI.WAILER_IDLE and _cast_t >= Tuning.WAILER_CAST_TIME:
		_cast_t = 0.0
		_cd_left = Tuning.WAILER_CD
		if spawner != null:
			# Spawn inside the Wailer's capsule and aim in 3D so shots follow slopes and never skip past thin walls.
			var shot_origin: Vector3 = global_position + Vector3(0.0, 1.3, 0.0)
			var target_pos: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
			spawner.spawn_wailer_projectile(self, shot_origin, target_pos - shot_origin, Tuning.WAILER_SHOT_DMG * dm)
	elif next_state != EnemyAI.WAILER_CAST or prev_state != EnemyAI.WAILER_CAST:
		_cast_t = 0.0
		if next_state == EnemyAI.WAILER_CAST and prev_state != EnemyAI.WAILER_CAST and spawner != null:
			spawner.notify_wailer_cast(global_position)

	state = next_state
	if _telegraph != null:
		_telegraph.visible = (state == EnemyAI.WAILER_CAST)
		if _telegraph.visible:
			var frac: float = clampf(_cast_t / Tuning.WAILER_CAST_TIME, 0.0, 1.0)
			_telegraph.scale = Vector3.ONE * lerpf(0.18, 0.78, frac)

	var move_xz := Vector2.ZERO
	var used_nav: bool = false
	if dist > 0.05:
		var dir: Vector2 = to_player / dist
		if state == EnemyAI.WAILER_REPOSITION:
			var move_speed: float = _MOVE_SPEED * move_scale
			if in_light or dist < Tuning.WAILER_KEEP_MIN:
				if _nav_agent != null and _nav_agent.has_active_nav():
					var limit: float = YugureLayout.FIELD_HALF - 4.0
					var rx: float = clampf(global_position.x - dir.x * 8.0, -limit, limit)
					var rz: float = clampf(global_position.z - dir.y * 8.0, -limit, limit)
					var retreat_goal := Vector3(rx, YugureLayout.height_at(rx, rz), rz)
					move_xz = _nav_agent.steer(global_position, retreat_goal, -dir, move_speed, eff_dt, ts)
					used_nav = true
				else:
					move_xz = -dir * move_speed
			elif dist > Tuning.WAILER_KEEP_MAX:
				if _nav_agent != null and _nav_agent.has_active_nav():
					move_xz = _nav_agent.steer(global_position, player.global_position, dir, move_speed, eff_dt, ts)
					used_nav = true
				else:
					move_xz = dir * move_speed
		if state == EnemyAI.WAILER_REPOSITION or state == EnemyAI.WAILER_CAST:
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
		CelMaterials.set_flash(_cel_mats, col, 0.92, 1.9)
	elif _body_mat != null:
		_body_mat.albedo_color = col
		_body_mat.emission_enabled = true
		_body_mat.emission = col
		_body_mat.emission_energy_multiplier = 1.8
	if _visual != null:
		_visual.visible = true
	if _label != null:
		_label.visible = true


func _update_label() -> void:
	if _label != null:
		_label.text = "Wailer %d" % [int(ceilf(stats.hp))]


func _die() -> void:
	if _dead:
		return
	_dead = true
	state = EnemyAI.WAILER_DEAD
	if _nav_agent != null:
		_nav_agent.disable()
	if _telegraph != null:
		_telegraph.visible = false
	remove_from_group(&"combat_target")
	remove_from_group(&"enemy")
	collision_layer = 0
	collision_mask = 0
	defeated.emit(self)
	queue_free()
