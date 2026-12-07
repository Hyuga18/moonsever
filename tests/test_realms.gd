extends GutTest

const MatronScene := preload("res://scenes/boss/matron.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")
const HudScene := preload("res://scenes/ui/hud.tscn")


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_realm_state_charge_activation_ember_ticks_and_moon_slow() -> void:
	var r := RealmState.new()
	assert_false(r.can_activate())
	r.add_charge(Tuning.REALM_GAIN_HIT)
	assert_almost_eq(r.meter, 6.0, 0.001)
	r.add_charge(Tuning.REALM_GAIN_SPECIAL)
	assert_almost_eq(r.meter, 18.0, 0.001)
	r.add_charge(-50.0)
	r.add_charge(NAN)
	assert_almost_eq(r.meter, 18.0, 0.001)

	r.fill()
	assert_true(r.can_activate())
	assert_true(r.activate(Arsenal.STYLE_EMBER, Vector2(10.0, 5.0)))
	assert_almost_eq(r.meter, 0.0, 0.001)
	assert_true(r.is_active())
	assert_true(r.is_in_ember_zone(Vector2(20.0, 5.0)))
	assert_false(r.is_in_ember_zone(Vector2(30.0, 5.0)))
	# No charge gained while own Realm is active
	r.add_charge(20.0)
	assert_almost_eq(r.meter, 0.0, 0.001)

	assert_eq(r.tick(0.25), 0)
	assert_eq(r.tick(0.25), 1)
	assert_eq(r.tick(1.0), 2)
	# Expire after remaining 6.5 s (13 ticks of 0.5 s)
	assert_eq(r.tick(10.0), 13)
	assert_false(r.is_active())

	r.fill()
	assert_true(r.activate(Arsenal.STYLE_MOON, Vector2.ZERO))
	assert_almost_eq(r.enemy_time_scale(Vector2(8.0, 0.0)), Tuning.REALM_MOON_SLOW_SCALE, 0.001)
	assert_almost_eq(r.enemy_time_scale(Vector2(20.0, 0.0)), 1.0, 0.001)


func test_realm_clash_prompt_bar_win_miss_timeout_and_no_meter() -> void:
	# Meter < 100 immediately loses clash
	var low := RealmState.new()
	low.add_charge(90.0)
	assert_false(low.begin_clash())
	assert_eq(low.clash_state, RealmState.CLASH_LOST)
	assert_false(low.is_clash_in_progress())

	# Prompt timeout -> LOST
	var tout := RealmState.new()
	tout.fill()
	assert_true(tout.begin_clash())
	assert_eq(tout.clash_state, RealmState.CLASH_PROMPT)
	assert_eq(tout.tick_clash(Tuning.CLASH_PROMPT_TIME + 0.1), RealmState.CLASH_LOST)
	assert_eq(tout.clash_state, RealmState.CLASH_LOST)

	# Prompt press consumes meter, enters BAR, sweet-spot hit -> WON
	var win_r := RealmState.new()
	win_r.fill()
	assert_true(win_r.begin_clash())
	assert_eq(win_r.press_clash(), RealmState.CLASH_BAR)
	assert_almost_eq(win_r.meter, 0.0, 0.001)
	win_r.tick_clash(0.32)  # 0.32 * 1.55 = 0.496 inside [0.38, 0.62]
	assert_true(RealmState.is_sweet_spot(win_r.clash_cursor))
	assert_eq(win_r.press_clash(), RealmState.CLASH_WON)

	# Press outside sweet spot -> LOST
	var miss_r := RealmState.new()
	miss_r.fill()
	miss_r.begin_clash()
	miss_r.press_clash()
	miss_r.tick_clash(0.05)  # 0.0775 outside [0.38, 0.62]
	assert_eq(miss_r.press_clash(), RealmState.CLASH_LOST)

	# Bar ping-pong stays bounded [0, 1] on large dt and times out cleanly
	var bar_t := RealmState.new()
	bar_t.fill()
	bar_t.begin_clash()
	bar_t.press_clash()
	bar_t.tick_clash(0.9)  # past 1.0 reflection
	assert_true(bar_t.clash_cursor >= 0.0 and bar_t.clash_cursor <= 1.0)
	assert_eq(bar_t.tick_clash(0.8), RealmState.CLASH_LOST)


