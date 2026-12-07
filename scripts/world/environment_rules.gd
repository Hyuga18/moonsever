class_name EnvironmentRules
extends RefCounted

# Pure environment interaction rules (MS-28 Batch A2):
# - Burning grass (2 m cells, spread timer, 64-cell cap, burns bare for the night, Frost extinguishes)
# - Frozen water (3 m+ ice bridge removing slowdown, Ember melts, counters Drowner)
# - Electrified water (5 m shock zone for 3 s, charges & hurts enemies, suppressed by ice)
# Zero friendly fire: hazards apply only to enemies.

const _CARDINAL: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

var burning_cells: Dictionary = {}
var burned_cells: Dictionary = {}
var ice_patches: Array[Dictionary] = []
var shock_zones: Array[Dictionary] = []
var visual_dirty: bool = false

var _burning_hops: Dictionary = {}
var _spread_accum: float = 0.0


func reset() -> void:
	burning_cells.clear()
	burned_cells.clear()
	ice_patches.clear()
	shock_zones.clear()
	_burning_hops.clear()
	_spread_accum = 0.0
	visual_dirty = false


static func cell_of(pos_xz: Vector2) -> Vector2i:
	return Vector2i(
		int(floorf(pos_xz.x / Tuning.GRASS_CELL)),
		int(floorf(pos_xz.y / Tuning.GRASS_CELL)),
	)


static func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(
		(float(cell.x) + 0.5) * Tuning.GRASS_CELL,
		(float(cell.y) + 0.5) * Tuning.GRASS_CELL,
	)


func is_grass_at(pos_xz: Vector2, water_zones: Array[Dictionary]) -> bool:
	if not pos_xz.is_finite():
		return false
	var limit: float = YugureLayout.FIELD_HALF - 4.0
	if absf(pos_xz.x) >= limit or absf(pos_xz.y) >= limit:
		return false
	var boss_r: float = YugureLayout.BOSS_SQUARE_RADIUS + 2.0
	if pos_xz.distance_squared_to(YugureLayout.BOSS_SQUARE_CENTER) <= boss_r * boss_r:
		return false
	if YugureLayout.is_in_water(pos_xz, water_zones):
		return false
	return true


func is_burning_at(pos_xz: Vector2) -> bool:
	return pos_xz.is_finite() and burning_cells.has(cell_of(pos_xz))


func is_burned_at(pos_xz: Vector2) -> bool:
	return pos_xz.is_finite() and burned_cells.has(cell_of(pos_xz))


func ignite_grass(pos_xz: Vector2, radius: float, water_zones: Array[Dictionary]) -> int:
	if not pos_xz.is_finite() or not is_finite(radius) or radius < 0.0:
		return 0
	if burning_cells.size() >= Tuning.GRASS_MAX_BURNING:
		return 0
	var origin_cell: Vector2i = cell_of(pos_xz)
	var min_c: Vector2i = cell_of(pos_xz - Vector2(radius, radius))
	var max_c: Vector2i = cell_of(pos_xz + Vector2(radius, radius))
	var r_sq: float = radius * radius
	var added: int = 0
	for cz: int in range(min_c.y, max_c.y + 1):
		for cx: int in range(min_c.x, max_c.x + 1):
			if burning_cells.size() >= Tuning.GRASS_MAX_BURNING:
				return added
			var cell := Vector2i(cx, cz)
			if burning_cells.has(cell) or burned_cells.has(cell):
				continue
			var c_pos: Vector2 = cell_center(cell)
			if cell != origin_cell and c_pos.distance_squared_to(pos_xz) > r_sq:
				continue
			if not is_grass_at(c_pos, water_zones):
				continue
			burning_cells[cell] = Tuning.GRASS_BURN_TIME
			_burning_hops[cell] = 0
			visual_dirty = true
			added += 1
	return added


func extinguish_grass(pos_xz: Vector2, radius: float) -> int:
	if not pos_xz.is_finite() or not is_finite(radius) or radius < 0.0 or burning_cells.is_empty():
		return 0
	var eff_r: float = radius + Tuning.GRASS_CELL * 0.5
	var r_sq: float = eff_r * eff_r
	var to_remove: Array[Vector2i] = []
	for key: Variant in burning_cells.keys():
		var cell: Vector2i = key as Vector2i
		if cell_center(cell).distance_squared_to(pos_xz) <= r_sq:
			to_remove.append(cell)
	for cell: Vector2i in to_remove:
		burning_cells.erase(cell)
		_burning_hops.erase(cell)
	if not to_remove.is_empty():
		visual_dirty = true
	return to_remove.size()


