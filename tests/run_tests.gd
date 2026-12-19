extends SceneTree
## Headless test runner.
##   godot --headless --path . --script res://tests/run_tests.gd
## Discovers tests/test_*.gd, runs every `test_*` method on a fresh instance, exits non-zero on failure.

func _initialize() -> void:
	# Let the tree finish starting so tests can add Nodes (e.g. HTTPRequest) to `root`.
	await process_frame
	var total := 0
	var failed := 0
	var skipped := 0
	var dir := DirAccess.open("res://tests")
	var files: Array = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()

	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL  %s: could not compile (syntax/type error: see messages above)" % f)
			failed += 1
			total += 1
			continue
		var names: Array = []
		for m in script.get_script_method_list():
			if String(m["name"]).begins_with("test_"):
				names.append(String(m["name"]))
		names.sort()
		if names.is_empty():
			print("FAIL  %s: no test_* methods found" % f)
			failed += 1
			total += 1
			continue
		for n in names:
			total += 1
			var inst = script.new()
			inst.host = root
			await inst.call(n)
			if inst.skipped_reason != "":
				skipped += 1
				print("SKIP  %s::%s (%s)" % [f, n, inst.skipped_reason])
			elif inst.failures.is_empty():
				print("PASS  %s::%s" % [f, n])
			else:
				failed += 1
				print("FAIL  %s::%s" % [f, n])
				for msg in inst.failures:
					print("        - " + msg)

	print("")
	print("%d tests, %d passed, %d failed, %d skipped" % [total, total - failed - skipped, failed, skipped])
	quit(1 if failed > 0 else 0)
