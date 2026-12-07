extends GutTest

const LanternRulesScript := preload("res://scripts/lantern/lantern_rules.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")
const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")
const TargetDummyScript := preload("res://scripts/world/target_dummy.gd")


class FlareDummy:
	extends Node3D
	var pushed: Vector2 = Vector2.ZERO
	var blind_duration: float = 0.0
	var flare_count: int = 0

	func _ready() -> void:
		add_to_group(&"combat_target")

	func apply_flare(push: Vector2, blind: float) -> void:
		pushed = push
		blind_duration = blind
		flare_count += 1


func before_each() -> void:
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())
	BindingsScript.release_all_actions()


func after_each() -> void:
	BindingsScript.release_all_actions()
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())


func test_in_light_boundary_and_mult() -> void:
	var origin := Vector2.ZERO
	assert_true(LanternRulesScript.in_light(origin, Vector2(7.9, 0.0)))
	assert_true(LanternRulesScript.in_light(origin, Vector2(8.0, 0.0)))
	assert_false(LanternRulesScript.in_light(origin, Vector2(8.1, 0.0)))
	assert_false(LanternRulesScript.in_light(origin, Vector2(NAN, 0.0)))

	assert_almost_eq(LanternRulesScript.light_mult(origin, Vector2(7.9, 0.0)), 1.25, 0.001)
	assert_almost_eq(LanternRulesScript.light_mult(origin, Vector2(8.1, 0.0)), 1.0, 0.001)
	assert_almost_eq(
		LanternRulesScript.light_mult_3d(Vector3(0.0, 0.0, 0.0), Vector3(7.9, 4.0, 0.0)),
		1.25,
		0.001,
	)
	assert_almost_eq(
		LanternRulesScript.light_mult_3d(Vector3(0.0, 0.0, 0.0), Vector3(8.1, 0.0, 0.0)),
		1.0,
		0.001,
	)


func test_flare_consumes_three_charges_then_refuses() -> void:
	var lantern: RefCounted = LanternRulesScript.new()
	assert_eq(lantern.charges, 3)
	assert_true(lantern.flare(0.0))
	assert_true(lantern.flare(1.0))
	assert_true(lantern.flare(2.0))
	assert_false(lantern.flare(3.0))
	assert_eq(lantern.charges, 0)


func test_flare_hits_radius_outward_push_and_blind() -> void:
	var enemies: Array[Dictionary] = [
		{"id": 1, "pos": Vector2(3.0, 4.0)},      # dist 5.0 -> in
		{"id": 2, "pos": Vector2(6.0, 0.0)},      # dist 6.0 -> boundary in
		{"id": 3, "pos": Vector2(6.1, 0.0)},      # dist 6.1 -> out
		{"id": 4, "pos": Vector2(0.0, 0.0)},      # stacked -> deterministic push length 8
		{"id": 5, "pos": Vector2(INF, 0.0)},      # non-finite -> skipped
	]
	var hits: Array[Dictionary] = LanternRulesScript.flare_hits(Vector2.ZERO, enemies)
	assert_eq(hits.size(), 3)

	assert_eq(int(hits[0]["id"]), 1)
	var push0: Vector2 = hits[0]["push"] as Vector2
	assert_almost_eq(push0.length(), 8.0, 0.001)
	assert_almost_eq(push0.x, 4.8, 0.001)
	assert_almost_eq(push0.y, 6.4, 0.001)
	assert_almost_eq(float(hits[0]["blind"]), 2.0, 0.001)

	assert_eq(int(hits[1]["id"]), 2)
	var push1: Vector2 = hits[1]["push"] as Vector2
	assert_almost_eq(push1.length(), 8.0, 0.001)

	assert_eq(int(hits[2]["id"]), 4)
	var push4: Vector2 = hits[2]["push"] as Vector2
	assert_almost_eq(push4.length(), 8.0, 0.001)