func freeze_water(pos_xz: Vector2, radius: float, water_zones: Array[Dictionary]) -> bool:
	if not pos_xz.is_finite() or not is_finite(radius) or radius <= 0.0:
		return false
	var patch_r: float = clampf(radius, Tuning.ICE_PATCH_RADIUS, Tuning.REALM_RADIUS)
	var anchor_info: Dictionary = _nearest_water_anchor(pos_xz, patch_r, water_zones)
	if anchor_info.is_empty():
		return false
	var anchor: Vector2 = anchor_info["point"] as Vector2
	var clamped_r: float = minf(patch_r, float(anchor_info["max_r"]))
	for patch: Dictionary in ice_patches:
		var c: Vector2 = patch["center"] as Vector2
		if c.distance_squared_to(anchor) <= 1.5 * 1.5:
			patch["remaining"] = Tuning.ICE_PATCH_TIME
			var prev_r: float = float(patch["radius"])
			if clamped_r > prev_r + 0.01:
				patch["radius"] = clamped_r
				visual_dirty = true
			return true
	if ice_patches.size() >= Tuning.ICE_MAX_PATCHES:
		ice_patches.remove_at(0)
	ice_patches.append({
		"center": anchor,
		"radius": clamped_r,
		"remaining": Tuning.ICE_PATCH_TIME,
	})
	visual_dirty = true
	return true


func melt_ice(pos_xz: Vector2, radius: float) -> int:
	if not pos_xz.is_finite() or not is_finite(radius) or radius < 0.0 or ice_patches.is_empty():
		return 0
	var removed: int = 0
	for i: int in range(ice_patches.size() - 1, -1, -1):
		var patch: Dictionary = ice_patches[i]
		var c: Vector2 = patch["center"] as Vector2
		var hit_r: float = float(patch["radius"]) + radius
		if c.distance_squared_to(pos_xz) <= hit_r * hit_r:
			ice_patches.remove_at(i)
			removed += 1
	if removed > 0:
		visual_dirty = true
	return removed


func is_frozen_water_at(pos_xz: Vector2, water_zones: Array[Dictionary] = []) -> bool:
	if not pos_xz.is_finite() or ice_patches.is_empty():
		return false
	if not water_zones.is_empty() and not YugureLayout.is_in_water(pos_xz, water_zones):
		return false
	for patch: Dictionary in ice_patches:
		var c: Vector2 = patch["center"] as Vector2
		var r: float = float(patch["radius"])
		if pos_xz.distance_squared_to(c) <= r * r:
			return true
	return false


func water_speed_scale(pos_xz: Vector2, water_zones: Array[Dictionary]) -> float:
	if is_frozen_water_at(pos_xz, water_zones):
		return 1.0
	return YugureLayout.water_speed_scale(pos_xz, water_zones)


func electrify_water(pos_xz: Vector2, water_zones: Array[Dictionary]) -> bool:
	if not pos_xz.is_finite():
		return false
	if not YugureLayout.is_in_water(pos_xz, water_zones):
		return false
	if is_frozen_water_at(pos_xz, water_zones):
		return false
	for zone: Dictionary in shock_zones:
		var c: Vector2 = zone["center"] as Vector2
		if c.distance_squared_to(pos_xz) <= 2.0 * 2.0:
			zone["remaining"] = Tuning.SHOCK_TIME
			return true
	if shock_zones.size() >= Tuning.SHOCK_MAX_ZONES:
		shock_zones.remove_at(0)
	shock_zones.append({
		"center": pos_xz,
		"radius": Tuning.SHOCK_RADIUS,
		"remaining": Tuning.SHOCK_TIME,
	})
	visual_dirty = true
	return true


func is_electrified_at(pos_xz: Vector2, water_zones: Array[Dictionary]) -> bool:
	if not pos_xz.is_finite() or shock_zones.is_empty():
		return false
	if not YugureLayout.is_in_water(pos_xz, water_zones):
		return false
	if is_frozen_water_at(pos_xz, water_zones):
		return false
	for zone: Dictionary in shock_zones:
		var c: Vector2 = zone["center"] as Vector2
		var r: float = float(zone["radius"])
		if pos_xz.distance_squared_to(c) <= r * r:
			return true
	return false


func apply_element_impact(
	element: StringName,
	pos_xz: Vector2,
	radius: float,
	water_zones: Array[Dictionary],
) -> bool:
	var changed: bool = false
	if element == Arsenal.STYLE_EMBER:
		if melt_ice(pos_xz, radius) > 0:
			changed = true
		if ignite_grass(pos_xz, radius, water_zones) > 0:
			changed = true
	elif element == Arsenal.STYLE_FROST:
		if extinguish_grass(pos_xz, radius) > 0:
			changed = true
		if freeze_water(pos_xz, maxf(radius, Tuning.ICE_PATCH_RADIUS), water_zones):
			changed = true
	elif element == Arsenal.STYLE_STORM:
		if electrify_water(pos_xz, water_zones):
			changed = true
	return changed


