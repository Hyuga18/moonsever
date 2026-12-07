class_name Reactions
extends RefCounted

# Element status & reaction rules (MS-28 Batch A).
# One mark per target; reactions consume the mark and never chain.

const STATUS_FROZEN: StringName = &"frozen"

const REACT_NONE: StringName = &""
const REACT_ECLIPSE: StringName = &"eclipse"
const REACT_STEAM: StringName = &"steam_burst"
const REACT_PLASMA: StringName = &"plasma"
const REACT_SHATTER: StringName = &"shatter"


static func apply_ember_mark(marks: Dictionary, target_id: int, now: float) -> void:
	if not is_finite(now):
		return
	var immune_until: float = _read_immune(marks, target_id, now)
	marks[target_id] = {
		"element": Arsenal.STYLE_EMBER,
		"expires": now + Tuning.EMBER_F1_MARK_TIME,
		"chill_stacks": 0,
		"freeze_until": -1.0,
		"immune_until": immune_until,
	}


static func eclipse(marks: Dictionary, target_id: int, now: float, base_dmg: float) -> float:
	if not is_finite(now) or not marks.has(target_id):
		return base_dmg
	var st: StringName = status_of(marks, target_id, now)
	_consume_mark(marks, target_id, now)
	if st == &"":
		return base_dmg
	return base_dmg * Tuning.ECLIPSE_MULT


static func status_of(marks: Dictionary, target_id: int, now: float) -> StringName:
	if not is_finite(now) or not marks.has(target_id):
		return &""
	var raw: Variant = marks[target_id]
	if raw is float or raw is int:
		return Arsenal.STYLE_EMBER if now <= float(raw) else &""
	if not (raw is Dictionary):
		return &""
	var entry: Dictionary = raw as Dictionary
	var freeze_until: float = float(entry.get("freeze_until", -1.0))
	if is_finite(freeze_until) and now < freeze_until:
		return STATUS_FROZEN
	var elem: StringName = entry.get("element", &"") as StringName
	var expires: float = float(entry.get("expires", -1.0))
	if elem != &"" and elem != STATUS_FROZEN and is_finite(expires) and now <= expires:
		return elem
	return &""


static func is_frozen(marks: Dictionary, target_id: int, now: float) -> bool:
	return status_of(marks, target_id, now) == STATUS_FROZEN


static func time_scale(marks: Dictionary, target_id: int, now: float) -> float:
	var st: StringName = status_of(marks, target_id, now)
	if st == STATUS_FROZEN:
		return 0.0
	if st == Arsenal.STYLE_FROST:
		return Tuning.FROST_CHILL_SCALE
	return 1.0


static func resolve_hit(
	marks: Dictionary,
	target_id: int,
	element: StringName,
	now: float,
	freeze_duration: float = Tuning.FROST_FREEZE_TIME,
	allow_reaction: bool = true,
) -> Dictionary:
	if not is_finite(now) or element == &"":
		return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}

	var prev_status: StringName = status_of(marks, target_id, now)
	var prev_immune: float = _read_immune(marks, target_id, now)
	var prev_chill: int = _read_chill(marks, target_id, prev_status)

	if allow_reaction and prev_status != &"":
		if element == Arsenal.STYLE_MOON:
			_consume_mark(marks, target_id, now)
			return {"reaction": REACT_ECLIPSE, "mult": Tuning.ECLIPSE_MULT, "froze": false}
		if element == Arsenal.STYLE_EMBER:
			if prev_status == Arsenal.STYLE_FROST or prev_status == STATUS_FROZEN:
				_consume_mark(marks, target_id, now)
				return {"reaction": REACT_STEAM, "mult": 1.0, "froze": false}
			if prev_status == Arsenal.STYLE_STORM:
				_consume_mark(marks, target_id, now)
				return {"reaction": REACT_PLASMA, "mult": 1.0, "froze": false}
		elif element == Arsenal.STYLE_FROST:
			if prev_status == Arsenal.STYLE_EMBER:
				_consume_mark(marks, target_id, now)
				return {"reaction": REACT_STEAM, "mult": 1.0, "froze": false}
		elif element == Arsenal.STYLE_STORM:
			if prev_status == Arsenal.STYLE_EMBER:
				_consume_mark(marks, target_id, now)
				return {"reaction": REACT_PLASMA, "mult": 1.0, "froze": false}
			if prev_status == STATUS_FROZEN:
				_consume_mark(marks, target_id, now)
				return {"reaction": REACT_SHATTER, "mult": Tuning.SHATTER_MULT, "froze": false}

	# No reaction: apply or refresh element status (never silently thaw a Frozen target).
	if element == Arsenal.STYLE_EMBER:
		if prev_status == STATUS_FROZEN:
			return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}
		marks[target_id] = {
			"element": Arsenal.STYLE_EMBER,
			"expires": now + Tuning.EMBER_F1_MARK_TIME,
			"chill_stacks": 0,
			"freeze_until": -1.0,
			"immune_until": prev_immune,
		}
		return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}

	if element == Arsenal.STYLE_STORM:
		if prev_status == STATUS_FROZEN:
			return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}
		marks[target_id] = {
			"element": Arsenal.STYLE_STORM,
			"expires": now + Tuning.STORM_CHARGE_TIME,
			"chill_stacks": 0,
			"freeze_until": -1.0,
			"immune_until": prev_immune,
		}
		return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}

	if element == Arsenal.STYLE_FROST:
		if prev_status == STATUS_FROZEN:
			return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}
		var stacks: int = prev_chill + 1
		var safe_freeze: float = freeze_duration if is_finite(freeze_duration) else 0.0
		if safe_freeze > 0.0 and stacks >= Tuning.FROST_FREEZE_STACKS and now >= prev_immune:
			var freeze_end: float = now + safe_freeze
			marks[target_id] = {
				"element": STATUS_FROZEN,
				"expires": freeze_end,
				"chill_stacks": 0,
				"freeze_until": freeze_end,
				"immune_until": freeze_end + Tuning.FROST_REFREEZE_IMMUNE,
			}
			return {"reaction": REACT_NONE, "mult": 1.0, "froze": true}
		marks[target_id] = {
			"element": Arsenal.STYLE_FROST,
			"expires": now + Tuning.FROST_CHILL_TIME,
			"chill_stacks": stacks,
			"freeze_until": -1.0,
			"immune_until": prev_immune,
		}
		return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}

	return {"reaction": REACT_NONE, "mult": 1.0, "froze": false}


