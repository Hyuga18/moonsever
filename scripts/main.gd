extends Node3D

@onready var _sky_controller: SkyController = $SkyController
@onready var _controls_menu: ControlsMenu = $ControlsMenu
@onready var _hud: HudOverlay = $Hud
@onready var _field: YugureField = $Field
@onready var _player: PlayerController = $Player
@onready var _enemy_spawner: EnemySpawner = $EnemySpawner
@onready var _matron: MatronBoss = $Matron

const _INITIAL_RUN_SEED: int = 104729
const _SANDBOX_HUSK_DIST: float = 6.0
const _SANDBOX_WAILER_DIST: float = 7.0
const _SANDBOX_SPAWN_MARGIN: float = 4.0
const _SANDBOX_MIN_CLEARANCE: float = 2.5
const _SANDBOX_LATERAL_OFFSETS: Array[float] = [0.0, -2.2, 2.2, -3.8, 3.8]

var night: NightState = NightState.new()
var sandbox: SandboxState = SandboxState.new()
var run_seed: int = _INITIAL_RUN_SEED

var _forms: FormRunner
var _lantern: LanternController
var _sfx: SfxPlayer
var _sandbox_spawn_seq: int = 0
var _time_since_combat: float = 0.0
var _last_player_hp: float = Tuning.PLAYER_HP
var _settings_path: String = CombatFeel.SETTINGS_PATH


func _ready() -> void:
	_sfx = SfxPlayer.new()
	_sfx.name = "Sfx"
	add_child(_sfx)

	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)
	var resonance_mult: float = CombatFeel.load_resonance_mult(_settings_path)

	if _player != null:
		_forms = _player.get_node_or_null("FormRunner") as FormRunner
		_lantern = _player.get_node_or_null("Lantern") as LanternController
		if _forms != null:
			_forms.resonance_window_mult = resonance_mult
			_forms.area_impact.connect(_on_area_impact)
			_forms.hit_landed.connect(_on_player_hit_landed)
			_forms.swing_started.connect(_on_player_swing_started)
			_forms.resonance_window_opened.connect(_on_resonance_window_opened)
			_forms.parry_landed.connect(_on_parry_landed)
			_forms.attack_resolved.connect(_on_attack_resolved)
			if _hud != null:
				_forms.spirit_refused.connect(_hud.flash_spirit_refused)
		if _lantern != null:
			_lantern.area_impact.connect(_on_area_impact)

	if _enemy_spawner != null:
		_enemy_spawner.wailer_cast_started.connect(_on_wailer_cast_started)

	if _controls_menu != null:
		_controls_menu.setup(bindings)
		_controls_menu.set_resonance_mult(resonance_mult)
		_controls_menu.resonance_window_changed.connect(_on_resonance_window_changed)
		_controls_menu.sandbox_flag_toggled.connect(_on_sandbox_flag_toggled)
		_controls_menu.sandbox_all_toggled.connect(_on_sandbox_all_toggled)
		_controls_menu.sandbox_action_requested.connect(_on_sandbox_action_requested)
		_controls_menu.menu_closed.connect(_on_menu_closed)
		if _hud != null:
			_controls_menu.bindings_changed.connect(_hud.update_bindings)

	if _hud != null:
		_hud.update_bindings(bindings)
		_hud.retry_requested.connect(_on_retry_requested)

	if _matron != null:
		_matron.woken.connect(_on_matron_woken)

	start_run(_INITIAL_RUN_SEED)


