extends "res://tests/base_test.gd"
## S23-5 and S22-6: small wind towers, wind sails, the Earth Staff, doors and lifts of light, and the painted stones.

const SEED := 12345

var _said: Array = []


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	return b


func _controller() -> BuildingController:
	var registry := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, registry, Inventory.new(registry))
	host.add_child(c)
	return c


## A flat field of grass at y 60, in a dictionary.
func _field() -> Dictionary:
	var land := {}
	for x in range(-4, 5):
		for z in range(-4, 5):
			for y in range(54, 60):
				land[Vector3i(x, y, z)] = TerrainGenerator.DIRT
			land[Vector3i(x, 60, z)] = TerrainGenerator.GRASS
	return land


func _do(land: Dictionary, changes: Array) -> void:
	for c: Array in changes:
		land[c[0]] = c[1]


func test_the_earth_staff_raises_and_lowers_soft_ground() -> void:
	var land := _field()
	var at := func(c: Vector3i) -> int: return land.get(c, TerrainGenerator.AIR)
	land[Vector3i(1, 61, 0)] = TerrainGenerator.FLOWER
	_do(land, EarthWork.changes(Vector3i(0, 60, 0), false, at))
	assert_eq([at.call(Vector3i(0, 61, 0)), at.call(Vector3i(0, 60, 0)), at.call(Vector3i(2, 61, 0))], [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.AIR], "three wide")
	assert_eq([at.call(Vector3i(1, 61, 0)), at.call(Vector3i(1, 62, 0))], [TerrainGenerator.GRASS, TerrainGenerator.FLOWER], "a flower goes up with it")
	_do(land, EarthWork.changes(Vector3i(0, 61, 0), true, at))
	assert_eq([at.call(Vector3i(0, 61, 0)), at.call(Vector3i(0, 60, 0)), at.call(Vector3i(1, 61, 0)), at.call(Vector3i(1, 62, 0))],
		[TerrainGenerator.AIR, TerrainGenerator.GRASS, TerrainGenerator.FLOWER, TerrainGenerator.AIR], "and all of it comes down again")


func test_the_earth_staff_leaves_rock_and_buildings_alone() -> void:
	var land := _field()
	var at := func(c: Vector3i) -> int: return land.get(c, TerrainGenerator.AIR)
	land[Vector3i(0, 60, 0)] = TerrainGenerator.STONE
	land[Vector3i(1, 61, 1)] = BlockLibrary.PLANKS
	var touched: Array = EarthWork.changes(Vector3i(0, 60, 0), false, at).map(func(c: Array) -> Vector2i: return Vector2i(c[0].x, c[0].z))
	assert_false(Vector2i(0, 0) in touched, "rock stays")
	assert_false(Vector2i(1, 1) in touched, "so does what stands under a house")
	assert_true(Vector2i(-1, 0) in touched)
	assert_true(EarthWork.changes(Vector3i(0, 60, 0), false, at, func(_c: Vector3i) -> bool: return true).is_empty(), "nor under anybody's feet")
	for x in range(-1, 2):
		for z in range(-1, 2):
			land[Vector3i(x, 59, z)] = TerrainGenerator.STONE
	assert_true(EarthWork.changes(Vector3i(0, 60, 0), true, at).is_empty(), "it does not dig into rock")


func test_the_host_works_the_earth_staff_and_it_wears() -> void:
	var c := _controller()
	for x in range(-1, 2):
		for z in range(-1, 2):
			c.world_edit(Vector3i(x, 100, z), TerrainGenerator.DIRT)
			c.world_edit(Vector3i(x, 99, z), TerrainGenerator.DIRT)
	c.inventory.add("earth_staff", 1)
	var had := c.inventory.uses_left(0)
	assert_true(c.workable(TerrainGenerator.DIRT, "earth_staff") and not c.workable(TerrainGenerator.STONE, "earth_staff"))
	assert_true(c.host_work(1, Vector3i(0, 100, 0), Vector3(0, 102, 0), c.inventory, 0).ok)
	assert_eq(c.block_at(Vector3i(0, 101, 0)), TerrainGenerator.DIRT)
	assert_true(c.host_work(1, Vector3i(0, 101, 0), Vector3(0, 102, 0), c.inventory, 0, true).ok, "down again")
	assert_eq(c.block_at(Vector3i(0, 101, 0)), TerrainGenerator.AIR)
	assert_true(c.inventory.uses_left(0) <= had)
	assert_eq(c.host_work(1, Vector3i(0, 100, 0), Vector3(0, 140, 0), c.inventory, 0).error, "out_of_reach")


