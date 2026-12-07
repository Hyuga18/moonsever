extends Node3D

@onready var _sky_controller: SkyController = $SkyController
@onready var _controls_menu: ControlsMenu = $ControlsMenu
@onready var _hud: HudOverlay = $Hud
@onready var _interact_overlay: InteractOverlay = $InteractOverlay
@onready var _map_overlay: MapOverlay = $MapOverlay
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
var realm: RealmState = RealmState.new()
var pressure: NightPressure = NightPressure.new()
var progress_path: String = ProgressStore.CONFIG_PATH
var progress: ProgressStore = ProgressStore.new()
var run_seed: int = _INITIAL_RUN_SEED
var run_embers: int = 0
var blood_moon_level: int = 0

var _forms: FormRunner
var _lantern: LanternController
var _sfx: SfxPlayer
var _realm_visual: Node3D
var _realm_wall_mat: StandardMaterial3D
var _realm_ring_mat: StandardMaterial3D
var _sandbox_spawn_seq: int = 0
var _time_since_combat: float = 0.0
var _last_player_hp: float = Tuning.PLAYER_HP
var _settings_path: String = CombatFeel.SETTINGS_PATH
var _nearest_interact: Dictionary = {}
var _bm_mods: Dictionary = BloodMoonRules.modifiers(0)
var _end_persisted: bool = false
var _sandbox_used: bool = false
var _style_offer_shown: bool = false
var _pending_style_offer: StringName = &""
var _env_hazard_accum: float = 0.0


func _ready() -> void:
	_sfx = SfxPlayer.new()
	_sfx.name = "Sfx"
	add_child(_sfx)

	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)
	var resonance_mult: float = CombatFeel.load_resonance_mult(_settings_path)
	progress = ProgressStore.new(progress_path)
	progress.load_from_disk()

	if _player != null:
		_forms = _player.get_node_or_null("FormRunner") as FormRunner
		_lantern = _player.get_node_or_null("Lantern") as LanternController
		if _forms != null:
			_forms.resonance_window_mult = resonance_mult
			_forms.realm_charge_fn = Callable(realm, &"add_charge")
			_forms.damage_mult_fn = Callable(self, &"_player_damage_mult")
			_forms.last_light_fn = Callable(self, &"_is_last_light")
			_forms.area_impact.connect(_on_area_impact)
			_forms.hit_landed.connect(_on_player_hit_landed)
			_forms.swing_started.connect(_on_player_swing_started)
			_forms.form_cast.connect(_on_player_form_cast)
			_forms.resonance_window_opened.connect(_on_resonance_window_opened)
			_forms.parry_landed.connect(_on_parry_landed)
			_forms.attack_resolved.connect(_on_attack_resolved)
			_forms.element_impact.connect(_on_element_impact)
			if _hud != null:
				_forms.spirit_refused.connect(_hud.flash_spirit_refused)
		if _lantern != null:
			_lantern.radius_mult_fn = Callable(pressure, &"oil_radius_mult")
			_lantern.safe_zone_fn = Callable(self, &"_is_in_safe_shrine")
			_lantern.area_impact.connect(_on_area_impact)
			_lantern.flare_triggered.connect(_on_lantern_flare_triggered)

	if _enemy_spawner != null:
		_enemy_spawner.wailer_cast_started.connect(_on_wailer_cast_started)
		_enemy_spawner.enemy_killed.connect(_on_enemy_killed)
		_enemy_spawner.nest_cleared.connect(_on_nest_cleared)
		_enemy_spawner.time_scale_fn = Callable(realm, &"enemy_time_scale")
		_enemy_spawner.enemy_damage_mult_fn = Callable(self, &"_enemy_damage_mult")
		_enemy_spawner.enemy_speed_mult_fn = Callable(self, &"_enemy_speed_mult")
		_enemy_spawner.enemy_hp_mult_fn = Callable(self, &"_enemy_hp_mult")
		if _field != null:
			_enemy_spawner.water_speed_fn = Callable(_field, &"water_speed_scale_at")
	if _player != null and _field != null:
		_player.water_speed_fn = Callable(_field, &"water_speed_scale_at")

	if _controls_menu != null:
		_controls_menu.setup(bindings)
		_controls_menu.set_resonance_mult(resonance_mult)
		_controls_menu.resonance_window_changed.connect(_on_resonance_window_changed)
		_controls_menu.sandbox_flag_toggled.connect(_on_sandbox_flag_toggled)
		_controls_menu.sandbox_all_toggled.connect(_on_sandbox_all_toggled)
		_controls_menu.sandbox_action_requested.connect(_on_sandbox_action_requested)
		_controls_menu.sandbox_styles_changed.connect(_on_sandbox_styles_changed)
		_controls_menu.return_to_hub_requested.connect(_return_to_hinomori)
		_controls_menu.menu_closed.connect(_on_menu_closed)
		if _hud != null:
			_controls_menu.bindings_changed.connect(_hud.update_bindings)
		if _map_overlay != null:
			_controls_menu.bindings_changed.connect(_map_overlay.update_bindings)

	if _hud != null:
		_hud.update_bindings(bindings)
		_hud.retry_requested.connect(_on_retry_requested)
		_hud.return_to_hub_requested.connect(_return_to_hinomori)

	if _map_overlay != null:
		_map_overlay.update_bindings(bindings)
		_map_overlay.closed.connect(_on_sub_overlay_closed)

	if _interact_overlay != null:
		_interact_overlay.blessing_chosen.connect(_on_blessing_chosen)
		_interact_overlay.style_offer_chosen.connect(_on_style_offer_chosen)
		_interact_overlay.closed.connect(_on_sub_overlay_closed)

	if _matron != null:
		_matron.woken.connect(_on_matron_woken)
		_matron.empty_house_entered.connect(_on_matron_empty_house_entered)
		_matron.time_scale_fn = Callable(self, &"_matron_time_scale")

	_build_realm_visual()
	start_run(_INITIAL_RUN_SEED)


