class_name InputActions
extends RefCounted

const MOVE_F: StringName = &"move_f"
const MOVE_B: StringName = &"move_b"
const MOVE_L: StringName = &"move_l"
const MOVE_R: StringName = &"move_r"
const JUMP: StringName = &"jump"
const DODGE: StringName = &"dodge"
const FORM1: StringName = &"form1"
const FORM2: StringName = &"form2"
const FORM3: StringName = &"form3"
const SWITCH_STYLE: StringName = &"switch_style"
const FLARE: StringName = &"flare"
const REALM: StringName = &"realm"
const LOCK_ON: StringName = &"lock_on"
const INTERACT: StringName = &"interact"
const MAP: StringName = &"map"
const PAUSE: StringName = &"pause"

const ALL: Array[StringName] = [
	MOVE_F,
	MOVE_B,
	MOVE_L,
	MOVE_R,
	JUMP,
	DODGE,
	FORM1,
	FORM2,
	FORM3,
	SWITCH_STYLE,
	FLARE,
	REALM,
	LOCK_ON,
	INTERACT,
	MAP,
	PAUSE,
]


const _DISPLAY_NAMES: Dictionary = {
	MOVE_F: "Move Forward",
	MOVE_B: "Move Back",
	MOVE_L: "Move Left",
	MOVE_R: "Move Right",
	JUMP: "Jump",
	DODGE: "Dodge",
	FORM1: "Form 1 (Quick)",
	FORM2: "Form 2 (Heavy / Guard)",
	FORM3: "Form 3 (Movement)",
	SWITCH_STYLE: "Switch Style",
	FLARE: "Lantern Flare",
	REALM: "Realm",
	LOCK_ON: "Lock-On",
	INTERACT: "Interact",
	MAP: "Map",
	PAUSE: "Pause",
}


static func display_name(action: StringName) -> String:
	return String(_DISPLAY_NAMES.get(action, String(action)))


static func _codes(items: Array[String]) -> Array[String]:
	return items


static func default_bindings() -> Dictionary:
	return {
		MOVE_F: _codes(["KeyW"]),
		MOVE_B: _codes(["KeyS"]),
		MOVE_L: _codes(["KeyA"]),
		MOVE_R: _codes(["KeyD"]),
		JUMP: _codes(["Space"]),
		DODGE: _codes(["ShiftLeft"]),
		FORM1: _codes(["Mouse0"]),
		FORM2: _codes(["Mouse2"]),
		FORM3: _codes(["KeyE"]),
		SWITCH_STYLE: _codes(["KeyQ"]),
		FLARE: _codes(["KeyR"]),
		REALM: _codes(["KeyX"]),
		LOCK_ON: _codes(["Mouse1", "Tab"]),
		INTERACT: _codes(["KeyF"]),
		MAP: _codes(["KeyM"]),
		PAUSE: _codes(["Escape"]),
	}
