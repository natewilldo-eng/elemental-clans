extends "res://tests/base_test.gd"
## S7-0: the Christmas sleigh: where it comes down, mending it, leading its reindeer home, the presents, and that it is all
## gone when the season is.

const SEED := 12345
const A := 2
const B := 3


func _world(saved: Variant = null) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var w := {"c": c, "bodies": {}, "sent": [], "year": 2026}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(0, 40, 0)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var s := SleighSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.bodies = func() -> Dictionary: return w.bodies
	s.id_for = func(id: int) -> String: return "id%d" % id
	s.name_for = func(id: int) -> String: return {A: "Ellie", B: "Sam"}.get(id, "")
	s.season = func() -> int: return w.year
	s.accessories = AccessoryStore.new()
	host.add_child(s)
	s.set_process(false)
	s.setup(c, 1, saved)
	s.tick(1.0)
	w["s"] = s
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.s.free()
	w.c.free()


func _told(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"sleigh_told").map(func(m: Array) -> String: return m[2][0])


## `peer` walks from where they are to `to` in small steps along the ground, the reindeer after them.
func _walk(w: Dictionary, peer: int, to: Vector3) -> void:
	var b: Node3D = w.bodies[peer]
	var from := b.global_position
	var n := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.4)
	for i in n:
		var p := from.lerp(to, float(i + 1) / n)
		p.y = TerrainGenerator.height_at(SEED, floori(p.x), floori(p.z)) + 1
		b.global_position = p
		w.s.lead(0.1)


func test_it_comes_down_near_them_on_open_ground() -> void:
	for year in [2026, 2027, 2028]:
		for world_seed: int in [SEED, 7, 991]:
			var at := func(c: Vector3i) -> int: return TerrainGenerator.block_at(world_seed, c.x, c.y, c.z)
			var p := Sleigh.place(world_seed, year, Vector2(10, -20), at)
			assert_false(p.is_empty(), "seed %d has room" % world_seed)
			if p.is_empty():
				continue
			assert_eq(p, Sleigh.place(world_seed, year, Vector2(10, -20), at))
			var far := Vector2(p.pos.x - 10, p.pos.z + 20).length()
			assert_true(far > Sleigh.NEAREST - 2 and far < Sleigh.FURTHEST, str(far))
			for i in 3:
				var d := Sleigh.strayed(world_seed, year, i, p.pos, at)
				assert_true(BuildingController.is_solid(at.call(Vector3i(d.floor()) + Vector3i.DOWN)), "on the ground")
				assert_false(BuildingController.is_solid(at.call(Vector3i(d.floor()))))
				assert_true(d.distance_to(p.pos) > SleighSync.HOME_WITHIN, "they have strayed")
	var w := _world()
	assert_true(w.s.here and not w.s.found)
	assert_eq(_told(w, A), ["fell"], "they hear it")
	# Where somebody has built, it does not come down.
	var cell := Vector3i(w.s.pos.floor())
	w.c.world_edit(cell + Vector3i(1, 0, 1), BlockLibrary.PLANKS)
	assert_true(Sleigh.place(SEED, 2026, Vector2.ZERO, w.c.block_at).pos != w.s.pos)
	_free(w)


func test_mending_it_and_a_present_for_each() -> void:
	var w := _world()
	var s: SleighSync = w.s
	var inv: Inventory = w.c.inventories[A]
	assert_eq(s.handle_use(A), "too_far")
	w.bodies[A].global_position = s.pos + Vector3(2, 0, 0)
	s.tick(1.0)
	assert_true(s.found and _told(w, B).has("found"), "everyone hears of it")
	assert_eq(s.handle_use(A), "nothing")
	inv.add("planks", 20)
	assert_eq(s.handle_use(A), "parts")
	assert_eq(inv.count("planks"), 8, "no more than it takes")
	for item: String in s.rules.missing(s.parts):
		inv.add(item, 10)
	assert_eq(s.handle_use(A), "mended")
	assert_eq(s.handle_use(A), "tracks", "the way to the reindeer")
	for i in 3:
		w.bodies[A].global_position = s.deer[i].pos + Vector3(1, 0, 0)
		assert_eq(s.handle_deer(A, i), "")
		s.deer[i].leader = A
		s._bring_home(i)
	assert_true(s.is_ready() and _told(w, B).has("ready"))
	w.bodies[A].global_position = s.pos + Vector3(2, 0, 0)
	assert_eq(s.handle_use(A), "gift")
	assert_eq(inv.count("winter_stew"), 2)
	assert_eq(s.accessories.owned("id%d" % A), ["antlers"] as Array[String])
	assert_eq(s.handle_use(A), "had", "one each")
	w.bodies[B].global_position = s.pos + Vector3(2, 0, 0)
	for i in w.c.inventories[B].slot_count():
		w.c.inventories[B].add("dirt", 64)
	assert_eq(s.handle_use(B), "no_space")
	w.c.inventories[B].remove("dirt", 128)
	assert_eq(s.handle_use(B), "gift", "it was kept for them")
	for t: Array in w.sent:
		if t[1] == &"sleigh_told":
			var g := SleighSync.new()
			g.building = w.c
			var said: Array = []
			g.told.connect(func(text: String) -> void: said.append(text))
			g.show_told(t[2][0], t[2][1])
			assert_true(said.size() == 1 and not str(said[0]).contains("{"), str(said))
			g.free()
	_free(w)