func start_run(seed_value: int) -> void:
	run_seed = seed_value
	run_embers = 0
	_end_persisted = false
	_sandbox_used = sandbox.is_any_active()
	_style_offer_shown = false
	_pending_style_offer = &""
	_env_hazard_accum = 0.0
	_sandbox_spawn_seq = 0
	_time_since_combat = 0.0
	_nearest_interact.clear()
	night.reset()
	realm.reset()
	pressure.reset()

	blood_moon_level = progress.blood_moon_selected
	_bm_mods = BloodMoonRules.modifiers(blood_moon_level)
	var meal_hp_bonus: float = 0.0
	if progress.consume_cook_meal():
		meal_hp_bonus = ProgressStore.COOK_MEAL_HP_BONUS
		_save_progress()

	pressure.oil_max = Tuning.LANTERN_OIL_MAX + progress.bonus_oil_max()
	pressure.oil = pressure.oil_max
	pressure.extra_oil_burn_mult = progress.oil_burn_mult() * float(_bm_mods["oil_burn_mult"])
	pressure.moon_speed_mult = float(_bm_mods["moon_speed_mult"])
	pressure.extra_enemy_dmg_mult = float(_bm_mods["enemy_dmg_mult"])
	pressure.extra_player_dmg_mult = progress.blade_damage_mult()
	pressure.dawn_bonus_mult = progress.dawn_bonus_mult()

	_sync_realm_visual()
	if _interact_overlay != null and _interact_overlay.is_open():
		_interact_overlay.close_overlay()
	if _map_overlay != null and _map_overlay.is_open():
		_map_overlay.close_map()
	get_tree().paused = false
	BindingsStore.release_all_actions()

	if _controls_menu != null:
		_controls_menu.pause_locked = false
		if _controls_menu.is_open():
			_controls_menu.close_menu()

	if _hud != null:
		_hud.hide_outcome()

	if _field != null:
		var layout: Dictionary = _field.build(run_seed, int(_bm_mods["shrine_penalty"]))
		var spawn: Vector2 = layout["player_spawn"] as Vector2
		if _player != null:
			var spawn_3d := Vector3(spawn.x, YugureField.height_at(spawn.x, spawn.y) + 0.05, spawn.y)
			_player.reset_state(spawn_3d)
			var start_max_hp: float = Tuning.PLAYER_HP + progress.bonus_max_hp() + meal_hp_bonus
			var start_max_sp: float = Tuning.SPIRIT_MAX + progress.bonus_max_spirit()
			_player.stats.max_hp = start_max_hp
			_player.stats.hp = start_max_hp
			_player.stats.max_spirit = start_max_sp
			if _forms != null:
				_forms.reset_state()
			if _lantern != null:
				_lantern.reset_state()
		if _enemy_spawner != null:
			_enemy_spawner.setup(_player, _forms, _lantern)
			_enemy_spawner.spawn_nests(_field.nest_points)
			_enemy_spawner.spawn_v04_encounters(layout, int(_bm_mods["extra_elites"]))
		if _matron != null:
			var sq: Dictionary = layout["boss_square"] as Dictionary
			var center: Vector2 = sq["center"] as Vector2
			_matron.global_position = Vector3(center.x, YugureField.height_at(center.x, center.y), center.y)
			_matron.setup(_player, _forms, _enemy_spawner, run_seed)
		if _field.interactables != null:
			_field.interactables.update_discovery(spawn)

	_sync_pressure_modifiers()

	if _sky_controller != null:
		_sky_controller.set_realm_tint(&"", 0.0)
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

	_step_realm_and_clash(delta)

	if _player != null:
		var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
		if _field != null:
			_field.update_active_chunks(player_xz, night.boss_awake)
			_field.tick_environment(delta)
			_step_environment_hazards(delta)
			if _field.interactables != null:
				_field.interactables.update_discovery(player_xz)
				_nearest_interact = _field.interactables.nearest_interactable(player_xz)
			else:
				_nearest_interact.clear()
			if _nearest_interact.is_empty() and _enemy_spawner != null:
				var mimic_lbl: String = _enemy_spawner.nearest_disguised_mimic_prompt(player_xz)
				if not mimic_lbl.is_empty():
					_nearest_interact = {"label": mimic_lbl}
		var in_safe_shrine: bool = _is_in_safe_shrine(player_xz)
		var inf_flare: bool = _lantern != null and _lantern.rules.infinite_charges
		pressure.tick_oil(delta, night.clock_frozen or night.boss_awake, in_safe_shrine, inf_flare)
		_sync_pressure_modifiers()

		if _player.stats.hp < _last_player_hp - 0.001:
			_time_since_combat = 0.0
		else:
			_time_since_combat += delta
		CombatFeel.tick_regen(_player.stats, _time_since_combat, night.boss_awake, delta)
		if in_safe_shrine and _player.stats.hp > 0.0 and _player.stats.hp < _player.stats.max_hp:
			_player.stats.hp = minf(_player.stats.max_hp, _player.stats.hp + Tuning.SHRINE_SAFE_HEAL_PER_SEC * delta)
		_last_player_hp = _player.stats.hp

	var player_dead: bool = _player != null and not _player.stats.god_mode and _player.stats.hp <= 0.0
	var boss_defeated: bool = _matron != null and _matron.is_defeated()
	if (boss_defeated or player_dead) and (realm.is_clash_in_progress() or realm.clash_feedback_left > 0.0):
		realm.clash_state = RealmState.CLASH_IDLE
		realm.clash_timer = 0.0
		realm.clash_feedback_left = 0.0
		realm.clash_last_result = &""
		if _matron != null:
			_matron.clash_paused = false
	var prev_outcome: StringName = night.outcome
	night.resolve(player_dead, boss_defeated)

	if _sky_controller != null:
		if night.outcome == NightState.OUTCOME_WON:
			_sky_controller.set_realm_tint(&"", 0.0)
		elif realm.is_active():
			_sky_controller.set_realm_tint(realm.active_style, 0.62)
		elif _matron != null and _matron.brain.phase == MatronBrain.PHASE_EMPTY_HOUSE:
			_sky_controller.set_realm_tint(&"empty_house", 0.78)
		else:
			_sky_controller.set_realm_tint(&"", 0.0)
		var sky_t: float = 1.0 if night.outcome == NightState.OUTCOME_WON else night.t01()
		_sky_controller.set_night_time(sky_t)

	_sync_hud(delta)

	if prev_outcome == NightState.OUTCOME_RUNNING and night.outcome != NightState.OUTCOME_RUNNING:
		_present_end_screen()


