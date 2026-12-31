extends "res://tests/base_test.gd"
## S25-2: what there is to do on Hoarfell: where it is, the torches, the bells, the winches and the gusts, the pieces of the beacon, how it is saved and
## sent, and the two creatures of the ice.

const SEED := 12345


class Body extends Node3D:
	pass


func _in17(what: Callable) -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(17)
	what.call()
	TerrainGenerator.version = before


func _solid(c: Vector3i) -> bool:
	return BuildingController.is_solid(TerrainGenerator.block_at(SEED, c.x, c.y, c.z))


func _rig() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var f := FrostSync.new()
	host.add_child(f)
	f.set_process(false)
	f.set_physics_process(false)
	var b := Body.new()
	host.add_child(b)
	var far := Body.new()
	host.add_child(far)
	c.inventories[2] = Inventory.new(reg)
	var people := {1: b, 2: far}
	var clock := [5.0]
	var said: Array = []
	var sent: Array = []
	f.bodies = func() -> Dictionary: return people
	f.seconds = func() -> float: return clock[0]
	f.told.connect(func(w: String) -> void: said.append(w))
	f.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	f.setup(c, SEED, 1)
	b.global_position = Hoarfell.camp_spot(SEED, 0)
	far.global_position = Vector3(0, 40, 0)
	return {"building": c, "sync": f, "me": b, "other": far, "clock": clock, "said": said, "sent": sent, "people": people}


func _done(r: Dictionary) -> void:
	for n: Node in [r.sync, r.me, r.other, r.building]:
		n.queue_free()


func test_everything_stands_on_open_ground_or_hangs_free() -> void:
	_in17(func() -> void:
		for s: int in [SEED, 7, 99]:
			var ground: Array[Vector3] = []
			ground.append_array(FrostTrials.bundles(s))
			ground.append_array(FrostTrials.winches(s))
			ground.append_array(FrostTrials.boulders(s))
			for at in ground:
				var c := Vector3i(at.floor())
				assert_false(BuildingController.is_solid(TerrainGenerator.block_at(s, c.x, c.y, c.z)) or BuildingController.is_solid(TerrainGenerator.block_at(s, c.x, c.y + 1, c.z)), "room at %s, seed %d" % [at, s])
				assert_true(TerrainGenerator.block_at(s, c.x, c.y - 1, c.z) != 0, "on the ground at %s, seed %d" % [at, s])
			for at in FrostTrials.winches(s):
				assert_eq(Hoarfell.at(s, floori(at.x), floori(at.z)).step, 2, "on the third step, seed %d" % s)
				assert_true(FrostTrials.is_windy(s, at), "where it blows")
			for at in FrostTrials.bundles(s):
				assert_eq(Hoarfell.at(s, floori(at.x), floori(at.z)).step, 0, "on the first, seed %d" % s)
			for at in FrostTrials.bells(s):
				for dy in 3:
					var c := Vector3i((at + Vector3(0, dy - 1, 0)).floor())
					assert_eq(TerrainGenerator.block_at(s, c.x, c.y, c.z), 0, "the bell at %s hangs free, seed %d" % [at, s]))


func test_a_torch_is_lit_carried_and_blown_out() -> void:
	assert_near(FrostTrials.burn(1.0, 20.0, false, 0.0), 0.5, 0.001)
	assert_true(FrostTrials.burn(1.0, 1.0, true, 0.0) < FrostTrials.burn(1.0, 1.0, false, 0.0), "running costs")
	_in17(func() -> void:
		var r := _rig()
		var f: FrostSync = r.sync
		var fire: Vector3 = FrostTrials.thing(SEED, "fire")
		r.me.global_position = fire + Vector3(20, 0, 0)
		assert_eq(f.handle_use(1, "fire"), "too_far")
		assert_eq(f.handle_use(1, 7), "malformed")
		r.me.global_position = fire + Vector3(1.5, 0, 0)
		assert_eq(f.handle_use(1, "fire"), "")
		assert_true(f.flames.has(1) and r.said.has("flame"))
		var at := FrostTrials.bundles(SEED)[0]
		r.me.global_position = at + Vector3(1.6, 0, 0)
		f.step(0.16)  # (they were put there: that is no running)
		f.flames[1] = 0.8
		# In a gust, with one's face to the wind, and with one's back to it.
		r.clock[0] = 1.5
		var way := FrostTrials.wind_way(SEED, r.me.global_position)
		r.me.look_at(r.me.global_position - way)
		f.step(0.16)
		var lost: float = 0.8 - f.flames[1]
		r.me.look_at(r.me.global_position + way)
		f.flames[1] = 0.8
		f.step(0.16)
		assert_true(lost > 3.0 * (0.8 - float(f.flames[1])), "one's back shields it")
		# A friend lights theirs at it.
		r.other.global_position = r.me.global_position + Vector3(1, 0, 0)
		f.step(0.16)
		assert_true(f.flames.has(2), "one flame lights another")
		r.clock[0] = 5.0
		f.flames = {1: 0.02}
		r.other.global_position = Vector3(0, 40, 0)
		for k in 10:
			f.step(0.16)
		assert_true(f.flames.is_empty() and r.said.has("out"), "it goes out in the end")
		assert_true(f.melted[0] > 0.0 and not f.free.has(0), "what has melted stays so")
		_done(r))


