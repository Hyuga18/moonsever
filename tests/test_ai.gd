extends GutTest

const AIScript := preload("res://scripts/enemies/ai.gd")
const SpawnerScript := preload("res://scripts/enemies/enemy_spawner.gd")
const HuskScene := preload("res://scenes/enemies/husk.tscn")
const WailerScene := preload("res://scenes/enemies/wailer.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")
const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")


func before_each() -> void:
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())
	BindingsScript.release_all_actions()


func after_each() -> void:
	Engine.time_scale = 1.0
	BindingsScript.release_all_actions()
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())
	if Engine.is_in_physics_frame():
		await get_tree().process_frame


func test_husk_fsm_transitions() -> void:
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_IDLE, {"dist": 25.0, "staggered": false, "hp": 40.0, "player_dodging": false, "t": 0.0}),
		AIScript.HUSK_IDLE,
	)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_IDLE, {"dist": 24.9, "staggered": false, "hp": 40.0, "player_dodging": false, "t": 0.0}),
		AIScript.HUSK_CHASE,
	)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_CHASE, {"dist": 1.4, "staggered": false, "hp": 40.0, "player_dodging": false, "t": 0.0}),
		AIScript.HUSK_GRAB,
	)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_GRAB, {"dist": 1.0, "staggered": false, "hp": 40.0, "player_dodging": true, "t": 0.4}),
		AIScript.HUSK_CHASE,
	)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_GRAB, {"dist": 1.0, "staggered": false, "hp": 40.0, "player_dodging": false, "t": 1.5}),
		AIScript.HUSK_CHASE,
	)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_GRAB, {"dist": 1.0, "staggered": true, "hp": 40.0, "player_dodging": false, "t": 0.2}),
		AIScript.HUSK_STAGGER,
	)
	for s: StringName in [AIScript.HUSK_IDLE, AIScript.HUSK_CHASE, AIScript.HUSK_GRAB, AIScript.HUSK_STAGGER]:
		assert_eq(
			AIScript.husk_next(s, {"dist": 2.0, "staggered": false, "hp": 0.0, "player_dodging": false, "t": 0.0}),
			AIScript.HUSK_DEAD,
		)
	assert_eq(
		AIScript.husk_next(AIScript.HUSK_DEAD, {"dist": 2.0, "staggered": false, "hp": 40.0, "player_dodging": false, "t": 0.0}),
		AIScript.HUSK_DEAD,
	)


func test_wailer_fsm_transitions() -> void:
	# Repositions when < 10, > 14 (within wake range), or inside lantern light
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 9.5, "in_light": false, "cast_t": 0.0, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_REPOSITION,
	)
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 16.0, "in_light": false, "cast_t": 0.0, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_REPOSITION,
	)
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 12.0, "in_light": true, "cast_t": 0.0, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_REPOSITION,
	)
	# Sweet spot 10..14 outside light casts
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 12.0, "in_light": false, "cast_t": 0.0, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_CAST,
	)
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_CAST, {"dist": 12.0, "in_light": false, "cast_t": 0.8, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_CAST,
	)
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_CAST, {"dist": 12.0, "in_light": false, "cast_t": 1.2, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_IDLE,
	)
	# Blind blocks casting from any live state
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_CAST, {"dist": 12.0, "in_light": false, "cast_t": 0.5, "blinded": true, "hp": 30.0}),
		AIScript.WAILER_BLIND,
	)
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 12.0, "in_light": false, "cast_t": 0.0, "blinded": true, "hp": 30.0}),
		AIScript.WAILER_BLIND,
	)
	# Stays asleep at >= 25 m when idle and out of light
	assert_eq(
		AIScript.wailer_next(AIScript.WAILER_IDLE, {"dist": 26.0, "in_light": false, "cast_t": 0.0, "blinded": false, "hp": 30.0}),
		AIScript.WAILER_IDLE,
	)
	# Any -> dead at hp <= 0
	for s: StringName in [AIScript.WAILER_IDLE, AIScript.WAILER_REPOSITION, AIScript.WAILER_CAST, AIScript.WAILER_BLIND]:
		assert_eq(
			AIScript.wailer_next(s, {"dist": 12.0, "in_light": false, "cast_t": 0.0, "blinded": false, "hp": 0.0}),
			AIScript.WAILER_DEAD,
		)