func _unhandled_input(event: InputEvent) -> void:
	if night.outcome != NightState.OUTCOME_RUNNING:
		return
	if _has_modal_open():
		return
	if event.is_action_pressed(InputActions.MAP):
		get_viewport().set_input_as_handled()
		toggle_map()
		return
	if event.is_action_pressed(InputActions.INTERACT):
		if try_interact():
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		BindingsStore.release_all_actions()


func _on_area_impact(pos: Vector3, radius: float, impulse: float) -> void:
	if _field != null and _field.breakables != null:
		_field.breakables.hit_at(pos, radius, impulse)


func _on_element_impact(element: StringName, pos: Vector3, radius: float) -> void:
	if _field != null:
		_field.apply_element_impact(element, pos, radius)


func _step_environment_hazards(delta: float) -> void:
	if _field == null or _enemy_spawner == null or _forms == null or _player == null:
		return
	var env_r: EnvironmentRules = _field.env_rules
	if env_r.burning_cells.is_empty() and env_r.ice_patches.is_empty() and env_r.shock_zones.is_empty():
		_env_hazard_accum = 0.0
		return
	_env_hazard_accum += delta
	if _env_hazard_accum < Tuning.ENV_TICK:
		return
	_env_hazard_accum -= Tuning.ENV_TICK
	var now: float = _player.sim_time
	for enemy: Node3D in _enemy_spawner.get_live_enemies():
		var pos_xz := Vector2(enemy.global_position.x, enemy.global_position.z)
		var is_drowner: bool = (enemy is BlightActor and (enemy as BlightActor).kind == BlightRules.KIND_DROWNER)
		var haz: Dictionary = env_r.enemy_hazard_at(pos_xz, is_drowner, _field.water_zones)
		if haz.is_empty():
			continue
		_forms.apply_environment_hit(enemy, float(haz["dmg"]), haz["element"] as StringName, now)


