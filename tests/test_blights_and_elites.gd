extends GutTest

const PlayerScene := preload("res://scenes/player/player.tscn")
const MainScene := preload("res://scenes/main.tscn")


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_hollow_warden_fsm_armor_and_parry_or_storm_interrupt() -> void:
	var normal_hit: Dictionary = BlightRules.warden_apply_armor(60.0, 20.0, Arsenal.STYLE_EMBER, false, false, false)
	assert_lt(float(normal_hit["body_dmg"]), 12.0)
	assert_gt(float(normal_hit["armor"]), 40.0)

	var heavy_hit: Dictionary = BlightRules.warden_apply_armor(60.0, 20.0, Arsenal.STYLE_EMBER, true, false, false)
	assert_lt(float(heavy_hit["armor"]), float(normal_hit["armor"]))

	var shatter_hit: Dictionary = BlightRules.warden_apply_armor(60.0, 20.0, &"storm", false, false, true)
	assert_almost_eq(float(shatter_hit["armor"]), 0.0, 0.001)
	assert_true(bool(shatter_hit["armor_broke"]))

	var exposed_hit: Dictionary = BlightRules.warden_apply_armor(0.0, 20.0, Arsenal.STYLE_MOON, false, false, false)
	assert_almost_eq(float(exposed_hit["body_dmg"]), 20.0, 0.001)

	assert_true(BlightRules.warden_can_interrupt(BlightRules.WARDEN_WINDUP, Arsenal.STYLE_MOON, true))
	assert_true(BlightRules.warden_can_interrupt(BlightRules.WARDEN_CHARGE, &"storm", false))
	assert_false(BlightRules.warden_can_interrupt(BlightRules.WARDEN_STALK, Arsenal.STYLE_EMBER, false))

	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_IDLE, {"hp": 100.0, "dist": 10.0, "awake": true}), BlightRules.WARDEN_STALK)
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_STALK, {"hp": 100.0, "dist": 6.0, "charge_ready": true}), BlightRules.WARDEN_WINDUP)
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_WINDUP, {"hp": 100.0, "dist": 6.0, "state_t": 1.0}), BlightRules.WARDEN_CHARGE)
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_CHARGE, {"hp": 100.0, "dist": 6.0, "staggered": true}), BlightRules.WARDEN_STAGGER)
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_STALK, {"hp": 0.0, "dist": 4.0}), BlightRules.WARDEN_DEAD)

	# NaN state_t and negative dist never break FSM guards.
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_WINDUP, {"hp": 100.0, "dist": 6.0, "state_t": NAN}), BlightRules.WARDEN_WINDUP)
	assert_eq(BlightRules.warden_next(BlightRules.WARDEN_STALK, {"hp": 100.0, "dist": -3.0}), BlightRules.WARDEN_IDLE)


func test_mimic_disguise_flare_expose_and_drowner_pull_counter() -> void:
	assert_eq(BlightRules.mimic_next(BlightRules.MIMIC_DISGUISED, {"hp": 70.0, "dist": 12.0, "exposed": false}), BlightRules.MIMIC_DISGUISED)
	assert_eq(BlightRules.mimic_next(BlightRules.MIMIC_DISGUISED, {"hp": 70.0, "dist": 2.5, "exposed": false}), BlightRules.MIMIC_AMBUSH)
	assert_eq(BlightRules.mimic_next(BlightRules.MIMIC_DISGUISED, {"hp": 70.0, "dist": 9.0, "exposed": true, "staggered": true}), BlightRules.MIMIC_STAGGER)

	assert_eq(BlightRules.drowner_next(BlightRules.DROWNER_SUBMERGED, {"hp": 55.0, "dist": 20.0}), BlightRules.DROWNER_SUBMERGED)
	assert_eq(BlightRules.drowner_next(BlightRules.DROWNER_SUBMERGED, {"hp": 55.0, "dist": 10.0, "pull_ready": true}), BlightRules.DROWNER_PULL)
	assert_eq(BlightRules.drowner_next(BlightRules.DROWNER_PULL, {"hp": 55.0, "dist": 2.0}), BlightRules.DROWNER_STRIKE)
	assert_true(BlightRules.drowner_is_countered(Arsenal.STYLE_EMBER, true))
	assert_true(BlightRules.drowner_is_countered(&"frost", false))
	assert_true(BlightRules.drowner_is_countered(&"stone", false))
	assert_false(BlightRules.drowner_is_countered(Arsenal.STYLE_EMBER, false))


