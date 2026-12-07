extends GutTest

const MainScene := preload("res://scenes/main.tscn")
const _TEST_BINDINGS_PATH: String = "user://test_v01_corrupt_bindings.cfg"


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	if FileAccess.file_exists(_TEST_BINDINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_TEST_BINDINGS_PATH))
	await get_tree().process_frame


func test_ember_f2_aoe_caps_at_two_closest_matron_masks_while_clearing_husk_pack() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	spawner.clear_all()
	matron.wake()

	# Verify mask arc widened to 2.7 m (Tuning.MATRON_MASK_ARC_RADIUS).
	var m0: MatronPart = matron.get_mask_part(0)
	var m0_r: float = Vector2(m0.position.x, m0.position.z).length()
	assert_almost_eq(m0_r, Tuning.MATRON_MASK_ARC_RADIUS, 0.05)

	# Place player close inside lantern light so charged Ember F2 deals 62.5 dmg (> 40 HP mask).
	var m2: MatronPart = matron.get_mask_part(2)
	var m3: MatronPart = matron.get_mask_part(3)
	var blast_pos: Vector3 = (m2.global_position + m3.global_position) * 0.5
	player.global_position = blast_pos + Vector3(0.0, 0.0, 3.0)

	# Also place 4 Husks inside blast radius to verify crowd-clear remains uncapped.
	var husks: Array[HuskEnemy] = []
	for i: int in range(4):
		var offset := Vector2(cos(float(i) * PI * 0.5) * 1.4, sin(float(i) * PI * 0.5) * 1.4)
		var h: HuskEnemy = spawner.spawn_husk_at(Vector2(blast_pos.x + offset.x, blast_pos.z + offset.y), true, false)
		h.stats.hp = 100.0
		h.stats.max_hp = 100.0
		husks.append(h)

	forms._spawn_projectile(
		blast_pos,
		Vector3.ZERO,
		Tuning.EMBER_F2_DMG_MAX,
		Tuning.EMBER_F2_RADIUS,
		Arsenal.STYLE_EMBER,
		false,
	)
	forms._projectiles[0]["remaining"] = 0.0
	forms._tick_projectiles(0.016, 1.0)

	# Only the 2 closest masks (2 and 3) should break; Matron stays in masks phase.
	assert_eq(matron.brain.broken_mask_count(), Tuning.MATRON_MAX_AOE_MASKS)
	assert_almost_eq(matron.brain.masks[2], 0.0, 0.001)
	assert_almost_eq(matron.brain.masks[3], 0.0, 0.001)
	assert_eq(matron.brain.phase, MatronBrain.PHASE_MASKS)
	for h: HuskEnemy in husks:
		assert_lt(h.stats.hp, 100.0, "Ember F2 must still hit every Husk in radius")

	# Reflected Moonlight shot damages at most 1 mask even between two adjacent masks.
	var m0_live: MatronPart = matron.get_mask_part(0)
	var m1_live: MatronPart = matron.get_mask_part(1)
	var refl_pos: Vector3 = (m0_live.global_position + m1_live.global_position) * 0.5
	forms._spawn_projectile(refl_pos, Vector3.ZERO, 15.0, 0.75, Arsenal.STYLE_MOON, true)
	forms._projectiles[0]["remaining"] = 0.0
	forms._tick_projectiles(0.016, 1.2)
	var damaged_01: int = int(matron.brain.masks[0] < Tuning.MATRON_MASK_HP) + int(matron.brain.masks[1] < Tuning.MATRON_MASK_HP)
	assert_eq(damaged_01, 1, "reflected shot must damage only the single closest mask")

	# Matron pull pulls actively outside 3.2 m and stops outside the widened 2.7 m mask arc.
	matron._hitstop_left = 0.0
	matron._begin_attack(MatronBrain.ATK_PULL)
	player.global_position = matron.global_position + Vector3(0.0, 0.0, 3.5)
	player.external_pull = Vector2.ZERO
	matron.step_boss(0.016)
	assert_lt(player.external_pull.y, -1.0, "ATK_PULL must actively pull player at 3.5 m (> 3.2 m)")

	player.global_position = matron.global_position + Vector3(0.0, 0.0, 2.95)
	player.external_pull = Vector2.ZERO
	matron.step_boss(0.016)
	assert_eq(player.external_pull, Vector2.ZERO, "pull must stop outside _PULL_MIN_DIST (3.2 m)")


