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


## Two chests side by side as a player places them, facing -z (looked at along +z): the second one goes to the left of the first.
func _double(w: Dictionary) -> Vector3i:
	var pack: Inventory = w.b.inventories[7]
	w.b.change_chest(CELL, BlockLibrary.CHEST + 2)  # (with what is in it)
	pack.add("chest", 3)
	var left := CELL + Vector3i(1, 0, 0)
	assert_true(w.b.host_edit(7, left, BlockLibrary.CHEST, Vector3(left) + Vector3(2.5, 1.6, 1.0), pack).ok)
	return left


func test_two_side_by_side_are_one_with_twice_the_room() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var pack: Inventory = w.b.inventories[7]
	s.handle_open(7, CELL)
	pack.add("berries", 5)
	s.handle_send(7, 0)
	w.sent.clear()
	var left := _double(w)
	assert_eq([w.b.block_at(left), w.b.block_at(CELL)], [BlockLibrary.CHEST_LEFT + 2, BlockLibrary.CHEST_RIGHT + 2], "it turns to the one that stands")
	assert_eq((w.sent[-1][2][1].slots as Array).size(), 54, "whoever looks sees it grow")
	assert_eq([s.halves(left), s.halves(CELL)], [[left, CELL] as Array[Vector3i], [left, CELL] as Array[Vector3i]])
	assert_eq(w.sent[-1][2][1].slots[StorageSync.SLOTS], {"item": "berries", "count": 5}, "what was in it is still in its half")
	# Both halves, from either.
	pack.remove("chest", 2)
	pack.add("dirt", 7)
	pack.add("berries", 2)
	s.handle_open(1, left)
	assert_true(s.handle_send(7, _slot_of(pack, "berries")))
	assert_eq((s.chests[CELL] as Inventory).count("berries"), 7, "to more of the same")
	assert_true(s.handle_move(7, _slot_of(pack, "dirt"), StorageSync.CHEST_FROM + 53))
	assert_true(s.handle_move(1, StorageSync.CHEST_FROM + 53, StorageSync.CHEST_FROM), "across the middle")
	assert_eq((s.chests[left] as Inventory).slot(0), {"item": "dirt", "count": 7})
	assert_false(s.handle_move(1, StorageSync.CHEST_FROM, StorageSync.CHEST_FROM + 54), "there is no more than that")
	# A third one stands alone, a half with things in it stays, and an empty half comes away.
	pack.add("chest", 1)
	var third := left + Vector3i(1, 0, 0)
	assert_true(w.b.host_edit(7, third, BlockLibrary.CHEST, Vector3(third) + Vector3(0.5, 1.6, -2.0), pack).ok)
	assert_eq(w.b.block_at(third), BlockLibrary.CHEST + 2)
	assert_eq([w.b.host_edit(7, left, 0, null, pack).error, w.b.host_edit(7, CELL, 0, null, pack).error], ["chest_top_full", "chest_bottom_full"])
	s.handle_send(1, StorageSync.CHEST_FROM)
	w.sent.clear()
	assert_true(w.b.host_edit(7, left, 0, null, pack).ok)
	assert_eq([w.b.block_at(CELL), (s.chests[CELL] as Inventory).count("berries")], [BlockLibrary.CHEST + 2, 7], "the other is a chest of its own again")
	assert_true(w.sent.has([1, &"storage_shut", ["gone"]]))
	assert_eq((w.sent.filter(func(m: Array) -> bool: return m[0] == 7)[-1][2][1].slots as Array).size(), StorageSync.SLOTS)
	_free(w)


func _slot_of(inv: Inventory, item: String) -> int:
	for i in inv.slot_count():
		if inv.slot(i).get("item") == item:
			return i
	return -1


