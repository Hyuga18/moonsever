extends GutTest

const ArsenalScript := preload("res://scripts/combat/arsenal.gd")
const StatsScript := preload("res://scripts/combat/stats.gd")


func test_form_gated_by_spirit_without_mutating_when_short() -> void:
	var arsenal: Object = ArsenalScript.new()
	var stats: Object = StatsScript.new(100.0, 100.0, 10.0)
	assert_false(arsenal.try_form(2, 0.0, stats))
	assert_eq(stats.spirit, 10.0)
	assert_eq(arsenal.cooldown_left(2, 0.0), 0.0)


func test_form_cooldown_and_spirit_spend() -> void:
	var arsenal: Object = ArsenalScript.new()
	var stats: Object = StatsScript.new(100.0, 100.0, 100.0)
	assert_true(arsenal.try_form(3, 0.0, stats))
	assert_eq(stats.spirit, 85.0)
	assert_false(arsenal.try_form(3, 1.0, stats))
	assert_almost_eq(arsenal.cooldown_left(3, 1.0), 0.5, 0.001)
	assert_true(arsenal.try_form(3, 1.6, stats))
	assert_eq(stats.spirit, 70.0)


func test_style_switch_cooldown_and_independent_style_cooldowns() -> void:
	var arsenal: Object = ArsenalScript.new()
	var stats: Object = StatsScript.new(100.0, 100.0, 100.0)
	assert_eq(arsenal.active, ArsenalScript.STYLE_EMBER)
	assert_true(arsenal.try_form(3, 0.0, stats))
	assert_true(arsenal.switch_style(0.0))
	assert_eq(arsenal.active, ArsenalScript.STYLE_MOON)
	assert_false(arsenal.switch_style(0.1))
	assert_eq(arsenal.active, ArsenalScript.STYLE_MOON)
	# Moonlight F3 is ready even while Ember F3 is cooling down
	assert_true(arsenal.try_form(3, 0.1, stats))
	assert_true(arsenal.switch_style(0.25))
	assert_eq(arsenal.active, ArsenalScript.STYLE_EMBER)


func test_guard_parry_vs_block_window() -> void:
	assert_eq(ArsenalScript.guard_result(0.0), &"parry")
	assert_eq(ArsenalScript.guard_result(0.1), &"parry")
	assert_eq(ArsenalScript.guard_result(0.2), &"parry")
	assert_eq(ArsenalScript.guard_result(0.3), &"block")
	assert_eq(ArsenalScript.guard_result(-0.1), &"block")
	assert_eq(ArsenalScript.guard_result(NAN), &"block")
