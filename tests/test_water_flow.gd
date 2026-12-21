extends "res://tests/base_test.gd"
## Flowing water: still water stays still until the world next to it changes; then it runs into
## open places (down first, then sideways up to MAX_SPREAD) as ordinary world edits by the host.

const SEED := 12345


## A tiny world: stone below y 10; a lake (x < 0) two deep at y 10-11; a stone shore (x >= 0) up to
## y 11; air above.
func _make() -> Array:
	var registry := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, registry, Inventory.new(registry))
	c.edit_log.terrain_getter = func(p: Vector3i) -> int:
		if p.y < 10:
			return TerrainGenerator.STONE
		if p.y <= 11:
			return TerrainGenerator.WATER if p.x < 0 else TerrainGenerator.STONE
		return TerrainGenerator.AIR
	var f := WaterFlow.new()
	f.setup(c)
	return [c, f]


func _run(f: WaterFlow, steps := 40) -> void:
	for i in steps:
		f.step()


func test_still_water_stays_still() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	_run(f)
	assert_eq(f.made, 0, "nothing happens by itself")
	c.world_edit(Vector3i(20, 11, 0), TerrainGenerator.AIR)  # a hole far from any water
	_run(f)
	assert_eq(f.made, 0)
	assert_eq(c.block_at(Vector3i(20, 11, 0)), TerrainGenerator.AIR)
	c.free()
	f.free()


func test_a_channel_from_the_lake_fills_a_little_way() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	for x in 8:
		c.world_edit(Vector3i(x, 11, 0), TerrainGenerator.AIR)
	assert_eq(f.step(), 1, "one block per step: it runs")
	_run(f)
	for x in WaterFlow.MAX_SPREAD:
		assert_eq(c.block_at(Vector3i(x, 11, 0)), BlockLibrary.FLOWING_WATER, "filled at %d" % x)
	assert_eq(c.block_at(Vector3i(WaterFlow.MAX_SPREAD, 11, 0)), TerrainGenerator.AIR, "but only MAX_SPREAD blocks")
	assert_eq(c.block_at(Vector3i(-1, 11, 0)), TerrainGenerator.WATER, "the lake itself is unchanged")
	# The flowing water is an ordinary edit by the world (saved, sent to everyone).
	assert_eq(c.edit_log.get_block(Vector3i(0, 11, 0)), BlockLibrary.FLOWING_WATER)
	assert_true(BlockLibrary.is_water(BlockLibrary.FLOWING_WATER), "you swim in it")
	assert_true(BlockLibrary.walk_through(BlockLibrary.FLOWING_WATER))
	c.free()
	f.free()


func test_it_pours_down_into_a_pit_and_spreads_again_below() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	# A pit at x 2 down to y 7, with a room at its foot (x 2-7, y 7).
	for y in range(7, 12):
		c.world_edit(Vector3i(2, y, 0), TerrainGenerator.AIR)
	for x in range(3, 8):
		c.world_edit(Vector3i(x, 7, 0), TerrainGenerator.AIR)
	_run(f)
	assert_eq(f.made, 0, "no water near yet")
	c.world_edit(Vector3i(0, 11, 0), TerrainGenerator.AIR)
	c.world_edit(Vector3i(1, 11, 0), TerrainGenerator.AIR)
	_run(f, 60)
	for y in range(7, 12):
		assert_eq(c.block_at(Vector3i(2, y, 0)), BlockLibrary.FLOWING_WATER, "the pit fills (y %d)" % y)
	for x in range(3, 3 + WaterFlow.MAX_SPREAD):
		assert_eq(c.block_at(Vector3i(x, 7, 0)), BlockLibrary.FLOWING_WATER, "and it runs along the room below (x %d)" % x)
	assert_eq(c.block_at(Vector3i(3 + WaterFlow.MAX_SPREAD, 7, 0)), TerrainGenerator.AIR)
	c.free()
	f.free()


func test_digging_under_water_lets_the_water_in() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	c.world_edit(Vector3i(-3, 9, 0), TerrainGenerator.AIR)  # the lake bed
	_run(f)
	assert_eq(c.block_at(Vector3i(-3, 9, 0)), BlockLibrary.FLOWING_WATER, "no air pocket under the lake")
	c.free()
	f.free()


func test_the_rules() -> void:
	var world := {Vector3i(0, 0, 0): TerrainGenerator.WATER, Vector3i(0, -1, 0): TerrainGenerator.STONE}
	var at := func(p: Vector3i) -> int: return world.get(p, TerrainGenerator.AIR)
	assert_eq(WaterFlow.fill_level(Vector3i(1, 0, 0), at, {}), 1, "beside water that rests on something")
	assert_eq(WaterFlow.fill_level(Vector3i(0, -1, 1), at, {}), -1, "not diagonally")
	assert_eq(WaterFlow.fill_level(Vector3i(0, 0, 0), at, {}), -1, "only into air")
	world[Vector3i(0, -1, 0)] = TerrainGenerator.AIR
	assert_eq(WaterFlow.fill_level(Vector3i(1, 0, 0), at, {}), -1, "water over a drop falls instead")
	assert_eq(WaterFlow.fill_level(Vector3i(0, -1, 0), at, {}), 0, "falling water starts afresh")
	world[Vector3i(0, -1, 0)] = TerrainGenerator.STONE
	world[Vector3i(0, 0, 0)] = BlockLibrary.FLOWING_WATER
	assert_eq(WaterFlow.fill_level(Vector3i(1, 0, 0), at, {}), -1, "saved flowing water does not spread further")
	assert_eq(WaterFlow.fill_level(Vector3i(1, 0, 0), at, {Vector3i(0, 0, 0): 2}), 3)
	assert_eq(WaterFlow.fill_level(Vector3i(1, 0, 0), at, {Vector3i(0, 0, 0): WaterFlow.MAX_SPREAD}), -1)


func test_a_flood_rests() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	f.budget = 3
	for x in 8:
		c.world_edit(Vector3i(x, 11, 0), TerrainGenerator.AIR)
	_run(f)
	assert_eq(f.made, 3, "a run stops at its budget")
	assert_eq(f.budget, WaterFlow.MAX_CELLS, "and is refilled once the water rests")
	c.free()
	f.free()


func test_once_a_pit_under_the_channel_fills_the_water_runs_on() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var f: WaterFlow = w[1]
	for y in range(7, 11):
		c.world_edit(Vector3i(1, y, 0), TerrainGenerator.AIR)  # a pit under the channel
	for x in 8:
		c.world_edit(Vector3i(x, 11, 0), TerrainGenerator.AIR)
	_run(f, 60)
	assert_eq(c.block_at(Vector3i(1, 7, 0)), BlockLibrary.FLOWING_WATER, "the pit fills")
	for x in WaterFlow.MAX_SPREAD:
		assert_eq(c.block_at(Vector3i(x, 11, 0)), BlockLibrary.FLOWING_WATER, "then the channel beyond it (x %d)" % x)
	c.free()
	f.free()
