class_name YugureLayout
extends RefCounted

const FIELD_SIZE: float = 320.0
const FIELD_HALF: float = 160.0
const CHUNK_GRID: int = 4
const CHUNK_SIZE: float = 80.0
const CHUNK_ACTIVE_RADIUS: int = 1

const BOSS_SQUARE_CENTER := Vector2(0.0, 0.0)
const BOSS_SQUARE_RADIUS: float = 15.0
const DEFAULT_PLAYER_SPAWN := Vector2(0.0, 34.0)

const ISLAND_FARMHOUSE: StringName = &"farmhouse_cluster"
const ISLAND_GRAVEYARD: StringName = &"graveyard"
const ISLAND_POND_SHRINE: StringName = &"pond_shrine"
const ISLAND_BAMBOO: StringName = &"bamboo_grove"

const ISLAND_TYPES: Array[StringName] = [
	ISLAND_FARMHOUSE,
	ISLAND_GRAVEYARD,
	ISLAND_POND_SHRINE,
	ISLAND_BAMBOO,
]

# Six natural flat-ish clearing pads on the fixed terrain; each run seed places the 4 ruin islands across 4 of them.
const ISLAND_PADS: Array[Dictionary] = [
	{"center": Vector2(-88.0, 74.0), "y": 0.4, "radius": 13.0},
	{"center": Vector2(-96.0, -88.0), "y": 1.4, "radius": 13.0},
	{"center": Vector2(12.0, -96.0), "y": 0.2, "radius": 13.0},
	{"center": Vector2(106.0, -56.0), "y": 0.3, "radius": 13.0},
	{"center": Vector2(116.0, 76.0), "y": 0.1, "radius": 13.0},
	{"center": Vector2(-28.0, 104.0), "y": 0.0, "radius": 13.0},
]

const TERRACE_WATER_CENTER := Vector2(-53.0, -28.0)
const TERRACE_WATER_HALF := Vector2(10.0, 26.0)
const TERRACE_WATER_Y: float = -0.10
const POND_SHRINE_WATER_RADIUS: float = 10.5
const POND_SHRINE_WATER_OFFSET_Y: float = 0.14


static func river_center_x(z: float) -> float:
	return 62.0 + sin(z * 0.026) * 20.0


static func river_blend(x: float, z: float) -> float:
	var d_river: float = absf(x - river_center_x(z))
	return 1.0 - smoothstep(5.0, 26.0, d_river)


static func terrace_blend(x: float, z: float) -> float:
	var mx: float = smoothstep(-148.0, -130.0, x) * (1.0 - smoothstep(-44.0, -28.0, x))
	var mz: float = smoothstep(-78.0, -58.0, z) * (1.0 - smoothstep(6.0, 26.0, z))
	return mx * mz