func test_spawner_nests_counts_and_wake_radius() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 40.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := Node3D.new()
	spawner.set_script(SpawnerScript)
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var points: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(60.0, -40.0),
		Vector2(-60.0, -40.0),
	]
	spawner.spawn_nests(points)
	var expected_total: int = Tuning.NESTS_COUNT * (Tuning.NESTS_HUSKS + Tuning.NESTS_WAILERS)
	assert_eq(spawner.alive_count(), expected_total)

	spawner._physics_process(1.0 / 60.0)
	assert_false(spawner.is_nest_awake(0))
	assert_false(spawner.is_nest_awake(1))

	# Move player inside 25 m of nest 0
	player.global_position = Vector3(0.0, 0.0, 20.0)
	spawner._physics_process(1.0 / 60.0)
	assert_true(spawner.is_nest_awake(0))
	assert_false(spawner.is_nest_awake(1))


func test_wailer_dark_stealth_and_mirror_guard_reflect_kill() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := Node3D.new()
	spawner.set_script(SpawnerScript)
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var wailer: CharacterBody3D = WailerScene.instantiate()
	wailer.position = Vector3(0.0, 0.0, -12.0)
	spawner.add_child(wailer)
	wailer.wake()

	# Outside 8 m light -> visual mesh hidden, root still visible for reflected hits
	wailer.step_ai(0.05, player, lantern.is_point_in_light(wailer.global_position), spawner)
	assert_false((wailer.get_node("Visual") as Node3D).visible)
	assert_true(wailer.visible)
	assert_eq(wailer.state, AIScript.WAILER_CAST)
	assert_true((wailer.get_node("TelegraphMesh") as Node3D).visible)

	# Finish 1.2s cast -> fires visible projectile
	wailer.step_ai(1.25, player, false, spawner)
	assert_eq(spawner.active_projectile_count(), 1)

	# Switch to Moonlight, Ember-mark Wailer for Eclipse x2 (10 * 1.5 * 2.0 = 30 HP kill), parry shot
	Reactions.apply_ember_mark(forms.marks, wailer.get_instance_id(), player.sim_time)
	assert_true(forms.arsenal.switch_style(player.sim_time))
	forms.start_guard(player.sim_time)

	for _step: int in range(120):
		player.sim_time += 1.0 / 60.0
		if spawner.active_projectile_count() > 0:
			# Refresh parry timing right as the shot arrives inside 0.2s window
			forms.start_guard(player.sim_time)
		spawner.tick_projectiles(1.0 / 60.0)
		forms._tick_projectiles(1.0 / 60.0, player.sim_time)
		if wailer.is_dead():
			break

	assert_true(wailer.is_dead())
	assert_almost_eq(player.stats.hp, Tuning.PLAYER_HP, 0.01)


func test_husk_grab_breaks_on_dodge_and_flare_blinds_wailer() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var husk: CharacterBody3D = HuskScene.instantiate()
	husk.position = Vector3(0.0, 0.0, -1.0)
	add_child_autofree(husk)
	husk.wake()
	husk.step_ai(0.05, player, forms)
	assert_eq(husk.state, AIScript.HUSK_GRAB)

	# Player dodges -> grab breaks back to chase
	player.start_dodge(Vector2(0.0, 1.0))
	husk.step_ai(0.05, player, forms)
	assert_eq(husk.state, AIScript.HUSK_CHASE)

	# End-to-end Flare blinds a nearby Wailer mid-cast and cancels telegraph
	var wailer: CharacterBody3D = WailerScene.instantiate()
	wailer.position = Vector3(4.0, 0.0, 0.0)
	add_child_autofree(wailer)
	wailer.state = AIScript.WAILER_CAST
	assert_true(lantern.try_flare(player.sim_time))
	wailer.step_ai(0.05, player, lantern.is_point_in_light(wailer.global_position), null)
	assert_eq(wailer.state, AIScript.WAILER_BLIND)
	assert_false((wailer.get_node("TelegraphMesh") as Node3D).visible)
	assert_true((wailer.get_node("Visual") as Node3D).visible)


func test_husk_grab_clings_deals_damage_and_parries_to_stagger() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	player.grabbed = true
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner

	var husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	husk.position = Vector3(0.0, 0.0, -1.2)
	add_child_autofree(husk)
	husk.wake()
	husk.step_ai(0.05, player, forms)
	assert_eq(husk.state, AIScript.HUSK_GRAB)

	# Simulate player walking slowly away at grabbed speed (2.1 m/s) for 1.55 s; clinging Husk finishes grab
	var dt: float = 0.05
	for _i: int in range(32):
		player.sim_time += dt
		player.global_position.z += Tuning.PLAYER_WALK * 0.35 * dt
		husk.step_ai(dt, player, forms)
	assert_almost_eq(player.stats.hp, Tuning.PLAYER_HP - Tuning.HUSK_GRAB_DMG, 0.01)

	# Second grab parried with Moonlight Mirror Guard deals 0 dmg and staggers Husk
	var hp_before: float = player.stats.hp
	assert_true(forms.arsenal.switch_style(player.sim_time))
	husk.position = player.global_position + Vector3(0.0, 0.0, -1.0)
	husk._grab_cd = 0.0
	husk.step_ai(0.05, player, forms)
	assert_eq(husk.state, AIScript.HUSK_GRAB)
	forms.start_guard(player.sim_time)
	player.sim_time += 0.05
	husk.step_ai(Tuning.HUSK_GRAB_TIME, player, forms)
	assert_eq(husk.state, AIScript.HUSK_STAGGER)
	assert_almost_eq(player.stats.hp, hp_before, 0.01)