func test_swarmling_explosion_and_masked_elite_power_stripping() -> void:
	assert_gt(BlightRules.swarm_explosion_damage(1.0, 1.0), 0.0)
	assert_almost_eq(BlightRules.swarm_explosion_damage(5.0, 1.0), 0.0, 0.001)
	assert_almost_eq(BlightRules.swarm_explosion_damage(NAN, 1.0), 0.0, 0.001)

	var p0: StringName = BlightRules.roll_elite_power(42, 0)
	var p1: StringName = BlightRules.roll_elite_power(42, 0)
	assert_eq(p0, p1)
	assert_true(BlightRules.MASK_POWERS.has(p0))

	# Monotonicity: a 20 dmg mask-breaking hit must deal at least as much body damage as a 19 dmg non-breaking hit.
	var non_break: Dictionary = BlightRules.mask_take_hit(20.0, 19.0, false, false, false)
	var exact_break: Dictionary = BlightRules.mask_take_hit(20.0, 20.0, false, false, false)
	assert_true(bool(exact_break["broke"]))
	assert_gt(float(exact_break["overflow_dmg"]), float(non_break["overflow_dmg"]))

	var r1: Dictionary = BlightRules.mask_take_hit(50.0, 20.0, false, false, false)
	var r2: Dictionary = BlightRules.mask_take_hit(50.0, 20.0, true, false, false)
	assert_lt(float(r2["mask_hp"]), float(r1["mask_hp"]))


func test_seeded_v04_encounters_are_deterministic_and_clear_of_player_spawn() -> void:
	var a: Dictionary = YugureLayout.generate(77)
	var b: Dictionary = YugureLayout.generate(77)
	assert_eq(a["masked_elites"], b["masked_elites"])
	assert_eq(a["mimic"], b["mimic"])
	assert_eq(a["drowners"], b["drowners"])
	assert_eq(a["wardens"], b["wardens"])
	assert_eq(a["swarm_packs"], b["swarm_packs"])
	assert_gte((a["masked_elites"] as Array).size(), 2)

	for s: int in range(1, 11):
		var layout: Dictionary = YugureLayout.generate(s * 97 + 13)
		var spawn: Vector2 = layout["player_spawn"] as Vector2
		var water_zones: Array[Dictionary] = []
		for wz: Variant in layout["water_zones"] as Array:
			water_zones.append(wz as Dictionary)
		for dp_v: Variant in layout["drowners"] as Array:
			assert_true(YugureLayout.is_in_water(dp_v as Vector2, water_zones))
		for e_v: Variant in layout["masked_elites"] as Array:
			assert_gt(((e_v as Dictionary)["center"] as Vector2).distance_to(spawn), Tuning.NESTS_WAKE_DIST)
		for wp_v: Variant in layout["wardens"] as Array:
			assert_gt((wp_v as Vector2).distance_to(spawn), Tuning.NESTS_WAKE_DIST)
		for sp_v: Variant in layout["swarm_packs"] as Array:
			assert_gt((sp_v as Vector2).distance_to(spawn), Tuning.NESTS_WAKE_DIST)


