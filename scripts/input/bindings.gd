class_name BindingsStore
extends RefCounted

const CONFIG_PATH: String = "user://bindings.cfg"
const SECTION: String = "bindings"
const _MAX_CONFIG_BYTES: int = 8192

const _SPECIAL_KEYS: Dictionary = {
	"Space": KEY_SPACE,
	"Tab": KEY_TAB,
	"Escape": KEY_ESCAPE,
	"Enter": KEY_ENTER,
	"Backspace": KEY_BACKSPACE,
	"ShiftLeft": KEY_SHIFT,
	"ShiftRight": KEY_SHIFT,
	"ControlLeft": KEY_CTRL,
	"ControlRight": KEY_CTRL,
	"AltLeft": KEY_ALT,
	"AltRight": KEY_ALT,
	"ArrowUp": KEY_UP,
	"ArrowDown": KEY_DOWN,
	"ArrowLeft": KEY_LEFT,
	"ArrowRight": KEY_RIGHT,
}

const _KEY_LOCATIONS: Dictionary = {
	"ShiftLeft": KEY_LOCATION_LEFT,
	"ShiftRight": KEY_LOCATION_RIGHT,
	"ControlLeft": KEY_LOCATION_LEFT,
	"ControlRight": KEY_LOCATION_RIGHT,
	"AltLeft": KEY_LOCATION_LEFT,
	"AltRight": KEY_LOCATION_RIGHT,
}

const _MOUSE_BUTTONS: Dictionary = {
	"Mouse0": MOUSE_BUTTON_LEFT,
	"Mouse1": MOUSE_BUTTON_MIDDLE,
	"Mouse2": MOUSE_BUTTON_RIGHT,
	"Mouse3": MOUSE_BUTTON_XBUTTON1,
	"Mouse4": MOUSE_BUTTON_XBUTTON2,
}


