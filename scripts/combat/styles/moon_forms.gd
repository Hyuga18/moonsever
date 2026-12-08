class_name MoonForms
extends RefCounted
## Moonlight Style Forms: F1 combo-2 crescent wave, F2 guard/parry/reflect, F3 blink.
## FormRunner owns input, combo, Spirit, and the shared hit/VFX helpers used here.

const _WAVE_HALF_WIDTH: float = 1.2

var guarding: bool = false
var guard_start: float = -100.0

var _r: FormRunner
var _guard_mesh: MeshInstance3D


func _init(runner: FormRunner) -> void:
	_r = runner


func build_vfx() -> void:
	_guard_mesh = MeshInstance3D.new()
	var guard_cyl := CylinderMesh.new()
	guard_cyl.top_radius = 1.05
	guard_cyl.bottom_radius = 1.05
	guard_cyl.height = 1.6
	_guard_mesh.mesh = guard_cyl
	_guard_mesh.position = Vector3(0.0, 0.95, 0.0)
	_guard_mesh.material_override = _r._make_vfx_material(Color(0.58, 0.78, 1.0, 0.32))
	_guard_mesh.visible = false
	_r.add_child(_guard_mesh)


func start_guard(now: float) -> void:
	guarding = true
	guard_start = now


func stop_guard() -> void:
	guarding = false
	if _guard_mesh != null:
		_guard_mesh.visible = false


func form2(now: float) -> void:
	if Input.is_action_pressed(InputActions.FORM2):
		if not guarding:
			start_guard(now)
			_r.form_cast.emit(Arsenal.STYLE_MOON, 2)
		if _guard_mesh != null:
			_guard_mesh.visible = true
			var mat: StandardMaterial3D = _guard_mesh.material_override as StandardMaterial3D
			if mat != null:
				var is_parry: bool = Arsenal.guard_result(now - guard_start) == &"parry"
				var guard_rgb: Color = FormRunner._GOLD_COLOR if is_parry else FormRunner._MOON_COLOR
				mat.albedo_color = Color(guard_rgb.r, guard_rgb.g, guard_rgb.b, 0.32)
				mat.emission = Color(guard_rgb.r, guard_rgb.g, guard_rgb.b, 1.0)
	elif guarding:
		stop_guard()


## Resolves an attack that lands while the Moon guard is up (parry, reflect, block, guard break).
func resolve_guarded_attack(incoming_dmg: float, is_projectile: bool, shooter: Node3D, now: float) -> Dictionary:
	var player: PlayerController = _r._player
	var res: StringName = Arsenal.guard_result(now - guard_start)
	if res == &"parry":
		_r._spawn_box_vfx(player.global_position + Vector3(0.0, 1.1, 0.0), Vector3(1.8, 1.8, 0.2), FormRunner._GOLD_COLOR, 0.18, player.facing)
		_r._spawn_particle_burst(player.global_position + Vector3(0.0, 1.1, 0.0), FormRunner._GOLD_COLOR, 14, 5.8, 0.28)
		if is_projectile:
			var spawn_pos: Vector3 = player.global_position + Vector3(0.0, 1.1, 0.0)
			var aim_3d := Vector3(player.facing.x, 0.0, player.facing.y)
			var aim_target: Node3D = shooter
			if is_instance_valid(aim_target) and not aim_target.visible and aim_target.has_method(&"fallback_target"):
				aim_target = aim_target.call(&"fallback_target") as Node3D
			if is_instance_valid(aim_target) and aim_target.visible:
				var to_s: Vector3 = (aim_target.global_position + Vector3(0.0, 1.1, 0.0)) - spawn_pos
				if to_s.length_squared() > 0.001:
					aim_3d = to_s.normalized()
			_r._spawn_projectile(
				spawn_pos,
				aim_3d * Tuning.EMBER_F2_SPEED,
				incoming_dmg * Tuning.MOON_GUARD_REFLECT_MULT,
				FormRunner._ORB_HIT_RADIUS,
				Arsenal.STYLE_MOON,
				true,
			)
			_r.parry_landed.emit(true)
			_r.attack_resolved.emit(&"parry_reflect")
			return {"outcome": &"parry_reflect", "damage_taken": 0.0, "stagger": 0.0}
		_r.parry_landed.emit(false)
		_r.attack_resolved.emit(&"parry")
		return {"outcome": &"parry", "damage_taken": 0.0, "stagger": Tuning.MOON_GUARD_STAGGER_TIME}

	if player.stats.spend(Tuning.MOON_GUARD_BLOCK_COST):
		_r.attack_resolved.emit(&"block")
		return {
			"outcome": &"block",
			"damage_taken": incoming_dmg * (1.0 - Tuning.MOON_GUARD_BLOCK_REDUCE),
			"stagger": 0.0,
		}
	_r.spirit_refused.emit()
	stop_guard()
	_r.attack_resolved.emit(&"guard_break")
	return {"outcome": &"guard_break", "damage_taken": incoming_dmg, "stagger": 0.0}


func fire_wave(targets: Array[Node3D], is_res: bool, now: float, hit_ids: Dictionary) -> bool:
	var player: PlayerController = _r._player
	var origin := Vector2(player.global_position.x, player.global_position.z)
	var dir: Vector2 = player.facing.normalized()
	var wave_mid: Vector3 = player.global_position + Vector3(dir.x * (Tuning.MOON_F1_WAVE_LEN * 0.5), 1.0, dir.y * (Tuning.MOON_F1_WAVE_LEN * 0.5))
	var col: Color = FormRunner._GOLD_COLOR if is_res else FormRunner._MOON_COLOR
	_r._spawn_box_vfx(wave_mid, Vector3(1.4, 0.12, Tuning.MOON_F1_WAVE_LEN), col, 0.22, dir)
	_r._spawn_particle_burst(player.global_position + Vector3(dir.x * 2.0, 1.0, dir.y * 2.0), col, 10, 5.2, 0.24)

	var landed: bool = false
	for t: Node3D in targets:
		if not _r._is_live_target(t):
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
			if _r._apply_hit(t, Tuning.MOON_F1_WAVE_DMG, Arsenal.STYLE_MOON, now, {"res": is_res, "heavy": true}):
				landed = true
				hit_ids[tid] = true
	return landed


func form3(dir: Vector2) -> void:
	var player: PlayerController = _r._player
	_r._spawn_box_vfx(player.global_position + Vector3(0.0, 0.9, 0.0), Vector3(0.7, 1.6, 0.7), FormRunner._MOON_COLOR, 0.2, dir)
	_r._spawn_particle_burst(player.global_position + Vector3(0.0, 0.9, 0.0), FormRunner._MOON_COLOR, 10, 4.4, 0.24)
	player.blink_to(dir, Tuning.MOON_F3_DIST)
	_r._spawn_box_vfx(player.global_position + Vector3(0.0, 0.9, 0.0), Vector3(0.9, 1.6, 0.9), FormRunner._GOLD_COLOR, 0.16, dir)
	_r._spawn_particle_burst(player.global_position + Vector3(0.0, 0.9, 0.0), FormRunner._GOLD_COLOR, 10, 4.8, 0.24)
