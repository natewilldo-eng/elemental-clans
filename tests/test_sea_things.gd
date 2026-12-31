extends "res://tests/base_test.gd"
## S24-4: aquariums, the harbour bell and the air stone.

const SEED := 12345


func _world() -> BuildingController:
	var c := BuildingController.new()
	var reg := ItemRegistry.load_file()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func test_the_blocks_items_and_recipes_belong_together() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq([reg.block_id("aquarium"), reg.block_id("harbour_bell"), reg.block_id("air_stone")], [BlockLibrary.AQUARIUM, BlockLibrary.HARBOUR_BELL, BlockLibrary.AIR_STONE])
	for item: String in ["aquarium", "harbour_bell", "air_stone"]:
		assert_true(ItemIcons.image_for(item, reg) != null and Strings.has("item.tip." + item), item)
		assert_true((JsonUtil.read_file("res://data/recipes.json").recipes as Array).any(func(r: Dictionary) -> bool: return (r.outputs as Dictionary).has(item)), item)


func test_an_air_stone_gives_air_as_high_as_the_water_goes() -> void:
	var c := _world()
	var s := SeaThings.new()
	host.add_child(s)
	c.world_edit(Vector3i(5, 60, 5), BlockLibrary.AIR_STONE)
	s.setup(c, 1)
	for y in range(61, 66):
		c.world_edit(Vector3i(5, y, 5), TerrainGenerator.WATER)
	assert_true(s.has_air(Vector3(5.5, 61.5, 5.5)) and s.has_air(Vector3(6.6, 65.0, 5.5)))
	assert_false(s.has_air(Vector3(8.5, 62.0, 5.5)), "beside the stream")
	assert_false(s.has_air(Vector3(5.5, 59.0, 5.5)))
	c.world_edit(Vector3i(5, 63, 5), TerrainGenerator.STONE)
	assert_false(s.has_air(Vector3(5.5, 65.0, 5.5)), "a ceiling stops it")
	assert_true(s.has_air(Vector3(5.5, 62.5, 5.5)))
	c.world_edit(Vector3i(5, 60, 5), TerrainGenerator.AIR)
	assert_false(s.has_air(Vector3(5.5, 61.5, 5.5)), "it is gone")
	s.free()
	c.free()


func test_the_bell_rings_for_everybody() -> void:
	var c := _world()
	var s := SeaThings.new()
	var sent := []
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(5, 60, 7)
	s.player_for = func(_p: int) -> Node3D: return body
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.setup(c, 1)
	var cell := Vector3i(5, 60, 5)
	assert_eq([s.handle_ring(2, "x", 0), s.handle_ring(2, cell, 0), s.handle_ring(2, cell + Vector3i(40, 0, 0), 0)], ["malformed", "gone", "too_far"])
	c.world_edit(cell, BlockLibrary.HARBOUR_BELL)
	assert_eq([s.handle_ring(2, cell, 1000), s.handle_ring(3, cell, 1100), s.handle_ring(3, cell, 2000)], ["", "too_fast", ""])
	assert_eq(sent, [[0, &"rang", [cell]], [0, &"rang", [cell]]])
	s.free()
	body.free()
	c.free()
