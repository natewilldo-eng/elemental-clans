extends "res://tests/base_test.gd"
## S27-5: what comes home from Sandhallow: painted tiles and sandstone to build with, palms and cactus to plant, and a fountain.

const SEED := 12345


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func test_everything_can_be_made_built_with_and_taken_up() -> void:
	var reg := ItemRegistry.load_file()
	var recipes: Dictionary = JsonUtil.read_file("res://data/recipes.json")
	var blocks := {"sand_slab": BlockLibrary.SAND_SLAB, "sand_stairs": BlockLibrary.SAND_STAIRS, "sand_column": BlockLibrary.SAND_COLUMN, "fountain": BlockLibrary.FOUNTAIN,
		"sand_bricks": TerrainGenerator.SAND_BRICKS, "sandstone": TerrainGenerator.SANDSTONE}
	var tiles := ["red_tile", "gold_tile", "green_tile", "blue_tile", "violet_tile", "white_tile"]
	for i in 6:
		blocks[tiles[i]] = BlockLibrary.PAINTED_TILE + i
	for item: String in blocks:
		assert_eq(reg.block_id(item), blocks[item], item)
		assert_eq(BlockLibrary.item_block(blocks[item]), blocks[item], item)
		assert_true((recipes.recipes as Array).any(func(r: Dictionary) -> bool: return r.outputs.has(item)), item)
	assert_eq(BlockLibrary.item_block(BlockLibrary.SAND_STAIRS + 3), BlockLibrary.SAND_STAIRS)
	assert_eq(BlockLibrary.joined(BlockLibrary.SAND_SLAB, BlockLibrary.TOP_SAND_SLAB), TerrainGenerator.SAND_BRICKS)
	assert_eq(BlockLibrary.item_block(BlockLibrary.LYING_PALM + 1), TerrainGenerator.PALM_LOG)
	assert_eq(BlockLibrary.item_block(TerrainGenerator.FRUIT_CACTUS), TerrainGenerator.CACTUS)
	assert_true(Meals.is_food("cactus_fruit") or Meals.look("cactus_fruit").size() > 0)
	for key: String in ["ui.interact.cactus", "item.tip.palm_sapling", "item.tip.fountain", "item.tip.cactus_fruit"]:
		assert_true(Strings.has(key), key)


func _cactus(c: BuildingController, ground: int) -> Vector3i:
	var at := Vector3i(40, 150, 40)
	c.world_edit(at + Vector3i.DOWN, ground)
	c.world_edit(at, TerrainGenerator.CACTUS)
	return at


func test_a_cactus_grows_on_sand_and_bears_fruit_again_and_again() -> void:
	var c := _controller()
	var g := PlantGrower.new()
	g.setup(c)
	host.add_child(g)
	g.set_process(false)
	var at := _cactus(c, BlockLibrary.SAND)
	var up := Vector3i.UP
	for i in 3:
		g.grow_all()
	assert_eq([c.block_at(at), c.block_at(at + up), c.block_at(at + up * 2), c.block_at(at + up * 3)],
		[TerrainGenerator.CACTUS, TerrainGenerator.CACTUS, TerrainGenerator.FRUIT_CACTUS, TerrainGenerator.AIR], "three high, with fruit on top")
	var inv: Inventory = c.inventories.get(BuildingController.LOCAL_PLAYER_ID, c.inventory)
	assert_true(c.host_toggle(BuildingController.LOCAL_PLAYER_ID, at + up * 2, null).ok)
	assert_eq(inv.count("cactus_fruit"), BuildingController.FRUITS)
	assert_eq(c.block_at(at + up * 2), TerrainGenerator.CACTUS)
	assert_false(c.host_toggle(BuildingController.LOCAL_PLAYER_ID, at + up * 2, null).ok, "nothing on it now")
	g.grow_all()
	assert_eq(c.block_at(at + up * 2), TerrainGenerator.FRUIT_CACTUS)


func test_a_cactus_in_a_room_stays_as_it_is() -> void:
	var c := _controller()
	var at := _cactus(c, BlockLibrary.PLANKS)
	assert_true(PlantGrower.cactus_grows(at, c.block_at).is_empty())
	assert_true(Sprouting.growth(at, c.block_at).is_empty())


func test_a_sprout_charm_grows_it_at_once() -> void:
	var c := _controller()
	var at := _cactus(c, BlockLibrary.SAND)
	assert_eq(Sprouting.growth(at, c.block_at), {at + Vector3i.UP: TerrainGenerator.CACTUS, at + Vector3i.UP * 2: TerrainGenerator.FRUIT_CACTUS})


