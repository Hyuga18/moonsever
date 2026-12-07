extends GutTest

# MS-28 Batch A (Storm + Frost): pure rules for element status, reactions,
# Style registry/offers, Realms and Sandbox. See
# docs/superpowers/plans/2026-12-07-ms28-batch-a-storm-frost.md.


func _hit(marks: Dictionary, id: int, element: StringName, now: float, freeze_time: float = Tuning.FROST_FREEZE_TIME) -> Dictionary:
	return Reactions.resolve_hit(marks, id, element, now, freeze_time)


# --- Element status -------------------------------------------------------

func test_three_frost_hits_freeze_then_refreeze_is_blocked_by_immunity() -> void:
	var marks: Dictionary = {}
	assert_false(bool(_hit(marks, 1, Arsenal.STYLE_FROST, 0.0)["froze"]))
	assert_eq(Reactions.status_of(marks, 1, 0.1), Arsenal.STYLE_FROST)
	assert_almost_eq(Reactions.time_scale(marks, 1, 0.1), Tuning.FROST_CHILL_SCALE, 0.001)
	_hit(marks, 1, Arsenal.STYLE_FROST, 0.2)
	var third: Dictionary = _hit(marks, 1, Arsenal.STYLE_FROST, 0.4)
	assert_true(bool(third["froze"]))
	assert_eq(Reactions.status_of(marks, 1, 0.5), Reactions.STATUS_FROZEN)
	assert_almost_eq(Reactions.time_scale(marks, 1, 0.5), 0.0, 0.001)

	var thaw: float = 0.4 + Tuning.FROST_FREEZE_TIME
	assert_false(Reactions.is_frozen(marks, 1, thaw + 0.01))
	for i: int in range(Tuning.FROST_FREEZE_STACKS):
		assert_false(bool(_hit(marks, 1, Arsenal.STYLE_FROST, thaw + 0.1 + 0.1 * i)["froze"]), "immune right after a freeze")
	var after_immune: float = thaw + Tuning.FROST_REFREEZE_IMMUNE + 0.1
	assert_true(bool(_hit(marks, 1, Arsenal.STYLE_FROST, after_immune)["froze"]), "Chill kept stacking, so the next hit after immunity freezes")


func test_elite_freeze_is_short_and_matron_is_never_frozen() -> void:
	var marks: Dictionary = {}
	for i: int in range(Tuning.FROST_FREEZE_STACKS):
		_hit(marks, 2, Arsenal.STYLE_FROST, 0.0, Tuning.FROST_FREEZE_TIME_ELITE)
	assert_true(Reactions.is_frozen(marks, 2, Tuning.FROST_FREEZE_TIME_ELITE - 0.05))
	assert_false(Reactions.is_frozen(marks, 2, Tuning.FROST_FREEZE_TIME_ELITE + 0.05))

	for i: int in range(Tuning.FROST_FREEZE_STACKS + 2):
		assert_false(bool(_hit(marks, 3, Arsenal.STYLE_FROST, 0.1 * i, 0.0)["froze"]))
	assert_eq(Reactions.status_of(marks, 3, 0.6), Arsenal.STYLE_FROST)
	assert_almost_eq(Reactions.time_scale(marks, 3, 0.6), Tuning.FROST_CHILL_SCALE, 0.001)


func test_marks_expire_and_bad_input_is_ignored() -> void:
	var marks: Dictionary = {}
	_hit(marks, 4, Arsenal.STYLE_STORM, 0.0)
	assert_eq(Reactions.status_of(marks, 4, 1.0), Arsenal.STYLE_STORM)
	assert_eq(Reactions.status_of(marks, 4, Tuning.STORM_CHARGE_TIME + 0.1), &"")
	assert_almost_eq(Reactions.time_scale(marks, 99, 0.0), 1.0, 0.001)
	var nan_res: Dictionary = _hit(marks, 5, Arsenal.STYLE_FROST, NAN)
	assert_eq(nan_res["reaction"], Reactions.REACT_NONE)
	assert_false(marks.has(5))


# --- Reactions ------------------------------------------------------------

func test_steam_burst_triggers_from_either_order_and_consumes_the_mark() -> void:
	var marks: Dictionary = {}
	_hit(marks, 1, Arsenal.STYLE_FROST, 0.0)
	assert_eq(_hit(marks, 1, Arsenal.STYLE_EMBER, 0.5)["reaction"], Reactions.REACT_STEAM)
	assert_eq(Reactions.status_of(marks, 1, 0.6), &"")

	_hit(marks, 2, Arsenal.STYLE_EMBER, 0.0)
	assert_eq(_hit(marks, 2, Arsenal.STYLE_FROST, 0.5)["reaction"], Reactions.REACT_STEAM)
	assert_eq(Reactions.status_of(marks, 2, 0.6), &"")


