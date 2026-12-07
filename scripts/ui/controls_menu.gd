class_name ControlsMenu
extends CanvasLayer

signal bindings_changed(bindings: Dictionary)
signal menu_closed()
signal resonance_window_changed(mult: float)
signal sandbox_flag_toggled(key: StringName, enabled: bool)
signal sandbox_all_toggled(enabled: bool)
signal sandbox_action_requested(action: StringName)
signal sandbox_styles_changed(slot0: StringName, slot1: StringName)
signal return_to_hub_requested()

const SANDBOX_ACTION_WAKE_MATRON: StringName = &"wake_matron"
const SANDBOX_ACTION_SPAWN_HUSK: StringName = &"spawn_husk"
const SANDBOX_ACTION_SPAWN_WAILER: StringName = &"spawn_wailer"
const SANDBOX_ACTION_FILL_REALM: StringName = &"fill_realm"
const SANDBOX_ACTION_RESET_RUN: StringName = &"reset_run"

const _BG_DIM := Color(0.03, 0.045, 0.085, 0.78)
const _PANEL_BG := Color(0.055, 0.078, 0.145, 0.96)
const _PANEL_BORDER := Color(0.18, 0.24, 0.38, 1.0)
const _BTN_BG := Color(0.10, 0.14, 0.24, 1.0)
const _BTN_HOVER := Color(0.14, 0.20, 0.33, 1.0)
const _BTN_PRESS := Color(0.08, 0.11, 0.20, 1.0)
const _TOGGLE_ON_BG := Color(0.26, 0.17, 0.07, 0.96)
const _TOGGLE_ON_HOVER_BG := Color(0.35, 0.23, 0.09, 0.98)
const _FOCUS_AMBER := Color(0.90, 0.61, 0.31, 1.0)
const _TEXT_PRIMARY := Color(0.95, 0.91, 0.84, 1.0)
const _TEXT_MUTED := Color(0.64, 0.71, 0.84, 1.0)
const _CONFLICT_BG := Color(0.24, 0.10, 0.11, 0.96)
const _CONFLICT_BORDER := Color(0.88, 0.35, 0.28, 1.0)

var pause_locked: bool = false
var show_sandbox_button: bool = true
var show_return_to_hub: bool = true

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
var _sandbox_box: VBoxContainer
var _resume_btn: Button
var _open_controls_btn: Button
var _open_sandbox_btn: Button
var _return_hub_btn: Button
var _conflict_panel: PanelContainer
var _conflict_label: Label
var _swap_btn: Button
var _cancel_conflict_btn: Button
var _rows_box: VBoxContainer
var _status_label: Label
var _resonance_mult: float = 1.0
var _resonance_btn: Button
var _action_buttons: Dictionary = {}
var _sandbox_view: SandboxState = SandboxState.new()
var _sandbox_toggle_buttons: Dictionary = {}
var _sandbox_carried: Array[StringName] = [Arsenal.STYLE_EMBER, Arsenal.STYLE_MOON]
var _sandbox_style_buttons: Array[Button] = []
var _sandbox_all_btn: Button
var _sandbox_status_label: Label
var _toggle_on_style: StyleBoxFlat
var _toggle_on_hover_style: StyleBoxFlat
var _toggle_off_style: StyleBoxFlat
var _toggle_off_hover_style: StyleBoxFlat
var _focus_ring_style: StyleBoxFlat


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	if _bindings.is_empty():
		_bindings = InputActions.default_bindings()
		_refresh_rows()
	_refresh_resonance_button()
	_refresh_sandbox_ui()


func setup(initial_bindings: Dictionary, save_path: String = BindingsStore.CONFIG_PATH) -> void:
	_save_path = save_path
	_bindings = BindingsStore.deserialize(BindingsStore.serialize(initial_bindings))
	_refresh_rows()


func get_bindings() -> Dictionary:
	return BindingsStore.deserialize(BindingsStore.serialize(_bindings))


func is_open() -> bool:
	return visible


func is_sandbox_open() -> bool:
	return visible and _sandbox_box != null and _sandbox_box.visible


func set_resonance_mult(mult: float) -> void:
	_resonance_mult = CombatFeel.clamp_resonance_mult(mult)
	_refresh_resonance_button()


func cycle_resonance_window() -> void:
	_resonance_mult = CombatFeel.next_resonance_mult(_resonance_mult)
	_refresh_resonance_button()
	if _status_label != null:
		_status_label.text = "Resonance timing window: %s." % CombatFeel.resonance_window_label(_resonance_mult)
	resonance_window_changed.emit(_resonance_mult)


