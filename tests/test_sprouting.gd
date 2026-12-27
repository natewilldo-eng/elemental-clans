extends "res://tests/base_test.gd"
## S15-6: a Sprout Charm is spent with a right click and things grow at once; four elderwood saplings make a giant.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const EYE := Vector3(0.5, 12.6, 0.5)
const CHARM := "sprout_charm"


## Flat land: grass at y 10 on dirt. The charms are in slot 0.
func _make(charms: int = 5) -> Dictionary:
	var registry := ItemRegistry.load_file()
	var inv := Inventory.new(registry)
	inv.add(CHARM, charms)
	var c := BuildingController.new()
	c.setup(12345, registry, inv)
	c.edit_log.terrain_getter = func(p: Vector3i) -> int: return T.AIR if p.y > 10 else T.GRASS if p.y == 10 else T.DIRT
	c.inventories[1] = inv
	var g := SaplingGrower.new()
	g.setup(c)
	c.grow_sapling = g.grow
	return {"c": c, "g": g, "inv": inv}


func _free(w: Dictionary) -> void:
	w.g.free()
	w.c.free()


func test_a_sapling_is_a_tree_at_once_and_the_charm_is_gone() -> void:
	var w := _make(2)
	var at := Vector3i(2, 11, 0)
	assert_true(w.c.world_edit(at, BlockLibrary.SAPLING).ok)
	var told: Array = []
	w.c.sprouted.connect(func(cell: Vector3i) -> void: told.append(cell))
	assert_true(w.c.request_work(at, 0, EYE).ok)
	assert_eq(w.c.block_at(at), T.LOG)
	assert_eq(w.inv.count(CHARM), 1)
	assert_eq(told, [at])
	assert_true(w.g.waiting.is_empty())
	# No room for the trunk, or somebody standing in it: the charm stays.
	var other := Vector3i(-2, 11, 0)
	w.c.world_edit(other, BlockLibrary.SAPLING)
	w.c.world_edit(other + Vector3i(0, 2, 0), BlockLibrary.PLANKS)
	assert_eq(w.c.request_work(other, 0, EYE).error, "no_room")
	w.c.world_edit(other + Vector3i(0, 2, 0), T.AIR)
	w.g.occupied = func() -> Array: return [Vector3(other) + Vector3(0.5, 0, 0.5)]
	assert_eq(w.c.request_work(other, 0, EYE).error, "no_room")
	assert_eq(w.inv.count(CHARM), 1)
	w.g.occupied = func() -> Array: return [Vector3(other) + Vector3(1.4, 0, 0.5)]
	assert_true(w.c.request_work(other, 0, EYE).ok, "beside it is fine")
	assert_eq(w.inv.count(CHARM), 0)
	assert_eq(w.c.request_work(other, 0, EYE).error, "no_use", "none left")
	_free(w)


func test_crops_and_bushes_around_ripen() -> void:
	var w := _make()
	for x in range(0, 6):
		w.c.world_edit(Vector3i(x, 10, 0), Farming.FARMLAND)
		w.c.world_edit(Vector3i(x, 11, 0), Farming.CARROTS + x % 3)
	w.c.world_edit(Vector3i(1, 11, 1), T.BERRY_BUSH)
	assert_true(w.c.request_work(Vector3i(1, 11, 0), 0, EYE).ok)
	for x in range(0, 4):
		assert_true(Farming.is_ripe(w.c.block_at(Vector3i(x, 11, 0))), "x %d" % x)
		assert_eq(Farming.gives(w.c.block_at(Vector3i(x, 11, 0))), "carrots")
	assert_false(Farming.is_ripe(w.c.block_at(Vector3i(4, 11, 0))), "too far")
	assert_eq(w.c.block_at(Vector3i(1, 11, 1)), T.RIPE_BERRY_BUSH)
	assert_eq(w.inv.count(CHARM), 4, "one charm for all of it")
	assert_eq(w.c.request_work(Vector3i(0, 10, 0), 0, EYE).error, "nothing_grows", "all ripe")
	assert_true(w.c.request_work(Vector3i(3, 10, 0), 0, EYE).ok, "on the soil under them too")
	assert_true(Farming.is_ripe(w.c.block_at(Vector3i(5, 11, 0))))
	assert_eq(w.inv.count(CHARM), 3)
	_free(w)