func test_steam_burst_on_frozen_target_thaws_it() -> void:
	var marks: Dictionary = {}
	for i: int in range(Tuning.FROST_FREEZE_STACKS):
		_hit(marks, 1, Arsenal.STYLE_FROST, 0.0)
	assert_eq(_hit(marks, 1, Arsenal.STYLE_EMBER, 0.2)["reaction"], Reactions.REACT_STEAM)
	assert_false(Reactions.is_frozen(marks, 1, 0.3))


func test_plasma_triggers_from_either_order() -> void:
	var marks: Dictionary = {}
	_hit(marks, 1, Arsenal.STYLE_STORM, 0.0)
	assert_eq(_hit(marks, 1, Arsenal.STYLE_EMBER, 0.5)["reaction"], Reactions.REACT_PLASMA)
	_hit(marks, 2, Arsenal.STYLE_EMBER, 0.0)
	assert_eq(_hit(marks, 2, Arsenal.STYLE_STORM, 0.5)["reaction"], Reactions.REACT_PLASMA)
	assert_eq(Reactions.status_of(marks, 2, 0.6), &"")


func test_shatter_needs_a_frozen_target_and_triples_damage() -> void:
	var marks: Dictionary = {}
	_hit(marks, 1, Arsenal.STYLE_FROST, 0.0)
	var chilled_storm: Dictionary = _hit(marks, 1, Arsenal.STYLE_STORM, 0.1)
	assert_eq(chilled_storm["reaction"], Reactions.REACT_NONE, "Chill alone does not Shatter")
	assert_eq(Reactions.status_of(marks, 1, 0.2), Arsenal.STYLE_STORM)

	for i: int in range(Tuning.FROST_FREEZE_STACKS):
		_hit(marks, 2, Arsenal.STYLE_FROST, 0.0)
	var shatter: Dictionary = _hit(marks, 2, Arsenal.STYLE_STORM, 0.5)
	assert_eq(shatter["reaction"], Reactions.REACT_SHATTER)
	assert_almost_eq(float(shatter["mult"]), Tuning.SHATTER_MULT, 0.001)
	assert_false(Reactions.is_frozen(marks, 2, 0.6), "Shatter ends the freeze")


func test_eclipse_consumes_any_element_mark() -> void:
	for el: StringName in [Arsenal.STYLE_EMBER, Arsenal.STYLE_STORM, Arsenal.STYLE_FROST]:
		var marks: Dictionary = {}
		_hit(marks, 1, el, 0.0)
		var res: Dictionary = _hit(marks, 1, Arsenal.STYLE_MOON, 0.5)
		assert_eq(res["reaction"], Reactions.REACT_ECLIPSE, String(el))
		assert_almost_eq(float(res["mult"]), Tuning.ECLIPSE_MULT, 0.001)
		assert_eq(_hit(marks, 1, Arsenal.STYLE_MOON, 0.6)["reaction"], Reactions.REACT_NONE)


func test_no_reaction_when_unmarked_and_reactions_never_chain() -> void:
	var marks: Dictionary = {}
	var res: Dictionary = _hit(marks, 1, Arsenal.STYLE_STORM, 0.0)
	assert_eq(res["reaction"], Reactions.REACT_NONE)
	assert_almost_eq(float(res["mult"]), 1.0, 0.001)
	assert_eq(Reactions.resolve_hit(marks, 1, Arsenal.STYLE_EMBER, 0.1, Tuning.FROST_FREEZE_TIME, false)["reaction"], Reactions.REACT_NONE, "allow_reaction=false only marks")
	assert_eq(Reactions.status_of(marks, 1, 0.2), Arsenal.STYLE_EMBER)


func test_non_reaction_ember_and_storm_hits_preserve_frozen_status() -> void:
	var marks: Dictionary = {}
	for _i: int in range(Tuning.FROST_FREEZE_STACKS):
		_hit(marks, 10, Arsenal.STYLE_FROST, 0.0)
	assert_true(Reactions.is_frozen(marks, 10, 0.1))
	# Burning grass / Plasma chain (allow_reaction=false) must not thaw a Frozen target.
	Reactions.resolve_hit(marks, 10, Arsenal.STYLE_EMBER, 0.2, Tuning.FROST_FREEZE_TIME, false)
	assert_true(Reactions.is_frozen(marks, 10, 0.25), "Non-reaction Ember hit must not wipe Frozen")
	# Electrified water (allow_reaction=false) must not thaw a Frozen target.
	Reactions.resolve_hit(marks, 10, Arsenal.STYLE_STORM, 0.3, Tuning.FROST_FREEZE_TIME, false)
	assert_true(Reactions.is_frozen(marks, 10, 0.35), "Non-reaction Storm hit must not wipe Frozen")


