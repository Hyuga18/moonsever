extends GutTest

const BrainScript := preload("res://scripts/boss/matron_brain.gd")
const MatronScene := preload("res://scenes/boss/matron.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")


func after_each() -> void:
	Engine.time_scale = 1.0
	await get_tree().process_frame


func test_matron_brain_hearth_immune_in_masks_and_opens_at_four_broken() -> void:
	var b: RefCounted = BrainScript.new()
	assert_eq(b.phase, BrainScript.PHASE_ASLEEP)
	assert_false(b.hit_mask(0, 40.0))
	assert_false(b.hit_hearth(50.0))

	b.wake()
	assert_eq(b.phase, BrainScript.PHASE_MASKS)
	assert_false(b.light_lantern())
	assert_false(b.hit_hearth(100.0))
	assert_almost_eq(b.hearth_hp, Tuning.MATRON_HEARTH_HP, 0.001)

	# Break 3 masks -> still masks phase
	for i: int in range(3):
		assert_true(b.hit_mask(i, Tuning.MATRON_MASK_HP))
	assert_eq(b.broken_mask_count(), 3)
	assert_eq(b.phase, BrainScript.PHASE_MASKS)
	assert_false(b.hit_hearth(50.0))

	# 4th mask opens rib cage -> hearth phase
	assert_true(b.hit_mask(3, Tuning.MATRON_MASK_HP))
	assert_eq(b.broken_mask_count(), 4)
	assert_eq(b.phase, BrainScript.PHASE_HEARTH)
	assert_true(b.hit_hearth(25.0))
	assert_almost_eq(b.hearth_hp, Tuning.MATRON_HEARTH_HP - 25.0, 0.001)


func test_matron_broken_mask_types_remove_attacks_from_next_attack() -> void:
	var b: RefCounted = BrainScript.new()
	b.wake()
	assert_eq(b.available_attacks().size(), 4)

	# Break both crying masks (0, 1) -> cry removed
	b.hit_mask(0, 40.0)
	assert_true(b.available_attacks().has(BrainScript.ATK_CRY))
	b.hit_mask(1, 40.0)
	assert_false(b.available_attacks().has(BrainScript.ATK_CRY))

	# Break both smiling masks (2, 3) -> pull removed
	b.hit_mask(2, 40.0)
	b.hit_mask(3, 40.0)
	assert_false(b.available_attacks().has(BrainScript.ATK_PULL))

	# Break both child masks (4, 5) -> summon removed, only swipe remains
	b.hit_mask(4, 40.0)
	b.hit_mask(5, 40.0)
	assert_eq(b.available_attacks(), [BrainScript.ATK_SWIPE])
	for r: float in [0.0, 0.25, 0.5, 0.99]:
		var picked: StringName = b.next_attack(func() -> float: return r)
		assert_eq(picked, BrainScript.ATK_SWIPE)


func test_matron_lanterns_cap_at_three_burn_thirty_dps_and_defeat_at_zero() -> void:
	var b: RefCounted = BrainScript.new()
	b.wake()
	for i: int in range(4):
		b.hit_mask(i, 40.0)
	assert_eq(b.phase, BrainScript.PHASE_HEARTH)

	assert_true(b.light_lantern())
	assert_true(b.light_lantern())
	assert_true(b.light_lantern())
	assert_false(b.light_lantern())
	assert_eq(b.lit_lanterns, 3)

	b.tick(1.0)
	assert_almost_eq(b.hearth_hp, 270.0, 0.001)

	b.tick(9.0)
	assert_almost_eq(b.hearth_hp, 0.0, 0.001)
	assert_eq(b.phase, BrainScript.PHASE_EMPTY_HOUSE)
	assert_false(b.hit_hearth(10.0))
	assert_true(b.hit_empty_house(Tuning.MATRON_EMPTY_HOUSE_HP))
	assert_eq(b.phase, BrainScript.PHASE_DEFEATED)


func test_matron_summon_respects_15s_cooldown() -> void:
	var b: RefCounted = BrainScript.new()
	b.wake()
	# pool is [swipe, cry, pull, summon]; r = 0.95 selects summon
	var first: StringName = b.next_attack(func() -> float: return 0.95)
	assert_eq(first, BrainScript.ATK_SUMMON)
	assert_almost_eq(b.summon_cd, Tuning.MATRON_SUMMON_CD, 0.001)
	assert_false(b.available_attacks().has(BrainScript.ATK_SUMMON))

	b.tick(14.9)
	assert_false(b.available_attacks().has(BrainScript.ATK_SUMMON))
	b.tick(0.2)
	assert_true(b.available_attacks().has(BrainScript.ATK_SUMMON))


