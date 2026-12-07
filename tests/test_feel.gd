extends GutTest

const FeelScript := preload("res://scripts/combat/feel.gd")
const StatsScript := preload("res://scripts/combat/stats.gd")
const AiScript := preload("res://scripts/enemies/ai.gd")
const MainScene := preload("res://scenes/main.tscn")

const _TEST_SETTINGS_PATH: String = "user://test_feel_settings.cfg"


func after_each() -> void:
	get_tree().paused = false
	BindingsStore.release_all_actions()
	if FileAccess.file_exists(_TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_TEST_SETTINGS_PATH))
	await get_tree().process_frame


func test_hit_weight_scales_from_light_to_heavy_resonance_eclipse_and_ignores_dot() -> void:
	var light: Dictionary = FeelScript.hit_weight(false, false, false, false)
	var heavy: Dictionary = FeelScript.hit_weight(true, false, false, false)
	var res: Dictionary = FeelScript.hit_weight(false, true, false, false)
	var ecl: Dictionary = FeelScript.hit_weight(false, false, true, false)
	var dot: Dictionary = FeelScript.hit_weight(false, false, false, true)
	var parry: Dictionary = FeelScript.parry_weight()

	assert_gte(float(light["hitstop"]), 0.04)
	assert_lte(float(ecl["hitstop"]), 0.08)
	assert_lt(float(light["hitstop"]), float(heavy["hitstop"]))
	assert_lt(float(heavy["hitstop"]), float(res["hitstop"]))
	assert_lt(float(res["hitstop"]), float(ecl["hitstop"]))

	assert_lt(float(light["shake"]), float(heavy["shake"]))
	assert_lt(float(heavy["shake"]), float(res["shake"]))
	assert_lt(float(res["shake"]), float(ecl["shake"]))

	assert_lt(float(light["knockback"]), float(res["knockback"]))
	assert_lt(float(res["knockback"]), float(heavy["knockback"]))
	assert_lt(float(heavy["knockback"]), float(ecl["knockback"]))

	assert_almost_eq(float(dot["hitstop"]), 0.0, 0.0001)
	assert_almost_eq(float(dot["shake"]), 0.0, 0.0001)
	assert_almost_eq(float(dot["knockback"]), 0.0, 0.0001)

	assert_almost_eq(float(parry["hitstop"]), Tuning.HITSTOP_PARRY, 0.0001)
	assert_almost_eq(float(parry["shake"]), Tuning.SHAKE_PARRY, 0.0001)


func test_out_of_combat_regen_delays_4s_and_pauses_hp_during_boss() -> void:
	var stats: CombatStats = StatsScript.new(60.0, 100.0, 20.0)

	# No regen before the 4.0 s idle delay.
	FeelScript.tick_regen(stats, 3.9, false, 1.0)
	assert_almost_eq(stats.hp, 60.0, 0.001)
	assert_almost_eq(stats.spirit, 20.0, 0.001)

	# Out of combat with boss asleep: +4 HP/s and +8 Spirit/s.
	FeelScript.tick_regen(stats, 4.0, false, 1.5)
	assert_almost_eq(stats.hp, 66.0, 0.001)
	assert_almost_eq(stats.spirit, 32.0, 0.001)

	# While Matron is awake: HP stays paused, Spirit still regenerates.
	FeelScript.tick_regen(stats, 6.0, true, 2.0)
	assert_almost_eq(stats.hp, 66.0, 0.001)
	assert_almost_eq(stats.spirit, 48.0, 0.001)

	# Caps at max_hp and SPIRIT_MAX.
	FeelScript.tick_regen(stats, 10.0, false, 30.0)
	assert_almost_eq(stats.hp, 100.0, 0.001)
	assert_almost_eq(stats.spirit, Tuning.SPIRIT_MAX, 0.001)

	# Dead player does not regenerate; invalid delta is ignored.
	var dead: CombatStats = StatsScript.new(0.0, 100.0, 10.0)
	FeelScript.tick_regen(dead, 10.0, false, 2.0)
	assert_almost_eq(dead.hp, 0.0, 0.001)
	assert_almost_eq(dead.spirit, 10.0, 0.001)
	FeelScript.tick_regen(stats, 10.0, false, NAN)
	assert_almost_eq(stats.hp, 100.0, 0.001)


