class_name InteractOverlay
extends CanvasLayer

signal blessing_chosen(blessing_id: StringName)
signal style_offer_chosen(slot: int, style_id: StringName)
signal closed()

const _MODE_NONE: int = 0
const _MODE_SHRINE: int = 1
const _MODE_SURVIVOR: int = 2
const _MODE_NOTE: int = 3
const _MODE_STYLE_OFFER: int = 4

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
const _DIVIDER_COL := Color(0.20, 0.27, 0.42, 0.72)

var _mode: int = _MODE_NONE
var _choices: Array[Dictionary] = []
var _offered_style: StringName = &""
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _tween: Tween = null

var _panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _shrine_box: VBoxContainer
var _choice_buttons: Array[Button] = []
var _lore_box: VBoxContainer
var _lore_body_label: Label
var _lore_meta_label: Label
var _close_btn: Button
var _hint_label: Label


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func _exit_tree() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = null
	_choices.clear()
	_choice_buttons.clear()


func is_open() -> bool:
	return visible


func get_choice_count() -> int:
	return _choices.size()


func get_lore_body_text() -> String:
	return _lore_body_label.text if _lore_body_label != null else ""


func open_shrine_choices(shrine_name: String, choices: Array[Dictionary], status_line: String = "") -> void:
	_mode = _MODE_SHRINE
	_choices.clear()
	for entry: Dictionary in choices:
		_choices.append(entry.duplicate())

	_title_label.text = "%s Kindled" % shrine_name
	_title_label.add_theme_color_override("font_color", _AMBER)
	_subtitle_label.text = status_line if not status_line.is_empty() else "+%d HP · +%d Oil · Safe light circle lit · Blight moon slowed" % [
		int(roundf(Tuning.SHRINE_KINDLE_HEAL)),
		int(roundf(Tuning.SHRINE_OIL_REFILL)),
	]
	_subtitle_label.add_theme_color_override("font_color", _TEXT_MUTED)

	_shrine_box.visible = true
	_lore_box.visible = false
	for i: int in range(_choice_buttons.size()):
		var btn: Button = _choice_buttons[i]
		if i < _choices.size():
			var c: Dictionary = _choices[i]
			btn.visible = true
			btn.text = "[%d]  %s\n%s" % [i + 1, String(c["title"]), String(c["summary"])]
		else:
			btn.visible = false

	_hint_label.text = "Press 1, 2, or 3 (or click) to accept a shrine blessing"
	_open_modal()
	if not _choice_buttons.is_empty() and _choice_buttons[0].visible:
		_choice_buttons[0].grab_focus()


func open_style_offer(style_id: StringName, carried: Array[StringName]) -> void:
	_mode = _MODE_STYLE_OFFER
	_offered_style = style_id
	_choices.clear()
	var s0: StringName = carried[0] if carried.size() >= 1 else Arsenal.STYLE_EMBER
	var s1: StringName = carried[1] if carried.size() >= 2 else Arsenal.STYLE_MOON
	var offered_name: String = Arsenal.display_name(style_id)
	var s0_note: String = "Lose Mirror Guard — defend with Perfect Dodge." if s0 == Arsenal.STYLE_MOON else "Equip %s in Slot 1." % offered_name
	var s1_note: String = "Lose Mirror Guard — defend with Perfect Dodge." if s1 == Arsenal.STYLE_MOON else "Equip %s in Slot 2." % offered_name
	_choices = [
		{"slot": 0, "title": "Replace %s" % Arsenal.display_name(s0), "summary": s0_note},
		{"slot": 1, "title": "Replace %s" % Arsenal.display_name(s1), "summary": s1_note},
		{"slot": -1, "title": "Leave %s" % offered_name, "summary": "Keep %s + %s." % [Arsenal.display_name(s0), Arsenal.display_name(s1)]},
	]
	var sc: Color = Arsenal.style_color(style_id)
	_title_label.text = "%s Style Echo" % offered_name
	_title_label.add_theme_color_override("font_color", Color(sc.r, sc.g, sc.b, 1.0))
	_subtitle_label.text = "A learned Style answered the kindled shrine. Choose a slot or leave it."
	_subtitle_label.add_theme_color_override("font_color", _TEXT_MUTED)
	_shrine_box.visible = true
	_lore_box.visible = false
	for i: int in range(_choice_buttons.size()):
		var btn: Button = _choice_buttons[i]
		if i < _choices.size():
			var c: Dictionary = _choices[i]
			btn.visible = true
			btn.text = "[%d]  %s\n%s" % [i + 1, String(c["title"]), String(c["summary"])]
		else:
			btn.visible = false
	_hint_label.text = "Press 1, 2, or 3 (or Esc to leave)"
	_open_modal()
	if not _choice_buttons.is_empty() and _choice_buttons[0].visible:
		_choice_buttons[0].grab_focus()


