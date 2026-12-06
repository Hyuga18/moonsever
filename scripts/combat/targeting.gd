class_name Targeting
extends RefCounted


static func in_arc(
	origin: Vector2,
	facing: Vector2,
	target: Vector2,
	attack_range: float,
	arc_deg: float,
) -> bool:
	if (
		not is_finite(attack_range)
		or attack_range < 0.0
		or not is_finite(arc_deg)
		or arc_deg <= 0.0
	):
		return false
	var delta: Vector2 = target - origin
	var dist_sq: float = delta.length_squared()
	if not (dist_sq <= attack_range * attack_range):
		return false
	if arc_deg >= 360.0 or dist_sq == 0.0:
		return true

	var facing_len: float = facing.length()
	if not is_finite(facing_len) or facing_len == 0.0:
		return false

	var cos_angle: float = delta.dot(facing) / (sqrt(dist_sq) * facing_len)
	var cos_half_arc: float = cos(deg_to_rad(arc_deg) * 0.5)
	return cos_angle >= cos_half_arc - 1e-9


static func soft_target(
	origin: Vector2,
	facing: Vector2,
	targets: Array[Dictionary],
	attack_range: float,
) -> int:
	var best_id: int = -1
	var best_dist_sq: float = INF

	for target: Dictionary in targets:
		var pos: Vector2 = target["pos"]
		if not in_arc(origin, facing, pos, attack_range, Tuning.SOFT_TARGET_ARC_DEG):
			continue
		var dist_sq: float = (pos - origin).length_squared()
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_id = int(target["id"])

	return best_id
