extends "res://tests/base_test.gd"
## S24-4: the submarine: how it goes through the water, its four seats, launching it, and that its riders are left in peace.

const SEED := 12345
const A := 2
const TOP := 100


## A lake 40 wide with its bed at 70, a wall across at z = 0, and air above TOP.
func _lake(cell: Vector3i) -> int:
	if cell.y > TOP:
		return TerrainGenerator.AIR
	if cell.y < 70 or cell.z <= 0 or absi(cell.x) > 20 or cell.z > 40:
		return TerrainGenerator.STONE
	return TerrainGenerator.WATER


func _sub(at: Vector3, yaw := 0.0) -> SubMotion:
	var m := SubMotion.new(_lake)
	m.place(at, yaw)
	return m


func _go(m: SubMotion, seconds: float, throttle: float, steer: float, climb: float, people: Array = []) -> void:
	m.climb = climb
	for i in int(seconds * 60.0):
		m.step(1.0 / 60.0, throttle, steer, [], people)
		assert_true(m.fits(m.pos, m.yaw) and m.in_water(m.pos), "always whole, always in the water: %s" % m.pos)


func test_it_dives_rises_and_hangs_still() -> void:
	var m := _sub(Vector3(0, 90, 30))
	_go(m, 2.0, 0.0, 0.0, 0.0)
	assert_eq(m.pos, Vector3(0, 90, 30), "with nothing pressed it hangs there")
	assert_true(m.at_rest())
	_go(m, 10.0, 0.0, 0.0, -1.0)
	assert_true(m.pos.y > 70.9 and m.pos.y < 71.2, "down to the bed: %s" % m.pos)
	_go(m, 12.0, 0.0, 0.0, 1.0)
	assert_true(m.pos.y > TOP + 0.5 and m.pos.y < TOP + 0.75, "up to where it floats: %s" % m.pos)
	_go(m, 1.0, 0.0, 0.0, 0.0)
	assert_true(m.at_rest())


func test_it_goes_ahead_turns_and_never_gets_stuck() -> void:
	var m := _sub(Vector3(0, 90, 30))
	_go(m, 2.0, 1.0, 0.0, 0.0)
	assert_true(m.pos.z < 20.5 and m.speed > SubMotion.AHEAD - 0.5, "%s" % m.pos)
	_go(m, 4.0, 1.0, 0.0, 0.0)
	assert_true(m.pos.z > 2.9 and m.speed < 0.6, "the wall stops it: %s" % m.pos)
	_go(m, 2.0, -1.0, 0.0, 0.0)
	assert_true(m.pos.z > 5.0, "back it goes")
	_go(m, 2.0, 0.0, 1.0, 0.0)
	assert_true(absf(m.yaw) > 1.0, "and round")
	for i in 60:  # wherever anybody steers it
		_go(m, 0.5, [1.0, -1.0, 1.0][i % 3], [1.0, 0.0, -1.0, 1.0][i % 4], [1.0, 0.0, -1.0][i / 3 % 3])
	assert_true(Vector2(m.pos.x, m.pos.z - 20.0).length() < 30.0)


func test_it_stops_for_swimmers_and_waits_without_water() -> void:
	var m := _sub(Vector3(0, 90, 30))
	_go(m, 4.0, 1.0, 0.0, 0.0, [Vector3(0, 90, 15)])
	assert_true(m.pos.z - 15.0 >= BoatMotion.KEEP_OFF_PEOPLE, "%s" % m.pos)
	assert_eq(m.stopped_by, "someone")
	var dry := SubMotion.new(func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 60 else TerrainGenerator.AIR)
	dry.place(Vector3(0, 70, 0), 0.0)
	for i in 300:
		dry.step(1.0 / 60.0, 1.0, 1.0)
	assert_true(dry.pos.y > 60.0 and dry.pos.y < 61.3 and dry.at_rest() and dry.pos.x == 0.0, "%s" % dry.pos)


func test_where_it_can_be_launched_and_how_one_gets_out() -> void:
	var m := SubMotion.new(_lake)
	assert_true(m.floats(Vector3(0, TOP + 1.0, 20), 0.0) > TOP + 0.5)
	assert_eq(m.floats(Vector3(0, TOP + 1.0, 2), 0.0), BoatMotion.NONE, "too near the wall")
	var pond := SubMotion.new(func(c: Vector3i) -> int: return TerrainGenerator.AIR if c.y > 50 else TerrainGenerator.WATER if c.y == 50 else TerrainGenerator.STONE)
	assert_eq(pond.floats(Vector3(0, 51, 0), 0.0), BoatMotion.NONE, "too shallow")
	m.place(Vector3(0, 80, 20), 0.0)
	var out := m.way_out()
	assert_true(_lake(Vector3i(out.floor())) == TerrainGenerator.WATER and out.distance_to(m.pos) > 1.8 and out.distance_to(m.pos) < 4.0, "%s" % out)
	m.place(Vector3(0, TOP + 0.6, 3.0), PI / 2.0)  # beside the wall, whose top is as high as the water
	out = m.way_out()
	assert_true(out.z < 1.0 and out.y >= TOP + 1.0, "onto the shore: %s" % out)


# --- The host ---------------------------------------------------------------------------------------