func test_light_opens_doors_that_touch_and_starts_lifts() -> void:
	var c := _controller()
	for y in [100, 101, 102]:
		c.world_edit(Vector3i(0, y, 0), BlockLibrary.LIGHT_DOOR)
	c.world_edit(Vector3i(40, 100, 0), BlockLibrary.LIGHT_DOOR)
	var w := LightWorks.new()
	w.setup(c, 1)
	host.add_child(w)
	c.world_edit(Vector3i(3, 100, 0), BlockLibrary.LIGHT_LIFT)
	assert_eq(w.cells.size(), 5, "what was there, and what is built later")
	assert_eq(w.shine(Vector3(1.5, 96, 0)), 4, "the whole gate and the lift; not the one far off")
	assert_eq([c.block_at(Vector3i(0, 102, 0)), c.block_at(Vector3i(3, 100, 0)), c.block_at(Vector3i(40, 100, 0))],
		[BlockLibrary.LIGHT_DOOR_OPEN, BlockLibrary.LIGHT_LIFT_ON, BlockLibrary.LIGHT_DOOR])
	assert_true(BlockLibrary.walk_through(BlockLibrary.LIGHT_DOOR_OPEN) and not BlockLibrary.walk_through(BlockLibrary.LIGHT_DOOR))
	assert_near(w.lift_top(Vector3(3.5, 105.0, 0.5)), 100.0 + LightWorks.TALL + 1.0, 0.01)
	assert_eq(w.lift_top(Vector3(5.5, 105.0, 0.5)), -INF, "beside it there is nothing")
	c.world_edit(Vector3i(3, 110, 0), BlockLibrary.PLANKS)
	assert_near(w.lift_top(Vector3(3.5, 105.0, 0.5)), 110.0, 0.01, "as far as the ceiling")
	assert_eq(w.lift_top(Vector3(3.5, 112.0, 0.5)), -INF, "not through it")
	w.taken = func(cell: Vector3i) -> bool: return cell == Vector3i(0, 101, 0)
	assert_eq(w.shine(Vector3(0, 100, 0), 1.6), 0, "it does not shut on anybody")
	w.taken = Callable()
	assert_eq(w.shine(Vector3(0, 100, 0), 1.6), 3)
	assert_eq([BlockLibrary.item_block(BlockLibrary.LIGHT_DOOR_OPEN), BlockLibrary.item_block(BlockLibrary.LIGHT_LIFT_ON)], [BlockLibrary.LIGHT_DOOR, BlockLibrary.LIGHT_LIFT], "one gets back what one put there")


func _towers(c: BuildingController, mode: int, saved: Variant = null) -> WindTowers:
	var t := WindTowers.new()
	t.transport = func(peer: int, method: StringName, args: Array) -> void: _said.append([peer, method, args])
	var b := _body(Vector3(0, 100, 0))
	t.player_for = func(_p: int) -> Variant: return b
	t.setup(c, mode, saved)
	host.add_child(t)
	return t


func test_a_small_wind_tower_decides_the_weather_round_it() -> void:
	_said.clear()
	var c := _controller()
	c.inventories[2] = Inventory.new(c.registry)
	c.world_edit(Vector3i(1, 100, 0), BlockLibrary.WIND_TOWER)
	var t := _towers(c, 1)
	assert_eq(t.weather_at(Vector3(1, 100, 0)), "")
	assert_eq(t.handle_turn(1, Vector3i(1, 100, 0)), "")
	assert_eq([t.weather_at(Vector3(30, 60, 0)), t.weather_at(Vector3(200, 60, 0))], [Weather.CLEAR, ""], "round it, and no farther")
	assert_eq(_said.back(), [2, &"wind_tower_now", [Vector3i(1, 100, 0), Weather.CLEAR]])
	t.handle_turn(2, Vector3i(1, 100, 0))
	assert_eq(t.weather_at(Vector3.ZERO), Weather.RAIN)
	assert_eq([t.handle_turn(1, Vector3i(90, 100, 0)), t.handle_turn(1, Vector3i(0, 100, 1)), t.handle_turn(1, "x")], ["too_far", "gone", "malformed"])
	var again := _towers(c, 1, JSON.parse_string(JSON.stringify(t.to_save())))
	assert_eq(again.weather_at(Vector3.ZERO), Weather.RAIN, "kept")
	var guest := _towers(c, 0)
	guest.receive_all([[Vector3i(1, 100, 0), Weather.FOG], ["no"], [Vector3i.ZERO, "hail"]])
	assert_eq([guest.weather_at(Vector3.ZERO), guest.kinds.size()], [Weather.FOG, 1])
	c.world_edit(Vector3i(1, 100, 0), TerrainGenerator.AIR)
	assert_eq(t.weather_at(Vector3.ZERO), "", "gone with the tower")


