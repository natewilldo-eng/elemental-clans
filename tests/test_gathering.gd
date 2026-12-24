extends "res://tests/base_test.gd"

## S2-4: drops, saplings that need soil and grow into trees, and crafting checked by the host.

const SEED := 12345


func _controller(items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


## The grass block of column x, z, and the empty cell above it. Picks columns with no flower, near
## the origin (inside the spawn clearing: no trees).
func _ground(x: int, z: int) -> Vector3i:
	for dx in range(0, 8):
		var col := TerrainGenerator.column_at(SEED, x + dx, z)
		if not col.flower:
			return Vector3i(x + dx, int(col.h), z)
	return Vector3i(x, TerrainGenerator.height_at(SEED, x, z), z)


# --- Drops -----------------------------------------------------------------------------------

func test_leaves_sometimes_give_a_sapling() -> void:
	var counts: Array = []
	for run in 2:
		var c := _controller({"leaves": 1})
		for i in 40:
			var cell := _ground(i - 20, 3) + Vector3i(0, 6, 0)
			cell.x = i - 20
			assert_true(c.request_edit(cell, TerrainGenerator.LEAVES).ok)
			assert_true(c.request_edit(cell, TerrainGenerator.AIR).ok)
		assert_eq(c.inventory.count("leaves"), 1, "each break gives its leaves back")
		counts.append(c.inventory.count("sapling"))
		c.free()
	assert_true(counts[0] >= 3 and counts[0] <= 20, "about one in four (%d of 40)" % counts[0])
	assert_eq(counts[0], counts[1], "the same edits give the same drops")


func test_bonus_drop_data_is_sound() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.bonus_drop("leaves"), {"item": "sapling", "chance": 0.25})
	assert_eq(reg.bonus_drop("stone"), {})
	for id in reg.item_ids():
		var b := reg.bonus_drop(id)
		if not b.is_empty():
			assert_true(reg.has_item(b.item), "%s drops unknown item %s" % [id, b.item])
	var odd := ItemRegistry.from_dict({"items": {"a": {"bonus_drop": {"item": "b", "chance": 7}}, "c": {"bonus_drop": "x"}}})
	assert_eq(odd.bonus_drop("a").chance, 1.0, "chance is clamped")
	assert_eq(odd.bonus_drop("c"), {}, "junk is ignored")


# --- Planting --------------------------------------------------------------------------------

func test_plants_need_soil() -> void:
	var c := _controller({"sapling": 2, "planks": 1})
	var g := _ground(2, 2)
	var on_planks := g + Vector3i(0, 2, 0)
	assert_true(c.request_edit(g + Vector3i.UP, BlockLibrary.PLANKS).ok)
	assert_eq(c.request_edit(on_planks, BlockLibrary.SAPLING).error, "needs_soil")
	assert_eq(c.request_edit(g + Vector3i(0, 5, 0), BlockLibrary.SAPLING).error, "needs_soil", "not in mid-air")
	assert_eq(c.inventory.count("sapling"), 2, "refused planting costs nothing")
	var g2 := _ground(5, -3)
	assert_true(c.request_edit(g2 + Vector3i.UP, BlockLibrary.SAPLING).ok, "grass is soil")
	assert_eq(c.inventory.count("sapling"), 1)
	c.free()


func test_plant_pops_off_when_its_ground_is_dug() -> void:
	var c := _controller({"sapling": 1})
	var g := _ground(-4, 4)
	assert_true(c.request_edit(g + Vector3i.UP, BlockLibrary.SAPLING).ok)
	assert_true(c.request_edit(g, TerrainGenerator.AIR).ok)
	assert_eq(c.block_at(g + Vector3i.UP), TerrainGenerator.AIR, "no floating sapling")
	assert_eq(c.inventory.count("sapling"), 1, "the sapling comes back")
	assert_eq(c.inventory.count("grass_block"), 1)
	c.free()


# --- Growing ---------------------------------------------------------------------------------

func _planted(items: Dictionary = {}) -> Dictionary:
	items["sapling"] = 1
	var c := _controller(items)
	var grower := SaplingGrower.new()
	grower.setup(c)
	var pos := _ground(1, -6) + Vector3i.UP
	assert_true(c.request_edit(pos, BlockLibrary.SAPLING).ok)
	return {"c": c, "g": grower, "pos": pos}