func test_a_reindeer_follows_whoever_leads_it_home() -> void:
	var w := _world()
	var s: SleighSync = w.s
	assert_eq([s.handle_deer(A, 0), s.handle_deer(A, 9), s.handle_deer(A, "0"), s.handle_deer(9, 0)], ["too_far", "malformed", "malformed", "too_far"])
	w.bodies[A].global_position = s.deer[0].pos + Vector3(1, 0, 0)
	w.bodies[B].global_position = s.deer[0].pos + Vector3(-1, 0, 0)
	assert_eq(s.handle_deer(A, 0), "")
	assert_eq(s.handle_deer(B, 0), "taken")
	var start: Vector3 = s.deer[0].pos
	_walk(w, A, start.lerp(s.pos, 0.4))
	var d := s.deer[0]
	assert_true(d.pos.distance_to(w.bodies[A].global_position) < 7.0, "close behind: %s" % d.pos.distance_to(w.bodies[A].global_position))
	assert_true(w.sent.any(func(m: Array) -> bool: return m[1] == &"deer_at" and m[0] == B), "everyone sees it walk")
	# Left standing, it waits; anybody leads it on.
	assert_eq(s.handle_deer(A, 0), "")
	assert_eq(d.state, SleighSync.LOST)
	var here: Vector3 = d.pos
	_walk(w, A, w.bodies[A].global_position + Vector3(6, 0, 0))
	assert_eq(s.deer[0].pos, here)
	w.bodies[B].global_position = here + Vector3(1, 0, 0)
	assert_eq(s.handle_deer(B, 0), "")
	# Its leader leaves the game: it waits there.
	var gone: Node3D = w.bodies[B]
	w.bodies.erase(B)
	s.lead(0.1)
	assert_eq([s.deer[0].state, s.deer[0].pos], [SleighSync.LOST, here])
	w.bodies[B] = gone
	assert_eq(s.handle_deer(B, 0), "")
	_walk(w, B, s.pos + Vector3(1, 0, 0))
	for i in 60:
		s.lead(0.1)
	assert_eq(s.deer[0].state, SleighSync.HOME)
	assert_eq(s.deer[0].pos, s.harness(0))
	assert_eq(s.handle_deer(B, 0), "too_far" if gone.global_position.distance_to(s.harness(0)) > SleighSync.REACH else "taken")
	_free(w)


func test_the_trail_is_followed_step_by_step() -> void:
	var trail := [Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3(2, 1, 1), Vector3(2, 1, 2)]
	var r := Sleigh.follow(Vector3.ZERO, trail, 10.0, 0.5)
	assert_eq([r.pos, r.speed], [Vector3.ZERO, 0.0], "near enough")
	var pos := Vector3.ZERO
	for i in 200:
		pos = Sleigh.follow(pos, trail, 1.0, 0.05).pos
	assert_true(absf(pos.x - 2.0) < 0.05 and pos.z > 0.85 and pos.z < 1.2, "a block behind its end: %s" % pos)
	var far := [Vector3(3, 0, 0), Vector3(200, 5, 0)]
	assert_eq(Sleigh.follow(Vector3.ZERO, far, 2.0, 0.1).pos, Vector3(200, 5, 0), "left far behind, it takes a short cut")
	# Only ground is noted, so nothing hangs in the air behind someone who glides.
	var steps: Array = []
	var ground := func(c: Vector3i) -> int: return TerrainGenerator.GRASS if c.y < 10 else TerrainGenerator.AIR
	Sleigh.note_step(steps, Vector3(0, 10, 0), ground)
	Sleigh.note_step(steps, Vector3(5, 30, 0), ground)
	Sleigh.note_step(steps, Vector3(0.1, 10, 0), ground)
	Sleigh.note_step(steps, Vector3(2, 11.2, 0), ground)
	assert_eq(steps, [Vector3(0, 10, 0), Vector3(2, 10.5, 0)])


