class_name MatronBoss
extends Node3D

signal woken()

const _ATTACK_INTERVAL: float = 2.8
const _SWIPE_WINDUP: float = 0.55
const _SWIPE_RANGE: float = 5.5
const _SWIPE_ARC_DEG: float = 140.0
const _CRY_WINDUP: float = 0.7
const _CRY_SPREAD_DEG: float = 48.0
const _SUMMON_WINDUP: float = 0.6
const _PULL_SPEED: float = 4.4
const _PULL_MIN_DIST: float = 2.4
const _PULL_MAX_DIST: float = 15.0
const _MAX_SUMMONED_HUSKS: int = 9

const _CYAN_TELEGRAPH := Color(0.55, 0.96, 1.0, 0.85)
const _EMBER_GLOW := Color(0.96, 0.48, 0.18, 1.0)
const _GOLD_FLASH := Color(1.0, 0.88, 0.45, 1.0)
const _PULL_COLOR := Color(0.76, 0.58, 1.0, 0.45)

var brain: MatronBrain = MatronBrain.new()

var _player: PlayerController
var _forms: FormRunner
var _spawner: EnemySpawner
var _rng: SeededRng = SeededRng.new(1)

var _rig: Node3D
var _core_body: StaticBody3D
var _sleep_label: Label3D
var _ribs: Array[Node3D] = []
var _mask_parts: Array[MatronPart] = []
var _mask_mats: Array[StandardMaterial3D] = []
var _mask_flash: Array[float] = []
var _hearth_part: MatronPart
var _hearth_mat: StandardMaterial3D
var _hearth_flash: float = 0.0
var _lantern_mats: Array[StandardMaterial3D] = []
var _telegraph_mesh: MeshInstance3D
var _telegraph_mat: StandardMaterial3D
var _pull_ring: MeshInstance3D
var _vfx: Array[Dictionary] = []

var _attack_cd: float = 1.6
var _active_attack: StringName = &""
var _attack_timer: float = 0.0
var _stagger_left: float = 0.0
var _hitstop_left: float = 0.0
var _rib_open: float = 0.0


func _ready() -> void:
	_build_rig()
	_sync_visuals(true)


func _exit_tree() -> void:
	_clear_vfx()


func setup(player: PlayerController, forms: FormRunner, spawner: EnemySpawner, seed_value: int) -> void:
	_player = player
	_forms = forms
	_spawner = spawner
	reset_boss(seed_value)


func reset_boss(seed_value: int) -> void:
	_clear_vfx()
	_rng = SeededRng.new(seed_value ^ 0xB055)
	brain.reset()
	_attack_cd = 1.6
	_active_attack = &""
	_attack_timer = 0.0
	_stagger_left = 0.0
	_hitstop_left = 0.0
	_rib_open = 0.0
	_hearth_flash = 0.0
	if _hearth_mat != null:
		_hearth_mat.emission = _EMBER_GLOW
		_hearth_mat.emission_energy_multiplier = 2.0
	for i: int in range(_mask_flash.size()):
		_mask_flash[i] = 0.0
	if is_in_group(&"boss_root"):
		remove_from_group(&"boss_root")
	if _rig != null:
		_rig.rotation.y = 0.0
		_rig.scale = Vector3.ONE
		_rig.visible = true
	if _core_body != null:
		_core_body.collision_layer = Tuning.LAYER_ENEMY
	_sync_visuals(true)


func is_awake() -> bool:
	return brain.phase == MatronBrain.PHASE_MASKS or brain.phase == MatronBrain.PHASE_HEARTH


func is_defeated() -> bool:
	return brain.phase == MatronBrain.PHASE_DEFEATED


func wake() -> void:
	if brain.phase != MatronBrain.PHASE_ASLEEP:
		return
	brain.wake()
	add_to_group(&"boss_root")
	_attack_cd = 1.2
	_sync_visuals(false)
	woken.emit()


func get_mask_part(index: int) -> MatronPart:
	if index < 0 or index >= _mask_parts.size():
		return null
	return _mask_parts[index]


func get_hearth_part() -> MatronPart:
	return _hearth_part


func apply_hitstop(duration: float) -> void:
	if is_finite(duration) and duration > 0.0:
		_hitstop_left = maxf(_hitstop_left, duration)


func is_in_hitstop() -> bool:
	return _hitstop_left > 0.0


