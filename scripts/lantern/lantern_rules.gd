class_name LanternRules
extends RefCounted

var charges: int
var infinite_charges: bool = false


func _init(p_charges: int = Tuning.LANTERN_FLARE_CHARGES) -> void:
	charges = maxi(0, p_charges)


static func in_light(player_pos: Vector2, point: Vector2, radius_mult: float = 1.0) -> bool:
	if not player_pos.is_finite() or not point.is_finite():
		return false
	var rm: float = clampf(radius_mult, 0.25, 2.0) if is_finite(radius_mult) else 1.0
	var r: float = Tuning.LANTERN_RADIUS * rm
	return player_pos.distance_squared_to(point) <= r * r


static func light_mult(player_pos: Vector2, point: Vector2, radius_mult: float = 1.0) -> float:
	return Tuning.LANTERN_IN_LIGHT_MULT if in_light(player_pos, point, radius_mult) else 1.0


static func light_mult_3d(player_pos: Vector3, point: Vector3, radius_mult: float = 1.0) -> float:
	return light_mult(Vector2(player_pos.x, player_pos.z), Vector2(point.x, point.z), radius_mult)


func flare(now: float = 0.0) -> bool:
	if not is_finite(now):
		return false
	if infinite_charges:
		return true
	if charges <= 0:
		return false
	charges -= 1
	return true


static func flare_hits(player_pos: Vector2, enemies: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not player_pos.is_finite():
		return out
	var radius_sq: float = Tuning.LANTERN_FLARE_RADIUS * Tuning.LANTERN_FLARE_RADIUS
	for enemy: Dictionary in enemies:
		if not enemy.has("id") or not enemy.has("pos"):
			continue
		var pos: Vector2 = enemy["pos"] as Vector2
		if not pos.is_finite():
			continue
		var delta: Vector2 = pos - player_pos
		var dist_sq: float = delta.length_squared()
		if dist_sq > radius_sq:
			continue
		var dir: Vector2 = delta.normalized() if dist_sq > 1e-8 else Vector2(0.0, -1.0)
		out.append({
			"id": int(enemy["id"]),
			"push": dir * Tuning.LANTERN_FLARE_PUSH,
			"blind": Tuning.LANTERN_BLIND_TIME,
		})
	return out
