extends GutTest

const FieldScene := preload("res://scenes/world/field.tscn")
const FieldScript := preload("res://scripts/world/field.gd")
const BreakablesScript := preload("res://scripts/world/breakables.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")


func after_each() -> void:
	# Flush end-of-frame queue_free() on detached rebuild/shatter nodes and return GUT to idle frame.
	await get_tree().process_frame


func test_seeded_nest_points_deterministic_and_well_placed() -> void:
	var a: Array[Vector2] = FieldScript.compute_nest_points(42)
	var b: Array[Vector2] = FieldScript.compute_nest_points(42)
	var c: Array[Vector2] = FieldScript.compute_nest_points(99)

	assert_gte(a.size(), Tuning.NESTS_MIN)
	assert_lte(a.size(), Tuning.NESTS_MAX)
	assert_eq(a, b)
	assert_ne(a, c)

	var spawn: Vector2 = FieldScript.DEFAULT_PLAYER_SPAWN
	for p: Vector2 in a:
		assert_gt(p.length(), FieldScript.BOSS_SQUARE_RADIUS + 15.0)
		assert_lt(absf(p.x), FieldScript.FIELD_HALF - 10.0)
		assert_lt(absf(p.y), FieldScript.FIELD_HALF - 10.0)
		assert_gt(p.distance_to(spawn), Tuning.NESTS_WAKE_DIST + 2.0)


func test_field_heightmap_collider_matches_height_at_and_builds_grass() -> void:
	var field: Node3D = FieldScene.instantiate()
	add_child_autofree(field)
	var layout: Dictionary = field.build(7)

	var nest_arr: Array = layout["nest_points"] as Array
	assert_gte(nest_arr.size(), Tuning.NESTS_MIN)
	assert_lte(nest_arr.size(), Tuning.NESTS_MAX)
	var sq: Dictionary = layout["boss_square"] as Dictionary
	assert_almost_eq(float(sq["radius"]), 15.0, 0.01)

	var grass: MultiMeshInstance3D = field.grass_mesh
	assert_not_null(grass)
	assert_not_null(grass.multimesh)
	assert_eq(grass.multimesh.instance_count, FieldScript.GRASS_PER_CHUNK)
	assert_eq(field.total_grass_count(), FieldScript.GRASS_PER_CHUNK * 16)
	assert_true(grass.material_override is ShaderMaterial)
	assert_eq(grass.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	await get_tree().physics_frame
	await get_tree().physics_frame

	var space: PhysicsDirectSpaceState3D = field.get_world_3d().direct_space_state
	var samples: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(38.0, -26.0),
		Vector2(-48.0, -34.0),
		Vector2(54.0, 42.0),
	]
	for pt: Vector2 in samples:
		var expected_y: float = FieldScript.height_at(pt.x, pt.y)
		var ray := PhysicsRayQueryParameters3D.create(
			Vector3(pt.x, 30.0, pt.y),
			Vector3(pt.x, -30.0, pt.y),
			Tuning.LAYER_WORLD,
		)
		var hit: Dictionary = space.intersect_ray(ray)
		assert_false(hit.is_empty(), "Expected ground hit at %s" % [pt])
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"] as Vector3
			assert_almost_eq(hit_pos.y, expected_y, 0.15)


