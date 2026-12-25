extends "res://tests/base_test.gd"
## S8-9: fishing: where, what bites and when, casting and reeling in (host), and what a guest makes of it.

const SEED := 12345
const A := 2
const TOP := Vector3i(0, 30, 0)


func _world(half: int = 4) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	for x in range(-half, half + 1):
		for z in range(-half, half + 1):
			c.edit_log._store(Vector3i(x, 29, z), TerrainGenerator.WATER)
			c.edit_log._store(Vector3i(x, 30, z), TerrainGenerator.AIR)
	var w := {"c": c, "sent": [], "bodies": {}, "hour": 12.0}
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = Vector3(6, 30, 0)
	w.bodies[A] = b
	c.inventories[A] = Inventory.new(reg)
	var s := FishingSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.bodies = func() -> Dictionary: return w.bodies
	s.hour = func() -> float: return w.hour
	s.rng.seed = 5
	host.add_child(s)
	s.set_process(false)
	s.setup(c, 1)
	w["s"] = s
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.s.free()
	w.c.free()


func _sent(w: Dictionary, method: StringName) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[1] == method).map(func(m: Array) -> Array: return m[2])


func test_what_bites() -> void:
	var reg := ItemRegistry.load_file()
	for item in Fishing.things():
		assert_true(reg.has_item(item), item)
	var seen := {}
	for i in 200:
		for sea: bool in [true, false]:
			seen[Fishing.pick(sea, false, i / 200.0)] = true
	assert_false(seen.has("moonfish"), "only after dark")
	assert_true(seen.has("brook_trout") and seen.has("sea_bream") and seen.has("sea_glass"))
	var moon := range(1000).filter(func(i: int) -> bool: return Fishing.pick(true, true, i / 1000.0) == "moonfish").size()
	assert_true(moon > 100 and moon < 300, "now and then: %d" % moon)
	assert_true(Fishing.pick(true, true, 1.0) != "" and Fishing.pick(false, false, 0.0) == "brook_trout")
	assert_true(Fishing.wait(0.0, false) >= 3.0 and Fishing.wait(1.0, false) <= 15.0)
	assert_true(Fishing.wait(0.5, true) < Fishing.wait(0.5, false), "they bite better in the rain")
	var shore := Coast.first_shore(SEED, 0.0)
	var out := shore + shore.normalized() * 90.0
	assert_true(Fishing.is_sea(SEED, roundi(out.x), roundi(out.y)))
	assert_false(Fishing.is_sea(SEED, 0, 0))
	for id: String in ["fishing_rod", "brook_trout", "sea_bream", "moonfish", "moonfish_pie"]:
		assert_true(ItemIcons.image_for(id, reg) != null, id)
	assert_true(Meals.is_food("moonfish_pie") and not Meals.can_eat("moonfish"), "not raw")


func test_casting_waiting_and_a_catch() -> void:
	var w := _world()
	var s: FishingSync = w.s
	var inv: Inventory = w.c.inventories[A]
	assert_eq(s.handle_cast(A, TOP), "no_rod")
	inv.add("fishing_rod", 1)
	s._last.clear()
	assert_eq(s.handle_cast(A, TOP), "")
	assert_eq(_sent(w, &"line_out").size(), 1)
	s._last.clear()
	assert_eq(s.handle_cast(A, TOP), "malformed", "one line each")
	assert_eq(s.handle_reel(A), "early")
	assert_eq(s.lines, {})
	s._last.clear()
	s.handle_cast(A, TOP)
	for i in 200:
		if float(s.lines[A].open) > 0.0:
			break
		s.tick(0.1)
	assert_eq(_sent(w, &"line_bite").size(), 1)
	s.tick(5.0)
	assert_eq(_sent(w, &"fishing_told").back(), ["away"])
	assert_true(s.lines.has(A), "and there will be another")
	for i in 200:
		if float(s.lines[A].open) > 0.0:
			break
		s.tick(0.1)
	s._last.clear()
	var got := s.handle_reel(A)
	assert_true(got in Fishing.things(), got)
	assert_eq(inv.count(got), 1)
	assert_eq(_sent(w, &"line_in").back(), [A, got])
	_free(w)