func handle_part_hit(part_kind: StringName, part_index: int, event: Dictionary) -> void:
	if is_defeated():
		return
	if brain.phase == MatronBrain.PHASE_ASLEEP:
		wake()

	var prev_phase: StringName = brain.phase
	var dmg: float = float(event.get("dmg", 0.0))
	var hs: float = float(event.get("hitstop", 0.0))
	var elem: StringName = event.get("element", Arsenal.STYLE_EMBER) as StringName
	var is_big: bool = bool(event.get("resonance", false)) or bool(event.get("eclipse", false))
	var flash_col: Color = _GOLD_FLASH if is_big else (_EMBER_GLOW if elem == Arsenal.STYLE_EMBER else _CYAN_TELEGRAPH)
	var hit_applied: bool = false

	if part_kind == &"mask":
		if brain.hit_mask(part_index, dmg):
			hit_applied = true
			_mask_flash[part_index] = 0.18
			_mask_mats[part_index].albedo_color = flash_col
			_mask_mats[part_index].emission = flash_col
			_mask_mats[part_index].emission_energy_multiplier = 2.0
			if brain.masks[part_index] <= 0.0:
				_set_mask_active(part_index, false)
	elif part_kind == &"hearth":
		if brain.hit_hearth(dmg):
			hit_applied = true
			_hearth_flash = 0.18
			_hearth_mat.emission = flash_col
			_hearth_mat.emission_energy_multiplier = 3.2
			if elem == Arsenal.STYLE_EMBER and not bool(event.get("dot", false)) and brain.light_lantern():
				_sync_lantern_mats()

	if hit_applied and hs > 0.0:
		apply_hitstop(hs)

	if brain.phase != prev_phase:
		_on_phase_transition(brain.phase)


func _physics_process(delta: float) -> void:
	step_boss(delta)


func step_boss(delta: float) -> void:
	if _hitstop_left > 0.0:
		_hitstop_left = maxf(0.0, _hitstop_left - CombatFeel.unscaled_dt(delta))
		return
	_tick_vfx(delta)
	_tick_flashes(delta)

	var target_open: float = 1.0 if brain.phase == MatronBrain.PHASE_HEARTH else 0.0
	_rib_open = lerpf(_rib_open, target_open, 1.0 - exp(-5.0 * delta))
	_apply_rib_open()

	if not is_awake():
		return

	var prev_phase: StringName = brain.phase
	brain.tick(delta)
	if brain.phase != prev_phase:
		_on_phase_transition(brain.phase)
		return

	if not is_instance_valid(_player):
		return

	if _stagger_left > 0.0:
		_stagger_left = maxf(0.0, _stagger_left - delta)
		_hide_telegraphs()
		return

	var to_player := Vector2(
		_player.global_position.x - global_position.x,
		_player.global_position.z - global_position.z,
	)
	var dist: float = to_player.length()

	if _active_attack == &"":
		# Note for MS-31 Blender swap: Matron rig uses +Z forward (faces player spawn at rotation.y = 0).
		if dist > 0.1 and _rig != null:
			var desired_yaw: float = atan2(to_player.x, to_player.y)
			_rig.rotation.y = lerp_angle(_rig.rotation.y, desired_yaw, 1.0 - exp(-2.2 * delta))
		_attack_cd -= delta
		if _attack_cd <= 0.0:
			var can_summon: bool = _spawner == null or _spawner.summoned_husk_count() < _MAX_SUMMONED_HUSKS
			_begin_attack(brain.next_attack(Callable(_rng, &"next_float"), can_summon))
		return

	_attack_timer += delta
	match _active_attack:
		MatronBrain.ATK_SWIPE:
			_update_telegraph(_attack_timer / _SWIPE_WINDUP, _EMBER_GLOW)
			if _attack_timer >= _SWIPE_WINDUP:
				execute_attack(MatronBrain.ATK_SWIPE)
				_finish_attack()
		MatronBrain.ATK_CRY:
			_update_telegraph(_attack_timer / _CRY_WINDUP, _CYAN_TELEGRAPH)
			if _attack_timer >= _CRY_WINDUP:
				execute_attack(MatronBrain.ATK_CRY)
				_finish_attack()
		MatronBrain.ATK_SUMMON:
			_update_telegraph(_attack_timer / _SUMMON_WINDUP, Color(0.88, 0.28, 0.30, 0.85))
			if _attack_timer >= _SUMMON_WINDUP:
				execute_attack(MatronBrain.ATK_SUMMON)
				_finish_attack()
		MatronBrain.ATK_PULL:
			if _pull_ring != null:
				_pull_ring.visible = true
				var pulse: float = 1.0 - fmod(_attack_timer * 1.4, 1.0)
				var s: float = lerpf(_PULL_MIN_DIST, _PULL_MAX_DIST, pulse)
				_pull_ring.scale = Vector3(s, 1.0, s)
			if dist > _PULL_MIN_DIST and dist < _PULL_MAX_DIST and not _player.is_dashing() and not _player.invulnerable(_player.sim_time):
				var pull_dir: Vector2 = -to_player / dist
				_player.external_pull += pull_dir * _PULL_SPEED
			if _attack_timer >= Tuning.MATRON_PULL_TIME:
				_finish_attack()


