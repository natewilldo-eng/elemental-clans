extends RefCounted
## Used only by tests/test_runner_self.gd: calls a method that does not exist, which raises a
## GDScript runtime error ("SCRIPT ERROR: Invalid call. Nonexistent function ...").

var reached_end := false


func crash() -> void:
	var o = RefCounted.new()  # untyped on purpose, so the bad call compiles
	o.this_method_does_not_exist()
	reached_end = true