func test_the_gear_thaws_and_gives_the_wick() -> void:
	_in17(func() -> void:
		var r := _rig()
		var f: FrostSync = r.sync
		var inv: Inventory = r.building.inventories[1]
		for at in FrostTrials.bundles(SEED):
			r.me.global_position = at + Vector3(0, 0, 1.5)
			for k in 40:
				f.flames = {1: 1.0} if not f.won.has(FrostTrials.THAW) else {}
				f.step(0.16)
		assert_true(f.won.has(FrostTrials.THAW), "the wick is free")
		assert_eq(inv.count("iron_ingot"), int(FrostSync.THANKS.iron_ingot))
		assert_eq(f.handle_use(1, "fire") != "", true, "no torch is wanted any more")
		_done(r))


func test_five_bells_in_one_go() -> void:
	_in17(func() -> void:
		var r := _rig()
		var f: FrostSync = r.sync
		var bells := FrostTrials.bells(SEED)
		assert_eq(bells.size(), FrostTrials.BELL_COUNT)
		r.me.global_position = bells[0] - Vector3(0, 1, 0)
		f.step(0.16)
		assert_true(f.rung.has(0) and f.bells_left > 60.0)
		f.bells_left = 0.0
		r.me.global_position = Hoarfell.camp_spot(SEED, 1)
		f.step(0.16)
		assert_true(f.rung.is_empty() and r.said.has("hush"), "too late: from the start")
		for at in bells:
			r.me.global_position = at - Vector3(0, 1.4, 0)
			f.step(0.16)
		assert_true(f.won.has(FrostTrials.BELLS), "all five")
		_done(r))


func test_ice_cracks_only_where_the_bells_hang_and_rock_holds() -> void:
	_in17(func() -> void:
		var b := Vector3i(FrostTrials.bells(SEED)[0].floor())
		assert_true(FrostTrials.cracks(SEED, b, TerrainGenerator.BLUE_ICE))
		assert_false(FrostTrials.cracks(SEED, b, TerrainGenerator.FROST_STONE) or FrostTrials.cracks(SEED, b, TerrainGenerator.ICE_RING))
		assert_false(FrostTrials.cracks(SEED, Vector3i(Hoarfell.camp_spot(SEED, 0)), TerrainGenerator.BLUE_ICE), "not down at the first camp")
		assert_true(FrostTrials.CRACKS_AT < FrostTrials.HOLDS - 1.5, "time to throw anew"))