func get_resonance_button_text() -> String:
	return _resonance_btn.text if _resonance_btn != null else ""


func sync_sandbox(flags: Dictionary) -> void:
	for key: StringName in SandboxState.KEYS:
		_sandbox_view.set_flag(key, bool(flags.get(key, false)))
	_refresh_sandbox_ui()


func sync_sandbox_styles(carried: Array[StringName]) -> void:
	if carried.size() >= 2:
		_sandbox_carried = [carried[0], carried[1]]
	_refresh_sandbox_ui()


func request_sandbox_style_pair(first: StringName, second: StringName) -> void:
	if not Arsenal.is_implemented(first) or not Arsenal.is_implemented(second) or first == second:
		return
	sandbox_styles_changed.emit(first, second)


func _cycle_sandbox_style(slot: int) -> void:
	if slot != 0 and slot != 1:
		return
	var other: StringName = _sandbox_carried[1 - slot]
	var styles: Array[StringName] = Arsenal.IMPLEMENTED_STYLES
	var idx: int = styles.find(_sandbox_carried[slot])
	for step: int in range(1, styles.size() + 1):
		var cand: StringName = styles[(idx + step) % styles.size()]
		if cand != other:
			var next_pair: Array[StringName] = [_sandbox_carried[0], _sandbox_carried[1]]
			next_pair[slot] = cand
			request_sandbox_style_pair(next_pair[0], next_pair[1])
			return


func set_sandbox_status(msg: String) -> void:
	if _sandbox_status_label != null:
		_sandbox_status_label.text = msg


func get_sandbox_status() -> String:
	return _sandbox_status_label.text if _sandbox_status_label != null else ""


func get_sandbox_toggle_text(key: StringName) -> String:
	var btn: Variant = _sandbox_toggle_buttons.get(key, null)
	if btn is Button:
		return (btn as Button).text
	return ""


func get_sandbox_pause_button_text() -> String:
	return _open_sandbox_btn.text if _open_sandbox_btn != null else ""


func request_sandbox_toggle(key: StringName) -> void:
	if not SandboxState.KEYS.has(key):
		return
	sandbox_flag_toggled.emit(key, not _sandbox_view.get_flag(key))


func request_sandbox_all() -> void:
	sandbox_all_toggled.emit(not _sandbox_view.are_all_active())


func request_sandbox_action(action: StringName) -> void:
	sandbox_action_requested.emit(action)


func capturing_action() -> StringName:
	return _capturing


func has_pending_conflict() -> bool:
	return _pending_other != &""


func _open_view(target_box: VBoxContainer) -> bool:
	if pause_locked:
		return false
	_clear_capture_and_conflict()
	var was_open: bool = visible
	if not was_open:
		_previous_mouse_mode = Input.mouse_mode
		visible = true
	_pause_box.visible = (target_box == _pause_box)
	_controls_box.visible = (target_box == _controls_box)
	_sandbox_box.visible = (target_box == _sandbox_box)
	get_tree().paused = true
	BindingsStore.release_all_actions()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not was_open:
		_animate_open()
	return true


func open_pause() -> void:
	if not _open_view(_pause_box):
		return
	if _resume_btn != null:
		_resume_btn.text = "Resume Night" if show_return_to_hub else "Resume"
	if _open_sandbox_btn != null:
		_open_sandbox_btn.visible = show_sandbox_button
	if _return_hub_btn != null:
		_return_hub_btn.visible = show_return_to_hub
	_resume_btn.grab_focus()


func open_controls() -> void:
	if not _open_view(_controls_box):
		return
	_status_label.text = ""
	_refresh_rows()
	var first_btn: Variant = _action_buttons.get(InputActions.MOVE_F, null)
	if first_btn is Button:
		(first_btn as Button).grab_focus()


func open_sandbox() -> void:
	if not _open_view(_sandbox_box):
		return
	_sandbox_status_label.text = ""
	_refresh_sandbox_ui()
	var first_btn: Variant = _sandbox_toggle_buttons.get(SandboxState.KEY_UNLIMITED_SPIRIT, null)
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
	_resonance_mult = Tuning.RESONANCE_MULT_PRESETS[0]
	_refresh_resonance_button()
	resonance_window_changed.emit(_resonance_mult)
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
			elif _controls_box.visible or _sandbox_box.visible:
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


func _refresh_resonance_button() -> void:
	if _resonance_btn != null:
		_resonance_btn.text = CombatFeel.resonance_window_label(_resonance_mult)