func choose_style_slot(index: int) -> bool:
	if not visible or _mode != _MODE_STYLE_OFFER:
		return false
	if index < 0 or index >= _choices.size():
		return false
	var slot: int = int(_choices[index]["slot"])
	var style_id: StringName = _offered_style
	close_overlay()
	style_offer_chosen.emit(slot, style_id)
	return true


func is_style_offer_open() -> bool:
	return visible and _mode == _MODE_STYLE_OFFER


func choose_blessing(index: int) -> bool:
	if not visible or _mode != _MODE_SHRINE:
		return false
	if index < 0 or index >= _choices.size():
		return false
	var picked_id: StringName = _choices[index]["id"] as StringName
	close_overlay()
	blessing_chosen.emit(picked_id)
	return true


func _choose_option(index: int) -> bool:
	if _mode == _MODE_STYLE_OFFER:
		return choose_style_slot(index)
	return choose_blessing(index)


func open_survivor_rescue(survivor: Dictionary, total_rescued: int, total_survivors: int) -> void:
	_mode = _MODE_SURVIVOR
	_choices.clear()
	_title_label.text = String(survivor.get("name", "Survivor"))
	_title_label.add_theme_color_override("font_color", _EMERALD)
	_subtitle_label.text = "%s · Rescued to Hinomori (%d / %d)" % [
		String(survivor.get("role", "Villager")),
		total_rescued,
		total_survivors,
	]
	_subtitle_label.add_theme_color_override("font_color", _TEXT_MUTED)
	_lore_body_label.text = "\"%s\"" % String(survivor.get("dialogue", ""))
	_lore_meta_label.text = String(survivor.get("unlock", ""))
	_lore_meta_label.add_theme_color_override("font_color", _AMBER)
	_close_btn.text = "Continue"
	_hint_label.text = "Press Enter or Esc to return to Yūgure"

	_shrine_box.visible = false
	_lore_box.visible = true
	_open_modal()
	_close_btn.grab_focus()


func open_teacher_note(note: Dictionary, total_notes: int, max_notes: int) -> void:
	_mode = _MODE_NOTE
	_choices.clear()
	_title_label.text = String(note.get("title", "Teacher's Note"))
	_title_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_subtitle_label.text = "Teacher's Note · %d / %d recovered" % [total_notes, max_notes]
	_subtitle_label.add_theme_color_override("font_color", _AMBER)
	_lore_body_label.text = String(note.get("body", ""))
	_lore_meta_label.text = "Saved to Hinomori archive."
	_lore_meta_label.add_theme_color_override("font_color", _TEXT_MUTED)
	_close_btn.text = "Close Note"
	_hint_label.text = "Press Enter or Esc to return to Yūgure"

	_shrine_box.visible = false
	_lore_box.visible = true
	_open_modal()
	_close_btn.grab_focus()


