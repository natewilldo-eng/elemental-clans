extends "res://tests/base_test.gd"
## S20-3: Larkfield: where it lies and how it is laid out (Airfield), and the paper plane, the three jobs and who comes home (AirfieldSync).

const SEED := 12345
const AT := Vector2i(426, -347)


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var b := BuildingController.new()
	b.setup(SEED, reg, Inventory.new(reg))
	var s := StructureSync.new()
	var n := NpcSync.new()
	var bodies := {}
	for p: int in [1, 2]:
		bodies[p] = Node3D.new()
		host.add_child(bodies[p])
	var planes := PlaneFleet.new()
	planes.setup(b, SEED, 1)
	for node: Node in [b, s, n, planes]:
		host.add_child(node)
	s.setup(SEED, b)
	var sync := AirfieldSync.new()
	sync.bodies = func() -> Dictionary: return bodies
	sync.planes = planes
	var sent: Array = []
	sync.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(sync)
	return {"b": b, "s": s, "n": n, "bodies": bodies, "planes": planes, "sync": sync, "sent": sent}


func _start(w: Dictionary, saved: Variant = null) -> AirfieldSync:
	w.sync.setup(SEED, w.b, w.s, w.n, 1, saved if saved != null else {"at": [AT.x, AT.y], "turn": 0, "letter": [6, 40, 6]})
	return w.sync


func _free(w: Dictionary) -> void:
	for key: String in ["sync", "planes", "n", "s", "b"]:
		w[key].free()
	for body: Node3D in w.bodies.values():
		body.free()


func _stand(w: Dictionary, peer: int, at: Vector3) -> void:
	w.bodies[peer].global_position = at


func test_it_lies_on_level_dry_land_away_from_everything() -> void:
	var place := Airfield.choose(SEED, [], [])
	assert_false(place.is_empty())
	assert_eq(place, Airfield.choose(SEED, [], []), "always the same")
	assert_true(Vector2(place.at).length() >= Airfield.NEAREST - 1.0)
	assert_true(Airfield.is_dry(SEED, place.at, place.turn))
	# Not where somebody has built, nor too near what is to be kept clear of.
	var other := Airfield.choose(SEED, [Vector3i(place.at.x + 60, 40, place.at.y)], [])
	assert_true(other.is_empty() or other.at != place.at)
	var third := Airfield.choose(SEED, [], [Vector3(place.at.x, place.at.y, 200)])
	assert_true(third.is_empty() or Vector2(third.at).distance_to(Vector2(place.at)) >= 200.0)
	assert_true(Airfield.choose(SEED, [], [], {"now": true}).is_empty(), "it can be told to stop")


func test_everything_has_its_place_whichever_way_it_lies() -> void:
	for turn: int in [0, 1]:
		var p := Airfield.plan(SEED, AT, turn)
		assert_eq(p.pieces.size(), Airfield.PIECES.size())
		var taken := {}
		for key: String in p.pieces:
			var place: StructurePlacer.Placement = p.pieces[key]
			for x in range(place.origin.x, place.origin.x + place.structure.size.x):
				for z in range(place.origin.z, place.origin.z + place.structure.size.z):
					assert_false(taken.has(Vector2i(x, z)), "%s stands on %s" % [key, taken.get(Vector2i(x, z))])
					taken[Vector2i(x, z)] = key
		for i in Airfield.PLANES.size():
			var spot := Airfield.plane_spot(p, i)
			assert_eq(spot.pos.y, float(p.y) + 1.0)
			# A plane looks out of its hangar, over the strip.
			var nose := Vector3(-sin(spot.yaw), 0, -cos(spot.yaw))
			var to_strip: Vector3 = Airfield.spot(p, "strip", "over") - spot.pos
			assert_true(nose.dot(to_strip.normalized()) > 0.2, "%d %d" % [turn, i])
		for job in Airfield.JOBS:
			assert_eq(Airfield.door_cells(p, job).size(), 60)
		# From the tower one sees the mast; from the hut there is a wall between.
		var hut: StructurePlacer.Placement = p.pieces.hut
		for n in Airfield.DRUMS:
			var drum := Vector3i(Airfield.spot(p, "hut", str(n)).floor())
			assert_eq(hut.structure.block_at(drum - hut.origin), 0, "room for a drum")


func test_the_flags_are_never_all_alike() -> void:
	for s in 400:
		var f := Airfield.flags(s)
		assert_eq(f.size(), 4)
		assert_true(f.any(func(v: int) -> bool: return v != f[0]), str(s))
		assert_true(f.all(func(v: int) -> bool: return v >= 0 and v < Airfield.SIGNS))


