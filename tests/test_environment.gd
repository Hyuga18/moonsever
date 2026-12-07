extends GutTest

# MS-28 Batch A2: pure EnvironmentRules + live YugureField environment effects
# (burning grass, frozen rice-terrace/pond water, electrified puddles).


const EnvRulesScript := preload("res://scripts/world/environment_rules.gd")


func _sample_water() -> Array[Dictionary]:
	return [
		{
			"kind": &"rice_terrace",
			"center": Vector2(-80.0, 0.0),
			"half_size": Vector2(20.0, 40.0),
			"surface_y": -0.15,
		},
	]


func test_ember_ignites_grass_spreads_within_cap_burns_bare_and_frost_extinguishes() -> void:
	var env := EnvRulesScript.new()
	var water: Array[Dictionary] = _sample_water()
	var grass_pt := Vector2(40.0, 40.0)

	# Igniting in water or Boss Square does nothing.
	assert_eq(env.ignite_grass(Vector2(-80.0, 0.0), 1.5, water), 0)
	assert_eq(env.ignite_grass(YugureLayout.BOSS_SQUARE_CENTER, 2.0, water), 0)

	# Ignite grass cell, verify burning + enemy hazard.
	assert_gt(env.ignite_grass(grass_pt, 1.0, water), 0)
	assert_true(env.is_burning_at(grass_pt))
	var haz: Dictionary = env.enemy_hazard_at(grass_pt, false, water)
	assert_eq(haz.get("element", &""), Arsenal.STYLE_EMBER)
	assert_gt(float(haz.get("dmg", 0.0)), 0.0)

	# Spread ticks expand fire up to GRASS_MAX_BURNING cap (64), then burn out naturally instead of marching forever.
	for _i: int in range(12):
		env.tick(Tuning.GRASS_SPREAD_TICK, water)
	assert_gt(env.burning_cells.size(), 1, "Fire spreads to neighboring grass cells")
	assert_lte(env.burning_cells.size(), Tuning.GRASS_MAX_BURNING, "Cap burning cells at 64")
	for _j: int in range(12):
		env.tick(Tuning.GRASS_SPREAD_TICK, water)
	assert_eq(env.burning_cells.size(), 0, "Bounded grass wildfire must extinguish instead of burning the map forever")

	# Frost extinguishes burning grass without marking it bare.
	var ext_pt := Vector2(80.0, 80.0)
	var ext_env := EnvRulesScript.new()
	assert_eq(ext_env.ignite_grass(ext_pt, 0.5, water), 1)
	assert_gt(ext_env.extinguish_grass(ext_pt, 1.5), 0)
	assert_false(ext_env.is_burning_at(ext_pt))
	assert_false(ext_env.is_burned_at(ext_pt), "Extinguished grass is not burned bare")

	# After burn duration, original cell becomes bare for the rest of the night and cannot reignite.
	var fresh := EnvRulesScript.new()
	assert_eq(fresh.ignite_grass(grass_pt, 0.5, water), 1)
	fresh.tick(Tuning.GRASS_BURN_TIME + 0.1, water)
	assert_false(fresh.is_burning_at(grass_pt))
	assert_true(fresh.is_burned_at(grass_pt))
	assert_eq(fresh.ignite_grass(grass_pt, 0.5, water), 0, "Bare burned grass stays bare for the night")


func test_frost_freezes_water_into_bridge_and_ember_melts_it() -> void:
	var env := EnvRulesScript.new()
	var water: Array[Dictionary] = _sample_water()
	var wet_pt := Vector2(-80.0, 0.0)

	assert_almost_eq(env.water_speed_scale(wet_pt, water), Tuning.WATER_SPEED_SCALE, 0.001)
	assert_false(env.freeze_water(Vector2(40.0, 40.0), Tuning.ICE_PATCH_RADIUS, water), "Dry land does not freeze")
	assert_true(env.freeze_water(wet_pt, Tuning.ICE_PATCH_RADIUS, water))
	assert_true(env.is_frozen_water_at(wet_pt))
	assert_almost_eq(env.water_speed_scale(wet_pt, water), 1.0, 0.001, "Frozen water removes slowdown (ice bridge)")

	# Drowner inside frozen water gets Frost counter hazard; non-Drowner does not.
	var drowner_haz: Dictionary = env.enemy_hazard_at(wet_pt, true, water)
	assert_eq(drowner_haz.get("element", &""), Arsenal.STYLE_FROST)
	assert_true(env.enemy_hazard_at(wet_pt, false, water).is_empty())

	# Ember melts frozen water.
	assert_gt(env.melt_ice(wet_pt, 1.5), 0)
	assert_false(env.is_frozen_water_at(wet_pt))
	assert_almost_eq(env.water_speed_scale(wet_pt, water), Tuning.WATER_SPEED_SCALE, 0.001)

	# Ice patch expires after ICE_PATCH_TIME.
	assert_true(env.freeze_water(wet_pt, Tuning.ICE_PATCH_RADIUS, water))
	env.tick(Tuning.ICE_PATCH_TIME + 0.1, water)
	assert_false(env.is_frozen_water_at(wet_pt))

	# Freezing near shore clamps the patch center onto water and never flags dry terrain as frozen water.
	var shore_dry := Vector2(-58.0, 0.0) # 2 m outside rice terrace (x in [-100, -60])
	assert_false(YugureLayout.is_in_water(shore_dry, water))
	assert_true(env.freeze_water(shore_dry, Tuning.ICE_PATCH_RADIUS, water))
	assert_eq(env.ice_patches.size(), 1)
	assert_true(YugureLayout.is_in_water(env.ice_patches[0]["center"] as Vector2, water), "Ice patch center must clamp inside water")
	assert_false(env.is_frozen_water_at(shore_dry, water), "Dry land outside water must not report as frozen water")
	# Timer-only refresh with unchanged geometry must not mark visuals dirty.
	env.visual_dirty = false
	assert_true(env.freeze_water(shore_dry, Tuning.ICE_PATCH_RADIUS, water))
	assert_false(env.visual_dirty, "Refreshing ice timer without geometry change must not trigger visual rebuild")


