class_name SandboxState
extends RefCounted

# Session-only Sandbox/Practice toggles (MS-37). All flags default off so real
# Tuning values and standard runs stay unchanged.

const KEY_UNLIMITED_SPIRIT: StringName = &"unlimited_spirit"
const KEY_ZERO_COOLDOWNS: StringName = &"zero_cooldowns"
const KEY_UNLIMITED_FLARE: StringName = &"unlimited_flare"
const KEY_GOD_MODE: StringName = &"god_mode"
const KEY_FREEZE_CLOCK: StringName = &"freeze_clock"
const KEY_ALL_STYLES: StringName = &"all_styles"

const KEYS: Array[StringName] = [
	KEY_UNLIMITED_SPIRIT,
	KEY_ZERO_COOLDOWNS,
	KEY_UNLIMITED_FLARE,
	KEY_GOD_MODE,
	KEY_FREEZE_CLOCK,
	KEY_ALL_STYLES,
]

var unlimited_spirit: bool = false
var zero_cooldowns: bool = false
var unlimited_flare: bool = false
var god_mode: bool = false
var freeze_clock: bool = false
var all_styles: bool = false


static func display_label(key: StringName) -> String:
	match key:
		KEY_UNLIMITED_SPIRIT:
			return "Unlimited Spirit"
		KEY_ZERO_COOLDOWNS:
			return "Zero Cooldowns (Forms / Dodge / Switch)"
		KEY_UNLIMITED_FLARE:
			return "Unlimited Flare Charges"
		KEY_GOD_MODE:
			return "God Mode (No HP Loss)"
		KEY_FREEZE_CLOCK:
			return "Freeze Night Clock"
		KEY_ALL_STYLES:
			return "All Styles (Skip Monk Gating)"
		_:
			return String(key)


func is_any_active() -> bool:
	return unlimited_spirit or zero_cooldowns or unlimited_flare or god_mode or freeze_clock or all_styles


func are_all_active() -> bool:
	return unlimited_spirit and zero_cooldowns and unlimited_flare and god_mode and freeze_clock and all_styles


func set_all(enabled: bool) -> void:
	unlimited_spirit = enabled
	zero_cooldowns = enabled
	unlimited_flare = enabled
	god_mode = enabled
	freeze_clock = enabled
	all_styles = enabled


func set_flag(key: StringName, enabled: bool) -> bool:
	match key:
		KEY_UNLIMITED_SPIRIT:
			unlimited_spirit = enabled
		KEY_ZERO_COOLDOWNS:
			zero_cooldowns = enabled
		KEY_UNLIMITED_FLARE:
			unlimited_flare = enabled
		KEY_GOD_MODE:
			god_mode = enabled
		KEY_FREEZE_CLOCK:
			freeze_clock = enabled
		KEY_ALL_STYLES:
			all_styles = enabled
		_:
			return false
	return true


func get_flag(key: StringName) -> bool:
	match key:
		KEY_UNLIMITED_SPIRIT:
			return unlimited_spirit
		KEY_ZERO_COOLDOWNS:
			return zero_cooldowns
		KEY_UNLIMITED_FLARE:
			return unlimited_flare
		KEY_GOD_MODE:
			return god_mode
		KEY_FREEZE_CLOCK:
			return freeze_clock
		KEY_ALL_STYLES:
			return all_styles
		_:
			return false


func to_dict() -> Dictionary:
	return {
		KEY_UNLIMITED_SPIRIT: unlimited_spirit,
		KEY_ZERO_COOLDOWNS: zero_cooldowns,
		KEY_UNLIMITED_FLARE: unlimited_flare,
		KEY_GOD_MODE: god_mode,
		KEY_FREEZE_CLOCK: freeze_clock,
		KEY_ALL_STYLES: all_styles,
	}


func apply_to(
	stats: CombatStats,
	arsenal: Arsenal,
	lantern_rules: LanternRules,
	night: NightState,
) -> void:
	if stats != null:
		stats.infinite_spirit = unlimited_spirit
		stats.god_mode = god_mode
	if arsenal != null:
		arsenal.zero_cooldowns = zero_cooldowns
		if zero_cooldowns:
			arsenal.clear_cooldowns()
	if lantern_rules != null:
		lantern_rules.infinite_charges = unlimited_flare
	if night != null:
		night.clock_frozen = freeze_clock