func test_ground_and_vines_grow() -> void:
	var w := _make()
	w.c.world_edit(Vector3i(1, 10, 1), T.DIRT)
	assert_true(w.c.request_work(Vector3i(0, 10, 0), 0, EYE).ok)
	assert_eq(w.c.block_at(Vector3i(1, 10, 1)), T.GRASS)
	assert_eq(w.c.block_at(Vector3i(0, 11, 0)), T.FLOWER)
	var green := 0
	for x in range(-2, 3):
		for z in range(-2, 3):
			green += 1 if w.c.block_at(Vector3i(x, 11, z)) != T.AIR else 0
	assert_true(green > 4 and green < 25, "%d plants" % green)
	assert_eq(w.c.request_work(Vector3i(0, 10, 0), 0, EYE).error, "nothing_grows", "the same ground gives no more")
	assert_eq(w.c.request_work(Vector3i(0, 11, 0), 0, EYE).error, "nothing_grows", "a flower means the ground under it")
	w.c.world_edit(Vector3i(1, 11, 1), T.AIR)
	w.c.world_edit(Vector3i(2, 10, 2), T.DIRT)
	assert_true(w.c.request_work(Vector3i(0, 11, 0), 0, EYE).ok)
	w.inv.add(CHARM, 1)
	assert_eq(w.c.request_work(Vector3i(30, 10, 0), 0, EYE).error, "out_of_reach")
	assert_eq(w.inv.count(CHARM), 4)
	# A vine on a wall beside it (its wall is in the direction it faces).
	var wall: Vector3i = BlockLibrary.DIRS[BlockLibrary.way_of(T.VINES)]
	for y in range(11, 17):
		w.c.world_edit(Vector3i(3, y, 0) + wall, BlockLibrary.PLANKS)
		w.c.world_edit(Vector3i(3, y, 0), T.AIR)
	w.c.world_edit(Vector3i(3, 15, 0), T.VINES)
	assert_true(w.c.request_work(Vector3i(3, 15, 0), 0, EYE).ok)
	for y in range(11, 16):
		assert_eq(w.c.block_at(Vector3i(3, y, 0)), T.VINES, "y %d" % y)
	_free(w)


func test_planks_and_ripe_crops_take_no_charm() -> void:
	var w := _make()
	assert_false(w.c.workable(BlockLibrary.PLANKS, CHARM))
	assert_false(w.c.workable(Farming.WHEAT + 3, CHARM))
	assert_false(w.c.workable(T.GRASS, "lamp_charm"))
	assert_true(w.c.workable(T.GRASS, CHARM))
	_free(w)


func test_four_elderwood_saplings_make_a_giant_that_falls_as_one() -> void:
	for spot: Vector3i in [Vector3i(2, 11, 0), Vector3i(-3, 11, 2), Vector3i(1, 11, -4)]:
		var w := _make()
		for d in SaplingGrower.SQUARE:
			w.c.world_edit(spot + d, BlockLibrary.ELDER_SAPLING)
		assert_true(w.c.request_work(spot + SaplingGrower.SQUARE[3], 0, EYE).ok)
		var t := SaplingGrower.giant_for(spot)
		assert_true(int(t.height) >= 9 and int(t.height) <= 13)
		var cells := SaplingGrower.tree_cells(t)
		var logs := 0
		for cell: Vector3i in cells:
			assert_eq(w.c.block_at(cell), int(cells[cell]), str(cell))
			logs += 1 if cells[cell] == T.ELDER_LOG else 0
		assert_eq(logs, 4 * int(t.height))
		assert_true(w.g.waiting.is_empty(), "none of the four waits any more")
		var f := TreeFaller.new()
		f.setup(w.c)
		# Cut higher up than the foot: known for a giant all the same, not for a small tree inside its crown.
		var level := spot.y + 4
		for d in SaplingGrower.SQUARE:
			w.c.world_edit(Vector3i(spot.x, level, spot.z) + d, T.AIR)
		var started := Time.get_ticks_usec()
		f.look(100)
		assert_true(Time.get_ticks_usec() - started < 400000, "soon known")
		for i in 400:
			f.look(100)
			f.advance(0.15)
			f.fall(0.15)
		var left := 0
		var lying := 0
		for cell: Vector3i in cells:
			left += 1 if cell.y > level and w.c.block_at(cell) == int(cells[cell]) else 0
		for key in w.c.edit_log.chunk_keys():
			for id: int in w.c.edit_log.chunk_edits(key).values():
				lying += 1 if BlockLibrary.is_lying(id) else 0
		assert_eq(left, 0, "all above the cut came down")
		assert_eq(lying, 4 * (int(t.height) - 5), "every log lies there")
		f.free()
		_free(w)


func test_three_saplings_are_three_small_trees() -> void:
	var w := _make()
	for i in 3:
		w.c.world_edit(Vector3i(0, 11, 0) + SaplingGrower.SQUARE[i], BlockLibrary.ELDER_SAPLING)
	assert_eq(SaplingGrower.square_at(Vector3i(0, 11, 0), w.c.block_at), null)
	w.c.world_edit(Vector3i(1, 11, 1), BlockLibrary.PINE_SAPLING)
	assert_eq(SaplingGrower.square_at(Vector3i(0, 11, 0), w.c.block_at), null, "all four of one kind")
	_free(w)
