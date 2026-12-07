class_name WailerProjectile
extends Node3D

const _MAX_LIFE: float = 3.5
const _HIT_RADIUS: float = 0.85
const _VERT_TOLERANCE: float = 1.8

var velocity: Vector3 = Vector3.ZERO
var damage: float = Tuning.WAILER_SHOT_DMG
var shooter: Node3D = null
var _remaining: float = _MAX_LIFE


func launch(origin: Vector3, dir_3d: Vector3, p_shooter: Node3D, p_damage: float = Tuning.WAILER_SHOT_DMG) -> void:
	global_position = origin
	var d: Vector3 = dir_3d.normalized() if (dir_3d.is_finite() and dir_3d.length_squared() > 1e-6) else Vector3(0.0, 0.0, 1.0)
	velocity = d * Tuning.WAILER_SHOT_SPEED
	shooter = p_shooter
	damage = p_damage
	_remaining = _MAX_LIFE


func step(delta: float, player: PlayerController, forms: FormRunner) -> bool:
	_remaining -= delta
	if _remaining <= 0.0:
		queue_free()
		return false

	var prev_pos: Vector3 = global_position
	var next_pos: Vector3 = prev_pos + velocity * delta

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() != null else null
	if space != null and prev_pos.distance_squared_to(next_pos) > 1e-4:
		var ray := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, Tuning.LAYER_WORLD)
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty():
			queue_free()
			return false

	global_position = next_pos

	if is_instance_valid(player):
		var flat_dist: float = Vector2(
			player.global_position.x - next_pos.x,
			player.global_position.z - next_pos.z,
		).length()
		var vert_diff: float = absf((player.global_position.y + 1.0) - next_pos.y)
		if flat_dist <= _HIT_RADIUS and vert_diff <= _VERT_TOLERANCE:
			var src: Node3D = shooter if is_instance_valid(shooter) else null
			if forms != null:
				var res: Dictionary = forms.resolve_incoming_attack(damage, true, src, player.sim_time)
				var taken: float = float(res.get("damage_taken", 0.0))
				if taken > 0.0:
					player.stats.damage(taken)
			else:
				player.stats.damage(damage)
			queue_free()
			return false

	return true