func test_chain_targets_picks_nearest_in_radius_excluding_source() -> void:
	var cands: Array[Dictionary] = [
		{"id": 1, "pos": Vector2(0.0, 0.0)},
		{"id": 2, "pos": Vector2(5.0, 0.0)},
		{"id": 3, "pos": Vector2(2.0, 0.0)},
		{"id": 4, "pos": Vector2(20.0, 0.0)},
		{"id": 5, "pos": Vector2(0.0, 3.0)},
	]
	var picked: Array[int] = Reactions.chain_targets(Vector2.ZERO, cands, 1, 2, 6.0)
	assert_eq(picked, [3, 5] as Array[int])
	assert_eq(Reactions.chain_targets(Vector2.ZERO, cands, 1, 0, 6.0).size(), 0)


# --- Arsenal: Style registry, swap and offers -----------------------------

func test_storm_and_frost_costs_and_cooldowns_come_from_tuning() -> void:
	var a := Arsenal.new()
	assert_almost_eq(a.form_cost(Arsenal.STYLE_STORM, 1), 0.0, 0.001)
	assert_almost_eq(a.form_cost(Arsenal.STYLE_STORM, 2), Tuning.STORM_F2_COST, 0.001)
	assert_almost_eq(a.form_cost(Arsenal.STYLE_FROST, 3), Tuning.FROST_F3_COST, 0.001)
	assert_almost_eq(a.form_cooldown(Arsenal.STYLE_STORM, 2), Tuning.STORM_F2_CD, 0.001)
	assert_almost_eq(a.form_cooldown(Arsenal.STYLE_FROST, 2), Tuning.FROST_F2_CD, 0.001)
	assert_almost_eq(a.form_cooldown(Arsenal.STYLE_FROST, 3), Tuning.FROST_F3_CD, 0.001)


func test_replace_slot_swaps_a_carried_style_and_follows_active() -> void:
	var a := Arsenal.new()
	assert_true(a.replace_slot(1, Arsenal.STYLE_STORM))
	assert_eq(a.carried, [Arsenal.STYLE_EMBER, Arsenal.STYLE_STORM] as Array[StringName])
	assert_eq(a.active, Arsenal.STYLE_EMBER)
	assert_true(a.replace_slot(0, Arsenal.STYLE_FROST))
	assert_eq(a.active, Arsenal.STYLE_FROST, "replacing the active slot equips the new Style")
	assert_false(a.replace_slot(0, Arsenal.STYLE_STORM), "cannot carry the same Style twice")
	assert_false(a.replace_slot(2, Arsenal.STYLE_MOON))
	assert_false(a.replace_slot(0, &"stone"), "Stone is not implemented yet")
	assert_true(a.switch_style(10.0))
	assert_eq(a.active, Arsenal.STYLE_STORM)


func test_set_carried_validates_pairs() -> void:
	var a := Arsenal.new()
	assert_true(a.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST))
	assert_eq(a.active, Arsenal.STYLE_STORM)
	assert_false(a.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_STORM))
	assert_false(a.set_carried(&"void", Arsenal.STYLE_MOON))
	assert_eq(a.carried, [Arsenal.STYLE_STORM, Arsenal.STYLE_FROST] as Array[StringName])


func test_style_offer_draws_only_learned_implemented_uncarried_styles() -> void:
	var carried: Array[StringName] = [Arsenal.STYLE_EMBER, Arsenal.STYLE_MOON]
	assert_eq(Arsenal.roll_style_offer(7, [] as Array[StringName], carried), &"")
	assert_eq(Arsenal.roll_style_offer(7, [&"stone"] as Array[StringName], carried), &"")
	assert_eq(Arsenal.roll_style_offer(7, [&"storm"] as Array[StringName], carried), Arsenal.STYLE_STORM)
	var both: Array[StringName] = [&"storm", &"frost"]
	assert_eq(Arsenal.roll_style_offer(42, both, carried), Arsenal.roll_style_offer(42, both, carried), "seeded")
	var seen: Dictionary = {}
	for s: int in range(40):
		seen[Arsenal.roll_style_offer(s, both, carried)] = true
	assert_true(seen.has(Arsenal.STYLE_STORM) and seen.has(Arsenal.STYLE_FROST))
	var storm_carried: Array[StringName] = [Arsenal.STYLE_EMBER, Arsenal.STYLE_STORM]
	assert_eq(Arsenal.roll_style_offer(3, both, storm_carried), Arsenal.STYLE_FROST)


func test_monk_cannot_teach_unimplemented_styles() -> void:
	var store := ProgressStore.new("")
	store.record_survivor(&"monk")
	store.add_embers(500)
	assert_false(ProgressStore.is_style_teachable(&"stone"))
	assert_true(ProgressStore.is_style_teachable(&"frost"))
	assert_false(store.unlock_style(&"stone"))
	assert_true(store.unlock_style(&"frost"))


# --- Realms -----------------------------------------------------------------