func test_resonance_window_setting_widens_window_and_persists_safely() -> void:
	var swing: float = Tuning.EMBER_F1_SWING
	var just_outside_normal: float = swing * Tuning.RESONANCE_WINDOW_START + Tuning.RESONANCE_WINDOW_LEN + 0.03
	assert_false(StatsScript.is_resonance(just_outside_normal, swing, 1.0))
	assert_true(StatsScript.is_resonance(just_outside_normal, swing, 1.6))
	assert_true(StatsScript.is_resonance(just_outside_normal, swing, 2.2))

	assert_almost_eq(FeelScript.clamp_resonance_mult(NAN), 1.0, 0.001)
	assert_almost_eq(FeelScript.clamp_resonance_mult(99.0), 1.0, 0.001)
	assert_almost_eq(FeelScript.clamp_resonance_mult(1.6), 1.6, 0.001)
	assert_eq(FeelScript.resonance_window_label(1.0), "Normal (1.0x)")
	assert_eq(FeelScript.resonance_window_label(1.6), "Wide (1.6x)")
	assert_eq(FeelScript.resonance_window_label(2.2), "Generous (2.2x)")

	assert_eq(FeelScript.save_resonance_mult(2.2, _TEST_SETTINGS_PATH), OK)
	assert_almost_eq(FeelScript.load_resonance_mult(_TEST_SETTINGS_PATH), 2.2, 0.001)

	var f: FileAccess = FileAccess.open(_TEST_SETTINGS_PATH, FileAccess.WRITE)
	f.store_string("not a valid [config ===\n[combat]\nresonance_window_mult=Object(Node,\"x\":1)\n")
	f.close()
	assert_almost_eq(FeelScript.load_resonance_mult(_TEST_SETTINGS_PATH), 1.0, 0.001)

	# Handles UTF-8 BOM on [combat] line 0, CRLF, duplicate key last-write-wins, and trailing wrong section ignored.
	var f2: FileAccess = FileAccess.open(_TEST_SETTINGS_PATH, FileAccess.WRITE)
	f2.store_string("\uFEFF[combat]\r\nresonance_window_mult=1.6\r\nresonance_window_mult=2.2\r\n[other]\r\nresonance_window_mult=1.0\r\n")
	f2.close()
	assert_almost_eq(FeelScript.load_resonance_mult(_TEST_SETTINGS_PATH), 2.2, 0.001)

	# Rejects oversized files (> 4096 B).
	var f3: FileAccess = FileAccess.open(_TEST_SETTINGS_PATH, FileAccess.WRITE)
	f3.store_string("[combat]\nresonance_window_mult=2.2\n" + "#".repeat(4200))
	f3.close()
	assert_almost_eq(FeelScript.load_resonance_mult(_TEST_SETTINGS_PATH), 1.0, 0.001)