func test_matron_brain_phase3_bonus_damage_copy_tracking_and_alternating_attacks() -> void:
	var b := MatronBrain.new()
	b.wake()
	for i: int in range(4):
		b.hit_mask(i, Tuning.MATRON_MASK_HP)
	assert_true(b.hit_hearth(Tuning.MATRON_HEARTH_HP))
	assert_eq(b.phase, MatronBrain.PHASE_EMPTY_HOUSE)
	assert_almost_eq(b.empty_house_hp, Tuning.MATRON_EMPTY_HOUSE_HP, 0.001)

	b.record_player_form(Arsenal.STYLE_MOON, 3)
	assert_eq(b.copied_style, Arsenal.STYLE_MOON)
	assert_eq(b.copied_form, 3)
	b.record_player_form(&"invalid", 2)
	b.record_player_form(Arsenal.STYLE_EMBER, 9)
	assert_eq(b.copied_style, Arsenal.STYLE_MOON)
	assert_eq(b.copied_form, 3)

	var zero_rng := func() -> float: return 0.0
	assert_eq(b.next_attack(zero_rng), MatronBrain.ATK_DOOR_LUNGE)
	assert_eq(b.next_attack(zero_rng), MatronBrain.ATK_COPY_FORM)
	assert_eq(b.next_attack(zero_rng), MatronBrain.ATK_DOOR_LUNGE)

	b.apply_clash_result(true)
	assert_almost_eq(b.clash_dmg_mult, Tuning.CLASH_WIN_DMG_MULT, 0.001)
	assert_true(b.hit_empty_house(80.0))  # 80 * 1.25 = 100
	assert_almost_eq(b.empty_house_hp, 100.0, 0.001)
	assert_true(b.hit_empty_house(80.0))  # -> 0 -> defeated
	assert_eq(b.phase, MatronBrain.PHASE_DEFEATED)


func test_matron_empty_house_arena_door_lunges_parry_and_copy_form() -> void:
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 6.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := EnemySpawner.new()
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var matron: MatronBoss = MatronScene.instantiate() as MatronBoss
	add_child_autofree(matron)
	matron.setup(player, forms, spawner, 55)
	matron.wake()
	assert_false(matron.is_empty_house_visible())

	var entered: Array[int] = [0]
	matron.empty_house_entered.connect(func() -> void: entered[0] += 1)
	for i: int in range(4):
		matron.get_mask_part(i).take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	matron.get_hearth_part().take_hit({"dmg": 300.0, "element": Arsenal.STYLE_MOON})
	assert_eq(entered[0], 1)
	assert_true(matron.is_empty_house_visible())
	var table: Node3D = matron.get_node_or_null("EmptyHouseRig/SideDiningTable") as Node3D
	assert_not_null(table)
	assert_gt(Vector2(table.position.x, table.position.z).length(), 10.0, "Table pushed to side leaving center open")

	# Verify peeking Noh masks sit in front of glowing crack backing from inside the arena (-Z inward)
	var door0: Node3D = matron.get_node_or_null("EmptyHouseRig/FusumaDoor0") as Node3D
	assert_not_null(door0)
	var crack0: Node3D = door0.get_node_or_null("Crack") as Node3D
	var peek0: Node3D = door0.get_node_or_null("PeekMask0") as Node3D
	assert_not_null(crack0)
	assert_not_null(peek0)
	assert_lt(peek0.position.z, crack0.position.z, "Stacked Noh masks must face arena ahead of glowing crack")

	# Door lunge launches 1 immediately + 2 staggered; parryable with Moonlight Form 2
	player.global_position = Vector3(0.0, 0.0, 0.0)
	matron.execute_attack(MatronBrain.ATK_DOOR_LUNGE)
	assert_eq(matron.active_door_lunge_count(), 1)
	matron.step_boss(0.30)
	assert_eq(matron.active_door_lunge_count(), 2)
	matron.step_boss(0.30)
	assert_eq(matron.active_door_lunge_count(), 3)
	assert_true(forms.arsenal.switch_style(player.sim_time))
	forms.start_guard(player.sim_time)
	var hp_parry: float = player.stats.hp
	for _s: int in range(12):
		matron.step_boss(0.05)
	assert_almost_eq(player.stats.hp, hp_parry, 0.01, "Parrying door lunge should prevent damage")
	assert_gt(matron._stagger_left, 0.0, "Parrying door lunge should stagger Matron")
	forms.cancel_held_actions()
	matron._stagger_left = 0.0
	matron._clear_door_lunges()
	player.global_position = Vector3(0.0, 0.0, 6.0)

	# Copy form fires Ember spread projectiles (3) and Moonlight wave + projectile
	matron.brain.record_player_form(Arsenal.STYLE_EMBER, 2)
	matron.execute_attack(MatronBrain.ATK_COPY_FORM)
	assert_eq(spawner.active_projectile_count(), 3)

	matron.brain.record_player_form(Arsenal.STYLE_MOON, 1)
	var hp_before: float = player.stats.hp
	matron.execute_attack(MatronBrain.ATK_COPY_FORM)
	assert_almost_eq(player.stats.hp, hp_before - Tuning.MATRON_COPY_DMG, 0.01)

	matron.reset_boss(99)
	assert_false(matron.is_empty_house_visible())
	assert_eq(matron.active_door_lunge_count(), 0)


