class_name SeededRng
extends RefCounted

var _rng: RandomNumberGenerator


func _init(seed_value: int) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value


func next_float() -> float:
	return float(_rng.randi()) / 4294967296.0
