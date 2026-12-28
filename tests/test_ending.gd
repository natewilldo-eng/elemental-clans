extends "res://tests/base_test.gd"
## S17-1: the end of The Last Small Light: the iron door under the city, the way through it, and the morning after, on host and guest.

const SEED := 12345


func _city() -> String:
	if not host.has_meta(&"test_story_city"):
		host.set_meta(&"test_story_city", SilentValley.choose(SEED, [], {}))
	return str(host.get_meta(&"test_story_city"))


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	return b


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[7] = Inventory.new(reg)
	return c


## One peer's side of it. `saved`: {story, ending}.
func _peer(c: BuildingController, me: int, time: Array, bodies: Dictionary, saved: Dictionary) -> Dictionary:
	var mode := 1 if me == 1 else 0
	var sent: Array = []
	var told: Array = []
	var send := func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var s := StructureSync.new()
	s.light_data = BlockLightData.load_file(c.registry)
	host.add_child(s)
	s.setup(SEED, c, mode)
	var n := NpcSync.new()
	n.player_for = func(id: int) -> Node3D: return bodies.get(id)
	n.transport = send
	host.add_child(n)
	n._hour_override = 12.0
	n.setup(SEED, null, DialogueService.new(null) if mode == 1 else null, mode)
	var t := StorySync.new()
	t.transport = send
	t.now = func() -> float: return time[0]
	t.bodies = func() -> Dictionary: return bodies
	t.me = func() -> Vector3: return (bodies[me] as Node3D).global_position
	host.add_child(t)
	t.setup(SEED, c, s, n, mode, saved.get("story"))
	var h := HeartSync.new()
	h.is_host = mode == 1
	h.local_peer = me
	h.world_seed = SEED
	h.bodies = t.bodies
	h.block_at = c.block_at
	h.transport = send
	host.add_child(h)
	h.set_physics_process(false)
	var e := EndingSync.new()
	e.is_host = mode == 1
	e.local_peer = me
	e.world_seed = SEED
	e.story = t
	e.heart = h
	e.building = c
	e.structures = s
	e.npcs = n
	e.bodies = t.bodies
	e.now = t.now
	e.transport = send
	e.name_for = func(peer: int) -> String: return "Player %d" % peer
	host.add_child(e)
	e.set_physics_process(false)
	e.told.connect(func(text: String) -> void: told.append(text))
	e.setup(saved.get("ending"))
	return {"s": s, "n": n, "t": t, "h": h, "e": e, "sent": sent, "told": told}


func _free(p: Dictionary) -> void:
	for k: String in ["e", "h", "t", "n", "s"]:
		(p[k] as Node).free()


func _story(lit: Array) -> Dictionary:
	var sites := {}
	for id in SilentValley.SITES:
		sites[id] = true
	return {"city": _city(), "letter": [22, 32, 16], "read": true, "lit": lit, "sites": sites, "homes": [SilentValley.SITES[0], SilentValley.SITES[1]]}


func _six() -> Array:
	return [SilentValley.DOORSTEP] + Array(SilentValley.SITES)


func test_the_door_is_under_every_city() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var natural := func(c: Vector3i) -> int: return TerrainGenerator.block_at(SEED, c.x, c.y, c.z)
	var nothing := func(_c: Vector3i) -> int: return WorldEditLog.NO_EDIT
	var ids: Array = Ruins.hearts_near(SEED, Vector2.ZERO, 700.0).map(func(h: Dictionary) -> String: return h.id)
	var seen := 0
	for id: String in [_city()] + ids:
		for side in IronDoor.SIDES:
			var p := IronDoor.plan(SEED, id, side)
			if p.is_empty():
				continue
			seen += 1
			assert_true(IronDoor.has_room(p, nothing, natural), "%s %d: rock all the way" % [id, side])
			var now := func(c: Vector3i) -> int: return int(p.cells.get(c, natural.call(c)))
			for z in range(int((p.mouth as Vector3).z), int((p.door as Vector3).z)):  # one can walk from the room to the door
				var at := Vector3i(floori(p.door.x), int(p.door.y), z)
				assert_true(BlockLibrary.walk_through(now.call(at)) and BlockLibrary.walk_through(now.call(at + Vector3i.UP)) and BuildingController.is_solid(now.call(at + Vector3i.DOWN)), "%s %d at %s" % [id, side, at])
			assert_true(BuildingController.is_solid(now.call(Vector3i((p.door as Vector3).floor()))), "rock behind the door")
	assert_true(seen >= 4, str(seen))
	assert_eq([IronDoor.plan(SEED, "nonsense", 1), IronDoor.plan(SEED, _city(), 0), IronDoor.plan(SEED, _city(), 5)], [{}, {}, {}])
	var p := IronDoor.plan(SEED, _city(), 1)
	var cell: Vector3i = p.cells.keys()[0]
	assert_false(IronDoor.has_room(p, func(c: Vector3i) -> int: return TerrainGenerator.CITY_STONE if c == cell else WorldEditLog.NO_EDIT, natural), "not through what somebody has put there")
	assert_true(IronDoor.has_room(p, func(c: Vector3i) -> int: return TerrainGenerator.AIR if c == cell else WorldEditLog.NO_EDIT, natural), "what was only dug is in nobody's way")
	var book := IronDoor.book_spot(p, natural)
	assert_true(book != Vector3i.MIN)
	assert_eq(IronDoor.ring(book, 6, natural).size(), 6, "room for everybody round the book")
	assert_eq(IronDoor.book_spot(p, func(_c: Vector3i) -> int: return TerrainGenerator.STONE), Vector3i.MIN)