func _on_player_swing_started(_element: StringName) -> void:
	if _sfx != null:
		_sfx.play(&"slash", 0.07, -6.0)


func _on_player_form_cast(style: StringName, form: int) -> void:
	if _matron != null:
		_matron.brain.record_player_form(style, form)


func _on_player_hit_landed(event: Dictionary) -> void:
	if bool(event.get("env", false)):
		return
	_time_since_combat = 0.0
	if bool(event.get("dot", false)):
		return
	var shake: float = float(event.get("shake", 0.0))
	if shake > 0.0 and _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(shake)
	if _sfx != null:
		var rx: StringName = event.get("reaction", &"") as StringName
		if bool(event.get("eclipse", false)) or rx != &"":
			_sfx.play(&"eclipse", 0.03, -2.5)
		else:
			_sfx.play(&"impact", 0.06, -4.0)


func _on_resonance_window_opened() -> void:
	if _sfx != null:
		_sfx.play(&"resonance", 0.02, -5.0)


func _on_parry_landed(_reflected: bool) -> void:
	realm.add_charge(Tuning.REALM_GAIN_SPECIAL * pressure.blessing_realm_gain_mult() * progress.realm_gain_mult())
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


func _on_lantern_flare_triggered(_origin: Vector3, _hits: Array[Dictionary]) -> void:
	pressure.spend_flare_oil(_lantern != null and _lantern.rules.infinite_charges)


func _player_damage_mult() -> float:
	return pressure.total_player_damage_mult(night.t01())


func _is_last_light() -> bool:
	return pressure.is_last_light(night.t01())


func _enemy_damage_mult() -> float:
	return pressure.total_enemy_damage_mult(night.t01())


func _enemy_speed_mult() -> float:
	return pressure.total_enemy_speed_mult(night.t01())


func _enemy_hp_mult() -> float:
	return float(_bm_mods.get("enemy_hp_mult", 1.0))


func _matron_time_scale(pos_xz: Vector2) -> float:
	var status_s: float = _forms.target_time_scale(_matron) if (_forms != null and _matron != null) else 1.0
	return realm.enemy_time_scale(pos_xz) * float(_bm_mods.get("matron_speed_mult", 1.0)) * status_s


func _save_progress() -> void:
	if progress.path.is_empty():
		return
	var save_err: Error = progress.save_to_disk()
	if save_err != OK:
		push_warning("Main: failed to save progress to %s (err=%d)" % [progress.path, save_err])


func _award_run_embers(base_amount: int) -> void:
	if base_amount <= 0 or _sandbox_used or sandbox.is_any_active():
		return
	var mult: float = float(_bm_mods.get("ember_mult", 1.0)) * progress.ember_gain_mult()
	var gained: int = maxi(1, int(roundf(float(base_amount) * mult)))
	run_embers += gained
	progress.add_embers(gained)


func _on_enemy_killed(ember_reward: int, _is_elite: bool) -> void:
	_award_run_embers(ember_reward)


func _on_nest_cleared(ember_reward: int) -> void:
	_award_run_embers(ember_reward)


func _return_to_hinomori() -> void:
	_save_progress()
	if _player != null:
		_player.restore_time_scale()
	get_tree().paused = false
	BindingsStore.release_all_actions()
	get_tree().change_scene_to_file("res://scenes/hub/hinomori.tscn")


func _is_in_safe_shrine(pos_xz: Vector2) -> bool:
	return _field != null and _field.interactables != null and _field.interactables.is_in_safe_shrine(pos_xz)


func _has_modal_open() -> bool:
	return (
		(_controls_menu != null and _controls_menu.is_open())
		or (_interact_overlay != null and _interact_overlay.is_open())
		or (_map_overlay != null and _map_overlay.is_open())
	)


func _sync_pressure_modifiers() -> void:
	if _forms == null:
		return
	_forms.arsenal.cost_mult = Tuning.LAST_LIGHT_SPIRIT_DISCOUNT if pressure.is_last_light(night.t01()) else 1.0
	_forms.arsenal.cooldown_mult = pressure.blessing_cooldown_mult()
	_forms.spirit_gain_mult = pressure.blessing_spirit_gain_mult()
	_forms.realm_gain_mult = pressure.blessing_realm_gain_mult() * progress.realm_gain_mult()