func execute_attack(kind: StringName) -> void:
	if not is_instance_valid(_player):
		return
	var origin_xz := Vector2(global_position.x, global_position.z)
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var facing_xz := Vector2(sin(_rig.rotation.y), cos(_rig.rotation.y)).normalized()

	match kind:
		MatronBrain.ATK_SWIPE:
			# Size the cleave VFX to cover the actual 5.5 m / 140 deg melee hitbox.
			var arc_pos: Vector3 = global_position + Vector3(facing_xz.x * 3.55, 1.35, facing_xz.y * 3.55)
			_spawn_box_vfx(arc_pos, Vector3(9.0, 0.25, 3.9), _EMBER_GLOW, 0.24, facing_xz)
			if Targeting.in_arc(origin_xz, facing_xz, player_xz, _SWIPE_RANGE, _SWIPE_ARC_DEG):
				if _forms != null:
					var res: Dictionary = _forms.resolve_incoming_attack(Tuning.MATRON_SWIPE_DMG, false, self, _player.sim_time)
					if res.get("outcome", &"") == &"parry":
						_stagger_left = maxf(_stagger_left, float(res.get("stagger", Tuning.MOON_GUARD_STAGGER_TIME)))
					else:
						var taken: float = float(res.get("damage_taken", 0.0))
						if taken > 0.0:
							_player.stats.damage(taken)
				else:
					_player.stats.damage(Tuning.MATRON_SWIPE_DMG)
		MatronBrain.ATK_CRY:
			if _spawner == null:
				return
			var shot_origin: Vector3 = global_position + Vector3(0.0, 2.0, 0.0)
			var to_target: Vector3 = (_player.global_position + Vector3(0.0, 1.0, 0.0)) - shot_origin
			if to_target.length_squared() < 1e-4:
				to_target = Vector3(0.0, 0.0, 1.0)
			var base_dir: Vector3 = to_target.normalized()
			var count: int = Tuning.MATRON_CRY_SHOTS
			var spread_rad: float = deg_to_rad(_CRY_SPREAD_DEG)
			var reflect_target: Node3D = _pick_reflect_target()
			for i: int in range(count):
				var frac: float = (float(i) / float(maxi(1, count - 1))) - 0.5
				var rot := Basis(Vector3.UP, frac * spread_rad)
				_spawner.spawn_wailer_projectile(reflect_target, shot_origin, rot * base_dir)
		MatronBrain.ATK_SUMMON:
			if _spawner == null:
				return
			var room: int = maxi(0, _MAX_SUMMONED_HUSKS - _spawner.summoned_husk_count())
			var spawn_n: int = mini(Tuning.MATRON_SUMMON_HUSKS, room)
			for i: int in range(spawn_n):
				var ang: float = _rig.rotation.y + (float(i) - 1.0) * 0.9
				var pos := Vector2(global_position.x + sin(ang) * 4.8, global_position.z + cos(ang) * 4.8)
				_spawner.spawn_husk_at(pos, true, true)


func _begin_attack(kind: StringName) -> void:
	_active_attack = kind
	_attack_timer = 0.0
	_hide_telegraphs()


func _finish_attack() -> void:
	_active_attack = &""
	_attack_timer = 0.0
	_attack_cd = _ATTACK_INTERVAL
	_hide_telegraphs()


func get_live_reflect_target() -> Node3D:
	return _pick_reflect_target()


