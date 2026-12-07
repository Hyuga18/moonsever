extends GutTest

const MainScene := preload("res://scenes/main.tscn")
const _TEST_PROGRESS_PATH: String = "user://test_ms24_progress.cfg"


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	BindingsStore.release_all_actions()
	if FileAccess.file_exists(_TEST_PROGRESS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_TEST_PROGRESS_PATH))
	await get_tree().process_frame


func test_progress_store_persists_survivors_notes_and_recovers_from_corrupt_file() -> void:
	var store := ProgressStore.new(_TEST_PROGRESS_PATH)
	assert_eq(store.rescued_survivors.size(), 0)
	assert_eq(store.collected_notes.size(), 0)

	assert_true(store.record_survivor(&"blacksmith"))
	assert_false(store.record_survivor(&"blacksmith"), "Duplicate survivor rescue should be idempotent")
	assert_true(store.record_note(&"note_01"))
	assert_false(store.record_note(&"invalid_note_id"), "Unknown note IDs must be rejected")
	assert_eq(store.save_to_disk(), OK)

	var reloaded := ProgressStore.new(_TEST_PROGRESS_PATH)
	reloaded.load_from_disk()
	assert_true(reloaded.has_survivor(&"blacksmith"))
	assert_true(reloaded.has_note(&"note_01"))
	assert_eq(reloaded.rescued_survivors.size(), 1)
	assert_eq(reloaded.collected_notes.size(), 1)

	# Corrupt config and unsafe Object() payloads fall back safely without engine errors.
	var f: FileAccess = FileAccess.open(_TEST_PROGRESS_PATH, FileAccess.WRITE)
	f.store_string("{{{corrupt_cfg===\n[progress]\nsurvivors=Object(Node,\"x\":1)\nnotes=not_an_array\n")
	f.close()
	var recovered := ProgressStore.new(_TEST_PROGRESS_PATH)
	recovered.load_from_disk()
	assert_eq(recovered.rescued_survivors.size(), 0)
	assert_eq(recovered.collected_notes.size(), 0)

	# UTF-8 BOM is accepted; oversized payloads (> 16 KB) are rejected safely.
	var bom_store := ProgressStore.new(_TEST_PROGRESS_PATH)
	bom_store.deserialize("\uFEFF[progress]\nsurvivors=[\"monk\"]\nnotes=[\"note_02\"]\n")
	assert_true(bom_store.has_survivor(&"monk"))
	assert_true(bom_store.has_note(&"note_02"))
	var huge: String = "[progress]\nsurvivors=[\"blacksmith\"]\n# " + "x".repeat(20000)
	bom_store.deserialize(huge)
	assert_eq(bom_store.rescued_survivors.size(), 0)


func test_seeded_layout_places_one_survivor_and_one_teacher_note_deterministically() -> void:
	var a: Dictionary = YugureLayout.generate(77)
	var b: Dictionary = YugureLayout.generate(77)
	assert_eq(a["survivor"], b["survivor"])
	assert_eq(a["teacher_note"], b["teacher_note"])

	var surv: Dictionary = a["survivor"] as Dictionary
	var note: Dictionary = a["teacher_note"] as Dictionary
	assert_true(ProgressStore.is_valid_survivor_id(surv["id"] as StringName))
	assert_true(ProgressStore.is_valid_note_id(note["id"] as StringName))
	var s_pos: Vector2 = surv["center"] as Vector2
	var n_pos: Vector2 = note["center"] as Vector2
	assert_gt(s_pos.distance_to(n_pos), 24.0)
	assert_gt(s_pos.length(), YugureLayout.BOSS_SQUARE_RADIUS + 20.0)
	assert_gt(n_pos.length(), YugureLayout.BOSS_SQUARE_RADIUS + 20.0)

	# MapCanvas schema helpers resolve real YugureLayout water zones and ruin labels.
	var water_zones: Array = a["water_zones"] as Array
	assert_gt(water_zones.size(), 0)
	var saw_rect: bool = false
	var saw_circle: bool = false
	for wz_v: Variant in water_zones:
		var shape: StringName = MapOverlay.MapCanvas.water_zone_shape(wz_v as Dictionary)
		assert_ne(shape, &"", "Every layout water zone must map to a drawable shape")
		if shape == &"rect":
			saw_rect = true
		elif shape == &"circle":
			saw_circle = true
	assert_true(saw_rect and saw_circle, "Layout should expose both terrace rect and pond circle water zones")

	var seen_labels: Dictionary = {}
	for isl_v: Variant in a["ruin_islands"] as Array:
		var lbl: String = MapOverlay.MapCanvas.ruin_label_for(isl_v as Dictionary)
		assert_ne(lbl, "Ruins", "Ruin islands should resolve to specific archetype labels")
		seen_labels[lbl] = true
	assert_eq(seen_labels.size(), 4, "All 4 ruin archetypes should have distinct map labels")


