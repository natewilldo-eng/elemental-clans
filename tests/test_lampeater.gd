extends "res://tests/base_test.gd"
## S28-4: the Lampeater in the hall of the six stones (Lampeater), the host's side of it (GledeSync), and how the great lamps are lit (GreatLamps, LampTrials).

const SEED := 12345
const DT := 0.05
const FLOOR := 20.0


func _in20(what: Callable) -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(20)
	what.call()
	TerrainGenerator.use_version(was)


func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(_at: Vector3, _r: int) -> float: return FLOOR
	f.peak = Vector3(0, FLOOR, 0)
	for i in DeepHolds.STONES:
		f.lamp_at.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DeepHolds.STONES) * DeepHolds.STONES_OUT + Vector3(0, FLOOR, 0))
	f.wall = func(from: Vector3, to: Vector3) -> Variant:  # (the stones)
		for at in f.lamp_at:
			for k in 60:
				var p := from.lerp(to, k / 60.0)
				if Vector2(p.x - at.x, p.z - at.z).length() < 0.8 and p.y < FLOOR + DeepHolds.STONE_TALL:
					return p
		return null
	return f


func _him(f: CrystalFight, stage: int, at := Vector3(0, FLOOR, 0)) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(Lampeater.SUN if stage == 1 else Lampeater.KIND, at)]
	Lampeater.enter(f, foe, stage)
	foe.act = "stalk"
	return foe


