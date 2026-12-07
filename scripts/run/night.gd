class_name NightState
extends RefCounted

const OUTCOME_RUNNING: StringName = &"running"
const OUTCOME_WON: StringName = &"won"
const OUTCOME_LOST: StringName = &"lost"

var t: float = 0.0
var boss_awake: bool = false
var clock_frozen: bool = false
var outcome: StringName = OUTCOME_RUNNING


func reset() -> void:
	t = 0.0
	boss_awake = false
	clock_frozen = false
	outcome = OUTCOME_RUNNING


func wake_boss() -> void:
	if outcome == OUTCOME_RUNNING:
		boss_awake = true


func tick(dt: float) -> void:
	if outcome != OUTCOME_RUNNING or boss_awake or clock_frozen or not is_finite(dt) or dt <= 0.0:
		return
	t = minf(Tuning.NIGHT_LENGTH, t + dt)
	if t >= Tuning.NIGHT_BOSS_WAKE_AT:
		boss_awake = true


func t01() -> float:
	if not is_finite(t) or Tuning.NIGHT_LENGTH <= 0.0:
		return 0.0
	return clampf(t / Tuning.NIGHT_LENGTH, 0.0, 1.0)


func resolve(player_dead: bool, boss_defeated: bool) -> StringName:
	if outcome != OUTCOME_RUNNING:
		return outcome
	# Player wins same-tick death ties per the confirmed v0.1 spec.
	if boss_defeated:
		outcome = OUTCOME_WON
	elif player_dead:
		outcome = OUTCOME_LOST
	return outcome


static func format_seconds(seconds: float) -> String:
	var s: int = maxi(0, int(floorf(seconds))) if is_finite(seconds) else 0
	return "%02d:%02d" % [s / 60, s % 60]
