extends "res://tests/base_test.gd"
## S5-11 (terrain version 7): the lighthouse ruin and relighting it, the hidden grotto, and the light puzzle in
## the old cities.

const SEEDS := [12345, 777, 4242]
const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEA := TerrainGenerator.SEA_LEVEL


func _lighthouse(s: int) -> StructurePlacer.Placement:
	for p: StructurePlacer.Placement in StructurePlacer.placements(s):
		if p.id == StructurePlacer.LIGHTHOUSE:
			return p
	return null


func _controller(s: int) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(s, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func test_every_world_has_a_lighthouse_and_a_grotto_by_its_first_sea() -> void:
	T.use_version(T.VERSION)
	for s in SEEDS + range(1, 9):
		var p := _lighthouse(s)
		assert_true(p != null, "seed %d has a lighthouse" % s)
		if p == null:
			continue
		var c := p.center()
		assert_true(Vector2(c.x, c.z).length() < 500.0, "a walk from spawn")
		var floor_y := p.origin.y + StructurePlacer.LIGHTHOUSE_FOOTING - 1
		for d: Vector2i in [Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5)]:
			var h := T.height_at(s, floori(c.x) + d.x, floori(c.z) + d.y)
			assert_true(h <= floor_y and h >= floor_y - 2, "it neither floats nor is buried")
		var g := Grottoes.first(s)
		assert_false(g.is_empty(), "seed %d has a grotto" % s)
		assert_true(Vector2(c.x, c.z).distance_to(g.hall) >= 20.0)


func test_the_lighthouse_can_be_climbed() -> void:
	T.use_version(T.VERSION)
	var p := _lighthouse(12345)
	for y in range(3, 22):
		var cell := p.to_world(Vector3i(3, y, 6))
		assert_true(BlockLibrary.is_ladder(T.block_at(12345, cell.x, cell.y, cell.z)), "a ladder at %d" % y)
	for local: Vector3i in [Vector3i(6, 3, 10), Vector3i(6, 4, 10), Vector3i(5, 3, 6), Vector3i(3, 22, 6), Vector3i(3, 23, 6), Vector3i(6, 23, 6), Vector3i(6, 22, 10), Vector3i(6, 23, 10)]:
		var cell := p.to_world(local)
		assert_eq(T.block_at(12345, cell.x, cell.y, cell.z), T.AIR, "open at %s" % local)


func test_a_grotto_can_be_walked_into_and_is_hidden() -> void:
	T.use_version(T.VERSION)
	for s: int in SEEDS:
		var g := Grottoes.first(s)
		var dir: Vector2 = g.dir
		var across := dir.orthogonal() * float(g.side)
		for u in range(0, int(g.length)):  # (then the hall's own ledge)
			var q := (g.mouth as Vector2) + dir * u + across * 1.4
			var c := Grottoes.cut(s, roundi(q.x), roundi(q.y))
			assert_true(c != Grottoes.NO_CUT and c.x == SEA and c.y >= SEA + 2, "seed %d: a dry ledge to walk at %d (%s)" % [s, u, c])
		var hall := g.center as Vector2i
		assert_eq(T.block_at(s, hall.x, SEA, hall.y), T.WATER, "a pool")
		assert_eq(T.block_at(s, hall.x, SEA + 3, hall.y), T.AIR)
		var ledge := 0
		for k in 24:
			var q := (g.hall as Vector2) + Vector2.from_angle(TAU * k / 24.0) * 6.4
			ledge += 1 if Grottoes.cut(s, roundi(q.x), roundi(q.y)).x == SEA else 0
		assert_true(ledge >= 19, "seed %d: a ledge round the pool (%d)" % [s, ledge])
		var h := T.height_at(s, hall.x, hall.y)
		assert_true(h > SEA + 8, "rock over it")
		assert_true(T.block_at(s, hall.x, h - 1, hall.y) != T.AIR)
		var caps := 0
		for z in range(-9, 10):
			for x in range(-9, 10):
				if T.block_at(s, hall.x + x, SEA + 1, hall.y + z) == T.GLOWCAP:
					caps += 1
		assert_true(caps >= 4, "seed %d: glowcaps (%d)" % [s, caps])
		var things := Grottoes.things_of(g)
		for m in things.structure.markers:
			var at := things.to_world(m.pos)
			assert_eq(T.block_at(s, at.x, SEA, at.z) not in [T.AIR, T.WATER], true, "seed %d: the %s stands on the ledge" % [s, m.id])
			assert_true(T.block_at(s, at.x, SEA + 2, at.z) == T.AIR)
		# It is found from inside, not from the cliff above.
		var l := Landmarks.around(s, Vector3(hall.x, h + 1, hall.y)).filter(func(e: Dictionary) -> bool: return e.id == Grottoes.FIRST)
		assert_eq(l.size(), 1)
		assert_eq(Landmarks.reached(l, Vector3(hall.x, h + 1, hall.y), {}), [] as Array[String])
		assert_eq(Landmarks.reached(l, Vector3(hall.x, SEA + 1, hall.y), {}), [Grottoes.FIRST] as Array[String])
		assert_eq(Landmarks.far(s, Grottoes.FIRST).name_key, "landmark.grotto")


