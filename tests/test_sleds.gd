extends "res://tests/base_test.gd"
## S15-4: sleds: how they slide on snow and elsewhere, what stops them, getting on and off, and what is saved.

const SEED := 12345
const A := 2
const B := 3
const FLAT := 100

## What the ground is made of in _hill.
var _made_of := TerrainGenerator.SNOW
var _walls := {}


## A hill that goes down a block every three blocks towards -z from z 0 to z -60, and level ground before and after.
func _height(z: int) -> int:
	return FLAT + clampi(floori(z / 3.0), -20, 0)


func _hill(cell: Vector3i) -> int:
	if _walls.has(cell):
		return _walls[cell]
	return _made_of if cell.y <= _height(cell.z) else TerrainGenerator.AIR


func _sled(z: float, yaw := 0.0) -> SledMotion:
	var m := SledMotion.new(_hill)
	m.place(Vector3(0.5, _height(floori(z)) + 1.0, z), yaw)
	m.ridden = true
	return m


func _slide(m: SledMotion, seconds: float, throttle: float, steer := 0.0, people: Array = []) -> float:
	var fastest := 0.0
	for i in int(seconds * 60.0):
		m.step(1.0 / 60.0, throttle, steer, [], people)
		fastest = maxf(fastest, absf(m.speed))
		assert_true(m.pos.is_finite())
	return fastest


func test_a_push_at_the_top_and_down_it_goes() -> void:
	_made_of = TerrainGenerator.SNOW
	_walls = {}
	var m := _sled(3.0)
	_slide(m, 3.0, 0.0)
	assert_true(m.at_rest(), "nobody pushed")
	_slide(m, 1.5, 1.0)
	var fastest := _slide(m, 7.0, 0.0)
	assert_true(fastest > 8.0 and fastest <= SledMotion.MAX_SPEED, "fast: %.1f" % fastest)
	assert_true(m.pos.z < -50.0, "far: %s" % m.pos)
	_slide(m, 20.0, 0.0)
	assert_true(m.at_rest(), "it comes to rest on the level: %s %.2f" % [m.pos, m.speed])
	assert_near(m.pos.y, FLAT - 19.0, 0.01)


func test_it_brakes_and_goes_nowhere_by_itself() -> void:
	_made_of = TerrainGenerator.SNOW
	_walls = {}
	var m := _sled(3.0)
	_slide(m, 4.0, 1.0)
	assert_true(m.speed > 4.0)
	_slide(m, 2.0, -1.0)
	assert_true(m.speed <= 0.0, "%.2f" % m.speed)
	var left := _sled(-20.0)
	left.ridden = false
	left.speed = 6.0
	_slide(left, 1.5, 0.0)
	var at := left.pos
	_slide(left, 5.0, 0.0)
	assert_true(left.at_rest() and left.pos == at, "an empty one stays on the slope")


func test_it_hardly_slides_without_snow_but_always_gets_somewhere() -> void:
	_made_of = TerrainGenerator.GRASS
	_walls = {}
	var m := _sled(3.0)
	assert_false(m.on_snow())
	assert_true(_slide(m, 8.0, 1.0) < 3.0, "no snow")
	m = _sled(3.0)
	m.snow_lies = true
	assert_true(m.on_snow(), "after a snowfall")
	assert_true(_slide(m, 8.0, 1.0) > 8.0)
	m = _sled(6.0)
	m.snow_lies = true
	for x in range(-3, 4):
		for z in range(0, 12):
			_walls[Vector3i(x, FLAT + 6, z)] = BlockLibrary.PLANKS
	assert_false(m.on_snow(), "none under a roof")
	_walls = {}
	var up := _sled(-30.0, PI)
	_slide(up, 8.0, 1.0)
	assert_true(up.pos.z > -27.0, "uphill on foot, slowly: %s" % up.pos)


