class_name Arsenal
extends RefCounted

const STYLE_EMBER: StringName = &"ember"
const STYLE_MOON: StringName = &"moon"

var active: StringName = STYLE_EMBER
var carried: Array[StringName] = [STYLE_EMBER, STYLE_MOON]
var zero_cooldowns: bool = false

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


func form_cost(style: StringName, form: int) -> float:
	if style == STYLE_EMBER:
		if form == 2:
			return Tuning.EMBER_F2_COST
		if form == 3:
			return Tuning.EMBER_F3_COST
		return 0.0
	if style == STYLE_MOON:
		if form == 3:
			return Tuning.MOON_F3_COST
		return 0.0
	return 0.0


func form_cooldown(style: StringName, form: int) -> float:
	if style == STYLE_EMBER:
		if form == 2:
			return Tuning.EMBER_F2_CD
		if form == 3:
			return Tuning.EMBER_F3_CD
		return 0.0
	if style == STYLE_MOON:
		if form == 3:
			return Tuning.MOON_F3_CD
		return 0.0
	return 0.0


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