func test_what_brings_a_line_in() -> void:
	var w := _world()
	var s: FishingSync = w.s
	var inv: Inventory = w.c.inventories[A]
	inv.add("fishing_rod", 1)
	for bad: Variant in [null, 3, "x", Vector3(0, 30, 0)]:
		s._last.clear()
		assert_eq(s.handle_cast(A, bad), "malformed")
	s._last.clear()
	assert_eq(s.handle_cast(A, Vector3i(0, 30, 60)), "far")
	s.handle_cast(A, TOP)
	s._last.clear()
	s.handle_cast(A, TOP)
	(w.bodies[A] as Node3D).global_position.x = 40.0
	s.tick(0.1)
	assert_eq(s.lines, {}, "walked off")
	(w.bodies[A] as Node3D).global_position.x = 6.0
	s._last.clear()
	s.handle_cast(A, TOP)
	inv.remove("fishing_rod", 1)
	s.tick(0.1)
	assert_eq(s.lines, {}, "gave the rod away")
	inv.add("fishing_rod", 1)
	s._last.clear()
	s.handle_cast(A, TOP)
	w.c.edit_log._store(Vector3i(0, 29, 0), TerrainGenerator.DIRT)
	s.tick(0.1)
	assert_eq(s.lines, {}, "no water left")
	# A full pack: nothing is lost but the fish.
	w.c.edit_log._store(Vector3i(0, 29, 0), TerrainGenerator.WATER)
	for i in inv.slot_count():
		inv.add("rowboat", 1)
	s._last.clear()
	s.handle_cast(A, TOP)
	s.lines[A].open = 1.0
	s._last.clear()
	assert_eq(s.handle_reel(A), "no_space")
	_free(w)
	var small := _world(1)
	small.c.inventories[A].add("fishing_rod", 1)
	assert_eq(small.s.handle_cast(A, TOP), "small")
	_free(small)


func test_a_guest_sees_it() -> void:
	var w := _world()
	var g := FishingSync.new()
	var said: Array = []
	g.told.connect(func(t: String) -> void: said.append(t))
	g.transport = func(_p: int, m: StringName, a: Array) -> void: said.append([m, a])
	host.add_child(g)
	g.set_process(false)
	g.setup(w.c, 0)
	g.local_peer = 7
	var view := FishingView.new()
	view.bodies = func() -> Dictionary: return w.bodies
	host.add_child(view)
	view.set_process(false)
	view.setup(g)
	g.use(null)
	assert_eq(said.pop_back(), Strings.t("fishing.hint"))
	g.use(TOP)
	assert_eq(said.pop_back(), [&"req_cast", [TOP]])
	g.receive_out(7, Vector3(0.5, 29.9, 0.5))
	assert_eq(said.pop_back(), Strings.t("fishing.cast"), "told once what to wait for")
	g.receive_out(A, Vector3(1.5, 29.9, 0.5))
	assert_true(g.is_out() and view._floats.size() == 2)
	for i in 20:
		view._process(0.05)
	assert_near((view._floats[A].node as Node3D).global_position.x, 1.5, 0.01)
	g.receive_bite(A)
	view._process(0.05)
	g.use(TOP)
	assert_eq(said.pop_back(), [&"req_reel", []])
	g.receive_in(7, "sea_bream")
	assert_eq(said.pop_back(), Strings.t("fishing.caught", {"item": "Sea Bream"}))
	assert_eq([view._floats.size(), view._flying.size()], [1, 1])
	for i in 20:
		view._process(0.05)
	assert_eq(view._flying.size(), 0)
	for bad: Array in [[null, null], [A, "nonsense"], ["x", ""]]:
		g.receive_in(bad[0], bad[1])
		g.receive_out(bad[0], bad[1])
		g.receive_bite(bad[1])
	assert_true(g.lines.has(A))
	for what: String in FishingSync.TOLD:
		assert_true(Strings.t(FishingSync.TOLD[what]) != FishingSync.TOLD[what])
	view.free()
	g.free()
	_free(w)
