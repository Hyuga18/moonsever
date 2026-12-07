class_name ControlsMenu
extends CanvasLayer

signal bindings_changed(bindings: Dictionary)
signal menu_closed()

const _BG_DIM := Color(0.03, 0.045, 0.085, 0.78)
const _PANEL_BG := Color(0.055, 0.078, 0.145, 0.96)
const _PANEL_BORDER := Color(0.18, 0.24, 0.38, 1.0)
const _BTN_BG := Color(0.10, 0.14, 0.24, 1.0)
const _BTN_HOVER := Color(0.14, 0.20, 0.33, 1.0)
const _BTN_PRESS := Color(0.08, 0.11, 0.20, 1.0)
const _FOCUS_AMBER := Color(0.90, 0.61, 0.31, 1.0)
const _TEXT_PRIMARY := Color(0.95, 0.91, 0.84, 1.0)
const _TEXT_MUTED := Color(0.64, 0.71, 0.84, 1.0)
const _CONFLICT_BG := Color(0.24, 0.10, 0.11, 0.96)
const _CONFLICT_BORDER := Color(0.88, 0.35, 0.28, 1.0)

var pause_locked: bool = false

var _bindings: Dictionary = {}
var _save_path: String = BindingsStore.CONFIG_PATH
var _capturing: StringName = &""
var _pending_action: StringName = &""
var _pending_code: String = ""
var _pending_other: StringName = &""
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _tween: Tween = null

var _backdrop: ColorRect
var _panel: PanelContainer
var _pause_box: VBoxContainer
var _controls_box: VBoxContainer
var _resume_btn: Button
var _open_controls_btn: Button
var _conflict_panel: PanelContainer
var _conflict_label: Label
var _swap_btn: Button
var _cancel_conflict_btn: Button
var _rows_box: VBoxContainer
var _status_label: Label
var _action_buttons: Dictionary = {}


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	if _bindings.is_empty():
		_bindings = InputActions.default_bindings()
		_refresh_rows()


func setup(initial_bindings: Dictionary, save_path: String = BindingsStore.CONFIG_PATH) -> void:
	_save_path = save_path
	_bindings = BindingsStore.deserialize(BindingsStore.serialize(initial_bindings))
	_refresh_rows()


func get_bindings() -> Dictionary:
	return BindingsStore.deserialize(BindingsStore.serialize(_bindings))


func is_open() -> bool:
	return visible


func capturing_action() -> StringName:
	return _capturing


func has_pending_conflict() -> bool:
	return _pending_other != &""


func open_pause() -> void:
	if pause_locked:
		return
	_clear_capture_and_conflict()
	var was_open: bool = visible
	if not was_open:
		_previous_mouse_mode = Input.mouse_mode
	visible = true
	_pause_box.visible = true
	_controls_box.visible = false
	get_tree().paused = true
	BindingsStore.release_all_actions()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not was_open:
		_animate_open()
	_resume_btn.grab_focus()


func open_controls() -> void:
	if pause_locked:
		return
	_clear_capture_and_conflict()
	if not visible:
		_previous_mouse_mode = Input.mouse_mode
		visible = true
		get_tree().paused = true
		BindingsStore.release_all_actions()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_animate_open()
	_pause_box.visible = false
	_controls_box.visible = true
	_status_label.text = ""
	_refresh_rows()
	var first_btn: Variant = _action_buttons.get(InputActions.MOVE_F, null)
	if first_btn is Button:
		(first_btn as Button).grab_focus()


func close_menu() -> void:
	_clear_capture_and_conflict()
	visible = false
	BindingsStore.release_all_actions()
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	menu_closed.emit()


func begin_rebind(action: StringName) -> void:
	if action == InputActions.PAUSE or not InputActions.ALL.has(action):
		return
	_clear_conflict()
	_capturing = action
	_status_label.text = "Press a key or mouse button for %s (Esc cancels)." % InputActions.display_name(action)
	_refresh_rows()