func _on_sub_overlay_closed() -> void:
	if _controls_menu != null and night.outcome == NightState.OUTCOME_RUNNING:
		_controls_menu.pause_locked = false


func _on_blessing_chosen(blessing_id: StringName) -> void:
	if not pressure.apply_blessing(blessing_id):
		return
	if _player != null:
		if blessing_id == NightPressure.BLESSING_LANTERN_RESERVE:
			_player.stats.max_hp += 25.0
			if _player.stats.god_mode or _player.stats.hp > 0.0:
				_player.stats.hp = minf(_player.stats.max_hp, _player.stats.hp + 25.0)
				_last_player_hp = _player.stats.hp
		elif blessing_id == NightPressure.BLESSING_SPIRIT_WELL:
			_player.stats.max_spirit += 25.0
			_player.stats.gain_spirit(25.0)
	_sync_pressure_modifiers()
	_sync_hud(0.0)
	if _pending_style_offer != &"" and _interact_overlay != null and _forms != null:
		var offered: StringName = _pending_style_offer
		_pending_style_offer = &""
		if _controls_menu != null:
			_controls_menu.pause_locked = true
		_interact_overlay.open_style_offer(offered, _forms.arsenal.carried)


func _on_style_offer_chosen(slot: int, style_id: StringName) -> void:
	if _forms == null:
		return
	if slot == 0 or slot == 1:
		if _forms.arsenal.replace_slot(slot, style_id):
			_forms.cancel_held_actions()
			_forms.reset_swing_state()
			if _controls_menu != null:
				_controls_menu.sync_sandbox_styles(_forms.arsenal.carried)
	_sync_hud(0.0)


func try_interact() -> bool:
	if _player == null or _field == null or _field.interactables == null or night.outcome != NightState.OUTCOME_RUNNING:
		return false
	if not _player.stats.god_mode and _player.stats.hp <= 0.0:
		return false
	if _has_modal_open():
		return false
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var target: Dictionary = _field.interactables.nearest_interactable(player_xz)
	if target.is_empty():
		if _enemy_spawner != null and _enemy_spawner.try_trigger_disguised_mimic(player_xz):
			return true
		return false
	var kind: StringName = target["kind"] as StringName
	if kind == WorldInteractables.KIND_SHRINE:
		var sh_idx: int = int(target["index"])
		var sh: Dictionary = _field.interactables.kindle_shrine(sh_idx)
		if sh.is_empty():
			return false
		pressure.shrines_kindled += 1
		pressure.refill_oil(Tuning.SHRINE_OIL_REFILL)
		_award_run_embers(Tuning.EMBER_SHRINE)
		_player.stats.hp = minf(_player.stats.max_hp, _player.stats.hp + Tuning.SHRINE_KINDLE_HEAL)
		_last_player_hp = _player.stats.hp
		_nearest_interact.clear()
		if _sfx != null:
			_sfx.play(&"realm_open", 0.04, -3.5)
		var choices: Array[Dictionary] = NightPressure.roll_shrine_choices(run_seed, sh_idx)
		if pressure.shrines_kindled == 1 and not _style_offer_shown and _forms != null:
			_style_offer_shown = true
			var pool: Array[StringName] = Arsenal.IMPLEMENTED_STYLES if sandbox.all_styles else progress.unlocked_styles
			_pending_style_offer = Arsenal.roll_style_offer(run_seed, pool, _forms.arsenal.carried)
		if _interact_overlay != null:
			if _controls_menu != null:
				_controls_menu.pause_locked = true
			_interact_overlay.open_shrine_choices(String(sh["name"]), choices)
		_sync_hud(0.0)
		return true

	if kind == WorldInteractables.KIND_SURVIVOR:
		var surv: Dictionary = _field.interactables.rescue_survivor()
		if surv.is_empty():
			return false
		var surv_id: StringName = surv["id"] as StringName
		if progress.record_survivor(surv_id):
			_save_progress()
		_nearest_interact.clear()
		if _sfx != null:
			_sfx.play(&"resonance", 0.03, -4.0)
		if _interact_overlay != null:
			if _controls_menu != null:
				_controls_menu.pause_locked = true
			_interact_overlay.open_survivor_rescue(
				surv,
				progress.rescued_survivors.size(),
				ProgressStore.SURVIVORS.size(),
			)
		_sync_hud(0.0)
		return true

	if kind == WorldInteractables.KIND_NOTE:
		var note: Dictionary = _field.interactables.collect_teacher_note()
		if note.is_empty():
			return false
		var note_id: StringName = note["id"] as StringName
		if progress.record_note(note_id):
			_save_progress()
		if _sfx != null:
			_sfx.play(&"resonance", 0.04, -5.0)
		if _interact_overlay != null:
			if _controls_menu != null:
				_controls_menu.pause_locked = true
			_interact_overlay.open_teacher_note(
				note,
				progress.collected_notes.size(),
				ProgressStore.TEACHER_NOTES.size(),
			)
		_sync_hud(0.0)
		return true

	return false


