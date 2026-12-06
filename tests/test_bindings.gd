extends GutTest

const ActionsScript := preload("res://scripts/input/actions.gd")
const BindingsScript := preload("res://scripts/input/bindings.gd")
const MainScript := preload("res://scripts/main.gd")


func test_defaults_match_design_doc_with_no_duplicate_keys() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	assert_eq(defaults[ActionsScript.FORM3], ["KeyE"])
	assert_eq(defaults[ActionsScript.FORM1], ["Mouse0"])
	assert_eq(defaults[ActionsScript.FORM2], ["Mouse2"])
	assert_eq(defaults[ActionsScript.LOCK_ON], ["Mouse1", "Tab"])
	assert_eq(defaults[ActionsScript.PAUSE], ["Escape"])

	var seen: Dictionary = {}
	for action: StringName in ActionsScript.ALL:
		var codes: Array = defaults[action]
		assert_gt(codes.size(), 0)
		for code: String in codes:
			assert_false(seen.has(code), "Duplicate default code: %s" % code)
			seen[code] = true


func test_rebind_free_key_without_mutating_input() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	var res: Dictionary = BindingsScript.rebind(defaults, ActionsScript.FLARE, "KeyG")
	assert_true(res.has("bindings"))
	assert_eq(res["bindings"][ActionsScript.FLARE], ["KeyG"])
	assert_eq(defaults[ActionsScript.FLARE], ["KeyR"])


func test_rebind_conflict_reported() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	var res: Dictionary = BindingsScript.rebind(defaults, ActionsScript.FLARE, "KeyQ")
	assert_eq(res, {"conflict": ActionsScript.SWITCH_STYLE})


func test_swap_leaves_no_shared_key() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	var swapped: Dictionary = BindingsScript.swap(defaults, ActionsScript.FLARE, "KeyQ", ActionsScript.SWITCH_STYLE)
	assert_true(swapped.has("bindings"))
	var b: Dictionary = swapped["bindings"]
	assert_eq(b[ActionsScript.FLARE], ["KeyQ"])
	assert_eq(b[ActionsScript.SWITCH_STYLE], ["KeyR"])

	var multi: Dictionary = BindingsScript.swap(defaults, ActionsScript.FLARE, "Tab", ActionsScript.LOCK_ON)
	assert_true(multi.has("bindings"))
	var mb: Dictionary = multi["bindings"]
	assert_eq(mb[ActionsScript.FLARE], ["Tab"])
	assert_eq(mb[ActionsScript.LOCK_ON], ["Mouse1", "KeyR"])

	var seen: Dictionary = {}
	for action: StringName in ActionsScript.ALL:
		for code: String in mb[action]:
			assert_false(seen.has(code))
			seen[code] = true


func test_escape_pause_and_whitespace_codes_validated_and_normalized() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Escape").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, " Escape ").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "escape").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "ESCAPE").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "   ").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "NotAKey").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Key?").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Digit!").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "DigitA").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Key1").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Keya").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.JUMP, "Ctrl+W").has("error"))
	assert_true(BindingsScript.rebind(defaults, ActionsScript.PAUSE, "KeyP").has("error"))
	assert_true(BindingsScript.swap(defaults, ActionsScript.JUMP, "Escape", ActionsScript.PAUSE).has("error"))
	assert_true(BindingsScript.swap(defaults, ActionsScript.JUMP, "Space", ActionsScript.JUMP).has("error"))
	assert_true(BindingsScript.swap(defaults, ActionsScript.JUMP, "KeyZ", ActionsScript.FLARE).has("error"))

	assert_eq(BindingsScript.rebind(defaults, ActionsScript.JUMP, " KeyW "), {"conflict": ActionsScript.MOVE_F})
	var trimmed: Dictionary = BindingsScript.rebind(defaults, ActionsScript.FLARE, " KeyG ")
	assert_eq(trimmed["bindings"][ActionsScript.FLARE], ["KeyG"])


func test_partial_or_corrupt_dict_to_rebind_still_checks_defaults_and_never_crashes() -> void:
	var partial: Dictionary = {ActionsScript.JUMP: ["Space"], ActionsScript.MOVE_B: 123}
	assert_eq(BindingsScript.rebind(partial, ActionsScript.JUMP, "KeyW"), {"conflict": ActionsScript.MOVE_F})
	var ok: Dictionary = BindingsScript.rebind(partial, ActionsScript.JUMP, "KeyJ")
	assert_true(ok.has("bindings"))
	assert_eq(ok["bindings"][ActionsScript.MOVE_B], ["KeyS"])