func test_they_recur_along_the_coasts_of_the_world() -> void:
	T.use_version(T.VERSION)
	var lights := 0
	for p: Dictionary in Regions.places_near(12345, Vector2.ZERO, 2000.0):
		if p.kind == Regions.LIGHTHOUSE:
			assert_true(p.built and (p.structures as Array).size() == 1)
			lights += 1
	assert_true(lights >= 3, "%d lighthouses" % lights)
	var far := Grottoes.near(12345, Vector2.ZERO, 2000.0)
	assert_true(far.size() >= 6)
	var g: Dictionary = far[-1]
	assert_eq(Grottoes.by_id(12345, g.id), g)
	assert_true(Regions.is_place_key("%s/grotto/chest" % g.id))
	assert_eq([Grottoes.by_id(12345, "gx_y"), Grottoes.by_id(12345, "glade/first")], [{}, {}])


func test_version_7_only_adds_to_version_6() -> void:
	T.use_version(T.VERSION)
	T.use_version(6)
	assert_eq(_lighthouse(12345), null)
	assert_eq(Grottoes.first(12345), {})
	var before: Array = []
	var routes: Array = PathPlanner.routes(12345).map(func(r: Dictionary) -> Array: return r.line)
	for i in 1500:
		before.append(T.height_at(12345, (i * 97) % 1400 - 700, (i * 61) % 1300 - 650))
	T.use_version(7)
	assert_eq(PathPlanner.routes(12345).map(func(r: Dictionary) -> Array: return r.line), routes, "the paths are where they were")
	for i in 1500:
		var x := (i * 97) % 1400 - 700
		var z := (i * 61) % 1300 - 650
		if T.height_at(12345, x, z) != before[i]:
			assert_false(Grottoes.near(12345, Vector2(x, z), 40.0).is_empty(), "%d, %d changed" % [x, z])


func test_a_lantern_lights_the_lamp_and_keeps_the_mist_away() -> void:
	T.use_version(T.VERSION)
	var c := _controller(12345)
	var sync := StructureSync.new()
	sync.light_data = BlockLightData.load_file(c.registry)
	host.add_child(sync)
	sync.setup(12345, c, 1)
	var key := "lighthouse/lamp"
	assert_true(sync.lamps.has(key) and not sync.lamps[key].lit)
	var changes: Array = []
	sync.lamp_changed.connect(func(k: String, lit: bool, live: bool) -> void: changes.append([k, lit, live]))
	var cell: Vector3i = sync.lamps[key].cell
	c.world_edit(cell, BlockLibrary.PLANKS)
	assert_false(sync.lamps[key].lit, "only a light will do")
	c.world_edit(cell, T.AIR)
	c.world_edit(cell, c.registry.block_id("lantern"))
	assert_eq(changes, [[key, true, true]])
	# A loaded save shows it lit with no celebration.
	var again := StructureSync.new()
	again.light_data = sync.light_data
	host.add_child(again)
	again.setup(12345, c, 1)
	assert_true(again.lamps[key].lit)
	c.world_edit(cell, T.AIR)
	assert_false(sync.lamps[key].lit or again.lamps[key].lit)
	var lights := LightChooser.new()
	var near := Vector3(cell) + Vector3(40, -20, 10)
	assert_eq(DarkMist.light_clear(near, lights, {}), 1.0)
	lights.beacons[cell] = LighthouseLight.CLEAR
	assert_eq(DarkMist.light_clear(near, lights, {}), 0.0, "the headland is clear")
	assert_eq(DarkMist.light_clear(near + Vector3(60, 0, 0), lights, {}), 1.0, "and no more than that")
	for n: Node in [sync, again, c]:
		n.free()


func _puzzle(c: BuildingController, host_mode: int, seat: Node3D, p: StructurePlacer.Placement, transport: Callable) -> PuzzleSync:
	var z := PuzzleSync.new()
	z.transport = transport
	z.player_for = func(_id: int) -> Node3D: return seat
	host.add_child(z)
	z.setup(c, host_mode)
	z.add_placement(p)
	return z