func test_player_lantern_wires_light_mult_and_flare_vfx() -> void:
	var dummy_in := StaticBody3D.new()
	dummy_in.set_script(TargetDummyScript)
	dummy_in.position = Vector3(0.0, 0.0, -2.0)
	add_child_autofree(dummy_in)

	var dummy_out := StaticBody3D.new()
	dummy_out.set_script(TargetDummyScript)
	dummy_out.position = Vector3(0.0, 0.0, -10.0)
	add_child_autofree(dummy_out)

	var flare_target := FlareDummy.new()
	flare_target.position = Vector3(4.0, 0.0, 0.0)
	add_child_autofree(flare_target)

	var far_target := FlareDummy.new()
	far_target.position = Vector3(7.0, 0.0, 0.0)
	add_child_autofree(far_target)

	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	player.facing = Vector2(0.0, -1.0)
	var forms: Node3D = player.get_node("FormRunner") as Node3D
	var lantern: Node3D = player.get_node("Lantern") as Node3D

	# Moonlight hit 1 (9 dmg * 1.25 inside 8 m), hit 2 wave hits dummy_out at 10 m (8 dmg * 1.0 outside 8 m)
	assert_true(forms.arsenal.switch_style(0.0))
	Input.action_press(ActionsScript.FORM1)
	forms._handle_form1(1.0)
	Input.action_release(ActionsScript.FORM1)
	assert_almost_eq(dummy_in.total_damage, 11.25, 0.01)

	Input.action_press(ActionsScript.FORM1)
	forms._handle_form1(1.35)
	Input.action_release(ActionsScript.FORM1)
	assert_almost_eq(dummy_out.total_damage, 8.0, 0.01)

	# Trigger Flare via InputMap action: pushes and blinds only target inside 6 m, emits area_impact
	var impacts: Array[Dictionary] = []
	lantern.area_impact.connect(func(p: Vector3, r: float, imp: float) -> void:
		impacts.append({"pos": p, "r": r, "imp": imp})
	)
	Input.action_press(ActionsScript.FLARE)
	lantern._physics_process(1.0 / 60.0)
	Input.action_release(ActionsScript.FLARE)

	assert_eq(flare_target.flare_count, 1)
	assert_almost_eq(flare_target.pushed.x, 8.0, 0.001)
	assert_almost_eq(flare_target.blind_duration, 2.0, 0.001)
	assert_eq(far_target.flare_count, 0)
	assert_eq(impacts.size(), 1)
	assert_almost_eq(float(impacts[0]["r"]), 6.0, 0.001)
	assert_eq(lantern.rules.charges, 2)


func test_lantern_exit_tree_frees_flare_vfx() -> void:
	var scene_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child(player)
	var lantern: Node3D = player.get_node("Lantern") as Node3D

	var before_ids: Dictionary = {}
	for child: Node in scene_parent.get_children():
		before_ids[child.get_instance_id()] = true

	assert_true(lantern.try_flare(0.0))
	var spawned: Array[Node] = []
	for child: Node in scene_parent.get_children():
		if not before_ids.has(child.get_instance_id()):
			spawned.append(child)
	assert_eq(spawned.size(), 1)

	remove_child(player)
	player.free()
	assert_true(not is_instance_valid(spawned[0]) or spawned[0].is_queued_for_deletion())


func test_style_switch_cancels_guard_and_freed_target_on_hit_does_not_crash() -> void:
	var target := Node3D.new()
	target.add_to_group(&"combat_target")
	target.position = Vector3(0.0, 0.0, -1.5)
	add_child(target)

	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	player.facing = Vector2(0.0, -1.0)
	var forms: Node3D = player.get_node("FormRunner") as Node3D

	# Style switch cancels active guard
	assert_true(forms.arsenal.switch_style(0.0))
	forms.start_guard(1.0)
	assert_true(forms.is_guarding())
	Input.action_press(ActionsScript.SWITCH_STYLE)
	forms._handle_style_switch(1.5)
	Input.action_release(ActionsScript.SWITCH_STYLE)
	assert_false(forms.is_guarding())

	# Target freed synchronously by a hit_landed listener succeeds cleanly
	forms.hit_landed.connect(func(ev: Dictionary) -> void:
		var hit_node: Node = ev.get("target", null) as Node
		if is_instance_valid(hit_node):
			hit_node.free()
	)
	Input.action_press(ActionsScript.FORM1)
	forms._handle_form1(2.0)
	Input.action_release(ActionsScript.FORM1)
	assert_false(is_instance_valid(target))
