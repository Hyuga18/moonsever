class_name HubOverlay
extends CanvasLayer

signal action_requested(kind: StringName, arg: Variant)
signal closed()

const ACTION_BUY_UPGRADE: StringName = &"buy_upgrade"
const ACTION_UNLOCK_STYLE: StringName = &"unlock_style"
const ACTION_UNLOCK_CHARM: StringName = &"unlock_charm"
const ACTION_BUY_MEAL: StringName = &"buy_meal"
const ACTION_SET_BLOOD_MOON: StringName = &"set_blood_moon"

const _BG_DIM := Color(0.025, 0.038, 0.075, 0.80)
const _PANEL_BG := Color(0.055, 0.078, 0.145, 0.96)
const _PANEL_BORDER := Color(0.20, 0.27, 0.42, 1.0)
const _BTN_BG := Color(0.09, 0.13, 0.22, 1.0)
const _BTN_HOVER := Color(0.14, 0.20, 0.33, 1.0)
const _BTN_PRESS := Color(0.07, 0.10, 0.18, 1.0)
const _FOCUS_AMBER := Color(0.90, 0.61, 0.31, 1.0)
const _AMBER := Color(0.95, 0.68, 0.30, 1.0)
const _EMERALD := Color(0.46, 0.88, 0.66, 1.0)
const _TEXT_PRIMARY := Color(0.95, 0.91, 0.84, 1.0)
const _TEXT_MUTED := Color(0.68, 0.75, 0.88, 1.0)

var _station_id: StringName = &""
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _tween: Tween = null

var _panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _body_label: Label
var _rows_box: VBoxContainer
var _status_label: Label
var _close_btn: Button


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func _exit_tree() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = null


func is_open() -> bool:
	return visible


func get_station_id() -> StringName:
	return _station_id


func set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