func handle_rebind_event(ev: InputEvent) -> bool:
	if _capturing == &"":
		return false
	if ev is InputEventKey:
		var k: InputEventKey = ev as InputEventKey
		if not k.pressed or k.echo:
			return false
	elif ev is InputEventMouseButton:
		var m: InputEventMouseButton = ev as InputEventMouseButton
		if not m.pressed:
			return false
	else:
		return false

	var code: String = BindingsStore.event_to_code(ev)
	if code == "Escape":
		var prev_action: StringName = _capturing
		_capturing = &""
		_status_label.text = "Rebind cancelled."
		_refresh_rows()
		_focus_action(prev_action)
		return true

	if code.is_empty():
		_status_label.text = "Key not supported. Press another key or Esc to cancel."
		return true

	var target_action: StringName = _capturing
	var res: Dictionary = BindingsStore.rebind(_bindings, target_action, code)
	if res.has("error"):
		_status_label.text = String(res["error"])
		_capturing = &""
		_refresh_rows()
		_focus_action(target_action)
		return true

	if res.has("conflict"):
		_capturing = &""
		_pending_action = target_action
		_pending_code = code
		_pending_other = res["conflict"] as StringName
		_conflict_label.text = "%s is used by %s." % [
			BindingsStore.code_to_label(code),
			InputActions.display_name(_pending_other),
		]
		_conflict_panel.visible = true
		_refresh_rows()
		_swap_btn.grab_focus()
		return true

	_capturing = &""
	var save_err: Error = _commit_bindings(res["bindings"] as Dictionary)
	if save_err == OK:
		_status_label.text = "Bound %s to %s." % [
			InputActions.display_name(target_action),
			BindingsStore.code_to_label(code),
		]
	else:
		_status_label.text = "Bound %s, but saving failed (error %d)." % [
			InputActions.display_name(target_action),
			save_err,
		]
	_focus_action(target_action)
	return true


func confirm_swap() -> void:
	if _pending_other == &"":
		return
	var target_action: StringName = _pending_action
	var code: String = _pending_code
	var other: StringName = _pending_other
	var res: Dictionary = BindingsStore.swap(_bindings, target_action, code, other)
	_clear_conflict()
	if res.has("bindings"):
		var save_err: Error = _commit_bindings(res["bindings"] as Dictionary)
		if save_err == OK:
			_status_label.text = "Swapped %s and %s." % [
				InputActions.display_name(target_action),
				InputActions.display_name(other),
			]
		else:
			_status_label.text = "Swapped controls, but saving failed (error %d)." % save_err
	_focus_action(target_action)


func cancel_conflict() -> void:
	var target_action: StringName = _pending_action
	_clear_conflict()
	_status_label.text = "Kept existing binding."
	_refresh_rows()
	_focus_action(target_action)


func reset_to_defaults() -> void:
	_clear_capture_and_conflict()
	var save_err: Error = _commit_bindings(InputActions.default_bindings())
	if save_err == OK:
		_status_label.text = "Controls reset to defaults."
	else:
		_status_label.text = "Controls reset, but saving failed (error %d)." % save_err


func _input(event: InputEvent) -> void:
	if _capturing != &"":
		var handled: bool = handle_rebind_event(event)
		if handled or event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and (k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE):
			if pause_locked and not visible:
				return
			get_viewport().set_input_as_handled()
			if not visible:
				open_pause()
			elif has_pending_conflict():
				cancel_conflict()
			elif _controls_box.visible:
				open_pause()
			else:
				close_menu()


func _commit_bindings(next: Dictionary) -> Error:
	_bindings = next
	BindingsStore.apply_to_input_map(_bindings)
	var save_err: Error = OK
	if not _save_path.is_empty():
		save_err = BindingsStore.save_to_disk(_bindings, _save_path)
		if save_err != OK:
			push_warning("ControlsMenu: failed to save bindings to %s (err=%d)" % [_save_path, save_err])
	_refresh_rows()
	bindings_changed.emit(get_bindings())
	return save_err


func _clear_conflict() -> void:
	_pending_action = &""
	_pending_code = ""
	_pending_other = &""
	if _conflict_panel != null:
		_conflict_panel.visible = false


func _clear_capture_and_conflict() -> void:
	_capturing = &""
	_clear_conflict()


func _focus_action(action: StringName) -> void:
	var btn: Variant = _action_buttons.get(action, null)
	if btn is Button:
		(btn as Button).grab_focus()


func _animate_open() -> void:
	if _panel == null:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.98, 0.98)
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _refresh_rows() -> void:
	for action: StringName in _action_buttons:
		var btn: Button = _action_buttons[action] as Button
		if _capturing == action:
			btn.text = "Press key or mouse..."
		else:
			btn.text = BindingsStore.action_label(_bindings, action)


