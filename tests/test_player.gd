extends GutTest

const PlayerScene := preload("res://scenes/player/player.tscn")
const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")
const TargetDummyScript := preload("res://scripts/world/target_dummy.gd")


func before_each() -> void:
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())
	BindingsScript.release_all_actions()


func after_each() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	BindingsScript.release_all_actions()
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())


func _spawn_dummy(pos: Vector3) -> StaticBody3D:
	var dummy := StaticBody3D.new()
	dummy.set_script(TargetDummyScript)
	dummy.position = pos
	add_child_autofree(dummy)
	return dummy


func test_player_dodge_iframes_and_perfect_dodge_slowmo_expiry() -> void:
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)

	assert_false(player.invulnerable(0.0))
	player.start_dodge(Vector2(0.0, -1.0))
	assert_true(player.invulnerable(0.1))
	assert_true(player.is_in_perfect_dodge_window(0.1))
	assert_false(player.is_in_perfect_dodge_window(0.2))
	assert_true(player.invulnerable(0.24))
	assert_false(player.invulnerable(0.3))

	player.trigger_perfect_dodge()
	assert_true(player.has_free_resonance)
	assert_almost_eq(Engine.time_scale, 0.5, 0.001)

	# 6 physics steps of 0.1s at 0.5 time_scale = 1.2s unscaled > 1.0s slowmo
	for _i: int in range(6):
		player._physics_process(0.1)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_mirror_guard_parry_reflect_block_and_guard_break() -> void:
	var dummy: StaticBody3D = _spawn_dummy(Vector3(0.0, 0.0, -4.0))
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	var forms: Node3D = player.get_node("FormRunner") as Node3D

	# Switch to Moonlight and press Mirror Guard at t = 1.0
	assert_true(forms.arsenal.switch_style(0.0))
	forms.start_guard(1.0)

	# Parry within 0.2s reflects projectiles and staggers melee with 0 damage
	var melee_parry: Dictionary = forms.resolve_incoming_attack(20.0, false, dummy, 1.1)
	assert_eq(melee_parry["outcome"], &"parry")
	assert_eq(melee_parry["damage_taken"], 0.0)
	assert_almost_eq(float(melee_parry["stagger"]), 1.0, 0.001)

	var shot_parry: Dictionary = forms.resolve_incoming_attack(10.0, true, dummy, 1.15)
	assert_eq(shot_parry["outcome"], &"parry_reflect")
	assert_eq(shot_parry["damage_taken"], 0.0)

	# Step the reflected projectile into the shooter (4 m = inside 8 m lantern light: 10 * 1.5 * 1.25 = 18.75)
	for step: int in range(30):
		forms._tick_projectiles(1.0 / 60.0, 1.15 + float(step) / 60.0)
	assert_almost_eq(dummy.total_damage, 18.75, 0.01)
	assert_true(bool(dummy.last_hit.get("reflected", false)))

	# Past 0.2s blocks for 50% damage reduction costing 5 Spirit
	player.stats.spirit = 10.0
	var block_res: Dictionary = forms.resolve_incoming_attack(20.0, false, dummy, 1.4)
	assert_eq(block_res["outcome"], &"block")
	assert_almost_eq(float(block_res["damage_taken"]), 10.0, 0.001)
	assert_almost_eq(player.stats.spirit, 5.0, 0.001)

	# Short on Spirit breaks guard and takes full damage
	player.stats.spirit = 2.0
	var break_res: Dictionary = forms.resolve_incoming_attack(20.0, false, dummy, 1.5)
	assert_eq(break_res["outcome"], &"guard_break")
	assert_almost_eq(float(break_res["damage_taken"]), 20.0, 0.001)
	assert_almost_eq(player.stats.spirit, 2.0, 0.001)
	assert_false(forms.is_guarding())


func test_form_runner_exit_tree_frees_spawned_vfx_and_projectiles() -> void:
	var scene_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child(player)
	var forms: Node3D = player.get_node("FormRunner") as Node3D

	var before_ids: Dictionary = {}
	for child: Node in scene_parent.get_children():
		before_ids[child.get_instance_id()] = true

	assert_true(forms.arsenal.switch_style(0.0))
	forms.start_guard(1.0)
	forms.resolve_incoming_attack(10.0, true, null, 1.1)

	var spawned: Array[Node] = []
	for child: Node in scene_parent.get_children():
		if not before_ids.has(child.get_instance_id()):
			spawned.append(child)
	assert_gte(spawned.size(), 2)

	remove_child(player)
	player.free()

	for n: Node in spawned:
		assert_true(not is_instance_valid(n) or n.is_queued_for_deletion())


