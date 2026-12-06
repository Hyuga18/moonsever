extends GutTest

const ReactionsScript := preload("res://scripts/combat/reactions.gd")


func test_eclipse_doubles_and_consumes_active_mark() -> void:
	var marks: Dictionary = {}
	ReactionsScript.apply_ember_mark(marks, 7, 0.0)
	assert_eq(ReactionsScript.eclipse(marks, 7, 1.0, 9.0), 18.0)
	assert_eq(ReactionsScript.eclipse(marks, 7, 1.0, 9.0), 9.0)
	assert_false(marks.has(7))


func test_expired_mark_grants_no_bonus_and_cleans_up() -> void:
	var marks: Dictionary = {}
	ReactionsScript.apply_ember_mark(marks, 7, 0.0)
	assert_eq(ReactionsScript.eclipse(marks, 7, 5.0, 9.0), 9.0)
	assert_false(marks.has(7))


func test_unmarked_exact_boundary_refresh_and_nan() -> void:
	var marks: Dictionary = {}
	assert_eq(ReactionsScript.eclipse(marks, 99, 1.0, 12.0), 12.0)

	ReactionsScript.apply_ember_mark(marks, 1, 0.0)
	assert_eq(ReactionsScript.eclipse(marks, 1, 4.0, 10.0), 20.0)

	ReactionsScript.apply_ember_mark(marks, 2, 0.0)
	ReactionsScript.apply_ember_mark(marks, 2, 3.0)
	assert_eq(ReactionsScript.eclipse(marks, 2, 6.0, 10.0), 20.0)

	ReactionsScript.apply_ember_mark(marks, 3, NAN)
	assert_false(marks.has(3))
	ReactionsScript.apply_ember_mark(marks, 4, 0.0)
	assert_eq(ReactionsScript.eclipse(marks, 4, NAN, 10.0), 10.0)
	assert_true(marks.has(4))