func test_storm_electrifies_water_and_expires_cleanly() -> void:
	var env := EnvRulesScript.new()
	var water: Array[Dictionary] = _sample_water()
	var wet_pt := Vector2(-80.0, 0.0)

	assert_false(env.electrify_water(Vector2(40.0, 40.0), water), "Dry ground does not electrify")
	assert_true(env.electrify_water(wet_pt, water))
	assert_true(env.is_electrified_at(wet_pt, water))
	env.visual_dirty = false
	assert_true(env.electrify_water(wet_pt, water))
	assert_false(env.visual_dirty, "Refreshing shock zone timer must not trigger visual rebuild")
	var haz: Dictionary = env.enemy_hazard_at(wet_pt, false, water)
	assert_eq(haz.get("element", &""), Arsenal.STYLE_STORM)
	assert_gt(float(haz.get("dmg", 0.0)), 0.0)

	# Freezing water suppresses shock inside the ice patch.
	assert_true(env.freeze_water(wet_pt, Tuning.ICE_PATCH_RADIUS, water))
	assert_false(env.is_electrified_at(wet_pt, water))

	# Expires after SHOCK_TIME.
	env.tick(Tuning.SHOCK_TIME + 0.1, water)
	assert_eq(env.shock_zones.size(), 0)


# --- A2 live field integration tests ---------------------------------------

const MainScene := preload("res://scenes/main.tscn")