func test_form3_cooldown_with_full_spirit_does_not_emit_spirit_refused() -> void:
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	var forms: Node3D = player.get_node("FormRunner") as Node3D

	var refused: Array[int] = [0]
	forms.spirit_refused.connect(func() -> void: refused[0] += 1)
	player.stats.spirit = 100.0

	Input.action_press(ActionsScript.FORM3)
	forms._handle_form3(1.0)
	Input.action_release(ActionsScript.FORM3)
	assert_almost_eq(player.stats.spirit, 85.0, 0.001)
	assert_eq(refused[0], 0)

	# Pressing Form 3 while on cooldown with plenty of Spirit must NOT emit spirit_refused
	Input.action_press(ActionsScript.FORM3)
	forms._handle_form3(1.5)
	Input.action_release(ActionsScript.FORM3)
	assert_eq(refused[0], 0)

	# Off cooldown with insufficient Spirit DOES emit spirit_refused
	player.stats.spirit = 5.0
	Input.action_press(ActionsScript.FORM3)
	forms._handle_form3(3.5)
	Input.action_release(ActionsScript.FORM3)
	assert_eq(refused[0], 1)


func test_resonance_refunds_once_per_swing_and_moonlight_hit2_avoids_double_hit() -> void:
	var dummy_close: StaticBody3D = _spawn_dummy(Vector3(0.0, 0.0, -1.5))
	var dummy_far: StaticBody3D = _spawn_dummy(Vector3(0.0, 0.0, -6.0))
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	player.facing = Vector2(0.0, -1.0)
	var forms: Node3D = player.get_node("FormRunner") as Node3D

	assert_true(forms.arsenal.switch_style(0.0))
	player.stats.spirit = 20.0

	# Hit 1 (melee only): hits close dummy inside 8 m lantern (9 * 1.25 = 11.25 dmg), +4 Spirit
	Input.action_press(ActionsScript.FORM1)
	forms._handle_form1(1.0)
	Input.action_release(ActionsScript.FORM1)
	assert_almost_eq(dummy_close.total_damage, 11.25, 0.01)
	assert_almost_eq(dummy_far.total_damage, 0.0, 0.01)
	assert_almost_eq(player.stats.spirit, 24.0, 0.01)

	# Hit 2 with Resonance: melee hits close dummy (18 * 1.25 = 22.5 -> 33.75), wave hits far dummy (16 * 1.25 = 20.0), +8 per-hit + 10 refund ONCE
	player.has_free_resonance = true
	Input.action_press(ActionsScript.FORM1)
	forms._handle_form1(1.25)
	Input.action_release(ActionsScript.FORM1)
	assert_almost_eq(dummy_close.total_damage, 33.75, 0.01)
	assert_almost_eq(dummy_far.total_damage, 20.0, 0.01)
	assert_almost_eq(player.stats.spirit, 42.0, 0.01)


func test_blink_ignores_enemy_and_stops_at_world_wall() -> void:
	_spawn_dummy(Vector3(0.0, 0.0, -2.0))

	var wall := StaticBody3D.new()
	wall.collision_layer = Tuning.LAYER_WORLD
	wall.collision_mask = 0
	var wall_col := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 4.0, 1.0)
	wall_col.shape = wall_box
	wall.add_child(wall_col)
	wall.position = Vector3(0.0, 1.0, -5.0)
	add_child_autofree(wall)

	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	await get_tree().physics_frame
	await get_tree().physics_frame

	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.dash_to(Vector2(1.0, 0.0), 5.0, 0.35)
	player.blink_to(Vector2(0.0, -1.0), 6.0)

	assert_false(player.is_dashing())
	assert_lt(player.global_position.z, -2.5)
	assert_gt(player.global_position.z, -4.6)


func test_pause_cancels_active_guard() -> void:
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	var forms: Node3D = player.get_node("FormRunner") as Node3D
	assert_true(forms.arsenal.switch_style(0.0))
	forms.start_guard(1.0)
	assert_true(forms.is_guarding())

	get_tree().paused = true
	assert_false(forms.is_guarding())