func test_parry_release_buffered_form1_fires_riposte_on_unfreeze() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var swings: Array[int] = [0]
	forms.swing_started.connect(func(_elem: StringName) -> void: swings[0] += 1)

	# Hold Moonlight Mirror Guard, land parry (75 ms hitstop), then release FORM2 and press FORM1 during hitstop.
	forms.arsenal.active = Arsenal.STYLE_MOON
	Input.action_press(InputActions.FORM2)
	forms.start_guard(player.sim_time)
	var res: Dictionary = forms.resolve_incoming_attack(20.0, false, null, player.sim_time + 0.05)
	assert_eq(res["outcome"], &"parry")
	assert_true(player.is_in_hitstop())

	Input.action_release(InputActions.FORM2)
	Input.action_press(InputActions.FORM1)
	player._physics_process(0.08)
	forms._physics_process(0.08)
	Input.action_release(InputActions.FORM1)
	assert_eq(swings[0], 0, "swing waits while frozen on final hitstop tick")

	# First unfreeze tick must release stale guard and fire the buffered riposte swing.
	player._physics_process(0.016)
	forms._physics_process(0.016)
	assert_false(forms.is_guarding())
	assert_eq(swings[0], 1, "buffered FORM1 riposte must not be dropped by stale guard state")


func test_review_focus_all_five_edge_cases() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var hud: HudOverlay = main.get_node("Hud") as HudOverlay

	# 1. Focus-out while holding W releases held movement action.
	Input.action_press(InputActions.MOVE_F)
	assert_true(Input.is_action_pressed(InputActions.MOVE_F))
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(Input.is_action_pressed(InputActions.MOVE_F))

	# 2. Frame hitch stability (large delta = 0.25 s leaves positions/stats finite).
	player._physics_process(0.25)
	forms._physics_process(0.25)
	main._physics_process(0.25)
	assert_true(player.global_position.is_finite())
	assert_true(is_finite(player.stats.hp) and is_finite(player.stats.spirit))

	# 3. Corrupt user://bindings.cfg falls back cleanly to default bindings.
	var f: FileAccess = FileAccess.open(_TEST_BINDINGS_PATH, FileAccess.WRITE)
	f.store_string("{{{corrupt===\n[bindings]\njump=Object(Node,\"x\":1)\n")
	f.close()
	var loaded: Dictionary = BindingsStore.load_from_disk(_TEST_BINDINGS_PATH)
	assert_eq(loaded, InputActions.default_bindings())

	# 4. Casting a Form without Spirit flashes the HUD Spirit bar without going negative.
	player.stats.spirit = 0.0
	assert_false(hud.is_spirit_flashing())
	Input.action_press(InputActions.FORM3)
	forms._handle_form3(player.sim_time)
	Input.action_release(InputActions.FORM3)
	assert_true(hud.is_spirit_flashing())
	assert_almost_eq(player.stats.spirit, 0.0, 0.001)

	# 5. Rebind to Esc is rejected; rebind to an occupied key reports conflict.
	var defs: Dictionary = InputActions.default_bindings()
	var esc_res: Dictionary = BindingsStore.rebind(defs, InputActions.JUMP, "Escape")
	assert_true(esc_res.has("error"))
	var dup_res: Dictionary = BindingsStore.rebind(defs, InputActions.JUMP, "KeyW")
	assert_eq(dup_res.get("conflict", &""), InputActions.MOVE_F)


func test_heaviest_fight_headless_cpu_budget_under_16_7ms() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().process_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss

	# Heaviest v0.1 fight: awake Matron + 9 summoned Husks + all 3 nests awake + active fire trail.
	player.stats.god_mode = true
	player.global_position = matron.global_position + Vector3(0.0, 0.0, 8.0)
	matron.wake()
	for i: int in range(9):
		var ang: float = float(i) * TAU / 9.0
		spawner.spawn_husk_at(Vector2(cos(ang) * 5.0, sin(ang) * 5.0), true, true)
	for child: Node in spawner.get_children():
		if child.has_method(&"wake"):
			child.call(&"wake")
	forms._trail_emit_left = 2.0
	player.dash_to(Vector2(1.0, 0.0), Tuning.EMBER_F3_DIST, Tuning.EMBER_F3_TIME)

	const TICKS: int = 120
	var start_us: int = Time.get_ticks_usec()
	for _t: int in range(TICKS):
		player._physics_process(1.0 / 60.0)
		forms._physics_process(1.0 / 60.0)
		spawner._physics_process(1.0 / 60.0)
		matron.step_boss(1.0 / 60.0)
		main._physics_process(1.0 / 60.0)
	var elapsed_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	var avg_ms: float = elapsed_ms / float(TICKS)
	gut.p("MS-19 heaviest-fight CPU physics avg: %.3f ms/tick (%d ticks = %.2f ms, patches=%d)" % [avg_ms, TICKS, elapsed_ms, forms._trail_patches.size()])
	assert_gt(forms._trail_patches.size(), 2, "dash should populate multiple active fire-trail patches")
	assert_lt(avg_ms, 16.7, "Headless CPU physics step must stay under 16.7 ms (60 fps budget)")
	assert_true(player.global_position.is_finite())
