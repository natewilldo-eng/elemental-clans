extends "res://tests/base_test.gd"

## S5-27: the players' own chests: what is in them is the host's, shared, saved and never lost.

const CELL := Vector3i(3, 60, 3)


func _world(peers: Array = [1, 7]) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var b := BuildingController.new()
	b.setup(12345, reg, Inventory.new(reg))
	host.add_child(b)
	var bodies := {}
	for peer: int in peers:
		if peer != 1:
			b.inventories[peer] = Inventory.new(reg)
		var n := Node3D.new()
		host.add_child(n)
		n.global_position = Vector3(3.5, 60, 5.5)
		bodies[peer] = n
	var sent: Array = []
	var s := StorageSync.new()
	s.player_for = func(peer: int) -> Node3D: return bodies.get(peer)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(s)
	s.setup(b, 1)
	s.set_process(false)
	b.world_edit(CELL, BlockLibrary.CHEST)
	return {"b": b, "s": s, "bodies": bodies, "sent": sent}


func _free(w: Dictionary) -> void:
	w.s.free()
	w.b.free()
	for n: Node in w.bodies.values():
		n.free()


func test_things_go_in_and_out_and_everyone_looking_sees_it() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var ada: Inventory = w.b.inventories[1]
	var bo: Inventory = w.b.inventories[7]
	ada.add("planks", 40)
	assert_false(s.handle_move(1, 0, StorageSync.CHEST_FROM), "not before opening it")
	assert_eq([s.handle_open(1, CELL), s.handle_open(7, CELL)], ["", ""])
	w.sent.clear()
	assert_true(s.handle_move(1, 0, StorageSync.CHEST_FROM + 4))
	assert_eq(ada.count("planks"), 0)
	var told: Array = w.sent.filter(func(m: Array) -> bool: return m[1] == &"storage_now").map(func(m: Array) -> int: return m[0])
	assert_true(told.has(1) and told.has(7), "both looking are told")
	assert_true(s.handle_send(7, StorageSync.CHEST_FROM + 4), "and the other one takes it")
	assert_eq(bo.count("planks"), 40)
	assert_true(s.chests[CELL].is_empty())
	assert_false(s.handle_send(1, StorageSync.CHEST_FROM + 4), "it is gone: nobody gets it twice")
	assert_true(s.handle_send(7, 0), "and back again")
	assert_eq([bo.count("planks"), s.chests[CELL].count("planks")], [0, 40])
	_free(w)


func test_nothing_is_made_or_lost_however_things_are_moved() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var pack: Inventory = w.b.inventories[7]
	for item: String in ["planks", "stone", "lantern", "dirt", "bed"]:
		pack.add(item, 150 if item != "bed" else 3)
	s.handle_open(7, CELL)
	var before := {}
	for item: String in ["planks", "stone", "lantern", "dirt", "bed"]:
		before[item] = pack.count(item)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 3000:
		if rng.randf() < 0.3:
			s.handle_send(7, rng.randi_range(-3, 66))
		else:
			s.handle_move(7, rng.randi_range(-3, 66), rng.randi_range(-3, 66))
	for item: String in before:
		assert_eq(pack.count(item) + s.chests[CELL].count(item), before[item], item)
	for bad: Variant in [null, "3", 1.5, [1]]:
		assert_false(s.handle_move(7, bad, 1) or s.handle_move(7, 1, bad) or s.handle_send(7, bad))
	_free(w)


func test_a_full_chest_stays_and_an_empty_one_comes_away() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var pack: Inventory = w.b.inventories[7]
	pack.add("berries", 5)
	s.handle_open(7, CELL)
	s.handle_send(7, 0)
	assert_eq(w.b.host_edit(7, CELL, 0, null, pack).error, "chest_full")
	assert_eq(w.b.world_edit(CELL, 0).error, "chest_full", "nor does the world take it")
	assert_true(BlockLibrary.is_chest(w.b.block_at(CELL)))
	s.handle_send(7, StorageSync.CHEST_FROM)
	s.handle_open(1, CELL)
	w.sent.clear()
	assert_true(w.b.host_edit(7, CELL, 0, null, pack).ok)
	assert_eq(pack.count("chest"), 1)
	assert_true(w.sent.has([1, &"storage_shut", ["gone"]]), "whoever still looks in it is told")
	assert_eq([s.chests.size(), s.looking.size()], [0, 0])
	assert_eq(s.handle_open(7, CELL), "gone")
	_free(w)


