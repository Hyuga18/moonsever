class_name StormForms
extends RefCounted
## Storm Style Forms: F1 Lightning Strike, F2 tornado, F3 Thunder Dash, Storm Realm chain tick.
## FormRunner owns input, combo, Spirit, and the shared hit/VFX helpers used here.

var tornadoes: Array[Dictionary] = []

var _r: FormRunner
var _thunder_dash_left: float = 0.0
var _thunder_dash_prev: Vector3 = Vector3.ZERO
var _thunder_dash_impact_pos: Vector3 = Vector3.ZERO
var _thunder_dash_hit_ids: Dictionary = {}


func _init(runner: FormRunner) -> void:
	_r = runner


func reset_dash() -> void:
	_thunder_dash_left = 0.0
	_thunder_dash_hit_ids.clear()


func clear_tornadoes() -> void:
	for torn: Dictionary in tornadoes:
		var tm: Node = torn.get("mesh", null) as Node
		if is_instance_valid(tm):
			tm.queue_free()
	tornadoes.clear()


## Lightning Strike snaps to the nearest target within range and interrupts charging Wardens.
## Returns true when the bolt landed a hit (for the resonance Spirit refund).
func form1(targets: Array[Node3D], origin: Vector2, is_res: bool, vfx_color: Color, now: float) -> bool:
	var player: PlayerController = _r._player
	var bolt_target: Node3D = _pick_lightning_target(targets, Tuning.STORM_F1_RANGE)
	var strike_pos: Vector3
	var landed_storm: bool = false
	if bolt_target != null:
		var to_b := Vector2(bolt_target.global_position.x - origin.x, bolt_target.global_position.z - origin.y)
		if to_b.length_squared() > 0.001:
			player.facing = to_b.normalized()
		strike_pos = bolt_target.global_position
		landed_storm = _r._apply_hit(bolt_target, Tuning.STORM_F1_DMG, Arsenal.STYLE_STORM, now, {"res": is_res})
	else:
		var aim_pt: Vector2 = origin + player.facing.normalized() * 5.0
		strike_pos = Vector3(aim_pt.x, YugureField.height_at(aim_pt.x, aim_pt.y), aim_pt.y)
		_r.element_impact.emit(Arsenal.STYLE_STORM, strike_pos, 2.0)
	_spawn_lightning_bolt_vfx(strike_pos, vfx_color)
	_r.area_impact.emit(strike_pos, 2.2, 7.0)
	return landed_storm


func _pick_lightning_target(targets: Array[Node3D], max_range: float) -> Node3D:
	var player: PlayerController = _r._player
	var origin := Vector2(player.global_position.x, player.global_position.z)
	var dicts: Array[Dictionary] = []
	var by_id: Dictionary = {}
	var nearest: Node3D = null
	var nearest_d_sq: float = INF
	for t: Node3D in targets:
		if not _r._is_live_target(t):
			continue
		var p := Vector2(t.global_position.x, t.global_position.z)
		var d_sq: float = origin.distance_squared_to(p)
		if d_sq <= max_range * max_range:
			var id: int = t.get_instance_id()
			by_id[id] = t
			dicts.append({"id": id, "pos": p})
			if d_sq < nearest_d_sq:
				nearest_d_sq = d_sq
				nearest = t
	var soft: int = Targeting.soft_target(origin, player.facing, dicts, max_range)
	if soft != -1 and by_id.has(soft):
		return by_id[soft] as Node3D
	return nearest


func _spawn_lightning_bolt_vfx(pos: Vector3, col: Color) -> void:
	_r._spawn_box_vfx(pos + Vector3(0.0, 3.2, 0.0), Vector3(0.28, 6.4, 0.28), col, 0.22, Vector2(0.0, -1.0))
	_r._spawn_particle_burst(pos + Vector3(0.0, 1.0, 0.0), col, 12, 5.4, 0.24)


