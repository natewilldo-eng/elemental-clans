extends "res://tests/base_test.gd"
## S5-6: grass spreading, vines growing, berries picked and ripening, water lilies, and the new stones'
## slabs and stairs.

const T := preload("res://scripts/systems/building/terrain_generator.gd")


## Flat land: grass at y 10 on dirt, stone from x 20 (a cliff up to y 30), a pool (z < -10) with its water
## level with the ground.
func _make() -> Array:
	var registry := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, registry, Inventory.new(registry))
	c.edit_log.terrain_getter = func(p: Vector3i) -> int:
		if p.x >= 20:
			return T.STONE if p.y <= 30 else T.AIR
		if p.y > 10:
			return T.AIR
		if p.z < -10:
			return T.WATER
		return T.GRASS if p.y == 10 else T.DIRT
	var g := PlantGrower.new()
	g.top_of = func(x: int, _z: int) -> int: return 30 if x >= 20 else 10
	g.setup(c)
	return [c, g]


## `seconds` go by, a step at a time.
func _wait(g: PlantGrower, seconds: float) -> int:
	var count := 0
	for i in int(seconds):
		g.look(200)
		count += g.advance(1.0)
	return count


func _free(w: Array) -> void:
	w[1].free()
	w[0].free()


func test_grass_spreads_over_bare_dirt_open_to_the_sky() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var g: PlantGrower = w[1]
	for x in 3:
		for z in 3:
			c.world_edit(Vector3i(x, 10, z), T.AIR)  # the turf comes off a 3 x 3 patch, one deep
	assert_eq(_wait(g, 30), 0, "slowly")
	_wait(g, 600)
	for x in 3:
		for z in 3:
			assert_eq(c.block_at(Vector3i(x, 9, z)), T.GRASS, "green again at %d, %d" % [x, z])
	assert_eq(c.edit_log.get_block(Vector3i(1, 9, 1)), T.GRASS, "an ordinary edit: saved, and sent to everyone")
	assert_eq(_wait(g, 300), 0, "and then it rests")
	_free(w)


func test_grass_does_not_spread_under_a_roof_or_water_or_far_from_grass() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var g: PlantGrower = w[1]
	c.world_edit(Vector3i(0, 10, 0), T.DIRT)
	c.world_edit(Vector3i(0, 14, 0), BlockLibrary.PLANKS)
	c.world_edit(Vector3i(5, 10, 0), T.DIRT)
	c.world_edit(Vector3i(5, 11, 0), BlockLibrary.FLOWING_WATER)
	c.world_edit(Vector3i(25, 31, 0), T.DIRT)  # up on the bare cliff
	c.world_edit(Vector3i(9, 10, 0), T.DIRT)
	c.world_edit(Vector3i(9, 14, 0), BlockLibrary.GLASS)
	_wait(g, 400)
	assert_eq(c.block_at(Vector3i(0, 10, 0)), T.DIRT, "a roof")
	assert_eq(c.block_at(Vector3i(5, 10, 0)), T.DIRT, "under water")
	assert_eq(c.block_at(Vector3i(25, 31, 0)), T.DIRT, "no grass near")
	assert_eq(c.block_at(Vector3i(9, 10, 0)), T.GRASS, "glass lets the light in")
	c.world_edit(Vector3i(0, 14, 0), T.AIR)
	_wait(g, 200)
	assert_eq(c.block_at(Vector3i(0, 10, 0)), T.GRASS, "once the roof is gone")
	_free(w)


func test_a_loaded_world_grows_on() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	c.world_edit(Vector3i(0, 10, 0), T.AIR)
	c.world_edit(Vector3i(3, 11, 3), T.BERRY_BUSH)
	var g := PlantGrower.new()  # as after Continue: a new node, the same edits
	g.top_of = func(_x: int, _z: int) -> int: return 10
	g.setup(c)
	_wait(g, 600)
	assert_eq(c.block_at(Vector3i(0, 9, 0)), T.GRASS)
	assert_eq(c.block_at(Vector3i(3, 11, 3)), T.RIPE_BERRY_BUSH)
	g.free()
	_free(w)