func test_it_is_built_once_and_the_planes_stand_there() -> void:
	var w := _world()
	var sync := _start(w)
	assert_true(sync._edits.size() > 1000)
	for i in 400:
		sync._build_on()
	assert_eq([sync.raised.size(), sync._edits.size()], [Airfield.PIECES.size() + 1, 0])
	for x in range(AT.x - 40, AT.x + 41, 5):
		for z in range(AT.y - 18, AT.y + 19, 5):
			var top := TerrainGenerator.height_at(SEED, x, z)
			assert_false(TreeFaller.is_trunk(w.b.block_at(Vector3i(x, top + 1, z))) and not sync.field.pieces.values().any(func(p: StructurePlacer.Placement) -> bool: return p.structure.blocks.has(Vector3i(x, top + 1, z) - p.origin)), "no tree on the field")
	var cells := Airfield.door_cells(sync.field, "door")
	assert_eq(w.b.block_at(cells[0]), TerrainGenerator.BIRCH_LOG)
	assert_true(w.planes.plane(0).placed and w.planes.plane(5).placed)
	assert_false(w.planes.plane(0).locked.call())
	assert_true(w.planes.plane(1).locked.call() and w.planes.plane(5).locked.call())
	assert_true(w.n.residents.has(AirfieldSync.HATTIE))
	# Loaded again, nothing is built twice.
	var saved: Variant = JSON.parse_string(JSON.stringify(sync.to_save()))
	var again := _world()
	_start(again, saved)
	assert_eq([again.sync._edits.size(), again.sync.at, again.sync.letter], [0, AT, Vector3i(6, 40, 6)])
	_free(again)
	_free(w)


func test_the_paper_plane_leads_there() -> void:
	var w := _world()
	var sync := _start(w)
	assert_eq(sync.goal(), w.s.spots[AirfieldSync.LETTER].center)
	_stand(w, 2, Vector3(40, 40, 40))
	assert_eq(sync.handle_read(2), "far")
	_stand(w, 2, Vector3(7, 40, 6))
	assert_eq(sync.handle_read(2), "")
	assert_true(sync.read)
	assert_eq(Vector2(sync.goal().x, sync.goal().z), Vector2(AT))
	_free(w)


func test_the_great_door_wants_two_winches() -> void:
	for people: int in [1, 2]:
		var w := _world()
		var sync := _start(w)
		var left: Vector3 = sync.device("winch_left")
		var right: Vector3 = sync.device("winch_right")
		assert_true(left.distance_to(right) > 12.0)
		_stand(w, 1, left)
		assert_false(sync.handle_hold(1, "winch_right"), "out of reach")
		assert_false(sync.handle_hold(1, "drum_0") or sync.handle_hold(1, 5) or sync.handle_hold(1, "nonsense"))
		if people == 2:
			_stand(w, 2, right)
		else:
			_stand(w, 2, Vector3(0, 40, 0))
		for i in 55:
			sync.handle_hold(1, "winch_left")
			if people == 2:
				sync.handle_hold(2, "winch_right")
			sync.work(0.1)
		if people == 2:
			assert_true(sync.jobs.has("door"), "together it is quick")
		else:
			assert_false(sync.jobs.has("door"))
			assert_near(sync.wound[0], 1.0, 0.01)
			_stand(w, 1, right)  # Run across, and wind the other.
			for i in 40:
				sync.work(0.1)
			for i in 40:
				sync.handle_hold(1, "winch_right")
				sync.work(0.1)
			assert_true(sync.jobs.has("door"), "one alone can do it, by hurrying: %s" % [sync.wound])
		for i in 400:
			sync._build_on()
		for cell in Airfield.door_cells(sync.field, "door"):
			assert_eq(w.b.block_at(cell), 0, "the door is open")
		assert_false(w.planes.plane(1).locked.call())
		_free(w)


func test_with_two_there_nobody_holds_a_winch_for_the_other() -> void:
	var w := _world()
	var sync := _start(w)
	_stand(w, 1, sync.device("winch_left"))
	_stand(w, 2, sync.device("winch_right"))
	for i in 60:
		sync.handle_hold(1, "winch_left")
		sync.work(0.1)
	for i in 30:
		sync.work(0.1)
	assert_true(sync.wound[0] < 0.5, "it runs back fast: %s" % [sync.wound])
	_free(w)


func test_the_drums_have_to_show_the_flags() -> void:
	var w := _world()
	var sync := _start(w)
	var want := Airfield.flags(SEED)
	for n in Airfield.DRUMS:
		_stand(w, 1, sync.device("drum_%d" % n))
		for turn in want[n]:
			assert_true(sync.handle_use(1, "drum_%d" % n))
	assert_true(sync.jobs.has("mast"), "%s %s" % [sync.drums, want])
	assert_false(sync.handle_use(1, "drum_0"), "and there it stays")
	_free(w)