static func chain_targets(
	origin_xz: Vector2,
	candidates: Array[Dictionary],
	exclude_id: int,
	max_count: int,
	radius: float,
) -> Array[int]:
	var out: Array[int] = []
	if not origin_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or max_count <= 0:
		return out
	var r_sq: float = radius * radius
	var matches: Array[Dictionary] = []
	for cand: Dictionary in candidates:
		var cid: int = int(cand.get("id", -1))
		if cid == exclude_id or cid == -1:
			continue
		var pos_v: Variant = cand.get("pos", Vector2.ZERO)
		if not (pos_v is Vector2):
			continue
		var pos: Vector2 = pos_v as Vector2
		if not pos.is_finite():
			continue
		var d_sq: float = origin_xz.distance_squared_to(pos)
		if d_sq <= r_sq:
			matches.append({"id": cid, "d_sq": d_sq})
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["d_sq"])
		var db: float = float(b["d_sq"])
		if da != db:
			return da < db
		return int(a["id"]) < int(b["id"])
	)
	var limit: int = mini(max_count, matches.size())
	for i: int in range(limit):
		out.append(int(matches[i]["id"]))
	return out


static func prune_expired(marks: Dictionary, now: float) -> void:
	if not is_finite(now):
		return
	var stale: Array = []
	for key: Variant in marks.keys():
		var raw: Variant = marks[key]
		if raw is float or raw is int:
			if now > float(raw):
				stale.append(key)
		elif raw is Dictionary:
			var entry: Dictionary = raw as Dictionary
			var exp_t: float = float(entry.get("expires", -1.0))
			var frz_t: float = float(entry.get("freeze_until", -1.0))
			var imm_t: float = float(entry.get("immune_until", -1.0))
			if now > exp_t and now >= frz_t and now >= imm_t:
				stale.append(key)
	for key: Variant in stale:
		marks.erase(key)


static func _read_immune(marks: Dictionary, target_id: int, now: float) -> float:
	if not marks.has(target_id):
		return -1.0
	var raw: Variant = marks[target_id]
	if not (raw is Dictionary):
		return -1.0
	var imm: float = float((raw as Dictionary).get("immune_until", -1.0))
	return imm if (is_finite(imm) and now < imm) else -1.0


static func _read_chill(marks: Dictionary, target_id: int, current_status: StringName) -> int:
	if current_status != Arsenal.STYLE_FROST or not marks.has(target_id):
		return 0
	var raw: Variant = marks[target_id]
	if not (raw is Dictionary):
		return 0
	return maxi(0, int((raw as Dictionary).get("chill_stacks", 0)))


static func _consume_mark(marks: Dictionary, target_id: int, now: float) -> void:
	var imm: float = _read_immune(marks, target_id, now)
	if imm > now:
		marks[target_id] = {
			"element": &"",
			"expires": -1.0,
			"chill_stacks": 0,
			"freeze_until": -1.0,
			"immune_until": imm,
		}
	else:
		marks.erase(target_id)