func test_storm_and_frost_realms_activate_and_tick_on_their_intervals() -> void:
	var r := RealmState.new()
	r.fill()
	assert_false(r.activate(&"stone", Vector2.ZERO))
	assert_true(r.activate(Arsenal.STYLE_STORM, Vector2.ZERO))
	assert_eq(r.tick(Tuning.REALM_STORM_TICK * 2.0 + 0.01), 2)
	assert_almost_eq(r.enemy_time_scale(Vector2.ZERO), 1.0, 0.001, "Storm Realm does not slow time")

	var f := RealmState.new()
	f.fill()
	assert_true(f.activate(Arsenal.STYLE_FROST, Vector2.ZERO))
	assert_eq(f.tick(Tuning.REALM_FROST_TICK * 3.0 + 0.01), 3)
	assert_almost_eq(f.enemy_time_scale(Vector2.ZERO), 1.0, 0.001, "Frost freezes through Chill, not time scale")

	var m := RealmState.new()
	m.fill()
	assert_true(m.activate(Arsenal.STYLE_MOON, Vector2.ZERO))
	assert_eq(m.tick(1.0), 0, "Moonlight Realm has no periodic ticks")


# --- Sandbox ----------------------------------------------------------------

func test_sandbox_all_styles_flag_is_a_regular_toggle() -> void:
	var sb := SandboxState.new()
	assert_true(SandboxState.KEYS.has(SandboxState.KEY_ALL_STYLES))
	assert_false(sb.get_flag(SandboxState.KEY_ALL_STYLES))
	assert_true(sb.set_flag(SandboxState.KEY_ALL_STYLES, true))
	assert_true(sb.all_styles)
	assert_true(sb.is_any_active())
	sb.set_all(false)
	assert_false(sb.all_styles)
	assert_ne(SandboxState.display_label(SandboxState.KEY_ALL_STYLES), String(SandboxState.KEY_ALL_STYLES))


# --- A1 live integration tests ---------------------------------------------

const MainScene := preload("res://scenes/main.tscn")
const WailerProjectileScene := preload("res://scenes/enemies/wailer_projectile.tscn")


func after_each() -> void:
	get_tree().paused = false
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func _boot_main(seed_val: int = 104729) -> Node3D:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame
	main.start_run(seed_val)
	return main


func _tap_action(player: PlayerController, forms: FormRunner, action: StringName) -> void:
	player._physics_process(0.12)
	player._physics_process(0.016)
	Input.action_press(action)
	forms._physics_process(0.016)
	Input.action_release(action)


func test_live_storm_interrupts_warden_and_frost_shatter_breaks_armor() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	spawner.clear_all()

	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	player.facing = Vector2(0.0, -1.0)
	var w_pos := origin_xz + Vector2(0.0, -2.0)
	var warden: BlightActor = spawner.spawn_blight_at(BlightRules.KIND_WARDEN, w_pos)
	warden.wake()
	warden.state = BlightRules.WARDEN_CHARGE

	# Storm F1 interrupts charging Hollow Warden and applies Charged.
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST))
	forms.arsenal.active = Arsenal.STYLE_STORM
	_tap_action(player, forms, InputActions.FORM1)
	assert_eq(warden.state, BlightRules.WARDEN_STAGGER, "Storm F1 should interrupt Warden charge")
	assert_eq(forms.status_of_target(warden), Arsenal.STYLE_STORM)
	assert_gt(warden.armor, 0.0, "Single Storm F1 should not yet strip full armor")

	# Switch to Frost and freeze the Warden with 3 Frost hits.
	assert_true(forms.arsenal.switch_style(player.sim_time + 1.0))
	warden.stats.hp = 500.0
	warden.armor = Tuning.WARDEN_ARMOR
	for i: int in range(Tuning.FROST_FREEZE_STACKS):
		player.sim_time += 0.6
		_tap_action(player, forms, InputActions.FORM1)
	assert_true(forms.is_target_frozen(warden), "3 Frost F1 hits should freeze the Warden")
	var frozen_pos: Vector3 = warden.global_position
	spawner._physics_process(0.1)
	assert_almost_eq(warden.global_position.distance_to(frozen_pos), 0.0, 0.01, "Frozen Warden stays rooted")

	# Switch back to Storm and Shatter: armor breaks to 0 in one hit!
	assert_true(forms.arsenal.switch_style(player.sim_time + 1.0))
	player.sim_time += 0.6
	_tap_action(player, forms, InputActions.FORM1)
	assert_almost_eq(warden.armor, 0.0, 0.001, "Shatter must break Hollow Warden armor")
	assert_false(forms.is_target_frozen(warden), "Shatter ends the freeze")