func test_main_scene_map_overlay_live_bindings_discovery_and_rescue_note_persistence() -> void:
	var main: Node3D = MainScene.instantiate() as Node3D
	main.progress_path = _TEST_PROGRESS_PATH
	add_child_autofree(main)
	await get_tree().physics_frame

	var player: PlayerController = main.get_node("Player") as PlayerController
	var map_overlay: MapOverlay = main.get_node("MapOverlay") as MapOverlay
	var interact_overlay: InteractOverlay = main.get_node("InteractOverlay") as InteractOverlay
	var interactables: WorldInteractables = main.get_node("Field/Interactables") as WorldInteractables

	# Map overlay toggles cleanly via action and respects live rebind text.
	assert_false(map_overlay.is_open())
	var rebound: Dictionary = BindingsStore.rebind(InputActions.default_bindings(), InputActions.MAP, "KeyN")["bindings"] as Dictionary
	map_overlay.update_bindings(rebound)
	assert_true(map_overlay.get_toggle_hint_text().contains("N"))
	var mouse_rebound: Dictionary = BindingsStore.rebind(InputActions.default_bindings(), InputActions.MAP, "Mouse3")["bindings"] as Dictionary
	map_overlay.update_bindings(mouse_rebound)
	assert_true(map_overlay.get_toggle_hint_text().contains("M4"))

	var controls_menu: ControlsMenu = main.get_node("ControlsMenu") as ControlsMenu
	assert_true(main.toggle_map())
	assert_true(map_overlay.is_open())
	assert_true(get_tree().paused)
	assert_true(controls_menu.pause_locked)
	assert_true(main.toggle_map())
	assert_false(map_overlay.is_open())
	assert_false(get_tree().paused)
	assert_false(controls_menu.pause_locked)

	# Walk near survivor -> discovers POI, F rescues and persists to _TEST_PROGRESS_PATH.
	var surv: Dictionary = interactables.get_survivor()
	var s_pos: Vector2 = surv["center"] as Vector2
	player.global_position = Vector3(s_pos.x, YugureLayout.height_at(s_pos.x, s_pos.y) + 0.05, s_pos.y + 1.5)
	main._physics_process(0.016)
	assert_true(interactables.is_survivor_discovered())

	assert_true(main.try_interact())
	assert_true(interactables.is_survivor_rescued())
	assert_true(interact_overlay.is_open())
	interact_overlay.close_overlay()
	assert_false(interact_overlay.is_open())

	# Walk near teacher note -> F reads note, opens lore reader, and persists.
	var note: Dictionary = interactables.get_teacher_note()
	var n_pos: Vector2 = note["center"] as Vector2
	player.global_position = Vector3(n_pos.x, YugureLayout.height_at(n_pos.x, n_pos.y) + 0.05, n_pos.y + 1.5)
	main._physics_process(0.016)
	assert_true(main.try_interact())
	assert_true(interactables.is_note_collected())
	assert_true(interact_overlay.is_open())
	assert_false(interact_overlay.get_lore_body_text().is_empty())
	interact_overlay.close_overlay()

	# Reload ProgressStore from disk -> confirms survivor and note survived persistence.
	var verify_store := ProgressStore.new(_TEST_PROGRESS_PATH)
	verify_store.load_from_disk()
	assert_true(verify_store.has_survivor(surv["id"] as StringName))
	assert_true(verify_store.has_note(note["id"] as StringName))