func open_station(station_id: StringName, progress: ProgressStore) -> void:
	_station_id = station_id
	_populate(station_id, progress)
	var was_open: bool = visible
	if not was_open:
		_previous_mouse_mode = Input.mouse_mode
		visible = true
	get_tree().paused = true
	BindingsStore.release_all_actions()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not was_open and _panel != null:
		if _tween != null and _tween.is_running():
			_tween.kill()
		_panel.modulate.a = 0.0
		_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.tween_property(_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_focus_best_row(0)


func refresh(progress: ProgressStore) -> void:
	if not visible or _station_id == &"":
		return
	var prev_idx: int = _focused_row_index()
	_populate(_station_id, progress)
	_focus_best_row(prev_idx)


func _focused_row_index() -> int:
	if _rows_box == null or not is_inside_tree():
		return 0
	var owner_ctrl: Control = get_viewport().gui_get_focus_owner()
	if owner_ctrl != null and owner_ctrl.get_parent() == _rows_box:
		return owner_ctrl.get_index()
	return 0


func _focus_best_row(preferred_idx: int = 0) -> void:
	if _rows_box != null:
		if preferred_idx >= 0 and preferred_idx < _rows_box.get_child_count():
			var pref: Node = _rows_box.get_child(preferred_idx)
			if pref is Button and not (pref as Button).disabled:
				(pref as Button).grab_focus()
				return
		for child: Node in _rows_box.get_children():
			if child is Button and not (child as Button).disabled:
				(child as Button).grab_focus()
				return
	if _close_btn != null:
		_close_btn.grab_focus()


func close_overlay() -> void:
	if not visible:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	_station_id = &""
	visible = false
	BindingsStore.release_all_actions()
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index != MOUSE_BUTTON_LEFT and event.is_action_pressed(InputActions.INTERACT):
			get_viewport().set_input_as_handled()
			close_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.INTERACT):
		get_viewport().set_input_as_handled()
		close_overlay()
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and (k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			close_overlay()


func _populate(station_id: StringName, progress: ProgressStore) -> void:
	for child: Node in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()

	_subtitle_label.text = "Embers available: %d" % progress.embers
	_subtitle_label.add_theme_color_override("font_color", _AMBER)
	_status_label.text = ""

	match station_id:
		&"altar":
			_title_label.text = "Hinomori Shrine Hearth"
			_body_label.text = "Spend Embers carried back from Yūgure to strengthen Tōya permanently, equip Charms, or attune the Blood Moon."
			_add_upgrade_button(&"hp", progress)
			_add_upgrade_button(&"spirit", progress)
			for ch: Dictionary in ProgressStore.CHARM_CATALOG:
				var cid: StringName = ch["id"] as StringName
				var owned: bool = progress.has_charm(cid)
				var txt: String = "%s — %s" % [String(ch["title"]), "Owned" if owned else ("%d Embers" % ProgressStore.CHARM_UNLOCK_COST)]
				var btn: Button = _make_action_button("%s\n%s" % [txt, String(ch["summary"])], not owned and progress.embers >= ProgressStore.CHARM_UNLOCK_COST)
				btn.pressed.connect(func() -> void: action_requested.emit(ACTION_UNLOCK_CHARM, cid))
				_rows_box.add_child(btn)
			# Blood Moon tier selector
			if progress.blood_moon_max_unlocked > 0:
				var bm: Dictionary = BloodMoonRules.modifiers(progress.blood_moon_selected)
				var next_bm: int = (progress.blood_moon_selected + 1) % (progress.blood_moon_max_unlocked + 1)
				var bm_btn: Button = _make_action_button(
					"Blood Moon: %s (click to cycle 0..%d)\n%s" % [String(bm["title"]), progress.blood_moon_max_unlocked, String(bm["summary"])],
					true,
				)
				bm_btn.pressed.connect(func() -> void: action_requested.emit(ACTION_SET_BLOOD_MOON, next_bm))
				_rows_box.add_child(bm_btn)
			else:
				var locked_lbl := Label.new()
				locked_lbl.text = "Blood Moon tiers unlock after clearing the Hundred-Mask Matron."
				locked_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				locked_lbl.add_theme_font_size_override("font_size", 12)
				locked_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
				_rows_box.add_child(locked_lbl)
		&"blacksmith":
			_title_label.text = "Goro the Blacksmith"
			_body_label.text = "\"Bring Embers back from Yūgure and I will temper Tsukikage to bite deeper into the Blights.\""
			_add_upgrade_button(&"blade", progress)
		&"herbalist":
			_title_label.text = "Sana the Herbalist"
			_body_label.text = "\"Clean cedar oil keeps your lantern bright when the village fog thickens.\""
			_add_upgrade_button(&"oil", progress)
		&"old_lightkeeper":
			_title_label.text = "Elder Haru — Realm Training"
			_body_label.text = "\"Charge your Realm faster and meet the Matron's Empty House head on.\""
			_add_upgrade_button(&"realm", progress)
		&"cook":
			_title_label.text = "Mina the Cook"
			_body_label.text = "\"Take a warm hearth meal before you cross the Torii gate.\""
			var meal_txt: String = "Hearth Meal Active (+%d HP for next night)" % int(ProgressStore.COOK_MEAL_HP_BONUS) if progress.cook_meal_active else "Order Hearth Meal — %d Embers (+%d HP for next night)" % [ProgressStore.COOK_MEAL_COST, int(ProgressStore.COOK_MEAL_HP_BONUS)]
			var meal_btn: Button = _make_action_button(meal_txt, not progress.cook_meal_active and progress.embers >= ProgressStore.COOK_MEAL_COST)
			meal_btn.pressed.connect(func() -> void: action_requested.emit(ACTION_BUY_MEAL, true))
			_rows_box.add_child(meal_btn)
		&"monk":
			_title_label.text = "Ren the Shrine Monk"
			_body_label.text = "\"Learn the older elemental Styles so they can answer you during runs.\""
			for st: Dictionary in ProgressStore.UNLOCKABLE_STYLES:
				var sid: StringName = st["id"] as StringName
				var learned: bool = progress.has_style(sid)
				var teachable: bool = ProgressStore.is_style_teachable(sid)
				var status_txt: String = "Learned" if learned else (("%d Embers" % ProgressStore.STYLE_UNLOCK_COST) if teachable else "Not yet taught")
				var s_txt: String = "%s — %s" % [String(st["title"]), status_txt]
				var btn: Button = _make_action_button("%s\n%s" % [s_txt, String(st["summary"])], teachable and not learned and progress.embers >= ProgressStore.STYLE_UNLOCK_COST)
				btn.pressed.connect(func() -> void: action_requested.emit(ACTION_UNLOCK_STYLE, sid))
				_rows_box.add_child(btn)
		&"scholar":
			_title_label.text = "Kenji the Scholar"
			_body_label.text = "Recovered Teacher's Notes (%d / %d):" % [progress.collected_notes.size(), ProgressStore.TEACHER_NOTES.size()]
			if progress.collected_notes.is_empty():
				var empty_lbl := Label.new()
				empty_lbl.text = "No teacher notes recovered yet. Search Yūgure Village to find pages left behind."
				empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				empty_lbl.add_theme_font_size_override("font_size", 13)
				empty_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
				_rows_box.add_child(empty_lbl)
			else:
				for entry: Dictionary in ProgressStore.TEACHER_NOTES:
					if progress.has_note(entry["id"] as StringName):
						var nl := Label.new()
						nl.text = "%s\n%s" % [String(entry["title"]), String(entry["body"])]
						nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						nl.add_theme_font_size_override("font_size", 13)
						nl.add_theme_color_override("font_color", _TEXT_PRIMARY)
						_rows_box.add_child(nl)


func _add_upgrade_button(key: StringName, progress: ProgressStore) -> void:
	var meta: Dictionary = ProgressStore.UPGRADE_CATALOG[key] as Dictionary
	var rank: int = progress.upgrade_rank(key)
	var cost: int = progress.upgrade_cost(key)
	var maxed: bool = rank >= ProgressStore.MAX_UPGRADE_RANK
	var head: String = "%s (Rank %d / %d) — %s" % [
		String(meta["title"]),
		rank,
		ProgressStore.MAX_UPGRADE_RANK,
		"MAX" if maxed else ("%d Embers" % cost),
	]
	var btn: Button = _make_action_button("%s\n%s" % [head, String(meta["summary"])], progress.can_buy_upgrade(key))
	btn.pressed.connect(func() -> void: action_requested.emit(ACTION_BUY_UPGRADE, key))
	_rows_box.add_child(btn)


func _make_action_button(label_text: String, enabled: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.disabled = not enabled
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 56)
	btn.add_theme_font_size_override("font_size", 13)
	_style_button(btn, _FOCUS_AMBER if enabled else _PANEL_BORDER)
	return btn


func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 8) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(radius)
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 10
	b.content_margin_bottom = 10
	return b