func spawn_tornado() -> void:
	var player: PlayerController = _r._player
	var dir: Vector2 = player.facing.normalized()
	var cx: float = player.global_position.x + dir.x * Tuning.STORM_F2_DIST
	var cz: float = player.global_position.z + dir.y * Tuning.STORM_F2_DIST
	var center := Vector3(cx, YugureField.height_at(cx, cz), cz)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.9
	cyl.bottom_radius = 0.65
	cyl.height = 4.2
	var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
	var mesh: MeshInstance3D = _r._create_vfx_mesh(cyl, Vector3.ONE, Color(scol.r, scol.g, scol.b, 0.42))
	mesh.global_position = center + Vector3(0.0, 2.1, 0.0)
	_r._spawn_particle_burst(center + Vector3(0.0, 1.0, 0.0), scol, 14, 5.0, 0.30)
	tornadoes.append({
		"pos": center,
		"remaining": Tuning.STORM_F2_TIME,
		"tick_accum": 0.45,
		"mesh": mesh,
	})
	_r.element_impact.emit(Arsenal.STYLE_STORM, center, Tuning.STORM_F2_PULL_RADIUS * 0.5)
	_r.area_impact.emit(center, Tuning.STORM_F2_PULL_RADIUS * 0.6, 8.0)


func tick_tornadoes(delta: float, now: float) -> void:
	if tornadoes.is_empty():
		return
	var targets: Array[Node3D] = _r._get_combat_targets()
	for i: int in range(tornadoes.size() - 1, -1, -1):
		var torn: Dictionary = tornadoes[i]
		torn["remaining"] = float(torn["remaining"]) - delta
		torn["tick_accum"] = float(torn["tick_accum"]) + delta
		var center: Vector3 = torn["pos"] as Vector3
		var mesh: MeshInstance3D = torn["mesh"] as MeshInstance3D
		if is_instance_valid(mesh):
			mesh.rotation.y += delta * 6.5
		for t: Node3D in targets:
			if not _r._is_live_target(t) or t is MatronPart or _r.is_target_frozen(t):
				continue
			if not (t is CharacterBody3D):
				continue
			var to_c := Vector2(center.x - t.global_position.x, center.z - t.global_position.z)
			var dist: float = to_c.length()
			if dist > 0.6 and dist <= Tuning.STORM_F2_PULL_RADIUS:
				var step: float = minf(dist - 0.5, Tuning.STORM_F2_PULL_SPEED * delta)
				var d_xz: Vector2 = to_c / dist
				(t as CharacterBody3D).move_and_collide(Vector3(d_xz.x * step, 0.0, d_xz.y * step))
		if float(torn["tick_accum"]) >= 0.5:
			torn["tick_accum"] = 0.0
			for t: Node3D in targets:
				if not _r._is_live_target(t):
					continue
				var flat_d: float = Vector2(t.global_position.x - center.x, t.global_position.z - center.z).length()
				if flat_d <= Tuning.STORM_F2_PULL_RADIUS:
					_r._apply_hit(t, Tuning.STORM_F2_DPS * 0.5, Arsenal.STYLE_STORM, now, {"dot": true, "attacker_hitstop": false, "kb_origin": center})
			_r.element_impact.emit(Arsenal.STYLE_STORM, center, Tuning.STORM_F2_PULL_RADIUS * 0.5)
		if float(torn["remaining"]) <= 0.0:
			if is_instance_valid(mesh):
				mesh.queue_free()
			tornadoes.remove_at(i)


func form3(dir: Vector2) -> void:
	var player: PlayerController = _r._player
	var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
	_thunder_dash_prev = player.global_position
	_thunder_dash_impact_pos = player.global_position
	_thunder_dash_left = Tuning.STORM_F3_TIME
	_thunder_dash_hit_ids.clear()
	player.dash_to(dir, Tuning.STORM_F3_DIST, Tuning.STORM_F3_TIME, true)
	_r._spawn_box_vfx(player.global_position + Vector3(dir.x * 2.0, 1.0, dir.y * 2.0), Vector3(0.6, 1.4, 4.0), scol, 0.2, dir)
	_r._spawn_particle_burst(player.global_position + Vector3(0.0, 0.9, 0.0), scol, 14, 5.6, 0.24)
	_r.element_impact.emit(Arsenal.STYLE_STORM, player.global_position, 1.8)