func tick(dt: float, water_zones: Array[Dictionary]) -> bool:
	if not is_finite(dt) or dt <= 0.0:
		return false
	var changed: bool = false

	# 1. Decay burning grass; expired cells turn bare for the rest of the night.
	if not burning_cells.is_empty():
		var expired: Array[Vector2i] = []
		for key: Variant in burning_cells.keys():
			var cell: Vector2i = key as Vector2i
			var rem: float = float(burning_cells[cell]) - dt
			if rem <= 0.0:
				expired.append(cell)
			else:
				burning_cells[cell] = rem
		for cell: Vector2i in expired:
			burning_cells.erase(cell)
			_burning_hops.erase(cell)
			burned_cells[cell] = true
			changed = true

	# 2. Spread fire on timer, snapshot-based and hop-bounded so fire burns out naturally within cap 64.
	if not burning_cells.is_empty():
		_spread_accum += dt
		while _spread_accum >= Tuning.GRASS_SPREAD_TICK:
			_spread_accum -= Tuning.GRASS_SPREAD_TICK
			if burning_cells.size() >= Tuning.GRASS_MAX_BURNING:
				_spread_accum = fmod(_spread_accum, Tuning.GRASS_SPREAD_TICK)
				break
			var frontier: Array = burning_cells.keys()
			for key: Variant in frontier:
				if burning_cells.size() >= Tuning.GRASS_MAX_BURNING:
					break
				var cell: Vector2i = key as Vector2i
				var hops: int = int(_burning_hops.get(cell, 0))
				if hops >= Tuning.GRASS_MAX_SPREAD_HOPS:
					continue
				for step: Vector2i in _CARDINAL:
					if burning_cells.size() >= Tuning.GRASS_MAX_BURNING:
						break
					var nb: Vector2i = cell + step
					if burning_cells.has(nb) or burned_cells.has(nb):
						continue
					if is_grass_at(cell_center(nb), water_zones):
						burning_cells[nb] = Tuning.GRASS_BURN_TIME
						_burning_hops[nb] = hops + 1
						changed = true
	else:
		_spread_accum = 0.0

	# 3. Decay ice patches and electrified water zones.
	for i: int in range(ice_patches.size() - 1, -1, -1):
		var patch: Dictionary = ice_patches[i]
		patch["remaining"] = float(patch["remaining"]) - dt
		if float(patch["remaining"]) <= 0.0:
			ice_patches.remove_at(i)
			changed = true

	for i: int in range(shock_zones.size() - 1, -1, -1):
		var zone: Dictionary = shock_zones[i]
		zone["remaining"] = float(zone["remaining"]) - dt
		if float(zone["remaining"]) <= 0.0:
			shock_zones.remove_at(i)
			changed = true

	if changed:
		visual_dirty = true
	return changed


func enemy_hazard_at(
	pos_xz: Vector2,
	is_drowner: bool,
	water_zones: Array[Dictionary],
) -> Dictionary:
	if not pos_xz.is_finite():
		return {}
	if is_drowner and is_frozen_water_at(pos_xz, water_zones):
		return {"element": Arsenal.STYLE_FROST, "dmg": Tuning.ICE_DROWNER_DMG}
	if is_electrified_at(pos_xz, water_zones):
		return {"element": Arsenal.STYLE_STORM, "dmg": Tuning.SHOCK_DPS * Tuning.ENV_TICK}
	if is_burning_at(pos_xz):
		return {"element": Arsenal.STYLE_EMBER, "dmg": Tuning.GRASS_FIRE_DPS * Tuning.ENV_TICK}
	return {}


static func _nearest_water_anchor(
	pos_xz: Vector2,
	radius: float,
	water_zones: Array[Dictionary],
) -> Dictionary:
	var best_d_sq: float = radius * radius + 0.0001
	var best_pt := Vector2.ZERO
	var best_max_r: float = radius
	var found: bool = false
	for zone: Dictionary in water_zones:
		var c: Vector2 = zone["center"] as Vector2
		if zone.has("radius"):
			var z_r: float = float(zone["radius"])
			var delta: Vector2 = pos_xz - c
			var d: float = delta.length()
			if d <= z_r:
				return {"point": pos_xz, "max_r": maxf(Tuning.ICE_PATCH_RADIUS, z_r)}
			var edge_d: float = d - z_r
			if edge_d <= radius and edge_d * edge_d < best_d_sq:
				best_d_sq = edge_d * edge_d
				var dir: Vector2 = delta / d if d > 0.0001 else Vector2(1.0, 0.0)
				best_pt = c + dir * maxf(0.0, z_r - 0.1)
				best_max_r = maxf(Tuning.ICE_PATCH_RADIUS, z_r)
				found = true
		elif zone.has("half_size"):
			var hs: Vector2 = zone["half_size"] as Vector2
			var clamped := Vector2(
				clampf(pos_xz.x, c.x - hs.x, c.x + hs.x),
				clampf(pos_xz.y, c.y - hs.y, c.y + hs.y),
			)
			var d_sq: float = pos_xz.distance_squared_to(clamped)
			if d_sq <= 0.0001:
				return {"point": pos_xz, "max_r": maxf(Tuning.ICE_PATCH_RADIUS, minf(hs.x, hs.y))}
			if d_sq <= radius * radius and d_sq < best_d_sq:
				best_d_sq = d_sq
				best_pt = clamped
				best_max_r = maxf(Tuning.ICE_PATCH_RADIUS, minf(hs.x, hs.y))
				found = true
	if not found:
		return {}
	return {"point": best_pt, "max_r": best_max_r}