func test_left_and_right_modifier_locations_are_distinct() -> void:
	var left_ev: InputEvent = BindingsScript.code_to_event("ShiftLeft")
	var right_ev: InputEvent = BindingsScript.code_to_event("ShiftRight")
	assert_true(left_ev is InputEventKey)
	assert_true(right_ev is InputEventKey)
	assert_eq((left_ev as InputEventKey).physical_keycode, KEY_SHIFT)
	assert_eq((right_ev as InputEventKey).physical_keycode, KEY_SHIFT)
	assert_eq((left_ev as InputEventKey).location, KEY_LOCATION_LEFT)
	assert_eq((right_ev as InputEventKey).location, KEY_LOCATION_RIGHT)
	assert_eq(BindingsScript.event_to_code(left_ev), "ShiftLeft")
	assert_eq(BindingsScript.event_to_code(right_ev), "ShiftRight")
	assert_eq(BindingsScript.code_to_label("Mouse0"), "Left click")
	assert_eq(BindingsScript.code_to_label("KeyE"), "E")
	assert_eq(BindingsScript.code_to_label("ShiftLeft"), "Left Shift")
	assert_eq(BindingsScript.code_to_label("Escape"), "Esc")


func test_corrupt_or_empty_config_falls_back_to_defaults() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	assert_eq(BindingsScript.deserialize("{nope"), defaults)
	assert_eq(BindingsScript.deserialize(""), defaults)
	assert_eq(BindingsScript.deserialize("[bindings]\njump=123\n"), defaults)
	assert_eq(BindingsScript.deserialize("[bindings]\njump=[\"NotAKey\"]\n"), defaults)
	assert_eq(BindingsScript.deserialize("[bindings]\njump=[\"escape\"]\n"), defaults)
	assert_eq(BindingsScript.deserialize("[bindings]\njump=Object(Node,\"x\":1)\n"), defaults)


func test_partial_config_keeps_valid_entries_and_ignores_unknown_actions() -> void:
	var raw := "[bindings]\njump=[\"KeyJ\"]\nbogus=[\"KeyZ\"]\n"
	var loaded: Dictionary = BindingsScript.deserialize(raw)
	assert_eq(loaded[ActionsScript.JUMP], ["KeyJ"])
	assert_eq(loaded[ActionsScript.MOVE_F], ["KeyW"])
	assert_false(loaded.has(&"bogus"))


func test_corrupt_config_never_assigns_escape_or_duplicate_keys() -> void:
	var with_escape: Dictionary = BindingsScript.deserialize("[bindings]\njump=[\"Escape\"]\npause=[\"KeyP\"]\n")
	assert_eq(with_escape[ActionsScript.JUMP], ["Space"])
	assert_eq(with_escape[ActionsScript.PAUSE], ["Escape"])

	var cascading: Dictionary = BindingsScript.deserialize("[bindings]\njump=[\"KeyR\"]\nflare=[\"KeyW\"]\n")
	assert_eq(cascading[ActionsScript.MOVE_F], ["KeyW"])
	var seen: Dictionary = {}
	for action: StringName in ActionsScript.ALL:
		for code: String in cascading[action]:
			assert_false(seen.has(code))
			seen[code] = true


func test_round_trip_serialization_and_input_map_sync() -> void:
	var defaults: Dictionary = ActionsScript.default_bindings()
	var custom: Dictionary = BindingsScript.swap(defaults, ActionsScript.FLARE, "KeyQ", ActionsScript.SWITCH_STYLE)["bindings"]
	assert_eq(BindingsScript.deserialize(BindingsScript.serialize(custom)), custom)

	BindingsScript.apply_to_input_map(custom)
	assert_true(InputMap.has_action(ActionsScript.FLARE))
	var events: Array[InputEvent] = InputMap.action_get_events(ActionsScript.FLARE)
	assert_eq(events.size(), 1)
	assert_true(events[0] is InputEventKey)
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_Q)

	# Restore defaults on InputMap and verify held actions actually release on focus-out
	BindingsScript.apply_to_input_map(defaults)
	Input.action_press(ActionsScript.MOVE_F)
	Input.action_press(ActionsScript.FORM2)
	assert_true(Input.is_action_pressed(ActionsScript.MOVE_F))
	assert_true(Input.is_action_pressed(ActionsScript.FORM2))

	BindingsScript.release_all_actions()
	assert_false(Input.is_action_pressed(ActionsScript.MOVE_F))
	assert_false(Input.is_action_pressed(ActionsScript.FORM2))

	var main_node: Node3D = MainScript.new()
	Input.action_press(ActionsScript.MOVE_F)
	assert_true(Input.is_action_pressed(ActionsScript.MOVE_F))
	main_node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(Input.is_action_pressed(ActionsScript.MOVE_F))

	Input.action_press(ActionsScript.FORM2)
	assert_true(Input.is_action_pressed(ActionsScript.FORM2))
	main_node.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	assert_false(Input.is_action_pressed(ActionsScript.FORM2))
	main_node.free()
