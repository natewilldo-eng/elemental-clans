extends "res://tests/base_test.gd"

## T6: the host's world is saved (edits, seed, host inventory) and comes back on Continue.
## Uses its own world names under user://worlds and deletes them afterwards.

const SEED := 4242
const MenuScript := preload("res://scripts/ui/main_menu.gd")


func _name(tag: String) -> String:
	return "test_t6_%s" % tag


func _cleanup(world_name: String) -> void:
	var p := WorldSaver.path_for(world_name)
	for f in [p, p + ".bak", p + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _host_world(edits: int, planks: int = 7) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	inv.add("planks", planks)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	for i in edits:
		var top := Vector3i(i, TerrainGenerator.height_at(SEED, i, 3), 3)
		assert_true(c.request_edit(top, TerrainGenerator.AIR).ok)
	return c


func _saver(world_name: String, c: BuildingController) -> WorldSaver:
	var s := WorldSaver.new()
	s.setup(WorldSaver.path_for(world_name), c, c.inventory)
	return s


func test_the_autosave_is_written_beside_the_game() -> void:
	var n := _name("beside")
	_cleanup(n)
	var c := _host_world(5, 9)
	var s := _saver(n, c)
	var pets := [{"id": "a", "name": "Before"}]
	s.pets = func() -> Array: return pets
	var told: Array = []
	s.saved.connect(func(r: Dictionary) -> void: told.append(r.ok))
	s.save_beside()
	pets[0].name = "After"  # (the world goes on while it is written)
	c.request_edit(Vector3i(0, TerrainGenerator.height_at(SEED, 0, 3) + 1, 3), BlockLibrary.PLANKS)
	s._finish()
	assert_eq(told, [true])
	var r := WorldSave.load(s.path)
	assert_true(r.ok, str(r.error))
	assert_eq(r.envelope.pets[0].name, "Before", "as it was when the save began")
	var before: int = (r.log as WorldEditLog).seq
	# Saving on the way out waits for it, and is the one that counts.
	s.save_beside()
	assert_true(s.save_now().ok)
	assert_eq(s._task, -1)
	assert_eq(told, [true, true, true])
	r = WorldSave.load(s.path)
	assert_eq(r.envelope.pets[0].name, "After")
	assert_true((r.log as WorldEditLog).seq > before)
	# And one that is dropped in the middle leaves nothing running and a sound file.
	s.save_beside()
	s.free()
	assert_true(WorldSave.load(WorldSaver.path_for(n)).ok)
	c.free()
	_cleanup(n)


func test_save_and_continue_round_trip() -> void:
	var n := _name("roundtrip")
	_cleanup(n)
	assert_false(WorldSaver.has_save(n))
	var c := _host_world(5, 9)
	c.request_edit(Vector3i(0, TerrainGenerator.height_at(SEED, 0, 3) + 1, 3), BlockLibrary.PLANKS)
	var s := _saver(n, c)
	assert_true(s.save_now().ok)
	assert_true(WorldSaver.has_save(n))

	var r := WorldSave.load(WorldSaver.path_for(n))
	assert_true(r.ok, str(r.get("error")))
	assert_false(r.used_backup)
	assert_true(r.log.equals(c.edit_log), "every edit, the seq and the seed come back")
	assert_eq(r.log.world_seed, SEED)
	assert_eq(r.envelope.pets, [], "no pets yet")
	var inv := WorldSaver.inventory_from(r.envelope, c.registry)
	assert_eq(inv.count("planks"), 8, "host inventory restored")
	assert_eq(inv.count("grass_block") + inv.count("packed_dirt"), 5, "what was dug (the spawn path may cross it)")

	# Continue: a fresh host controller adopts the save and keeps counting from its seq.
	var resumed := BuildingController.new()
	resumed.setup(SEED, c.registry, inv)
	resumed.load_log(r.log)
	assert_eq(resumed.edit_log.checksum(), c.edit_log.checksum())
	assert_eq(resumed.block_at(Vector3i(1, TerrainGenerator.height_at(SEED, 1, 3), 3)), TerrainGenerator.AIR)
	assert_true(resumed.request_edit(Vector3i(9, TerrainGenerator.height_at(SEED, 9, 3), 3), TerrainGenerator.AIR).ok)
	assert_eq(resumed.edit_log.seq, 7, "new edits continue the saved sequence")
	s.free()
	c.free()
	resumed.free()
	_cleanup(n)


func test_deleted_main_file_loads_from_backup() -> void:
	var n := _name("backup")
	_cleanup(n)
	var c := _host_world(2)
	var s := _saver(n, c)
	s.save_now()
	var first := c.edit_log.checksum()
	c.request_edit(Vector3i(20, TerrainGenerator.height_at(SEED, 20, 3), 3), TerrainGenerator.AIR)
	s.save_now()  # the first save is now the .bak
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldSaver.path_for(n)))
	assert_true(WorldSaver.has_save(n), "a backup alone still counts as a save")
	var r := WorldSave.load(WorldSaver.path_for(n))
	assert_true(r.ok)
	assert_true(r.used_backup)
	assert_eq(r.log.checksum(), first, "the previous save comes back")
	assert_true(Strings.has("save.used_backup"))
	s.free()
	c.free()
	_cleanup(n)