func test_a_pin_only_gives_while_its_brake_is_held() -> void:
	var w := _world()
	var sync := _start(w)
	for n in Airfield.ANCHORS:
		var pin := "pin_%d" % n
		var brake := "brake_%d" % n
		_stand(w, 1, sync.device(pin))
		assert_false(sync.handle_use(1, pin))
		_stand(w, 1, sync.device(brake))
		assert_true(sync.handle_hold(1, brake))
		sync.work(0.1)
		# Alone: it lets go slowly enough to run to the other end.
		_stand(w, 1, sync.device(pin))
		for i in 30:
			sync.work(0.1)
		for i in Airfield.BLOWS:
			assert_true(sync.handle_use(1, pin), "%d %d" % [n, i])
			sync.work(0.3)
		assert_eq(sync.freed.size(), n + 1)
	assert_true(sync.jobs.has("wires"))
	assert_eq(sync._ceiling(Vector3(AT.x, 60, AT.y)), INF)
	_free(w)


func test_planes_stay_under_the_kites() -> void:
	var w := _world()
	var sync := _start(w)
	assert_near(sync._ceiling(Vector3(AT.x, 60, AT.y)), float(sync.field.y) + Airfield.UNDER_KITES, 0.01)
	assert_eq(sync._ceiling(Vector3(AT.x + 400, 60, AT.y)), INF)
	assert_true(Airfield.UNDER_KITES < Airfield.KITES - 4.0)
	_free(w)


func test_somebody_comes_home_when_nobody_looks() -> void:
	var w := _world()
	var sync := _start(w)
	while not sync._edits.is_empty():
		sync._build_on(4000)
	sync._finish("mast")
	_stand(w, 1, Airfield.spot(sync.field, "hut", "desk"))
	sync.tick()
	assert_true(sync.homes.is_empty())
	_stand(w, 1, Vector3(0, 40, 0))
	sync.tick()
	assert_eq(sync.homes, ["mast"] as Array[String])
	assert_true(w.n.residents.has("airfield:mast"))
	var said: Array = []
	for i in 4:
		said.append(sync.line_for(1, "airfield:mast"))
	assert_eq(said[0], "Signal seen. Came at once.")
	assert_true(said[2] != said[3] and not said.has(""))
	assert_true(sync.line_for(1, AirfieldSync.HATTIE).begins_with("You're late"))
	_free(w)


func test_everybody_has_something_to_say_and_looks_right() -> void:
	var d := Airfield.data()
	for stage: String in ["start", "jobs", "some", "ready", "won"]:
		assert_true((d.hattie[stage].first as Array).size() > 0 and (d.hattie[stage].then as Array).size() >= 2, stage)
	var p := Airfield.plan(SEED, AT, 0)
	for job in Airfield.JOBS:
		var who: Dictionary = d.people[job]
		assert_true((who.first as Array).size() > 0 and (who.then as Array).size() > 1 and who.has("won"))
		var place: StructurePlacer.Placement = p.pieces[who.home[0]]
		for id: String in [who.home[1], who.home[2]]:
			assert_true(place.structure.markers.any(func(m: Dictionary) -> bool: return m.id == id), "%s %s" % [job, id])
			var local := Vector3i(Airfield.spot(p, who.home[0], id).floor()) - place.origin
			assert_eq([place.structure.block_at(local), place.structure.block_at(local + Vector3i.UP)], [0, 0], "room to stand: %s %s" % [job, id])
			assert_true(place.structure.block_at(local + Vector3i.DOWN) != 0, "and a floor: %s %s" % [job, id])


func test_guests_hear_of_it_and_nonsense_is_left_out() -> void:
	var w := _world()
	var sync := _start(w)
	sync._finish("door")
	var state: Array = w.sent.filter(func(m: Array) -> bool: return m[1] == &"field_state").back()[2]
	var g := _world()
	g.sync.setup(SEED, g.b, g.s, g.n, 0)
	g.sync.receive_state(state[0], state[1])
	assert_eq([g.sync.at, g.sync.jobs, g.sync.field.is_empty()], [AT, ["door"] as Array[String], false])
	assert_eq(g.b.edit_log.chunk_keys().size(), 0, "a guest builds nothing")
	g.sync.receive_state({"at": [INF, 2], "jobs": "all"}, "door")
	g.sync.receive_state({"at": [1.0, 2.0], "jobs": ["wires", "moon", 4], "freed": [9, -2, 1]}, "bogus")
	g.sync.receive_work([[0.5], [1, "x", 3, 4], [INF], [], ["brake_0", 7]])
	g.sync.receive_work("no")
	assert_eq([g.sync.jobs, g.sync.freed, g.sync.held], [["door"] as Array[String], [] as Array[int], {"brake_0": true}])
	_free(g)
	_free(w)
