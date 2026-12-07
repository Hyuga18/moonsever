extends GutTest

const HubScene := preload("res://scenes/hub/hinomori.tscn")
const MainScene := preload("res://scenes/main.tscn")
const _TEST_PROGRESS_PATH: String = "user://test_ms27_progress.cfg"
const _TEST_SETTINGS_PATH: String = "user://test_ms27_settings.cfg"


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	for p: String in [_TEST_PROGRESS_PATH, _TEST_SETTINGS_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	await get_tree().process_frame


func test_blood_moon_levels_modifiers_and_unlock_progression() -> void:
	var m0: Dictionary = BloodMoonRules.modifiers(0)
	assert_almost_eq(float(m0["enemy_hp_mult"]), 1.0, 0.001)
	assert_eq(int(m0["extra_elites"]), 0)
	assert_almost_eq(float(m0["ember_mult"]), 1.0, 0.001)

	var m1: Dictionary = BloodMoonRules.modifiers(1)
	assert_almost_eq(float(m1["enemy_hp_mult"]), 1.20, 0.001)
	assert_almost_eq(float(m1["enemy_dmg_mult"]), 1.20, 0.001)
	assert_eq(int(m1["extra_elites"]), 1)
	assert_almost_eq(float(m1["ember_mult"]), 1.35, 0.001)

	var m2: Dictionary = BloodMoonRules.modifiers(2)
	assert_gt(float(m2["moon_speed_mult"]), 1.15)
	assert_gt(float(m2["oil_burn_mult"]), 1.15)
	assert_almost_eq(float(m2["ember_mult"]), 1.70, 0.001)

	var m3: Dictionary = BloodMoonRules.modifiers(3)
	assert_eq(int(m3["shrine_penalty"]), 1)
	assert_almost_eq(float(m3["matron_speed_mult"]), 1.15, 0.001)
	assert_almost_eq(float(m3["ember_mult"]), 2.10, 0.001)

	# Out-of-bounds clamping & unlock progression.
	assert_eq(BloodMoonRules.modifiers(-5), m0)
	assert_eq(BloodMoonRules.modifiers(99), m3)
	assert_eq(BloodMoonRules.next_unlock_level(0, 0), 1)
	assert_eq(BloodMoonRules.next_unlock_level(1, 1), 2)
	assert_eq(BloodMoonRules.next_unlock_level(2, 2), 3)
	assert_eq(BloodMoonRules.next_unlock_level(3, 3), 3)


func test_progress_store_persists_embers_upgrades_styles_charms_meal_blood_moon_and_recovers_corrupt() -> void:
	var store := ProgressStore.new(_TEST_PROGRESS_PATH)
	assert_eq(store.embers, 0)
	assert_false(store.buy_upgrade(&"hp"), "Cannot buy upgrade with 0 Embers")

	store.add_embers(300)
	assert_eq(store.embers, 300)
	assert_true(store.buy_upgrade(&"hp"))
	assert_eq(store.upgrade_rank(&"hp"), 1)
	assert_false(store.buy_upgrade(&"blade"), "Blade upgrades require rescuing Goro the Blacksmith")

	store.record_survivor(&"blacksmith")
	store.record_survivor(&"monk")
	store.record_survivor(&"herbalist")
	store.record_survivor(&"cook")
	assert_true(store.buy_upgrade(&"blade"))
	assert_true(store.buy_upgrade(&"oil"))
	assert_true(store.unlock_style(&"storm"))
	assert_true(store.unlock_charm(&"ember_charm"))
	assert_true(store.buy_cook_meal())
	assert_true(store.cook_meal_active)

	store.record_matron_clear(0)
	assert_eq(store.matron_clears, 1)
	assert_eq(store.blood_moon_max_unlocked, 1)
	assert_true(store.set_blood_moon_selected(1))
	assert_false(store.set_blood_moon_selected(2), "Cannot select locked Blood Moon level")
	assert_eq(store.save_to_disk(), OK)

	var reloaded := ProgressStore.new(_TEST_PROGRESS_PATH)
	reloaded.load_from_disk()
	assert_eq(reloaded.embers, store.embers)
	assert_eq(reloaded.upgrade_rank(&"hp"), 1)
	assert_eq(reloaded.upgrade_rank(&"blade"), 1)
	assert_eq(reloaded.upgrade_rank(&"oil"), 1)
	assert_true(reloaded.has_style(&"storm"))
	assert_true(reloaded.has_charm(&"ember_charm"))
	assert_true(reloaded.cook_meal_active)
	assert_eq(reloaded.matron_clears, 1)
	assert_eq(reloaded.blood_moon_max_unlocked, 1)
	assert_eq(reloaded.blood_moon_selected, 1)

	# Corrupt / invalid payload falls back safely with zero crashes or engine errors.
	reloaded.deserialize("[progress]\nembers=-999\nblood_moon_selected=99\nstyles=Object(Node,\"x\":1)\n")
	assert_eq(reloaded.embers, 0)
	assert_eq(reloaded.blood_moon_selected, 0)
	assert_false(reloaded.has_style(&"storm"))


func test_hinomori_hub_lights_lanterns_opens_stalls_and_runs_upgrades_and_departure() -> void:
	var hub: Node3D = HubScene.instantiate() as Node3D
	hub.progress_path = _TEST_PROGRESS_PATH
	hub._settings_path = _TEST_SETTINGS_PATH
	add_child_autofree(hub)
	await get_tree().physics_frame

	# Hub Pause menu hides Sandbox & Return to Hinomori and saves Resonance setting changes.
	var controls: ControlsMenu = hub.get_node("ControlsMenu") as ControlsMenu
	controls.open_pause()
	assert_false(controls.show_sandbox_button)
	assert_false(controls.show_return_to_hub)
	assert_eq(controls._resume_btn.text, "Resume")
	controls.cycle_resonance_window()
	assert_almost_eq(CombatFeel.load_resonance_mult(_TEST_SETTINGS_PATH), 1.6, 0.01)
	controls.close_menu()

	# Dark empty hub at 0 rescued survivors.
	assert_eq(hub.lit_lantern_count(), 0)
	assert_eq(hub.open_stall_count(), 0)

	# Opening altar at 0 Embers focuses Close button (not disabled upgrade button).
	var player: PlayerController = hub.get_node("Player") as PlayerController
	var altar_pos: Vector2 = hub.get_station_position(&"altar")
	player.global_position = Vector3(altar_pos.x, 0.05, altar_pos.y + 1.5)
	hub._physics_process(0.016)
	assert_true(hub.try_interact())
	var overlay: HubOverlay = hub.get_node("HubOverlay") as HubOverlay
	assert_true(overlay.is_open())
	assert_eq(hub.get_viewport().gui_get_focus_owner(), overlay._close_btn)
	overlay.close_overlay()

	# Rescuing 4 survivors lights 4 lanterns and opens 4 stalls in the 3D hub.
	hub.progress.record_survivor(&"blacksmith")
	hub.progress.record_survivor(&"cook")
	hub.progress.record_survivor(&"herbalist")
	hub.progress.record_survivor(&"scholar")
	hub.progress.record_note(&"note_01")
	hub.progress.add_embers(200)
	hub.progress.record_matron_clear(0)
	hub.rebuild_town_state()
	assert_eq(hub.lit_lantern_count(), 4)
	assert_eq(hub.open_stall_count(), 4)

	# Walk up to Hinomori Shrine Altar -> open modal, buy HP upgrade, confirm focus restored on refresh, select Blood Moon I.
	assert_true(hub.try_interact())
	assert_true(overlay.is_open())
	assert_true(hub.purchase_upgrade(&"hp"))
	assert_true(hub.get_viewport().gui_get_focus_owner() != null, "HubOverlay.refresh must restore keyboard focus")
	assert_true(hub.select_blood_moon(1))
	assert_eq(hub.progress.upgrade_rank(&"hp"), 1)
	assert_eq(hub.progress.blood_moon_selected, 1)
	overlay.close_overlay()
	assert_false(overlay.is_open())

	# Walk up to Cook stall -> buy Hearth Meal.
	var cook_pos: Vector2 = hub.get_station_position(&"cook")
	player.global_position = Vector3(cook_pos.x, 0.05, cook_pos.y + 1.5)
	hub._physics_process(0.016)
	assert_true(hub.try_interact())
	assert_true(hub.purchase_cook_meal())
	assert_true(hub.progress.cook_meal_active)
	overlay.close_overlay()

	# Walk up to Departure Torii Gate -> ready to depart to Yugure.
	var gate_pos: Vector2 = hub.get_station_position(&"gate")
	player.global_position = Vector3(gate_pos.x, 0.05, gate_pos.y + 1.5)
	hub._physics_process(0.016)
	assert_true(hub.get_interact_prompt_text().contains("Yūgure"))
	assert_true(hub.depart_to_yugure(true))


class _DetachingHub extends HinomoriHub:
	var departed: bool = false

	func depart_to_yugure(_dry_run: bool = false) -> bool:
		departed = true
		if get_parent() != null:
			get_parent().remove_child(self)
		return true


func test_hinomori_hub_interact_at_gate_handles_scene_detach_without_null_viewport() -> void:
	var hub: Node3D = HubScene.instantiate() as Node3D
	hub.set_script(_DetachingHub)
	hub.progress_path = _TEST_PROGRESS_PATH
	hub._settings_path = _TEST_SETTINGS_PATH
	add_child(hub)
	await get_tree().physics_frame

	var player: PlayerController = hub.get_node("Player") as PlayerController
	var gate_pos: Vector2 = hub.get_station_position(&"gate")
	player.global_position = Vector3(gate_pos.x, 0.05, gate_pos.y + 1.5)
	hub._physics_process(0.016)

	var ev := InputEventAction.new()
	ev.action = InputActions.INTERACT
	ev.pressed = true
	hub._unhandled_input(ev)

	assert_true(hub.departed, "Pressing Interact at the Departure Gate must invoke depart_to_yugure")
	assert_false(hub.is_inside_tree(), "Simulated change_scene_to_file detaches hub before _unhandled_input finishes")
	hub.free()


func test_main_scene_applies_upgrades_meal_blood_moon_and_persists_embers_on_death_and_win() -> void:
	var seed_store := ProgressStore.new(_TEST_PROGRESS_PATH)
	seed_store.add_embers(120)
	seed_store.record_survivor(&"blacksmith")
	seed_store.record_survivor(&"cook")
	assert_true(seed_store.buy_upgrade(&"hp"))
	assert_true(seed_store.buy_upgrade(&"hp"))
	assert_true(seed_store.buy_cook_meal())
	seed_store.record_matron_clear(0)
	assert_true(seed_store.set_blood_moon_selected(1))
	assert_eq(seed_store.save_to_disk(), OK)
	var embers_start: int = seed_store.embers

	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = _TEST_PROGRESS_PATH
	add_child_autofree(main)
	await get_tree().physics_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay

	# HP = 100 + 2*15 (upgrades) + 25 (Cook meal) = 155; meal consumed on run start; Blood Moon I spawns 2 elites.
	assert_almost_eq(player.stats.max_hp, Tuning.PLAYER_HP + 30.0 + 25.0, 0.01)
	assert_false(main.progress.cook_meal_active, "Cook meal should be consumed when starting a night")
	assert_eq(spawner.get_elite_statuses().size(), 2, "Blood Moon I must spawn 2 Masked Elites")
	assert_true(hud.get_blood_moon_text().contains("Blood Moon I"))

	# Killing an enemy awards scaled Embers that persist even if Toya dies.
	var h: HuskEnemy = spawner.spawn_husk_at(Vector2(6.0, 34.0), true, false)
	assert_almost_eq(h.stats.max_hp, roundf(Tuning.HUSK_HP * 1.20), 0.1)
	h.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_EMBER})
	assert_gt(main.run_embers, Tuning.EMBER_HUSK, "Blood Moon I should boost Ember drops by 1.35x")

	player.stats.hp = 0.0
	main._physics_process(0.016)
	assert_eq(main.night.outcome, NightState.OUTCOME_LOST)
	var after_death := ProgressStore.new(_TEST_PROGRESS_PATH)
	after_death.load_from_disk()
	assert_eq(after_death.embers, embers_start + main.run_embers, "Embers earned before death must persist")

	# Winning on Blood Moon I unlocks Blood Moon II.
	main.start_run(77)
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	matron.brain.phase = MatronBrain.PHASE_DEFEATED
	main._physics_process(0.016)
	assert_eq(main.night.outcome, NightState.OUTCOME_WON)
	var after_win := ProgressStore.new(_TEST_PROGRESS_PATH)
	after_win.load_from_disk()
	assert_eq(after_win.blood_moon_max_unlocked, 2, "Clearing Blood Moon I must unlock Blood Moon II")


