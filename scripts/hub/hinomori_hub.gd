class_name HinomoriHub
extends Node3D

const YUGURE_SCENE_PATH: String = "res://scenes/main.tscn"
const _COURTYARD_HALF: float = 22.0

const _STALL_SPECS: Array[Dictionary] = [
	{"id": &"blacksmith", "pos": Vector2(-11.0, -5.0), "label": "Goro the Blacksmith", "color": Color(0.75, 0.34, 0.16, 1.0)},
	{"id": &"monk", "pos": Vector2(11.0, -5.0), "label": "Ren the Shrine Monk", "color": Color(0.45, 0.68, 0.92, 1.0)},
	{"id": &"herbalist", "pos": Vector2(-11.0, 5.0), "label": "Sana the Herbalist", "color": Color(0.36, 0.72, 0.54, 1.0)},
	{"id": &"scholar", "pos": Vector2(11.0, 5.0), "label": "Kenji the Scholar", "color": Color(0.84, 0.76, 0.52, 1.0)},
	{"id": &"cook", "pos": Vector2(-7.0, 12.0), "label": "Mina the Cook", "color": Color(0.92, 0.56, 0.24, 1.0)},
	{"id": &"old_lightkeeper", "pos": Vector2(7.0, 12.0), "label": "Elder Haru", "color": Color(0.68, 0.58, 0.92, 1.0)},
]

const _ALTAR_POS := Vector2(0.0, -4.0)
const _GATE_POS := Vector2(0.0, -17.0)
const _SPAWN_POS := Vector3(0.0, 0.05, 8.0)

@onready var _player: PlayerController = $Player
@onready var _controls_menu: ControlsMenu = $ControlsMenu
@onready var _hub_overlay: HubOverlay = $HubOverlay

var progress_path: String = ProgressStore.CONFIG_PATH
var progress: ProgressStore = ProgressStore.new()
var _settings_path: String = CombatFeel.SETTINGS_PATH

var _town_root: Node3D
var _stalls: Dictionary = {}
var _lit_lanterns: int = 0
var _open_stalls: int = 0
var _nearest_station: Dictionary = {}
var _interact_key_short: String = "F"

var _hub_hud: CanvasLayer
var _top_summary: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _last_prompt_text: String = ""


func _ready() -> void:
	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)
	var resonance_mult: float = CombatFeel.load_resonance_mult(_settings_path)
	_interact_key_short = BindingsStore.short_key(BindingsStore.action_label(bindings, InputActions.INTERACT))

	progress = ProgressStore.new(progress_path)
	progress.load_from_disk()

	_build_courtyard()
	_build_hub_hud()

	if _player != null:
		_player.reset_state(_SPAWN_POS)
		var forms: FormRunner = _player.get_node_or_null("FormRunner") as FormRunner
		if forms != null:
			forms.set_physics_process(false)
		var lantern: LanternController = _player.get_node_or_null("Lantern") as LanternController
		if lantern != null:
			lantern.set_physics_process(false)

	if _controls_menu != null:
		_controls_menu.show_sandbox_button = false
		_controls_menu.show_return_to_hub = false
		_controls_menu.setup(bindings)
		_controls_menu.set_resonance_mult(resonance_mult)
		_controls_menu.resonance_window_changed.connect(_on_resonance_window_changed)
		_controls_menu.bindings_changed.connect(_on_bindings_changed)

	if _hub_overlay != null:
		_hub_overlay.action_requested.connect(_on_overlay_action)
		_hub_overlay.closed.connect(_on_overlay_closed)

	rebuild_town_state()
	get_tree().paused = false
	BindingsStore.release_all_actions()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	_stalls.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		BindingsStore.release_all_actions()


func _on_resonance_window_changed(mult: float) -> void:
	var snapped: float = CombatFeel.clamp_resonance_mult(mult)
	if not _settings_path.is_empty():
		var save_err: Error = CombatFeel.save_resonance_mult(snapped, _settings_path)
		if save_err != OK:
			push_warning("HinomoriHub: failed to save settings to %s (err=%d)" % [_settings_path, save_err])


func lit_lantern_count() -> int:
	return _lit_lanterns


func open_stall_count() -> int:
	return _open_stalls


func get_station_position(id: StringName) -> Vector2:
	if id == &"altar":
		return _ALTAR_POS
	if id == &"gate":
		return _GATE_POS
	for spec: Dictionary in _STALL_SPECS:
		if (spec["id"] as StringName) == id:
			return spec["pos"] as Vector2
	return Vector2.ZERO