func test_walls_and_people_stop_it() -> void:
	_made_of = TerrainGenerator.SNOW
	_walls = {}
	for x in range(-40, 41):
		for y in 12:
			_walls[Vector3i(x, _height(-20) + y, -20)] = BlockLibrary.PLANKS
	var m := _sled(3.0)
	_slide(m, 1.0, 1.0)
	var fastest := _slide(m, 7.0, 0.0)
	assert_true(m.pos.z > -19.7 and m.speed < fastest * 0.4, "%s %.1f of %.1f" % [m.pos, m.speed, fastest])
	for z in range(-20, -13):
		for y in 12:
			for x: int in [-1, 2]:
				_walls[Vector3i(x, _height(z) + y, z)] = BlockLibrary.PLANKS
	m = _sled(3.0)
	for i in 9:
		_slide(m, 1.0, 1.0)
		assert_true(m.pos.z > -19.7, "in a dead end: %s" % m.pos)
	assert_true(m.speed < 4.0, "%.1f" % m.speed)
	m = _sled(-18.0)
	_slide(m, 4.0, -1.0)
	assert_true(m.pos.z > -16.0, "and back out again: %s" % m.pos)
	_walls = {}
	m = _sled(3.0)
	_slide(m, 9.0, 1.0, 0.0, [Vector3(0.5, _height(-20) + 1.0, -20.0)])
	assert_true(m.pos.z + 20.0 >= SledMotion.KEEP_OFF_FEET - 0.05, "%s" % m.pos)
	assert_eq(m.stopped_by, "someone")


func test_it_flies_off_a_ledge_and_water_holds_it() -> void:
	var ledge := func(cell: Vector3i) -> int:
		if cell.z >= 0:
			return TerrainGenerator.SNOW if cell.y <= FLAT else TerrainGenerator.AIR
		return TerrainGenerator.AIR if cell.y > FLAT - 9 else (TerrainGenerator.WATER if cell.y > FLAT - 14 else TerrainGenerator.STONE)
	var m := SledMotion.new(ledge)
	m.place(Vector3(0.5, FLAT + 1.0, 8.0), 0.0)
	m.ridden = true
	m.speed = 9.0
	var flew := false
	for i in 60 * 6:
		m.step(1.0 / 60.0, 0.0, 0.0)
		flew = flew or m.flying
	assert_true(flew and m.pos.z < 0.0, "%s" % m.pos)
	assert_near(m.pos.y, FLAT - 8.0, 0.01, "on the water, not under it")
	assert_true(m.at_rest())


## S15-8: two blocks down it takes off instead of catching on the edge; slowly it only goes down; and a long run is fast.
func test_it_catches_air_off_small_ledges() -> void:
	for drop: int in [2, 3, 5]:
		for speed: float in [1.5, 3.0, 6.0, 10.0, 18.0]:
			var ledge := func(cell: Vector3i) -> int:
				return TerrainGenerator.SNOW if cell.y <= (FLAT if cell.z >= 0 else FLAT - drop) else TerrainGenerator.AIR
			var m := SledMotion.new(ledge)
			m.place(Vector3(0.5, FLAT + 1.0, 1.5), 0.0)
			m.ridden = true
			m.speed = speed
			var high := m.pos.y
			var air := 0.0
			for i in 60 * 3:
				var was := m.pos
				m.step(1.0 / 60.0, 1.0 if speed < 3.5 else 0.0, 0.0)
				assert_eq(m.stopped_by, "", "%d down at %.1f: %s" % [drop, speed, m.pos])
				high = maxf(high, m.pos.y)
				air += Vector2(m.pos.x - was.x, m.pos.z - was.z).length() if m.flying else 0.0
			assert_true(m.pos.z < -3.0 and is_equal_approx(m.pos.y, FLAT + 1.0 - drop), "%d down at %.1f: %s" % [drop, speed, m.pos])
			if speed >= 6.0:
				assert_true(high > FLAT + 1.02 and air > speed * 0.3, "%d down at %.1f: %.2f up, %.1f far" % [drop, speed, high - FLAT - 1.0, air])
				assert_true(m.speed > speed * 0.5, "and slides on: %.1f of %.1f" % [m.speed, speed])
	_made_of = TerrainGenerator.SNOW
	_walls = {}
	var down := _sled(3.0)
	assert_true(_slide(down, 8.0, 0.0 if down.speed > 3.0 else 1.0) > 13.0)


