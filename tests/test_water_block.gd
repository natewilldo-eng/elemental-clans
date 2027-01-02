extends "res://tests/base_test.gd"
## S4-4: terrain version 5 groundwork. New worlds are v5; v3 and v4 worlds build exactly as before
## (their golden values are in test_terrain.gd); the water block draws, has no collision, cannot be
## aimed at, broken or placed by hand, and nothing treats it as solid ground.

const SEED := 12345


func test_new_worlds_are_the_newest_and_older_ones_are_still_supported() -> void:
	assert_eq(TerrainGenerator.VERSION, 20)
	for v in [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]:
		assert_true(TerrainGenerator.supports(v), "version %d" % v)
	assert_true(TerrainGenerator.SEA_LEVEL < TerrainGenerator.BASE_HEIGHT, "the sea sits below the meadow")


func test_v5_ground_near_spawn_is_v4_ground() -> void:
	var before := TerrainGenerator.version
	var cells := []
	for v in [4, 5]:
		TerrainGenerator.use_version(v)
		var got := []
		for x in range(-40, 41, 8):
			for z in range(-40, 41, 8):
				TerrainGenerator.use_version(5)
				var on_path := not PathPlanner.at(SEED, x, z).is_empty()
				TerrainGenerator.use_version(v)
				if on_path:
					continue  # (S4-9: the path from spawn starts in the meadow: test_paths.gd)
				var h := TerrainGenerator.height_at(SEED, x, z)
				for y in range(h - 2, h + 8):
					got.append(TerrainGenerator.block_at(SEED, x, y, z))
		cells.append(got)
	TerrainGenerator.version = before
	assert_eq(cells[0], cells[1], "the spawn meadow is unchanged (water stays outside DRY_RADIUS)")
	assert_false(cells[1].has(TerrainGenerator.WATER), "no water at spawn")


func test_water_draws_see_through_with_no_collision() -> void:
	var w := TerrainGenerator.WATER
	assert_true(BlockLibrary.block_ids().has(w), "the mesher has a model for it")
	assert_true(BlockLibrary.COLORS.has(w))
	assert_eq(BlockLibrary.tiles_for(w)[0], BlockTextures.Tile.WATER)
	var img := BlockTextures.make_image()
	var px := img.get_pixel(2, BlockTextures.Tile.WATER * BlockTextures.TILE + 2)
	assert_true(px.a > 0.3 and px.a < 0.9, "see-through (alpha %s)" % px.a)
	assert_true(px.b > px.r, "blue")
	var library := BlockLibrary.build()
	var model := library.get_models()[w] as VoxelBlockyModelCube
	assert_true(model != null, "a cube")
	assert_eq(model.collision_aabbs.size(), 0, "nothing to aim at")
	assert_false(model.is_mesh_collision_enabled(0), "nothing to bump into")
	assert_true(model.transparency_index > 0)
	assert_true(BlockLibrary.walk_through(w))
	assert_false(BuildingController.is_solid(w))
	assert_false(PetBody._is_solid(w), "a cat does not stand on water")
	assert_true(BuildingController.is_solid(TerrainGenerator.STONE))


func test_water_cannot_be_broken_or_placed_by_hand() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.item_for_block(TerrainGenerator.WATER), "", "no water item")
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var cell := Vector3i(3, TerrainGenerator.height_at(SEED, 3, 3) + 1, 3)
	assert_true(c.world_edit(cell, TerrainGenerator.WATER).ok, "the world itself can put water")
	assert_eq(c.host_edit(2, cell, TerrainGenerator.AIR, null, c.inventory).error, "not_breakable")
	assert_eq(c.block_at(cell), TerrainGenerator.WATER)
	assert_eq(c.host_edit(2, cell + Vector3i.UP, TerrainGenerator.WATER, null, c.inventory).error, "no_item")
	c.inventory.add("planks", 1)
	assert_true(c.host_edit(2, cell, BlockLibrary.PLANKS, null, c.inventory).ok, "a block can be put into water")
	c.free()