func test_wailer_wake_beyond_25m_and_sniped_member_wakes_nest() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 40.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := EnemySpawner.new()
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var far_wailer: WailerEnemy = WailerScene.instantiate() as WailerEnemy
	far_wailer.position = Vector3(0.0, 0.0, 12.0) # dist = 28 m >= 25 m
	add_child_autofree(far_wailer)
	far_wailer.wake()
	assert_eq(far_wailer.state, AIScript.WAILER_REPOSITION)
	far_wailer.step_ai(0.05, player, false, spawner)
	assert_eq(far_wailer.state, AIScript.WAILER_REPOSITION)

	# One-shotting a sleeping nest member from 40 m wakes the remaining nest
	spawner.spawn_nests([Vector2(0.0, 0.0)])
	spawner._physics_process(1.0 / 60.0)
	assert_false(spawner.is_nest_awake(0))
	var first_husk: HuskEnemy = spawner._husks[0]
	first_husk.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_EMBER})
	spawner._physics_process(1.0 / 60.0)
	assert_true(spawner.is_nest_awake(0))


func test_lock_on_ignores_hidden_wailer_and_drops_when_unrevealed() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	var rig: CameraRig = player.get_node("CameraRig") as CameraRig

	var wailer: WailerEnemy = WailerScene.instantiate() as WailerEnemy
	wailer.position = Vector3(0.0, 0.0, -12.0)
	add_child_autofree(wailer)
	wailer.step_ai(0.05, player, false, null)
	assert_false(wailer.is_revealed())

	rig.toggle_lock_on(player.global_position, Vector2(0.0, -1.0), [wailer])
	assert_null(rig.lock_target)

	# Revealed inside light -> lock-on succeeds; returns to dark -> lock drops
	wailer.step_ai(0.05, player, true, null)
	assert_true(wailer.is_revealed())
	rig.toggle_lock_on(player.global_position, Vector2(0.0, -1.0), [wailer])
	assert_eq(rig.lock_target, wailer)

	wailer.step_ai(0.05, player, false, null)
	rig.update_camera(0.05, player.global_position)
	assert_null(rig.lock_target)


func test_wailer_projectile_aims_3d_on_slopes_and_stops_at_thin_door() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := EnemySpawner.new()
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	# Elevated +2.4 m Wailer fires downhill at player 12 m away -> hits torso despite Δy > 1.8 m
	var wailer: WailerEnemy = WailerScene.instantiate() as WailerEnemy
	wailer.position = Vector3(0.0, 2.4, -12.0)
	spawner.add_child(wailer)
	wailer.wake()
	wailer.step_ai(0.05, player, false, spawner)
	wailer.step_ai(1.25, player, false, spawner)
	assert_eq(spawner.active_projectile_count(), 1)
	for _s: int in range(90):
		spawner.tick_projectiles(1.0 / 60.0)
		if spawner.active_projectile_count() == 0:
			break
	assert_almost_eq(player.stats.hp, Tuning.PLAYER_HP - Tuning.WAILER_SHOT_DMG, 0.01)

	# Thin 0.22 m door right in front of a flush Wailer blocks the shot
	var door := StaticBody3D.new()
	door.collision_layer = Tuning.LAYER_WORLD
	door.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.22)
	col.shape = box
	col.position = Vector3(0.0, 1.5, 0.0)
	door.add_child(col)
	door.position = Vector3(0.0, 0.0, -5.0)
	add_child_autofree(door)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var hp_mid: float = player.stats.hp
	var origin := Vector3(0.0, 1.3, -5.49) # flush behind door (0.38 m center to face + 0.11 m half thickness)
	spawner.spawn_wailer_projectile(null, origin, Vector3(0.0, 1.0, 0.0) - origin)
	for _s: int in range(40):
		spawner.tick_projectiles(1.0 / 60.0)
	assert_eq(spawner.active_projectile_count(), 0)
	assert_almost_eq(player.stats.hp, hp_mid, 0.01)