func test_live_frost_counters_drowner_and_ice_wall_blocks_projectile() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	spawner.clear_all()

	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	player.facing = Vector2(0.0, -1.0)
	var drowner: BlightActor = spawner.spawn_blight_at(BlightRules.KIND_DROWNER, origin_xz + Vector2(0.0, -2.0))
	drowner.state = BlightRules.DROWNER_PULL

	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_FROST, Arsenal.STYLE_STORM))
	forms.arsenal.active = Arsenal.STYLE_FROST
	_tap_action(player, forms, InputActions.FORM1)
	assert_eq(drowner.state, BlightRules.DROWNER_STAGGER, "Frost hit counters Drowner without touching blight_actor.gd")

	# Ice Wall (Frost F2) spawns on LAYER_WORLD, erupts with dmg+Chill, blocks WailerProjectile, and only 1 wall exists at a time.
	var wall_victim: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(0.0, -Tuning.FROST_F2_WALL_DIST), true, false)
	wall_victim.stats.hp = 100.0
	player.stats.spirit = 100.0
	forms.arsenal.zero_cooldowns = true
	_tap_action(player, forms, InputActions.FORM2)
	assert_true(forms.has_active_ice_wall())
	assert_lt(wall_victim.stats.hp, 100.0, "Ice Wall eruption must damage enemies in its footprint")
	assert_eq(forms.status_of_target(wall_victim), Arsenal.STYLE_FROST, "Ice Wall eruption must apply Chill")
	await get_tree().physics_frame
	await get_tree().process_frame
	var first_wall: StaticBody3D = forms._ice_wall
	assert_not_null(first_wall)
	assert_true(is_instance_valid(first_wall))

	var wall_y: float = YugureField.height_at(origin_xz.x, origin_xz.y - Tuning.FROST_F2_WALL_DIST) + 1.1
	var proj: WailerProjectile = WailerProjectileScene.instantiate() as WailerProjectile
	add_child_autofree(proj)
	proj.launch(Vector3(origin_xz.x, wall_y, origin_xz.y - Tuning.FROST_F2_WALL_DIST - 2.0), Vector3(0.0, 0.0, 1.0), null)
	var blocked: bool = false
	for _step: int in range(15):
		if not proj.step(0.04, player, forms):
			blocked = true
			break
	assert_true(blocked, "Ice Wall should block incoming WailerProjectile via LAYER_WORLD")

	# Casting a second wall disables and frees the first cleanly.
	_tap_action(player, forms, InputActions.FORM2)
	assert_true(forms.has_active_ice_wall())
	assert_ne(forms._ice_wall, first_wall, "Second Ice Wall must replace the first instance")
	assert_true(first_wall.is_queued_for_deletion(), "Replaced Ice Wall must be queued for deletion")
	assert_eq(first_wall.collision_layer, 0, "Replaced Ice Wall disables collision immediately")