func start_run(seed_value: int) -> void:
	run_seed = seed_value
	_sandbox_spawn_seq = 0
	_time_since_combat = 0.0
	night.reset()
	get_tree().paused = false
	BindingsStore.release_all_actions()

	if _controls_menu != null:
		_controls_menu.pause_locked = false
		if _controls_menu.is_open():
			_controls_menu.close_menu()

	if _hud != null:
		_hud.hide_outcome()

	if _field != null:
		var layout: Dictionary = _field.build(run_seed)
		var spawn: Vector2 = layout["player_spawn"] as Vector2
		if _player != null:
			var spawn_3d := Vector3(spawn.x, YugureField.height_at(spawn.x, spawn.y) + 0.05, spawn.y)
			_player.reset_state(spawn_3d)
			if _forms != null:
				_forms.reset_state()
			if _lantern != null:
				_lantern.reset_state()
		if _enemy_spawner != null:
			_enemy_spawner.setup(_player, _forms, _lantern)
			_enemy_spawner.spawn_nests(_field.nest_points)
		if _matron != null:
			var sq: Dictionary = layout["boss_square"] as Dictionary
			var center: Vector2 = sq["center"] as Vector2
			_matron.global_position = Vector3(center.x, YugureField.height_at(center.x, center.y), center.y)
			_matron.setup(_player, _forms, _enemy_spawner, run_seed)

	if _sky_controller != null:
		_sky_controller.set_night_time(0.0)
	_apply_sandbox_state(true)
	if _player != null:
		_last_player_hp = _player.stats.hp

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if night.outcome != NightState.OUTCOME_RUNNING:
		return

	var was_awake: bool = night.boss_awake
	night.tick(delta)
	if night.boss_awake and not was_awake and _matron != null and not _matron.is_awake() and not _matron.is_defeated():
		_matron.wake()

	if _player != null:
		if _player.stats.hp < _last_player_hp - 0.001:
			_time_since_combat = 0.0
		else:
			_time_since_combat += delta
		CombatFeel.tick_regen(_player.stats, _time_since_combat, night.boss_awake, delta)
		_last_player_hp = _player.stats.hp

	var player_dead: bool = _player != null and not _player.stats.god_mode and _player.stats.hp <= 0.0
	var boss_defeated: bool = _matron != null and _matron.is_defeated()
	var prev_outcome: StringName = night.outcome
	night.resolve(player_dead, boss_defeated)

	if _sky_controller != null:
		var sky_t: float = 1.0 if night.outcome == NightState.OUTCOME_WON else night.t01()
		_sky_controller.set_night_time(sky_t)

	_sync_hud(delta)

	if prev_outcome == NightState.OUTCOME_RUNNING and night.outcome != NightState.OUTCOME_RUNNING:
		_present_end_screen()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		BindingsStore.release_all_actions()


func _on_area_impact(pos: Vector3, radius: float, impulse: float) -> void:
	if _field != null and _field.breakables != null:
		_field.breakables.hit_at(pos, radius, impulse)


func _on_player_swing_started(_element: StringName) -> void:
	if _sfx != null:
		_sfx.play(&"slash", 0.07, -6.0)


func _on_player_hit_landed(event: Dictionary) -> void:
	_time_since_combat = 0.0
	if bool(event.get("dot", false)):
		return
	var shake: float = float(event.get("shake", 0.0))
	if shake > 0.0 and _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(shake)
	if _sfx != null:
		if bool(event.get("eclipse", false)):
			_sfx.play(&"eclipse", 0.03, -2.5)
		else:
			_sfx.play(&"impact", 0.06, -4.0)


func _on_resonance_window_opened() -> void:
	if _sfx != null:
		_sfx.play(&"resonance", 0.02, -5.0)


func _on_parry_landed(_reflected: bool) -> void:
	_time_since_combat = 0.0
	var pw: Dictionary = CombatFeel.parry_weight()
	if _player != null:
		_player.apply_hitstop(float(pw["hitstop"]))
		if _player.camera_rig != null:
			_player.camera_rig.add_shake(float(pw["shake"]))
	if _sfx != null:
		_sfx.play(&"parry", 0.03, -2.0)


func _on_attack_resolved(_outcome: StringName) -> void:
	_time_since_combat = 0.0


func _on_wailer_cast_started(_pos: Vector3) -> void:
	if _sfx != null:
		_sfx.play(&"wailer_windup", 0.05, -5.0)