func toggle_map() -> bool:
	if _map_overlay == null:
		return false
	if _map_overlay.is_open():
		_map_overlay.close_map()
		return true
	if night.outcome != NightState.OUTCOME_RUNNING or _has_modal_open():
		return false
	var snap: Dictionary = _field.interactables.get_map_snapshot() if (_field != null and _field.interactables != null) else {}
	snap["seed"] = run_seed
	snap["blight_stage_name"] = pressure.blight_stage_name(night.t01())
	snap["water_zones"] = _field.water_zones if _field != null else []
	snap["nests"] = _enemy_spawner.get_nest_statuses() if _enemy_spawner != null else []
	snap["elites"] = _enemy_spawner.get_elite_statuses() if _enemy_spawner != null else []
	snap["player_pos"] = Vector2(_player.global_position.x, _player.global_position.z) if _player != null else Vector2.ZERO
	snap["player_facing"] = _player.facing if _player != null else Vector2(0.0, -1.0)
	snap["rescued_total"] = progress.rescued_survivors.size()
	snap["survivors_max"] = ProgressStore.SURVIVORS.size()
	snap["notes_total"] = progress.collected_notes.size()
	snap["notes_max"] = ProgressStore.TEACHER_NOTES.size()
	if _controls_menu != null:
		_controls_menu.pause_locked = true
	_map_overlay.open_map(snap)
	return true


func _on_resonance_window_changed(mult: float) -> void:
	var snapped: float = CombatFeel.clamp_resonance_mult(mult)
	if _forms != null:
		_forms.resonance_window_mult = snapped
	var save_err: Error = CombatFeel.save_resonance_mult(snapped, _settings_path)
	if save_err != OK:
		push_warning("Main: failed to save settings to %s (err=%d)" % [_settings_path, save_err])


func _on_matron_woken() -> void:
	night.wake_boss()


func _on_matron_empty_house_entered() -> void:
	var opened_prompt: bool = realm.begin_clash()
	_sync_realm_visual()
	if _sfx != null:
		_sfx.play(&"realm_open", 0.02, -2.5)
	if _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(0.22)
	if _matron != null:
		if opened_prompt:
			_matron.clash_paused = true
		else:
			_matron.apply_clash_result(false)


func try_activate_realm() -> bool:
	if _player == null or _forms == null or night.outcome != NightState.OUTCOME_RUNNING:
		return false
	var center := Vector2(_player.global_position.x, _player.global_position.z)
	if not realm.activate(_forms.arsenal.active, center):
		return false
	if realm.active_style == Arsenal.STYLE_FROST:
		_on_element_impact(Arsenal.STYLE_FROST, _player.global_position, Tuning.REALM_RADIUS)
	_sync_realm_visual()
	if _sfx != null:
		_sfx.play(&"realm_open", 0.03, -3.0)
	if _player.camera_rig != null:
		_player.camera_rig.add_shake(0.16)
	return true


func press_clash_input() -> StringName:
	var res: StringName = realm.press_clash()
	if res == RealmState.CLASH_WON or res == RealmState.CLASH_LOST:
		_finish_clash(res == RealmState.CLASH_WON)
	return res


func _finish_clash(won: bool) -> void:
	if _matron != null:
		_matron.apply_clash_result(won)
	if _sfx != null:
		_sfx.play(&"parry" if won else &"impact", 0.02, -2.0)
	if _player != null and _player.camera_rig != null:
		_player.camera_rig.add_shake(0.26 if won else 0.14)


func _step_realm_and_clash(delta: float) -> void:
	if realm.is_clash_in_progress():
		if Input.is_action_just_pressed(InputActions.REALM):
			press_clash_input()
		if realm.is_clash_in_progress():
			var timed_out: StringName = realm.tick_clash(CombatFeel.unscaled_dt(delta))
			if timed_out == RealmState.CLASH_LOST:
				_finish_clash(false)
	elif Input.is_action_just_pressed(InputActions.REALM):
		try_activate_realm()

	var tick_style: StringName = realm.active_style
	var tick_center: Vector2 = realm.center_xz
	var realm_ticks: int = realm.tick(delta)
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
	_sync_realm_visual()