func get_interact_prompt_text() -> String:
	return _prompt_label.text if (_prompt_label != null and _prompt_panel != null and _prompt_panel.visible) else ""


func rebuild_town_state() -> void:
	_lit_lanterns = 0
	_open_stalls = 0
	for spec: Dictionary in _STALL_SPECS:
		var sid: StringName = spec["id"] as StringName
		var rescued: bool = progress.has_survivor(sid)
		if rescued:
			_lit_lanterns += 1
			_open_stalls += 1
		var refs: Dictionary = _stalls.get(sid, {}) as Dictionary
		if not refs.is_empty():
			var npc: Node3D = refs["npc"] as Node3D
			var light: OmniLight3D = refs["light"] as OmniLight3D
			var canopy: Node3D = refs["canopy"] as Node3D
			if is_instance_valid(npc):
				npc.visible = rescued
			if is_instance_valid(canopy):
				canopy.visible = rescued
			if is_instance_valid(light):
				light.visible = rescued
	_refresh_top_bar()


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	var p_xz := Vector2(_player.global_position.x, _player.global_position.z)
	_nearest_station = _find_nearest_station(p_xz)
	var next_prompt: String = ""
	if not _nearest_station.is_empty():
		next_prompt = "[%s] %s" % [_interact_key_short, String(_nearest_station["prompt"])]
	if next_prompt != _last_prompt_text:
		_last_prompt_text = next_prompt
		if _prompt_panel != null and _prompt_label != null:
			_prompt_panel.visible = not next_prompt.is_empty()
			if _prompt_panel.visible:
				_prompt_label.text = next_prompt


func _unhandled_input(event: InputEvent) -> void:
	if (_controls_menu != null and _controls_menu.is_open()) or (_hub_overlay != null and _hub_overlay.is_open()):
		return
	if event.is_action_pressed(InputActions.INTERACT):
		var viewport: Viewport = get_viewport()
		if try_interact() and viewport != null and is_instance_valid(viewport):
			viewport.set_input_as_handled()


func try_interact() -> bool:
	if _player == null:
		return false
	if (_controls_menu != null and _controls_menu.is_open()) or (_hub_overlay != null and _hub_overlay.is_open()):
		return false
	var p_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var station: Dictionary = _find_nearest_station(p_xz)
	if station.is_empty():
		return false
	var sid: StringName = station["id"] as StringName
	if sid == &"gate":
		return depart_to_yugure(false)
	if _hub_overlay != null:
		if _controls_menu != null:
			_controls_menu.pause_locked = true
		_hub_overlay.open_station(sid, progress)
		return true
	return false


func purchase_upgrade(key: StringName) -> bool:
	if not progress.buy_upgrade(key):
		return false
	_save_and_refresh("Upgraded %s to Rank %d." % [String((ProgressStore.UPGRADE_CATALOG[key] as Dictionary)["title"]), progress.upgrade_rank(key)])
	return true


func purchase_cook_meal() -> bool:
	if not progress.buy_cook_meal():
		return false
	_save_and_refresh("Hearth Meal prepared (+%d HP for your next night)." % int(ProgressStore.COOK_MEAL_HP_BONUS))
	return true


func select_blood_moon(level: int) -> bool:
	if not progress.set_blood_moon_selected(level):
		return false
	_save_and_refresh("Night attuned to %s." % BloodMoonRules.level_label(level))
	return true


func _save_progress() -> void:
	if progress.path.is_empty():
		return
	var err: Error = progress.save_to_disk()
	if err != OK:
		push_warning("HinomoriHub: failed to save progress to %s (err=%d)" % [progress.path, err])


func depart_to_yugure(dry_run: bool = false) -> bool:
	_save_progress()
	if dry_run:
		return true
	get_tree().paused = false
	BindingsStore.release_all_actions()
	return get_tree().change_scene_to_file(YUGURE_SCENE_PATH) == OK


func _on_overlay_action(kind: StringName, arg: Variant) -> void:
	match kind:
		HubOverlay.ACTION_BUY_UPGRADE:
			purchase_upgrade(arg as StringName)
		HubOverlay.ACTION_UNLOCK_STYLE:
			if progress.unlock_style(arg as StringName):
				_save_and_refresh("Learned %s Style for future runs." % String(arg).capitalize())
		HubOverlay.ACTION_UNLOCK_CHARM:
			if progress.unlock_charm(arg as StringName):
				_save_and_refresh("Charm attuned.")
		HubOverlay.ACTION_BUY_MEAL:
			purchase_cook_meal()
		HubOverlay.ACTION_SET_BLOOD_MOON:
			select_blood_moon(int(arg))