func _go_on(f: CrystalFight, seconds: float, people: Dictionary, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		var looks := {}
		for p: int in people:
			looks[p] = Vector3.FORWARD
		f.step(DT, people, looks)
		t += DT
		if until.is_valid() and bool(until.call()):
			break
	return t


func _said(f: CrystalFight, what: String) -> int:
	return f.events.filter(func(e: Array) -> bool: return e[0] == what).size()


# --- The hook ---------------------------------------------------------------------------------------

func test_he_drinks_lamps_and_can_be_struck_while_he_does() -> void:
	var f := _fight()
	var g := _him(f, 0)
	g.hp = g.full * 0.5
	_go_on(f, 20.0, {}, func() -> bool: return g.act == "drink")
	assert_eq(g.act, "drink", "he goes to a lamp")
	var was := g.hp
	_go_on(f, 6.0, {}, func() -> bool: return g.act != "drink")
	assert_eq(Lampeater.burning(f), 5, "and it is dark")
	assert_true(g.hp > was, "and he is stronger")
	# his coat, and his open back
	g.act = "stalk"
	was = g.hp
	f._blow(g, 4.0, g.pos + Vector3.BACK, 1, false)
	var shut := was - g.hp
	_go_on(f, 20.0, {}, func() -> bool: return g.act == "drink")
	was = g.hp
	f._blow(g, 4.0, g.pos + Vector3.BACK, 1, false)
	assert_true(was - g.hp > shut * 2.5, "open while he drinks")
	while g.act == "drink" and g.hp > 1.0:
		f.hurt(g, 4.0, 1)
		_go_on(f, DT, {})
	assert_eq(g.act, "reel", "he lets go of it")
	assert_eq(Lampeater.burning(f), 5, "and that lamp still burns")


func test_he_sweeps_at_who_is_near_and_hooks_who_is_far() -> void:
	var f := _fight()
	var g := _him(f, 0)
	g.wait = 0.0
	g.last = "hook"
	var near := {1: Vector3(0, FLOOR, -3.5)}
	_go_on(f, 4.0, near, func() -> bool: return not f.hits.is_empty())
	assert_eq(f.hits.size(), 1)
	assert_eq(f.hits[0][2], Lampeater.KIND)
	assert_true(_said(f, "aim") == 1, "shown first")
	f = _fight()
	g = _him(f, 0)
	g.wait = 0.0
	g.last = "hook"
	g.lost = 2.0
	var far := {1: Vector3(3.5, FLOOR, -11.0)}
	_go_on(f, 4.0, far, func() -> bool: return not f.hits.is_empty())
	assert_eq(_said(f, "reaches"), 1)
	assert_eq(f.hits[0][2], "hook")
	assert_true((f.hits[0][1] as Vector3).dot(g.pos - (far[1] as Vector3)) > 0.0, "towards him")
	# a stone between, or a step aside
	f = _fight()
	g = _him(f, 0)
	g.act = "reach"
	g.prey = 0
	g.face = Vector3.FORWARD
	_go_on(f, 2.0, {1: Vector3(0, FLOOR, -16.0), 2: Vector3(4, FLOOR, -9)}, func() -> bool: return g.act == "throw")
	assert_eq(f.hits, [], "the stone at 13 stops it, and number 2 is out of its way")


func test_a_lamp_lit_beside_him_dazzles_him() -> void:
	var f := _fight()
	var g := _him(f, 0, f.lamp_at[2] * Vector3(0.7, 1, 0.7) + Vector3(0, FLOOR * 0.0, 0))
	assert_false(Lampeater.relight(f, 2, f.lamp_at[2]), "it burns")
	Lampeater.put_out(f, 2)
	assert_false(Lampeater.relight(f, 2, f.lamp_at[2]), "not at once")
	f.lamp_t[2] = 2.0
	assert_false(Lampeater.relight(f, 2, f.lamp_at[3]), "too far")
	assert_false(Lampeater.relight(f, 9, f.lamp_at[3]))
	assert_true(Lampeater.relight(f, 2, f.lamp_at[2]))
	assert_eq(g.act, "reel")
	assert_eq(_said(f, "dazzled"), 1)


# --- The false sun ------------------------------------------------------------------------------------

func test_the_sun_gets_stuck_where_a_lamp_burns_and_bounces_where_none_does() -> void:
	var f := _fight()
	var g := _him(f, 1)
	g.act = "go"
	g.face = Vector3.FORWARD  # (towards stone 0)
	g.turns = Lampeater.BOUNCES
	var whole := g.hp
	_go_on(f, 3.0, {}, func() -> bool: return g.act == "reel")
	assert_eq(g.act, "reel", "stuck")
	assert_eq(_said(f, "jams"), 1)
	assert_false(f.lamps[0], "and the lamp is out")
	assert_true(g.hp < whole)
	f = _fight()
	g = _him(f, 1)
	Lampeater.set_lamps(f, false)
	g.act = "go"
	g.face = Vector3.FORWARD
	g.turns = Lampeater.BOUNCES
	_go_on(f, 9.0, {}, func() -> bool: return g.act == "rest")
	assert_eq(g.act, "rest", "it comes to rest in the end")
	assert_true(_said(f, "bounces") >= 2)
	assert_true(_said(f, "smoulder") > 5, "embers in its track")
	assert_true(CrystalFight._flat(g.pos).length() < Lampeater.OUT + 2.0, "and never leaves the hall")


func test_the_sun_runs_people_over_once_a_roll() -> void:
	var f := _fight()
	var g := _him(f, 1, Vector3(0, FLOOR, 8))
	g.wait = 0.0
	var people := {1: Vector3(0, FLOOR, -2)}
	_go_on(f, 5.0, people, func() -> bool: return g.act == "go")
	f.hits.clear()
	_go_on(f, 0.8, people)
	assert_eq(f.hits.size(), 1)
	assert_eq(f.hits[0][2], Lampeater.SUN)


# --- The dark --------------------------------------------------------------------------------------------

func test_the_burst_spares_who_stands_behind_a_stone() -> void:
	var f := _fight()
	var g := _him(f, 2)
	assert_eq(Lampeater.burning(f), 0, "all dark")
	g.act = "gather"
	var behind: Vector3 = f.lamp_at[1] * Vector3(1.13, 1, 1.13)
	behind.y = FLOOR
	_go_on(f, 5.0, {1: behind, 2: Vector3(5, FLOOR, 5)}, func() -> bool: return g.act == "flash")
	assert_eq(f.hits.map(func(h: Array) -> int: return h[0]), [2])
	assert_eq(f.hits[0][2], "sunburst")


func test_enough_lamps_bring_the_sun_down_and_then_go_out_again() -> void:
	assert_eq([Lampeater.needed(1), Lampeater.needed(2), Lampeater.needed(3), Lampeater.needed(6)], [3, 4, 5, 5])
	var f := _fight()
	var g := _him(f, 2)
	for i in 3:
		f.lamp_t[i] = 9.0
		assert_true(Lampeater.relight(f, i, f.lamp_at[i]))
	_go_on(f, DT, {1: Vector3(2, FLOOR, 2)})
	assert_eq(g.act, "reel")
	var was := g.hp
	f.hurt(g, 4.0, 1)
	assert_near(was - g.hp, 4.0, 0.01, "nothing turns it now")
	_go_on(f, 9.0, {1: Vector3(2, FLOOR, 2)}, func() -> bool: return g.act != "reel")
	assert_eq(Lampeater.burning(f), 0)
	assert_eq(_said(f, "darkens"), 1)


func test_each_burst_puts_one_lamp_out_but_the_first_holds() -> void:
	var f := _fight()
	var g := _him(f, 2)
	f.crowd = 3
	f.lamps[0] = true
	f.lamps[3] = true
	g.act = "gather"
	_go_on(f, 5.0, {}, func() -> bool: return g.act == "flash")
	assert_eq(Lampeater.burning(f), 1)
	g.act = "gather"
	g.act_t = 0.0
	_go_on(f, 5.0, {}, func() -> bool: return g.act == "flash")
	assert_eq(Lampeater.burning(f), 1)


func test_what_he_does_reaches_the_guests() -> void:
	for act: String in ["reach", "throw", "gather", "flash"]:
		assert_true(act in CrystalFight.ACTS, act)
	for kind in Lampeater.KINDS:
		assert_true(kind in CrystalFight.KINDS, kind)
	assert_eq(Lampeater.wave(1, 1), [Lampeater.SUN] as Array[String])
	assert_eq(Lampeater.wave(1, 4).size(), 3)


# --- The host's side --------------------------------------------------------------------------------------

class Rig:
	var combat := CombatSync.new()
	var lamps := GreatLamps.new()
	var glede := GledeSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var told: Array = []
	var prizes: Array = []
	var spires := LightspireSync.new()
	var level: Array = ["normal"]


func _rig() -> Rig:
	var r := Rig.new()
	var registry := ItemRegistry.load_file()
	host.add_child(r.building)
	r.building.setup(SEED, registry, Inventory.new(registry))
	r.building.inventories[7] = Inventory.new(registry)
	for peer: int in [1, 7]:
		r.bodies[peer] = Node3D.new()
		host.add_child(r.bodies[peer])
	for n: Node in [r.spires, r.combat, r.lamps, r.glede]:
		host.add_child(n)
		n.set_process(false)
		n.set_physics_process(false)
	var nothing := func(_p: int, _m: StringName, _a: Array) -> void: pass
	r.spires.transport = nothing
	r.spires.setup(r.building, SEED, 1)
	r.combat.bodies = func() -> Dictionary: return r.bodies
	r.combat.transport = nothing
	r.combat.hurt = func(_peer: int, _points: int) -> void: pass
	r.combat.level = func() -> String: return r.level[0]
	r.combat.glede = r.glede
	r.combat.setup(r.building, SEED, r.spires, 1)
	r.combat.rng.seed = 3
	r.lamps.bodies = r.combat.bodies
	r.lamps.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.lamps.told.connect(func(what: String) -> void: r.told.append(what))
	r.lamps.setup(r.building, SEED, 1)
	r.lamps.rng.seed = 4
	r.glede.combat = r.combat
	r.glede.lamps = r.lamps
	r.glede.bodies = r.combat.bodies
	r.glede.transport = r.lamps.transport
	r.glede.told.connect(func(what: String) -> void: r.told.append(what))
	r.glede.prize.connect(func(cap: bool, full: bool) -> void: r.prizes.append([cap, full]))
	r.glede.setup(r.building, SEED, 1)
	return r


func _free(r: Rig) -> void:
	for n: Node in r.bodies.values() + [r.spires, r.combat, r.lamps, r.glede, r.building]:
		n.queue_free()


func _hold(kind: String) -> Dictionary:
	for h in DeepHolds.near(SEED, Vector2.ZERO, 1400.0):
		if h.kind == kind:
			return h
	return {}


func test_there_is_room_for_what_lights_each_lamp() -> void:
	_in20(func() -> void:
		for kind in LampTrials.KINDS:
			var h := _hold(kind)
			assert_false(h.is_empty(), kind)
			var spots := LampTrials.spots(SEED, h)
			assert_eq(spots.size(), {"crystal": LampTrials.POSTS, "ember": LampTrials.WHEELS, "sea": 1}[kind])
			for at in spots:
				var c := Vector3i(at.floor())
				assert_true(BuildingController.is_solid(Underhaven.block_at(SEED, c.x, c.y - 1, c.z)), "%s: stands on something at %s" % [kind, at])
				assert_true(BlockLibrary.walk_through(Underhaven.block_at(SEED, c.x, c.y + 1, c.z)), "%s: in the open at %s" % [kind, at])
			if kind == "sea":
				var far := Vector2(spots[0].x - h.center.x, spots[0].z - h.center.y).length()
				assert_true(far > 30.0 and far < 75.0, "the bowl of fire is %.0f away" % far)
			else:
				for i in spots.size():
					assert_true(spots[i].distance_to(spots[(i + 1) % spots.size()]) > 3.0, "%s: apart" % kind))


func test_the_spark_the_wheels_and_the_flame() -> void:
	_in20(func() -> void:
		var r := _rig()
		# crystal
		var h := _hold("crystal")
		var spots := LampTrials.spots(SEED, h)
		r.bodies[1].global_position = spots[1]
		assert_eq(r.lamps.handle(1, h.id, 0), "too_far")
		assert_eq(r.lamps.handle(1, h.id, 1), "dark", "it begins at the first")
		r.bodies[1].global_position = Vector3(h.lamp) + Vector3(0.5, -2, 1.5)
		assert_eq(r.lamps.handle(1, h.id, -1), "how_crystal")
		r.bodies[1].global_position = spots[0]
		assert_eq(r.lamps.handle(1, h.id, 0), "")
		assert_eq(int(r.lamps.spark.n), 1)
		r.lamps.tick(LampTrials.SITS_FIRST + 1.0)
		assert_eq(int(r.lamps.spark.n), 0, "too slow: one is lost")
		for k in LampTrials.CATCHES:
			r.bodies[1].global_position = spots[int(r.lamps.spark.at)]
			assert_eq(r.lamps.handle(1, h.id, int(r.lamps.spark.at)), "")
		assert_true(r.lamps.lit.has(h.id))
		assert_eq(r.building.block_at(h.lamp), TerrainGenerator.DEEP_LAMP_LIT)
		assert_eq(r.lamps.handle(1, h.id, 0), "burns")
		assert_true("lit_1" in r.told)
		assert_eq(r.building.inventories[1].count("moonsilver"), 2, "thanks")
		assert_eq(r.building.inventories[7].count("moonsilver"), 0, "number 7 was not there")
		# ember
		h = _hold("ember")
		spots = LampTrials.spots(SEED, h)
		for k in 3:
			r.bodies[7].global_position = spots[k]
			assert_eq(r.lamps.handle(7, h.id, k), "")
			if k == 0:
				r.lamps.tick(LampTrials.OPEN_FOR + 1.0)  # (it has turned back)
		assert_false(r.lamps.lit.has(h.id), "the first is shut again")
		r.bodies[7].global_position = spots[0]
		r.lamps.handle(7, h.id, 0)
		assert_true(r.lamps.lit.has(h.id))
		assert_false(r.lamps.ready_now())
		# sea
		h = _hold("sea")
		spots = LampTrials.spots(SEED, h)
		var by_lamp := Vector3(h.lamp) + Vector3(0.5, -2, 1.5)
		r.bodies[7].global_position = by_lamp
		assert_eq(r.lamps.handle(7, h.id, -1), "how_sea")
		r.bodies[7].global_position = spots[0]
		assert_eq(r.lamps.handle(7, h.id, 0), "")
		r.lamps.tick(LampTrials.BURNS_FOR + 1.0)
		assert_false(r.lamps.flames.has(7), "burnt down")
		r.lamps.handle(7, h.id, 0)
		r.bodies[7].global_position = by_lamp
		assert_eq(r.lamps.handle(7, h.id, -1), "")
		assert_true(r.lamps.ready_now())
		# who asks nonsense
		assert_eq(r.lamps.handle(7, "k99_99x", 0), "malformed")
		assert_eq(r.lamps.handle(7, 5, 0), "malformed")
		assert_eq(r.lamps.handle(7, "k_sun", 0), "malformed")
		# saved
		var saved: Variant = JSON.parse_string(JSON.stringify(r.lamps.to_save()))
		r.lamps.load_saved(null)
		assert_eq(r.lamps.lit, {})
		r.lamps.load_saved(saved)
		assert_true(r.lamps.ready_now())
		r.lamps.load_saved({"lit": {"k1": "nonsense", "k2": 7}})
		assert_eq(r.lamps.lit, {})
		# nobody takes a great lamp away
		assert_true(r.lamps.is_kept(h.lamp))
		assert_false(r.lamps.is_kept(h.lamp + Vector3i(5, 0, 0)))
		_free(r))


func test_the_flame_goes_out_in_water_and_the_next_hall_is_heard_of() -> void:
	_in20(func() -> void:
		var r := _rig()
		r.lamps.flames[7] = 30.0
		var h := _hold("sea")
		var wet := Vector3.INF
		for d in range(10, 60):
			var x := int(h.center.x) + d
			if Underhaven.hollow(SEED, x, h.center.y).x < Underhaven.LAKE - 2:
				wet = Vector3(x + 0.5, Underhaven.LAKE - 1.5, h.center.y + 0.5)
		if wet.is_finite():
			r.bodies[7].global_position = wet
			r.lamps.tick(0.3)
			assert_false(r.lamps.flames.has(7), "wet")
		var next := r.lamps.next_ones(Vector3(h.center.x, h.floor, h.center.y))
		assert_eq(next.size(), 3, "one of each kind")
		r.lamps.lit["a"] = "sea"
		assert_eq(r.lamps.next_ones(Vector3(h.center.x, h.floor, h.center.y)).size(), 2)
		_free(r))


func test_the_whole_fight_from_the_cloth_to_the_cap() -> void:
	_in20(func() -> void:
		var r := _rig()
		var mid := GledeSync.middle(SEED)
		r.bodies[1].global_position = mid + Vector3(3, 0, 0)
		r.bodies[7].global_position = mid + Vector3(-9, 0, 2)
		assert_eq(r.glede.handle_use(1, -1), "not_yet", "first the lamps")
		assert_eq(r.glede.use_now(), "")
		assert_true(r.glede.goals_at(mid).has("title"))
		for kind in LampTrials.KINDS:
			r.lamps.lit[kind] = kind
		assert_eq(r.glede.use_now(), "call")
		assert_eq(r.glede.handle_use(7, -1), "too_far")
		assert_eq(r.glede.handle_use(1, "x"), "not_yet")
		assert_eq(r.glede.handle_use(1, -1), "")
		assert_true(r.glede.is_on())
		assert_eq(r.glede.begin(), "busy")
		assert_true(r.glede.soft(1))
		for w in Lampeater.WAVES:
			for k in 400:
				r.combat.step(0.05)
				if r.combat.fight.foes.values().any(func(f: CrystalFight.Foe) -> bool: return f.kind in Lampeater.KINDS and f.act != "rise"):
					break
			r.glede._watch_lamps()
			assert_eq(r.glede.burn.size(), 6)
			assert_eq(r.glede.burn.count(true), 6 if w < 2 else 0)
			assert_true(r.glede.goals_at(mid).lines.size() >= 3)
			for f: CrystalFight.Foe in r.combat.fight.foes.values():
				f.act = "reel"
				r.combat.fight.hurt(f, 9999.0, 1)
			for k in 200:
				r.combat.step(0.05)
				if int(r.combat.waves.get("wave", 99)) != w:
					break
		assert_true(r.glede.beaten)
		assert_false(r.glede.is_on())
		assert_eq(r.prizes, [[false, false]], "no list of things to wear here, but the rest")
		assert_eq(r.building.inventories[7].count("moonsilver"), 8)
		assert_true("beaten" in r.told)
		assert_eq(r.glede.burn, [] as Array[bool])
		var saved: Variant = JSON.parse_string(JSON.stringify(r.glede.to_save()))
		r.glede.load_saved(null)
		assert_false(r.glede.beaten)
		r.glede.load_saved(saved)
		assert_true(r.glede.beaten)
		assert_eq(r.glede.use_now(), "again")
		_free(r))


func test_in_a_peaceful_world_he_is_talked_round() -> void:
	_in20(func() -> void:
		var r := _rig()
		r.level[0] = Difficulty.PEACEFUL
		r.bodies[1].global_position = GledeSync.middle(SEED)
		for kind in LampTrials.KINDS:
			r.lamps.lit[kind] = kind
		assert_eq(r.glede.handle_use(1, -1), "")
		assert_true(r.glede.beaten and not r.glede.is_on())
		assert_true("peace" in r.told)
		_free(r))


func test_every_word_is_there() -> void:
	for what: String in GledeSync.SAYS + ["beaten", "left", "peace"] as Array[String]:
		assert_true(Strings.has("glede.he.%s" % what), what)
	for i in 3:
		assert_true(Strings.has("ui.glede.wave_%d" % i) and Strings.has("glede.goal.do_%d" % i) and Strings.has("ui.combat.how_glede_%d" % i))
	for kind in LampTrials.KINDS:
		assert_true(Strings.has("ui.lamps.goal_%s" % kind) and Strings.has("ui.lamps.how_%s" % kind) and Strings.has("ui.lamps.hint_%s" % kind), kind)
	for what: String in ["reaches", "sips", "jams", "gathers", "falls", "dazzled"]:
		assert_true(Strings.has("ui.combat.how_%s" % what), what)
	for what: String in ["carry", "wet", "burnt", "far", "lit_1", "lit_2", "all", "another", "heard"]:
		assert_true(Strings.has("ui.lamps.%s" % what), what)