func _pick_reflect_target() -> Node3D:
	for i: int in range(Tuning.MATRON_MASKS):
		if MatronBrain.mask_type(i) == MatronBrain.ATK_CRY and brain.masks[i] > 0.0:
			return _mask_parts[i]
	if brain.phase == MatronBrain.PHASE_HEARTH and is_instance_valid(_hearth_part):
		return _hearth_part
	for i: int in range(Tuning.MATRON_MASKS):
		if brain.masks[i] > 0.0:
			return _mask_parts[i]
	return _hearth_part if (brain.phase == MatronBrain.PHASE_HEARTH and is_instance_valid(_hearth_part)) else null


func _on_phase_transition(next_phase: StringName) -> void:
	if next_phase == MatronBrain.PHASE_DEFEATED:
		_active_attack = &""
		if is_in_group(&"boss_root"):
			remove_from_group(&"boss_root")
		if _core_body != null:
			_core_body.collision_layer = 0
		if _rig != null:
			_rig.visible = false
	_sync_visuals(false)


func _sync_visuals(force_ribs: bool) -> void:
	if _sleep_label != null:
		_sleep_label.visible = (brain.phase == MatronBrain.PHASE_ASLEEP)
	for i: int in range(_mask_parts.size()):
		var alive: bool = brain.masks[i] > 0.0 and brain.phase != MatronBrain.PHASE_DEFEATED
		_set_mask_active(i, alive)
	_set_hearth_active(brain.phase == MatronBrain.PHASE_HEARTH)
	_sync_lantern_mats()
	_hide_telegraphs()
	if force_ribs:
		_rib_open = 1.0 if brain.phase == MatronBrain.PHASE_HEARTH else 0.0
		_apply_rib_open()


func _set_mask_active(index: int, active: bool) -> void:
	var part: MatronPart = _mask_parts[index]
	part.visible = active
	part.collision_layer = Tuning.LAYER_ENEMY if active else 0
	if active and not part.is_in_group(&"combat_target"):
		part.add_to_group(&"combat_target")
	elif not active and part.is_in_group(&"combat_target"):
		part.remove_from_group(&"combat_target")
	if active:
		_reset_mask_color(index)


func _set_hearth_active(active: bool) -> void:
	if _hearth_part == null:
		return
	_hearth_part.visible = active
	_hearth_part.collision_layer = Tuning.LAYER_ENEMY if active else 0
	if active and not _hearth_part.is_in_group(&"combat_target"):
		_hearth_part.add_to_group(&"combat_target")
	elif not active and _hearth_part.is_in_group(&"combat_target"):
		_hearth_part.remove_from_group(&"combat_target")


func _apply_rib_open() -> void:
	for i: int in range(_ribs.size()):
		var side: float = -1.0 if i < 3 else 1.0
		var rib: Node3D = _ribs[i]
		rib.rotation.y = side * _rib_open * 1.15


func _sync_lantern_mats() -> void:
	for i: int in range(_lantern_mats.size()):
		var lit: bool = i < brain.lit_lanterns
		var mat: StandardMaterial3D = _lantern_mats[i]
		mat.albedo_color = _EMBER_GLOW if lit else Color(0.18, 0.19, 0.24, 1.0)
		mat.emission_enabled = lit
		if lit:
			mat.emission = _EMBER_GLOW
			mat.emission_energy_multiplier = 2.6


func _reset_mask_color(index: int) -> void:
	var kind: StringName = MatronBrain.mask_type(index)
	var mat: StandardMaterial3D = _mask_mats[index]
	mat.albedo_color = Color(0.92, 0.90, 0.86, 1.0)
	mat.emission_enabled = true
	if kind == MatronBrain.ATK_CRY:
		mat.emission = Color(0.42, 0.78, 0.95, 1.0)
	elif kind == MatronBrain.ATK_PULL:
		mat.emission = Color(0.85, 0.66, 0.34, 1.0)
	else:
		mat.emission = Color(0.82, 0.28, 0.30, 1.0)
	mat.emission_energy_multiplier = 0.45


func _tick_flashes(delta: float) -> void:
	for i: int in range(_mask_flash.size()):
		if _mask_flash[i] > 0.0:
			_mask_flash[i] = maxf(0.0, _mask_flash[i] - delta)
			if _mask_flash[i] <= 0.0:
				_reset_mask_color(i)
	if _hearth_flash > 0.0:
		_hearth_flash = maxf(0.0, _hearth_flash - delta)
		if _hearth_flash <= 0.0 and _hearth_mat != null:
			_hearth_mat.emission = _EMBER_GLOW
			_hearth_mat.emission_energy_multiplier = 2.0


