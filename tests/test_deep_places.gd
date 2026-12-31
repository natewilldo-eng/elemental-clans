extends "res://tests/base_test.gd"
## S24-2: the four places round Bellhaven, their hammers, and what lives in the sea there.

const SEED := 12345


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	return b


func _sync(at: Vector3) -> TideSync:
	var building := BuildingController.new()
	host.add_child(building)
	var items := ItemRegistry.load_file()
	building.setup(SEED, items, Inventory.new(items))
	var s := TideSync.new()
	host.add_child(s)
	var b := _body(at)
	s.bodies = func() -> Dictionary: return {1: b}
	s.setup(building, SEED, 1)
	s.set_process(false)
	s.set_physics_process(false)
	return s


func _block(x: int, y: int, z: int) -> int:
	return TerrainGenerator.block_at(SEED, x, y, z)


func test_places_stand_where_the_rules_say() -> void:
	for i in DeepPlaces.COUNT:
		var c := DeepPlaces.site(SEED, i)
		assert_eq(TerrainGenerator.height_at(SEED, c.x + 9, c.y + 2), DeepPlaces.LEVEL, "level at %d" % i)
	for p in DeepPlaces.shells(SEED):
		var c := Vector3i(p.floor())
		assert_true(BuildingController.is_solid(_block(c.x, c.y - 1, c.z)), "ground under a shell")
		assert_true(BlockLibrary.is_water(_block(c.x, c.y, c.z)), "water where it is")
	for p in DeepPlaces.ledges(SEED):
		var c := Vector3i(p.floor())
		assert_true(BuildingController.is_solid(_block(c.x, c.y - 1, c.z)), "a ledge at %s" % c)
		for h in 3:
			assert_true(BlockLibrary.is_water(_block(c.x, c.y + h, c.z)), "room on the ledge at %s" % c)
	var g := Vector3i(DeepPlaces.great_bell(SEED).floor())
	assert_eq(_block(g.x, g.y, g.z), TerrainGenerator.AIR, "one can stand under the great bell")
	assert_eq(_block(g.x, g.y + 6, g.z), TerrainGenerator.BRASS, "it hangs from a beam")


func test_the_way_through_the_kelp_is_free() -> void:
	var long := DeepPlaces.path_long(SEED)
	assert_true(long > 60.0 and long < 260.0, "how long: %.0f" % long)
	for k in int(long):
		var p := DeepPlaces.guide_at(SEED, k)
		assert_false(BuildingController.is_solid(_block(floori(p.x), floori(p.y), floori(p.z))), "free at %d: %s" % [k, p])
	assert_true(DeepPlaces.guide_at(SEED, long).distance_to(DeepPlaces.spot(SEED, DeepPlaces.KELP)) < 8.0, "it ends at the shrine")


func test_each_vent_carries_to_the_next_ledge() -> void:
	var all := DeepPlaces.ledges(SEED)
	for i in DeepPlaces.LEDGES:
		var high := 0.0
		for k in 100:
			high += DeepPlaces.burst(i, k * 0.05) * DeepPlaces.BURST * 0.05
		assert_true(high > DeepPlaces.HIGHER + 4.0, "burst %d carries %.1f" % [i, high])
		assert_eq(DeepPlaces.in_vent(SEED, all[i] + Vector3(0, 1, 0)), i)
		# and between bursts the water is stronger than somebody swimming
		var off := all[i] + (all[i] - Vector3(all[5].x, all[i].y, all[5].z)).normalized() * 4.0 + Vector3(0, 3, 0)
		assert_true(DeepPlaces.rush(SEED, 0.0, off).y < -PlayerController.SWIM_FAST, "it sinks beside the ledge")
	assert_eq(DeepPlaces.rush(SEED, 0.0, DeepPlaces.spot(SEED, DeepPlaces.KELP)), Vector3.ZERO, "calm elsewhere")


func test_shells_open_and_shut() -> void:
	for i in 5:
		var open := 0
		for k in 92:
			open += int(DeepPlaces.rings(i, k * 0.05))
		assert_true(open > 30 and open < 60, "shell %d open for %d of 92" % [i, open])


func _when(i: int, open: bool) -> float:
	for k in 100:
		if DeepPlaces.rings(i, k * 0.05, 0.35) == open:
			return k * 0.05
	return -1.0


func test_shells_ring_in_the_order_of_the_tune() -> void:
	var s := _sync(DeepPlaces.spot(SEED, DeepPlaces.SHELLS))
	var body: Node3D = (s.bodies.call() as Dictionary)[1]
	var clock := {"t": 0.0}
	s.seconds = func() -> float: return clock.t
	var tune := TideSync.tune(SEED)
	assert_eq(tune.size(), DeepPlaces.LENGTH)
	assert_eq(s.handle_use(1, "shell_%d" % tune[0]), "too_far")
	var use := func(n: int, open := true) -> String:
		body.global_position = DeepPlaces.shells(SEED)[n]
		clock.t = _when(n, open)
		s._hush = 0.0
		return s.handle_use(1, "shell_%d" % n)
	assert_eq(use.call(tune[0], false), "shut")
	assert_eq(use.call(tune[0]), "")
	assert_eq(s.so_far, 1)
	assert_eq(use.call((tune[1] + 1) % 5), "wrong")
	assert_eq(s.so_far, 0, "from the start")
	for n in tune:
		assert_eq(use.call(n), "")
	assert_true(s.won.has(DeepPlaces.SHELLS), "the hammer is back")
	assert_eq(int((s.building.inventories[1] as Inventory).count("light_shard")), int(TideSync.THANKS.light_shard), "and thanks for it")


