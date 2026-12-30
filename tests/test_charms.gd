extends "res://tests/base_test.gd"
## S5-33: the memory stones' keepsakes do something while they are carried.

const Taming := preload("res://tests/test_taming.gd")
const SEED := 12345


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func _sync(c: BuildingController, mist: DarkMist, bodies: Dictionary, mode: int) -> CharmSync:
	var s := CharmSync.new()
	s.set_process(false)
	s.bodies = func() -> Dictionary: return bodies
	s.night = func() -> float: return 1.0
	host.add_child(s)
	s.setup(c if mode == 1 else null, mist, mode)
	return s


func test_a_lamp_charm_keeps_the_mist_off_its_carrier_and_their_friends() -> void:
	var c := _controller()
	var reg := c.registry
	c.inventories[2] = Inventory.new(reg)
	var mist := DarkMist.new(SEED)
	var bank := Vector3.INF
	for a in 144:
		var at := Vector2.from_angle(a * TAU / 144.0) * 300.0
		if bank == Vector3.INF and mist.bank_at(at.x, at.y) > 0.95 and mist.bank_at(at.x + 9.0, at.y) > 0.5:
			bank = Vector3(at.x, 40, at.y)
	assert_true(bank.is_finite())
	var guest := Node3D.new()
	host.add_child(guest)
	guest.global_position = bank
	var bodies := {2: guest}
	var h := _sync(c, mist, bodies, 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest", "id": "guest-player-0002"}
	var sent: Array = []
	h.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args.duplicate(true)])
	h.check()
	h.place()
	assert_eq(sent, [], "nobody carries one")
	assert_true(mist.density(bank, 23.0) > 0.9)
	c.inventories[2].add("lamp_charm", 2)
	h.check()
	h.check()
	assert_eq(sent, [[2, &"lamps_now", [[2]]]], "told once")
	h.place()
	assert_eq(mist.density(bank, 23.0), 0.0)
	assert_eq(mist.density(bank + Vector3(2.0, 0, 0), 23.0), 0.0, "and off whoever walks beside them")
	assert_true(mist.density(bank + Vector3(9.0, 0, 0), 23.0) > 0.4, "but not far around")
	assert_eq(h._glows.size(), 1)
	# The mist costs them nothing now; and the guest's own PC finds the same.
	var theirs := DarkMist.new(SEED)
	var g := _sync(c, theirs, bodies, 0)
	g.lamps_now([2])
	g.place()
	assert_eq(theirs.density(bank, 23.0), 0.0)
	# It moves with them, and stops when they put it away.
	guest.global_position += Vector3(30, 0, 0)
	h.place()
	assert_true(mist.density(bank, 23.0) > 0.9)
	c.inventories[2].remove("lamp_charm", 2)
	h.check()
	h.place()
	assert_eq([h.lamps.size(), mist.lamps.size(), h._glows.size()], [0, 0, 0])
	assert_eq(sent.back(), [2, &"lamps_now", [[]]])
	# S22-5: a creature that shines does the same for the one it follows.
	h.companion = func(peer: int) -> bool: return peer == 2
	h.check()
	assert_eq(h.lamps, [2] as Array[int])
	h.companion = func(_peer: int) -> bool: return false
	h.check()
	assert_eq(h.lamps.size(), 0)
	# Nonsense from the network is skipped; someone who left is forgotten.
	g.lamps_now("x")
	g.lamps_now([2, "y", {}])
	assert_eq(g.lamps, [2] as Array[int])
	bodies.clear()
	g.place()
	assert_eq([theirs.lamps.size(), g._glows.size()], [0, 0])
	mm.players.erase(2)
	for n: Node in [h, g, guest, c]:
		n.free()


func test_a_sprout_charm_halves_the_wait_for_a_tree() -> void:
	var c := _controller()
	var h := _sync(c, null, {}, 1)
	var grower := SaplingGrower.new()
	grower.quick = func(peer: int) -> bool: return h.carries(peer, CharmSync.SPROUT)
	grower.setup(c)
	host.add_child(grower)
	grower.set_process(false)
	var at := Vector3i(0, 200, 0)
	var plant := func() -> float:
		c.edit_applied.emit({"seq": 1, "x": at.x, "y": at.y, "z": at.z, "id": BlockLibrary.SAPLING, "by": 1})
		return float(grower.waiting[at])
	var usual: float = plant.call()
	assert_true(usual >= SaplingGrower.GROW_SECONDS)
	c.inventories[1].add("sprout_charm", 3)
	assert_near(plant.call(), usual * 0.5, 0.001, "three are no faster than one")
	c.edit_applied.emit({"seq": 2, "x": at.x, "y": at.y, "z": at.z, "id": BlockLibrary.SAPLING, "by": 0})
	assert_near(float(grower.waiting[at]), usual, 0.001, "only what its carrier plants")
	for n: Node in [grower, h, c]:
		n.free()


func test_a_star_charm_wins_trust_sooner() -> void:
	var t := Taming.new()
	t.host = host
	var w := t._world()
	var three := t._wild(w, t._species("return", 3.0))
	assert_eq(w.s.taming_needs(three, t.A), 3.0)
	(w.s.building.inventories[t.A] as Inventory).add("star_charm", 1)
	assert_eq(w.s.taming_needs(three, t.A), 2.0)
	assert_eq(w.s.taming_needs(three, t.B), 3.0, "only for the one who carries it")
	assert_eq(w.s.handle_interact(t.A, "", three.id), "visit")
	w.day[0] = 1
	assert_eq(w.s.handle_interact(t.A, "", three.id), "claimed")
	t._free(w)


func test_every_charm_says_what_it_does() -> void:
	var reg := ItemRegistry.load_file()
	for item: String in MemoryChallenge.LEVEL_CHARMS.values() + ["updraft_charm"]:
		assert_true(reg.has_item(item) and Strings.has("item.tip." + item), item)