func test_matron_scene_ember_lights_lantern_cry_fires_five_and_camera_pulls_back() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 14.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController
	var rig: CameraRig = player.get_node("CameraRig") as CameraRig

	var spawner := EnemySpawner.new()
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var matron: Node3D = MatronScene.instantiate()
	add_child_autofree(matron)
	matron.setup(player, forms, spawner, 123)
	matron.wake()

	# Proximity camera pullback even WITHOUT lock-on
	assert_null(rig.lock_target)
	for _i: int in range(40):
		rig.update_camera(0.05, player.global_position)
	var spring: SpringArm3D = rig.get_node("SpringArm3D") as SpringArm3D
	assert_gt(spring.spring_length, CameraRig.BASE_SPRING_LENGTH * 1.6)

	# Cry fires 5 reflectable shots; summon spawns 3 Husks
	matron.execute_attack(BrainScript.ATK_CRY)
	assert_eq(spawner.active_projectile_count(), Tuning.MATRON_CRY_SHOTS)

	matron.execute_attack(BrainScript.ATK_SUMMON)
	assert_eq(spawner.alive_count(), Tuning.MATRON_SUMMON_HUSKS)

	# Break 4 masks via part take_hit -> hearth exposed, Ember hit lights dead lantern
	for i: int in range(4):
		var mask_part: Area3D = matron.get_mask_part(i)
		mask_part.take_hit({"dmg": 40.0, "element": Arsenal.STYLE_MOON})
	assert_eq(matron.brain.phase, BrainScript.PHASE_HEARTH)
	var hearth: Area3D = matron.get_hearth_part()
	assert_true(hearth.is_in_group(&"combat_target"))
	hearth.take_hit({"dmg": 10.0, "element": Arsenal.STYLE_EMBER})
	assert_eq(matron.brain.lit_lanterns, 1)
	hearth.take_hit({"dmg": 10.0, "element": Arsenal.STYLE_MOON})
	assert_eq(matron.brain.lit_lanterns, 1)
	# Passive fire-trail DoT ticks do not light dead lanterns
	hearth.take_hit({"dmg": 2.5, "element": Arsenal.STYLE_EMBER, "dot": true})
	assert_eq(matron.brain.lit_lanterns, 1)

	# Hearth 0 transitions to Empty House Phase 3; defeating core defeats Matron and reset restores ember emission
	hearth.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_MOON})
	assert_eq(matron.brain.phase, BrainScript.PHASE_EMPTY_HOUSE)
	assert_false(matron.is_defeated())
	hearth.take_hit({"dmg": 999.0, "element": Arsenal.STYLE_MOON})
	assert_true(matron.is_defeated())
	matron.reset_boss(456)
	assert_almost_eq(matron._hearth_mat.emission.r, 0.96, 0.02)
	assert_almost_eq(matron._hearth_mat.emission_energy_multiplier, 2.0, 0.01)


func test_matron_swipe_parry_pull_velocity_and_summon_cap() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.0, 4.0)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var lantern: LanternController = player.get_node("Lantern") as LanternController

	var spawner := EnemySpawner.new()
	add_child_autofree(spawner)
	spawner.setup(player, forms, lantern)

	var matron: MatronBoss = MatronScene.instantiate() as MatronBoss
	add_child_autofree(matron)
	matron.setup(player, forms, spawner, 77)
	matron.wake()

	# Parrying swipe staggers Matron and deals 0 damage
	assert_true(forms.arsenal.switch_style(player.sim_time))
	forms.start_guard(player.sim_time)
	matron.execute_attack(BrainScript.ATK_SWIPE)
	assert_almost_eq(player.stats.hp, Tuning.PLAYER_HP, 0.01)
	assert_gt(matron._stagger_left, 0.0)

	# Pull applies inward external_pull toward (0, 0)
	matron._stagger_left = 0.0
	player.global_position = Vector3(0.0, 0.0, 10.0)
	matron._begin_attack(BrainScript.ATK_PULL)
	matron.step_boss(0.05)
	assert_lt(player.external_pull.y, -1.0)

	# Summon caps live summoned Husks at 9 and skips ATK_SUMMON once full
	for _i: int in range(5):
		matron.execute_attack(BrainScript.ATK_SUMMON)
	assert_eq(spawner.summoned_husk_count(), 9)
	assert_false(matron.brain.available_attacks(false).has(BrainScript.ATK_SUMMON))