func test_sapling_grows_into_a_tree() -> void:
	var p := _planted()
	var c: BuildingController = p.c
	var grower: SaplingGrower = p.g
	var pos: Vector3i = p.pos
	assert_true(grower.waiting.has(pos), "planting starts the wait")
	assert_eq(grower.advance(SaplingGrower.GROW_SECONDS - 1.0), 0, "not yet")
	assert_eq(c.block_at(pos), BlockLibrary.SAPLING)
	assert_eq(grower.advance(SaplingGrower.GROW_JITTER + 2.0), 1)
	var tree := SaplingGrower.tree_for(pos)
	for y in range(pos.y, pos.y + int(tree.height)):
		assert_eq(c.block_at(Vector3i(pos.x, y, pos.z)), TerrainGenerator.LOG, "trunk at y %d" % y)
	var cells := SaplingGrower.tree_cells(tree)
	for cell: Vector3i in cells:
		assert_eq(c.block_at(cell), int(cells[cell]), "tree shape at %s" % cell)
	assert_true(grower.waiting.is_empty())
	assert_eq(tree, SaplingGrower.tree_for(pos), "same spot, same tree")
	grower.free()
	c.free()


func test_each_sapling_kind_grows_its_own_tree() -> void:
	var kinds := {"birch_sapling": TerrainGenerator.BIRCH_LOG, "pine_sapling": TerrainGenerator.PINE_LOG,
		"elder_sapling": TerrainGenerator.ELDER_LOG}
	var spot := 0
	for item: String in kinds:
		var c := _controller({item: 1})
		var grower := SaplingGrower.new()
		grower.setup(c)
		var block: int = c.registry.block_id(item)
		var pos := _ground(-6 + spot * 6, 6) + Vector3i.UP
		spot += 1
		assert_true(c.request_edit(pos, block).ok, "plant %s" % item)
		assert_eq(grower.advance(SaplingGrower.GROW_SECONDS + SaplingGrower.GROW_JITTER + 1.0), 1, "%s grew" % item)
		var tree := SaplingGrower.tree_for(pos, block)
		assert_eq(c.block_at(pos), kinds[item], "%s trunk" % item)
		var cells := SaplingGrower.tree_cells(tree)
		var leaves := 0
		for cell: Vector3i in cells:
			assert_eq(c.block_at(cell), int(cells[cell]), "%s shape at %s" % [item, cell])
			if int(cells[cell]) == TerrainGenerator.TREE_BLOCKS[tree.kind][1]:
				leaves += 1
		assert_true(leaves > 6, "%s has a crown of its own leaves" % item)
		grower.free()
		c.free()


func test_blocked_sapling_waits_and_builds_are_never_overwritten() -> void:
	var p := _planted({"planks": 2})
	var c: BuildingController = p.c
	var grower: SaplingGrower = p.g
	var pos: Vector3i = p.pos
	var cells := SaplingGrower.tree_cells(SaplingGrower.tree_for(pos))
	var leaf := Vector3i.ZERO
	for cell: Vector3i in cells:
		if cells[cell] == TerrainGenerator.LEAVES and cell.x != pos.x:
			leaf = cell
			break
	assert_true(c.request_edit(leaf, BlockLibrary.PLANKS).ok, "a build where a leaf would go")
	assert_true(c.request_edit(pos + Vector3i(0, 2, 0), BlockLibrary.PLANKS).ok, "a build in the trunk's way")
	assert_eq(grower.advance(SaplingGrower.GROW_SECONDS + SaplingGrower.GROW_JITTER), 0)
	assert_eq(grower.waiting.get(pos), SaplingGrower.RETRY_SECONDS, "tries again later")
	assert_true(c.request_edit(pos + Vector3i(0, 2, 0), TerrainGenerator.AIR).ok)
	assert_eq(grower.advance(SaplingGrower.RETRY_SECONDS), 1)
	assert_eq(c.block_at(pos + Vector3i(0, 2, 0)), TerrainGenerator.LOG)
	assert_eq(c.block_at(leaf), BlockLibrary.PLANKS, "the player's block is still there")
	grower.free()
	c.free()


func test_broken_sapling_stops_waiting() -> void:
	var p := _planted()
	assert_true(p.c.request_edit(p.pos, TerrainGenerator.AIR).ok)
	assert_true(p.g.waiting.is_empty())
	assert_eq(p.g.advance(1000.0), 0)
	p.g.free()
	p.c.free()


func test_saplings_in_a_loaded_world_grow_again() -> void:
	var p := _planted()
	var saved: WorldEditLog = p.c.edit_log
	var c := _controller()
	c.load_log(WorldEditLog.from_dict(saved.to_dict()).log)
	var grower := SaplingGrower.new()
	grower.setup(c)
	assert_true(grower.waiting.has(p.pos))
	assert_eq(grower.grow_all(), 1, "/grow")
	assert_eq(c.block_at(p.pos), TerrainGenerator.LOG)
	grower.free()
	c.free()
	p.g.free()
	p.c.free()