func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	for x in 14:
		for z in 14:
			for y in 5:
				c.world_edit(Vector3i(x, TOP - y, z), TerrainGenerator.WATER)
	var bodies := {}
	for peer: int in [1, A, 3, 4, 5]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(7, TOP + 1.0, 7)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
		c.inventories[peer].add(SubSync.SUB, 1)
	return {"c": c, "bodies": bodies, "sent": []}


func _sync(w: Dictionary, host_mode := 1, saved: Variant = null) -> SubSync:
	var s := SubSync.new()
	s.bodies = func() -> Dictionary: return w.bodies
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	s.setup(w.c, host_mode, saved)
	host.add_child(s)
	s.is_host = host_mode == 1
	s.set_process(false)
	s.set_physics_process(false)
	return s


func _free(w: Dictionary, nodes: Array) -> void:
	for n: Node in nodes:
		n.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


func test_four_sit_in_it_and_the_first_drives() -> void:
	var w := _world()
	var s := _sync(w)
	assert_eq(s.handle_launch(A, 0, Vector3i(7, TOP + 1, 7), 0.0, 0), "")
	var b: BoatSync.Boat = s.boats.values()[0]
	assert_eq(b.seats, [0, 0, 0, 0])
	assert_eq([s.handle_use(A, b.id, 1000), s.handle_use(1, b.id, 1000), s.handle_use(3, b.id, 1000), s.handle_use(4, b.id, 1000), s.handle_use(5, b.id, 1000)], ["row", "ride", "ride", "ride", "full"])
	w.bodies[5].global_position = Vector3(60, TOP, 60)
	var from := b.motion.pos
	for i in 60:
		s.take_dive(1, 0.0, 0.0, 1.0)  # (only the driver's keys count)
		s.take_dive(A, NAN, 0.0, -1.0)
		s.take_dive(A, 0.0, 0.0, "x")
		s.tick(1.0 / 60.0)
	assert_eq(b.motion.pos, from)
	for i in 60:
		s.take_dive(A, 0.0, 0.0, -1.0)
		s.tick(1.0 / 60.0)
	assert_true(b.motion.pos.y < from.y - 1.5, "down: %s" % b.motion.pos)
	for i in 180:  # nothing more from the driver: it stops
		s.tick(1.0 / 60.0)
	assert_true(b.motion.at_rest())
	# A guest who comes now sees who sits where, and somebody far off cannot send nonsense.
	var g := _sync(w, 0)
	g.receive_boat.callv(w.sent.filter(func(m: Array) -> bool: return m[1] == &"boat_now").back()[2])
	assert_eq([g.boats[b.id].seats, g.is_riding(4), g.is_riding(5)], [[A, 1, 3, 4], true, false])
	g.receive_boat(9, Vector3.ZERO, 0.0, [1, 2], "")
	g.receive_boat(9, Vector3.ZERO, 0.0, [1, 2, "x", 4], "")
	assert_eq(g.boats.size(), 1)
	assert_eq(s.handle_use(A, b.id, 9000), "out")
	assert_eq(b.seats, [0, 1, 3, 4])
	_free(w, [s, g])


func test_it_is_saved_and_can_be_taken_up() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, Vector3i(7, TOP + 1, 7), 0.0, 0)
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _sync(w, 1, saved)
	assert_eq(again.boats.size(), 1)
	var id: int = again.boats.keys()[0]
	assert_true(again.boats[id].motion.pos.distance_to(s.boats.values()[0].motion.pos) < 0.05)
	assert_eq(again.handle_take(A, id, 1000), "")
	assert_eq([w.c.inventories[A].count(SubSync.SUB), again.boats.size()], [1, 0])
	_free(w, [s, again])


func test_the_texts_the_recipe_and_the_look_are_there() -> void:
	for key: String in SubSync.TOLD.values() + ["sub.hint", "compass.sub", "compass.sub_far", "item.tip.submarine"]:
		assert_true(Strings.has(key), key)
	var reg := ItemRegistry.load_file()
	assert_true(reg.has_item(SubSync.SUB) and ItemIcons.image_for(SubSync.SUB, reg) != null)
	var body := SubBody.new()
	host.add_child(body)
	body.show_at({"pos": Vector3(0, 5, 0), "yaw": 0.4, "speed": 4.0}, 0.1, true)
	body.show_at({"pos": Vector3(0, 4.8, -0.4), "yaw": 0.5, "speed": 4.0}, 0.1, true)
	assert_true(body._lamps[0].light_energy > 0.0 and body.global_position.distance_to(Vector3(0, 4.8, -0.4)) < 0.1)
	body.free()


func test_whoever_sits_in_one_has_air() -> void:
	var w := BreathWatch.new()
	var h := HealthSync.new()
	host.add_child(h)
	w.setup(h, func(_c: Vector3i) -> int: return TerrainGenerator.WATER, 1)
	var b := Node3D.new()
	host.add_child(b)
	w.bodies = func() -> Dictionary: return {1: b}
	var dry := [false]
	w.dry = func(_peer: int) -> bool: return dry[0]
	w.check(5.0)
	var low: float = w.left[1]
	assert_true(low < 1.0)
	dry[0] = true
	for i in 20:
		w.check(1.0)
	assert_eq(w.left[1], 1.0)
	b.free()
	h.free()
	w.free()