func _save_and_refresh(status_msg: String) -> void:
	_save_progress()
	_refresh_top_bar()
	if _hub_overlay != null:
		_hub_overlay.refresh(progress)
		_hub_overlay.set_status(status_msg)


func _on_overlay_closed() -> void:
	if _controls_menu != null:
		_controls_menu.pause_locked = false


func _on_bindings_changed(bindings: Dictionary) -> void:
	_interact_key_short = BindingsStore.short_key(BindingsStore.action_label(bindings, InputActions.INTERACT))
	_last_prompt_text = ""


func _find_nearest_station(player_xz: Vector2) -> Dictionary:
	var best_d_sq: float = Tuning.INTERACT_RADIUS * Tuning.INTERACT_RADIUS
	var best: Dictionary = {}

	var d_altar: float = player_xz.distance_squared_to(_ALTAR_POS)
	if d_altar <= best_d_sq:
		best_d_sq = d_altar
		best = {"id": &"altar", "prompt": "Tend Hinomori Shrine Hearth (Upgrades & Blood Moon)"}

	var d_gate: float = player_xz.distance_squared_to(_GATE_POS)
	if d_gate <= best_d_sq:
		best_d_sq = d_gate
		best = {"id": &"gate", "prompt": "Depart to Yūgure Village (%s)" % BloodMoonRules.level_label(progress.blood_moon_selected)}

	for spec: Dictionary in _STALL_SPECS:
		var sid: StringName = spec["id"] as StringName
		if not progress.has_survivor(sid):
			continue
		var d: float = player_xz.distance_squared_to(spec["pos"] as Vector2)
		if d <= best_d_sq:
			best_d_sq = d
			best = {"id": sid, "prompt": "Speak with %s" % String(spec["label"])}
	return best


func _refresh_top_bar() -> void:
	if _top_summary == null:
		return
	var meal_txt: String = " · Hearth Meal READY" if progress.cook_meal_active else ""
	_top_summary.text = "Hinomori Shrine  |  Embers: %d  |  Survivors: %d / %d  |  Notes: %d / %d  |  %s%s" % [
		progress.embers,
		progress.rescued_survivors.size(),
		ProgressStore.SURVIVORS.size(),
		progress.collected_notes.size(),
		ProgressStore.TEACHER_NOTES.size(),
		BloodMoonRules.level_label(progress.blood_moon_selected),
		meal_txt,
	]