func _build_realm_visual() -> void:
	_realm_visual = Node3D.new()
	_realm_visual.name = "RealmDome"
	_realm_visual.visible = false
	add_child(_realm_visual)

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
	_realm_wall_mat = StandardMaterial3D.new()
	_realm_wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_realm_wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_realm_wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_realm_wall_mat.emission_enabled = true
	_realm_wall_mat.emission_energy_multiplier = 1.4
	wall.material_override = _realm_wall_mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_realm_visual.add_child(wall)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = Tuning.REALM_RADIUS - 0.28
	torus.outer_radius = Tuning.REALM_RADIUS + 0.12
	torus.rings = 40
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.18, 0.0)
	_realm_ring_mat = StandardMaterial3D.new()
	_realm_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_realm_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_realm_ring_mat.emission_enabled = true
	_realm_ring_mat.emission_energy_multiplier = 2.4
	ring.material_override = _realm_ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_realm_visual.add_child(ring)


func _sync_realm_visual() -> void:
	if _realm_visual == null:
		return
	var active: bool = realm.is_active()
	_realm_visual.visible = active
	if not active:
		return
	var gy: float = YugureField.height_at(realm.center_xz.x, realm.center_xz.y)
	_realm_visual.global_position = Vector3(realm.center_xz.x, gy, realm.center_xz.y)
	var fade: float = clampf(realm.active_left / 1.0, 0.2, 1.0)
	var base_col: Color = Arsenal.style_color(realm.active_style)
	var col := Color(base_col.r, base_col.g, base_col.b, 1.0)
	if _realm_wall_mat != null:
		_realm_wall_mat.albedo_color = Color(col.r, col.g, col.b, 0.12 * fade)
		_realm_wall_mat.emission = col
	if _realm_ring_mat != null:
		_realm_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.85 * fade)
		_realm_ring_mat.emission = col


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
		if _forms != null:
			_controls_menu.sync_sandbox_styles(_forms.arsenal.carried)
	_sync_hud(0.0)


func _refill_sandbox_resource(key: StringName) -> void:
	if night.outcome != NightState.OUTCOME_RUNNING:
		return
	if key == SandboxState.KEY_UNLIMITED_SPIRIT and _player != null:
		_player.stats.spirit = _player.stats.max_spirit
	elif key == SandboxState.KEY_GOD_MODE and _player != null:
		_player.stats.hp = _player.stats.max_hp
		_last_player_hp = _player.stats.hp
	elif key == SandboxState.KEY_UNLIMITED_FLARE and _lantern != null:
		_lantern.rules.charges = Tuning.LANTERN_FLARE_CHARGES
		pressure.oil = pressure.oil_max


func _on_sandbox_flag_toggled(key: StringName, enabled: bool) -> void:
	if not sandbox.set_flag(key, enabled):
		return
	if enabled:
		_sandbox_used = true
		_refill_sandbox_resource(key)
	_apply_sandbox_state(false)
	if _controls_menu != null:
		_controls_menu.set_sandbox_status("%s: %s." % [
			SandboxState.display_label(key),
			"ON" if enabled else "OFF",
		])


func _on_sandbox_all_toggled(enabled: bool) -> void:
	if enabled:
		_sandbox_used = true
	sandbox.set_all(enabled)
	_apply_sandbox_state(enabled)
	if _controls_menu != null:
		_controls_menu.set_sandbox_status("All sandbox toggles ON." if enabled else "All sandbox toggles OFF.")


func _on_sandbox_styles_changed(first: StringName, second: StringName) -> void:
	if _forms == null:
		return
	if not _forms.arsenal.set_carried(first, second):
		return
	_sandbox_used = true
	_forms.cancel_held_actions()
	_forms.reset_swing_state()
	if _controls_menu != null:
		_controls_menu.sync_sandbox_styles(_forms.arsenal.carried)
		_controls_menu.set_sandbox_status("Carried Styles: %s + %s." % [
			Arsenal.display_name(first),
			Arsenal.display_name(second),
		])
	_sync_hud(0.0)