func test_from_the_door_to_the_morning() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var time := [120.5]
	var bodies := {1: _body(Vector3(0, 40, 0)), 7: _body(Vector3(3, 40, 0))}
	var c := _controller()
	var a := _peer(c, 1, time, bodies, {"story": _story(_six().slice(0, 4))})
	var e: EndingSync = a.e
	var t: StorySync = a.t
	var h: HeartSync = a.h
	assert_eq(t.needed(), EndingSync.NEEDED)
	assert_false(t.enough())
	e.tick(0.5)
	assert_eq([e.side != 0, e.plan.is_empty(), e.open], [true, false, false], "the passage is there; the door is shut")
	assert_eq(c.block_at(Vector3i((e.plan.before as Vector3).floor())), TerrainGenerator.AIR)
	assert_true(e.goal() == null and t.goal() != null, "the lamps come first")
	(bodies[1] as Node3D).global_position = e.plan.before
	(bodies[7] as Node3D).global_position = e.plan.before
	e.tick(0.5)
	assert_eq([e.open, e.handle(1), e.handle(9)], [false, "ending.sealed", "heart.no"])
	assert_eq(e.goals_at(e.plan.before).lines.size(), 1)
	# Enough of them burn.
	t.lit.append(SilentValley.SITES[4])
	assert_true(t.enough())
	assert_eq(t.line_for(1), str(SilentValley.data().orsa.ready.first[0]))
	(bodies[1] as Node3D).global_position = Vector3(0, 40, 0)
	(bodies[7] as Node3D).global_position = Vector3(0, 40, 0)
	e.tick(0.5)
	assert_false(e.open, "nobody is there to see it")
	assert_eq([t.goal(), t.goal_words()], [e.plan.stair, "ending.compass"])
	(bodies[1] as Node3D).global_position = e.plan.mouth
	assert_eq(t.goal(), (e.plan.door as Vector3) + Vector3(0, 1.5, 0))
	e.tick(0.5)
	assert_eq([e.open, a.told[-1]], [true, Strings.t("ending.told.open")])
	assert_eq(e.handle(1), "heart.no", "too far from it")
	# The guest goes first, and the host after.
	(bodies[7] as Node3D).global_position = e.plan.before
	(bodies[1] as Node3D).global_position = e.plan.before
	var eye: Vector3 = (e.plan.before as Vector3) + Vector3(0, 1.6, 0)
	assert_eq(e.spot_in_view(eye, Vector3(0, 0, 1)).get("text"), "ending.use.go")
	assert_eq(e.spot_in_view(eye, Vector3(0, 0, -1)), {})
	assert_eq(e.handle(7), "")
	assert_true(h.is_inside(7))
	var went: Array = []
	h.go.connect(func(at: Vector3, _yaw: float) -> void: went.append(at))
	e.request()
	assert_true(h.here() and went.size() == 1)
	# He is beaten.
	var mornings := [0]
	e.to_morning = func() -> void:
		mornings[0] += 1
		time[0] = 121.27
	var gifts: Array = []
	e.prize.connect(func(first: bool, full: bool) -> void: gifts.append([first, full]))
	h.fight._go("dawn")
	h.fight.pos = Snuffer.GONE
	h.fight.since = Snuffer.DAWN
	for i in 4:
		h.step(0.1)
	assert_eq([h.fight.phase, e.won, e.home, t.over, mornings[0], e.gathered], ["rest", true, false, true, 1, true])
	assert_eq(e.names, ["Player 7", "Player 1"] as Array[String])
	assert_eq([gifts, c.inventories[1].count("sunrise_lantern"), c.inventories[7].count("sunrise_lantern")], [[[false, false]], 1, 1])
	assert_eq([t.stage(), t.goal(), e.goal()], ["won", null, null])
	h.ask(false)
	assert_true((went[-1] as Vector3).distance_to(Vector3(e.book)) < 5.0, "up into the square, not back to the door")
	assert_true(a.sent.any(func(m: Array) -> bool: return m[0] == 7 and m[1] == &"heart_back"))
	# Those who have come home stand on the square, and Orsa has a word for everybody.
	e._gather()
	for key: String in [StorySync.ORSA, SilentValley.SITES[0] + ":home", SilentValley.SITES[1] + ":home"]:
		assert_true((a.n.where(key).pos as Vector3).distance_to(Vector3(e.book)) < 9.0, key)
	(bodies[1] as Node3D).global_position = Vector3(e.book)
	(bodies[7] as Node3D).global_position = Vector3(e.book)
	e.tick(0.5)
	e.tick(0.5)
	assert_eq(a.sent.filter(func(m: Array) -> bool: return m[1] == &"npc_line" and m[0] == 7).size(), 1, "once")
	assert_true(a.s.note_text(a.s.spots[EndingSync.BOOK]).contains("Player 7"))
	# The guest's own side.
	var states: Array = a.sent.filter(func(m: Array) -> bool: return m[1] == &"ending_state" and m[2][1] == "won")
	assert_eq(states.size(), 1)
	var g := _peer(c, 7, time, bodies, {})
	g.t.receive_state(t.state(), "")
	g.e.receive_state(bytes_to_var(var_to_bytes(states[0][2][0])), "won")
	assert_eq([g.e.won, g.t.over, g.e.book, g.e.plan.door, g.e.names], [true, true, e.book, e.plan.door, e.names])
	g.e.receive_state({"side": 9, "book": ["x"], "names": [3, "a\nb"]}, "nonsense")
	g.e.receive_state("no", "")
	assert_true(g.e.won)
	g.e._gather()
	assert_true((g.n.where(StorySync.ORSA).pos as Vector3).distance_to(Vector3(e.book)) < 9.0)
	# When nobody is about any more they go back to their day.
	(bodies[1] as Node3D).global_position = Vector3(0, 40, 0)
	(bodies[7] as Node3D).global_position = Vector3(0, 40, 0)
	e.tick(EndingSync.STAY + 1.0)
	assert_eq([e.gathered, a.n.is_called(StorySync.ORSA)], [false, false])
	g.e.receive_state(e.state(), "home")
	assert_false(g.n.is_called(StorySync.ORSA))
	# He is back some days later, and driven out again: nothing else changes.
	(bodies[1] as Node3D).global_position = e.plan.before
	h.handle(7, false)
	assert_eq([h.hall, e.handle(1)], [null, "ending.empty"])
	time[0] += EndingSync.BACK
	e.tick(0.5)
	assert_eq([e.home, e.handle(1)], [true, ""])
	h.fight._go("rest")
	h.beaten.emit([1])
	assert_eq([e.names.size(), mornings[0], e.gathered, a.told[-1]], [2, 1, false, Strings.t("ending.told.again")])
	# It is remembered, and no lamp goes out unseen any more.
	var kept: Dictionary = JSON.parse_string(JSON.stringify(e.to_save()))
	var b := _peer(c, 1, time, bodies, {"story": t.to_save(), "ending": kept})
	assert_eq([b.e.won, b.e.open, b.e.book, b.e.names, b.t.over, b.e.plan.door], [true, true, e.book, e.names, true, e.plan.door])
	assert_near(b.e.last, e.last, 0.001)
	b.t.relapse_days = func() -> float: return 7.0
	for id: String in b.t.lit:
		b.t.seen[id] = 10.0
	time[0] = 300.95
	b.t._look_in()
	assert_true(b.t.snuffed.is_empty())
	_free(b)
	_free(g)
	_free(a)
	c.free()
	for body: Node3D in bodies.values():
		body.free()