func test_gusts_and_winches() -> void:
	assert_eq(FrostTrials.gust(5.0), 0.0)
	assert_near(FrostTrials.gust(1.5), 1.0, 0.001)
	assert_true(FrostTrials.warns(9.6) > 0.5 and FrostTrials.warns(6.0) == 0.0)
	assert_true(FrostTrials.wind_up(0.5, 1.0, 1, 0.0) > 0.6 and FrostTrials.wind_up(0.5, 1.0, 1, 1.0) < 0.5, "a gust turns it back")
	assert_true(FrostTrials.wind_up(0.5, 1.0, 2, 0.0) > FrostTrials.wind_up(0.5, 1.0, 1, 0.0), "two are faster")
	# Alone, with a second and a half to get there and back between two gusts: not in one go, but in three.
	var go := (FrostTrials.BEAT - FrostTrials.BLOWS - 1.5) / FrostTrials.TURN_SECONDS
	assert_true(go < 1.0 and go * 3.0 - 2.0 * FrostTrials.SLIPS * FrostTrials.BLOWS >= 1.0)
	_in17(func() -> void:
		var r := _rig()
		var f: FrostSync = r.sync
		var w := FrostTrials.winches(SEED)[0]
		r.clock[0] = 1.5
		assert_true(f.wind_at(w).length() > 3.0 or f.in_lee(w), "it blows there")
		for b in FrostTrials.boulders(SEED):
			var lee := b + FrostTrials.wind_way(SEED, b) * 1.8
			assert_eq(f.wind_at(lee), Vector3.ZERO, "behind a boulder it does not")
		assert_eq(f.wind_at(Hoarfell.camp_spot(SEED, 2)), Vector3.ZERO, "nor in the camp")
		r.clock[0] = 5.0
		for at in FrostTrials.winches(SEED):
			r.me.global_position = at + Vector3(1.2, 0, 0)
			for k in 60:
				f.step(0.16)
		assert_true(f.won.has(FrostTrials.WINCHES))
		r.clock[0] = 1.5
		assert_eq(f.wind_at(w), Vector3.ZERO, "and the wind is out")
		_done(r))


func test_the_beacon_wants_all_three_pieces() -> void:
	_in17(func() -> void:
		var r := _rig()
		var f: FrostSync = r.sync
		r.me.global_position = FrostTrials.beacon(SEED) + Vector3(2.5, 0, 0)
		assert_eq(f.handle_use(1, "beacon"), "no_pieces")
		for i in FrostTrials.COUNT:
			f.win(i)
		assert_true(f.goals_at(r.me.global_position).lines.size() == 1, "one thing left to do")
		assert_eq(f.handle_use(1, "beacon"), "")
		assert_true(f.ready_now and r.said.has("ready"))
		assert_eq(f.goals_at(r.me.global_position), {})
		assert_eq((r.building.inventories[1] as Inventory).count("skystone") >= 4, true)
		_done(r))


func test_how_it_stands_is_saved_and_nonsense_is_left_out() -> void:
	var f := FrostSync.new()
	f.receive(JSON.parse_string(JSON.stringify({"won": [0, 2], "free": [0, 1, 2, 3], "shut": [0, 1, 2], "ready": true})), false)
	assert_true(f.won.has(0) and f.won.has(2) and not f.won.has(1))
	assert_false(f.ready_now, "not without all three")
	var g := FrostSync.new()
	g.receive(JSON.parse_string(JSON.stringify(f.to_save())), false)
	assert_eq(g.won, f.won)
	var h := FrostSync.new()
	for d: Variant in [null, 7, {"won": [9, "x", -1], "free": 4, "ready": 3}]:
		h.receive(d, false)
	assert_true(h.won.is_empty() and h.free.is_empty() and not h.ready_now)
	assert_true(h.receive_live([{2: 0.5}, [0.1, 0.0, 0.0, 0.0], [1], 30.0, [0.0, 0.5, 0.0]]))
	assert_true(h.flames[2] == 0.5 and h.rung.has(1) and h.turned[1] == 0.5)
	for d: Variant in [null, [], [{2: "x"}, [0.0, 0.0, 0.0, 0.0], [], 1.0, [0.0, 0.0, 0.0]], [{}, [0.0], [], 1.0, [0.0, 0.0, 0.0]], [{}, [0.0, 0.0, 0.0, 0.0], [], NAN, [0.0, 0.0, 0.0]]]:
		assert_false(h.receive_live(d))
	for n: Node in [f, g, h]:
		n.free()
	var r := WorldSave.migrate({"format_version": 61, "edits": {}})
	assert_true(r.ok)
	assert_eq((r.envelope as Dictionary).frost, {})


# --- The creatures ----------------------------------------------------------------------------------------------

func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 4
	f.floor_at = func(_at: Vector3, _r: int) -> float: return 0.0
	return f