func _style_button(btn: Button, border_col: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(_BTN_BG, border_col, 1, 8))
	btn.add_theme_stylebox_override("hover", _make_box(_BTN_HOVER, _FOCUS_AMBER, 2, 8))
	btn.add_theme_stylebox_override("pressed", _make_box(_BTN_PRESS, _FOCUS_AMBER, 2, 8))
	btn.add_theme_stylebox_override("focus", _make_box(_BTN_HOVER, _FOCUS_AMBER, 2, 8))
	btn.add_theme_stylebox_override("disabled", _make_box(Color(0.06, 0.08, 0.13, 0.75), Color(0.15, 0.19, 0.28, 0.7), 1, 8))
	btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", _TEXT_MUTED)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = _BG_DIM
	root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(560, 0)
	var ps: StyleBoxFlat = _make_box(_PANEL_BG, _PANEL_BORDER, 1, 14)
	ps.content_margin_left = 28
	ps.content_margin_right = 28
	ps.content_margin_top = 24
	ps.content_margin_bottom = 22
	_panel.add_theme_stylebox_override("panel", ps)
	center.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	col.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", _AMBER)
	col.add_child(_subtitle_label)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(0.20, 0.27, 0.42, 0.72)
	col.add_child(div)

	_body_label = Label.new()
	_body_label.custom_minimum_size = Vector2(500, 0)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override("font_size", 14)
	_body_label.add_theme_color_override("font_color", _TEXT_MUTED)
	col.add_child(_body_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(510, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	col.add_child(scroll)

	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows_box)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", _EMERALD)
	col.add_child(_status_label)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(foot)

	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.custom_minimum_size = Vector2(130, 40)
	_close_btn.add_theme_font_size_override("font_size", 14)
	_style_button(_close_btn, _FOCUS_AMBER)
	_close_btn.pressed.connect(close_overlay)
	foot.add_child(_close_btn)