func test_a_young_palm_grows_on_sand() -> void:
	assert_true(BlockLibrary.can_grow(BlockLibrary.PALM_SAPLING, BlockLibrary.SAND) and BlockLibrary.can_grow(BlockLibrary.PALM_SAPLING, TerrainGenerator.GRASS))
	assert_false(BlockLibrary.can_grow(BlockLibrary.SAPLING, BlockLibrary.SAND))
	var c := _controller()
	var s := SaplingGrower.new()
	host.add_child(s)
	s.setup(c)
	s.set_process(false)
	var at := Vector3i(40, 150, 40)
	c.world_edit(at + Vector3i.DOWN, BlockLibrary.SAND)
	c.world_edit(at, BlockLibrary.PALM_SAPLING)
	assert_true(s.grow(at))
	var tree := SaplingGrower.tree_cells(SaplingGrower.tree_for(at, BlockLibrary.PALM_SAPLING))
	assert_true(tree.size() > 25)
	for cell: Vector3i in tree:
		assert_eq(c.block_at(cell), int(tree[cell]), str(cell))
	assert_eq(c.block_at(at), TerrainGenerator.PALM_LOG)


## A palm standing at the cell given, and the faller that watches it.
func _palm(c: BuildingController, at: Vector3i) -> TreeFaller:
	for x in range(-14, 15):
		for z in range(-14, 15):
			c.world_edit(at + Vector3i(x, -1, z), BlockLibrary.SAND)
	var tree := Sandhallow.palm_cells(at, 7, 0)
	for cell: Vector3i in tree:
		c.world_edit(cell, int(tree[cell]))
	var f := TreeFaller.new()
	host.add_child(f)
	f.setup(c)
	f.set_process(false)
	return f


func _count(c: BuildingController, at: Vector3i, ids: Array) -> int:
	var n := 0
	for x in range(-13, 14):
		for z in range(-13, 14):
			for y in 12:
				n += 1 if c.block_at(at + Vector3i(x, y, z)) in ids else 0
	return n


func test_a_cut_palm_falls_and_every_log_can_be_picked_up() -> void:
	var c := _controller()
	var at := Vector3i(40, 150, 40)
	var f := _palm(c, at)
	var logs := _count(c, at, [TerrainGenerator.PALM_LOG])
	c.world_edit(at + Vector3i.UP, TerrainGenerator.AIR)
	f.fall(0.0, true)
	assert_eq(_count(c, at, [TerrainGenerator.PALM_LOG]), 1, "the stump")
	assert_eq(_count(c, at, [TerrainGenerator.PALM_LEAVES]), 0, "no leaves hang in the air")
	assert_eq(_count(c, at, [BlockLibrary.LYING_PALM, BlockLibrary.LYING_PALM + 1]), logs - 2)


func test_what_is_built_of_palm_does_not_fall() -> void:
	var c := _controller()
	var at := Vector3i(40, 150, 40)
	var f := _palm(c, at)
	var top := at + Vector3i(2, 5, 1)
	c.world_edit(at + Vector3i(1, 3, 1), BlockLibrary.PLANKS)  # somebody built onto it
	var before := _count(c, at, [TerrainGenerator.PALM_LOG, TerrainGenerator.PALM_LEAVES])
	c.world_edit(at, TerrainGenerator.AIR)
	f.fall(0.0, true)
	assert_eq(_count(c, at, [TerrainGenerator.PALM_LOG, TerrainGenerator.PALM_LEAVES]), before - 1, str(top))


func test_a_fountain_never_runs_dry() -> void:
	var c := _controller()
	var at := Vector3i(40, 150, 40)
	c.world_edit(at, BlockLibrary.FOUNTAIN)
	assert_true(Farming.water_near(at + Vector3i(2, 0, 0), c.block_at), "fields near it stay wet")
	var inv := Inventory.new(ItemRegistry.load_file())
	for i in 3:
		inv.add("bucket", 1)
		var slot := -1
		for k in 36:
			if inv.working_item(k) == Bucket.EMPTY:
				slot = k
				break
		assert_true(c.host_work(1, at, null, inv, slot).ok)
	assert_eq(inv.count("water_bucket"), 3)
	assert_eq(c.block_at(at), BlockLibrary.FOUNTAIN)
	var things := SeaThings.new()
	host.add_child(things)
	things.setup(c, 1)
	assert_true(things.cells.has(at))


func test_some_cactuses_of_the_desert_bear_fruit() -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var c := Sandhallow.middle(SEED)
	var fruit := 0
	for part: Dictionary in (Sandhallow._all(SEED).cells as Dictionary).values():
		fruit += 1 if part.values().has(TerrainGenerator.FRUIT_CACTUS) else 0
	assert_true(fruit >= 5, "%d near %s" % [fruit, c])
	TerrainGenerator.use_version(was)
