extends GutTest

const SandboxScript := preload("res://scripts/run/sandbox.gd")
const StatsScript := preload("res://scripts/combat/stats.gd")
const ArsenalScript := preload("res://scripts/combat/arsenal.gd")
const LanternRulesScript := preload("res://scripts/lantern/lantern_rules.gd")
const NightScript := preload("res://scripts/run/night.gd")
const MenuScript := preload("res://scripts/ui/controls_menu.gd")
const HudScene := preload("res://scenes/ui/hud.tscn")
const MainScene := preload("res://scenes/main.tscn")


func after_each() -> void:
	get_tree().paused = false
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_sandbox_state_defaults_off_and_toggles_cleanly() -> void:
	var sb: RefCounted = SandboxScript.new()
	assert_false(sb.is_any_active())
	assert_false(sb.are_all_active())
	for k: StringName in SandboxScript.KEYS:
		assert_false(sb.get_flag(k))

	assert_true(sb.set_flag(&"unlimited_spirit", true))
	assert_true(sb.unlimited_spirit)
	assert_true(sb.is_any_active())
	assert_false(sb.are_all_active())

	assert_false(sb.set_flag(&"not_a_real_flag", true))
	assert_false(sb.get_flag(&"not_a_real_flag"))

	var snap: Dictionary = sb.to_dict()
	snap[&"god_mode"] = true
	assert_false(sb.god_mode, "to_dict must return a detached copy")

	sb.set_all(true)
	assert_true(sb.are_all_active())
	assert_true(sb.is_any_active())

	sb.set_all(false)
	assert_false(sb.is_any_active())
	assert_false(sb.are_all_active())


func test_sandbox_pure_rules_bypass_costs_cooldowns_damage_flare_and_clock() -> void:
	var stats: RefCounted = StatsScript.new(100.0, 100.0, 0.0)
	var arsenal: RefCounted = ArsenalScript.new()
	var lantern: RefCounted = LanternRulesScript.new(0)
	var night: RefCounted = NightScript.new()
	var sb: RefCounted = SandboxScript.new()

	# Put a real cooldown on Form 2 first so we verify clear_cooldowns wipes it.
	stats.spirit = 50.0
	assert_true(arsenal.try_form(2, 1.0, stats))
	assert_gt(arsenal.cooldown_left(2, 1.1), 0.0)

	sb.set_all(true)
	sb.apply_to(stats, arsenal, lantern, night)

	# Unlimited spirit works even at 0 spirit and rejects negative/NaN costs.
	stats.spirit = 0.0
	assert_true(stats.spend(Tuning.EMBER_F2_COST))
	assert_almost_eq(stats.spirit, 0.0, 0.001)
	assert_false(stats.spend(-5.0))
	assert_false(stats.spend(NAN))

	# God mode blocks damage without mutating HP.
	assert_false(stats.damage(999.0))
	assert_almost_eq(stats.hp, 100.0, 0.001)

	# Zero cooldowns allow back-to-back casts and style switches.
	assert_almost_eq(arsenal.cooldown_left(2, 1.1), 0.0, 0.001)
	assert_true(arsenal.try_form(2, 1.1, stats))
	assert_true(arsenal.try_form(2, 1.11, stats))
	assert_true(arsenal.switch_style(1.11))
	assert_true(arsenal.switch_style(1.12))

	# Turning zero_cooldowns back off leaves no stale form or style-switch cooldown behind.
	sb.set_flag(&"zero_cooldowns", false)
	sb.apply_to(stats, arsenal, lantern, night)
	assert_almost_eq(arsenal.cooldown_left(2, 1.15, Arsenal.STYLE_EMBER), 0.0, 0.001)
	assert_true(arsenal.switch_style(1.15))

	# Unlimited flare succeeds even with 0 stored charges and never decrements.
	assert_true(lantern.flare(1.0))
	assert_true(lantern.flare(1.1))
	assert_eq(lantern.charges, 0)

	# Frozen night clock stops tick progression, while explicit wake_boss still works.
	night.tick(500.0)
	assert_almost_eq(night.t, 0.0, 0.001)
	assert_false(night.boss_awake)
	night.wake_boss()
	assert_true(night.boss_awake)


