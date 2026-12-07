class_name EnemyAI
extends RefCounted

const HUSK_IDLE: StringName = &"idle"
const HUSK_CHASE: StringName = &"chase"
const HUSK_GRAB: StringName = &"grab"
const HUSK_STAGGER: StringName = &"stagger"
const HUSK_DEAD: StringName = &"dead"

const WAILER_IDLE: StringName = &"idle"
const WAILER_REPOSITION: StringName = &"reposition"
const WAILER_CAST: StringName = &"cast"
const WAILER_BLIND: StringName = &"blind"
const WAILER_DEAD: StringName = &"dead"


static func husk_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == HUSK_DEAD:
		return HUSK_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return HUSK_DEAD
	if bool(ctx.get("staggered", false)):
		return HUSK_STAGGER

	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist):
		return HUSK_IDLE
	var dodging: bool = bool(ctx.get("player_dodging", false))
	var grab_ready: bool = bool(ctx.get("grab_ready", true))
	var grab_t: float = float(ctx.get("t", 0.0))

	match state:
		HUSK_STAGGER:
			return HUSK_CHASE if dist < Tuning.NESTS_WAKE_DIST else HUSK_IDLE
		HUSK_GRAB:
			if dodging or grab_t >= Tuning.HUSK_GRAB_TIME or dist > Tuning.HUSK_GRAB_RANGE * 1.5:
				return HUSK_CHASE
			return HUSK_GRAB
		HUSK_IDLE:
			return HUSK_CHASE if dist < Tuning.NESTS_WAKE_DIST else HUSK_IDLE
		HUSK_CHASE:
			if dist < Tuning.HUSK_GRAB_RANGE and not dodging and grab_ready:
				return HUSK_GRAB
			return HUSK_CHASE
		_:
			return HUSK_IDLE


static func wailer_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == WAILER_DEAD:
		return WAILER_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return WAILER_DEAD
	if bool(ctx.get("blinded", false)):
		return WAILER_BLIND

	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist):
		return WAILER_IDLE
	var in_light: bool = bool(ctx.get("in_light", false))
	var awake: bool = bool(ctx.get("awake", false))
	var cast_t: float = float(ctx.get("cast_t", 0.0))
	var cd_ready: bool = bool(ctx.get("cd_ready", true))

	if state == WAILER_CAST:
		if cast_t >= Tuning.WAILER_CAST_TIME:
			return WAILER_IDLE
		return WAILER_CAST

	if state == WAILER_IDLE and not awake and not in_light and dist >= Tuning.NESTS_WAKE_DIST:
		return WAILER_IDLE

	if in_light or dist < Tuning.WAILER_KEEP_MIN or dist > Tuning.WAILER_KEEP_MAX:
		return WAILER_REPOSITION

	if cd_ready:
		return WAILER_CAST
	return WAILER_IDLE


static func assign_husk_tokens(
	candidates: Array[Dictionary],
	current_holders: Array[int],
	max_tokens: int = Tuning.HUSK_MAX_ATTACK_TOKENS,
) -> Array[int]:
	var cap: int = maxi(0, max_tokens)
	var out: Array[int] = []
	if cap == 0 or candidates.is_empty():
		return out

	var eligible_by_id: Dictionary = {}
	var eligible_list: Array[Dictionary] = []
	for entry: Dictionary in candidates:
		if not bool(entry.get("eligible", false)) or not entry.has("id"):
			continue
		var dist: float = float(entry.get("dist", INF))
		if not is_finite(dist):
			continue
		var id: int = int(entry["id"])
		if eligible_by_id.has(id):
			continue
		var norm: Dictionary = {
			"id": id,
			"dist": dist,
			"grabbing": bool(entry.get("grabbing", false)),
		}
		eligible_by_id[id] = norm
		eligible_list.append(norm)

	# Keep grabbing holders first, then other still-eligible holders to avoid thrashing.
	for id: int in current_holders:
		if out.size() >= cap:
			break
		if eligible_by_id.has(id) and not out.has(id) and bool((eligible_by_id[id] as Dictionary)["grabbing"]):
			out.append(id)
	for id: int in current_holders:
		if out.size() >= cap:
			break
		if eligible_by_id.has(id) and not out.has(id):
			out.append(id)

	if out.size() >= cap:
		return out

	eligible_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["dist"])
		var db: float = float(b["dist"])
		if da != db:
			return da < db
		return int(a["id"]) < int(b["id"])
	)
	for item: Dictionary in eligible_list:
		if out.size() >= cap:
			break
		var id: int = int(item["id"])
		if not out.has(id):
			out.append(id)
	return out
