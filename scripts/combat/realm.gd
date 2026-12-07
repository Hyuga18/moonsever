class_name RealmState
extends RefCounted

const CLASH_IDLE: StringName = &"idle"
const CLASH_PROMPT: StringName = &"prompt"
const CLASH_BAR: StringName = &"bar"
const CLASH_WON: StringName = &"won"
const CLASH_LOST: StringName = &"lost"

const _FEEDBACK_DURATION: float = 1.8

var meter: float = 0.0
var active_style: StringName = &""
var active_left: float = 0.0
var center_xz: Vector2 = Vector2.ZERO
var tick_accum: float = 0.0

var clash_state: StringName = CLASH_IDLE
var clash_timer: float = 0.0
var clash_cursor: float = 0.0
var clash_dir: float = 1.0
var clash_last_result: StringName = &""
var clash_feedback_left: float = 0.0


func reset() -> void:
	meter = 0.0
	active_style = &""
	active_left = 0.0
	center_xz = Vector2.ZERO
	tick_accum = 0.0
	clash_state = CLASH_IDLE
	clash_timer = 0.0
	clash_cursor = 0.0
	clash_dir = 1.0
	clash_last_result = &""
	clash_feedback_left = 0.0


func is_active() -> bool:
	return active_left > 0.0 and active_style != &""


func is_clash_in_progress() -> bool:
	return clash_state == CLASH_PROMPT or clash_state == CLASH_BAR


func can_activate() -> bool:
	return meter >= Tuning.REALM_METER_MAX and not is_active() and not is_clash_in_progress()


func add_charge(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	if is_active() or is_clash_in_progress():
		return
	meter = clampf(meter + amount, 0.0, Tuning.REALM_METER_MAX)


func fill() -> void:
	meter = Tuning.REALM_METER_MAX


func activate(style: StringName, pos_xz: Vector2) -> bool:
	if not can_activate():
		return false
	if not Arsenal.is_implemented(style):
		return false
	if not pos_xz.is_finite():
		return false
	meter = 0.0
	active_style = style
	active_left = Tuning.REALM_DURATION
	center_xz = pos_xz
	tick_accum = 0.0
	return true


func end_active() -> void:
	active_style = &""
	active_left = 0.0
	tick_accum = 0.0


func tick(dt: float) -> int:
	if not is_finite(dt) or dt <= 0.0:
		return 0
	if clash_feedback_left > 0.0:
		clash_feedback_left = maxf(0.0, clash_feedback_left - dt)
		if clash_feedback_left <= 0.0:
			clash_last_result = &""
	if not is_active():
		return 0
	var step_dt: float = minf(dt, active_left)
	active_left = maxf(0.0, active_left - dt)
	var ticks: int = 0
	var interval: float = _tick_interval(active_style)
	if interval > 0.0:
		tick_accum += step_dt
		while tick_accum >= interval:
			tick_accum -= interval
			ticks += 1
	if active_left <= 0.0:
		end_active()
	return ticks


static func _tick_interval(style: StringName) -> float:
	match style:
		Arsenal.STYLE_EMBER:
			return Tuning.REALM_EMBER_TICK
		Arsenal.STYLE_STORM:
			return Tuning.REALM_STORM_TICK
		Arsenal.STYLE_FROST:
			return Tuning.REALM_FROST_TICK
		_:
			return 0.0


func is_inside(pos_xz: Vector2) -> bool:
	if not is_active() or not pos_xz.is_finite():
		return false
	var r_sq: float = Tuning.REALM_RADIUS * Tuning.REALM_RADIUS
	return pos_xz.distance_squared_to(center_xz) <= r_sq


func is_in_ember_zone(pos_xz: Vector2) -> bool:
	return active_style == Arsenal.STYLE_EMBER and is_inside(pos_xz)


func enemy_time_scale(pos_xz: Vector2) -> float:
	if active_style == Arsenal.STYLE_MOON and is_inside(pos_xz):
		return Tuning.REALM_MOON_SLOW_SCALE
	return 1.0


func begin_clash() -> bool:
	end_active()
	if meter >= Tuning.REALM_METER_MAX:
		clash_state = CLASH_PROMPT
		clash_timer = Tuning.CLASH_PROMPT_TIME
		clash_cursor = 0.0
		clash_dir = 1.0
		clash_last_result = &""
		clash_feedback_left = 0.0
		return true
	clash_state = CLASH_LOST
	clash_timer = 0.0
	clash_last_result = CLASH_LOST
	clash_feedback_left = _FEEDBACK_DURATION
	return false


func press_clash() -> StringName:
	if clash_state == CLASH_PROMPT:
		meter = 0.0
		clash_state = CLASH_BAR
		clash_timer = Tuning.CLASH_BAR_TIME
		clash_cursor = 0.0
		clash_dir = 1.0
		return CLASH_BAR
	if clash_state == CLASH_BAR:
		var won: bool = is_sweet_spot(clash_cursor)
		clash_state = CLASH_WON if won else CLASH_LOST
		clash_timer = 0.0
		clash_last_result = clash_state
		clash_feedback_left = _FEEDBACK_DURATION
		return clash_state
	return &""


func tick_clash(unscaled_dt: float) -> StringName:
	if not is_finite(unscaled_dt) or unscaled_dt <= 0.0:
		return &""
	if clash_state == CLASH_PROMPT:
		clash_timer = maxf(0.0, clash_timer - unscaled_dt)
		if clash_timer <= 0.0:
			clash_state = CLASH_LOST
			clash_last_result = CLASH_LOST
			clash_feedback_left = _FEEDBACK_DURATION
			return CLASH_LOST
		return &""
	if clash_state == CLASH_BAR:
		var phase: float = clash_cursor if clash_dir > 0.0 else (2.0 - clash_cursor)
		var span: float = fposmod(phase + Tuning.CLASH_CURSOR_SPEED * unscaled_dt, 2.0)
		if span <= 1.0:
			clash_cursor = span
			clash_dir = 1.0
		else:
			clash_cursor = 2.0 - span
			clash_dir = -1.0
		clash_timer = maxf(0.0, clash_timer - unscaled_dt)
		if clash_timer <= 0.0:
			clash_state = CLASH_LOST
			clash_last_result = CLASH_LOST
			clash_feedback_left = _FEEDBACK_DURATION
			return CLASH_LOST
	return &""


static func is_sweet_spot(cursor: float) -> bool:
	return is_finite(cursor) and cursor >= Tuning.CLASH_SWEET_MIN and cursor <= Tuning.CLASH_SWEET_MAX
