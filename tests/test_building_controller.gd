extends "res://tests/base_test.gd"

## BuildingController is the single edit path: these check its inventory rules and that the log,
## the overlay and the generator agree. Runs without a VoxelTerrain (edits are recorded only).
const SEED := 12345


func _make(items: Dictionary = {}) -> BuildingController:
	var registry := ItemRegistry.load_file()
	var inv := Inventory.new(registry)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, registry, inv)
	return c


func _surface(x: int, z: int) -> Vector3i:
	return Vector3i(x, TerrainGenerator.height_at(SEED, x, z), z)


func test_break_drops_the_terrain_block_item() -> void:
	var c := _make()
	var top := _surface(3, 4)
	assert_true(c.request_edit(top, TerrainGenerator.AIR).ok)
	assert_eq(c.inventory.count("grass_block"), 1)
	assert_true(c.request_edit(top + Vector3i.DOWN, TerrainGenerator.AIR).ok)
	assert_eq(c.inventory.count("dirt"), 1)
	assert_eq(c.edit_log.edit_count(), 2)
	assert_eq(c.block_at(top), TerrainGenerator.AIR)
	c.free()


func test_place_consumes_one_item_and_needs_one() -> void:
	var c := _make({"planks": 2})
	var above := _surface(0, 0) + Vector3i.UP
	assert_true(c.request_edit(above, BlockLibrary.PLANKS).ok)
	assert_eq(c.inventory.count("planks"), 1)
	assert_eq(c.block_at(above), BlockLibrary.PLANKS)
	var r := c.request_edit(above + Vector3i.UP, BlockLibrary.GLASS)
	assert_eq(r, {"ok": false, "error": "no_item"})
	assert_eq(c.edit_log.edit_count(), 1)
	c.free()


func test_breaking_a_placed_block_returns_it() -> void:
	var c := _make({"glass": 1})
	var above := _surface(-7, 9) + Vector3i.UP
	assert_true(c.request_edit(above, BlockLibrary.GLASS).ok)
	assert_eq(c.inventory.count("glass"), 0)
	assert_true(c.request_edit(above, TerrainGenerator.AIR).ok)
	assert_eq(c.inventory.count("glass"), 1)
	c.free()


func test_rejected_edits_change_nothing() -> void:
	# An item whose block id (240) the library has no model for.
	var c := _make({"stone": 5})
	c.registry._items["mystery"] = {"name": "Mystery", "max_stack": 64, "block_id": 240, "bonus_drop": {}}
	c.inventory.add("mystery", 1)
	var rejections: Array = []
	c.edit_rejected.connect(func(e: String) -> void: rejections.append(e))
	var air := _surface(1, 1) + Vector3i.UP * 3
	assert_eq(c.request_edit(air, TerrainGenerator.AIR).error, "no_change")  # already air
	assert_eq(c.request_edit(Vector3i(0, 1000, 0), TerrainGenerator.STONE).error, "out_of_bounds")
	# Too far from the player (eye 50 blocks away).
	var far := c.request_edit(air, TerrainGenerator.STONE, Vector3(air) + Vector3(50, 0, 0))
	assert_eq(far.error, "out_of_reach")
	# Ids the mesher cannot draw are refused even if an item maps to them.
	# (The player holds one, so only the library check can refuse it.)
	assert_eq(c.request_edit(air, 240).error, "invalid_block")
	assert_eq(c.inventory.count("stone"), 5)
	assert_eq(c.inventory.count("mystery"), 1)
	assert_eq(c.edit_log.edit_count(), 0)
	assert_eq(rejections.size(), 4)
	c.free()


func test_generator_reloads_edited_chunks_with_their_edits() -> void:
	var c := _make({"planks": 1})
	var top := _surface(5, 5)
	assert_true(c.request_edit(top, TerrainGenerator.AIR).ok)
	assert_true(c.request_edit(top + Vector3i.UP * 2, BlockLibrary.PLANKS).ok)
	var origin := WorldEditLog.chunk_of(top) * WorldEditLog.CHUNK_SIZE
	var buffer := VoxelBuffer.new()
	buffer.create(16, 16, 16)
	SeedVoxelGenerator.new(SEED, c.overlay).generate_block(buffer, origin, 0)
	for pos in [top, top + Vector3i.UP * 2, top + Vector3i.DOWN]:
		var local: Vector3i = pos - origin
		if local.y >= 0 and local.y < 16:
			assert_eq(buffer.get_voxel(local.x, local.y, local.z, VoxelBuffer.CHANNEL_TYPE), c.block_at(pos), str(pos))
	c.free()


func test_library_draws_every_placeable_item() -> void:
	var registry := ItemRegistry.load_file()
	var ids := BlockLibrary.block_ids()
	for item: String in registry.item_ids():
		if registry.block_id(item) >= 0:
			assert_true(registry.block_id(item) in ids, item)


func test_mouse_wheel_steps_through_the_hotbar_and_wraps() -> void:
	var n := Inventory.HOTBAR_SIZE
	assert_eq(BlockInteractor.scrolled(0, 1, n), 1, "wheel down: next slot")
	assert_eq(BlockInteractor.scrolled(0, -1, n), n - 1, "wheel up from the first slot: the last")
	assert_eq(BlockInteractor.scrolled(n - 1, 1, n), 0, "wheel down from the last slot: the first")


func test_remembered_columns_give_what_the_seed_gives() -> void:
	var c := BuildingController.new()
	c.setup(12345, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	var wrong := 0
	for round in 2:
		for x in range(-40, 40, 7):
			for z in range(-40, 40, 7):
				for y in range(0, 60, 3):
					if c.block_at(Vector3i(x, y, z)) != TerrainGenerator.block_at(12345, x, y, z):
						wrong += 1
	assert_eq(wrong, 0)
	var top := Vector3i(3, TerrainGenerator.height_at(12345, 3, 3), 3)
	assert_true(c.world_edit(top, TerrainGenerator.AIR).ok)
	assert_eq(c.block_at(top), TerrainGenerator.AIR, "an edit comes before what is remembered")
	c.free()
