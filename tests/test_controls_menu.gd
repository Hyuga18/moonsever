extends GutTest

const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")
const ControlsMenuScene := preload("res://scenes/ui/controls_menu.tscn")
const _TEST_SAVE_PATH: String = "user://test_controls_menu_bindings.cfg"

var _menu: CanvasLayer
var _emitted: Array[Dictionary] = []


func before_each() -> void:
	_emitted.clear()
	_menu = ControlsMenuScene.instantiate()
	add_child_autofree(_menu)
	_menu.setup(ActionsScript.default_bindings(), "")
	_menu.bindings_changed.connect(func(b: Dictionary) -> void: _emitted.append(b))


func after_each() -> void:
	get_tree().paused = false
	BindingsScript.release_all_actions()
	BindingsScript.apply_to_input_map(ActionsScript.default_bindings())
	if FileAccess.file_exists(_TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_TEST_SAVE_PATH))


func _make_key(keycode: Key, location: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.location = location
	ev.pressed = true
	return ev


func _make_mouse(btn: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = true
	return ev


func test_pause_open_close_toggles_tree_pause() -> void:
	assert_false(_menu.is_open())
	_menu.open_pause()
	assert_true(_menu.is_open())
	assert_true(get_tree().paused)
	_menu.close_menu()
	assert_false(_menu.is_open())
	assert_false(get_tree().paused)


func test_rebind_free_key_and_escape_cancel() -> void:
	_menu.open_controls()
	_menu.begin_rebind(ActionsScript.FLARE)
	assert_eq(_menu.capturing_action(), ActionsScript.FLARE)

	# Esc cancels without changing binding
	_menu.handle_rebind_event(_make_key(KEY_ESCAPE))
	assert_eq(_menu.capturing_action(), &"")
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyR"])

	# Binding a free key updates bindings immediately
	_menu.begin_rebind(ActionsScript.FLARE)
	_menu.handle_rebind_event(_make_key(KEY_G))
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyG"])
	assert_eq(_emitted.size(), 1)


func test_conflict_prompt_swap_and_reset_to_defaults() -> void:
	_menu.open_controls()
	_menu.begin_rebind(ActionsScript.FLARE)
	_menu.handle_rebind_event(_make_key(KEY_Q))
	assert_true(_menu.has_pending_conflict())
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyR"])

	_menu.confirm_swap()
	assert_false(_menu.has_pending_conflict())
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyQ"])
	assert_eq(_menu.get_bindings()[ActionsScript.SWITCH_STYLE], ["KeyR"])

	_menu.reset_to_defaults()
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyR"])
	assert_eq(_menu.get_bindings()[ActionsScript.SWITCH_STYLE], ["KeyQ"])


func test_mouse_button_rebind_and_disk_persistence() -> void:
	_menu.setup(ActionsScript.default_bindings(), _TEST_SAVE_PATH)
	_menu.open_controls()
	_menu.begin_rebind(ActionsScript.FLARE)
	_menu.handle_rebind_event(_make_mouse(MOUSE_BUTTON_XBUTTON1))

	assert_eq(_menu.capturing_action(), &"")
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["Mouse3"])
	assert_true(FileAccess.file_exists(_TEST_SAVE_PATH))

	var loaded: Dictionary = BindingsScript.load_from_disk(_TEST_SAVE_PATH)
	assert_eq(loaded[ActionsScript.FLARE], ["Mouse3"])


func test_conflict_cancel_and_unsupported_key_capture() -> void:
	_menu.open_controls()
	_menu.begin_rebind(ActionsScript.FLARE)
	_menu.handle_rebind_event(_make_key(KEY_Q))
	assert_true(_menu.has_pending_conflict())

	_menu.cancel_conflict()
	assert_false(_menu.has_pending_conflict())
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyR"])
	assert_eq(_menu.get_bindings()[ActionsScript.SWITCH_STYLE], ["KeyQ"])

	_menu.begin_rebind(ActionsScript.FLARE)
	_menu.handle_rebind_event(_make_key(KEY_PRINT))
	assert_eq(_menu.capturing_action(), ActionsScript.FLARE)
	assert_eq(_menu.get_bindings()[ActionsScript.FLARE], ["KeyR"])


func test_scroll_follows_focus_and_close_releases_actions() -> void:
	var scrolls: Array[Node] = _menu.find_children("*", "ScrollContainer", true, false)
	assert_gt(scrolls.size(), 0)
	assert_true((scrolls[0] as ScrollContainer).follow_focus)

	_menu.open_pause()
	Input.action_press(ActionsScript.JUMP)
	assert_true(Input.is_action_pressed(ActionsScript.JUMP))
	_menu.close_menu()
	assert_false(Input.is_action_pressed(ActionsScript.JUMP))