func _apply_toggle_visual(btn: Button, active: bool, inactive_font: Color) -> void:
	if _toggle_on_style != null and _toggle_off_style != null:
		btn.add_theme_stylebox_override("normal", _toggle_on_style if active else _toggle_off_style)
		btn.add_theme_stylebox_override("hover", _toggle_on_hover_style if active else _toggle_off_hover_style)
	var col: Color = _FOCUS_AMBER if active else inactive_font
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", _FOCUS_AMBER if active else _TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", _FOCUS_AMBER if active else _TEXT_PRIMARY)


func _refresh_sandbox_ui() -> void:
	for key: StringName in _sandbox_toggle_buttons:
		var btn: Button = _sandbox_toggle_buttons[key] as Button
		var active: bool = _sandbox_view.get_flag(key)
		btn.text = "ON" if active else "OFF"
		_apply_toggle_visual(btn, active, _TEXT_MUTED)
	if _sandbox_all_btn != null:
		_sandbox_all_btn.text = "All Off" if _sandbox_view.are_all_active() else "All On"
	if _open_sandbox_btn != null:
		var any_on: bool = _sandbox_view.is_any_active()
		_open_sandbox_btn.text = "Sandbox (Active)" if any_on else "Sandbox"
		_apply_toggle_visual(_open_sandbox_btn, any_on, _TEXT_PRIMARY)
	for i: int in range(_sandbox_style_buttons.size()):
		if i < _sandbox_carried.size():
			_sandbox_style_buttons[i].text = "Slot %d: %s" % [i + 1, Arsenal.display_name(_sandbox_carried[i])]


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

	_toggle_on_style = _make_stylebox(_TOGGLE_ON_BG, _FOCUS_AMBER, 2, 8)
	_toggle_on_hover_style = _make_stylebox(_TOGGLE_ON_HOVER_BG, _FOCUS_AMBER, 2, 8)
	_toggle_off_style = _make_stylebox(_BTN_BG, _PANEL_BORDER, 1, 8)
	_toggle_off_hover_style = _make_stylebox(_BTN_HOVER, _FOCUS_AMBER, 1, 8)
	_focus_ring_style = _make_stylebox(Color(0, 0, 0, 0), _FOCUS_AMBER, 2, 8)
	_focus_ring_style.draw_center = false

	_open_sandbox_btn = Button.new()
	_open_sandbox_btn.text = "Sandbox"
	_open_sandbox_btn.custom_minimum_size = Vector2(140, 40)
	_open_sandbox_btn.add_theme_font_size_override("font_size", 15)
	_open_sandbox_btn.add_theme_stylebox_override("pressed", _make_stylebox(_BTN_PRESS, _FOCUS_AMBER, 2, 8))
	_open_sandbox_btn.add_theme_stylebox_override("focus", _focus_ring_style)
	_open_sandbox_btn.pressed.connect(open_sandbox)
	_pause_box.add_child(_open_sandbox_btn)

	_return_hub_btn = Button.new()
	_return_hub_btn.text = "Return to Hinomori"
	_style_button(_return_hub_btn)
	_return_hub_btn.pressed.connect(func() -> void:
		close_menu()
		return_to_hub_requested.emit()
	)
	_pause_box.add_child(_return_hub_btn)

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
	scroll.custom_minimum_size = Vector2(0, 326)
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

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 12)
	_controls_box.add_child(res_row)

	var res_lbl := Label.new()
	res_lbl.text = "Resonance Timing Window"
	res_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_lbl.add_theme_color_override("font_color", _TEXT_PRIMARY)
	res_lbl.add_theme_font_size_override("font_size", 15)
	res_row.add_child(res_lbl)

	_resonance_btn = Button.new()
	_style_button(_resonance_btn)
	_resonance_btn.custom_minimum_size = Vector2(190, 40)
	_resonance_btn.pressed.connect(cycle_resonance_window)
	res_row.add_child(_resonance_btn)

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

	# Sandbox view (MS-37: session-only toggles and quick spawn/boss actions)
	_sandbox_box = VBoxContainer.new()
	_sandbox_box.visible = false
	_sandbox_box.add_theme_constant_override("separation", 12)
	root_box.add_child(_sandbox_box)

	var sandbox_title := Label.new()
	sandbox_title.text = "Sandbox"
	sandbox_title.add_theme_font_size_override("font_size", 24)
	sandbox_title.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_sandbox_box.add_child(sandbox_title)

	var sandbox_sub := Label.new()
	sandbox_sub.text = "Session only. Leaves default rules and tuning unchanged."
	sandbox_sub.add_theme_font_size_override("font_size", 13)
	sandbox_sub.add_theme_color_override("font_color", _TEXT_MUTED)
	_sandbox_box.add_child(sandbox_sub)

	var toggles_box := GridContainer.new()
	toggles_box.columns = 2
	toggles_box.add_theme_constant_override("h_separation", 16)
	toggles_box.add_theme_constant_override("v_separation", 8)
	_sandbox_box.add_child(toggles_box)

	var toggle_pressed_style: StyleBoxFlat = _make_stylebox(_BTN_PRESS, _FOCUS_AMBER, 2, 8)
	for key: StringName in SandboxState.KEYS:
		var srow := HBoxContainer.new()
		srow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_theme_constant_override("separation", 8)
		toggles_box.add_child(srow)

		var slbl := Label.new()
		slbl.text = SandboxState.display_label(key)
		slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slbl.add_theme_color_override("font_color", _TEXT_PRIMARY)
		slbl.add_theme_font_size_override("font_size", 14)
		srow.add_child(slbl)

		var tbtn := Button.new()
		tbtn.custom_minimum_size = Vector2(76, 36)
		tbtn.add_theme_font_size_override("font_size", 14)
		tbtn.add_theme_stylebox_override("pressed", toggle_pressed_style)
		tbtn.add_theme_stylebox_override("focus", _focus_ring_style)
		tbtn.pressed.connect(request_sandbox_toggle.bind(key))
		srow.add_child(tbtn)
		_sandbox_toggle_buttons[key] = tbtn

	var styles_lbl := Label.new()
	styles_lbl.text = "Carried Styles (click to cycle)"
	styles_lbl.add_theme_font_size_override("font_size", 13)
	styles_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	_sandbox_box.add_child(styles_lbl)

	var styles_row := HBoxContainer.new()
	styles_row.add_theme_constant_override("separation", 10)
	_sandbox_box.add_child(styles_row)
	_sandbox_style_buttons.clear()
	for slot_idx: int in range(2):
		var sbtn := Button.new()
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.custom_minimum_size = Vector2(0, 38)
		_style_button(sbtn)
		sbtn.pressed.connect(_cycle_sandbox_style.bind(slot_idx))
		styles_row.add_child(sbtn)
		_sandbox_style_buttons.append(sbtn)

	var actions_lbl := Label.new()
	actions_lbl.text = "Quick Actions"
	actions_lbl.add_theme_font_size_override("font_size", 13)
	actions_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	_sandbox_box.add_child(actions_lbl)

	var actions_grid := GridContainer.new()
	actions_grid.columns = 2
	actions_grid.add_theme_constant_override("h_separation", 10)
	actions_grid.add_theme_constant_override("v_separation", 8)
	_sandbox_box.add_child(actions_grid)

	var quick_defs: Array[Array] = [
		["Wake Matron Now", SANDBOX_ACTION_WAKE_MATRON],
		["Fill Realm", SANDBOX_ACTION_FILL_REALM],
		["Spawn Husk", SANDBOX_ACTION_SPAWN_HUSK],
		["Spawn Wailer", SANDBOX_ACTION_SPAWN_WAILER],
		["Reset Run", SANDBOX_ACTION_RESET_RUN],
	]
	for item: Array in quick_defs:
		var qbtn := Button.new()
		qbtn.text = String(item[0])
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(qbtn)
		qbtn.custom_minimum_size = Vector2(0, 38)
		qbtn.pressed.connect(request_sandbox_action.bind(item[1] as StringName))
		actions_grid.add_child(qbtn)

	_sandbox_status_label = Label.new()
	_sandbox_status_label.custom_minimum_size = Vector2(0, 22)
	_sandbox_status_label.add_theme_color_override("font_color", _TEXT_MUTED)
	_sandbox_status_label.add_theme_font_size_override("font_size", 14)
	_sandbox_box.add_child(_sandbox_status_label)

	var sb_footer := HBoxContainer.new()
	sb_footer.add_theme_constant_override("separation", 12)
	_sandbox_box.add_child(sb_footer)

	_sandbox_all_btn = Button.new()
	_sandbox_all_btn.text = "All On"
	_style_button(_sandbox_all_btn)
	_sandbox_all_btn.pressed.connect(request_sandbox_all)
	sb_footer.add_child(_sandbox_all_btn)

	var sb_spacer := Control.new()
	sb_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb_footer.add_child(sb_spacer)

	var sb_back_btn := Button.new()
	sb_back_btn.text = "Back"
	_style_button(sb_back_btn, true)
	sb_back_btn.pressed.connect(open_pause)
	sb_footer.add_child(sb_back_btn)