func test_the_weather_of_a_tower_goes_before_the_sky() -> void:
	var d := DayNight.new()
	d.clock = DayClock.new()
	d.world_seed = SEED
	d.weather_set = Weather.RAIN
	assert_near(d.weather_amount(Weather.RAIN), 1.0, 0.001)
	d.local_weather = func() -> String: return Weather.CLEAR
	assert_eq([d.weather_amount(Weather.RAIN), d.snow_lying()], [0.0, 0.0])
	d.local_weather = func() -> String: return Weather.RAIN
	assert_eq([d.weather_amount(Weather.RAIN), d.weather_amount(Weather.FOG), d.snow_lying()], [1.0, 0.0, 1.0])
	d.free()


func test_a_wind_sail_makes_a_boat_faster_and_comes_back_with_it() -> void:
	var c := _controller()
	for x in range(-3, 4):
		for z in range(-60, 4):
			c.world_edit(Vector3i(x, 99, z), TerrainGenerator.WATER)
	var boats := BoatSync.new()
	boats.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	var me := _body(Vector3(0, 100, 2))
	boats.player_for = func(_p: int) -> Variant: return me
	boats.setup(c, 1)
	host.add_child(boats)
	var planes := PlaneFleet.new()
	host.add_child(planes)
	var s := SailSync.new()
	s.player_for = boats.player_for
	s.transport = boats.transport
	s.setup(c, boats, planes, 1)
	host.add_child(s)
	c.inventory.add("wind_sail", 2)
	assert_eq(s.handle_rig(1, 0), "none", "nothing to put it on")
	var b := boats._add(Vector3(0.5, 100, 0.5), 0.0)
	assert_eq([s.handle_rig(1, 0), c.inventory.count("wind_sail"), b.sail, s.rigged], ["rigged", 1, true, {"b%d" % b.id: true}])
	assert_eq([s.handle_rig(1, 0), c.inventory.count("wind_sail")], ["has", 1])
	for i in 120:
		b.motion.step(1.0 / 30.0, 1.0, 0.0)
	assert_near(b.motion.speed, BoatMotion.SPEED * BoatMotion.SAILS, 0.1)
	var saved: Array = JSON.parse_string(JSON.stringify(boats.to_save()))
	assert_eq(saved[0].sail, true)
	b.motion.place(Vector3(0.5, 100, 0.5), 0.0)
	assert_eq(boats.handle_take(1, b.id, 100000), "")
	assert_eq([c.inventory.count("wind_sail"), c.inventory.count("rowboat")], [2, 1])


func test_painted_stones_and_older_worlds() -> void:
	for i in StormMurals.COUNT:
		assert_true(Strings.has("mural.%d" % (i + 1)))
		assert_eq(StormMurals.paint(i).get_size(), StormMurals.PIXELS)
		var at: Dictionary = StormMurals.spot(SEED, i)
		var one: Dictionary = StormIsles.isles(SEED)[i + 1]
		assert_true(StormIsles.out_of(SEED, one, at.pos.x, at.pos.z) < 0.9, "stone %d stands on its isle" % i)
	assert_eq([StormMurals.darkness(12.0), StormMurals.darkness(23.0), StormMurals.darkness(2.0)], [0.0, 1.0, 1.0])
	assert_eq(WorldSave.migrate({"format_version": 56, "terrain_version": 15}).envelope.get("wind_towers"), [])