func test_live_blight_actors_counters_lockon_vfx_and_ember_rewards() -> void:
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	await get_tree().physics_frame
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner

	# 1. Hollow Warden: armor mitigation, live Mirror Guard parry interrupt on charge.
	var warden := BlightActor.new()
	warden.setup(BlightRules.KIND_WARDEN, Vector2(0.0, 1.5))
	add_child_autofree(warden)
	var hp0: float = warden.stats.hp
	warden.take_hit({"dmg": 20.0, "element": Arsenal.STYLE_EMBER, "heavy": false, "eclipse": false, "resonance": false})
	assert_gt(warden.stats.hp, hp0 - 12.0, "Armored Warden must mitigate normal hits")
	var armor_before_parry: float = warden.armor
	forms.arsenal.active = Arsenal.STYLE_MOON
	forms._guarding = true
	forms._guard_start = player.sim_time
	warden.state = BlightRules.WARDEN_CHARGE
	warden.step_ai(0.016, player, forms, 1.0, 1.0, 1.0, 1.0)
	assert_eq(warden.state, BlightRules.WARDEN_STAGGER, "Mirror Guard parry must interrupt Warden charge")
	assert_lt(warden.armor, armor_before_parry)
	forms._guarding = false

	# 2. Mimic: un-lockable while disguised; Flare exposes & staggers; becomes lockable once revealed.
	var mimic := BlightActor.new()
	mimic.setup(BlightRules.KIND_MIMIC, Vector2(4.0, 0.0))
	add_child_autofree(mimic)
	assert_true(mimic.is_disguised())
	assert_false(CameraRig.is_lockable(mimic), "Disguised Mimic must not be lock-on targetable")
	mimic.apply_flare(Vector2(1.0, 0.0), 1.2)
	assert_false(mimic.is_disguised())
	assert_true(CameraRig.is_lockable(mimic))
	assert_eq(mimic.state, BlightRules.MIMIC_STAGGER)

	# 3. Drowner: Moonlight Realm scales pull speed; Frost counter staggers and starts pull cooldown.
	var drowner := BlightActor.new()
	drowner.setup(BlightRules.KIND_DROWNER, Vector2(0.0, 8.0))
	add_child_autofree(drowner)
	player.external_pull = Vector2.ZERO
	drowner.step_ai(0.05, player, forms, 0.35, 1.0, 1.0, 1.0)
	assert_eq(drowner.state, BlightRules.DROWNER_PULL)
	assert_almost_eq(player.external_pull.length(), Tuning.DROWNER_PULL_SPEED * 0.35, 0.05)
	drowner.take_hit({"dmg": 5.0, "element": &"frost", "heavy": false, "eclipse": false, "resonance": false})
	assert_eq(drowner.state, BlightRules.DROWNER_STAGGER)
	assert_gt(drowner._cd_left, 1.0, "Frost counter must put Drowner pull on cooldown")

	# 4. Swarmling killed BEFORE its first step_ai() tick still explodes and keeps burst VFX alive until expiry.
	var swarm := BlightActor.new()
	swarm.setup(BlightRules.KIND_SWARMLING, Vector2(0.0, 1.0))
	add_child_autofree(swarm)
	var p_hp_before: float = player.stats.hp
	swarm.take_hit({"dmg": 99.0, "element": Arsenal.STYLE_EMBER, "heavy": false, "eclipse": false, "resonance": false})
	assert_lt(player.stats.hp, p_hp_before, "Swarmling killed before first step_ai must still explode")
	assert_gt(swarm.active_vfx_count(), 0, "Death explosion VFX must survive past death tick")
	await get_tree().physics_frame
	assert_true(is_instance_valid(swarm), "Dead actor keeps ticking VFX until burst expires")

	# 5. Shadowstep elite wakes at 16 m and respects solid wall behind player.
	var wall := StaticBody3D.new()
	wall.collision_layer = Tuning.LAYER_WORLD
	var w_col := CollisionShape3D.new()
	var w_box := BoxShape3D.new()
	w_box.size = Vector3(8.0, 4.0, 2.0)
	w_col.shape = w_box
	w_col.position = Vector3(0.0, 2.0, 3.0)
	wall.add_child(w_col)
	add_child_autofree(wall)
	await get_tree().physics_frame

	var step_elite := BlightActor.new()
	step_elite.setup(BlightRules.KIND_WARDEN, Vector2(0.0, -16.0), BlightRules.MASK_SHADOWSTEP)
	add_child_autofree(step_elite)
	player.facing = Vector2(0.0, -1.0)
	step_elite._elite_power_cd = 0.0
	step_elite.step_ai(0.05, player, forms, 1.0, 1.0, 1.0, 1.0)
	assert_true(step_elite.awake, "Warden must wake on proximity stalk")
	# Behind (0, +3) is blocked by wall, so Shadowstep flanks laterally instead of embedding at (0, +3).
	assert_gt(Vector2(step_elite.global_position.x, step_elite.global_position.z).distance_to(Vector2(0.0, 3.0)), 1.5)

	# 6. Ironhide elite mask break + Ember reward + double-death idempotency.
	var elite := BlightActor.new()
	elite.setup(BlightRules.KIND_WARDEN, Vector2(-6.0, 0.0), BlightRules.MASK_IRONHIDE)
	add_child_autofree(elite)
	var rewards: Array[int] = []
	elite.defeated.connect(func(_a: Node3D, emb: int, _is_e: bool) -> void: rewards.append(emb))
	assert_true(elite.has_elite_mask())
	elite.take_hit({"dmg": 200.0, "element": Arsenal.STYLE_MOON, "heavy": true, "eclipse": true, "resonance": false})
	assert_false(elite.has_elite_mask())
	elite.take_hit({"dmg": 500.0, "element": Arsenal.STYLE_MOON, "heavy": true, "eclipse": false, "resonance": false})
	elite._die()
	assert_eq(rewards.size(), 1, "Double _die() must emit defeated only once")
	assert_gte(rewards[0], Tuning.EMBER_ELITE)


func test_enemy_spawner_emits_ember_signals_for_husk_wailer_and_mimic_interact() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().physics_frame

	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var player: PlayerController = main.get_node("Player") as PlayerController
	var killed_rewards: Array[int] = []
	spawner.enemy_killed.connect(func(emb: int, _e: bool) -> void: killed_rewards.append(emb))

	var h: HuskEnemy = spawner.spawn_husk_at(Vector2(10.0, 34.0), true, false)
	var w: WailerEnemy = spawner.spawn_wailer_at(Vector2(12.0, 34.0), true)
	h.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_EMBER})
	w.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_EMBER})
	assert_eq(killed_rewards, [Tuning.EMBER_HUSK, Tuning.EMBER_WAILER])

	# Disguised Mimic responds to F interact and displays decoy shrine prompt.
	var mimic: BlightActor = spawner.spawn_blight_at(BlightRules.KIND_MIMIC, Vector2(0.0, 38.0), &"", false)
	player.global_position = Vector3(0.0, YugureLayout.height_at(0.0, 36.5) + 0.05, 36.5)
	assert_eq(spawner.nearest_disguised_mimic_prompt(Vector2(0.0, 36.5)), "Kindle Shrine")
	assert_true(main.try_interact())
	assert_false(mimic.is_disguised())