func test_live_storm_tornado_thunder_dash_steam_burst_and_plasma() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	spawner.clear_all()

	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	player.facing = Vector2(0.0, -1.0)
	player.stats.spirit = 100.0
	forms.arsenal.zero_cooldowns = true

	# Storm F2 Tornado spawns and pulls/damages nearby Husk.
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_EMBER))
	forms.arsenal.active = Arsenal.STYLE_STORM
	var tornado_center_xz := origin_xz + Vector2(0.0, -Tuning.STORM_F2_DIST)
	var h1: HuskEnemy = spawner.spawn_husk_at(tornado_center_xz + Vector2(3.0, 0.0), true, false)
	var start_hp: float = h1.stats.hp
	var start_dist: float = Vector2(h1.global_position.x, h1.global_position.z).distance_to(tornado_center_xz)
	_tap_action(player, forms, InputActions.FORM2)
	assert_eq(forms.active_tornado_count(), 1)
	forms._physics_process(0.1)
	var after_dist: float = Vector2(h1.global_position.x, h1.global_position.z).distance_to(tornado_center_xz)
	assert_lt(after_dist, start_dist - 0.1, "Tornado must pull nearby enemies closer to its center")
	assert_lt(h1.stats.hp, start_hp, "Tornado should damage enemies inside its pull radius")

	# Storm F3 Thunder Dash passes through aligned enemies and Charges all of them.
	spawner.clear_all()
	var dash_origin_xz := Vector2(player.global_position.x, player.global_position.z)
	var d1: HuskEnemy = spawner.spawn_husk_at(dash_origin_xz + Vector2(0.0, -2.0), true, false)
	var d2: HuskEnemy = spawner.spawn_husk_at(dash_origin_xz + Vector2(0.0, -5.0), true, false)
	d1.stats.hp = 100.0
	d2.stats.hp = 100.0
	await get_tree().physics_frame
	await get_tree().process_frame
	_tap_action(player, forms, InputActions.FORM3)
	for _s: int in range(8):
		player._physics_process(0.04)
		forms._physics_process(0.04)
	assert_lt(player.global_position.z, d1.global_position.z - 1.5, "Thunder Dash must pass through first enemy collider")
	assert_lt(d1.stats.hp, 100.0, "Thunder Dash should damage first enemy passed through")
	assert_lt(d2.stats.hp, 100.0, "Thunder Dash must pass through first enemy and hit second aligned enemy")
	assert_eq(forms.status_of_target(d1), Arsenal.STYLE_STORM, "Thunder Dash should apply Charged to first enemy")
	assert_eq(forms.status_of_target(d2), Arsenal.STYLE_STORM, "Thunder Dash should apply Charged to second enemy")
	assert_true((player.collision_mask & Tuning.LAYER_ENEMY) != 0, "Enemy collision mask restores after Thunder Dash")

	# Plasma: Charged target hit by Resonance Ember F1 chains 50% pre-mult damage (single light/Dawn mult) & Ember mark.
	spawner.clear_all()
	var p_origin := Vector2(player.global_position.x, player.global_position.z)
	player.facing = Vector2(0.0, -1.0)
	var p1: HuskEnemy = spawner.spawn_husk_at(p_origin + Vector2(0.0, -1.8), true, false)
	var p2: HuskEnemy = spawner.spawn_husk_at(p_origin + Vector2(3.0, -1.8), true, false)
	p1.stats.hp = 200.0
	p2.stats.hp = 200.0
	Reactions.resolve_hit(forms.marks, p1.get_instance_id(), Arsenal.STYLE_STORM, player.sim_time)
	forms.arsenal.active = Arsenal.STYLE_EMBER
	player.has_free_resonance = true
	_tap_action(player, forms, InputActions.FORM1)
	var p2_dmg: float = 200.0 - p2.stats.hp
	assert_gt(p2_dmg, 0.0, "Plasma must chain damage to nearby enemy")
	var expected_mult: float = Tuning.LANTERN_IN_LIGHT_MULT * forms._damage_mult()
	var expected_chain_dmg: float = (Tuning.EMBER_F1_DMG * Tuning.RESONANCE_MULT * Tuning.PLASMA_CHAIN_MULT) * expected_mult
	assert_almost_eq(p2_dmg, expected_chain_dmg, 0.25, "Plasma chain must apply light and damage multipliers once, not twice")
	assert_eq(forms.status_of_target(p2), Arsenal.STYLE_EMBER, "Plasma chain applies Ember mark without re-chaining")

	# Steam Burst: consumes mark without re-marking target with Ember and does not thaw nearby Frozen enemy.
	spawner.clear_all()
	var s1: HuskEnemy = spawner.spawn_husk_at(p_origin + Vector2(0.0, -1.8), true, false)
	var s2: HuskEnemy = spawner.spawn_husk_at(p_origin + Vector2(2.2, -1.8), true, false)
	var s_frozen: HuskEnemy = spawner.spawn_husk_at(p_origin + Vector2(-2.2, -1.8), true, false)
	s1.stats.hp = 300.0
	s2.stats.hp = 300.0
	s_frozen.stats.hp = 300.0
	for _f: int in range(Tuning.FROST_FREEZE_STACKS):
		Reactions.resolve_hit(forms.marks, s_frozen.get_instance_id(), Arsenal.STYLE_FROST, player.sim_time)
	assert_true(forms.is_target_frozen(s_frozen))
	Reactions.resolve_hit(forms.marks, s1.get_instance_id(), Arsenal.STYLE_EMBER, player.sim_time)
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_FROST, Arsenal.STYLE_EMBER))
	forms.arsenal.active = Arsenal.STYLE_FROST
	player.sim_time += 0.5
	_tap_action(player, forms, InputActions.FORM1)
	assert_lt(s2.stats.hp, 300.0, "Steam Burst AoE damages nearby enemies")
	assert_eq(forms.status_of_target(s1), &"", "Steam Burst must consume mark and NOT re-apply Ember mark")
	assert_eq(forms.status_of_target(s2), &"", "Steam Burst AoE must NOT apply Ember mark to bystanders")
	assert_true(forms.is_target_frozen(s_frozen), "Steam Burst AoE must NOT silently thaw nearby Frozen enemies")
	spawner._physics_process(0.05)
	assert_eq(s2.state, EnemyAI.HUSK_STAGGER, "Steam Burst blinds nearby enemies via apply_flare")
	# Follow-up Frost hit must only apply Chill, never trigger a second Steam Burst.
	var s2_hp_before_followup: float = s2.stats.hp
	player.sim_time += 0.5
	_tap_action(player, forms, InputActions.FORM1)
	assert_almost_eq(s2.stats.hp, s2_hp_before_followup, 0.001, "Follow-up Frost swing must not re-trigger Steam Burst")
	assert_eq(forms.status_of_target(s1), Arsenal.STYLE_FROST)


