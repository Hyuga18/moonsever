extends GutTest

const TargetingScript := preload("res://scripts/combat/targeting.gd")


func test_in_arc_boundaries_and_full_circle() -> void:
	assert_true(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, 2), 2.5, 100.0))
	assert_false(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, -2), 2.5, 100.0))
	assert_false(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, 3), 2.5, 100.0))
	assert_false(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(2, 0), 2.5, 100.0))
	assert_true(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, 0), 2.5, 100.0))
	assert_true(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, -2), 2.5, 360.0))
	assert_true(TargetingScript.in_arc(Vector2(0, 0), Vector2(0, 1), Vector2(0, -2), 2.5, 400.0))
	assert_false(TargetingScript.in_arc(Vector2(NAN, 0), Vector2(0, 1), Vector2(0, 1), 2.5, 360.0))


func test_soft_target_picks_nearest_in_cone() -> void:
	var targets: Array[Dictionary] = [
		{"id": 1, "pos": Vector2(0, 5)},
		{"id": 2, "pos": Vector2(0, 3)},
		{"id": 3, "pos": Vector2(0, -1)},
	]
	assert_eq(TargetingScript.soft_target(Vector2(0, 0), Vector2(0, 1), targets, 10.0), 2)


func test_soft_target_returns_negative_one_when_none_match() -> void:
	var targets: Array[Dictionary] = [
		{"id": 1, "pos": Vector2(0, -2)},
		{"id": 2, "pos": Vector2(0, 15)},
	]
	assert_eq(TargetingScript.soft_target(Vector2(0, 0), Vector2(0, 1), targets, 10.0), -1)