func test_damaged_and_newer_saves_give_clear_messages() -> void:
	var n := _name("bad")
	_cleanup(n)
	var p := WorldSaver.path_for(n)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WorldSaver.WORLDS_DIR))
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	var r := WorldSave.load(p)
	assert_eq(r.error, "corrupt")
	assert_eq(MenuScript.load_error_message(r.error), Strings.t("save.corrupt"))

	f = FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format_version": WorldSave.FORMAT_VERSION + 1, "world": {}}))
	f.close()
	r = WorldSave.load(p)
	assert_eq(r.error, "newer_version")
	assert_true(MenuScript.load_error_message(r.error).contains("newer version"))

	var env := WorldSave.build_envelope(WorldEditLog.new(1), [])
	env["terrain_version"] = TerrainGenerator.VERSION + 1
	f = FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify(env))
	f.close()
	r = WorldSave.load(p)
	assert_eq(r.error, "terrain_newer")
	assert_eq(MenuScript.load_error_message(r.error), Strings.t("save.terrain_newer"))
	assert_eq(MenuScript.load_error_message("terrain_older"), Strings.t("save.terrain_older"))

	assert_eq(MenuScript.load_error_message("not_found"), Strings.t("save.not_found"))
	assert_true(MenuScript.load_error_message("weird").contains("weird"), "unknown errors still say something")
	_cleanup(n)


func test_old_saves_without_inventory_still_load() -> void:
	var c := _host_world(1)
	var env := WorldSave.build_envelope(c.edit_log, [])  # a plain v1 envelope, no host_inventory
	assert_eq(WorldSaver.inventory_from(env, c.registry), null, "the world falls back to the starter kit")
	assert_true(WorldSaver.make_envelope(c.edit_log, c.inventory).has("host_inventory"))
	c.free()


func test_saves_when_leaving_the_world() -> void:
	var n := _name("exit")
	_cleanup(n)
	var c := _host_world(3)
	var s := _saver(n, c)
	host.add_child(s)
	assert_eq(s.get_node("Autosave").wait_time, 120.0, "autosave every 2 minutes")
	var count := [0]
	s.saved.connect(func(_r: Dictionary) -> void: count[0] += 1)
	host.remove_child(s)  # the world closes or is left
	assert_eq(count[0], 1)
	assert_true(WorldSave.load(WorldSaver.path_for(n)).ok)
	s.free()  # no second save on free
	assert_eq(count[0], 1)
	c.free()
	_cleanup(n)


func test_world_names_become_safe_file_names() -> void:
	assert_eq(WorldSaver.path_for("world"), "user://worlds/world.json")
	assert_false(WorldSaver.path_for("../../evil").contains("/../"))
	assert_false(WorldSaver.path_for("a:b").get_file().contains(":"))


func test_loaded_world_is_sent_whole_to_joiners() -> void:
	# After Continue the host has no journal, so a client that is behind gets a snapshot.
	var c := _host_world(4)
	var restored := BuildingController.new()
	restored.setup(SEED, c.registry, c.inventory)
	restored.load_log(WorldEditLog.from_dict(c.edit_log.to_dict()).log)
	assert_eq(restored.edit_log.edits_since(0), null)
	assert_eq(restored.edit_log.edits_since(4), [])
	c.free()
	restored.free()