func _build_courtyard() -> void:
	_town_root = Node3D.new()
	_town_root.name = "Courtyard"
	add_child(_town_root)

	# Ground plane + StaticBody3D collider
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Tuning.LAYER_WORLD
	var f_col := CollisionShape3D.new()
	var f_box := BoxShape3D.new()
	f_box.size = Vector3(_COURTYARD_HALF * 2.0, 0.5, _COURTYARD_HALF * 2.0)
	f_col.shape = f_box
	f_col.position = Vector3(0.0, -0.25, 0.0)
	floor_body.add_child(f_col)
	var f_mesh := MeshInstance3D.new()
	var f_plane := PlaneMesh.new()
	f_plane.size = Vector2(_COURTYARD_HALF * 2.0, _COURTYARD_HALF * 2.0)
	f_mesh.mesh = f_plane
	f_mesh.material_override = CelMaterials.make_cel_or_standard(Color(0.14, 0.16, 0.22, 1.0), Color.BLACK, 0.0, 0.0, false, 0.92)
	floor_body.add_child(f_mesh)
	_town_root.add_child(floor_body)

	# Perimeter low shrine walls
	var wall_mat: Material = CelMaterials.make_cel_or_standard(Color(0.20, 0.22, 0.28, 1.0), Color.BLACK, 0.0, 0.015, true, 0.9)
	var wall_defs: Array[Array] = [
		[Vector3(0.0, 1.5, -_COURTYARD_HALF), Vector3(_COURTYARD_HALF * 2.0, 3.0, 1.0)],
		[Vector3(0.0, 1.5, _COURTYARD_HALF), Vector3(_COURTYARD_HALF * 2.0, 3.0, 1.0)],
		[Vector3(-_COURTYARD_HALF, 1.5, 0.0), Vector3(1.0, 3.0, _COURTYARD_HALF * 2.0)],
		[Vector3(_COURTYARD_HALF, 1.5, 0.0), Vector3(1.0, 3.0, _COURTYARD_HALF * 2.0)],
	]
	for wd: Array in wall_defs:
		var wb := StaticBody3D.new()
		wb.collision_layer = Tuning.LAYER_WORLD
		wb.position = wd[0] as Vector3
		var wc := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		ws.size = wd[1] as Vector3
		wc.shape = ws
		wb.add_child(wc)
		var wm := MeshInstance3D.new()
		var wbm := BoxMesh.new()
		wbm.size = wd[1] as Vector3
		wm.mesh = wbm
		wm.material_override = wall_mat
		wb.add_child(wm)
		_town_root.add_child(wb)

	# Central Hinomori Shrine Altar (always lit)
	var altar := Node3D.new()
	altar.name = "ShrineAltar"
	altar.position = Vector3(_ALTAR_POS.x, 0.0, _ALTAR_POS.y)
	_town_root.add_child(altar)
	var a_base := MeshInstance3D.new()
	var ab := BoxMesh.new()
	ab.size = Vector3(2.8, 0.7, 2.8)
	a_base.mesh = ab
	a_base.position = Vector3(0.0, 0.35, 0.0)
	a_base.material_override = wall_mat
	altar.add_child(a_base)
	_add_box_collider(altar, Vector3(0.0, 0.35, 0.0), Vector3(2.0, 0.7, 2.0))
	var flame := MeshInstance3D.new()
	var fs := SphereMesh.new()
	fs.radius = 0.42
	fs.height = 0.84
	flame.mesh = fs
	flame.position = Vector3(0.0, 1.25, 0.0)
	flame.material_override = CelMaterials.make_cel_or_standard(Color(1.0, 0.76, 0.30, 1.0), Color(1.0, 0.62, 0.18, 1.0), 2.8, 0.0, false, 0.5)
	altar.add_child(flame)
	var altar_light := OmniLight3D.new()
	altar_light.position = Vector3(0.0, 2.2, 0.0)
	altar_light.light_color = Color(1.0, 0.74, 0.34, 1.0)
	altar_light.light_energy = 2.8
	altar_light.omni_range = 14.0
	altar.add_child(altar_light)
	_add_world_label(altar, "Hinomori Shrine Hearth", Vector3(0.0, 2.6, 0.0))

	# North Departure Torii Gate
	var gate := Node3D.new()
	gate.name = "DepartureGate"
	gate.position = Vector3(_GATE_POS.x, 0.0, _GATE_POS.y)
	_town_root.add_child(gate)
	var torii: Node3D = CelMaterials.load_model(CelMaterials.MODEL_TORII)
	if torii != null:
		torii.scale = Vector3.ONE * 1.15
		gate.add_child(torii)
		CelMaterials.apply_to_tree(torii, 0.014, true, false)
	else:
		var gm := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(4.2, 4.4, 0.5)
		gm.mesh = gb
		gm.position = Vector3(0.0, 2.2, 0.0)
		gm.material_override = CelMaterials.make_cel_or_standard(Color(0.58, 0.16, 0.14, 1.0), Color.BLACK, 0.0, 0.015, true, 0.85)
		gate.add_child(gm)
	var gate_light := OmniLight3D.new()
	gate_light.position = Vector3(0.0, 3.0, 1.2)
	gate_light.light_color = Color(0.95, 0.42, 0.24, 1.0)
	gate_light.light_energy = 2.0
	gate_light.omni_range = 10.0
	gate.add_child(gate_light)
	_add_box_collider(gate, Vector3(-2.0, 2.2, 0.0), Vector3(0.55, 4.4, 0.55))
	_add_box_collider(gate, Vector3(2.0, 2.2, 0.0), Vector3(0.55, 4.4, 0.55))
	_add_world_label(gate, "Depart to Yūgure Village", Vector3(0.0, 4.6, 0.0))

	# 6 Survivor stalls + stone lanterns (dark until rescued)
	for spec: Dictionary in _STALL_SPECS:
		var sid: StringName = spec["id"] as StringName
		var sp: Vector2 = spec["pos"] as Vector2
		var stall := Node3D.new()
		stall.name = "Stall_%s" % String(sid)
		stall.position = Vector3(sp.x, 0.0, sp.y)
		_town_root.add_child(stall)

		var stand := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(2.6, 0.9, 1.4)
		stand.mesh = sb
		stand.position = Vector3(0.0, 0.45, 0.0)
		stand.material_override = CelMaterials.make_cel_or_standard(Color(0.24, 0.18, 0.14, 1.0), Color.BLACK, 0.0, 0.015, true, 0.9)
		stall.add_child(stand)
		_add_box_collider(stall, Vector3(0.0, 0.45, 0.0), Vector3(2.4, 0.9, 1.2))

		var canopy := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(3.0, 0.24, 1.9)
		canopy.mesh = cb
		canopy.position = Vector3(0.0, 2.4, 0.0)
		canopy.material_override = CelMaterials.make_cel_or_standard(spec["color"] as Color, Color.BLACK, 0.0, 0.015, true, 0.85)
		canopy.visible = false
		stall.add_child(canopy)

		var npc := MeshInstance3D.new()
		var nc := CapsuleMesh.new()
		nc.radius = 0.34
		nc.height = 1.45
		npc.mesh = nc
		npc.position = Vector3(0.0, 0.72, -0.95)
		npc.material_override = CelMaterials.make_cel_or_standard(spec["color"] as Color, Color.BLACK, 0.0, 0.015, true, 0.85)
		npc.visible = false
		stall.add_child(npc)
		_add_world_label(npc, String(spec["label"]), Vector3(0.0, 1.65, 0.0))

		var lantern_post: Node3D = CelMaterials.load_model(CelMaterials.MODEL_STONE_LANTERN)
		if lantern_post != null:
			lantern_post.position = Vector3(1.65, 0.0, 0.4)
			stall.add_child(lantern_post)
			CelMaterials.apply_to_tree(lantern_post, 0.012, true, false)

		var l_light := OmniLight3D.new()
		l_light.position = Vector3(1.65, 1.4, 0.4)
		l_light.light_color = Color(1.0, 0.76, 0.36, 1.0)
		l_light.light_energy = 2.4
		l_light.omni_range = 8.5
		l_light.visible = false
		stall.add_child(l_light)

		_stalls[sid] = {"root": stall, "canopy": canopy, "npc": npc, "light": l_light}


