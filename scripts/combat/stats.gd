class_name CombatStats
extends RefCounted

var hp: float
var max_hp: float
var spirit: float
var max_spirit: float = Tuning.SPIRIT_MAX
var infinite_spirit: bool = false
var god_mode: bool = false


func _init(
	p_hp: float = Tuning.PLAYER_HP,
	p_max_hp: float = -1.0,
	p_spirit: float = Tuning.SPIRIT_START,
	p_max_spirit: float = Tuning.SPIRIT_MAX,
) -> void:
	hp = p_hp
	max_hp = p_hp if p_max_hp < 0.0 else p_max_hp
	spirit = p_spirit
	max_spirit = maxf(1.0, p_max_spirit)


func spend(cost: float) -> bool:
	if not is_finite(cost) or cost < 0.0:
		return false
	if infinite_spirit:
		return true
	if not is_finite(spirit) or spirit < cost:
		return false
	spirit -= cost
	return true


func gain_spirit(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0 or not is_finite(spirit):
		return
	spirit = minf(max_spirit, spirit + amount)


func damage(amount: float) -> bool:
	if god_mode:
		return false
	if is_finite(amount) and amount > 0.0 and is_finite(hp):
		hp = maxf(0.0, hp - amount)
	return not is_finite(hp) or hp <= 0.0


static func is_resonance(t_since_swing: float, swing: float, window_mult: float = 1.0) -> bool:
	if not is_finite(t_since_swing) or not is_finite(swing) or swing <= 0.0:
		return false
	var mult: float = maxf(0.5, window_mult) if is_finite(window_mult) else 1.0
	var start: float = swing * Tuning.RESONANCE_WINDOW_START
	return t_since_swing >= start and t_since_swing <= start + Tuning.RESONANCE_WINDOW_LEN * mult


static func is_perfect_dodge(t_since_dodge: float) -> bool:
	return (
		is_finite(t_since_dodge)
		and t_since_dodge >= 0.0
		and t_since_dodge <= Tuning.PLAYER_PERFECT_DODGE_WINDOW
	)