func _on_resonance_window_changed(mult: float) -> void:
	var snapped: float = CombatFeel.clamp_resonance_mult(mult)
	if _forms != null:
		_forms.resonance_window_mult = snapped
	var save_err: Error = CombatFeel.save_resonance_mult(snapped, _settings_path)
	if save_err != OK:
		push_warning("Main: failed to save settings to %s (err=%d)" % [_settings_path, save_err])


func _on_matron_woken() -> void:
	night.wake_boss()


func _on_retry_requested() -> void:
	var next_seed: int = int((run_seed * 1664525 + 1013904223) & 0x7fffffff)
	if next_seed == run_seed:
		next_seed += 1
	start_run(next_seed)


func _on_menu_closed() -> void:
	_sandbox_spawn_seq = 0


func _apply_sandbox_state(refill_active: bool) -> void:
	var stats: CombatStats = _player.stats if _player != null else null
	var arsenal: Arsenal = _forms.arsenal if _forms != null else null
	var rules: LanternRules = _lantern.rules if _lantern != null else null
	sandbox.apply_to(stats, arsenal, rules, night)
	if _player != null:
		_player.allow_dodge_cancel = sandbox.zero_cooldowns
	if refill_active:
		for key: StringName in SandboxState.KEYS:
			if sandbox.get_flag(key):
				_refill_sandbox_resource(key)
	if _controls_menu != null:
		_controls_menu.sync_sandbox(sandbox.to_dict())
	_sync_hud(0.0)


func _refill_sandbox_resource(key: StringName) -> void:
	if night.outcome != NightState.OUTCOME_RUNNING:
		return
	if key == SandboxState.KEY_UNLIMITED_SPIRIT and _player != null:
		_player.stats.spirit = Tuning.SPIRIT_MAX
	elif key == SandboxState.KEY_GOD_MODE and _player != null:
		_player.stats.hp = _player.stats.max_hp
		_last_player_hp = _player.stats.hp
	elif key == SandboxState.KEY_UNLIMITED_FLARE and _lantern != null:
		_lantern.rules.charges = Tuning.LANTERN_FLARE_CHARGES


func _on_sandbox_flag_toggled(key: StringName, enabled: bool) -> void:
	if not sandbox.set_flag(key, enabled):
		return
	if enabled:
		_refill_sandbox_resource(key)
	_apply_sandbox_state(false)
	if _controls_menu != null:
		_controls_menu.set_sandbox_status("%s: %s." % [
			SandboxState.display_label(key),
			"ON" if enabled else "OFF",
		])


func _on_sandbox_all_toggled(enabled: bool) -> void:
	sandbox.set_all(enabled)
	_apply_sandbox_state(enabled)
	if _controls_menu != null:
		_controls_menu.set_sandbox_status("All sandbox toggles ON." if enabled else "All sandbox toggles OFF.")


func _on_sandbox_action_requested(action: StringName) -> void:
	if action == ControlsMenu.SANDBOX_ACTION_RESET_RUN:
		_on_retry_requested()
		return
	if night.outcome != NightState.OUTCOME_RUNNING:
		return
	match action:
		ControlsMenu.SANDBOX_ACTION_WAKE_MATRON:
			if _matron == null:
				return
			if _matron.is_defeated():
				if _controls_menu != null:
					_controls_menu.set_sandbox_status("Matron defeated. Reset run first.")
			elif _matron.is_awake():
				if _controls_menu != null:
					_controls_menu.set_sandbox_status("Matron is already awake.")
			else:
				_matron.wake()
				_sync_hud(0.0)
				if _controls_menu != null:
					_controls_menu.set_sandbox_status("Matron awakened.")
		ControlsMenu.SANDBOX_ACTION_SPAWN_HUSK:
			if _enemy_spawner != null and _player != null:
				_enemy_spawner.spawn_husk_at(_sandbox_spawn_point(_SANDBOX_HUSK_DIST), true, false)
				if _controls_menu != null:
					_controls_menu.set_sandbox_status("Spawned awake Husk.")
		ControlsMenu.SANDBOX_ACTION_SPAWN_WAILER:
			if _enemy_spawner != null and _player != null:
				_enemy_spawner.spawn_wailer_at(_sandbox_spawn_point(_SANDBOX_WAILER_DIST), true)
				if _controls_menu != null:
					_controls_menu.set_sandbox_status("Spawned awake Wailer.")


