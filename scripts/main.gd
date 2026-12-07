extends Node3D

@onready var _sky_controller: SkyController = $SkyController
@onready var _controls_menu: ControlsMenu = $ControlsMenu
@onready var _hud: HudOverlay = $Hud
@onready var _field: YugureField = $Field
@onready var _player: PlayerController = $Player
@onready var _enemy_spawner: EnemySpawner = $EnemySpawner
@onready var _matron: MatronBoss = $Matron

const _INITIAL_RUN_SEED: int = 104729

var night: NightState = NightState.new()
var run_seed: int = _INITIAL_RUN_SEED

var _forms: FormRunner
var _lantern: LanternController


func _ready() -> void:
	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)

	if _player != null:
		_forms = _player.get_node_or_null("FormRunner") as FormRunner
		_lantern = _player.get_node_or_null("Lantern") as LanternController
		if _forms != null:
			_forms.area_impact.connect(_on_area_impact)
			if _hud != null:
				_forms.spirit_refused.connect(_hud.flash_spirit_refused)
		if _lantern != null:
			_lantern.area_impact.connect(_on_area_impact)

	if _controls_menu != null:
		_controls_menu.setup(bindings)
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
	_sync_hud(0.0)

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if night.outcome != NightState.OUTCOME_RUNNING:
		return

	var was_awake: bool = night.boss_awake
	night.tick(delta)
	if night.boss_awake and not was_awake and _matron != null and not _matron.is_awake() and not _matron.is_defeated():
		_matron.wake()

	var player_dead: bool = _player != null and _player.stats.hp <= 0.0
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


func _on_matron_woken() -> void:
	night.wake_boss()


func _on_retry_requested() -> void:
	var next_seed: int = int((run_seed * 1664525 + 1013904223) & 0x7fffffff)
	if next_seed == run_seed:
		next_seed += 1
	start_run(next_seed)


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
		"boss_awake": night.boss_awake,
		"boss_phase": _matron.brain.phase if _matron != null else MatronBrain.PHASE_ASLEEP,
		"boss_masks": _matron.brain.masks if _matron != null else [],
		"boss_hearth_hp": _matron.brain.hearth_hp if _matron != null else 0.0,
		"boss_lit_lanterns": _matron.brain.lit_lanterns if _matron != null else 0,
	}, delta)