func tick_thunder_dash(delta: float, now: float) -> void:
	if _thunder_dash_left <= 0.0:
		return
	var player: PlayerController = _r._player
	_thunder_dash_left = maxf(0.0, _thunder_dash_left - delta)
	var p0 := Vector2(_thunder_dash_prev.x, _thunder_dash_prev.z)
	var p1 := Vector2(player.global_position.x, player.global_position.z)
	var seg: Vector2 = p1 - p0
	var seg_len_sq: float = seg.length_squared()
	var w_sq: float = Tuning.STORM_F3_WIDTH * Tuning.STORM_F3_WIDTH
	for t: Node3D in _r._get_combat_targets():
		if not _r._is_live_target(t):
			continue
		var tid: int = t.get_instance_id()
		if _thunder_dash_hit_ids.has(tid):
			continue
		var pt := Vector2(t.global_position.x, t.global_position.z)
		var closest: Vector2 = p0
		if seg_len_sq > 0.0001:
			var u: float = clampf((pt - p0).dot(seg) / seg_len_sq, 0.0, 1.0)
			closest = p0 + seg * u
		if pt.distance_squared_to(closest) <= w_sq:
			_thunder_dash_hit_ids[tid] = true
			_r._apply_hit(t, Tuning.STORM_F3_DMG, Arsenal.STYLE_STORM, now, {"attacker_hitstop": false})
	if player.global_position.distance_squared_to(_thunder_dash_impact_pos) >= 1.5 * 1.5:
		_thunder_dash_impact_pos = player.global_position
		_r.element_impact.emit(Arsenal.STYLE_STORM, player.global_position, 1.8)
	_thunder_dash_prev = player.global_position


func realm_tick(center_xz: Vector2, radius: float, tick_dmg: float, now: float) -> int:
	if _r._player == null or not center_xz.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(tick_dmg) or tick_dmg <= 0.0:
		return 0
	var r_sq: float = radius * radius
	var inside: Array[Node3D] = []
	var nearest: Node3D = null
	var nearest_d_sq: float = r_sq
	for t: Node3D in _r._get_combat_targets():
		if not _r._is_live_target(t):
			continue
		var dx: float = t.global_position.x - center_xz.x
		var dz: float = t.global_position.z - center_xz.y
		var d_sq: float = dx * dx + dz * dz
		if d_sq <= r_sq:
			inside.append(t)
			if d_sq <= nearest_d_sq:
				nearest_d_sq = d_sq
				nearest = t
	if nearest == null:
		return 0
	var scol: Color = Arsenal.style_color(Arsenal.STYLE_STORM)
	var hit_count: int = 0
	var primary_pos: Vector3 = nearest.global_position
	var primary_key: int = _r.status_key_for(nearest)
	var dot_opts: Dictionary = {"dot": true, "attacker_hitstop": false}
	_spawn_lightning_bolt_vfx(primary_pos, scol)
	if _r._apply_hit(nearest, tick_dmg, Arsenal.STYLE_STORM, now, dot_opts):
		hit_count += 1
	var primary_xz := Vector2(primary_pos.x, primary_pos.z)
	var built: Dictionary = _r._build_chain_candidates(inside, primary_xz, primary_key)
	var cands: Array[Dictionary] = built["cands"] as Array[Dictionary]
	var by_id: Dictionary = built["by_id"] as Dictionary
	var jumps: Array[int] = Reactions.chain_targets(
		primary_xz,
		cands,
		-1,
		Tuning.REALM_STORM_CHAIN,
		Tuning.REALM_STORM_CHAIN_RADIUS,
	)
	for jid: int in jumps:
		var jt: Node3D = by_id.get(jid, null) as Node3D
		if not _r._is_live_target(jt):
			continue
		_spawn_lightning_bolt_vfx(jt.global_position, scol)
		if _r._apply_hit(jt, tick_dmg, Arsenal.STYLE_STORM, now, dot_opts):
			hit_count += 1
	return hit_count
