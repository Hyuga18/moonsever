class_name Arsenal
extends RefCounted

const STYLE_EMBER: StringName = &"ember"
const STYLE_MOON: StringName = &"moon"
const STYLE_STORM: StringName = &"storm"
const STYLE_FROST: StringName = &"frost"

const IMPLEMENTED_STYLES: Array[StringName] = [
	STYLE_EMBER,
	STYLE_MOON,
	STYLE_STORM,
	STYLE_FROST,
]

const _STYLE_COLORS: Dictionary = {
	STYLE_EMBER: Color(0.96, 0.45, 0.16, 0.85),
	STYLE_MOON: Color(0.58, 0.78, 1.0, 0.85),
	STYLE_STORM: Color(0.76, 0.70, 1.0, 0.90),
	STYLE_FROST: Color(0.52, 0.90, 0.98, 0.88),
}

const _FORM_COSTS: Dictionary = {
	STYLE_EMBER: [0.0, Tuning.EMBER_F2_COST, Tuning.EMBER_F3_COST],
	STYLE_MOON: [0.0, 0.0, Tuning.MOON_F3_COST],
	STYLE_STORM: [0.0, Tuning.STORM_F2_COST, Tuning.STORM_F3_COST],
	STYLE_FROST: [0.0, Tuning.FROST_F2_COST, Tuning.FROST_F3_COST],
}

const _FORM_COOLDOWNS: Dictionary = {
	STYLE_EMBER: [0.0, Tuning.EMBER_F2_CD, Tuning.EMBER_F3_CD],
	STYLE_MOON: [0.0, 0.0, Tuning.MOON_F3_CD],
	STYLE_STORM: [0.0, Tuning.STORM_F2_CD, Tuning.STORM_F3_CD],
	STYLE_FROST: [0.0, Tuning.FROST_F2_CD, Tuning.FROST_F3_CD],
}


static func is_implemented(style: StringName) -> bool:
	return IMPLEMENTED_STYLES.has(style)


static func display_name(style: StringName) -> String:
	match style:
		STYLE_EMBER:
			return "Ember"
		STYLE_MOON:
			return "Moonlight"
		STYLE_STORM:
			return "Storm"
		STYLE_FROST:
			return "Frost"
		_:
			return String(style).capitalize()


static func style_color(style: StringName) -> Color:
	if _STYLE_COLORS.has(style):
		return _STYLE_COLORS[style] as Color
	return Color(0.75, 0.75, 0.85, 0.85)


static func form_names(style: StringName) -> Array[String]:
	match style:
		STYLE_EMBER:
			return ["Slash", "Fire Orb", "Flame Dash"]
		STYLE_MOON:
			return ["Crescent", "Guard", "Blink"]
		STYLE_STORM:
			return ["Lightning", "Tornado", "Thunder"]
		STYLE_FROST:
			return ["Frost Cut", "Ice Wall", "Ice Slide"]
		_:
			return ["Form 1", "Form 2", "Form 3"]


static func form1_swing(style: StringName) -> float:
	match style:
		STYLE_EMBER:
			return Tuning.EMBER_F1_SWING
		STYLE_MOON:
			return Tuning.MOON_F1_SWING
		STYLE_STORM:
			return Tuning.STORM_F1_SWING
		STYLE_FROST:
			return Tuning.FROST_F1_SWING
		_:
			return Tuning.EMBER_F1_SWING


static func roll_style_offer(
	seed_value: int,
	unlocked: Array[StringName],
	carried_styles: Array[StringName],
) -> StringName:
	var pool: Array[StringName] = []
	for st: StringName in IMPLEMENTED_STYLES:
		if unlocked.has(st) and not carried_styles.has(st):
			pool.append(st)
	if pool.is_empty():
		return &""
	var rng := SeededRng.new(seed_value ^ 0x571E3)
	var idx: int = clampi(int(floorf(rng.next_float() * float(pool.size()))), 0, pool.size() - 1)
	return pool[idx]

var active: StringName = STYLE_EMBER
var carried: Array[StringName] = [STYLE_EMBER, STYLE_MOON]
var zero_cooldowns: bool = false
var cost_mult: float = 1.0
var cooldown_mult: float = 1.0

var _ready_at: Dictionary = {}
var _last_switch: float = -100.0


func clear_cooldowns() -> void:
	_ready_at.clear()
	_last_switch = -100.0


func switch_style(now: float) -> bool:
	if not is_finite(now):
		return false
	if not zero_cooldowns and now - _last_switch < Tuning.SWITCH_CD:
		return false
	if not zero_cooldowns:
		_last_switch = now
	active = carried[1] if active == carried[0] else carried[0]
	return true


func replace_slot(slot: int, new_style: StringName) -> bool:
	if slot != 0 and slot != 1:
		return false
	if not is_implemented(new_style):
		return false
	if carried[0] == new_style or carried[1] == new_style:
		return false
	var was_active: bool = (active == carried[slot])
	carried[slot] = new_style
	if was_active:
		active = new_style
	return true


func set_carried(first: StringName, second: StringName) -> bool:
	if not is_implemented(first) or not is_implemented(second) or first == second:
		return false
	carried = [first, second]
	if active != first and active != second:
		active = first
	return true


func form_cost(style: StringName, form: int) -> float:
	var base: float = _lookup_form_value(_FORM_COSTS, style, form)
	var cm: float = clampf(cost_mult, 0.25, 2.0) if is_finite(cost_mult) else 1.0
	return base * cm


func form_cooldown(style: StringName, form: int) -> float:
	var base: float = _lookup_form_value(_FORM_COOLDOWNS, style, form)
	var dm: float = clampf(cooldown_mult, 0.25, 2.0) if is_finite(cooldown_mult) else 1.0
	return base * dm


static func _lookup_form_value(table: Dictionary, style: StringName, form: int) -> float:
	if form < 1 or form > 3 or not table.has(style):
		return 0.0
	var row: Array = table[style] as Array
	return float(row[form - 1])


func cooldown_left(form: int, now: float, style: StringName = &"") -> float:
	if zero_cooldowns or not is_finite(now):
		return 0.0
	var target_style: StringName = active if style == &"" else style
	var key: String = "%s:%d" % [String(target_style), form]
	if not _ready_at.has(key):
		return 0.0
	return maxf(0.0, float(_ready_at[key]) - now)


func try_form(form: int, now: float, stats: CombatStats) -> bool:
	if form < 1 or form > 3 or not is_finite(now) or stats == null:
		return false
	if cooldown_left(form, now) > 0.0:
		return false
	var cost: float = form_cost(active, form)
	if not stats.spend(cost):
		return false
	var cd: float = form_cooldown(active, form)
	if not zero_cooldowns and cd > 0.0:
		var key: String = "%s:%d" % [String(active), form]
		_ready_at[key] = now + cd
	return true


static func guard_result(t_since_press: float) -> StringName:
	if is_finite(t_since_press) and t_since_press >= 0.0 and t_since_press <= Tuning.MOON_GUARD_PARRY_WINDOW:
		return &"parry"
	return &"block"
