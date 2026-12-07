extends GutTest

const MainScene := preload("res://scenes/main.tscn")
const HuskScene := preload("res://scenes/enemies/husk.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_lantern_oil_drain_flare_spend_risk_tiers_and_shrine_refill() -> void:
	var pressure := NightPressure.new()
	assert_almost_eq(pressure.oil, Tuning.LANTERN_OIL_MAX, 0.001)
	assert_eq(pressure.oil_state(), NightPressure.OIL_STEADY)
	assert_almost_eq(pressure.oil_enemy_damage_mult(), 1.0, 0.001)
	assert_almost_eq(pressure.oil_radius_mult(), 1.0, 0.001)

	# Continuous drain pauses when clock is frozen or inside a kindled shrine safe zone.
	pressure.tick_oil(10.0, true, false, false)
	assert_almost_eq(pressure.oil, Tuning.LANTERN_OIL_MAX, 0.001)
	pressure.tick_oil(10.0, false, true, false)
	assert_almost_eq(pressure.oil, Tuning.LANTERN_OIL_MAX, 0.001)

	# Active drain lowers oil; Flare also consumes oil unless Sandbox infinite_flare is on.
	pressure.tick_oil(10.0, false, false, false)
	assert_lt(pressure.oil, Tuning.LANTERN_OIL_MAX)
	var after_tick: float = pressure.oil
	pressure.spend_flare_oil(true)
	assert_almost_eq(pressure.oil, after_tick, 0.001)
	pressure.spend_flare_oil(false)
	assert_almost_eq(pressure.oil, after_tick - Tuning.LANTERN_OIL_FLARE_COST, 0.01)

	# Low oil (<= 25%) strengthens Blights and shrinks lantern radius.
	pressure.oil = 20.0
	assert_eq(pressure.oil_state(), NightPressure.OIL_LOW)
	assert_gt(pressure.oil_enemy_damage_mult(), 1.0)
	assert_lt(pressure.oil_radius_mult(), 1.0)

	# Empty oil (0%) triggers max Blight strength bonus and tightest lantern circle.
	pressure.oil = 0.0
	assert_eq(pressure.oil_state(), NightPressure.OIL_EMPTY)
	assert_gt(pressure.oil_enemy_damage_mult(), 1.25)
	assert_gt(pressure.oil_enemy_speed_mult(), 1.05)
	assert_lt(pressure.oil_radius_mult(), 0.7)

	# Kindling a shrine restores oil cleanly capped at max.
	pressure.refill_oil(Tuning.SHRINE_OIL_REFILL)
	assert_almost_eq(pressure.oil, Tuning.SHRINE_OIL_REFILL, 0.01)


func test_blight_moon_stages_slow_with_kindled_shrines_and_dawn_reaches_last_light() -> void:
	var pressure := NightPressure.new()
	assert_eq(pressure.blight_stage(0.0), 0)
	assert_almost_eq(pressure.blight_enemy_damage_mult(0.0), 1.0, 0.001)
	assert_almost_eq(pressure.dawn_damage_mult(0.0), 1.0, 0.001)
	assert_false(pressure.is_last_light(0.0))

	# Late night (t01 = 0.85) reaches Blight Peak (stage 3) with 0 shrines and activates Last Light.
	assert_eq(pressure.blight_stage(0.85), 3)
	assert_gt(pressure.blight_enemy_damage_mult(0.85), 1.3)
	assert_gt(pressure.blight_enemy_speed_mult(0.85), 1.1)
	assert_true(pressure.is_last_light(0.75))
	assert_almost_eq(pressure.dawn_damage_mult(0.75), Tuning.DAWN_MAX_DMG_MULT, 0.01)

	# Kindling 3 dead shrines slows Blight moon progression significantly.
	pressure.shrines_kindled = 3
	assert_lt(pressure.blight_stage(0.85), 3)
	assert_lt(pressure.blight_enemy_damage_mult(0.85), 1.25)

	# NaN/INF safety.
	assert_eq(pressure.blight_stage(NAN), 0)
	assert_almost_eq(pressure.dawn_damage_mult(INF), 1.0, 0.001)


func test_shrine_blessings_are_deterministic_distinct_and_apply_modifiers() -> void:
	var a: Array[Dictionary] = NightPressure.roll_shrine_choices(42, 0)
	var b: Array[Dictionary] = NightPressure.roll_shrine_choices(42, 0)
	assert_eq(a.size(), 3)
	assert_eq(a, b)
	assert_ne(a[0]["id"], a[1]["id"])
	assert_ne(a[1]["id"], a[2]["id"])

	var pressure := NightPressure.new()
	assert_true(pressure.apply_blessing(NightPressure.BLESSING_KINDLED_EDGE))
	assert_gt(pressure.blessing_damage_mult(), 1.1)
	assert_true(pressure.apply_blessing(NightPressure.BLESSING_SWIFT_STEP))
	assert_lt(pressure.blessing_cooldown_mult(), 0.9)
	assert_false(pressure.apply_blessing(&"unknown_blessing"))


func test_seeded_shrines_place_two_to_three_clear_of_boss_nests_and_water() -> void:
	var seen_counts: Dictionary = {}
	for s: int in range(1, 20):
		var layout: Dictionary = YugureLayout.generate(s * 73 + 5)
		var shrines: Array = layout["shrines"] as Array
		assert_gte(shrines.size(), Tuning.SHRINES_MIN)
		assert_lte(shrines.size(), Tuning.SHRINES_MAX)
		seen_counts[shrines.size()] = true

		var water_zones: Array[Dictionary] = []
		for wz: Variant in layout["water_zones"] as Array:
			water_zones.append(wz as Dictionary)
		for sh_v: Variant in shrines:
			var sh: Dictionary = sh_v as Dictionary
			var c: Vector2 = sh["center"] as Vector2
			assert_lt(absf(c.x), YugureLayout.FIELD_HALF - 16.0)
			assert_lt(absf(c.y), YugureLayout.FIELD_HALF - 16.0)
			assert_gt(c.length(), YugureLayout.BOSS_SQUARE_RADIUS + 20.0)
			assert_false(YugureLayout.is_in_water(c, water_zones))
	assert_true(seen_counts.has(2) and seen_counts.has(3), "Seeds should produce both 2-shrine and 3-shrine runs")


func test_main_scene_shrine_kindling_safe_zone_oil_hud_and_last_light() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().physics_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay
	var interact_overlay: InteractOverlay = main.get_node("InteractOverlay") as InteractOverlay
	var interactables: WorldInteractables = main.get_node("Field/Interactables") as WorldInteractables

	assert_gte(interactables.shrine_count(), 2)
	var sh0: Dictionary = interactables.get_shrines()[0]
	var sh_pos: Vector2 = sh0["center"] as Vector2

	# Deplete player HP and oil, walk next to shrine 0, press interact -> kindles, heals, refills oil, opens 3 blessings.
	player.stats.hp = 50.0
	main.pressure.oil = 15.0
	player.global_position = Vector3(sh_pos.x, YugureLayout.height_at(sh_pos.x, sh_pos.y) + 0.05, sh_pos.y + 1.5)
	main._physics_process(0.016)
	assert_true(hud.is_interact_prompt_visible())

	assert_true(main.try_interact())
	assert_eq(main.pressure.shrines_kindled, 1)
	assert_gt(player.stats.hp, 70.0)
	assert_gt(main.pressure.oil, 50.0)
	assert_true(interact_overlay.is_open())
	assert_true(get_tree().paused)

	# Pick first blessing choice -> applies modifier and resumes play cleanly.
	interact_overlay.choose_blessing(0)
	assert_false(interact_overlay.is_open())
	assert_false(get_tree().paused)
	assert_eq(main.pressure.applied_blessings.size(), 1)

	# Advance night into Last Light -> HUD surfaces Dawn/Last Light and Blight stage clearly.
	main.night.t = Tuning.NIGHT_BOSS_WAKE_AT
	main._physics_process(0.016)
	assert_true(hud.get_dawn_status_text().contains("Last Light"))
	assert_false(hud.get_oil_text().is_empty())
	assert_false(hud.get_blight_stage_text().is_empty())

	# Last Light discounts Form Spirit cost and kindled shrine grants in-light multiplier even at empty oil.
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController
	assert_almost_eq(forms.arsenal.cost_mult, Tuning.LAST_LIGHT_SPIRIT_DISCOUNT, 0.001)
	main.pressure.oil = 0.0
	var far_from_shrine := Vector3(sh_pos.x + 40.0, 0.0, sh_pos.y + 40.0)
	var inside_shrine := Vector3(sh_pos.x + 2.0, 0.0, sh_pos.y + 2.0)
	assert_almost_eq(lantern.get_light_mult_3d(far_from_shrine, inside_shrine), Tuning.LANTERN_IN_LIGHT_MULT, 0.001)

	# Swift Step reduces Arsenal.form_cooldown and HUD uses reduced max cooldown duration.
	var base_f3_cd: float = forms.arsenal.form_cooldown(Arsenal.STYLE_EMBER, 3)
	main.pressure.apply_blessing(NightPressure.BLESSING_SWIFT_STEP)
	main._physics_process(0.016)
	assert_almost_eq(forms.arsenal.form_cooldown(Arsenal.STYLE_EMBER, 3), base_f3_cd * 0.80, 0.01)

	# Dead (0 HP) player cannot interact with another unlit shrine before night.resolve() runs.
	var sh1: Dictionary = interactables.get_shrines()[1]
	var sh1_pos: Vector2 = sh1["center"] as Vector2
	player.global_position = Vector3(sh1_pos.x, YugureLayout.height_at(sh1_pos.x, sh1_pos.y) + 0.05, sh1_pos.y + 1.5)
	player.stats.hp = 0.0
	assert_false(main.try_interact(), "0 HP player must not resurrect by kindling a shrine")
	assert_eq(main.pressure.shrines_kindled, 1)


func test_blight_and_oil_multipliers_scale_live_husk_damage() -> void:
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	var husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	add_child_autofree(player)
	add_child_autofree(husk)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	husk.global_position = Vector3(0.0, 0.0, 1.0)
	husk.wake()
	await get_tree().physics_frame

	var hp_before: float = player.stats.hp
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	for _i: int in range(60):
		husk.step_ai(0.05, player, forms, true, 1.0, 1.0, 1.0, 1.5)
		if player.stats.hp < hp_before:
			break
	assert_almost_eq(hp_before - player.stats.hp, Tuning.HUSK_GRAB_DMG * 1.5, 0.05, "Husk grab damage must scale with damage_mult")