func test_vines_grow_down_their_wall_to_a_length() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var g: PlantGrower = w[1]
	var top := Vector3i(19, 28, 0)
	c.inventory.add("vines", 1)
	assert_true(c.host_edit(1, top, T.VINES, Vector3(17.5, 28.5, 0.5), c.inventory).ok)
	_wait(g, 100)
	assert_true(c.block_at(top + Vector3i.DOWN * 3) == T.AIR, "slowly")
	_wait(g, 3000)
	for i in PlantGrower.VINE_LENGTH:
		assert_eq(c.block_at(top + Vector3i.DOWN * i), T.VINES, "vine %d, on the same wall" % i)
	assert_eq(c.block_at(top + Vector3i.DOWN * PlantGrower.VINE_LENGTH), T.AIR, "long enough")
	c.world_edit(top + Vector3i.DOWN * 5, T.AIR)
	_wait(g, 400)
	assert_eq(c.block_at(top + Vector3i.DOWN * 5), T.VINES, "cut, they grow back")
	# Near the ground they stop at it.
	c.world_edit(Vector3i(19, 12, 5), T.VINES)
	_wait(g, 600)
	assert_eq(c.block_at(Vector3i(19, 11, 5)), T.VINES)
	assert_eq(c.block_at(Vector3i(19, 10, 5)), T.GRASS)
	_free(w)


func test_berries_are_picked_and_ripen_again() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var g: PlantGrower = w[1]
	var at := Vector3i(2, 11, 2)
	c.inventory.add("berry_bush", 1)
	assert_true(c.host_edit(1, at, T.BERRY_BUSH, null, c.inventory).ok)
	assert_eq(c.host_toggle(1, at, null).get("error"), "not_a_door", "nothing to pick yet")
	_wait(g, 600)
	assert_eq(c.block_at(at), T.RIPE_BERRY_BUSH)
	assert_eq(c.host_toggle(1, at, Vector3(40, 11, 2)).ok, false, "out of reach")
	assert_true(c.host_toggle(1, at, Vector3(2, 12, 4)).ok)
	var got := c.inventory.count("berries")
	assert_true(got >= BuildingController.BERRIES_MIN and got <= BuildingController.BERRIES_MAX, "%d berries" % got)
	assert_eq(c.block_at(at), T.BERRY_BUSH, "the bush stays")
	assert_false(c.host_toggle(1, at, null).ok, "only once")
	_wait(g, 600)
	assert_true(c.host_edit(1, at, T.AIR, null, c.inventory).ok, "digging up a ripe one")
	assert_eq(c.inventory.count("berry_bush"), 1, "gives the bush")
	assert_true(c.inventory.count("berries") > got, "and its berries")
	assert_eq(c.host_toggle(7, at, null).ok, false, "someone who is not here")
	_free(w)


func test_no_room_for_berries_leaves_them_on_the_bush() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	var at := Vector3i(2, 11, 2)
	c.world_edit(at, T.RIPE_BERRY_BUSH)
	c.inventory.add("dirt", 64 * c.inventory.slot_count())
	assert_eq(c.host_toggle(1, at, null).get("error"), "no_space")
	assert_eq(c.block_at(at), T.RIPE_BERRY_BUSH)
	_free(w)