func test_husk_attack_tokens_cap_at_two_preserve_holders_and_promote_nearest() -> void:
	var candidates: Array[Dictionary] = [
		{"id": 10, "dist": 6.0, "grabbing": false, "eligible": true},
		{"id": 20, "dist": 2.0, "grabbing": false, "eligible": true},
		{"id": 30, "dist": 3.5, "grabbing": false, "eligible": true},
		{"id": 40, "dist": 2.0, "grabbing": false, "eligible": true},
		{"id": 50, "dist": 1.0, "grabbing": false, "eligible": false},
	]
	var first: Array[int] = AiScript.assign_husk_tokens(candidates, [], 2)
	assert_eq(first, [20, 40], "selects two closest eligible husks with id tie-break")

	# Existing eligible holder keeps its token even when another husk gets closer.
	var moved: Array[Dictionary] = [
		{"id": 10, "dist": 1.2, "grabbing": false, "eligible": true},
		{"id": 20, "dist": 5.0, "grabbing": false, "eligible": true},
		{"id": 40, "dist": 1.1, "grabbing": true, "eligible": true},
	]
	var kept: Array[int] = AiScript.assign_husk_tokens(moved, first, 2)
	assert_true(kept.has(40))
	assert_true(kept.has(20))
	assert_eq(kept.size(), 2)

	# When holder 20 becomes ineligible (staggered/dead), closest waiter 10 is promoted.
	moved[1]["eligible"] = false
	var promoted: Array[int] = AiScript.assign_husk_tokens(moved, kept, 2)
	assert_eq(promoted.size(), 2)
	assert_true(promoted.has(40))
	assert_true(promoted.has(10))


