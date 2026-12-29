extends "res://tests/base_test.gd"
## S21-1: buckets: filling, carrying, pouring, and that no water runs wild.

const T := preload("res://scripts/systems/building/terrain_generator.gd")


## Flat grass at y 10; a lake at z < -10; a hole five deep at x 5, z 0.
func _make() -> Dictionary:
	var registry := ItemRegistry.load_file()
	var inv := Inventory.new(registry)
	inv.add("bucket", 1)
	var c := BuildingController.new()
	c.setup(12345, registry, inv)
	c.edit_log.terrain_getter = func(p: Vector3i) -> int:
		if p.y > 10 or (p.x == 5 and p.z == 0 and p.y > 5):
			return T.AIR
		return T.WATER if p.z < -10 else T.GRASS if p.y == 10 else T.DIRT
	c.inventories[1] = inv
	var flow := WaterFlow.new()
	flow.setup(c)
	return {"c": c, "inv": inv, "flow": flow}


func _done(m: Dictionary) -> void:
	m.flow.free()
	m.c.free()


func _use(m: Dictionary, cell: Vector3i) -> Dictionary:
	return m.c.host_work(1, cell, Vector3(cell) + Vector3(0.5, 2.0, 0.5), m.inv, 0)


func _rest(m: Dictionary) -> void:
	for i in 60:
		m.flow.step()


func test_a_lake_fills_it_and_never_gets_less() -> void:
	var m := _make()
	var lake := Vector3i(0, 10, -11)
	assert_eq(_use(m, Vector3i(0, 10, 0)).error, "no_pour" if m.inv.slot(0).item == "water_bucket" else "no_use", "no water in grass")
	assert_true(_use(m, lake).ok)
	assert_eq(m.inv.slot(0).item, "water_bucket")
	assert_eq(m.c.block_at(lake), T.WATER)
	assert_eq(m.c.edit_log.edit_count(), 0)
	assert_true(_use(m, lake).ok, "poured back")
	assert_eq(m.inv.slot(0).item, "bucket")
	assert_eq(m.c.edit_log.edit_count(), 0)
	_done(m)


func test_one_bucket_is_one_block_that_stays_and_can_be_taken_up() -> void:
	var m := _make()
	var at := Vector3i(0, 11, 0)
	_use(m, Vector3i(0, 10, -11))
	assert_true(_use(m, at).ok)
	assert_eq(m.inv.slot(0).item, "bucket")
	_rest(m)
	assert_eq(m.c.block_at(at), BlockLibrary.FLOWING_WATER)
	assert_eq(m.c.edit_log.edit_count(), 1, "it does not run about")
	assert_true(_use(m, at).ok)
	_rest(m)
	assert_eq(m.c.block_at(at), T.AIR)
	assert_eq(m.inv.slot(0).item, "water_bucket")
	_done(m)


func test_poured_over_an_edge_it_lies_at_the_bottom() -> void:
	var m := _make()
	m.inv.exchange(0, "water_bucket")
	assert_true(_use(m, Vector3i(5, 11, 0)).ok)
	_rest(m)
	assert_eq(m.c.block_at(Vector3i(5, 6, 0)), BlockLibrary.FLOWING_WATER)
	assert_eq(m.c.edit_log.edit_count(), 1)
	# So a well fills from the top, bucket by bucket.
	for y in range(7, 11):
		m.inv.exchange(0, "water_bucket")
		assert_true(_use(m, Vector3i(5, 11, 0)).ok)
		_rest(m)
		assert_eq(m.c.block_at(Vector3i(5, y, 0)), BlockLibrary.FLOWING_WATER)
	assert_eq(m.c.edit_log.edit_count(), 5)
	# Over a lake it is simply gone.
	m.inv.exchange(0, "water_bucket")
	assert_true(_use(m, Vector3i(0, 11, -11)).ok)
	assert_eq(m.c.edit_log.edit_count(), 5)
	assert_eq(m.inv.slot(0).item, "bucket")
	_done(m)


func test_it_waters_a_field() -> void:
	var m := _make()
	for x in 2:
		m.c.world_edit(Vector3i(x, 10, 0), Farming.FARMLAND)
	m.inv.exchange(0, "water_bucket")
	assert_true(_use(m, Vector3i(0, 10, 0)).ok)
	assert_eq(m.c.block_at(Vector3i(0, 10, 0)), Farming.FARMLAND_WET)
	assert_eq(m.c.block_at(Vector3i(1, 10, 0)), Farming.FARMLAND_WET)
	assert_eq(m.c.block_at(Vector3i(0, 11, 0)), T.AIR)
	assert_eq(m.inv.slot(0).item, "bucket")
	_done(m)


func test_what_does_not_work_changes_nothing() -> void:
	var m := _make()
	m.inv.exchange(0, "water_bucket")
	assert_eq(_use(m, Vector3i(0, 10, 0)).error, "no_pour", "inside the ground")
	m.c.world_edit(Vector3i(3, 11, 3), T.TALL_GRASS)
	assert_eq(_use(m, Vector3i(3, 12, 3)).error, "no_pour", "it washes no plants away")
	assert_eq(m.c.host_work(1, Vector3i(0, 11, 0), Vector3(40, 11, 0), m.inv, 0).error, "out_of_reach")
	assert_eq(m.inv.slot(0).item, "water_bucket")
	_done(m)


func test_water_is_seen_through_plants_but_not_through_walls() -> void:
	var m := _make()
	var eye := Vector3(0.5, 12.5, -9.0)
	var down := Vector3(0, -0.6, -1).normalized()
	assert_eq(Bucket.water_in_view(m.c.block_at, eye, down, 6.0), Vector3i(0, 10, -12))
	assert_eq(Bucket.water_in_view(m.c.block_at, eye, Vector3.UP, 6.0), null)
	# Pouring at a pond somebody made: into the open place before the water, not into the water.
	m.c.world_edit(Vector3i(0, 11, -10), BlockLibrary.FLOWING_WATER)
	assert_eq(Bucket.water_in_view(m.c.block_at, eye, down, 6.0), Vector3i(0, 11, -10))
	assert_eq(Bucket.water_in_view(m.c.block_at, eye, down, 6.0, true), Vector3i(0, 12, -10))
	assert_eq(Bucket.rest(Vector3i(0, 11, -10), m.c.block_at), null)
	m.c.world_edit(Vector3i(0, 12, -10), T.STONE)
	assert_eq(Bucket.water_in_view(m.c.block_at, eye, down, 6.0), null)
	_done(m)