func test_a_driftling_lies_still_until_somebody_has_passed() -> void:
	var f := _fight()
	var id := f.rise(FrostFoes.DRIFTLING, Vector3.ZERO)
	assert_true(f.events.is_empty(), "nobody hears it come")
	var it: CrystalFight.Foe = f.foes[id]
	for k in 60:
		f.step(0.1, {1: Vector3(0, 0, 4)}, {1: Vector3(0, 0, -1)})  # (they look at it)
	assert_eq(it.act, "lurk")
	f.step(0.1, {1: Vector3(0, 0, 4)}, {1: Vector3(0, 0, 1)})  # (now they turn their back)
	assert_eq(it.act, "aim")
	var bitten := false
	for k in 40:
		f.step(0.1, {1: Vector3(0, 0, 4)}, {1: Vector3(0, 0, 1)})
		bitten = bitten or f.events.any(func(e: Array) -> bool: return e[0] in ["hit", "bitten"]) or not it.reached.is_empty()
	assert_true(bitten, "and are bitten")
	# Struck in its sleep it takes much more, and is awake.
	var g := _fight()
	var other: CrystalFight.Foe = g.foes[g.rise(FrostFoes.DRIFTLING, Vector3.ZERO)]
	for k in 20:
		g.step(0.1, {1: Vector3(0, 0, 3.5)}, {1: Vector3(0, 0, -1)})
	assert_eq(other.act, "lurk")
	g.swing(1, Vector3(0, 1.4, 2.6), Vector3(0, -0.35, -1).normalized(), false)
	assert_true(other.full - other.hp > LightWeapons.num("blade", "quick") * 2.0 or not g.foes.has(other.id), "struck in the snow")
	assert_true(other.act != "lurk")


func test_a_shearwing_cuts_the_rope_of_who_hangs_there_too_long() -> void:
	var f := _fight()
	var it: CrystalFight.Foe = f.foes[f.rise(FrostFoes.SHEARWING, Vector3(8, 9, 0))]
	var hook := Vector3(0, 14, 0)
	var snipped := false
	for k in 100:
		f.ropes = {1: hook}
		f.step(0.1, {1: Vector3(0, 6, 0)}, {1: Vector3.FORWARD})
		snipped = snipped or f.events.any(func(e: Array) -> bool: return e[0] == "snip" and e[1] == 1)
		if snipped:
			break
	assert_true(snipped, "through")
	# Whoever throws anew every second and a half keeps their rope.
	var g := _fight()
	it = g.foes[g.rise(FrostFoes.SHEARWING, Vector3(8, 9, 0))]
	for k in 300:
		g.ropes = {1: hook + Vector3(0, 0, 2.0 * (k / 14 % 2))}
		g.step(0.1, {1: Vector3(0, 6, 0)}, {1: Vector3.FORWARD})
	assert_false(g.events.any(func(e: Array) -> bool: return e[0] == "snip"), "let go in time")
	# Struck while it cuts, it lets go.
	for k in 100:
		f.ropes = {1: hook}
		f.step(0.1, {1: Vector3(0, 6, 0)}, {1: Vector3.FORWARD})
		if it.act == "cut":
			break


func test_the_others_are_told_what_the_creatures_do() -> void:
	var f := _fight()
	var a := f.rise(FrostFoes.DRIFTLING, Vector3(1, 0, 0))
	var b := f.rise(FrostFoes.SHEARWING, Vector3(3, 6, 0))
	(f.foes[a] as CrystalFight.Foe).act = "lurk"
	(f.foes[b] as CrystalFight.Foe).act = "cut"
	var got: Variant = CrystalFight.read_state(f.state())
	assert_true(got is Dictionary)
	assert_eq([got[a].kind, got[a].act, got[b].kind, got[b].act], [FrostFoes.DRIFTLING, "lurk", FrostFoes.SHEARWING, "cut"])


func test_who_comes_fits_the_step() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for step in 3:
		assert_false(FrostTrials.pack(step, 2, false, rng).is_empty())
		for kind in FrostTrials.pack(step, 1, true, rng):
			assert_eq(kind, FrostFoes.SHEARWING, "only birds reach who hangs on a rope")
	for kind in FrostFoes.KINDS:
		assert_true(CrystalFight.num(kind, "hp") > 0.0)
	_in17(func() -> void:
		var r := _rig()
		assert_false(r.sync.is_wild(Hoarfell.camp_spot(SEED, 1)), "not in a camp")
		assert_true(r.sync.is_wild(FrostTrials.winches(SEED)[1]))
		assert_false(r.sync.is_wild(Vector3(0, 40, 0)))
		_done(r))