func test_controls_menu_sandbox_panel_signals_and_pause_lock() -> void:
	var menu: ControlsMenu = MenuScript.new()
	add_child_autofree(menu)
	await get_tree().process_frame

	var toggled: Array[Dictionary] = []
	var all_events: Array[bool] = []
	var actions: Array[StringName] = []
	menu.sandbox_flag_toggled.connect(func(k: StringName, en: bool) -> void:
		toggled.append({"key": k, "enabled": en})
	)
	menu.sandbox_all_toggled.connect(func(en: bool) -> void:
		all_events.append(en)
	)
	menu.sandbox_action_requested.connect(func(a: StringName) -> void:
		actions.append(a)
	)

	menu.open_pause()
	assert_false(menu.is_sandbox_open())
	menu.open_sandbox()
	assert_true(menu.is_sandbox_open())
	assert_eq(menu.get_sandbox_toggle_text(&"unlimited_spirit"), "OFF")

	menu.request_sandbox_toggle(&"unlimited_spirit")
	assert_eq(toggled.size(), 1)
	assert_eq(toggled[0]["key"], &"unlimited_spirit")
	assert_true(bool(toggled[0]["enabled"]))

	menu.request_sandbox_all()
	assert_eq(all_events, [true])

	menu.request_sandbox_action(ControlsMenu.SANDBOX_ACTION_WAKE_MATRON)
	assert_eq(actions, [&"wake_matron"])

	var flags: Dictionary = SandboxScript.new().to_dict()
	flags[&"unlimited_spirit"] = true
	menu.sync_sandbox(flags)
	assert_eq(menu.get_sandbox_toggle_text(&"unlimited_spirit"), "ON")
	assert_true(menu.get_sandbox_pause_button_text().contains("Active"))

	# Focused/hovered ON toggle must keep transparent focus ring and amber focus/hover text.
	var spirit_btn: Button = menu._sandbox_toggle_buttons[&"unlimited_spirit"] as Button
	var focus_box: StyleBoxFlat = spirit_btn.get_theme_stylebox("focus") as StyleBoxFlat
	assert_false(focus_box.draw_center, "focus box must not paint over amber ON fill")
	assert_eq(spirit_btn.get_theme_color("font_focus_color"), spirit_btn.get_theme_color("font_color"))
	assert_eq(spirit_btn.get_theme_color("font_hover_color"), spirit_btn.get_theme_color("font_color"))

	menu.set_sandbox_status("Matron awakened.")
	assert_eq(menu.get_sandbox_status(), "Matron awakened.")

	# Escape from Sandbox returns to Pause menu rather than closing immediately.
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu._input(esc)
	assert_true(menu.is_open())
	assert_false(menu.is_sandbox_open())

	menu.close_menu()
	menu.pause_locked = true
	menu.open_sandbox()
	assert_false(menu.is_open())
	assert_false(menu.is_sandbox_open())


func test_hud_sandbox_badge_and_frozen_clock_label() -> void:
	var hud: HudOverlay = HudScene.instantiate() as HudOverlay
	add_child_autofree(hud)
	await get_tree().process_frame

	assert_false(hud.is_sandbox_badge_visible())
	hud.update_state({
		"night_t": 60.0,
		"boss_awake": false,
		"sandbox_active": true,
		"clock_frozen": true,
	}, 0.0)
	assert_true(hud.is_sandbox_badge_visible())
	assert_eq(hud.get_phase_text(), "Clock frozen")

	hud.update_state({
		"night_t": 60.0,
		"boss_awake": false,
		"sandbox_active": false,
		"clock_frozen": false,
	}, 0.0)
	assert_false(hud.is_sandbox_badge_visible())