func test_every_city_heart_has_a_light_puzzle_that_can_be_solved() -> void:
	T.use_version(T.VERSION)
	var hearts := Ruins.hearts_near(12345, Vector2.ZERO, 900.0)
	assert_true(hearts.size() >= 2)
	var p := Ruins.heart_placement(12345, hearts[0])
	var c := _controller(12345)
	var body := Node3D.new()
	host.add_child(body)
	var guest: Array = [null]
	var h := _puzzle(c, 1, body, p, func(_peer: int, method: StringName, args: Array) -> void: guest[0].callv(method, args))
	var g := _puzzle(c, 0, body, p, func(_peer: int, method: StringName, args: Array) -> void:
		if method == &"req_turn":
			h.handle_turn(7, args[0], args[1]))
	guest[0] = g
	var key := "%s/heart/light" % hearts[0].id
	assert_true(h.puzzles.has(key) and Regions.is_place_key(key))
	assert_false(h.light_of(key).hit)
	assert_eq(h.puzzles[key].mirrors, g.puzzles[key].mirrors, "the same on every peer")
	body.global_position = Vector3(500, 0, 500)
	assert_eq(h.handle_turn(7, key, 0), "far")
	assert_eq([h.handle_turn(7, key, 9), h.handle_turn(7, "nothing", 0), h.handle_turn(7, 5, "x")], ["unknown", "unknown", "unknown"])
	# The sealed chest.
	var sync := StructureSync.new()
	sync.unlocked = h.is_solved
	host.add_child(sync)
	sync.building = c
	sync.add_placement(p)
	sync.player_for = h.player_for
	var chest := "%s/heart/light_chest" % hearts[0].id
	assert_eq(sync.handle_open(1, chest).error, "sealed")
	assert_eq(sync.is_sealed("%s/heart/chest" % hearts[0].id), false, "the other chest is as before")
	var won: Array = []
	g.solved.connect(func(k: String) -> void: won.append(k))
	var q: Dictionary = h.puzzles[key]
	var want := LightBeam.solution(q.beam, q.dir, q.mirrors, q.prisms, q.stones)
	for m in want.size():  # (the guest turns them all)
		body.global_position = Vector3(q.mirrors[m])
		for i in posmod(int(want[m]) - int(q.start[m]), 4):
			assert_false(h.is_solved(key))
			g.request_turn(key, m)
			assert_eq(g.state_of(key), h.state_of(key))
	assert_true(h.is_solved(key) and g.is_solved(key))
	assert_eq(won, [key])
	assert_eq(h.handle_turn(7, key, 0), "solved", "and stays so")
	assert_true(sync.handle_open(1, chest).error in ["", "too_far", "no_player"], "unsealed")
	var later := PuzzleSync.new()
	host.add_child(later)
	later.load_saved(JSON.parse_string(JSON.stringify(h.to_save())))
	assert_true(later.is_solved(key), "saved")
	later.load_saved({"x": 1, "h1_1/heart/light": {"steps": "no"}, key: 4})
	assert_eq(later.states.size(), 1, "nonsense in a save is left out")
	for n: Node in [h, g, sync, later, body, c]:
		n.free()


func test_a_block_in_the_way_stops_the_light() -> void:
	T.use_version(T.VERSION)
	var clear := func(_c: Vector3i) -> bool: return false
	var straight := LightBeam.shine(Vector3i.ZERO, Vector3i(0, 0, 1), {}, [], [Vector3i(0, 0, 9)], clear)
	assert_true(straight.hit)
	assert_false(LightBeam.shine(Vector3i.ZERO, Vector3i(0, 0, 1), {}, [], [Vector3i(0, 0, 9)], func(c: Vector3i) -> bool: return c.z == 4).hit)
	assert_true(LightBeam.shine(Vector3i.ZERO, Vector3i(0, 0, 1), {Vector3i(0, 0, 3): 2}, [], [Vector3i(0, 0, 9)], clear).hit, "edge-on it goes by")
	assert_false(LightBeam.shine(Vector3i.ZERO, Vector3i(0, 0, 1), {Vector3i(0, 0, 3): 0}, [], [Vector3i(0, 0, 9)], clear).hit, "face-on it goes back")
	# Mirrors in a ring never hold it for ever.
	var ring := {Vector3i(0, 0, 3): 3, Vector3i(3, 0, 3): 1, Vector3i(3, 0, 0): 3, Vector3i(0, 0, 0): 1}
	assert_false(LightBeam.shine(Vector3i(0, 0, 1), Vector3i(0, 0, 1), ring, [], [Vector3i(9, 0, 9)], clear).hit)