func _make_stylebox(bg: Color, border: Color, border_width: int = 1, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _style_button(btn: Button, accent: bool = false) -> void:
	btn.custom_minimum_size = Vector2(140, 40)
	btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)
	btn.add_theme_font_size_override("font_size", 15)
	var border_col: Color = _FOCUS_AMBER if accent else _PANEL_BORDER
	btn.add_theme_stylebox_override("normal", _make_stylebox(_BTN_BG, border_col, 1, 8))
	btn.add_theme_stylebox_override("hover", _make_stylebox(_BTN_HOVER, _FOCUS_AMBER, 1, 8))
	btn.add_theme_stylebox_override("pressed", _make_stylebox(_BTN_PRESS, _FOCUS_AMBER, 2, 8))
	btn.add_theme_stylebox_override("focus", _make_stylebox(_BTN_HOVER, _FOCUS_AMBER, 2, 8))


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = _BG_DIM
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(560, 0)
	var panel_style: StyleBoxFlat = _make_stylebox(_PANEL_BG, _PANEL_BORDER, 1, 12)
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 24
	panel_style.content_margin_bottom = 24
	panel_style.shadow_color = Color(0, 0, 0, 0.45)
	panel_style.shadow_size = 24
	panel_style.shadow_offset = Vector2(0, 8)
	_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(_panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 16)
	_panel.add_child(root_box)

	# Pause view
	_pause_box = VBoxContainer.new()
	_pause_box.add_theme_constant_override("separation", 12)
	root_box.add_child(_pause_box)

	var pause_title := Label.new()
	pause_title.text = "Paused"
	pause_title.add_theme_font_size_override("font_size", 24)
	pause_title.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_pause_box.add_child(pause_title)

	_resume_btn = Button.new()
	_resume_btn.text = "Resume Night"
	_style_button(_resume_btn, true)
	_resume_btn.pressed.connect(close_menu)
	_pause_box.add_child(_resume_btn)

	_open_controls_btn = Button.new()
	_open_controls_btn.text = "Controls"
	_style_button(_open_controls_btn)
	_open_controls_btn.pressed.connect(open_controls)
	_pause_box.add_child(_open_controls_btn)

	# Controls view
	_controls_box = VBoxContainer.new()
	_controls_box.visible = false
	_controls_box.add_theme_constant_override("separation", 14)
	root_box.add_child(_controls_box)

	var controls_title := Label.new()
	controls_title.text = "Controls"
	controls_title.add_theme_font_size_override("font_size", 24)
	controls_title.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_controls_box.add_child(controls_title)

	_conflict_panel = PanelContainer.new()
	_conflict_panel.visible = false
	_conflict_panel.add_theme_stylebox_override("panel", _make_stylebox(_CONFLICT_BG, _CONFLICT_BORDER, 1, 8))
	_controls_box.add_child(_conflict_panel)

	var conflict_row := HBoxContainer.new()
	conflict_row.add_theme_constant_override("separation", 10)
	_conflict_panel.add_child(conflict_row)

	_conflict_label = Label.new()
	_conflict_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_conflict_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_conflict_label.add_theme_font_size_override("font_size", 14)
	conflict_row.add_child(_conflict_label)

	_swap_btn = Button.new()
	_swap_btn.text = "Swap"
	_style_button(_swap_btn, true)
	_swap_btn.custom_minimum_size = Vector2(92, 36)
	_swap_btn.pressed.connect(confirm_swap)
	conflict_row.add_child(_swap_btn)

	_cancel_conflict_btn = Button.new()
	_cancel_conflict_btn.text = "Cancel"
	_style_button(_cancel_conflict_btn)
	_cancel_conflict_btn.custom_minimum_size = Vector2(92, 36)
	_cancel_conflict_btn.pressed.connect(cancel_conflict)
	conflict_row.add_child(_cancel_conflict_btn)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_controls_box.add_child(scroll)

	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows_box)

	for action: StringName in InputActions.ALL:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_rows_box.add_child(row)

		var lbl := Label.new()
		lbl.text = InputActions.display_name(action)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_color_override("font_color", _TEXT_PRIMARY)
		lbl.add_theme_font_size_override("font_size", 15)
		row.add_child(lbl)

		if action == InputActions.PAUSE:
			var fixed_lbl := Label.new()
			fixed_lbl.text = "Esc (Reserved)"
			fixed_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
			fixed_lbl.add_theme_font_size_override("font_size", 14)
			row.add_child(fixed_lbl)
		else:
			var btn := Button.new()
			_style_button(btn)
			btn.custom_minimum_size = Vector2(190, 40)
			btn.pressed.connect(begin_rebind.bind(action))
			row.add_child(btn)
			_action_buttons[action] = btn

	_status_label = Label.new()
	_status_label.custom_minimum_size = Vector2(0, 22)
	_status_label.add_theme_color_override("font_color", _TEXT_MUTED)
	_status_label.add_theme_font_size_override("font_size", 14)
	_controls_box.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	_controls_box.add_child(footer)

	var reset_btn := Button.new()
	reset_btn.text = "Reset to Defaults"
	_style_button(reset_btn)
	reset_btn.pressed.connect(reset_to_defaults)
	footer.add_child(reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var back_btn := Button.new()
	back_btn.text = "Back"
	_style_button(back_btn, true)
	back_btn.pressed.connect(open_pause)
	footer.add_child(back_btn)