func test_sandbox_disables_embers_and_blood_moon_unlocks_and_bm3_trims_shrines() -> void:
	# 1. Sandbox mode must never award Embers or unlock Blood Moon levels.
	var sb_main: Node3D = MainScene.instantiate() as Node3D
	sb_main.progress_path = _TEST_PROGRESS_PATH
	add_child_autofree(sb_main)
	await get_tree().physics_frame

	var controls: ControlsMenu = sb_main.get_node("ControlsMenu") as ControlsMenu
	controls.request_sandbox_toggle(SandboxState.KEY_GOD_MODE)
	var spawner: EnemySpawner = sb_main.get_node("EnemySpawner") as EnemySpawner
	var h: HuskEnemy = spawner.spawn_husk_at(Vector2(6.0, 34.0), true, false)
	h.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_EMBER})
	assert_eq(sb_main.run_embers, 0, "Sandbox kills must not award Embers")

	var matron: MatronBoss = sb_main.get_node("Matron") as MatronBoss
	matron.brain.phase = MatronBrain.PHASE_DEFEATED
	sb_main._physics_process(0.016)
	assert_eq(sb_main.progress.embers, 0)
	assert_eq(sb_main.progress.blood_moon_max_unlocked, 0, "Sandbox win must not unlock Blood Moon")

	# 2. Blood Moon III trims 1 dead shrine (min 1) and composes 1.15x Matron cadence with Moonlight Realm.
	var bm3_store := ProgressStore.new(_TEST_PROGRESS_PATH)
	bm3_store.blood_moon_max_unlocked = 3
	bm3_store.set_blood_moon_selected(3)
	assert_eq(bm3_store.save_to_disk(), OK)

	var bm3_main: Node3D = MainScene.instantiate() as Node3D
	bm3_main.progress_path = _TEST_PROGRESS_PATH
	add_child_autofree(bm3_main)
	await get_tree().physics_frame

	var base_shrines: int = (YugureLayout.generate(bm3_main.run_seed)["shrines"] as Array).size()
	var interactables: WorldInteractables = bm3_main.get_node("Field/Interactables") as WorldInteractables
	assert_eq(interactables.shrine_count(), maxi(1, base_shrines - 1))
	assert_almost_eq(bm3_main._matron_time_scale(Vector2.ZERO), 1.15, 0.001)
	bm3_main.realm.fill()
	bm3_main.realm.activate(Arsenal.STYLE_MOON, Vector2.ZERO)
	assert_almost_eq(bm3_main._matron_time_scale(Vector2.ZERO), Tuning.REALM_MOON_SLOW_SCALE * 1.15, 0.001)
