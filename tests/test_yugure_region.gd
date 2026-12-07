extends GutTest

const FieldScene := preload("res://scenes/world/field.tscn")
const MainScene := preload("res://scenes/main.tscn")
const HuskScene := preload("res://scenes/enemies/husk.tscn")
const WailerScene := preload("res://scenes/enemies/wailer.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	await get_tree().process_frame


func test_yugure_layout_is_deterministic_and_places_four_islands_and_four_to_six_nests() -> void:
	var a: Dictionary = YugureLayout.generate(42)
	var b: Dictionary = YugureLayout.generate(42)
	var c: Dictionary = YugureLayout.generate(1337)

	assert_eq(a["ruin_islands"], b["ruin_islands"])
	assert_eq(a["nest_points"], b["nest_points"])
	assert_ne(a["nest_points"], c["nest_points"])

	var seen_counts: Dictionary = {}
	for s: int in range(1, 25):
		var layout: Dictionary = YugureLayout.generate(s * 97 + 13)
		var islands: Array = layout["ruin_islands"] as Array
		var nests: Array = layout["nest_points"] as Array
		assert_eq(islands.size(), 4, "Seed %d must place all 4 ruin islands" % s)
		assert_gte(nests.size(), Tuning.NESTS_MIN, "Seed %d must place at least 4 nests" % s)
		assert_lte(nests.size(), Tuning.NESTS_MAX, "Seed %d must place at most 6 nests" % s)
		seen_counts[nests.size()] = true

		var seen_types: Dictionary = {}
		for isl_v: Variant in islands:
			var isl: Dictionary = isl_v as Dictionary
			var t: StringName = isl["type"] as StringName
			seen_types[t] = true
			var center: Vector2 = isl["center"] as Vector2
			var rad: float = float(isl["radius"])
			assert_lt(absf(center.x), YugureLayout.FIELD_HALF - rad - 4.0)
			assert_lt(absf(center.y), YugureLayout.FIELD_HALF - rad - 4.0)
			assert_gt(center.length(), YugureLayout.BOSS_SQUARE_RADIUS + rad + 16.0)
			assert_gt(center.distance_to(YugureLayout.DEFAULT_PLAYER_SPAWN), rad + 10.0)
		assert_eq(seen_types.size(), 4, "Seed %d must include every ruin archetype once" % s)

		var water_zones: Array[Dictionary] = []
		for wz_v: Variant in layout["water_zones"] as Array:
			water_zones.append(wz_v as Dictionary)
		for i: int in range(nests.size()):
			var np: Vector2 = nests[i] as Vector2
			assert_lt(absf(np.x), YugureLayout.FIELD_HALF - 12.0)
			assert_lt(absf(np.y), YugureLayout.FIELD_HALF - 12.0)
			assert_gt(np.length(), YugureLayout.BOSS_SQUARE_RADIUS + 20.0)
			assert_gt(np.distance_to(YugureLayout.DEFAULT_PLAYER_SPAWN), Tuning.NESTS_WAKE_DIST + 4.0)
			assert_false(YugureLayout.is_in_water(np, water_zones), "Nest must not spawn submerged in water")
			for isl_v: Variant in islands:
				var isl: Dictionary = isl_v as Dictionary
				assert_gt(np.distance_to(isl["center"] as Vector2), float(isl["radius"]) + 10.0)
			for j: int in range(i + 1, nests.size()):
				assert_gt(np.distance_to(nests[j] as Vector2), 26.0)

	assert_true(seen_counts.has(4) and seen_counts.has(5) and seen_counts.has(6), "Seeds should produce 4, 5, and 6 nest runs")

	# Edge seeds (0, negative, large) remain deterministic and valid.
	for edge_seed: int in [0, -42, 2147483647]:
		var edge_layout: Dictionary = YugureLayout.generate(edge_seed)
		assert_eq((edge_layout["ruin_islands"] as Array).size(), 4)
		var edge_nests: int = (edge_layout["nest_points"] as Array).size()
		assert_gte(edge_nests, Tuning.NESTS_MIN)
		assert_lte(edge_nests, Tuning.NESTS_MAX)


func test_fixed_terrain_has_boss_flat_terraces_riverbed_and_walkable_slopes() -> void:
	assert_almost_eq(YugureLayout.height_at(NAN, 0.0), 0.0, 0.001)
	assert_almost_eq(YugureLayout.height_at(0.0, INF), 0.0, 0.001)
	assert_almost_eq(YugureLayout.height_at(0.0, 0.0), 0.0, 0.001)
	assert_almost_eq(YugureLayout.height_at(14.0, 0.0), 0.0, 0.01)

	# All fixed clearing pads stay level inside r <= 9 m so ruin walls never float.
	for pad: Dictionary in YugureLayout.ISLAND_PADS:
		var c: Vector2 = pad["center"] as Vector2
		var cy: float = YugureLayout.height_at(c.x, c.y)
		for ang_i: int in range(8):
			var ang: float = float(ang_i) * TAU / 8.0
			var sample_y: float = YugureLayout.height_at(c.x + cos(ang) * 9.0, c.y + sin(ang) * 9.0)
			assert_almost_eq(sample_y, cy, 0.06, "Pad at %s should stay flat" % [c])

	# Dry riverbed dips below 0 and rice terraces rise above 1 m.
	var min_h: float = 999.0
	var max_h: float = -999.0
	var max_slope: float = 0.0
	for gx: int in range(-152, 153, 4):
		for gz: int in range(-152, 153, 4):
			var x: float = float(gx)
			var z: float = float(gz)
			var h: float = YugureLayout.height_at(x, z)
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
			var hx: float = absf(YugureLayout.height_at(x + 2.0, z) - h) / 2.0
			var hz: float = absf(YugureLayout.height_at(x, z + 2.0) - h) / 2.0
			max_slope = maxf(max_slope, sqrt(hx * hx + hz * hz))

	assert_lt(min_h, -0.8, "Dry riverbed should carve a shallow valley")
	assert_gt(max_h, 1.4, "Rice terraces and rolling hills should rise cleanly")
	assert_lt(max_slope, tan(deg_to_rad(20.0)), "Every slope must stay smoothly walkable and blinkable (<= 20 deg)")


func test_water_zones_slow_movement_to_0_75x_for_player_and_enemies() -> void:
	BindingsStore.apply_to_input_map(InputActions.default_bindings())
	var field: YugureField = FieldScene.instantiate() as YugureField
	add_child_autofree(field)
	var layout: Dictionary = field.build(42)
	var zones: Array = layout["water_zones"] as Array
	assert_gte(zones.size(), 2, "Expected flooded terrace pool plus seeded pond shrine water")

	var pond_center := Vector2.ZERO
	for z_v: Variant in zones:
		var z_dict: Dictionary = z_v as Dictionary
		if z_dict.get("kind", &"") == &"pond_shrine":
			pond_center = z_dict["center"] as Vector2
	assert_ne(pond_center, Vector2.ZERO)

	assert_almost_eq(field.water_speed_scale_at(pond_center), Tuning.WATER_SPEED_SCALE, 0.001)
	assert_almost_eq(field.water_speed_scale_at(YugureLayout.BOSS_SQUARE_CENTER), 1.0, 0.001)

	# PlayerController walk speed slows to 0.75x when standing inside pond shrine water.
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	player.position = Vector3(0.0, 0.05, 6.0)
	add_child_autofree(player)
	player.water_speed_fn = Callable(field, &"water_speed_scale_at")
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner

	var dry_husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	dry_husk.position = Vector3(-6.0, 0.05, -6.0)
	add_child_autofree(dry_husk)
	dry_husk.wake()

	var wet_husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	wet_husk.position = Vector3(6.0, 0.05, -6.0)
	add_child_autofree(wet_husk)
	wet_husk.wake()

	await get_tree().physics_frame

	Input.action_press(InputActions.MOVE_F)
	player._physics_process(0.016)
	var dry_player_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	player.global_position = Vector3(pond_center.x + 4.0, YugureLayout.height_at(pond_center.x + 4.0, pond_center.y) + 0.05, pond_center.y)
	player._physics_process(0.016)
	var wet_player_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release(InputActions.MOVE_F)
	assert_gt(dry_player_speed, 5.0)
	assert_almost_eq(wet_player_speed / dry_player_speed, Tuning.WATER_SPEED_SCALE, 0.04)

	# Husk chase speed slows to 0.75x when water_speed_scale is passed.
	player.global_position = Vector3(0.0, 0.05, 6.0)
	dry_husk.step_ai(0.016, player, forms, true, 1.0, 1.0)
	var dry_speed: float = Vector2(dry_husk.velocity.x, dry_husk.velocity.z).length()
	wet_husk.step_ai(0.016, player, forms, true, 1.0, Tuning.WATER_SPEED_SCALE)
	var wet_speed: float = Vector2(wet_husk.velocity.x, wet_husk.velocity.z).length()

	assert_gt(dry_speed, 2.5)
	assert_almost_eq(wet_speed / dry_speed, Tuning.WATER_SPEED_SCALE, 0.04)


func test_chunk_grid_covers_320m_and_culls_distant_chunks_while_keeping_boss_square() -> void:
	assert_eq(YugureLayout.chunk_of(Vector2(-159.0, -159.0)), Vector2i(0, 0))
	assert_eq(YugureLayout.chunk_of(Vector2(159.0, 159.0)), Vector2i(3, 3))
	assert_eq(YugureLayout.chunk_of(Vector2(10.0, 10.0)), Vector2i(2, 2))
	assert_eq(YugureLayout.chunk_of(Vector2(-999.0, 999.0)), Vector2i(0, 3))

	var field: YugureField = FieldScene.instantiate() as YugureField
	add_child_autofree(field)
	field.build(42)

	assert_eq(field.chunk_count(), 16)
	assert_eq(field.total_grass_count(), YugureField.GRASS_PER_CHUNK * 16)

	# Far corner without boss awake -> 2x2 active (4 chunks), 12 culled.
	field.update_active_chunks(Vector2(-145.0, -145.0), false)
	assert_eq(field.get_active_chunk_count(), 4)
	assert_true(field.is_chunk_active(Vector2i(0, 0)))
	assert_true(field.is_chunk_active(Vector2i(1, 1)))
	assert_false(field.is_chunk_active(Vector2i(3, 3)))
	assert_false(field.is_chunk_active(Vector2i(2, 2)))

	# Wake boss from corner -> 4 center chunks touching (0, 0) stay active (4 + 4 - 1 overlap = 7).
	field.update_active_chunks(Vector2(-145.0, -145.0), true)
	assert_eq(field.get_active_chunk_count(), 7)
	assert_true(field.is_chunk_active(Vector2i(2, 2)))
	assert_false(field.is_chunk_active(Vector2i(3, 3)))

	# Player spawn at (0, 34) -> chunk (2, 2), 3x3 neighborhood = 9 active chunks.
	field.update_active_chunks(YugureLayout.DEFAULT_PLAYER_SPAWN, false)
	assert_eq(field.get_active_chunk_count(), 9)
	assert_true(field.is_chunk_active(Vector2i(2, 2)))
	assert_false(field.is_chunk_active(Vector2i(0, 0)))


func test_all_four_ruin_islands_mount_models_colliders_and_breakable_obstacles() -> void:
	var field: YugureField = FieldScene.instantiate() as YugureField
	add_child_autofree(field)
	field.build(17)

	# Verify all 4 collider roots, Pond Shrine ToriiModel, and BambooStalks MultiMesh actually mounted.
	var col_root: Node = field.get_node_or_null("Generated/RuinColliders")
	assert_not_null(col_root)
	for expected_col: String in ["FarmhouseClusterColliders", "GraveyardColliders", "PondShrineColliders", "BambooGroveColliders"]:
		assert_not_null(col_root.get_node_or_null(expected_col), "Missing collider root: %s" % expected_col)

	var found_torii: bool = false
	var found_bamboo: bool = false
	for isl: Dictionary in field.ruin_islands:
		var coord: Vector2i = isl["chunk"] as Vector2i
		var chunk_node: Node = field.get_node_or_null("Generated/Chunks/Chunk_%d_%d" % [coord.x, coord.y])
		assert_not_null(chunk_node)
		if isl["type"] == YugureLayout.ISLAND_POND_SHRINE:
			found_torii = chunk_node.get_node_or_null("PondShrineVisual/ToriiModel") != null
		elif isl["type"] == YugureLayout.ISLAND_BAMBOO:
			var stalks: MultiMeshInstance3D = chunk_node.get_node_or_null("BambooGroveVisual/BambooStalks") as MultiMeshInstance3D
			found_bamboo = stalks != null and stalks.multimesh != null and stalks.multimesh.instance_count == 128
	assert_true(found_torii, "Pond Shrine must mount ToriiModel")
	assert_true(found_bamboo, "Bamboo Grove must mount 128 instanced BambooStalks")

	assert_gt(field.breakables.active_prop_count(), 14, "Expected breakables across boss square, approach, and ruin islands")

	# Every intact breakable carries a dynamic NavigationObstacle3D (avoidance on, static navmesh unaffected).
	var obs_count: int = 0
	for child: Node in field.breakables.get_children():
		if child is StaticBody3D:
			var obs: NavigationObstacle3D = child.get_node_or_null("NavObstacle") as NavigationObstacle3D
			assert_not_null(obs, "Breakable prop must attach a NavigationObstacle3D")
			if obs != null:
				assert_true(obs.avoidance_enabled)
				assert_false(obs.affect_navigation_mesh)
				assert_gt(obs.radius, 0.5)
				obs_count += 1
	assert_eq(obs_count, field.breakables.active_prop_count())

	# Chunk culling hides breakables inside culled chunks while keeping active-chunk breakables visible.
	field.update_active_chunks(Vector2(-145.0, -145.0), false)
	var hidden_props: int = 0
	for child: Node in field.breakables.get_children():
		if child is StaticBody3D and not (child as StaticBody3D).visible:
			hidden_props += 1
	assert_gt(hidden_props, 0, "Expected distant breakables to hide when their chunk is culled")


func test_navigation_server_bakes_cleanly_and_routes_enemies_around_solid_ruin_wall() -> void:
	var field: YugureField = FieldScene.instantiate() as YugureField
	add_child_autofree(field)
	field.build(42)
	assert_not_null(field.nav_region)
	assert_not_null(field.nav_region.navigation_mesh)
	assert_gt(field.nav_region.navigation_mesh.get_polygon_count(), 40, "320m navmesh should bake cleanly with >40 polys")

	# Locate the seeded farmhouse cluster to test routing around its solid back wall.
	var farmhouse: Dictionary = {}
	for isl: Dictionary in field.ruin_islands:
		if isl["type"] == YugureLayout.ISLAND_FARMHOUSE:
			farmhouse = isl
			break
	assert_false(farmhouse.is_empty())

	var center: Vector2 = farmhouse["center"] as Vector2
	var yaw: float = float(farmhouse["yaw"])
	var basis := Basis(Vector3.UP, yaw)
	# South wall sits at local z = +4.0 (width 10 m). Place Husk outside at local (0, 6.2) and Player inside at local (0, 0).
	var outside_off: Vector3 = basis * Vector3(0.0, 0.0, 6.5)
	var inside_off: Vector3 = basis * Vector3(0.0, 0.0, 0.0)
	var husk_xz := Vector2(center.x + outside_off.x, center.y + outside_off.z)
	var player_xz := Vector2(center.x + inside_off.x, center.y + inside_off.z)

	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child_autofree(player)
	player.global_position = Vector3(player_xz.x, YugureLayout.height_at(player_xz.x, player_xz.y) + 0.05, player_xz.y)
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner

	var husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	husk.position = Vector3(husk_xz.x, YugureLayout.height_at(husk_xz.x, husk_xz.y) + 0.05, husk_xz.y)
	add_child_autofree(husk)
	husk.wake()

	# Wait for NavigationServer3D async region sync (typically 3-5 physics frames).
	var map_rid: RID = field.get_world_3d().navigation_map
	var path := PackedVector3Array()
	for _frame: int in range(12):
		await get_tree().physics_frame
		path = NavigationServer3D.map_get_path(map_rid, husk.global_position, player.global_position, true)
		if path.size() > 0:
			break
	assert_gt(path.size(), 2, "Path from behind solid farmhouse wall should detour with >2 waypoints")
	var path_len: float = 0.0
	for idx: int in range(path.size() - 1):
		path_len += path[idx].distance_to(path[idx + 1])
	var straight_dist: float = husk.global_position.distance_to(player.global_position)
	assert_gt(path_len, straight_dist + 2.5, "Navmesh detour around 10 m farmhouse wall must exceed straight-line distance")

	# Step Husk AI and verify it steers sideways around the solid wall instead of pushing straight into it.
	husk.step_ai(1.0 / 60.0, player, forms, true, 1.0, 1.0)
	var move_dir: Vector2 = Vector2(husk.velocity.x, husk.velocity.z).normalized()
	var straight_dir: Vector2 = (player_xz - husk_xz).normalized()
	assert_lt(move_dir.dot(straight_dir), 0.88, "Husk should steer along nav detour rather than straight into solid wall")

	# Shattering the north paper door removes its NavigationObstacle3D on the same tick and leaves the doorway passable.
	var door_off: Vector3 = basis * Vector3(0.0, 0.0, -4.0)
	var door_pos := Vector3(center.x + door_off.x, YugureLayout.height_at(center.x + door_off.x, center.y + door_off.z), center.y + door_off.z)
	var before_props: int = field.breakables.active_prop_count()
	var broken: int = field.breakables.hit_at(door_pos + Vector3(0.0, 1.0, 0.0), 1.5, 8.0)
	assert_gte(broken, 1, "Expected north farmhouse paper door to shatter")
	assert_eq(field.breakables.active_prop_count(), before_props - broken)
	var north_out: Vector3 = basis * Vector3(0.0, 0.0, -6.5)
	var door_start := Vector3(center.x + north_out.x, YugureLayout.height_at(center.x + north_out.x, center.y + north_out.z), center.y + north_out.z)
	var door_path: PackedVector3Array = NavigationServer3D.map_get_path(map_rid, door_start, player.global_position, true)
	assert_gte(door_path.size(), 2, "Open farmhouse doorway must be passable on static navmesh without rebake")
	var door_len: float = 0.0
	for idx: int in range(door_path.size() - 1):
		door_len += door_path[idx].distance_to(door_path[idx + 1])
	assert_lt(door_len, door_start.distance_to(player.global_position) + 1.5, "Path through open north doorway should go straight in without detouring")

	# Verify Wailer carries EnemyNavAgent and steers off-axis around the solid south farmhouse wall when closing in.
	var wailer: WailerEnemy = WailerScene.instantiate() as WailerEnemy
	var w_off: Vector3 = basis * Vector3(0.0, 0.0, 15.5)
	var w_xz := Vector2(center.x + w_off.x, center.y + w_off.z)
	wailer.position = Vector3(w_xz.x, YugureLayout.height_at(w_xz.x, w_xz.y) + 0.05, w_xz.y)
	add_child_autofree(wailer)
	assert_true(wailer.get_node_or_null("NavAgent") is EnemyNavAgent)
	wailer.wake()
	wailer.step_ai(1.0 / 60.0, player, false, null, 1.0, 1.0)
	var w_vel_xz := Vector2(wailer.velocity.x, wailer.velocity.z)
	assert_gt(w_vel_xz.length(), 2.0)
	var w_straight: Vector2 = (player_xz - w_xz).normalized()
	assert_lt(w_vel_xz.normalized().dot(w_straight), 0.92, "Wailer should steer around solid farmhouse wall via navmesh")

	# Multi-frame RVO2 callback + water entry clamps speed to <= 0.75x and stop() ignores stale callbacks.
	var nav_agent: EnemyNavAgent = husk.get_node("NavAgent") as EnemyNavAgent
	for _i: int in range(3):
		husk.step_ai(1.0 / 60.0, player, forms, true, 1.0, 1.0)
		await get_tree().physics_frame
	husk.step_ai(1.0 / 60.0, player, forms, true, 1.0, Tuning.WATER_SPEED_SCALE)
	var wet_rvo_speed: float = Vector2(husk.velocity.x, husk.velocity.z).length()
	assert_lte(wet_rvo_speed, Tuning.HUSK_SPEED * Tuning.WATER_SPEED_SCALE + 0.05, "RVO2 velocity must clamp immediately on water entry")

	nav_agent.stop()
	nav_agent._on_velocity_computed(Vector3(3.0, 0.0, 0.0))
	assert_false(nav_agent._has_safe_vel, "stop() must ignore stale RVO2 callbacks while nav is inactive")

	# Rebuild replaces NavigationRegion3D cleanly leaving exactly 1 active region in the map.
	field.build(99)
	for _f: int in range(4):
		await get_tree().physics_frame
	assert_eq(NavigationServer3D.map_get_regions(map_rid).size(), 1, "Rebuild must leave exactly one active NavigationRegion3D")


func test_full_320m_region_traversal_and_combat_hold_60fps_cpu_budget() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = ""
	add_child_autofree(main)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	var spawner: EnemySpawner = main.get_node("EnemySpawner") as EnemySpawner
	var matron: MatronBoss = main.get_node("Matron") as MatronBoss
	var field: YugureField = main.get_node("Field") as YugureField

	player.stats.god_mode = true
	matron.wake()
	# Wake every nest across the 320 m region for worst-case AI + navmesh load.
	for child: Node in spawner.get_children():
		if child.has_method(&"wake"):
			child.call(&"wake")

	const TICKS: int = 120
	var start_us: int = Time.get_ticks_usec()
	for t: int in range(TICKS):
		# Cross chunk boundaries during the benchmark to exercise chunk updates too.
		if t == 40:
			player.global_position = Vector3(-95.0, YugureLayout.height_at(-95.0, -95.0) + 0.05, -95.0)
		elif t == 80:
			player.global_position = Vector3(10.0, YugureLayout.height_at(10.0, 10.0) + 0.05, 10.0)
		player._physics_process(1.0 / 60.0)
		forms._physics_process(1.0 / 60.0)
		spawner._physics_process(1.0 / 60.0)
		matron.step_boss(1.0 / 60.0)
		main._physics_process(1.0 / 60.0)
	var elapsed_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	var avg_ms: float = elapsed_ms / float(TICKS)
	gut.p("MS-22 320m full-region CPU avg: %.3f ms/tick (active_chunks=%d, alive=%d, nav_polys=%d)" % [
		avg_ms,
		field.get_active_chunk_count(),
		spawner.alive_count(),
		field.nav_region.navigation_mesh.get_polygon_count(),
	])
	assert_lt(avg_ms, 16.7, "Full 320 m region + navmesh + awake nests must hold 60 fps CPU budget")
	assert_true(player.global_position.is_finite())