func test_lantern_fish_leads_whoever_is_gentle() -> void:
	var s := _sync(DeepPlaces.guide_at(SEED, 0.0) + Vector3(4, 0, 0))
	var body: Node3D = (s.bodies.call() as Dictionary)[1]
	s.lead(0.2)
	assert_true(s.led > 0.0, "it goes on")
	for k in 100:
		body.global_position = DeepPlaces.guide_at(SEED, s.led) + Vector3(0, 6.5, 0)
		s.lead(0.2)
	assert_near(s.led, 101 * 0.2 * DeepPlaces.LEAD_SPEED, 0.6, "as fast as it swims")
	var was := s.led
	body.global_position += Vector3(0, 200, 0)
	s.lead(0.2)
	assert_eq(s.led, was, "it waits")
	body.global_position = DeepPlaces.guide_at(SEED, s.led) + Vector3(2.5, 0, 0)
	s.lead(0.2)
	s._pace[1] = 0.0
	for k in 5:
		body.global_position += Vector3(-0.9 if k % 2 == 0 else 0.9, 0, 1.2 if k % 2 == 0 else -1.2)
		s.lead(0.2)
	assert_true(s.shy > 0.0 or s.led < was, "it flees from haste")
	for k in 600:
		body.global_position = DeepPlaces.guide_at(SEED, s.led) + Vector3(0, 6.5, 0)
		s.lead(0.2)
	assert_true(s.won.has(DeepPlaces.KELP), "home")


func test_bell_wants_four_hammers() -> void:
	var s := _sync(DeepPlaces.great_bell(SEED))
	assert_eq(s.handle_use(1, "great"), "no_hammers")
	for i in DeepPlaces.COUNT:
		s.win(i)
	assert_false(s.rang)
	assert_eq(s.handle_use(1, "great"), "")
	assert_true(s.rang)
	var again := TideSync.new()
	host.add_child(again)
	again.receive(JSON.parse_string(JSON.stringify(s.to_save())), false)
	assert_true(again.rang and again.won.size() == 4, "saved")
	var odd := TideSync.new()
	host.add_child(odd)
	odd.receive({"won": [9, "x", 2.0, null], "rang": true})
	assert_eq(odd.won.keys(), [2])
	assert_false(odd.rang)
	for bad: Variant in [null, 3, "shell_9", "shell_", "", "nothing"]:
		assert_eq(s.handle_use(1, bad), "malformed")


func test_saves_from_before_get_none() -> void:
	var r: Dictionary = WorldSave.migrate({"format_version": 57, "world_seed": SEED})
	assert_true(r.ok)
	assert_eq((r.envelope as Dictionary).tides, {})


func _fight(kind: String, at: Vector3) -> CrystalFight:
	var f := CrystalFight.new()
	f.floor_at = func(p: Vector3, _reach: int) -> float: return p.y
	f.rise(kind, at)
	return f


func test_lureling_swims_at_its_prey_and_bites() -> void:
	var f := _fight(CrystalFight.LURELING, Vector3(0, 0, 0))
	var seen := {}
	var bitten := false
	for k in 400:
		f.step(0.05, {1: Vector3(5, 6, 0)}, {})
		for e: Array in f.events:
			seen[e[0]] = true
		f.events.clear()
		bitten = bitten or f.hits.size() > 0
		f.hits.clear()
	var foe: CrystalFight.Foe = f.foes.values()[0]
	assert_true(absf(foe.pos.y - 6.0) < 1.5, "it came up to them: %.1f" % foe.pos.y)
	assert_true(seen.has("aim"), "it warns: %s" % str(seen.keys()))
	assert_true(bitten, "and bites: %s" % str(seen.keys()))


func test_waves_grow_and_the_deep_is_theirs_until_the_harbour_burns() -> void:
	assert_true(TideSync.wave(2, 4).size() > TideSync.wave(0, 1).size())
	var s := _sync(DeepPlaces.spot(SEED, DeepPlaces.HARBOUR))
	var out := DeepPlaces.spot(SEED, DeepPlaces.HARBOUR) + Vector3(4, 2, 0)
	assert_true(s.is_wild(out))
	assert_false(s.is_wild(DeepPlaces.spot(SEED, DeepPlaces.SHELLS)), "quiet where there is something quiet to do")
	assert_false(s.is_wild(Bellhaven.square_spot(SEED)), "never in the city")
	s.win(DeepPlaces.HARBOUR)
	assert_false(s.is_wild(out))