func test_main_scene_sandbox_fill_realm_ember_dot_moon_slow_and_clash_win_ending() -> void:
	var MainScene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node3D = MainScene.instantiate()
	main.progress_path = ""
	add_child_autofree(main)
	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay
	var controls: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu

	# HUD live rebind updates Realm key label
	assert_eq(hud.get_realm_key_text(), "X")
	var rebound: Dictionary = BindingsStore.rebind(InputActions.default_bindings(), InputActions.REALM, "KeyG")["bindings"]
	hud.update_bindings(rebound)
	assert_eq(hud.get_realm_key_text(), "G")

	# DoT hits must NOT charge Realm meter even when Realm is inactive; direct hits grant +6, special +12
	var dummy_h: HuskEnemy = spawner.spawn_husk_at(Vector2(player.global_position.x, player.global_position.z - 4.0), true, false)
	assert_false(main.realm.is_active())
	forms._apply_hit(dummy_h, 4.0, Arsenal.STYLE_EMBER, player.sim_time, {"dot": true, "attacker_hitstop": false})
	assert_almost_eq(main.realm.meter, 0.0, 0.001, "DoT must not grant Realm meter while inactive")
	forms._apply_hit(dummy_h, 4.0, Arsenal.STYLE_EMBER, player.sim_time, {"attacker_hitstop": false})
	assert_almost_eq(main.realm.meter, Tuning.REALM_GAIN_HIT, 0.001, "Direct hit grants +6 Realm meter")
	forms._apply_hit(dummy_h, 4.0, Arsenal.STYLE_MOON, player.sim_time, {"res": true, "attacker_hitstop": false})
	assert_almost_eq(main.realm.meter, Tuning.REALM_GAIN_HIT + Tuning.REALM_GAIN_SPECIAL, 0.001, "Special hit grants +12")
	dummy_h.queue_free()

	# Sandbox Fill Realm quick action fills meter to 100
	controls.request_sandbox_action(ControlsMenu.SANDBOX_ACTION_FILL_REALM)
	assert_almost_eq(main.realm.meter, Tuning.REALM_METER_MAX, 0.001)

	# Ember Realm ticks 14 dps (7.0 per 0.5 s) + marks Husk
	var h: HuskEnemy = spawner.spawn_husk_at(Vector2(player.global_position.x, player.global_position.z - 4.0), true, false)
	assert_true(main.try_activate_realm())
	assert_eq(main.realm.active_style, Arsenal.STYLE_EMBER)
	assert_true(main._realm_visual.visible)
	main._physics_process(0.5)
	assert_lt(h.stats.hp, Tuning.HUSK_HP)
	assert_true(forms.marks.has(h.get_instance_id()), "Ember Realm should apply Ember mark")
	assert_almost_eq(main.realm.meter, 0.0, 0.001)

	# Moonlight Realm slows Husk movement, Wailer movement, Matron ATK_PULL, and projectiles to 0.35x
	main.realm.end_active()
	assert_true(forms.arsenal.switch_style(player.sim_time + 1.0))
	controls.request_sandbox_action(ControlsMenu.SANDBOX_ACTION_FILL_REALM)
	assert_true(main.try_activate_realm())
	assert_eq(main.realm.active_style, Arsenal.STYLE_MOON)
	h.global_position = player.global_position + Vector3(0.0, 0.0, -8.0)
	h._hitstop_left = 0.0
	h._knockback = Vector2.ZERO
	h.step_ai(1.0 / 60.0, player, forms, true, Tuning.REALM_MOON_SLOW_SCALE)
	assert_almost_eq(absf(h.velocity.z), Tuning.HUSK_SPEED * Tuning.REALM_MOON_SLOW_SCALE, 0.08, "Husk velocity scales by 0.35x")
	var w: WailerEnemy = spawner.spawn_wailer_at(Vector2(player.global_position.x, player.global_position.z - 6.0), true)
	w.step_ai(1.0 / 60.0, player, true, spawner, Tuning.REALM_MOON_SLOW_SCALE)
	assert_almost_eq(absf(w.velocity.z), 3.6 * Tuning.REALM_MOON_SLOW_SCALE, 0.08, "Wailer velocity scales by 0.35x")
	var proj: WailerProjectile = spawner.spawn_wailer_projectile(h, player.global_position + Vector3(0.0, 1.0, -8.0), Vector3(1.0, 0.0, 0.0))
	var start_x: float = proj.global_position.x
	spawner.tick_projectiles(0.1)
	var moved_slow: float = proj.global_position.x - start_x
	assert_almost_eq(moved_slow, Tuning.WAILER_SHOT_SPEED * 0.1 * Tuning.REALM_MOON_SLOW_SCALE, 0.05)

	# Matron ATK_PULL scales by 0.35x inside Moonlight Realm centered on Matron
	main.realm.center_xz = Vector2.ZERO
	matron.wake()
	player.global_position = Vector3(0.0, 0.0, 10.0)
	player.external_pull = Vector2.ZERO
	matron._begin_attack(MatronBrain.ATK_PULL)
	matron.step_boss(0.05)
	assert_almost_eq(absf(player.external_pull.y), 4.4 * Tuning.REALM_MOON_SLOW_SCALE, 0.08, "Matron pull scales by 0.35x")
	matron._finish_attack()
	main.realm.end_active()

	# Break masks 2..5 (leaving ATK_CRY masks 0 and 1 intact!) to test Phase 3 reflect targeting
	for i: int in range(2, 6):
		matron.get_mask_part(i).take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	assert_eq(matron.brain.phase, MatronBrain.PHASE_HEARTH)
	# Finishing Hearth hit from 94% -> 100% meter MUST open the Realm Clash prompt (not miss it!)
	main.realm.meter = 94.0
	matron.get_hearth_part().take_hit({"dmg": 290.0, "element": Arsenal.STYLE_MOON})
	forms._apply_hit(matron.get_hearth_part(), 20.0, Arsenal.STYLE_MOON, player.sim_time, {"attacker_hitstop": false})
	assert_eq(matron.brain.phase, MatronBrain.PHASE_EMPTY_HOUSE)
	assert_eq(matron.get_live_reflect_target(), matron.get_hearth_part(), "Phase 3 reflect must target Hearth even with masks 0/1 unbroken")
	assert_eq(main.realm.clash_state, RealmState.CLASH_PROMPT, "Finishing blow reaching 100% must open clash prompt")
	assert_true(matron.clash_paused)
	main._sync_hud(0.0)
	assert_true(hud.is_clash_overlay_visible())
	assert_eq(hud.get_clash_title_text(), "Press [G] to Clash!")

	assert_eq(main.press_clash_input(), RealmState.CLASH_BAR)
	main.realm.clash_cursor = 0.50
	assert_eq(main.press_clash_input(), RealmState.CLASH_WON)
	assert_false(matron.clash_paused)
	assert_almost_eq(matron._stagger_left, Tuning.CLASH_WIN_STUN, 0.01)
	assert_almost_eq(matron.brain.clash_dmg_mult, Tuning.CLASH_WIN_DMG_MULT, 0.001)

	matron.get_hearth_part().take_hit({"dmg": 160.0, "element": Arsenal.STYLE_MOON})  # 160 * 1.25 = 200
	main._physics_process(1.0 / 60.0)
	assert_eq(main.night.outcome, NightState.OUTCOME_WON)
	assert_eq(hud.get_outcome_title(), "Dawn breaks - Yūgure rests")
	assert_false(hud.is_clash_overlay_visible(), "Clash overlay must stay hidden on end screen")

	# SFX player loaded realm_open cue
	assert_true(main._sfx.has_loaded_cue(&"realm_open"))

	# Retry resets Realm & Empty House cleanly; verify lit-lantern tick DoT also triggers empty_house_entered
	hud.trigger_retry()
	assert_almost_eq(main.realm.meter, 0.0, 0.001)
	assert_false(main.realm.is_active())
	assert_false(main._realm_visual.visible)
	assert_false(matron.is_empty_house_visible())
	for i: int in range(4):
		matron.get_mask_part(i).take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	matron.get_hearth_part().take_hit({"dmg": 295.0, "element": Arsenal.STYLE_EMBER})
	assert_eq(matron.brain.lit_lanterns, 1)
	matron.step_boss(1.0)
	assert_eq(matron.brain.phase, MatronBrain.PHASE_EMPTY_HOUSE, "Lantern tick DoT reaching 0 must enter Empty House")
	assert_true(matron.is_empty_house_visible())
