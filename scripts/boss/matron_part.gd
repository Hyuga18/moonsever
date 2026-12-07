class_name MatronPart
extends Area3D

var owner_boss: Node3D
var part_kind: StringName = &"mask"
var part_index: int = -1


func _ready() -> void:
	collision_layer = Tuning.LAYER_ENEMY
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(&"boss")


func take_hit(event: Dictionary) -> void:
	if is_instance_valid(owner_boss) and owner_boss.has_method(&"handle_part_hit"):
		owner_boss.call(&"handle_part_hit", part_kind, part_index, event)


func fallback_target() -> Node3D:
	if is_instance_valid(owner_boss) and owner_boss.has_method(&"get_live_reflect_target"):
		return owner_boss.call(&"get_live_reflect_target") as Node3D
	return null