func _update_telegraph(frac: float, col: Color) -> void:
	if _telegraph_mesh == null or _telegraph_mat == null:
		return
	_telegraph_mesh.visible = true
	_telegraph_mat.albedo_color = col
	_telegraph_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_telegraph_mesh.scale = Vector3.ONE * lerpf(0.5, 2.2, clampf(frac, 0.0, 1.0))


func _hide_telegraphs() -> void:
	if _telegraph_mesh != null:
		_telegraph_mesh.visible = false
	if _pull_ring != null:
		_pull_ring.visible = false


func _spawn_box_vfx(pos: Vector3, size: Vector3, col: Color, duration: float, dir: Vector2) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b, 1.0)
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var inst := MeshInstance3D.new()
	inst.mesh = box
	inst.material_override = mat
	var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent_node.add_child(inst)
	inst.global_position = pos
	inst.rotation.y = atan2(dir.x, dir.y)
	_vfx.append({"node": inst, "remaining": duration})


func _tick_vfx(delta: float) -> void:
	for i: int in range(_vfx.size() - 1, -1, -1):
		var entry: Dictionary = _vfx[i]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			var n: Node = entry["node"] as Node
			if is_instance_valid(n):
				n.queue_free()
			_vfx.remove_at(i)


func _clear_vfx() -> void:
	for entry: Dictionary in _vfx:
		var n: Node = entry.get("node", null) as Node
		if is_instance_valid(n):
			n.queue_free()
	_vfx.clear()


