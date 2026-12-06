extends GutTest

const StatsScript := preload("res://scripts/combat/stats.gd")


func test_spend_refuses_when_short_and_keeps_spirit_unchanged() -> void:
	var f: Object = StatsScript.new(100.0, 100.0, 10.0)
	assert_false(f.spend(20.0))
	assert_eq(f.spirit, 10.0)


func test_spend_deducts_exact_and_rejects_invalid_or_nan() -> void:
	var f: Object = StatsScript.new(100.0, 100.0, 20.0)
	assert_true(f.spend(20.0))
	assert_eq(f.spirit, 0.0)
	assert_false(f.spend(-5.0))
	assert_eq(f.spirit, 0.0)

	var bad: Object = StatsScript.new(100.0, 100.0, NAN)
	assert_false(bad.spend(10.0))


func test_gain_spirit_caps_at_max() -> void:
	var f: Object = StatsScript.new(1.0, 1.0, 98.0)
	f.gain_spirit(10.0)
	assert_eq(f.spirit, 100.0)


func test_damage_kills_at_zero_and_clamps_hp() -> void:
	var husk: Object = StatsScript.new(40.0)
	assert_eq(husk.max_hp, 40.0)

	var f: Object = StatsScript.new(5.0, 5.0, 0.0)
	assert_true(f.damage(5.0))
	assert_eq(f.hp, 0.0)

	var overkill: Object = StatsScript.new(5.0, 10.0, 0.0)
	assert_true(overkill.damage(50.0))
	assert_eq(overkill.hp, 0.0)


func test_resonance_window_matches_tuning() -> void:
	assert_true(StatsScript.is_resonance(0.35 * 0.7 + 0.01, 0.35))
	assert_false(StatsScript.is_resonance(0.35 * 0.7 - 0.01, 0.35))
	assert_false(StatsScript.is_resonance(0.35 * 0.7 + 0.13, 0.35))


func test_perfect_dodge_window_matches_tuning() -> void:
	assert_true(StatsScript.is_perfect_dodge(0.1))
	assert_false(StatsScript.is_perfect_dodge(0.2))
	assert_false(StatsScript.is_perfect_dodge(-0.01))