func test_scene_feel_hitstop_shake_knockback_resonance_cue_tokens_and_sfx() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame
	main._settings_path = _TEST_SETTINGS_PATH

	var menu: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu
	var player: PlayerController = main.get_node("Player") as PlayerController
	var cam: CameraRig = player.camera_rig
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var sfx: SfxPlayer = main.get_node("Sfx") as SfxPlayer

	# ControlsMenu Resonance window cycles through presets and reset_to_defaults restores 1.0.
	menu.set_resonance_mult(1.0)
	assert_eq(menu.get_resonance_button_text(), "Normal (1.0x)")
	menu.cycle_resonance_window()
	assert_almost_eq(forms.resonance_window_mult, 1.6, 0.001)
	assert_eq(menu.get_resonance_button_text(), "Wide (1.6x)")
	menu.cycle_resonance_window()
	assert_almost_eq(forms.resonance_window_mult, 2.2, 0.001)
	menu._save_path = ""
	menu.reset_to_defaults()
	assert_almost_eq(forms.resonance_window_mult, 1.0, 0.001)
	assert_eq(menu.get_resonance_button_text(), "Normal (1.0x)")

	# SfxPlayer must load all 6 WAV assets, reject muted/unknown without mutating last_played_cue, and debounce bursts.
	for cue: StringName in [&"slash", &"impact", &"parry", &"eclipse", &"resonance", &"wailer_windup"]:
		assert_true(sfx.has_loaded_cue(cue), "missing loaded WAV for %s" % String(cue))
	sfx.muted = true
	assert_false(sfx.play(&"parry"))
	assert_eq(sfx.last_played_cue, &"")
	sfx.muted = false
	assert_false(sfx.play(&"not_a_real_cue"))
	assert_eq(sfx.last_played_cue, &"")

	# Form 1 swing plays slash, keeps glint hidden early, then triggers glint + resonance ping once window opens.
	var res_cues: Array[int] = [0]
	forms.resonance_window_opened.connect(func() -> void: res_cues[0] += 1)
	Input.action_press(InputActions.FORM1)
	forms._handle_form1(10.0)
	Input.action_release(InputActions.FORM1)
	assert_eq(sfx.last_played_cue, &"slash")
	assert_false(forms.is_resonance_glint_visible())

	forms._tick_resonance_cue(10.0 + Tuning.EMBER_F1_SWING * 0.4)
	assert_eq(res_cues[0], 0)
	assert_false(forms.is_resonance_glint_visible())

	forms._tick_resonance_cue(10.0 + Tuning.EMBER_F1_SWING * Tuning.RESONANCE_WINDOW_START + 0.01)
	assert_eq(res_cues[0], 1)
	assert_true(forms.is_resonance_glint_visible())
	assert_eq(sfx.last_played_cue, &"resonance")

	# Repeated ticks inside same window must not double-fire the ping.
	forms._tick_resonance_cue(10.0 + Tuning.EMBER_F1_SWING * Tuning.RESONANCE_WINDOW_START + 0.03)
	assert_eq(res_cues[0], 1)

	# Spawn 4 awake Husks near player: at most Tuning.HUSK_MAX_ATTACK_TOKENS hold attack tokens.
	spawner.clear_all()
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	var husks: Array[HuskEnemy] = []
	for i: int in range(4):
		var h: HuskEnemy = spawner.spawn_husk_at(Vector2(px + float(i + 1) * 1.1, pz), true, false)
		husks.append(h)
	spawner._physics_process(0.016)
	assert_eq(spawner.active_husk_token_count(), Tuning.HUSK_MAX_ATTACK_TOKENS)

	# A Husk without a token must stay in CHASE (circling), never GRAB, even inside grab range.
	var waiter: HuskEnemy = husks[3]
	waiter.global_position = player.global_position + Vector3(0.8, 0.0, 0.0)
	waiter.step_ai(0.016, player, forms, false)
	assert_eq(waiter.state, EnemyAI.HUSK_CHASE)

	# Distant awake token holders (> HUSK_TOKEN_MAX_DIST) release tokens so nearby Husks can attack.
	husks[0].global_position = player.global_position + Vector3(30.0, 0.0, 0.0)
	husks[1].global_position = player.global_position + Vector3(32.0, 0.0, 0.0)
	spawner._physics_process(0.016)
	assert_eq(spawner.active_husk_token_count(), Tuning.HUSK_MAX_ATTACK_TOKENS)
	assert_false(spawner._husk_tokens.has(husks[0].get_instance_id()))
	assert_true(spawner._husk_tokens.has(husks[2].get_instance_id()))
	assert_true(spawner._husk_tokens.has(husks[3].get_instance_id()))
	husks[0].global_position = player.global_position + Vector3(1.1, 0.0, 0.0)

	# Light hit applies hitstop, knockback, camera shake, and impact SFX; immediate repeat is debounced.
	var target_husk: HuskEnemy = husks[0]
	target_husk.stats.hp = 200.0
	target_husk.stats.max_hp = 200.0
	assert_true(forms._apply_hit(target_husk, 10.0, Arsenal.STYLE_EMBER, false, false, 12.0, false, false))
	assert_true(player.is_in_hitstop())
	assert_true(target_husk.is_in_hitstop())
	assert_gt(target_husk._knockback.length(), 0.5)
	var light_shake: float = cam.current_shake()
	assert_gt(light_shake, 0.0)
	assert_eq(sfx.last_played_cue, &"impact")
	assert_false(sfx.play(&"impact"), "same-frame duplicate impact cue must debounce")

	# Remote projectile hit pushes away from blast center (not player) and does not hitstop attacker.
	player._hitstop_left = 0.0
	target_husk._hitstop_left = 0.0
	var blast_behind: Vector3 = target_husk.global_position + Vector3(2.0, 0.0, 0.0)
	assert_true(forms._apply_hit(target_husk, 25.0, Arsenal.STYLE_EMBER, false, false, 12.05, false, true, false, blast_behind))
	assert_false(player.is_in_hitstop())
	assert_true(target_husk.is_in_hitstop())
	assert_lt(target_husk._knockback.x, -1.0, "blast behind enemy must knock toward -X")

	# Enemy and boss hitstop use unscaled real-time delta during 0.5x perfect-dodge slow-mo.
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	Engine.time_scale = 0.5
	target_husk._hitstop_left = 0.06
	matron.apply_hitstop(0.06)
	target_husk.step_ai(0.035, player, forms, false)
	matron.step_boss(0.035)
	Engine.time_scale = 1.0
	assert_false(target_husk.is_in_hitstop(), "0.035 scaled at 0.5x is 0.07 real seconds")
	assert_false(matron.is_in_hitstop())

	# Hitstop clears external_pull and buffers DODGE press for the first unfreeze tick.
	player._hitstop_left = 0.02
	player.external_pull = Vector2(15.0, 0.0)
	Input.action_press(InputActions.DODGE)
	player._physics_process(0.03)
	Input.action_release(InputActions.DODGE)
	assert_eq(player.external_pull, Vector2.ZERO)
	assert_true(player.is_frozen_this_tick(), "FormRunner stays aligned on final hitstop tick")
	player._physics_process(0.016)
	assert_true(player.is_dodging(), "buffered dodge pressed during hitstop must fire on unfreeze")
	player._dash_remaining = 0.0
	player._dodge_start = -100.0

	# Eclipse hit raises shake higher and plays eclipse SFX.
	assert_true(forms._apply_hit(target_husk, 9.0, Arsenal.STYLE_MOON, false, false, 12.1, false, false))
	assert_gt(cam.current_shake(), light_shake)
	assert_eq(sfx.last_played_cue, &"eclipse")

	# DoT fire-trail hit adds zero hitstop and zero shake.
	player._hitstop_left = 0.0
	target_husk._hitstop_left = 0.0
	cam.reset_camera()
	assert_true(forms._apply_hit(target_husk, 2.0, Arsenal.STYLE_EMBER, false, false, 12.2, true, false))
	assert_false(player.is_in_hitstop())
	assert_false(target_husk.is_in_hitstop())
	assert_almost_eq(cam.current_shake(), 0.0, 0.0001)

	# Camera shake decays smoothly and resets cleanly.
	cam.add_shake(0.24)
	for _k: int in range(45):
		cam.update_camera(0.02, player.global_position)
	assert_lt(cam.current_shake(), 0.02)
	cam.reset_camera()
	assert_almost_eq(cam.get_camera().h_offset, 0.0, 0.0001)
	assert_almost_eq(cam.get_camera().v_offset, 0.0, 0.0001)

	# Parry triggers hitstop, camera shake, and parry SFX.
	player._hitstop_left = 0.0
	cam.reset_camera()
	forms.arsenal.active = Arsenal.STYLE_MOON
	forms.start_guard(20.0)
	var p_res: Dictionary = forms.resolve_incoming_attack(15.0, false, null, 20.05)
	assert_eq(p_res["outcome"], &"parry")
	assert_true(player.is_in_hitstop())
	assert_gt(cam.current_shake(), 0.0)
	assert_eq(sfx.last_played_cue, &"parry")
	forms.cancel_held_actions()
	forms.arsenal.active = Arsenal.STYLE_EMBER

	# Wailer cast wind-up triggers wailer_windup SFX via spawner signal.
	var w: WailerEnemy = spawner.spawn_wailer_at(Vector2(px + 12.0, pz), true)
	w.step_ai(0.016, player, false, spawner)
	assert_eq(w.state, EnemyAI.WAILER_CAST)
	assert_eq(sfx.last_played_cue, &"wailer_windup")

	# Out-of-combat regen in Main heals HP and Spirit after 4.0 s idle and resets on hit.
	player._hitstop_left = 0.0
	player.stats.hp = 60.0
	player.stats.spirit = 20.0
	main._last_player_hp = 60.0
	main._time_since_combat = Tuning.REGEN_IDLE_DELAY
	main._physics_process(0.5)
	assert_gt(player.stats.hp, 60.0)
	assert_gt(player.stats.spirit, 20.0)

	# Damage taken and dodged hostile hits both reset _time_since_combat back to 0.
	player.stats.damage(5.0)
	main._physics_process(0.05)
	assert_lt(main._time_since_combat, 0.1)

	main._time_since_combat = 6.0
	player.start_dodge(Vector2(0.0, -1.0))
	var d_res: Dictionary = forms.resolve_incoming_attack(10.0, false, null, player.sim_time + 0.02)
	assert_eq(d_res["outcome"], &"perfect_dodge")
	player.restore_time_scale()
	assert_almost_eq(main._time_since_combat, 0.0, 0.001)
