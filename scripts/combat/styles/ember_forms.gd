class_name EmberForms
extends RefCounted
## Ember Style Forms: F2 charged orb, F3 fire dash, Ember Realm tick.
## FormRunner owns input, combo, Spirit, and the shared hit/VFX helpers used here.

var charging: bool = false

var _r: FormRunner
var _charge_time: float = 0.0
var _charge_mesh: MeshInstance3D


func _init(runner: FormRunner) -> void:
	_r = runner


func build_vfx() -> void:
	_charge_mesh = MeshInstance3D.new()
	var charge_sphere := SphereMesh.new()
	charge_sphere.radius = 0.5
	charge_sphere.height = 1.0
	_charge_mesh.mesh = charge_sphere
	_charge_mesh.material_override = _r._make_vfx_material(FormRunner._EMBER_COLOR)
	_charge_mesh.visible = false
	_r.add_child(_charge_mesh)


func cancel_charge() -> void:
	charging = false
	_charge_time = 0.0
	if _charge_mesh != null:
		_charge_mesh.visible = false


func form2(delta: float, now: float) -> void:
	var player: PlayerController = _r._player
	var arsenal: Arsenal = _r.arsenal
	if Input.is_action_pressed(InputActions.FORM2):
		if not charging:
			if arsenal.cooldown_left(2, now) > 0.0:
				return
			if not player.stats.infinite_spirit and player.stats.spirit < arsenal.form_cost(Arsenal.STYLE_EMBER, 2):
				if Input.is_action_just_pressed(InputActions.FORM2):
					_r.spirit_refused.emit()
				return
			charging = true
			_charge_time = 0.0
		_charge_time = minf(Tuning.EMBER_F2_MAX_CHARGE, _charge_time + delta)
		if _charge_mesh != null:
			_charge_mesh.visible = true
			var s: float = lerpf(0.25, 0.65, _charge_time / Tuning.EMBER_F2_MAX_CHARGE)
			_charge_mesh.scale = Vector3.ONE * s
			_charge_mesh.position = Vector3(player.facing.x * 1.1, 1.15, player.facing.y * 1.1)
	elif charging:
		var held_time: float = _charge_time
		cancel_charge()
		if held_time < Tuning.EMBER_F2_MIN_CHARGE:
			return
		if arsenal.cooldown_left(2, now) > 0.0:
			return
		if not arsenal.try_form(2, now, player.stats):
			_r.spirit_refused.emit()
			return
		var charge_ratio: float = clampf(
			(held_time - Tuning.EMBER_F2_MIN_CHARGE) / (Tuning.EMBER_F2_MAX_CHARGE - Tuning.EMBER_F2_MIN_CHARGE),
			0.0,
			1.0,
		)
		var orb_dmg: float = lerpf(Tuning.EMBER_F2_DMG_MIN, Tuning.EMBER_F2_DMG_MAX, charge_ratio)
		var aim: Vector2 = player.facing.normalized()
		_r.form_cast.emit(Arsenal.STYLE_EMBER, 2)
		var orb_radius: float = Tuning.EMBER_F2_RADIUS + (Tuning.LAST_LIGHT_EMBER_F2_BONUS_R if _r._is_last_light() else 0.0)
		_r._spawn_projectile(
			player.global_position + Vector3(aim.x * 1.1, 1.15, aim.y * 1.1),
			Vector3(aim.x, 0.0, aim.y) * Tuning.EMBER_F2_SPEED,
			orb_dmg,
			orb_radius,
			Arsenal.STYLE_EMBER,
			false,
		)


func form3(dir: Vector2) -> void:
	var player: PlayerController = _r._player
	player.dash_to(dir, Tuning.EMBER_F3_DIST, Tuning.EMBER_F3_TIME)
	_r._spawn_particle_burst(player.global_position + Vector3(0.0, 0.7, 0.0), FormRunner._EMBER_COLOR, 12, 4.6, 0.28)
	_r._start_trail(Arsenal.STYLE_EMBER, Tuning.EMBER_F3_TIME)


func realm_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _r._player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg <= 0.0:
		return 0
	var r_sq: float = radius * radius
	var hit_count: int = 0
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	for t: Node3D in _r._get_combat_targets():
		if not _r._is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		if dx * dx + dz * dz <= r_sq:
			if _r._apply_hit(t, tick_dmg, Arsenal.STYLE_EMBER, now, dot_opts):
				hit_count += 1
	return hit_count
