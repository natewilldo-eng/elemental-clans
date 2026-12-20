extends "res://tests/base_test.gd"

const Log := preload("res://scripts/systems/building/world_edit_log.gd")
const Save := preload("res://scripts/systems/save/world_save.gd")
const Pet := preload("res://scripts/systems/pets/pet_state_machine.gd")

const DIR := "user://test_saves"


func _path(name: String) -> String:
	return "%s/%s.json" % [DIR, name]


func _clean(name: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var p: String = _path(name) + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _write_raw(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _world(seed_value: int, n: int):
	var log = Log.new(seed_value)
	for i in range(n):
		log.request_edit(1, Vector3i(i, i % 7, -i), (i % 5) + 1)
	return log


func test_save_and_load_round_trip() -> void:
	_clean("rt")
	var log = _world(1234, 50)
	var pet = Pet.new()
	pet.apply_damage(1000.0)
	var env: Dictionary = Save.build_envelope(log, [pet])
	assert_true(Save.save(_path("rt"), env)["ok"])
	var r: Dictionary = Save.load(_path("rt"))
	assert_true(r["ok"], str(r))
	assert_false(r["used_backup"])
	assert_true(r["log"].equals(log))
	assert_eq(r["envelope"]["pets"].size(), 1)
	_clean("rt")


func test_second_save_keeps_previous_as_backup() -> void:
	_clean("bak")
	var first = _world(1, 10)
	var second = _world(1, 20)
	assert_true(Save.save(_path("bak"), Save.build_envelope(first))["ok"])
	assert_true(Save.save(_path("bak"), Save.build_envelope(second))["ok"])
	assert_true(FileAccess.file_exists(_path("bak") + ".bak"))
	assert_false(FileAccess.file_exists(_path("bak") + ".tmp"), "tmp file must not be left behind")
	assert_true(Save.load(_path("bak"))["log"].equals(second))
	_clean("bak")


func test_corrupt_main_file_recovers_from_backup() -> void:
	_clean("corrupt")
	var first = _world(1, 10)
	assert_true(Save.save(_path("corrupt"), Save.build_envelope(first))["ok"])
	assert_true(Save.save(_path("corrupt"), Save.build_envelope(_world(1, 30)))["ok"])
	_write_raw(_path("corrupt"), '{"format_version": 1, "world": {"chunks": [ truncated')
	var r: Dictionary = Save.load(_path("corrupt"))
	assert_true(r["ok"], str(r))
	assert_true(r["used_backup"])
	assert_true(r["log"].equals(first))
	_clean("corrupt")


func test_both_files_corrupt_and_missing_file_report_errors() -> void:
	_clean("bad")
	assert_eq(Save.load(_path("bad"))["error"], "not_found")
	_write_raw(_path("bad"), "garbage")
	_write_raw(_path("bad") + ".bak", "more garbage")
	var r: Dictionary = Save.load(_path("bad"))
	assert_false(r["ok"])
	assert_eq(r["error"], "corrupt")
	_clean("bad")


func test_newer_save_is_refused_not_downgraded() -> void:
	_clean("new")
	_write_raw(_path("new"), JSON.stringify({"format_version": 99, "world": {}, "pets": []}))
	var r: Dictionary = Save.load(_path("new"))
	assert_false(r["ok"])
	assert_eq(r["error"], "newer_version")
	_clean("new")


func test_unversioned_old_save_is_migrated() -> void:
	_clean("old")
	var env: Dictionary = Save.build_envelope(_world(8, 5))
	env.erase("format_version")
	env["world"].erase("format_version")
	_write_raw(_path("old"), JSON.stringify(env))
	var r: Dictionary = Save.load(_path("old"), 1, 1)  # a pre-v2 save is always terrain v1
	assert_true(r["ok"], str(r))
	assert_eq(r["envelope"]["format_version"], Save.FORMAT_VERSION)
	assert_eq(r["log"].edit_count(), 5)
	_clean("old")


func test_saves_record_the_terrain_version() -> void:
	_clean("tv")
	var env: Dictionary = Save.build_envelope(_world(3, 4))
	assert_eq(env["terrain_version"], TerrainGenerator.VERSION)
	assert_true(Save.save(_path("tv"), env)["ok"])
	var r: Dictionary = Save.load(_path("tv"))
	assert_true(r["ok"], str(r))
	assert_eq(int(r["envelope"]["terrain_version"]), TerrainGenerator.VERSION)
	_clean("tv")


func test_v1_saves_migrate_as_terrain_v1() -> void:
	_clean("v1")
	var env: Dictionary = Save.build_envelope(_world(5, 6))
	env.erase("terrain_version")
	env["format_version"] = 1
	_write_raw(_path("v1"), JSON.stringify(env))
	var r: Dictionary = Save.load(_path("v1"), 1, 1)  # a game that builds terrain v1 only
	assert_true(r["ok"], str(r))
	assert_eq(r["envelope"]["format_version"], Save.FORMAT_VERSION)
	assert_eq(r["envelope"]["terrain_version"], 1)
	assert_eq(r["log"].edit_count(), 6)
	# The same v1 save under a later generator is refused, not loaded onto different ground.
	assert_eq(Save.load(_path("v1"), 2, 2)["error"], "terrain_older")
	assert_eq(Save.load(_path("v1"))["error"], "terrain_older", "this game no longer builds v1")
	_clean("v1")


func test_other_terrain_versions_are_refused_without_using_the_backup() -> void:
	_clean("tm")
	assert_true(Save.save(_path("tm"), Save.build_envelope(_world(7, 3)))["ok"])
	var r: Dictionary = Save.load(_path("tm"), TerrainGenerator.VERSION + 1, TerrainGenerator.VERSION + 1)
	assert_false(r["ok"])
	assert_eq(r["error"], "terrain_older")
	assert_eq(Save.load(_path("tm"), TerrainGenerator.VERSION - 1, TerrainGenerator.VERSION - 1)["error"], "terrain_newer")
	assert_true(Save.load(_path("tm"), TerrainGenerator.VERSION + 1, TerrainGenerator.VERSION).ok,
		"a game that builds several versions opens a world of any of them")

	# A save from newer terrain must not quietly fall back to an older, matching .bak.
	assert_true(Save.save(_path("tm"), Save.build_envelope(_world(7, 5)))["ok"]) # first save -> .bak
	var newer: Dictionary = Save.build_envelope(_world(7, 9))
	newer["terrain_version"] = TerrainGenerator.VERSION + 1
	_write_raw(_path("tm"), JSON.stringify(newer))
	r = Save.load(_path("tm"))
	assert_false(r["ok"])
	assert_eq(r["error"], "terrain_newer")
	_clean("tm")


func test_saves_keep_the_terrain_version_they_were_played_with() -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.version = TerrainGenerator.VERSION - 1  # as if continuing an older world
	var env: Dictionary = Save.build_envelope(_world(2, 2))
	TerrainGenerator.version = before
	assert_eq(env["terrain_version"], TerrainGenerator.VERSION - 1, "not silently moved to the newest terrain")
	assert_eq(Save.terrain_version_of(env), TerrainGenerator.VERSION - 1)
	assert_eq(Save.terrain_version_of({}), TerrainGenerator.VERSION)


func test_pets_catch_up_on_time_spent_offline() -> void:
	var hurt = Pet.new()
	hurt.apply_damage(1000.0)
	var lost = Pet.new()
	lost.mark_lost()
	var env: Dictionary = Save.build_envelope(_world(1, 1), [hurt, lost])
	var saved_at := float(env["saved_unix"])

	var later: Array = Save.restore_pets(env, saved_at + 3600.0)
	for p in later:
		assert_eq(p.state, Pet.State.FOLLOWING, "an hour offline is plenty for a spirit return")

	var same_moment: Array = Save.restore_pets(env, saved_at)
	assert_eq(same_moment[0].state, Pet.State.INJURED)
	assert_eq(same_moment[1].state, Pet.State.LOST)

	var clock_went_backwards: Array = Save.restore_pets(env, saved_at - 99999.0)
	assert_eq(clock_went_backwards[0].state, Pet.State.INJURED, "negative elapsed time is ignored")

	var years_later: Array = Save.restore_pets(env, saved_at + 1.0e9)
	assert_eq(years_later[0].state, Pet.State.FOLLOWING, "huge elapsed time is capped, not an infinite loop")