func _add_box_collider(parent: Node3D, pos: Vector3, box_size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Tuning.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


func _add_world_label(parent: Node3D, txt: String, offset: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.position = offset
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26
	lbl.outline_size = 6
	parent.add_child(lbl)


func _build_hub_hud() -> void:
	_hub_hud = CanvasLayer.new()
	_hub_hud.layer = 5
	add_child(_hub_hud)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hub_hud.add_child(root)

	var top_panel := PanelContainer.new()
	top_panel.anchor_left = 0.5
	top_panel.anchor_right = 0.5
	top_panel.anchor_top = 0.0
	top_panel.offset_left = -380.0
	top_panel.offset_right = 380.0
	top_panel.offset_top = 18.0
	top_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tp_style := StyleBoxFlat.new()
	tp_style.bg_color = Color(0.055, 0.078, 0.145, 0.88)
	tp_style.border_color = Color(0.20, 0.27, 0.42, 0.95)
	tp_style.set_border_width_all(1)
	tp_style.set_corner_radius_all(10)
	tp_style.content_margin_left = 18
	tp_style.content_margin_right = 18
	tp_style.content_margin_top = 10
	tp_style.content_margin_bottom = 10
	top_panel.add_theme_stylebox_override("panel", tp_style)
	root.add_child(top_panel)

	_top_summary = Label.new()
	_top_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top_summary.add_theme_font_size_override("font_size", 14)
	_top_summary.add_theme_color_override("font_color", Color(0.95, 0.91, 0.84, 1.0))
	top_panel.add_child(_top_summary)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 0.80
	_prompt_panel.offset_left = -260.0
	_prompt_panel.offset_right = 260.0
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pp_style := StyleBoxFlat.new()
	pp_style.bg_color = Color(0.055, 0.078, 0.145, 0.92)
	pp_style.border_color = Color(0.90, 0.61, 0.31, 1.0)
	pp_style.set_border_width_all(1)
	pp_style.set_corner_radius_all(10)
	pp_style.content_margin_left = 18
	pp_style.content_margin_right = 18
	pp_style.content_margin_top = 8
	pp_style.content_margin_bottom = 8
	_prompt_panel.add_theme_stylebox_override("panel", pp_style)
	root.add_child(_prompt_panel)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", Color(0.95, 0.91, 0.84, 1.0))
	_prompt_panel.add_child(_prompt_label)
