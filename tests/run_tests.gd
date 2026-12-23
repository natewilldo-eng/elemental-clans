extends SceneTree
## Headless test runner.
##   godot --headless --path . --script res://tests/run_tests.gd
## Discovers tests/test_*.gd, runs every `test_*` method on a fresh instance, exits non-zero on failure.
## A test that hits a GDScript runtime error ("SCRIPT ERROR") fails, even though Godot lets the
## run carry on. That needs the log file: run_tests.sh passes `--log-file <p> ... -- --error-log=<p>`
## (see tests/script_error_watch.gd). Without it, crashes go undetected and a warning says so.

## With `-- --shard=i/n` (run_tests.sh does this when JOBS is set): only part i (from 0) of n of the
## test files. Each part needs its own user:// folder (saves, settings), which run_tests.sh gives it.
func _shard(files: Array) -> Array:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--shard="):
			continue
		var part := arg.trim_prefix("--shard=").split("/")
		var i := part[0].to_int()
		var n := part[1].to_int()
		var out: Array = []
		for k in files.size():
			if k % n == i:
				out.append(files[k])
		return out
	return files


func _initialize() -> void:
	# Let the tree finish starting so tests can add Nodes (e.g. HTTPRequest) to `root`.
	await process_frame
	# Every game script, in one fixed order, so that all parts start alike.
	for c: Dictionary in ProjectSettings.get_global_class_list():
		load(c.path)
	var watch = load("res://tests/script_error_watch.gd").from_cmdline()
	if not watch.is_active():
		print("WARNING: no --error-log given; tests that crash with a SCRIPT ERROR will not be caught. Use ./run_tests.sh.")
	var total := 0
	var failed := 0
	var skipped := 0
	var dir := DirAccess.open("res://tests")
	var files: Array = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	files = _shard(files)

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
			watch.mark()
			TerrainGenerator.use_version(TerrainGenerator.VERSION)  # whatever the test before left it at
			await inst.call(n)
			# A runtime error aborts the test method but not this loop: look for it in the log.
			var errors: Array[String] = watch.errors_since_mark()
			if errors.size() > inst.expected_script_errors:
				inst.failures.append("hit %d GDScript runtime error(s), expected %d; the test did not finish:" % [errors.size(), inst.expected_script_errors])
				for e in errors:
					inst.failures.append("  " + e)
			if inst.skipped_reason != "" and inst.failures.is_empty():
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
	_take_scripts_apart()
	quit(1 if failed > 0 else 0)


## The game's scripts refer to each other in circles, and in some load orders Godot 4.4 crashes while closing because
## it cannot free those. So each is emptied first, which lets go of the others. The totals are out by now, and
## a crash while closing still fails the run (run_tests.sh looks at the exit code). A script that is still in use (an
## autoload's) stays as it is: Godot says so in one line.
func _take_scripts_apart() -> void:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		var script: GDScript = load(c.path)
		script.source_code = "extends RefCounted\n"
		script.reload(false)