func test_wherever_anyone_steers_it_stays_on_the_ground() -> void:
	seed(5)
	var land := func(cell: Vector3i) -> int:
		var h := FLAT + int(4.0 * sin(cell.x * 0.21) + 5.0 * cos(cell.z * 0.17))
		if posmod(cell.x, 9) == 4 and posmod(cell.z, 7) == 3:
			h += 4  # trees
		return TerrainGenerator.SNOW if cell.y <= h else TerrainGenerator.AIR
	var m := SledMotion.new(land)
	m.place(Vector3(0.5, FLAT + 6.0, 0.5), 0.0)
	m.ridden = true
	for i in 120:
		_slide(m, 0.4, [1.0, 0.0, 1.0, -1.0][randi() % 4], randf_range(-1.0, 1.0))
		assert_eq(int(land.call(Vector3i((m.pos + Vector3(0, 0.9, 0)).floor()))), TerrainGenerator.AIR, "%s" % m.pos)
		var under := 0
		while under < 12 and int(land.call(Vector3i((m.pos - Vector3(0, under + 0.01, 0)).floor()))) == TerrainGenerator.AIR:
			under += 1
		assert_true(under < 9, "%s" % m.pos)
	assert_true(m.pos.length() > 20.0)


# --- The host ---------------------------------------------------------------------------------------

func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	for x in 12:
		for z in 12:
			c.world_edit(Vector3i(x, FLAT, z), TerrainGenerator.STONE)
	var bodies := {}
	for peer: int in [1, A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(6, FLAT + 1, 8)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
		c.inventories[peer].add("sled", 1)
	return {"c": c, "bodies": bodies, "sent": [], "snow": false}


func _sync(w: Dictionary, host_mode := 1, saved: Variant = null) -> SledSync:
	var s := SledSync.new()
	s.bodies = func() -> Dictionary: return w.bodies
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.snow_lies = func() -> bool: return w.snow
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	s.setup(w.c, host_mode, saved)
	host.add_child(s)
	s.is_host = host_mode == 1
	s.set_process(false)
	s.set_physics_process(false)
	return s


func _free(w: Dictionary, sleds: Array) -> void:
	for s: SledSync in sleds:
		s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


func _told(w: Dictionary, peer: int, method: StringName) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == method).map(func(m: Array) -> Array: return m[2])


func test_putting_down_getting_on_and_taking_up() -> void:
	var w := _world()
	var s := _sync(w)
	assert_eq(s.handle_launch(A, 0, Vector3i(6, FLAT + 1, 6), 0.0, 0), "")
	assert_eq([w.c.inventories[A].count("sled"), s.boats.size()], [0, 1])
	var id: int = s.boats.keys()[0]
	assert_near(s.boats[id].motion.pos.y, FLAT + 1.0, 0.001)
	assert_eq(s.handle_use(A, id, 1000), "row")
	assert_eq(_told(w, A, &"boat_event"), [["row"], ["no_snow"]], "told that it will not slide here")
	w.snow = true
	assert_eq([s.handle_use(B, id, 1000), s.handle_use(1, id, 1000)], ["ride", "full"])
	assert_true(s.boats[id].body == null or s.boats[id].body is SledBody)
	s.take_keys(B, 1.0, 0.0)
	assert_eq(s.boats[id].keys, [0.0, 0.0], "only who sits in front")
	s.take_keys(A, 1.0, 0.0)
	for i in 20:
		s.tick(0.05)
		s.take_keys(A, 1.0, 0.0)
	assert_true(s.boats[id].motion.pos.z < 5.0 and (s.boats[id].motion as SledMotion).snow_lies, "%s" % s.boats[id].motion.pos)
	assert_eq(s.handle_take(1, id, 3000), "in_use")
	s.handle_use(A, id, 3000)
	s.handle_use(B, id, 3000)
	assert_eq(s.boats[id].seats, [0, 0])
	assert_eq(_told(w, A, &"boat_out").size(), 1)
	w.bodies[A].global_position = s.boats[id].motion.pos
	assert_eq(s.handle_take(A, id, 4000), "")
	assert_eq([w.c.inventories[A].count("sled"), w.c.inventories[A].count("rowboat"), s.boats.size()], [1, 0, 0])
	_free(w, [s])