func test_water_lilies_lie_on_water_only() -> void:
	var w := _make()
	var c: BuildingController = w[0]
	c.inventory.add("water_lily", 2)
	c.inventory.add("stone", 1)
	assert_eq(c.host_edit(1, Vector3i(0, 11, 0), T.WATER_LILY, null, c.inventory).get("error"), "needs_water")
	var eye := Vector3(0.5, 12.6, -8.5)
	var cell: Variant = BlockInteractor.water_top_in_view(c.block_at, eye, Vector3(0, -0.5, -1).normalized(), 6.0)
	assert_eq(cell, Vector3i(0, 11, -12), "the water looked at")
	assert_eq(BlockInteractor.water_top_in_view(c.block_at, eye, Vector3(0, -1, 0), 6.0), null, "looking at the ground")
	assert_eq(BlockInteractor.water_top_in_view(c.block_at, eye, Vector3(0, 1, 0), 6.0), null, "or the sky")
	assert_true(c.host_edit(1, cell, T.WATER_LILY, eye, c.inventory).ok)
	assert_eq(BlockInteractor.water_top_in_view(c.block_at, eye, Vector3(0, -0.5, -1).normalized(), 6.0), null, "one is there already")
	assert_true(c.host_edit(1, Vector3i(0, 10, -12), T.STONE, null, c.inventory).ok, "the water under it filled in")
	assert_eq(c.block_at(cell), T.AIR, "it comes loose")
	assert_eq(c.inventory.count("water_lily"), 2, "and is not lost")
	_free(w)


func test_the_new_stones_have_slabs_and_stairs() -> void:
	var reg := ItemRegistry.load_file()
	var crafter := Crafter.load_file(reg)
	for stone: String in ["sea", "city", "mossy_city"]:
		var block := reg.block_id(stone + "_stone")
		var slab := reg.block_id(stone + "_slab")
		var stairs := reg.block_id(stone + "_stairs")
		assert_eq(BlockLibrary.SLABS[slab], block, stone)
		assert_eq(BlockLibrary.STAIRS[stairs], block, stone)
		assert_eq(BlockLibrary.tiles_for(slab), BlockLibrary.tiles_for(block), "cut from the same stone")
		assert_eq(BlockLibrary.boxes(slab), BlockLibrary.boxes(BlockLibrary.STONE_SLAB))
		for i in 4:
			assert_eq(BlockLibrary.boxes(stairs + i), BlockLibrary.boxes(BlockLibrary.STONE_STAIRS + i))
			assert_eq(BlockLibrary.item_block(stairs + i), stairs)
			assert_eq(BlockLibrary.placed(stairs, BlockLibrary.DIRS[i]), stairs + i)
			assert_true(BuildingController.is_solid(stairs + i), "a torch can stand on it")
		assert_true(crafter.recipes.has(stone + "_slab") and crafter.recipes.has(stone + "_stairs"))
	for item: String in ["berry_bush", "berries", "water_lily", "sea_slab", "city_stairs", "mossy_city_slab"]:
		assert_true(ItemIcons.image_for(item, reg) != null, "%s has a picture" % item)


func test_vines_and_ladders_are_climbed() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.global_position = Vector3(0.5, 5.0, 0.5)
	var there := {"id": T.VINES + 1}
	p.block_at = func(_c: Vector3i) -> int: return int(there.id)
	assert_true(p.on_ladder(), "vines")
	there.id = T.FLOWERING_VINES + 3
	assert_true(p.on_ladder(), "in flower too")
	there.id = T.TALL_GRASS
	assert_false(p.on_ladder())
	there.id = T.VINES
	Input.action_press("jump")
	p.waiting_for_ground = false
	var from := p.global_position.y
	for i in 20:
		await host.get_tree().physics_frame
	Input.action_release("jump")
	assert_true(p.global_position.y > from + 0.3, "up they go: %.2f" % (p.global_position.y - from))
	p.free()


func test_wild_ponds_have_lilies_and_only_in_new_worlds() -> void:
	T.use_draft()
	var lilies := 0
	for cz in range(-8, 9):
		for cx in range(-8, 9):
			var pond := Wilds.pond_in(12345, Vector2i(cx, cz))
			if pond.is_empty():
				continue
			var c: Vector2i = pond.center
			for z in range(c.y - 8, c.y + 9):
				for x in range(c.x - 8, c.x + 9):
					var col := T.column_at(12345, x, z)
					if col.has("lily"):
						lilies += 1
						assert_eq(T.block_in_column(col, x, int(col.lily), z), T.WATER_LILY)
						assert_eq(T.block_in_column(col, x, int(col.lily) - 1, z), T.WATER, "on water")
	T.use_version(T.VERSION)
	assert_true(lilies >= 10, "%d lilies" % lilies)