func test_breakables_shatter_into_dynamic_debris_and_despawn_after_8s() -> void:
	var breakables := Node3D.new()
	breakables.set_script(BreakablesScript)
	add_child_autofree(breakables)

	breakables.add_prop(BreakablesScript.KIND_FENCE, Vector3(0.0, 0.0, 0.0), 0.0)
	breakables.add_prop(BreakablesScript.KIND_STONE_LANTERN, Vector3(10.0, 0.0, 0.0), 0.0)
	breakables.add_prop(BreakablesScript.KIND_PAPER_DOOR, Vector3(20.0, 0.0, 0.0), 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_eq(breakables.active_prop_count(), 3)
	assert_eq(breakables.active_debris_count(), 0)

	# Miss far away
	assert_eq(breakables.hit_at(Vector3(50.0, 0.5, 50.0), 2.0, 8.0), 0)
	assert_eq(breakables.active_prop_count(), 3)

	# Confirm fence static collider exists before hitting, then detaches on the same tick
	var space: PhysicsDirectSpaceState3D = breakables.get_world_3d().direct_space_state
	var same_tick_ray := PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 0.5, 2.0),
		Vector3(0.0, 0.5, -2.0),
		Tuning.LAYER_WORLD,
	)
	assert_false(space.intersect_ray(same_tick_ray).is_empty(), "fence collider should exist before hit_at")
	var broken: int = breakables.hit_at(Vector3(0.0, 0.5, 1.0), 2.0, 8.0)
	assert_eq(broken, 1)
	assert_eq(breakables.active_prop_count(), 2)
	assert_gt(breakables.active_debris_count(), 0)
	assert_true(space.intersect_ray(same_tick_ray).is_empty())

	# Tick 7.5s -> debris still alive
	breakables._physics_process(7.5)
	assert_gt(breakables.active_debris_count(), 0)

	# Tick past 8.0s -> despawned
	breakables._physics_process(0.6)
	assert_eq(breakables.active_debris_count(), 0)


func test_blink_to_climbs_uphill_terrain_slope() -> void:
	var field: Node3D = FieldScene.instantiate()
	add_child_autofree(field)
	field.build(1)

	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)

	# Find an uphill pair on the rolling field (rise >= 0.45 m over 6 m)
	var start_xz := Vector2(36.0, 0.0)
	var dir_xz := Vector2(1.0, 0.0)
	var best_rise: float = -10.0
	for angle_idx: int in range(16):
		var ang: float = float(angle_idx) * TAU / 16.0
		var cand_dir := Vector2(cos(ang), sin(ang))
		for gx: int in range(-60, 61, 12):
			for gz: int in range(-60, 61, 12):
				var p0 := Vector2(float(gx), float(gz))
				if p0.length() < 32.0:
					continue
				var p1: Vector2 = p0 + cand_dir * Tuning.MOON_F3_DIST
				var blocked: bool = false
				for isl: Dictionary in field.ruin_islands:
					var ic: Vector2 = isl["center"] as Vector2
					if p0.distance_to(ic) < 20.0 or p1.distance_to(ic) < 20.0:
						blocked = true
						break
				if blocked:
					continue
				var rise: float = FieldScript.height_at(p1.x, p1.y) - FieldScript.height_at(p0.x, p0.y)
				if rise > best_rise:
					best_rise = rise
					start_xz = p0
					dir_xz = cand_dir

	assert_gt(best_rise, 0.35)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var start_y: float = FieldScript.height_at(start_xz.x, start_xz.y) + 0.05
	player.global_position = Vector3(start_xz.x, start_y, start_xz.y)
	player.blink_to(dir_xz, Tuning.MOON_F3_DIST)

	var moved_xz: float = Vector2(player.global_position.x - start_xz.x, player.global_position.z - start_xz.y).length()
	assert_gt(moved_xz, Tuning.MOON_F3_DIST * 0.85)


func test_camera_shoulder_offset_pulls_in_near_right_wall() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = Tuning.LAYER_WORLD
	wall.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 6.0, 12.0)
	col.shape = box
	wall.add_child(col)
	# Wall right next to the camera's right side (+X = 0.45 m from spring center)
	wall.position = Vector3(0.45, 2.0, 3.5)
	add_child_autofree(wall)

	var player: CharacterBody3D = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame

	var rig: CameraRig = player.get_node("CameraRig") as CameraRig
	rig.yaw = 0.0
	rig.pitch = 0.0
	rig.update_camera(0.5, player.global_position)
	assert_lt(rig.get_camera().position.x, 0.25)


func test_field_rebuild_replaces_generated_root_cleanly() -> void:
	var field: Node3D = FieldScene.instantiate()
	add_child_autofree(field)
	field.build(7)
	field.build(8)
	var gen_count: int = 0
	for child: Node in field.get_children():
		if child.name.begins_with("Generated"):
			gen_count += 1
	assert_eq(gen_count, 1)
	assert_not_null(field.get_node_or_null("Generated"))