func test_sleds_are_saved_and_late_joiners_hear_of_them() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, Vector3i(6, FLAT + 1, 6), 0.5, 0)
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _sync(w, 1, saved)
	assert_eq(again.boats.size(), 1)
	assert_near(again.boats[1].motion.yaw, 0.5, 0.001)
	assert_true(again.boats[1].motion is SledMotion)
	w.sent.clear()
	again.handle_request(B)
	var guest := _sync(w, 0)
	guest.receive_boat.callv(_told(w, B, &"boat_now")[0])
	assert_eq(guest.boats[1].net.pos, again.boats[1].motion.pos)
	assert_eq(guest.spot_in_view(again.boats[1].motion.pos + Vector3(0, 1.5, 1.5), Vector3(0, -1, -1).normalized()).get("type", ""), "sled")
	var old := WorldSave.migrate({"format_version": 47})
	assert_eq((old.envelope as Dictionary).get("sleds"), [])
	_free(w, [s, again, guest])


func test_everything_it_says_has_words_and_it_can_be_made() -> void:
	for k: String in SledSync.TOLD.values() + ["sled.hint", "compass.sled", "compass.sled_far"]:
		assert_true(Strings.t(k) != k, k)
	assert_eq(BoatSync.EVENTS.keys().filter(func(k: String) -> bool: return not SledSync.TOLD.has(k)), [])
	assert_true(SledBody.hiss().get_length() > 1.0)
	assert_true(ItemIcons.image_for("sled", ItemRegistry.load_file()) != null)


# --- S18-3 --------------------------------------------------------------------------------------------

func _put(s: SledSync, z: float) -> BoatSync.Boat:
	return s._add(Vector3(6.5, _height(floori(z)) + 1.0, z), 0.0)


func test_a_train_goes_where_the_front_one_goes() -> void:
	_made_of = TerrainGenerator.SNOW
	_walls = {}
	var w := _world()
	(w.c as BuildingController).edit_log.terrain_getter = _hill
	for x in 12:
		for z in 12:
			w.c.world_edit(Vector3i(x, FLAT, z), TerrainGenerator.SNOW)
	var s := _sync(w)
	var a := _put(s, 3.0)
	var b := _put(s, 5.5)
	var c := _put(s, 8.0)
	assert_eq(s.handle_hook(1, b.id, 1000), "hooked")
	assert_eq(s.handle_hook(1, c.id, 2000), "hooked")
	assert_eq([b.behind, c.behind], [a.id, b.id], "each behind the one before it")
	assert_eq(s.train_of(c), [a, b, c] as Array[BoatSync.Boat])
	assert_eq(s.handle_hook(1, a.id, 3000), "alone", "no ring")
	assert_eq(_told(w, 0, &"sled_hooked").size(), 2)
	a.seats[0] = 1
	for i in 60 * 9:
		a.keys = [1.0 if i < 100 else 0.0, 0.3 if i % 200 < 60 else -0.2]
		a.keys_age = 0.0
		s.tick(1.0 / 60.0)
		for pair: Array in [[a, b], [b, c]]:
			var gap: float = (pair[0].motion.pos as Vector3).distance_to(pair[1].motion.pos)
			assert_true(gap < SledSync.ROPE + 0.7, "the rope holds: %.2f" % gap)
	assert_true(a.motion.pos.z < -30.0 and c.motion.pos.z < -25.0, "%s %s" % [a.motion.pos, c.motion.pos])
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _sync(w, 1, saved)
	assert_eq(again.boats.values().map(func(q: BoatSync.Boat) -> int: return q.behind), [0, 1, 2], "a train is a train after loading")
	w.bodies[1].global_position = b.motion.pos
	assert_eq(s.handle_hook(1, b.id, 4000), "too_far", "not while sitting on one")
	a.seats[0] = 0
	assert_eq(s.handle_hook(1, b.id, 5000), "unhooked")
	assert_eq(s.train_of(c), [b, c] as Array[BoatSync.Boat])
	s.receive_gone(b.id)
	assert_eq(c.behind, 0, "the one before it was taken up")
	_free(w, [s, again])