static func height_at(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return 0.0
	var p := Vector2(x, z)
	var h: float = sin(x * 0.042) * cos(z * 0.038) * 1.65 + sin((x - z) * 0.025) * 0.85

	# Stepped western rice terraces (3 gentle shelves, lowest shelf holds shallow flooded paddy).
	var t_mask: float = terrace_blend(x, z)
	if t_mask > 0.001:
		var u: float = clampf((-x - 42.0) / 88.0, 0.0, 1.0)
		var step1: float = smoothstep(0.20, 0.40, u)
		var step2: float = smoothstep(0.56, 0.76, u)
		var terrace_h: float = -0.25 + step1 * 0.95 + step2 * 0.95
		h = lerpf(h, terrace_h, t_mask)

	# Winding eastern dry riverbed valley with gentle walkable/blinkable banks.
	var r_mask: float = river_blend(x, z)
	if r_mask > 0.001:
		h = lerpf(h, -1.05, r_mask)

	# Flatten the 6 fixed village clearing pads so seeded ruin islands always sit level.
	for pad: Dictionary in ISLAND_PADS:
		var pc: Vector2 = pad["center"] as Vector2
		var d_sq: float = p.distance_squared_to(pc)
		if d_sq < 784.0:
			var pad_t: float = 1.0 - smoothstep(11.5, 28.0, sqrt(d_sq))
			h = lerpf(h, float(pad["y"]), pad_t)

	# Central boss square stays flat at y = 0.0.
	var boss_d: float = p.distance_to(BOSS_SQUARE_CENTER)
	if boss_d < BOSS_SQUARE_RADIUS + 18.0:
		var boss_t: float = 1.0 - smoothstep(BOSS_SQUARE_RADIUS + 2.0, BOSS_SQUARE_RADIUS + 18.0, boss_d)
		h = lerpf(h, 0.0, boss_t)

	return h


static func chunk_of(pos_xz: Vector2) -> Vector2i:
	if not pos_xz.is_finite():
		return Vector2i(1, 1)
	var cx: int = clampi(int(floorf((pos_xz.x + FIELD_HALF) / CHUNK_SIZE)), 0, CHUNK_GRID - 1)
	var cz: int = clampi(int(floorf((pos_xz.y + FIELD_HALF) / CHUNK_SIZE)), 0, CHUNK_GRID - 1)
	return Vector2i(cx, cz)


static func chunk_bounds(coord: Vector2i) -> Rect2:
	var x0: float = -FIELD_HALF + float(coord.x) * CHUNK_SIZE
	var z0: float = -FIELD_HALF + float(coord.y) * CHUNK_SIZE
	return Rect2(Vector2(x0, z0), Vector2(CHUNK_SIZE, CHUNK_SIZE))


static func is_chunk_active_for(coord: Vector2i, center: Vector2i, keep_boss_square: bool = false) -> bool:
	var near_player: bool = maxi(absi(coord.x - center.x), absi(coord.y - center.y)) <= CHUNK_ACTIVE_RADIUS
	var in_boss: bool = keep_boss_square and (coord.x == 1 or coord.x == 2) and (coord.y == 1 or coord.y == 2)
	return near_player or in_boss


static func is_in_water(pos_xz: Vector2, water_zones: Array[Dictionary]) -> bool:
	if not pos_xz.is_finite():
		return false
	for zone: Dictionary in water_zones:
		var c: Vector2 = zone["center"] as Vector2
		if zone.has("radius"):
			var r: float = float(zone["radius"])
			if pos_xz.distance_squared_to(c) <= r * r:
				return true
		elif zone.has("half_size"):
			var hs: Vector2 = zone["half_size"] as Vector2
			if absf(pos_xz.x - c.x) <= hs.x and absf(pos_xz.y - c.y) <= hs.y:
				return true
	return false


static func water_speed_scale(pos_xz: Vector2, water_zones: Array[Dictionary]) -> float:
	return Tuning.WATER_SPEED_SCALE if is_in_water(pos_xz, water_zones) else 1.0


static func generate(seed_value: int) -> Dictionary:
	var rng := SeededRng.new(seed_value)

	# Shuffle the 6 clearing pads and place all 4 ruin island archetypes deterministically.
	var pad_indices: Array[int] = [0, 1, 2, 3, 4, 5]
	for i: int in range(pad_indices.size() - 1, 0, -1):
		var swap_idx: int = int(floorf(rng.next_float() * float(i + 1)))
		swap_idx = clampi(swap_idx, 0, i)
		var tmp: int = pad_indices[i]
		pad_indices[i] = pad_indices[swap_idx]
		pad_indices[swap_idx] = tmp

	var ruin_islands: Array[Dictionary] = []
	var water_zones: Array[Dictionary] = [
		{
			"kind": &"rice_terrace",
			"center": TERRACE_WATER_CENTER,
			"half_size": TERRACE_WATER_HALF,
			"surface_y": TERRACE_WATER_Y,
			"chunk": chunk_of(TERRACE_WATER_CENTER),
		},
	]

	for i: int in range(ISLAND_TYPES.size()):
		var pad: Dictionary = ISLAND_PADS[pad_indices[i]]
		var center: Vector2 = pad["center"] as Vector2
		var pad_y: float = float(pad["y"])
		var island_type: StringName = ISLAND_TYPES[i]
		var yaw: float = rng.next_float() * TAU
		var chunk_coord: Vector2i = chunk_of(center)
		ruin_islands.append({
			"type": island_type,
			"center": center,
			"radius": float(pad["radius"]),
			"pad_y": pad_y,
			"yaw": yaw,
			"chunk": chunk_coord,
		})
		if island_type == ISLAND_POND_SHRINE:
			water_zones.append({
				"kind": &"pond_shrine",
				"center": center,
				"radius": POND_SHRINE_WATER_RADIUS,
				"surface_y": pad_y + POND_SHRINE_WATER_OFFSET_Y,
				"chunk": chunk_coord,
			})

	# Place 4-6 Blight nests across angular sectors clear of boss square, spawn, ruin islands, and water.
	var span_nests: int = Tuning.NESTS_MAX - Tuning.NESTS_MIN + 1
	var nest_count: int = clampi(
		Tuning.NESTS_MIN + int(floorf(rng.next_float() * float(span_nests))),
		Tuning.NESTS_MIN,
		Tuning.NESTS_MAX,
	)
	var nest_points: Array[Vector2] = _compute_nests(rng, nest_count, ruin_islands, water_zones)

	# Derive a separate POI RNG stream so MS-22 islands and nests stay identical for any seed.
	var poi_rng := SeededRng.new(seed_value ^ 0x7A91E3)
	var shrine_span: int = Tuning.SHRINES_MAX - Tuning.SHRINES_MIN + 1
	var shrine_count: int = clampi(
		Tuning.SHRINES_MIN + int(floorf(poi_rng.next_float() * float(shrine_span))),
		Tuning.SHRINES_MIN,
		Tuning.SHRINES_MAX,
	)
	var shrines: Array[Dictionary] = _compute_shrines(poi_rng, shrine_count, ruin_islands, nest_points, water_zones)
	var survivor: Dictionary = _compute_survivor(poi_rng, ruin_islands, nest_points, shrines, water_zones)
	var teacher_note: Dictionary = _compute_teacher_note(poi_rng, ruin_islands, nest_points, shrines, survivor, water_zones)

	# Derive a third RNG stream for v0.4 Blights & Masked Elites so earlier MS-22/23/24 placements stay identical.
	var v04_rng := SeededRng.new(seed_value ^ 0x3C59B1)
	var v04: Dictionary = _compute_v04_encounters(v04_rng, seed_value, ruin_islands, nest_points, shrines, survivor, teacher_note, water_zones)

	return {
		"seed": seed_value,
		"boss_square": {"center": BOSS_SQUARE_CENTER, "radius": BOSS_SQUARE_RADIUS},
		"player_spawn": DEFAULT_PLAYER_SPAWN,
		"ruin_islands": ruin_islands,
		"nest_points": nest_points,
		"water_zones": water_zones,
		"shrines": shrines,
		"survivor": survivor,
		"teacher_note": teacher_note,
		"masked_elites": v04["masked_elites"],
		"mimic": v04["mimic"],
		"drowners": v04["drowners"],
		"wardens": v04["wardens"],
		"swarm_packs": v04["swarm_packs"],
	}


static func _compute_nests(
	rng: SeededRng,
	nest_count: int,
	ruin_islands: Array[Dictionary],
	water_zones: Array[Dictionary],
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var base_angle: float = rng.next_float() * TAU
	var sector_span: float = TAU / float(maxi(1, nest_count))
	var min_spawn_dist: float = Tuning.NESTS_WAKE_DIST + 8.0

	for i: int in range(nest_count):
		var chosen := Vector2.ZERO
		var found: bool = false
		for _attempt: int in range(36):
			var angle: float = base_angle + (float(i) + 0.12 + rng.next_float() * 0.76) * sector_span
			var radius: float = lerpf(54.0, 134.0, rng.next_float())
			var cand := Vector2(cos(angle) * radius, sin(angle) * radius)
			if _is_valid_nest_point(cand, min_spawn_dist, ruin_islands, water_zones, out):
				chosen = cand
				found = true
				break
		if not found:
			# Deterministic ring scan fallback guaranteeing every clearance invariant.
			for ring_step: int in range(24):
				var fallback_angle: float = base_angle + float(i) * sector_span + float(ring_step) * (TAU / 24.0)
				for r_cand: float in [74.0, 98.0, 122.0, 56.0]:
					var cand := Vector2(cos(fallback_angle) * r_cand, sin(fallback_angle) * r_cand)
					if _is_valid_nest_point(cand, min_spawn_dist, ruin_islands, water_zones, out):
						chosen = cand
						found = true
						break
				if found:
					break
		if found:
			out.append(chosen)
	return out


static func _is_valid_nest_point(
	cand: Vector2,
	min_spawn_dist: float,
	ruin_islands: Array[Dictionary],
	water_zones: Array[Dictionary],
	existing: Array[Vector2],
) -> bool:
	if absf(cand.x) > FIELD_HALF - 16.0 or absf(cand.y) > FIELD_HALF - 16.0:
		return false
	if cand.length() < BOSS_SQUARE_RADIUS + 26.0:
		return false
	if cand.distance_to(DEFAULT_PLAYER_SPAWN) < min_spawn_dist:
		return false
	if is_in_water(cand, water_zones):
		return false
	for isl: Dictionary in ruin_islands:
		var isl_center: Vector2 = isl["center"] as Vector2
		var isl_radius: float = float(isl["radius"])
		if cand.distance_to(isl_center) < isl_radius + 14.0:
			return false
	for prev: Vector2 in existing:
		if cand.distance_to(prev) < 32.0:
			return false
	return true


static func _compute_shrines(
	rng: SeededRng,
	shrine_count: int,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	water_zones: Array[Dictionary],
) -> Array[Dictionary]:
	var names: Array[String] = ["West Terrace Shrine", "Riverbank Ward Shrine", "North Meadow Shrine"]
	var out: Array[Dictionary] = []
	var placed_pts: Array[Vector2] = []
	var base_angle: float = rng.next_float() * TAU
	var sector_span: float = TAU / float(maxi(1, shrine_count))

	for i: int in range(shrine_count):
		var chosen := Vector2.ZERO
		var found: bool = false
		for _attempt: int in range(40):
			var ang: float = base_angle + (float(i) + 0.15 + rng.next_float() * 0.7) * sector_span
			var rad: float = lerpf(48.0, 126.0, rng.next_float())
			var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
			if _is_valid_poi_point(cand, 24.0, 22.0, 44.0, ruin_islands, nest_points, placed_pts, water_zones):
				chosen = cand
				found = true
				break
		if not found:
			for step: int in range(24):
				var ang: float = base_angle + float(i) * sector_span + float(step) * (TAU / 24.0)
				for rad: float in [62.0, 88.0, 114.0]:
					var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
					if _is_valid_poi_point(cand, 24.0, 18.0, 36.0, ruin_islands, nest_points, placed_pts, water_zones):
						chosen = cand
						found = true
						break
				if found:
					break
		if found:
			placed_pts.append(chosen)
			out.append({
				"id": StringName("shrine_%d" % i),
				"index": i,
				"name": names[i % names.size()],
				"center": chosen,
				"pad_y": height_at(chosen.x, chosen.y),
				"chunk": chunk_of(chosen),
				"safe_radius": Tuning.SHRINE_SAFE_RADIUS,
			})
	return out


static func _compute_survivor(
	rng: SeededRng,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	shrines: Array[Dictionary],
	water_zones: Array[Dictionary],
) -> Dictionary:
	var idx: int = clampi(int(floorf(rng.next_float() * float(ProgressStore.SURVIVORS.size()))), 0, ProgressStore.SURVIVORS.size() - 1)
	var meta: Dictionary = ProgressStore.SURVIVORS[idx]
	var avoid: Array[Vector2] = []
	for sh: Dictionary in shrines:
		avoid.append(sh["center"] as Vector2)
	var pos: Vector2 = _find_open_poi(rng, 58.0, 130.0, ruin_islands, nest_points, avoid, water_zones)
	return {
		"id": meta["id"],
		"name": meta["name"],
		"role": meta["role"],
		"dialogue": meta["dialogue"],
		"unlock": meta["unlock"],
		"center": pos,
		"pad_y": height_at(pos.x, pos.y),
		"chunk": chunk_of(pos),
	}


static func _compute_teacher_note(
	rng: SeededRng,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	shrines: Array[Dictionary],
	survivor: Dictionary,
	water_zones: Array[Dictionary],
) -> Dictionary:
	var idx: int = clampi(int(floorf(rng.next_float() * float(ProgressStore.TEACHER_NOTES.size()))), 0, ProgressStore.TEACHER_NOTES.size() - 1)
	var meta: Dictionary = ProgressStore.TEACHER_NOTES[idx]
	var avoid: Array[Vector2] = [survivor["center"] as Vector2]
	for sh: Dictionary in shrines:
		avoid.append(sh["center"] as Vector2)
	var pos: Vector2 = _find_open_poi(rng, 52.0, 128.0, ruin_islands, nest_points, avoid, water_zones)
	return {
		"id": meta["id"],
		"title": meta["title"],
		"body": meta["body"],
		"center": pos,
		"pad_y": height_at(pos.x, pos.y),
		"chunk": chunk_of(pos),
	}


static func _find_open_poi(
	rng: SeededRng,
	r_min: float,
	r_max: float,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	avoid_pts: Array[Vector2],
	water_zones: Array[Dictionary],
	min_spawn_dist: float = 22.0,
) -> Vector2:
	for _attempt: int in range(48):
		var ang: float = rng.next_float() * TAU
		var rad: float = lerpf(r_min, r_max, rng.next_float())
		var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
		if _is_valid_poi_point(cand, min_spawn_dist, 18.0, 32.0, ruin_islands, nest_points, avoid_pts, water_zones):
			return cand
	for step: int in range(24):
		var ang: float = float(step) * (TAU / 24.0) + 0.25
		for rad: float in [66.0, 92.0, 118.0]:
			var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
			if _is_valid_poi_point(cand, maxf(20.0, min_spawn_dist - 2.0), 14.0, 26.0, ruin_islands, nest_points, avoid_pts, water_zones):
				return cand
	for step: int in range(36):
		var ang: float = float(step) * (TAU / 36.0) + 0.1
		for rad: float in [58.0, 84.0, 110.0, 132.0]:
			var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
			if _is_valid_poi_point(cand, min_spawn_dist, 12.0, 16.0, ruin_islands, nest_points, avoid_pts, water_zones):
				return cand
	return Vector2(36.0, -52.0)


static func _is_valid_poi_point(
	cand: Vector2,
	min_spawn_dist: float,
	min_nest_dist: float,
	min_other_dist: float,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	other_pts: Array[Vector2],
	water_zones: Array[Dictionary],
) -> bool:
	if absf(cand.x) > FIELD_HALF - 18.0 or absf(cand.y) > FIELD_HALF - 18.0:
		return false
	if cand.length() < BOSS_SQUARE_RADIUS + 24.0:
		return false
	if cand.distance_to(DEFAULT_PLAYER_SPAWN) < min_spawn_dist:
		return false
	if is_in_water(cand, water_zones):
		return false
	for isl: Dictionary in ruin_islands:
		var ic: Vector2 = isl["center"] as Vector2
		if cand.distance_to(ic) < float(isl["radius"]) + 8.0:
			return false
	for np: Vector2 in nest_points:
		if cand.distance_to(np) < min_nest_dist:
			return false
	for op: Vector2 in other_pts:
		if cand.distance_to(op) < min_other_dist:
			return false
	return true


static func _compute_v04_encounters(
	rng: SeededRng,
	seed_value: int,
	ruin_islands: Array[Dictionary],
	nest_points: Array[Vector2],
	shrines: Array[Dictionary],
	survivor: Dictionary,
	teacher_note: Dictionary,
	water_zones: Array[Dictionary],
) -> Dictionary:
	var avoid: Array[Vector2] = [survivor["center"] as Vector2, teacher_note["center"] as Vector2]
	for sh: Dictionary in shrines:
		avoid.append(sh["center"] as Vector2)

	var hostile_spawn_dist: float = Tuning.NESTS_WAKE_DIST + 8.0

	# 2 wandering Masked Elite slots (slot 0 active by default; slot 1 activates on Blood Moon >= 1).
	var masked_elites: Array[Dictionary] = []
	for i: int in range(2):
		var pos: Vector2 = _find_open_poi(rng, 58.0, 128.0, ruin_islands, nest_points, avoid, water_zones, hostile_spawn_dist)
		avoid.append(pos)
		masked_elites.append({
			"center": pos,
			"kind": BlightRules.KIND_WARDEN,
			"power": BlightRules.roll_elite_power(seed_value, i),
		})

	# 1 disguised Mimic placed away from real shrines so it reads like a suspicious decoy shrine.
	var mimic_pos: Vector2 = _find_open_poi(rng, 52.0, 122.0, ruin_islands, nest_points, avoid, water_zones, hostile_spawn_dist)
	avoid.append(mimic_pos)
	var mimic: Dictionary = {"center": mimic_pos}

	# Drowners spawn inside each shallow water zone (flooded western terrace + Pond Shrine).
	var drowners: Array[Vector2] = []
	for wz: Dictionary in water_zones:
		var wc: Vector2 = wz["center"] as Vector2
		if wz.has("radius"):
			var ang: float = rng.next_float() * TAU
			var r: float = float(wz["radius"]) * 0.45
			var pt: Vector2 = wc + Vector2(cos(ang) * r, sin(ang) * r)
			drowners.append(pt if is_in_water(pt, water_zones) else wc)
		elif wz.has("half_size"):
			var hs: Vector2 = wz["half_size"] as Vector2
			var pt := Vector2(
				wc.x + lerpf(-hs.x * 0.5, hs.x * 0.5, rng.next_float()),
				wc.y + lerpf(-hs.y * 0.5, hs.y * 0.5, rng.next_float()),
			)
			drowners.append(pt if is_in_water(pt, water_zones) else wc)

	# 2 Hollow Wardens patrolling near ruin approaches.
	var wardens: Array[Vector2] = []
	for _w: int in range(2):
		var wp: Vector2 = _find_open_poi(rng, 46.0, 120.0, ruin_islands, nest_points, avoid, water_zones, hostile_spawn_dist)
		avoid.append(wp)
		wardens.append(wp)

	# 2 Swarmling pack centers.
	var swarm_packs: Array[Vector2] = []
	for _s: int in range(2):
		var sp: Vector2 = _find_open_poi(rng, 44.0, 118.0, ruin_islands, nest_points, avoid, water_zones, hostile_spawn_dist)
		avoid.append(sp)
		swarm_packs.append(sp)

	return {
		"masked_elites": masked_elites,
		"mimic": mimic,
		"drowners": drowners,
		"wardens": wardens,
		"swarm_packs": swarm_packs,
	}