func _sandbox_spawn_point(dist: float) -> Vector2:
	var dir: Vector2 = _player.facing.normalized() if _player.facing.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var right := Vector2(-dir.y, dir.x)
	var lateral: float = _SANDBOX_LATERAL_OFFSETS[_sandbox_spawn_seq % _SANDBOX_LATERAL_OFFSETS.size()]
	var radial_bump: float = float(_sandbox_spawn_seq / _SANDBOX_LATERAL_OFFSETS.size()) * 1.8
	_sandbox_spawn_seq += 1
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var limit: float = YugureField.FIELD_HALF - _SANDBOX_SPAWN_MARGIN
	var candidate: Vector2 = player_xz + dir * (dist + radial_bump) + right * lateral
	var clamped := Vector2(clampf(candidate.x, -limit, limit), clampf(candidate.y, -limit, limit))
	if clamped.distance_to(player_xz) < _SANDBOX_MIN_CLEARANCE:
		var flipped: Vector2 = player_xz - dir * (dist + radial_bump) + right * lateral
		clamped = Vector2(clampf(flipped.x, -limit, limit), clampf(flipped.y, -limit, limit))
	return clamped


func _present_end_screen() -> void:
	BindingsStore.release_all_actions()
	if _player != null:
		_player.restore_time_scale()
	if _controls_menu != null:
		_controls_menu.pause_locked = true
		if _controls_menu.is_open():
			_controls_menu.close_menu()
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud != null:
		var broken: int = _matron.brain.broken_mask_count() if _matron != null else 0
		_hud.show_outcome(night.outcome, night.t, broken)


func _sync_hud(delta: float) -> void:
	if _hud == null or _player == null:
		return
	var active_style: StringName = _forms.arsenal.active if _forms != null else Arsenal.STYLE_EMBER
	var now: float = _player.sim_time
	var cds: Array[float] = [0.0, 0.0, 0.0]
	var cd_maxs: Array[float] = [
		Tuning.EMBER_F1_SWING if active_style == Arsenal.STYLE_EMBER else Tuning.MOON_F1_SWING,
		Tuning.EMBER_F2_CD if active_style == Arsenal.STYLE_EMBER else 0.0,
		Tuning.EMBER_F3_CD if active_style == Arsenal.STYLE_EMBER else Tuning.MOON_F3_CD,
	]
	if _forms != null:
		cds[1] = _forms.arsenal.cooldown_left(2, now)
		cds[2] = _forms.arsenal.cooldown_left(3, now)

	_hud.update_state({
		"hp": _player.stats.hp,
		"max_hp": _player.stats.max_hp,
		"spirit": _player.stats.spirit,
		"max_spirit": Tuning.SPIRIT_MAX,
		"active_style": active_style,
		"cd": cds,
		"cd_max": cd_maxs,
		"flare_charges": _lantern.rules.charges if _lantern != null else 0,
		"flare_max": Tuning.LANTERN_FLARE_CHARGES,
		"night_t": night.t,
		"clock_frozen": night.clock_frozen,
		"sandbox_active": sandbox.is_any_active(),
		"boss_awake": night.boss_awake,
		"boss_phase": _matron.brain.phase if _matron != null else MatronBrain.PHASE_ASLEEP,
		"boss_masks": _matron.brain.masks if _matron != null else [],
		"boss_hearth_hp": _matron.brain.hearth_hp if _matron != null else 0.0,
		"boss_lit_lanterns": _matron.brain.lit_lanterns if _matron != null else 0,
	}, delta)