func test_only_from_near_and_it_shuts_when_you_leave() -> void:
	var w := _world()
	var s: StorageSync = w.s
	assert_eq(s.handle_open(9, CELL), "too_far", "nobody there")
	assert_eq(s.handle_open(7, "x"), "malformed")
	s.handle_open(7, CELL)
	w.b.inventories[7].add("dirt", 3)
	w.bodies[7].global_position = Vector3(30, 60, 3)
	assert_false(s.handle_send(7, 0))
	assert_true(w.sent.has([7, &"storage_shut", ["too_far"]]))
	assert_false(s.looking.has(7))
	_free(w)


func test_saved_and_loaded() -> void:
	var w := _world()
	var s: StorageSync = w.s
	w.b.inventories[7].add("sea_glass", 9)
	s.handle_open(7, CELL)
	s.handle_send(7, 0)
	s.handle_open(7, CELL + Vector3i(0, 0, 0))
	var text := JSON.stringify(s.to_save())
	var again := StorageSync.new()
	again.setup(w.b, 1, JsonUtil.parse(text))
	assert_eq(again.chests[CELL].count("sea_glass"), 9)
	assert_eq(again.why_kept(CELL), "chest_full")
	again.free()
	var bad := StorageSync.new()
	bad.setup(w.b, 1, [null, 3, {}, {"pos": [1, 2], "items": {}}, {"pos": [1, "a", 2], "items": {}}, {"pos": [1, 2, 3], "items": 4}])
	assert_eq(bad.chests.size(), 0)
	bad.free()
	assert_eq(WorldSave.migrate({"format_version": 15}).envelope.get("storage"), [], "older worlds have none")
	_free(w)


func test_it_faces_whoever_placed_it() -> void:
	for i in 4:
		var id := BlockLibrary.placed(BlockLibrary.CHEST, BlockLibrary.DIRS[i])
		assert_eq([id, BlockLibrary.item_block(id), BlockLibrary.is_chest(id)], [BlockLibrary.CHEST + i, BlockLibrary.CHEST, true])
		assert_eq(BlockLibrary.tiles_for(id).count(BlockTextures.Tile.CHEST_FRONT), 1, "one front")
	assert_eq(BlockLibrary.tiles_for(BlockLibrary.CHEST)[VoxelBlockyModel.SIDE_NEGATIVE_X], BlockTextures.Tile.CHEST_FRONT, "looking along +x: its front is at -x")


func test_the_screen() -> void:
	var w := _world([1])
	var s: StorageSync = w.s
	s.transport = Callable()  # the host's own player
	var pack: Inventory = w.b.inventories[1]
	pack.add("planks", 12)
	var screen := StorageScreen.new()
	screen.setup(s, pack, w.b.registry)
	host.add_child(screen)
	s.request_open(CELL)
	assert_true(screen.is_open())
	screen.click(0)
	screen.click(StorageSync.CHEST_FROM + 2)
	assert_eq(screen.slot(StorageSync.CHEST_FROM + 2), {"item": "planks", "count": 12}, "picked up and put in")
	screen.click(StorageSync.CHEST_FROM + 2, true)
	assert_eq(pack.count("planks"), 12, "Shift sends it back")
	screen.set_open(false)
	assert_eq([s.open_cell, s.looking.size()], [null, 0])
	s.receive_now(CELL, {"slots": []})
	assert_false(screen.is_open(), "news that comes late does not open it again")
	screen.free()
	_free(w)
