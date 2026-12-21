extends RefCounted
## Tiny test base. Test files: `extends "res://tests/base_test.gd"`, define `func test_*()`.
## Test methods may `await` (the runner awaits them).

var failures: Array[String] = []
var skipped_reason: String = ""
## How many GDScript runtime errors ("SCRIPT ERROR") this test causes on purpose. The runner
## fails a test that logs more than this (a crash part-way through a test is a failure).
var expected_script_errors: int = 0
## The scene tree root, set by the runner. Use it as a parent for nodes a test needs.
var host: Node = null


func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		failures.append("expected true. %s" % msg)


func assert_false(cond: bool, msg: String = "") -> void:
	if cond:
		failures.append("expected false. %s" % msg)


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("expected %s, got %s. %s" % [str(expected), str(actual), msg])


func assert_near(actual: float, expected: float, eps: float = 0.0001, msg: String = "") -> void:
	if absf(actual - expected) > eps:
		failures.append("expected ~%s, got %s. %s" % [str(expected), str(actual), msg])


func skip(reason: String) -> void:
	skipped_reason = reason