func _build_rig() -> void:
	_core_body = StaticBody3D.new()
	_core_body.name = "CoreBody"
	_core_body.collision_layer = Tuning.LAYER_ENEMY
	_core_body.collision_mask = 0
	var core_col := CollisionShape3D.new()
	var core_cyl := CylinderShape3D.new()
	core_cyl.radius = 1.4
	core_cyl.height = 6.2
	core_col.shape = core_cyl
	core_col.position = Vector3(0.0, 3.1, 0.0)
	_core_body.add_child(core_col)
	add_child(_core_body)

	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var timber_mat := StandardMaterial3D.new()
	timber_mat.albedo_color = Color(0.14, 0.11, 0.12, 1.0)
	timber_mat.roughness = 0.92

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.18, 0.20, 0.27, 1.0)
	roof_mat.roughness = 0.85

	# Spine pillar & collapsed-house roof-tile shoulders
	var spine := MeshInstance3D.new()
	var spine_box := BoxMesh.new()
	spine_box.size = Vector3(2.2, 5.8, 1.2)
	spine.mesh = spine_box
	spine.position = Vector3(0.0, 2.9, -0.75)
	spine.material_override = timber_mat
	_rig.add_child(spine)

	for s: float in [-1.0, 1.0]:
		var roof := MeshInstance3D.new()
		var roof_box := BoxMesh.new()
		roof_box.size = Vector3(3.1, 0.5, 2.6)
		roof.mesh = roof_box
		roof.position = Vector3(s * 1.9, 5.6, -0.2)
		roof.rotation.z = -s * 0.38
		roof.material_override = roof_mat
		_rig.add_child(roof)

		var arm := MeshInstance3D.new()
		var arm_box := BoxMesh.new()
		arm_box.size = Vector3(0.5, 4.4, 0.5)
		arm.mesh = arm_box
		arm.position = Vector3(s * 3.1, 3.3, 0.35)
		arm.rotation.z = s * 0.18
		arm.rotation.x = 0.25
		arm.material_override = timber_mat
		_rig.add_child(arm)

	# 6 swinging rafter ribs enclosing the hearth
	for i: int in range(6):
		var side: float = -1.0 if i < 3 else 1.0
		var row: int = i % 3
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 1.35, 1.55 + float(row) * 1.05, 0.25)
		var rib_mesh := MeshInstance3D.new()
		var rib_box := BoxMesh.new()
		rib_box.size = Vector3(1.3, 0.24, 0.28)
		rib_mesh.mesh = rib_box
		rib_mesh.position = Vector3(-side * 0.62, 0.0, 0.95)
		rib_mesh.material_override = timber_mat
		pivot.add_child(rib_mesh)
		_rig.add_child(pivot)
		_ribs.append(pivot)

	# Exposed hearth Area3D + glowing orange sphere
	_hearth_part = MatronPart.new()
	_hearth_part.name = "Hearth"
	_hearth_part.owner_boss = self
	_hearth_part.part_kind = &"hearth"
	_hearth_part.position = Vector3(0.0, 1.8, 1.35)
	var h_col := CollisionShape3D.new()
	var h_shape := SphereShape3D.new()
	h_shape.radius = 0.9
	h_col.shape = h_shape
	_hearth_part.add_child(h_col)
	var h_mesh := MeshInstance3D.new()
	var h_sphere := SphereMesh.new()
	h_sphere.radius = 0.78
	h_sphere.height = 1.56
	_hearth_mat = StandardMaterial3D.new()
	_hearth_mat.albedo_color = _EMBER_GLOW
	_hearth_mat.emission_enabled = true
	_hearth_mat.emission = _EMBER_GLOW
	_hearth_mat.emission_energy_multiplier = 2.0
	h_mesh.mesh = h_sphere
	h_mesh.material_override = _hearth_mat
	_hearth_part.add_child(h_mesh)
	_rig.add_child(_hearth_part)

	# 6 breakable mask Area3Ds arranged around the front/sides within melee reach
	for i: int in range(Tuning.MATRON_MASKS):
		var angle: float = deg_to_rad(lerpf(-105.0, 105.0, float(i) / float(Tuning.MATRON_MASKS - 1)))
		var part := MatronPart.new()
		part.name = "Mask%d" % i
		part.owner_boss = self
		part.part_kind = &"mask"
		part.part_index = i
		part.position = Vector3(sin(angle) * 2.2, 1.45 + float(i % 2) * 0.45, cos(angle) * 2.2)
		part.rotation.y = angle

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.75, 0.92, 0.32)
		col.shape = shape
		part.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.68, 0.84, 0.24)
		var m_mat := StandardMaterial3D.new()
		m_mat.roughness = 0.48
		mi.mesh = bm
		mi.material_override = m_mat
		part.add_child(mi)

		_rig.add_child(part)
		_mask_parts.append(part)
		_mask_mats.append(m_mat)
		_mask_flash.append(0.0)

	# 3 dead shrine lanterns perched along the Matron's crown/shoulders (lit by Ember hearth hits)
	var lantern_offsets: Array[Vector3] = [
		Vector3(-1.4, 6.25, 0.2),
		Vector3(0.0, 6.6, 0.4),
		Vector3(1.4, 6.25, 0.2),
	]
	for off: Vector3 in lantern_offsets:
		var l_mesh := MeshInstance3D.new()
		var l_box := BoxMesh.new()
		l_box.size = Vector3(0.45, 0.65, 0.45)
		var l_mat := StandardMaterial3D.new()
		l_mat.roughness = 0.6
		l_mesh.mesh = l_box
		l_mesh.material_override = l_mat
		l_mesh.position = off
		_rig.add_child(l_mesh)
		_lantern_mats.append(l_mat)

	# Cast / swipe telegraph orb
	_telegraph_mesh = MeshInstance3D.new()
	var t_sphere := SphereMesh.new()
	t_sphere.radius = 0.8
	t_sphere.height = 1.6
	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_telegraph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission_energy_multiplier = 2.4
	_telegraph_mesh.mesh = t_sphere
	_telegraph_mesh.material_override = _telegraph_mat
	_telegraph_mesh.position = Vector3(0.0, 4.1, 1.3)
	_telegraph_mesh.visible = false
	_rig.add_child(_telegraph_mesh)

	# Pull ring indicator
	_pull_ring = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.14
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = _PULL_COLOR
	p_mat.emission_enabled = true
	p_mat.emission = Color(_PULL_COLOR.r, _PULL_COLOR.g, _PULL_COLOR.b, 1.0)
	p_mat.emission_energy_multiplier = 1.6
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pull_ring.mesh = cyl
	_pull_ring.material_override = p_mat
	_pull_ring.position = Vector3(0.0, 0.15, 0.0)
	_pull_ring.visible = false
	add_child(_pull_ring)

	_sleep_label = Label3D.new()
	_sleep_label.position = Vector3(0.0, 7.6, 0.0)
	_sleep_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sleep_label.font_size = 42
	_sleep_label.modulate = Color(0.95, 0.91, 0.84, 0.9)
	_sleep_label.text = "Hundred-Mask Matron (strike a mask to wake early)"
	add_child(_sleep_label)