func test_a_run_is_timed() -> void:
	var w := _world()
	var s := _sync(w)
	var c: BuildingController = w.c
	var r := SledRuns.new()
	r.sleds = s
	r.transport = s.transport
	r.id_for = func(peer: int) -> String: return "id%d" % peer
	r.name_for = func(peer: int) -> String: return "P%d" % peer
	r.setup(c, 1)
	host.add_child(r)
	r.set_physics_process(false)
	var from := Vector3i(2, FLAT + 1, 0)
	var to := Vector3i(2, FLAT + 1, 60)
	c.world_edit(from, FestiveShapes.RUN_START)
	c.world_edit(to, FestiveShapes.RUN_FINISH)
	var b := s._add(Vector3(3, FLAT + 1, 1), 0.0)
	b.seats[0] = A
	var ride := func(speed: float) -> void:
		b.motion.pos.z = 1.0
		while b.motion.pos.z < 62.0:
			r.tick(0.1)
			b.motion.pos.z += speed * 0.1
	ride.call(10.0)
	assert_eq(_told(w, A, &"run_clock"), [[SledRuns.READY], [SledRuns.RUNNING], [SledRuns.OFF]])
	var done := _told(w, A, &"run_done")
	assert_eq([done.size(), done[0][3], done[0][4]], [1, "first", true])
	assert_true(absf(float(done[0][1]) - 5.2) < 0.4, "about five seconds: %s" % done[0][1])
	ride.call(5.0)
	assert_eq(_told(w, A, &"run_done")[1][3], "done", "slower")
	b.seats[0] = B
	ride.call(12.0)
	assert_eq(_told(w, A, &"run_done")[2].slice(3), ["record", false], "everybody hears of it")
	b.seats[0] = A
	ride.call(11.0)
	assert_eq(_told(w, A, &"run_done")[3][3], "best")
	var board: Array = r.boards_for(A)[0]
	assert_eq([board[2][0][0], board[2][1][0]], ["P3", "P2"], "the fastest first")
	assert_true(float(board[3]) > 0.0)
	assert_eq(r.boards_for(1)[0][3], 0.0)
	r.tick(0.1)
	b.motion.pos.z = 1.0
	r.tick(0.1)
	b.motion.pos.z = 20.0
	r.tick(0.1)
	b.seats[0] = 0
	r.tick(0.1)
	assert_true(r.clocks.is_empty(), "off the sled, off the clock")
	var again := SledRuns.new()
	again.transport = s.transport
	again.id_for = r.id_for
	again.setup(c, 1, JSON.parse_string(JSON.stringify(r.to_save())))
	assert_eq(again.boards_for(A), r.boards_for(A), "saved")
	again.load_saved({"flags": 3, "runs": [{"from": "x"}, 4]})
	c.world_edit(to, TerrainGenerator.AIR)
	assert_true(r.times.is_empty(), "no finish, no times")
	again.free()
	r.free()
	_free(w, [s])
