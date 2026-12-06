extends GutTest

const SeededRngScript := preload("res://scripts/core/rng.gd")


func test_rng_is_deterministic_for_same_seed() -> void:
	var a: Object = SeededRngScript.new(42)
	var b: Object = SeededRngScript.new(42)
	assert_eq([a.next_float(), a.next_float(), a.next_float()], [b.next_float(), b.next_float(), b.next_float()])


func test_rng_produces_distinct_sequences_for_different_seeds() -> void:
	var a: Object = SeededRngScript.new(42)
	var b: Object = SeededRngScript.new(43)
	assert_ne([a.next_float(), a.next_float(), a.next_float()], [b.next_float(), b.next_float(), b.next_float()])


func test_rng_always_returns_values_in_unit_interval() -> void:
	for seed_val: int in [0, 1, -17, 999999]:
		var r: Object = SeededRngScript.new(seed_val)
		for _i: int in range(1000):
			var v: float = r.next_float()
			assert_gte(v, 0.0)
			assert_lt(v, 1.0)