func _on_sandbox_action_requested(action: StringName) -> void:
	if action == ControlsMenu.SANDBOX_ACTION_RESET_RUN:
		_on_retry_requested()
		return
	if night.outcome != NightState.OUTCOME_RUNNING:
		return
	_sandbox_used = true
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
		ControlsMenu.SANDBOX_ACTION_FILL_REALM:
			realm.fill()
			_sync_hud(0.0)
			if _controls_menu != null:
				_controls_menu.set_sandbox_status("Realm meter filled (100%).")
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
	if _interact_overlay != null and _interact_overlay.is_open():
		_interact_overlay.close_overlay()
	if _map_overlay != null and _map_overlay.is_open():
		_map_overlay.close_map()
	if _controls_menu != null:
		_controls_menu.pause_locked = true
		if _controls_menu.is_open():
			_controls_menu.close_menu()
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bm_msg: String = ""
	if not _end_persisted:
		_end_persisted = true
		if _sandbox_used or sandbox.is_any_active():
			bm_msg = "Sandbox active — Embers and Blood Moon unlocks disabled."
		else:
			if night.outcome == NightState.OUTCOME_WON:
				_award_run_embers(Tuning.EMBER_MATRON)
				var prev_max_bm: int = progress.blood_moon_max_unlocked
				progress.record_matron_clear(blood_moon_level)
				if progress.blood_moon_max_unlocked > prev_max_bm:
					bm_msg = "Unlocked %s at Hinomori Shrine!" % BloodMoonRules.level_label(progress.blood_moon_max_unlocked)
			_save_progress()
	if _hud != null:
		var broken: int = _matron.brain.broken_mask_count() if _matron != null else 0
		_hud.show_outcome(night.outcome, night.t, broken, run_embers, progress.embers, bm_msg)


func _sync_hud(delta: float) -> void:
	if _hud == null or _player == null:
		return
	var active_style: StringName = _forms.arsenal.active if _forms != null else Arsenal.STYLE_EMBER
	var carried_styles: Array[StringName] = _forms.arsenal.carried if _forms != null else [Arsenal.STYLE_EMBER, Arsenal.STYLE_MOON]
	var now: float = _player.sim_time
	var cds: Array[float] = [0.0, 0.0, 0.0]
	var cd_maxs: Array[float] = [
		Arsenal.form1_swing(active_style),
		0.0,
		0.0,
	]
	if _forms != null:
		cds[1] = _forms.arsenal.cooldown_left(2, now)
		cds[2] = _forms.arsenal.cooldown_left(3, now)
		cd_maxs[1] = _forms.arsenal.form_cooldown(active_style, 2)
		cd_maxs[2] = _forms.arsenal.form_cooldown(active_style, 3)

	var night_t01: float = night.t01()
	_hud.update_state({
		"hp": _player.stats.hp,
		"max_hp": _player.stats.max_hp,
		"spirit": _player.stats.spirit,
		"max_spirit": _player.stats.max_spirit,
		"active_style": active_style,
		"carried_styles": carried_styles,
		"cd": cds,
		"cd_max": cd_maxs,
		"flare_charges": _lantern.rules.charges if _lantern != null else 0,
		"flare_max": Tuning.LANTERN_FLARE_CHARGES,
		"oil": pressure.oil,
		"oil_max": pressure.oil_max,
		"oil_state": pressure.oil_state(),
		"run_embers": run_embers,
		"total_embers": progress.embers,
		"blood_moon_level": blood_moon_level,
		"night_t": night.t,
		"clock_frozen": night.clock_frozen,
		"blight_stage": pressure.blight_stage(night_t01),
		"blight_stage_name": pressure.blight_stage_name(night_t01),
		"dawn_mult": pressure.dawn_damage_mult(night_t01),
		"last_light": pressure.is_last_light(night_t01),
		"shrines_kindled": pressure.shrines_kindled,
		"shrines_total": _field.interactables.shrine_count() if (_field != null and _field.interactables != null) else 0,
		"interact_prompt": String(_nearest_interact.get("label", "")),
		"sandbox_active": sandbox.is_any_active(),
		"boss_awake": night.boss_awake,
		"boss_phase": _matron.brain.phase if _matron != null else MatronBrain.PHASE_ASLEEP,
		"boss_masks": _matron.brain.masks if _matron != null else [],
		"boss_hearth_hp": _matron.brain.hearth_hp if _matron != null else 0.0,
		"boss_empty_house_hp": _matron.brain.empty_house_hp if _matron != null else 0.0,
		"boss_clash_won": _matron.brain.clash_won if _matron != null else false,
		"boss_lit_lanterns": _matron.brain.lit_lanterns if _matron != null else 0,
		"realm_meter": realm.meter,
		"realm_active_style": realm.active_style,
		"realm_active_left": realm.active_left,
		"clash_state": realm.clash_state,
		"clash_timer": realm.clash_timer,
		"clash_cursor": realm.clash_cursor,
		"clash_feedback_left": realm.clash_feedback_left,
		"clash_last_result": realm.clash_last_result,
	}, delta)