func test_live_storm_and_frost_realms_and_matron_chill_never_freezes() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	spawner.clear_all()

	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	var h1: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(2.0, 0.0), true, false)
	var h2: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(5.0, 0.0), true, false)
	h1.stats.hp = 200.0
	h2.stats.hp = 200.0

	# Storm Realm (Thunderhead): strikes nearest + chains 1.
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST))
	forms.arsenal.active = Arsenal.STYLE_STORM
	main.realm.fill()
	assert_true(main.try_activate_realm())
	main._physics_process(Tuning.REALM_STORM_TICK + 0.05)
	assert_lt(h1.stats.hp, 200.0, "Thunderhead strikes nearest enemy")
	assert_lt(h2.stats.hp, 200.0, "Thunderhead jumps to 1 additional enemy")

	# Frost Realm (Stillwater): 3 ticks (~2s) freeze Husks inside.
	main.realm.end_active()
	main.realm.fill()
	forms.arsenal.active = Arsenal.STYLE_FROST
	assert_true(main.try_activate_realm())
	for _t: int in range(3):
		player.sim_time += Tuning.REALM_FROST_TICK
		main._physics_process(Tuning.REALM_FROST_TICK)
	assert_true(forms.is_target_frozen(h1), "Stillwater freezes enemies after ~2 s")

	# Matron is Chilled (0.7x) by Frost hits, never Frozen.
	for i: int in range(Tuning.FROST_FREEZE_STACKS + 2):
		Reactions.resolve_hit(forms.marks, matron.get_instance_id(), Arsenal.STYLE_FROST, player.sim_time, forms.freeze_duration_for(matron))
	assert_false(forms.is_target_frozen(matron), "Matron is never Frozen")
	assert_almost_eq(main._matron_time_scale(Vector2(matron.global_position.x, matron.global_position.z)), Tuning.FROST_CHILL_SCALE, 0.01)


func test_realm_final_tick_fires_on_expiration_and_matron_does_not_self_chain() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	spawner.clear_all()

	# 1. Final Thunderhead tick must fire even on the exact expiration step.
	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	var h1: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(2.0, 0.0), true, false)
	h1.stats.hp = 500.0
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_EMBER))
	forms.arsenal.active = Arsenal.STYLE_STORM
	main.realm.fill()
	assert_true(main.try_activate_realm())
	# Step 7 full ticks, leaving 1.0 s (exact final tick at expiration).
	for _i: int in range(7):
		main._physics_process(Tuning.REALM_STORM_TICK)
	var hp_before_last: float = h1.stats.hp
	main._physics_process(Tuning.REALM_STORM_TICK)
	assert_false(main.realm.is_active(), "Realm should expire after 8.0 s")
	assert_lt(h1.stats.hp, hp_before_last, "Final Storm Realm tick must fire on the expiration step")

	# 2. Thunderhead & Plasma on Matron alone must NOT self-chain onto her other masks.
	spawner.clear_all()
	matron.wake()
	var m_pos: Vector3 = matron.global_position
	player.global_position = m_pos + Vector3(0.0, 0.1, 4.0)
	var masks_before: Array[float] = matron.brain.masks.duplicate()
	var storm_hits: int = forms.apply_realm_storm_tick(Vector2(m_pos.x, m_pos.z), Tuning.REALM_RADIUS, Tuning.REALM_STORM_DMG, player.sim_time)
	assert_eq(storm_hits, 1, "Thunderhead must not jump from one Matron mask onto another mask on the same Matron")
	var damaged_masks: int = 0
	for i: int in range(masks_before.size()):
		if matron.brain.masks[i] < masks_before[i] - 0.001:
			damaged_masks += 1
	assert_eq(damaged_masks, 1, "Only 1 Matron mask should be struck by solo Thunderhead tick")

	# Plasma triggered on Mask 0 must not chain onto Masks 1..5.
	var mask0: MatronPart = matron._mask_parts[0]
	var masks_pre_plasma: Array[float] = matron.brain.masks.duplicate()
	Reactions.resolve_hit(forms.marks, matron.get_instance_id(), Arsenal.STYLE_STORM, player.sim_time)
	forms.arsenal.active = Arsenal.STYLE_EMBER
	player.global_position = mask0.global_position + Vector3(0.0, 0.0, 1.4)
	player.facing = Vector2(0.0, -1.0)
	_tap_action(player, forms, InputActions.FORM1)
	var plasma_damaged: int = 0
	for i: int in range(masks_pre_plasma.size()):
		if matron.brain.masks[i] < masks_pre_plasma[i] - 0.001:
			plasma_damaged += 1
	assert_lte(plasma_damaged, 1, "Plasma on one Matron mask must not chain onto other masks of the same Matron")


func test_frozen_husk_yields_token_and_lightning_hits_rear_at_exact_max_range() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	spawner.clear_all()

	var origin_xz := Vector2(player.global_position.x, player.global_position.z)
	player.facing = Vector2(0.0, -1.0)
	# Rear target at exact STORM_F1_RANGE (10.0 m behind Tōya).
	var rear: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(0.0, Tuning.STORM_F1_RANGE), true, false)
	rear.stats.hp = 100.0
	assert_true(forms.arsenal.set_carried(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST))
	forms.arsenal.active = Arsenal.STYLE_STORM
	_tap_action(player, forms, InputActions.FORM1)
	assert_lt(rear.stats.hp, 100.0, "Lightning Strike snaps to a rear target at exact max_range")

	# Two Frozen close Husks must not hog attack tokens from a third unfrozen Husk.
	spawner.clear_all()
	var f1: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(2.0, 0.0), true, false)
	var f2: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(-2.0, 0.0), true, false)
	var free_h: HuskEnemy = spawner.spawn_husk_at(origin_xz + Vector2(0.0, -4.0), true, false)
	for _i: int in range(Tuning.FROST_FREEZE_STACKS):
		Reactions.resolve_hit(forms.marks, f1.get_instance_id(), Arsenal.STYLE_FROST, player.sim_time)
		Reactions.resolve_hit(forms.marks, f2.get_instance_id(), Arsenal.STYLE_FROST, player.sim_time)
	spawner._physics_process(0.05)
	assert_false(spawner._husk_tokens.has(f1.get_instance_id()), "Frozen Husk must not hold an attack token")
	assert_false(spawner._husk_tokens.has(f2.get_instance_id()), "Frozen Husk must not hold an attack token")
	assert_true(spawner._husk_tokens.has(free_h.get_instance_id()), "Unfrozen Husk receives the attack token")