func test_growth_reaches_clients_as_world_edits() -> void:
	var p := _planted()
	var client := _controller()
	for d in p.c.edit_log.edits_since(0):
		assert_true(client.receive_delta(d).ok)
	var deltas: Array = []
	p.c.edit_applied.connect(func(d: Dictionary) -> void: deltas.append(d))
	assert_eq(p.g.grow_all(), 1)
	assert_true(deltas.size() > 10, "trunk and leaves")
	for d in deltas:
		assert_eq(d.by, BuildingController.WORLD_ID, "made by the world, not a player")
		assert_true(client.receive_delta(d).ok)
	assert_eq(client.edit_log.checksum(), p.c.edit_log.checksum(), "/hash matches")
	client.free()
	p.g.free()
	p.c.free()


# --- Crafting --------------------------------------------------------------------------------

## A host CraftSync with a joined guest (peer 2) standing on the ground near the origin.
func _host_craft(guest_items: Dictionary) -> Dictionary:
	var c := _controller({"workbench": 1})
	host.add_child(c)
	var guest := Inventory.new(c.registry)
	for item in guest_items:
		guest.add(item, guest_items[item])
	c.inventories[2] = guest
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(_ground(0, 0) + Vector3i.UP)
	var s := CraftSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	host.add_child(s)
	s.attach(c, Crafter.load_file(c.registry), 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	return {"c": c, "s": s, "body": body, "guest": guest, "mm": mm}


func _free_host_craft(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.s.free()
	h.body.free()
	h.c.free()


## A village's own workbench is part of the land, not something a player placed.
func test_a_village_workbench_is_one_to_craft_at() -> void:
	var h := _host_craft({"planks": 4, "glass": 4, "stick": 1, "wood_pickaxe": 1})
	var v: Dictionary = Villages.near(SEED, Vector2.ZERO, 2600.0)[0]
	var p: StructurePlacer.Placement = v.structures[0]
	var benches: Array = p.structure.blocks.keys().filter(func(cell: Vector3i) -> bool: return p.structure.blocks[cell] == BlockLibrary.WORKBENCH)
	assert_true(benches.size() > 0, "the village has a workbench")
	var bench: Vector3i = p.origin + benches[0]
	assert_eq(TerrainGenerator.block_at(SEED, bench.x, bench.y, bench.z), BlockLibrary.WORKBENCH)
	h.body.global_position = Vector3(bench) + Vector3(1.5, 0.0, 0.5)
	assert_true(CraftSync.stations_near(h.c, h.body.global_position).has("workbench"))
	var r: Dictionary = h.s.handle_craft(2, "lantern")
	assert_true(r.ok, str(r))
	var slot := range(Inventory.HOTBAR_SIZE).filter(func(i: int) -> bool: return h.guest.slot(i).get("item", "") == "wood_pickaxe")[0] as int
	h.guest.wear(slot)
	assert_eq(h.s.handle_mend(2, slot).error, "", "tools are mended there too")
	# Broken up, it is one no more.
	for cell: Vector3i in benches:
		h.c.world_edit(p.origin + cell, TerrainGenerator.AIR)
	assert_false(CraftSync.stations_near(h.c, h.body.global_position).has("workbench"), "broken up")
	_free_host_craft(h)


func test_lantern_needs_a_workbench_nearby() -> void:
	var h := _host_craft({"planks": 2, "glass": 4})
	var s: CraftSync = h.s
	assert_eq(s.handle_craft(99, "sticks").error, "not_joined")
	assert_eq(s.handle_craft(2, 5).error, "malformed")
	assert_eq(s.handle_craft(2, "nope").error, "unknown_recipe")
	assert_true(s.handle_craft(2, "sticks").ok, "hand recipe anywhere")
	assert_eq(h.guest.count("stick"), 4)
	assert_eq(s.handle_craft(2, "lantern").error, "missing_station")
	# The host places a workbench three blocks from the guest.
	var bench := Vector3i(h.body.global_position) + Vector3i(3, 0, 0)
	bench.y = TerrainGenerator.height_at(SEED, bench.x, bench.z) + 1
	assert_true(h.c.request_edit(bench, BlockLibrary.WORKBENCH).ok)
	assert_eq(CraftSync.stations_near(h.c, h.body.global_position), ["workbench"])
	var r := s.handle_craft(2, "lantern")
	assert_true(r.ok, str(r))
	assert_eq(h.guest.count("lantern"), 1)
	assert_eq(h.guest.count("glass"), 0)
	assert_eq(h.guest.count("stick"), 3)
	h.body.global_position += Vector3(20, 0, 0)
	assert_eq(CraftSync.stations_near(h.c, h.body.global_position), [], "walked away")
	_free_host_craft(h)


func test_client_crafts_through_the_host() -> void:
	var h := _host_craft({"log": 1})
	var client := CraftSync.new()
	host.add_child(client)
	client.attach(_controller(), h.s.crafter, 0)
	var results: Array = []
	client.craft_finished.connect(func(id: String, e: String) -> void: results.append([id, e]))
	# Stands in for ENet: the host handles the guest's request and answers that guest.
	client.transport = func(peer: int, method: StringName, args: Array) -> void:
		assert_eq([peer, method], [1, &"req_craft"])
		var r: Dictionary = h.s.handle_craft(2, args[0])
		client.craft_result(str(args[0]), str(r.error))
	client.request_craft("planks_from_log")
	client.request_craft("planks_from_log")
	assert_eq(results, [["planks_from_log", ""], ["planks_from_log", "missing_items"]])
	assert_eq(h.guest.count("planks"), 4, "the host's copy of the guest's inventory changed")
	client.building.free()
	client.free()
	_free_host_craft(h)


func test_craft_rate_limit() -> void:
	var s := CraftSync.new()
	for i in CraftSync.MAX_CRAFTS_PER_SEC:
		assert_true(s.allow_rate(2, 1000 + i))
	assert_false(s.allow_rate(2, 1500))
	assert_true(s.allow_rate(3, 1500), "other players unaffected")
	assert_true(s.allow_rate(2, 2001))
	s.free()


func test_the_recipe_book_crafts_by_hand_and_at_a_workbench() -> void:
	var c := _controller({"planks": 4})
	host.add_child(c)
	var body := Node3D.new()
	host.add_child(body)
	var s := CraftSync.new()
	s.player_for = func(_id: int) -> Node3D: return body
	host.add_child(s)
	s.attach(c, Crafter.load_file(c.registry), 1)
	var screen := InventoryScreen.new()
	screen.setup(c.inventory, c.registry, s, body)
	host.add_child(screen)
	assert_eq(screen.book_rows.size(), s.crafter.recipe_ids().size(), "one row per recipe")
	screen.open_crafting()
	assert_true(screen.is_open())
	assert_true(screen.book_rows["workbench"].get_index() < screen.book_rows["lantern"].get_index(), "what you can make now comes first")
	assert_eq(screen.book_rows["workbench"].modulate, Color.WHITE)
	assert_eq(screen.book_rows["lantern"].modulate, InventoryScreen.DIM, "the rest are greyed")
	assert_true(screen._craft_button.disabled, "nothing chosen yet")
	screen.choose("workbench")
	assert_false(screen._craft_button.disabled, "4 planks make a workbench")
	screen.craft_chosen()
	assert_eq(c.inventory.count("workbench"), 1, "crafted by hand, through the host")
	assert_true(screen._craft_button.disabled, "no planks left")
	assert_true(screen._message.text.contains("Workbench"), screen._message.text)
	# At a workbench: its recipes can be made there.
	c.inventory.add("planks", 6)
	c.inventory.add("leaves", 4)
	screen.choose("bed")
	assert_true(screen._craft_button.disabled, "a bed needs a workbench nearby")
	var bench := Vector3i(200, 60, 200)
	assert_true(c.world_edit(bench, BlockLibrary.WORKBENCH).ok)
	body.global_position = Vector3(bench) + Vector3(1.5, 0, 0.5)
	screen.refresh()
	assert_false(screen._craft_button.disabled)
	screen.craft_chosen()
	assert_eq(c.inventory.count("bed"), 1)
	screen.set_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	screen.free()
	s.free()
	body.free()
	c.free()


func test_sapling_progress_is_saved() -> void:
	var p := _planted()
	var c: BuildingController = p.c
	var grower: SaplingGrower = p.g
	var pos: Vector3i = p.pos
	grower.waiting[pos] = 40.0
	grower.advance(10.0)
	var saved := grower.to_save()
	assert_eq(saved, [[pos.x, pos.y, pos.z, 30.0]])
	# Continue: a new grower over the same world gets the saved time, not a fresh wait.
	var env := WorldSaver.make_envelope(c.edit_log, null, {}, [], {"saplings": saved})
	var loaded := WorldSaver.saplings_from(JSON.parse_string(JSON.stringify(env)))
	var again := SaplingGrower.new()
	again.setup(c)
	again.load_timers(loaded)
	assert_near(float(again.waiting[pos]), 30.0, 0.01)
	again.load_timers([[pos.x, pos.y, pos.z, 99999.0], [0, 0, 0, 5.0]])
	assert_near(float(again.waiting[pos]), SaplingGrower.GROW_SECONDS + SaplingGrower.GROW_JITTER, 0.01, "kept within the normal wait")
	assert_false(again.waiting.has(Vector3i.ZERO), "no sapling there: ignored")
	assert_eq(WorldSaver.saplings_from({"saplings": [[1, 2, 3], "x", [1, 2, 3, "4"], [1, 2, 3, 4]]}), [[1, 2, 3, 4]], "junk skipped")
	assert_eq(WorldSaver.saplings_from({}), [])
	grower.free()
	again.free()
	c.free()