static func _to_string_array(source: Variant, fallback: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if source is Array or source is PackedStringArray:
		for item: Variant in source:
			if item is String:
				out.append(item as String)
	if out.is_empty():
		for item: String in fallback:
			out.append(item)
	return out


static func _clone(bindings: Dictionary) -> Dictionary:
	var defaults: Dictionary = InputActions.default_bindings()
	var out: Dictionary = {}
	for action: StringName in InputActions.ALL:
		var default_codes: Array[String] = defaults[action]
		var source: Variant = bindings.get(action, null)
		out[action] = _to_string_array(source, default_codes)
	return out


static func _is_escape_event(ev: InputEvent) -> bool:
	return ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_ESCAPE


static func _normalize_valid_code(action: StringName, code: String) -> Dictionary:
	if not InputActions.ALL.has(action):
		return {"error": "Unknown action"}
	var normalized: String = code.strip_edges()
	if normalized.is_empty():
		return {"error": "Binding code must be a non-empty string"}
	var ev: InputEvent = code_to_event(normalized)
	if ev == null:
		return {"error": "Unsupported binding code: %s" % normalized}
	if action == InputActions.PAUSE or _is_escape_event(ev):
		return {"error": "Escape is reserved for pause"}
	return {"code": normalized}


static func rebind(bindings: Dictionary, action: StringName, code: String) -> Dictionary:
	var check: Dictionary = _normalize_valid_code(action, code)
	if check.has("error"):
		return check
	var normalized: String = check["code"]
	var next: Dictionary = _clone(bindings)

	for other: StringName in InputActions.ALL:
		if other != action and (next[other] as Array[String]).has(normalized):
			return {"conflict": other}

	var single: Array[String] = [normalized]
	next[action] = single
	return {"bindings": next}


static func swap(bindings: Dictionary, action: StringName, code: String, other: StringName) -> Dictionary:
	var check_a: Dictionary = _normalize_valid_code(action, code)
	if check_a.has("error"):
		return check_a
	var normalized: String = check_a["code"]

	var check_b: Dictionary = _normalize_valid_code(other, normalized)
	if check_b.has("error"):
		return check_b
	if other == action:
		return {"error": "Cannot swap an action with itself"}

	var next: Dictionary = _clone(bindings)
	var other_codes: Array[String] = next[other]
	if not other_codes.has(normalized):
		return {"error": "Target action is not bound to %s" % normalized}

	var prev: Array[String] = []
	for c: String in (next[action] as Array[String]):
		if c != normalized:
			prev.append(c)

	var updated_other: Array[String] = []
	for c: String in other_codes:
		if c != normalized and not updated_other.has(c):
			updated_other.append(c)
	for c: String in prev:
		if not updated_other.has(c):
			updated_other.append(c)

	var single: Array[String] = [normalized]
	next[action] = single
	next[other] = updated_other
	return {"bindings": next}


static func _parse_saved_codes(value: Variant) -> Array[String]:
	var cleaned: Array[String] = []
	if not (value is Array or value is PackedStringArray):
		return cleaned
	for item: Variant in value:
		if not (item is String):
			return []
		var trimmed: String = (item as String).strip_edges()
		if trimmed.is_empty():
			return []
		var ev: InputEvent = code_to_event(trimmed)
		if ev == null or _is_escape_event(ev):
			return []
		if not cleaned.has(trimmed):
			cleaned.append(trimmed)
	return cleaned


static func serialize(bindings: Dictionary) -> String:
	var cfg := ConfigFile.new()
	var safe: Dictionary = _clone(bindings)
	for action: StringName in InputActions.ALL:
		cfg.set_value(SECTION, String(action), safe[action])
	return cfg.encode_to_text()


static func deserialize(raw: String) -> Dictionary:
	var defaults: Dictionary = InputActions.default_bindings()
	var result: Dictionary = _clone(defaults)
	if raw.strip_edges().is_empty() or raw.length() > _MAX_CONFIG_BYTES:
		return result
	# Guard ConfigFile's VariantParser against embedded Object/Resource instantiation.
	if raw.containsn("Object") or raw.containsn("Resource"):
		return result

	var cfg := ConfigFile.new()
	if cfg.parse(raw) != OK or not cfg.has_section(SECTION):
		return result

	var overridden: Dictionary = {}
	for action: StringName in InputActions.ALL:
		if action == InputActions.PAUSE:
			continue
		var key_name: String = String(action)
		if not cfg.has_section_key(SECTION, key_name):
			continue
		var codes: Array[String] = _parse_saved_codes(cfg.get_value(SECTION, key_name))
		if not codes.is_empty():
			result[action] = codes
			overridden[action] = true

	# Revert any saved override colliding with an unsaved default or earlier action.
	var changed: bool = true
	while changed:
		changed = false
		var owner: Dictionary = {}
		for action: StringName in InputActions.ALL:
			for code: String in (result[action] as Array[String]):
				if not owner.has(code):
					owner[code] = action
					continue
				var existing: StringName = owner[code]
				var to_revert: StringName = action if overridden.has(action) else existing
				result[to_revert] = _to_string_array(defaults[to_revert], defaults[to_revert])
				overridden.erase(to_revert)
				changed = true
				break
			if changed:
				break

	return result


static func load_from_disk(path: String = CONFIG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _clone(InputActions.default_bindings())
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _clone(InputActions.default_bindings())
	if file.get_length() > _MAX_CONFIG_BYTES:
		file.close()
		return _clone(InputActions.default_bindings())
	var text: String = file.get_as_text()
	file.close()
	return deserialize(text)


static func save_to_disk(bindings: Dictionary, path: String = CONFIG_PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(serialize(bindings))
	file.close()
	return OK


static func code_to_event(code: String) -> InputEvent:
	if _MOUSE_BUTTONS.has(code):
		var mouse_ev := InputEventMouseButton.new()
		mouse_ev.button_index = _MOUSE_BUTTONS[code] as MouseButton
		return mouse_ev

	if _SPECIAL_KEYS.has(code):
		var special_ev := InputEventKey.new()
		special_ev.physical_keycode = _SPECIAL_KEYS[code] as Key
		if _KEY_LOCATIONS.has(code):
			special_ev.location = _KEY_LOCATIONS[code] as KeyLocation
		return special_ev

	if code.length() == 4 and code.begins_with("Key"):
		var ch: int = code.unicode_at(3)
		if ch >= 65 and ch <= 90:
			var letter_ev := InputEventKey.new()
			letter_ev.physical_keycode = (KEY_A + (ch - 65)) as Key
			return letter_ev
		return null

	if code.length() == 6 and code.begins_with("Digit"):
		var d: int = code.unicode_at(5)
		if d >= 48 and d <= 57:
			var digit_ev := InputEventKey.new()
			digit_ev.physical_keycode = (KEY_0 + (d - 48)) as Key
			return digit_ev
		return null

	if code.begins_with("F") and (code.length() == 2 or code.length() == 3):
		var num_str: String = code.substr(1)
		if num_str.is_valid_int() and not num_str.begins_with("0") and not num_str.begins_with("+") and not num_str.begins_with("-"):
			var f_num: int = int(num_str)
			if f_num >= 1 and f_num <= 12:
				var f_ev := InputEventKey.new()
				f_ev.physical_keycode = (KEY_F1 + (f_num - 1)) as Key
				return f_ev

	return null


static func event_to_code(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		var mb: MouseButton = (ev as InputEventMouseButton).button_index
		for code: String in _MOUSE_BUTTONS:
			if (_MOUSE_BUTTONS[code] as MouseButton) == mb:
				return code
		return ""

	if ev is InputEventKey:
		var key_ev: InputEventKey = ev as InputEventKey
		var keycode: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
		if keycode == KEY_SHIFT:
			return "ShiftRight" if key_ev.location == KEY_LOCATION_RIGHT else "ShiftLeft"
		if keycode == KEY_CTRL:
			return "ControlRight" if key_ev.location == KEY_LOCATION_RIGHT else "ControlLeft"
		if keycode == KEY_ALT:
			return "AltRight" if key_ev.location == KEY_LOCATION_RIGHT else "AltLeft"
		for code: String in _SPECIAL_KEYS:
			if (_SPECIAL_KEYS[code] as Key) == keycode:
				return code
		if keycode >= KEY_A and keycode <= KEY_Z:
			return "Key%s" % String.chr(65 + (int(keycode) - int(KEY_A)))
		if keycode >= KEY_0 and keycode <= KEY_9:
			return "Digit%s" % String.chr(48 + (int(keycode) - int(KEY_0)))
		if keycode >= KEY_F1 and keycode <= KEY_F12:
			return "F%d" % (1 + (int(keycode) - int(KEY_F1)))
	return ""


static func code_to_label(code: String) -> String:
	match code:
		"Mouse0":
			return "Left click"
		"Mouse1":
			return "Middle click"
		"Mouse2":
			return "Right click"
		"Mouse3":
			return "Mouse 4"
		"Mouse4":
			return "Mouse 5"
		"ShiftLeft":
			return "Left Shift"
		"ShiftRight":
			return "Right Shift"
		"ControlLeft":
			return "Left Ctrl"
		"ControlRight":
			return "Right Ctrl"
		"AltLeft":
			return "Left Alt"
		"AltRight":
			return "Right Alt"
		"Escape":
			return "Esc"
		"ArrowUp":
			return "Up"
		"ArrowDown":
			return "Down"
		"ArrowLeft":
			return "Left"
		"ArrowRight":
			return "Right"
		_:
			if code.length() == 4 and code.begins_with("Key"):
				return code.substr(3)
			if code.length() == 6 and code.begins_with("Digit"):
				return code.substr(5)
			return code


static func action_label(bindings: Dictionary, action: StringName) -> String:
	var codes: Variant = bindings.get(action, [])
	if not (codes is Array):
		return ""
	var labels: PackedStringArray = PackedStringArray()
	for code: Variant in codes:
		labels.append(code_to_label(String(code)))
	return " / ".join(labels)


static func short_key(label: String) -> String:
	var primary: String = label.split(" / ")[0].strip_edges()
	match primary.to_lower():
		"left click":
			return "LMB"
		"right click":
			return "RMB"
		"middle click":
			return "MMB"
		"mouse 4":
			return "M4"
		"mouse 5":
			return "M5"
		"left shift":
			return "Shift"
		"right shift":
			return "RShift"
		"left ctrl":
			return "LCtrl"
		"right ctrl":
			return "RCtrl"
		"left alt":
			return "LAlt"
		"right alt":
			return "RAlt"
		_:
			return primary.substr(0, 6) if primary.length() > 6 else primary


static func apply_to_input_map(bindings: Dictionary) -> void:
	var safe: Dictionary = _clone(bindings)
	for action: StringName in InputActions.ALL:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for code: String in (safe[action] as Array[String]):
			var ev: InputEvent = code_to_event(code)
			if ev != null:
				InputMap.action_add_event(action, ev)


static func release_all_actions() -> void:
	for action: StringName in InputActions.ALL:
		if InputMap.has_action(action):
			Input.action_release(action)
