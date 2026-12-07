extends GutTest

const NightScript := preload("res://scripts/run/night.gd")
const HudScene := preload("res://scenes/ui/hud.tscn")
const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")


func after_each() -> void:
	get_tree().paused = false
	await get_tree().process_frame


func test_night_wakes_boss_at_420_and_freezes_timer() -> void:
	var n: RefCounted = NightScript.new()
	assert_false(n.boss_awake)
	assert_eq(n.outcome, NightScript.OUTCOME_RUNNING)
	assert_almost_eq(n.t01(), 0.0, 0.0001)

	n.tick(419.5)
	assert_false(n.boss_awake)
	assert_almost_eq(n.t, 419.5, 0.001)

	n.tick(0.5)
	assert_true(n.boss_awake)
	assert_almost_eq(n.t, 420.0, 0.001)
	assert_almost_eq(n.t01(), 420.0 / 600.0, 0.0001)

	# Timer freezes while boss is awake
	n.tick(60.0)
	assert_almost_eq(n.t, 420.0, 0.001)


func test_night_resolve_favors_player_on_same_tick_tie_and_clamps_t01() -> void:
	var tie_night: RefCounted = NightScript.new()
	assert_eq(tie_night.resolve(true, true), NightScript.OUTCOME_WON)
	# Outcome locks once resolved
	assert_eq(tie_night.resolve(true, false), NightScript.OUTCOME_WON)

	var lost_night: RefCounted = NightScript.new()
	assert_eq(lost_night.resolve(true, false), NightScript.OUTCOME_LOST)

	var clamp_night: RefCounted = NightScript.new()
	clamp_night.t = 900.0
	assert_almost_eq(clamp_night.t01(), 1.0, 0.0001)
	clamp_night.t = -5.0
	assert_almost_eq(clamp_night.t01(), 0.0, 0.0001)


func test_hud_updates_live_keybinds_spirit_flash_and_end_screens() -> void:
	var hud: CanvasLayer = HudScene.instantiate()
	add_child_autofree(hud)

	var bindings: Dictionary = ActionsScript.default_bindings()
	hud.update_bindings(bindings)
	assert_eq(hud.get_form_key_text(0), "LMB")
	assert_eq(hud.get_form_key_text(1), "RMB")
	assert_eq(hud.get_form_key_text(2), "E")
	assert_eq(hud.get_flare_key_text(), "R")

	var rebound: Dictionary = BindingsScript.rebind(bindings, ActionsScript.FLARE, "KeyG")["bindings"]
	hud.update_bindings(rebound)
	assert_eq(hud.get_flare_key_text(), "G")
	var mouse_rebound: Dictionary = BindingsScript.rebind(rebound, ActionsScript.FLARE, "Mouse3")["bindings"]
	hud.update_bindings(mouse_rebound)
	assert_eq(hud.get_flare_key_text(), "M4")

	# Spirit refusal flash (Review Focus #4)
	assert_false(hud.is_spirit_flashing())
	hud.flash_spirit_refused()
	assert_true(hud.is_spirit_flashing())
	hud.update_state({
		"hp": 80.0,
		"max_hp": 100.0,
		"spirit": 10.0,
		"max_spirit": 100.0,
		"active_style": Arsenal.STYLE_EMBER,
		"cd": [0.0, 1.2, 0.0],
		"cd_max": [0.35, 2.0, 1.5],
		"flare_charges": 2,
		"flare_max": 3,
		"night_t": 125.0,
		"boss_awake": false,
		"boss_phase": &"asleep",
		"boss_masks": [40.0, 40.0, 40.0, 40.0, 40.0, 40.0],
		"boss_hearth_hp": 300.0,
		"boss_lit_lanterns": 0,
	}, 0.5)
	assert_false(hud.is_spirit_flashing())

	# Win screen shows full ending copy and retry emits signal
	var retries: Array[int] = [0]
	hud.retry_requested.connect(func() -> void: retries[0] += 1)
	hud.show_outcome(NightScript.OUTCOME_WON, 420.0, 4)
	assert_true(hud.is_end_screen_visible())
	assert_eq(hud.get_outcome_title(), "Dawn breaks - Yūgure rests")
	hud.trigger_retry()
	assert_eq(retries[0], 1)
	hud.hide_outcome()
	assert_false(hud.is_end_screen_visible())

	hud.show_outcome(NightScript.OUTCOME_LOST, 95.0, 1)
	assert_true(hud.is_end_screen_visible())
	assert_eq(hud.get_outcome_title(), "The light went out")


func test_main_scene_win_lose_and_retry_rotates_seed_and_locks_pause() -> void:
	var MainScene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node3D = MainScene.instantiate()
	main.progress_path = ""
	add_child_autofree(main)
	var first_seed: int = main.run_seed
	var player: PlayerController = main.get_node("Player") as PlayerController
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay
	var controls: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu

	# Lose state pauses tree, shows lose screen, and blocks pause menu (both Esc and direct call)
	hud.flash_spirit_refused()
	player.stats.damage(999.0)
	main._physics_process(1.0 / 60.0)
	assert_eq(main.night.outcome, NightScript.OUTCOME_LOST)
	assert_true(hud.is_end_screen_visible())
	assert_true(get_tree().paused)
	assert_true(controls.pause_locked)
	controls.open_pause()
	assert_false(controls.is_open())

	# Retry starts a fresh run with a new seed, full HP, cleared spirit flash, and full boss bar cache
	hud.trigger_retry()
	assert_ne(main.run_seed, first_seed)
	assert_eq(main.night.outcome, NightScript.OUTCOME_RUNNING)
	assert_false(hud.is_end_screen_visible())
	assert_false(hud.is_spirit_flashing())
	assert_false(get_tree().paused)
	assert_false(controls.pause_locked)
	assert_almost_eq(player.stats.hp, Tuning.PLAYER_HP, 0.01)

	# Striking a sleeping mask wakes the Matron, freezes night timer, and defeating hearth triggers WON
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	main._physics_process(1.0)
	var before_wake_t: float = main.night.t
	matron.get_mask_part(0).take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	assert_true(main.night.boss_awake)
	main._physics_process(5.0)
	assert_almost_eq(main.night.t, before_wake_t, 0.001)
	for i: int in range(1, 4):
		matron.get_mask_part(i).take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	matron.get_hearth_part().take_hit({"dmg": 999.0, "element": Arsenal.STYLE_MOON})
	assert_eq(matron.brain.phase, MatronBrain.PHASE_EMPTY_HOUSE)
	matron.get_hearth_part().take_hit({"dmg": 999.0, "element": Arsenal.STYLE_MOON})
	main._physics_process(1.0 / 60.0)
	assert_eq(main.night.outcome, NightScript.OUTCOME_WON)
	assert_eq(hud.get_outcome_title(), "Dawn breaks - Yūgure rests")