func after_each() -> void:
	get_tree().paused = false
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_live_burning_grass_frozen_water_drowner_and_electrified_puddle() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame
	main.start_run(104729)

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var field: YugureField = main.get_node("Field") as YugureField
	spawner.clear_all()

	# 1. Burning grass hurts and Ember-marks enemies, never Tōya.
	var grass_pt := Vector2(40.0, 40.0)
	var gy: float = YugureField.height_at(grass_pt.x, grass_pt.y)
	player.global_position = Vector3(grass_pt.x, gy + 0.1, grass_pt.y)
	var player_hp_before: float = player.stats.hp
	var husk: HuskEnemy = spawner.spawn_husk_at(grass_pt + Vector2(0.5, 0.0), true, false)
	husk.stats.hp = 100.0
	assert_true(field.apply_element_impact(Arsenal.STYLE_EMBER, Vector3(grass_pt.x, gy, grass_pt.y), 1.5))
	main._physics_process(Tuning.ENV_TICK + 0.02)
	assert_lt(husk.stats.hp, 100.0, "Burning grass hurts enemies standing in it")
	assert_eq(forms.status_of_target(husk), Arsenal.STYLE_EMBER, "Burning grass Ember-marks enemies")
	assert_almost_eq(player.stats.hp, player_hp_before, 0.001, "Burning grass never hurts Tōya")

	# 2. Frozen rice-terrace water removes slowdown and counters a Drowner inside it.
	spawner.clear_all()
	var wz: Dictionary = field.water_zones[0]
	var wet_pt: Vector2 = wz["center"] as Vector2
	var wy: float = YugureField.height_at(wet_pt.x, wet_pt.y)
	assert_almost_eq(field.water_speed_scale_at(wet_pt), Tuning.WATER_SPEED_SCALE, 0.001)
	var drowner: BlightActor = spawner.spawn_blight_at(BlightRules.KIND_DROWNER, wet_pt)
	drowner.state = BlightRules.DROWNER_PULL
	assert_true(field.apply_element_impact(Arsenal.STYLE_FROST, Vector3(wet_pt.x, wy, wet_pt.y), Tuning.ICE_PATCH_RADIUS))
	assert_almost_eq(field.water_speed_scale_at(wet_pt), 1.0, 0.001, "Frozen terrace acts as full-speed ice bridge")
	main._physics_process(Tuning.ENV_TICK + 0.02)
	assert_eq(drowner.state, BlightRules.DROWNER_STAGGER, "Frozen water counters Drowner via Frost environment hit")

	# 3. Storm electrifies water and shocks + Charges enemies, never Tōya.
	spawner.clear_all()
	var shock_pt := wet_pt + Vector2(0.0, 8.0)
	var sy: float = YugureField.height_at(shock_pt.x, shock_pt.y)
	player.global_position = Vector3(shock_pt.x, sy + 0.1, shock_pt.y)
	player_hp_before = player.stats.hp
	var wet_husk: HuskEnemy = spawner.spawn_husk_at(shock_pt + Vector2(1.0, 0.0), true, false)
	wet_husk.stats.hp = 100.0
	assert_true(field.apply_element_impact(Arsenal.STYLE_STORM, Vector3(shock_pt.x, sy, shock_pt.y), 2.0))
	main._physics_process(Tuning.ENV_TICK + 0.02)
	assert_lt(wet_husk.stats.hp, 100.0, "Electrified water damages enemies inside")
	assert_eq(forms.status_of_target(wet_husk), Arsenal.STYLE_STORM, "Electrified water applies Charged")
	assert_almost_eq(player.stats.hp, player_hp_before, 0.001, "Electrified water never hurts Tōya")

	# 4. Passive environment ticks (env: true) must NOT reset out-of-combat regen.
	spawner.clear_all()
	var regen_pt := Vector2(46.0, 46.0)
	var ry: float = YugureField.height_at(regen_pt.x, regen_pt.y)
	player.global_position = Vector3(regen_pt.x + 8.0, ry + 0.1, regen_pt.y)
	player.stats.hp = 60.0
	main._last_player_hp = player.stats.hp
	player.stats.spirit = 20.0
	main._time_since_combat = Tuning.REGEN_IDLE_DELAY + 1.0
	var env_victim: HuskEnemy = spawner.spawn_husk_at(regen_pt, true, false)
	env_victim.stats.hp = 100.0
	assert_true(field.apply_element_impact(Arsenal.STYLE_EMBER, Vector3(regen_pt.x, ry, regen_pt.y), 1.5))
	main._physics_process(Tuning.ENV_TICK + 0.02)
	assert_lt(env_victim.stats.hp, 100.0, "Burning grass ticked on enemy")
	assert_gte(main._time_since_combat, Tuning.REGEN_IDLE_DELAY, "Passive env tick must not reset _time_since_combat")
	assert_gt(player.stats.hp, 60.0, "Out-of-combat HP regen continues through passive env ticks")
	assert_gt(player.stats.spirit, 20.0, "Out-of-combat Spirit regen continues through passive env ticks")

	# 5. Frost F3 Ice Slide leaves chilling ice trail and freezes water crossed; Stillwater freezes water immediately on cast.
	spawner.clear_all()
	field.env_rules.reset()
	var slide_start := wet_pt + Vector2(0.0, 4.0)
	var sly: float = YugureField.height_at(slide_start.x, slide_start.y)
	player.global_position = Vector3(slide_start.x, sly + 0.1, slide_start.y)
	player.facing = Vector2(0.0, -1.0)
	player.stats.spirit = 100.0
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_FROST, Arsenal.STYLE_STORM))
	forms.arsenal.active = Arsenal.STYLE_FROST
	var trail_target: HuskEnemy = spawner.spawn_husk_at(slide_start + Vector2(0.0, -1.8), true, false)
	trail_target.stats.hp = 100.0
	Input.action_press(InputActions.FORM3)
	forms._physics_process(0.016)
	Input.action_release(InputActions.FORM3)
	for _st: int in range(16):
		player._physics_process(0.04)
		forms._physics_process(0.04)
	assert_true(field.env_rules.is_frozen_water_at(wet_pt, field.water_zones), "Ice Slide must freeze water crossed")
	assert_lt(trail_target.stats.hp, 100.0, "Ice Slide trail damages enemies standing in it")
	assert_true(
		forms.status_of_target(trail_target) == Arsenal.STYLE_FROST or forms.is_target_frozen(trail_target),
		"Ice Slide trail chills enemies",
	)

	field.env_rules.reset()
	var still_pt := wet_pt + Vector2(0.0, -10.0)
	player.global_position = Vector3(still_pt.x, YugureField.height_at(still_pt.x, still_pt.y) + 0.1, still_pt.y)
	main.realm.end_active()
	main.realm.fill()
	forms.arsenal.active = Arsenal.STYLE_FROST
	assert_true(main.try_activate_realm())
	assert_true(field.env_rules.is_frozen_water_at(still_pt, field.water_zones), "Stillwater must freeze water inside immediately on activation")