func close_overlay() -> void:
	if not visible:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	_mode = _MODE_NONE
	_offered_style = &""
	_choices.clear()
	visible = false
	BindingsStore.release_all_actions()
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or _mode == _MODE_SHRINE or _mode == _MODE_STYLE_OFFER:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index != MOUSE_BUTTON_LEFT and event.is_action_pressed(InputActions.INTERACT):
			get_viewport().set_input_as_handled()
			close_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _mode == _MODE_SHRINE or _mode == _MODE_STYLE_OFFER:
		if event is InputEventKey:
			var k: InputEventKey = event as InputEventKey
			if k.pressed and not k.echo:
				if k.keycode == KEY_1 or k.physical_keycode == KEY_1 or k.keycode == KEY_KP_1:
					get_viewport().set_input_as_handled()
					_choose_option(0)
				elif k.keycode == KEY_2 or k.physical_keycode == KEY_2 or k.keycode == KEY_KP_2:
					get_viewport().set_input_as_handled()
					_choose_option(1)
				elif k.keycode == KEY_3 or k.physical_keycode == KEY_3 or k.keycode == KEY_KP_3:
					get_viewport().set_input_as_handled()
					_choose_option(2)
				elif k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE:
					get_viewport().set_input_as_handled()
					if _mode == _MODE_STYLE_OFFER:
						choose_style_slot(2)
		return

	if event.is_action_pressed(InputActions.INTERACT):
		get_viewport().set_input_as_handled()
		close_overlay()
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and (
			k.physical_keycode == KEY_ESCAPE
			or k.keycode == KEY_ESCAPE
			or k.keycode == KEY_ENTER
			or k.keycode == KEY_KP_ENTER
			or k.keycode == KEY_SPACE
		):
			get_viewport().set_input_as_handled()
			close_overlay()


func _open_modal() -> void:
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


func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 10) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(radius)
	return b


func _style_button(btn: Button, border_normal: Color, padding_h: int = 16, padding_v: int = 12) -> void:
	var norm: StyleBoxFlat = _make_box(_BTN_BG, border_normal, 1, 8)
	norm.content_margin_left = padding_h
	norm.content_margin_right = padding_h
	norm.content_margin_top = padding_v
	norm.content_margin_bottom = padding_v
	var hov: StyleBoxFlat = _make_box(_BTN_HOVER, _FOCUS_AMBER, 2, 8)
	hov.content_margin_left = padding_h
	hov.content_margin_right = padding_h
	hov.content_margin_top = padding_v
	hov.content_margin_bottom = padding_v
	var prs: StyleBoxFlat = _make_box(_BTN_PRESS, _FOCUS_AMBER, 2, 8)
	prs.content_margin_left = padding_h
	prs.content_margin_right = padding_h
	prs.content_margin_top = padding_v
	prs.content_margin_bottom = padding_v
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = _BG_DIM
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(560, 0)
	var p_style: StyleBoxFlat = _make_box(_PANEL_BG, _PANEL_BORDER, 1, 14)
	p_style.content_margin_left = 30
	p_style.content_margin_right = 30
	p_style.content_margin_top = 26
	p_style.content_margin_bottom = 24
	_panel.add_theme_stylebox_override("panel", p_style)
	center.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)

	_title_label = Label.new()
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	col.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", _TEXT_MUTED)
	col.add_child(_subtitle_label)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = _DIVIDER_COL
	col.add_child(divider)

	_shrine_box = VBoxContainer.new()
	_shrine_box.add_theme_constant_override("separation", 10)
	col.add_child(_shrine_box)

	for i: int in range(3):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(500, 64)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 14)
		_style_button(btn, _PANEL_BORDER, 16, 12)
		var choice_idx: int = i
		btn.pressed.connect(func() -> void: _choose_option(choice_idx))
		_shrine_box.add_child(btn)
		_choice_buttons.append(btn)

	_lore_box = VBoxContainer.new()
	_lore_box.add_theme_constant_override("separation", 16)
	_lore_box.visible = false
	col.add_child(_lore_box)

	_lore_body_label = Label.new()
	_lore_body_label.custom_minimum_size = Vector2(500, 0)
	_lore_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lore_body_label.add_theme_font_size_override("font_size", 15)
	_lore_body_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_lore_box.add_child(_lore_body_label)

	_lore_meta_label = Label.new()
	_lore_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lore_meta_label.add_theme_font_size_override("font_size", 13)
	_lore_meta_label.add_theme_color_override("font_color", _AMBER)
	_lore_box.add_child(_lore_meta_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	_lore_box.add_child(btn_row)

	_close_btn = Button.new()
	_close_btn.text = "Continue"
	_close_btn.custom_minimum_size = Vector2(150, 42)
	_close_btn.add_theme_font_size_override("font_size", 14)
	_style_button(_close_btn, _FOCUS_AMBER, 16, 8)
	_close_btn.pressed.connect(close_overlay)
	btn_row.add_child(_close_btn)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", _TEXT_MUTED)
	col.add_child(_hint_label)