func test_a_hammer_joins_and_parts_them() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var pack: Inventory = w.b.inventories[7]
	pack.add("builders_hammer", 1)
	for way in 4:
		var right := CELL + BlockLibrary.chest_right(way)
		w.b.world_edit(CELL, BlockLibrary.CHEST + way)
		w.b.world_edit(right, BlockLibrary.CHEST + way)
		s.handle_open(7, right)
		pack.add("dirt", 4)
		s.handle_send(7, _slot_of(pack, "dirt"))
		assert_true(w.b.host_work(7, CELL, null, pack, 0).ok, "with things in one")
		assert_eq(s.halves(CELL), [CELL, right] as Array[Vector3i], "way %d" % way)
		assert_eq(BlockLibrary.item_block(w.b.block_at(right)), BlockLibrary.CHEST)
		assert_true(w.b.host_work(7, right, null, pack, 0).ok)
		assert_eq([w.b.block_at(CELL), w.b.block_at(right)], [BlockLibrary.CHEST + way, BlockLibrary.turned(BlockLibrary.CHEST + way)])
		assert_eq((s.chests[right] as Inventory).count("dirt"), 4)
		s.handle_send(7, StorageSync.CHEST_FROM)
		pack.remove("dirt", 4)
		w.b.world_edit(right, 0)
	# Saved by half, and one again after loading.
	var left := CELL + Vector3i(1, 0, 0)
	w.b.world_edit(CELL, BlockLibrary.CHEST_RIGHT + 2)
	w.b.world_edit(left, BlockLibrary.CHEST_LEFT + 2)
	s.handle_open(7, CELL)
	pack.add("dirt", 4)
	s.handle_move(7, _slot_of(pack, "dirt"), StorageSync.CHEST_FROM + 30)
	var saved := s.to_save()
	s.chests.clear()
	s.load_saved(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(s._all_in(left).slots[30], {"item": "dirt", "count": 4})
	_free(w)


func test_the_screen_of_a_double_chest() -> void:
	var w := _world([1])
	var s: StorageSync = w.s
	s.transport = Callable()
	w.b.world_edit(CELL, BlockLibrary.CHEST_RIGHT + 2)
	w.b.world_edit(CELL + Vector3i(1, 0, 0), BlockLibrary.CHEST_LEFT + 2)
	var pack: Inventory = w.b.inventories[1]
	pack.add("planks", 12)
	var screen := StorageScreen.new()
	screen.setup(s, pack, w.b.registry)
	host.add_child(screen)
	s.request_open(CELL)
	assert_true(screen.is_open() and screen.slots[-1].visible)
	screen.click(0)
	screen.click(StorageSync.CHEST_FROM + 53)
	assert_eq(screen.slot(StorageSync.CHEST_FROM + 53), {"item": "planks", "count": 12})
	screen.set_open(false)
	w.b.world_edit(CELL + Vector3i(1, 0, 0), 0)
	s.request_open(CELL)
	assert_false(screen.slots[-1].visible, "half of it is gone")
	screen.free()
	_free(w)


func test_sorting_a_chest_and_putting_away_what_matches() -> void:
	var w := _world()
	var s: StorageSync = w.s
	var pack: Inventory = w.b.inventories[7]
	assert_false(s.handle_tidy(7) or s.handle_stow(7), "not without looking in one")
	var left := _double(w)
	s.handle_open(7, left)
	var a: Inventory = s._inside(left)
	var b: Inventory = s._inside(CELL)
	b._slots[5] = {"item": "planks", "count": 30}
	b._slots[9] = {"item": "dirt", "count": 50}
	a._slots[20] = {"item": "planks", "count": 40}
	a._slots[3] = {"item": "stone_axe", "count": 1, "wear": 7}
	assert_true(s.handle_tidy(7))
	var all: Array = s._all_in(left).slots.filter(func(x: Dictionary) -> bool: return not x.is_empty())
	assert_eq(all.size(), 4)
	assert_eq([a.count("planks") + b.count("planks"), a.count("dirt"), b.is_empty()], [70, 50, true], "all in the first rows")
	assert_true(all.has({"item": "planks", "count": 64}) and all.has({"item": "planks", "count": 6}) and all.has({"item": "stone_axe", "count": 1, "wear": 7}), str(all))
	assert_false(s.handle_tidy(7), "it is in order")
	# What matches goes in; the hotbar, tools and the rest stay.
	pack._slots.fill({})
	pack._slots[0] = {"item": "planks", "count": 10}
	pack._slots[12] = {"item": "planks", "count": 60}
	pack._slots[13] = {"item": "berries", "count": 3}
	pack._slots[14] = {"item": "stone_axe", "count": 1}
	assert_true(s.handle_stow(7))
	assert_eq([a.count("planks"), pack.count("planks"), pack.count("berries"), pack.count("stone_axe")], [130, 10, 3, 1])
	assert_false(s.handle_stow(7))
	_free(w)


func test_tidying_loses_nothing() -> void:
	var reg := ItemRegistry.load_file()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ids: Array = reg.item_ids()
	for round in 30:
		var parts: Array = [Inventory.new(reg, 27), Inventory.new(reg, 27)]
		var had := {}
		for inv: Inventory in parts:
			for i in 27:
				if rng.randf() < 0.8:
					var item: String = ids[rng.randi() % mini(ids.size(), 25)]
					var n := rng.randi_range(1, reg.max_stack(item))
					inv._slots[i] = {"item": item, "count": n}
					had[item] = int(had.get(item, 0)) + n
		Inventory.tidy(parts)
		for item: String in had:
			assert_eq((parts[0] as Inventory).count(item) + (parts[1] as Inventory).count(item), had[item], item)