func test_beaten_only_counts_through_the_door() -> void:
	var bodies := {1: _body(Vector3(3, 40, 3))}
	var h := HeartSync.new()
	h.world_seed = SEED
	h.bodies = func() -> Dictionary: return bodies
	h.block_at = func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 30 else TerrainGenerator.AIR
	host.add_child(h)
	h.set_physics_process(false)
	var beaten: Array = []
	h.beaten.connect(func(peers: Array) -> void: beaten.append(peers))
	for by_door in [false, true]:
		assert_eq(h.handle(1, true, by_door), "")
		h.fight._go("dawn")
		h.fight.pos = Snuffer.GONE
		h.fight.since = Snuffer.DAWN
		h.step(0.1)
		assert_eq(h.fight.phase, "rest")
		h.handle(1, false)
	assert_eq(beaten, [[1]])
	h.free()
	(bodies[1] as Node3D).free()


func test_the_words_and_the_belt() -> void:
	for k in ["told.open", "told.won", "told.again", "sealed", "empty", "use.go", "use.empty", "use.sealed", "goal.title", "goal.lamps", "goal.down", "compass", "compass_far", "prize", "prize_again", "prize_belt", "book.title", "book.text"]:
		assert_true(Strings.has("ending.%s" % k), k)
	for id in SilentValley.SITES:
		assert_true((SilentValley.data().site_won[id].first as Array).size() > 0 and (SilentValley.data().site_won[id].then as Array).size() > 0, id)
	assert_eq([Accessories.all()[EndingSync.KEEPSAKE].slot, Accessories.prizes().has(EndingSync.KEEPSAKE)], ["belt", false])
	assert_true(Strings.has("wear.%s" % EndingSync.KEEPSAKE))
	assert_eq(WorldSave.migrate({"format_version": 48, "seed": "1"}).envelope.get("ending"), {})