func test_kept_when_saved_and_gone_after_the_season() -> void:
	var w := _world()
	var s: SleighSync = w.s
	s.found = true
	s.parts = {"planks": 5}
	s.deer[1].state = SleighSync.HOME
	s.deer[2].state = SleighSync.LED
	s.given = ["id2"]
	var kept: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _world(kept)
	var t: SleighSync = again.s
	assert_eq([t.pos, t.yaw, t.parts, t.found, t.given, t.year], [s.pos, s.yaw, {"planks": 5}, true, ["id2"] as Array[String], 2026])
	assert_eq(t.deer.map(func(d: Dictionary) -> int: return d.state), [SleighSync.LOST, SleighSync.HOME, SleighSync.LOST], "a led one waits where it was")
	# What a guest is told is the same.
	var g := SleighSync.new()
	g.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(g)
	g.set_process(false)
	g.setup(again.c, 0)
	g.receive_state(t.state())
	assert_eq(g.state(), t.state())
	for odd: Variant in [null, 5, {"pos": 3}, {"pos": Vector3.ZERO, "deer": [1, 2, 3]}, {}]:
		g.receive_state(odd)
		assert_false(g.here)
	g.free()
	for odd: Variant in [[], {"pos": [1, 2]}, {"pos": [1, 2, 3], "deer": [[0, [1, 2, "x"], 0], 4, 5]}]:
		t.load_saved(odd)
		assert_false(t.here)
	_free(again)
	# On 6 January there is nothing left of it; next December another one comes down.
	w.year = 0
	s.tick(1.0)
	assert_false(s.here)
	assert_eq([s.to_save(), s.state(), s.spot_in_view(Vector3.ZERO, Vector3.FORWARD)], [{}, {}, {}])
	w.year = 2027
	s.tick(1.0)
	assert_true(s.here and s.given.is_empty() and s.parts.is_empty())
	_free(w)


func test_the_keepsake_is_no_task_prize() -> void:
	assert_true(Accessories.all().has("antlers") and not Accessories.prizes().has("antlers"))
	assert_false(AccessoryStore.new().missing("x").has("antlers"))
	assert_eq(Sleigh.species().problems, [] as Array[String])
	assert_false(PetSpecies.load_all().has("reindeer"), "nobody tames or loses one")
	var reg := ItemRegistry.load_file()
	for item: String in (Sleigh.data().parts as Dictionary).keys() + (Sleigh.data().gift as Dictionary).keys():
		assert_true(reg.has_item(item), item)


func test_what_is_seen() -> void:
	var w := _world()
	var s: SleighSync = w.s
	var v := SleighView.new()
	host.add_child(v)
	v.setup(s, Callable())
	assert_eq(v._deer.size(), 3)
	var eye := s.pos + Vector3(0, 1.2, 3.5).rotated(Vector3.UP, s.yaw)
	assert_eq(s.spot_in_view(eye, eye.direction_to(s.pos + Vector3(0, 0.6, 0))).get("type"), "sleigh")
	eye = s.deer[1].pos + Vector3(2, 1.5, 0)
	assert_eq(s.spot_in_view(eye, eye.direction_to(s.deer[1].pos + Vector3(0, 0.9, 0))).get("index"), 1)
	var broken := SleighView.boxes(s.rules, {}, false).size()
	s.parts = s.rules.parts.duplicate()
	s.changed.emit()
	assert_true(SleighView.boxes(s.rules, s.parts, true).size() > broken)
	for spot: Dictionary in [{"type": "deer", "name": "Oats"}, {"type": "sleigh", "missing_text": "4 Log"}, {"type": "sleigh", "mended": true}, {"type": "sleigh", "mended": true, "ready": true}]:
		assert_true(InteractPrompt.prompt_text(spot, false).begins_with("E: "))
	s._clear()
	s.changed.emit()
	assert_eq(v._deer.size(), 0)
	v.free()
	assert_eq([Sleigh.flight(20.9), Sleigh.flight(21.0), Sleigh.flight(21.8)], [-1.0, 0.0, -1.0])
	assert_true(Sleigh.in_the_sky(Vector3.ZERO, 3, 0.5).pos.y > 25.0)
	assert_eq(Sleigh.way(Vector3.ZERO, Vector3(5, 0, -5)), Strings.t("trail.way.1"))
	_free(w)