func test_main_sandbox_end_to_end_actions_and_reset_persistence() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame

	var menu: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss

	assert_false(main.sandbox.is_any_active())
	assert_false(hud.is_sandbox_badge_visible())
	assert_false(player.allow_dodge_cancel)

	# Toggling freeze_clock alone must not refill drained HP, Spirit, or Flare.
	player.stats.hp = 20.0
	player.stats.spirit = 0.0
	lantern.rules.charges = 0

	menu.open_sandbox()
	menu.sandbox_flag_toggled.emit(&"freeze_clock", true)
	assert_almost_eq(player.stats.hp, 20.0, 0.001)
	assert_almost_eq(player.stats.spirit, 0.0, 0.001)
	assert_eq(lantern.rules.charges, 0)

	menu.sandbox_all_toggled.emit(true)

	assert_true(main.sandbox.are_all_active())
	assert_true(hud.is_sandbox_badge_visible())
	assert_almost_eq(player.stats.hp, player.stats.max_hp, 0.001)
	assert_almost_eq(player.stats.spirit, Tuning.SPIRIT_MAX, 0.001)
	assert_eq(lantern.rules.charges, Tuning.LANTERN_FLARE_CHARGES)
	assert_true(player.allow_dodge_cancel)

	# Verify Form 1 rapid slash skips swing lock when zero_cooldowns is active.
	Input.action_press(InputActions.FORM1)
	forms._handle_form1(player.sim_time)
	var first_combo: int = forms._combo_index
	forms._handle_form1(player.sim_time + 0.01)
	assert_ne(forms._combo_index, first_combo)
	Input.action_release(InputActions.FORM1)

	# Verify Ember F2 orb charge can start with 0 spirit while infinite_spirit is on.
	player.stats.spirit = 0.0
	Input.action_press(InputActions.FORM2)
	forms._handle_form2(0.1, player.sim_time)
	assert_true(forms.is_charging_orb())
	Input.action_release(InputActions.FORM2)
	forms.cancel_held_actions()

	# Mid-dash dodge cancel refreshes _dodge_start when zero_cooldowns / allow_dodge_cancel is active.
	player.start_dodge(Vector2(0.0, -1.0))
	assert_true(player.is_dashing())
	var first_dodge_start: float = player._dodge_start
	Input.action_press(InputActions.DODGE)
	player._physics_process(0.05)
	Input.action_release(InputActions.DODGE)
	assert_gt(player._dodge_start, first_dodge_start)

	# God mode absorbs fatal damage, preserves perfect-dodge and Mirror Guard parry/block flow, and freezes clock.
	assert_false(player.stats.damage(500.0))
	assert_almost_eq(player.stats.hp, player.stats.max_hp, 0.001)
	var dodge_res: Dictionary = forms.resolve_incoming_attack(20.0, false, null, player.sim_time + 0.05)
	assert_eq(dodge_res["outcome"], &"perfect_dodge")
	player.restore_time_scale()
	var guard_t: float = player.sim_time + Tuning.PLAYER_DODGE_TIME + 0.1
	forms.arsenal.active = Arsenal.STYLE_MOON
	forms.start_guard(guard_t)
	var parry_res: Dictionary = forms.resolve_incoming_attack(20.0, false, null, guard_t + 0.05)
	assert_eq(parry_res["outcome"], &"parry")
	var block_res: Dictionary = forms.resolve_incoming_attack(20.0, false, null, guard_t + 0.5)
	assert_eq(block_res["outcome"], &"block")
	assert_false(player.stats.damage(float(block_res["damage_taken"])))
	assert_almost_eq(player.stats.hp, player.stats.max_hp, 0.001)
	forms.cancel_held_actions()
	forms.arsenal.active = Arsenal.STYLE_EMBER

	var t_before_tick: float = main.night.t
	main.night.tick(500.0)
	assert_almost_eq(main.night.t, t_before_tick, 0.001)

	# Spawn near map edge facing wall: stays clamped, flips clear of player, fans apart, awake, and isolated from god_mode.
	player.global_position = Vector3(YugureField.FIELD_HALF - 4.0, 0.0, 0.0)
	player.facing = Vector2(1.0, 0.0)
	var before_alive: int = spawner.alive_count()
	var before_summoned: int = spawner.summoned_husk_count()
	menu.sandbox_action_requested.emit(&"spawn_husk")
	menu.sandbox_action_requested.emit(&"spawn_husk")
	menu.sandbox_action_requested.emit(&"spawn_wailer")
	assert_eq(spawner.alive_count(), before_alive + 3)
	assert_eq(spawner.summoned_husk_count(), before_summoned)
	var child_count: int = spawner.get_child_count()
	var husk_a: HuskEnemy = spawner.get_child(child_count - 3) as HuskEnemy
	var husk_b: HuskEnemy = spawner.get_child(child_count - 2) as HuskEnemy
	var wailer_c: WailerEnemy = spawner.get_child(child_count - 1) as WailerEnemy
	assert_true(husk_a.awake)
	assert_true(wailer_c.awake)
	assert_lte(wailer_c.global_position.x, YugureField.FIELD_HALF - 3.9)
	assert_gt(Vector2(husk_a.global_position.x - player.global_position.x, husk_a.global_position.z - player.global_position.z).length(), 2.5)
	assert_gt(husk_a.global_position.distance_to(husk_b.global_position), 1.0)
	var husk_hp_before: float = husk_a.stats.hp
	husk_a.take_hit({"dmg": 10.0, "element": Arsenal.STYLE_EMBER})
	assert_lt(husk_a.stats.hp, husk_hp_before, "player god_mode must not protect spawned enemies")

	# Wake Matron explicitly even while clock is frozen; duplicate wake keeps status clear.
	assert_false(matron.is_awake())
	menu.sandbox_action_requested.emit(&"wake_matron")
	assert_true(matron.is_awake())
	assert_true(main.night.boss_awake)
	menu.sandbox_action_requested.emit(&"wake_matron")
	assert_true(menu.get_sandbox_status().contains("already awake"))

	# Reset Run rotates seed, closes menu, resets Matron, and preserves active Sandbox toggles.
	var seed_before: int = main.run_seed
	menu.sandbox_action_requested.emit(&"reset_run")
	assert_ne(main.run_seed, seed_before)
	assert_false(menu.is_open())
	assert_false(matron.is_awake())
	assert_true(main.sandbox.are_all_active())
	assert_true(player.stats.infinite_spirit)
	assert_true(player.stats.god_mode)
	assert_true(forms.arsenal.zero_cooldowns)
	assert_true(lantern.rules.infinite_charges)
	assert_true(main.night.clock_frozen)
	assert_true(player.allow_dodge_cancel)
	assert_true(hud.is_sandbox_badge_visible())