func test_shrine_second_offer_suppressed_all_styles_bypasses_monk_and_picker_blocks_embers() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var interact_ov: InteractOverlay = main.get_node("InteractOverlay") as InteractOverlay
	var menu: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu
	var field: YugureField = main.get_node("Field") as YugureField

	# Sandbox All Styles bypasses Monk gating on first shrine, and second shrine does not reopen offer.
	assert_true(main.progress.unlocked_styles.is_empty())
	menu.request_sandbox_toggle(SandboxState.KEY_ALL_STYLES)
	var snap: Dictionary = field.interactables.get_map_snapshot()
	var shrines: Array = snap["shrines"] as Array
	assert_gte(shrines.size(), 2)
	var sh0: Vector2 = shrines[0]["center"] as Vector2
	player.global_position = Vector3(sh0.x, YugureField.height_at(sh0.x, sh0.y) + 0.1, sh0.y)
	assert_true(main.try_interact())
	assert_true(interact_ov.choose_blessing(0))
	assert_true(interact_ov.is_style_offer_open(), "Sandbox All Styles unlocks shrine Style offer without Monk")
	assert_true(interact_ov.choose_style_slot(2)) # Leave it
	assert_false(interact_ov.is_open())

	# Second shrine must NOT open a second Style offer.
	var sh1: Vector2 = shrines[1]["center"] as Vector2
	player.global_position = Vector3(sh1.x, YugureField.height_at(sh1.x, sh1.y) + 0.1, sh1.y)
	assert_true(main.try_interact())
	assert_true(interact_ov.choose_blessing(0))
	assert_false(interact_ov.is_style_offer_open(), "Only the first kindled shrine each night offers a Style")

	# Fresh run: using ONLY the Sandbox Style Picker (all toggle flags off) must block Embers/unlocks.
	menu.request_sandbox_toggle(SandboxState.KEY_ALL_STYLES)
	main.start_run(104729)
	assert_false(main.sandbox.is_any_active())
	menu.request_sandbox_style_pair(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST)
	assert_false(main.sandbox.is_any_active())
	assert_true(main._sandbox_used, "Sandbox style picker alone must mark sandbox used to block Embers/unlocks")
	assert_eq(forms.arsenal.carried, [Arsenal.STYLE_STORM, Arsenal.STYLE_FROST] as Array[StringName])


func test_live_shrine_style_offer_and_sandbox_style_picker() -> void:
	var main: Node3D = await _boot_main()
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var interact_ov: InteractOverlay = main.get_node("InteractOverlay") as InteractOverlay
	var menu: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu
	var field: YugureField = main.get_node("Field") as YugureField

	# Unlock Storm at Monk, then kindle the first shrine -> blessing -> Style offer -> Replace Moonlight.
	main.progress.record_survivor(&"monk")
	main.progress.add_embers(100)
	assert_true(main.progress.unlock_style(Arsenal.STYLE_STORM))

	var snap: Dictionary = field.interactables.get_map_snapshot()
	var shrines: Array = snap["shrines"] as Array
	assert_gt(shrines.size(), 0)
	var sh_pos: Vector2 = shrines[0]["center"] as Vector2
	player.global_position = Vector3(sh_pos.x, YugureField.height_at(sh_pos.x, sh_pos.y) + 0.1, sh_pos.y)
	assert_true(main.try_interact())
	assert_true(interact_ov.is_open())
	assert_true(interact_ov.choose_blessing(0))
	assert_true(interact_ov.is_style_offer_open(), "First shrine opens learned Style offer after blessing")
	assert_true(interact_ov.choose_style_slot(1))
	assert_eq(forms.arsenal.carried, [Arsenal.STYLE_EMBER, Arsenal.STYLE_STORM] as Array[StringName])

	# Sandbox style picker equips any implemented pair and marks sandbox active.
	menu.request_sandbox_style_pair(Arsenal.STYLE_STORM, Arsenal.STYLE_FROST)
	assert_eq(forms.arsenal.carried, [Arsenal.STYLE_STORM, Arsenal.STYLE_FROST] as Array[StringName])
