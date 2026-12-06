class_name Reactions
extends RefCounted


static func apply_ember_mark(marks: Dictionary, target_id: int, now: float) -> void:
	if not is_finite(now):
		return
	marks[target_id] = now + Tuning.EMBER_F1_MARK_TIME


static func eclipse(marks: Dictionary, target_id: int, now: float, base_dmg: float) -> float:
	if not is_finite(now) or not marks.has(target_id):
		return base_dmg
	var expiry: float = float(marks[target_id])
	marks.erase(target_id)
	if not (now <= expiry):
		return base_dmg
	return base_dmg * Tuning.ECLIPSE_MULT
