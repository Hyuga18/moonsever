class_name RealmController
extends RefCounted
## Drives Realm activation, the Matron Realm Clash, per-Style Realm ticks, and the Realm dome
## visual for the live run. RealmState holds the rules; this applies them to the scene.

var visual: Node3D

var _realm: RealmState
var _night: NightState
var _player: PlayerController
var _forms: FormRunner
var _matron: MatronBoss
var _sfx: SfxPlayer
var _element_impact_fn: Callable
var _wall_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D


func setup(
	realm: RealmState,
	night: NightState,
	player: PlayerController,
	forms: FormRunner,
	matron: MatronBoss,
	sfx: SfxPlayer,
	element_impact_fn: Callable,
) -> void:
	_realm = realm
	_night = night
	_player = player
	_forms = forms
	_matron = matron
	_sfx = sfx
	_element_impact_fn = element_impact_fn


func on_matron_empty_house_entered() -> void:
	var opened_prompt: bool = _realm.begin_clash()
	sync_visual()
	if _sfx != null:
		_sfx.play(&"realm_open", 0.02, -2.5)
	if _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(0.22)
	if _matron != null:
		if opened_prompt:
			_matron.clash_paused = true
		else:
			_matron.apply_clash_result(false)


func try_activate() -> bool:
	if _player == null or _forms == null or _night.outcome != NightState.OUTCOME_RUNNING:
		return false
	var center := Vector2(_player.global_position.x, _player.global_position.z)
	if not _realm.activate(_forms.arsenal.active, center):
		return false
	if _realm.active_style == Arsenal.STYLE_FROST:
		_element_impact_fn.call(Arsenal.STYLE_FROST, _player.global_position, Tuning.REALM_RADIUS)
	sync_visual()
	if _sfx != null:
		_sfx.play(&"realm_open", 0.03, -3.0)
	if _player.camera_rig != null:
		_player.camera_rig.add_shake(0.16)
	return true


func press_clash_input() -> StringName:
	var res: StringName = _realm.press_clash()
	if res == RealmState.CLASH_WON or res == RealmState.CLASH_LOST:
		_finish_clash(res == RealmState.CLASH_WON)
	return res


## Clears any running or just-resolved Clash once the night is decided (boss down or player dead).
func abort_clash() -> void:
	if not (_realm.is_clash_in_progress() or _realm.clash_feedback_left > 0.0):
		return
	_realm.clash_state = RealmState.CLASH_IDLE
	_realm.clash_timer = 0.0
	_realm.clash_feedback_left = 0.0
	_realm.clash_last_result = &""
	if _matron != null:
		_matron.clash_paused = false


func _finish_clash(won: bool) -> void:
	if _matron != null:
		_matron.apply_clash_result(won)
	if _sfx != null:
		_sfx.play(&"parry" if won else &"impact", 0.02, -2.0)
	if _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(0.26 if won else 0.14)


func step(delta: float) -> void:
	if _realm.is_clash_in_progress():
		if Input.is_action_just_pressed(InputActions.REALM):
			press_clash_input()
		if _realm.is_clash_in_progress():
			var timed_out: StringName = _realm.tick_clash(CombatFeel.unscaled_dt(delta))
			if timed_out == RealmState.CLASH_LOST:
				_finish_clash(false)
	elif Input.is_action_just_pressed(InputActions.REALM):
		try_activate()

	var tick_style: StringName = _realm.active_style
	var tick_center: Vector2 = _realm.center_xz
	var realm_ticks: int = _realm.tick(delta)
	if realm_ticks > 0 and tick_style != &"" and _forms != null and _player != null:
		var prev_phase: StringName = _matron.brain.phase if _matron != null else &""
		for _t: int in range(realm_ticks):
			if tick_style == Arsenal.STYLE_EMBER:
				var tick_dmg: float = Tuning.REALM_EMBER_DPS * Tuning.REALM_EMBER_TICK
				_forms.apply_realm_ember_tick(tick_center, Tuning.REALM_RADIUS, tick_dmg, _player.sim_time)
			elif tick_style == Arsenal.STYLE_STORM:
				_forms.apply_realm_storm_tick(tick_center, Tuning.REALM_RADIUS, Tuning.REALM_STORM_DMG, _player.sim_time)
			elif tick_style == Arsenal.STYLE_FROST:
				_forms.apply_realm_frost_tick(tick_center, Tuning.REALM_RADIUS, Tuning.REALM_FROST_DMG, _player.sim_time)
			if _matron != null and _matron.brain.phase != prev_phase and _matron.brain.phase == MatronBrain.PHASE_EMPTY_HOUSE:
				break
	sync_visual()


func build_visual(parent: Node3D) -> void:
	visual = Node3D.new()
	visual.name = "RealmDome"
	visual.visible = false
	parent.add_child(visual)

	var wall := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = Tuning.REALM_RADIUS
	cyl.bottom_radius = Tuning.REALM_RADIUS
	cyl.height = 5.2
	cyl.radial_segments = 32
	cyl.cap_top = false
	cyl.cap_bottom = false
	wall.mesh = cyl
	wall.position = Vector3(0.0, 2.6, 0.0)
	_wall_mat = StandardMaterial3D.new()
	_wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall_mat.emission_enabled = true
	_wall_mat.emission_energy_multiplier = 1.4
	wall.material_override = _wall_mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(wall)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = Tuning.REALM_RADIUS - 0.28
	torus.outer_radius = Tuning.REALM_RADIUS + 0.12
	torus.rings = 40
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.18, 0.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.emission_enabled = true
	_ring_mat.emission_energy_multiplier = 2.4
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(ring)


func sync_visual() -> void:
	if visual == null:
		return
	var active: bool = _realm.is_active()
	visual.visible = active
	if not active:
		return
	var gy: float = YugureField.height_at(_realm.center_xz.x, _realm.center_xz.y)
	visual.global_position = Vector3(_realm.center_xz.x, gy, _realm.center_xz.y)
	var fade: float = clampf(_realm.active_left / 1.0, 0.2, 1.0)
	var base_col: Color = Arsenal.style_color(_realm.active_style)
	var col := Color(base_col.r, base_col.g, base_col.b, 1.0)
	if _wall_mat != null:
		_wall_mat.albedo_color = Color(col.r, col.g, col.b, 0.12 * fade)
		_wall_mat.emission = col
	if _ring_mat != null:
		_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.85 * fade)
		_ring_mat.emission = col
