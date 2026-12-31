extends "res://tests/base_test.gd"
## S24-3: the Salvor over Bellhaven: his grapnels, his kegs, his iron crab and its whirlpool (Salvor), and the host's side of it (SalvorSync).

const SEED := 12345
const DT := 0.05
const CRAB := Salvor.KIND


func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(at: Vector3, r: int) -> float: return 0.0 if absf(at.y) <= r + 0.5 else NAN
	return f


func _crab(f: CrystalFight, far: float, stage := 0) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(CRAB, Vector3(0, 0, -far))]
	NightGlass.enter(foe, stage)
	foe.act = "stalk"
	foe.wait = 99.0
	foe.face = Vector3.BACK
	foe.prey = 1
	f.events.clear()
	return foe


func _go_on(f: CrystalFight, seconds: float, people: Dictionary = {1: Vector3.ZERO}) -> void:
	for i in ceili(seconds / DT):
		f.step(DT, people, {1: Vector3.FORWARD, 2: Vector3.FORWARD})


func _said(f: CrystalFight, what: String) -> int:
	return f.events.filter(func(e: Array) -> bool: return e[0] == what).size()


# --- Grapnels and kegs ----------------------------------------------------------------------------------

func test_a_grapnel_heaves_and_then_hangs_loose() -> void:
	var f := _fight()
	var c: CrystalFight.Foe = f.foes[f.rise(Salvor.CLAMP, Vector3.ZERO)]
	c.act = "stalk"
	c.wait = 0.2
	var near := Vector3(2, 0, 0)
	var warned := false
	for i in 200:
		_go_on(f, DT, {1: near, 2: Vector3(9, 0, 0)})
		warned = warned or c.act == "aim"
		if not f.hits.is_empty():
			break
	assert_true(warned, "it glows first")
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "clamp"]], "only who was near")
	assert_eq(c.act, "rest")
	assert_eq(c.pos, Vector3.ZERO, "it holds on where it is")
	var was := c.hp
	f._blow(c, 4.0, near, 1, false)
	assert_near(was - c.hp, 4.0, 0.001)
	c.act = "stalk"
	was = c.hp
	f._blow(c, 4.0, near, 1, true)
	assert_near(was - c.hp, 4.0 * CrystalFight.GLANCES, 0.001)
	assert_eq(c.pos, Vector3.ZERO)


func test_a_keg_comes_after_somebody_and_warns() -> void:
	var f := _fight()
	var id := Salvor.keg_by(f, Vector3(0, 9, 0), 1.0)
	var k: CrystalFight.Foe = f.foes[id]
	var hissed := 0
	for i in 400:
		_go_on(f, DT)
		hissed += int(k.act == "aim")
		if not f.foes.has(id):
			break
	assert_true(hissed >= 8, "it hisses: %d" % hissed)
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "keg"]])
	assert_true(f.fallen.is_empty(), "nothing is won by it")
	for i in 9:
		Salvor.keg_by(f, Vector3(0, 9, 0), 1.0)
	assert_eq(f.foes.size(), Salvor.KEGS_MOST)


func test_a_keg_knocked_at_the_crab_breaks_it_open() -> void:
	var f := _fight()
	var w := _crab(f, 9.0)
	var k: CrystalFight.Foe = f.foes[f.rise(Salvor.KEG, Vector3(0, 0.8, -2))]
	k.act = "stalk"
	assert_eq(f.swing(1, Vector3(0, 1.6, 0), Vector3(0, 0.03, -1), false), 1)
	assert_eq(k.stage, 1)
	_go_on(f, 1.0)
	assert_false(f.foes.has(k.id), "it went off")
	assert_eq(w.act, "reel")
	assert_near(w.full - w.hp, CrystalFight.num(Salvor.KEG, "breaks") * CrystalFight.OPEN / CrystalFight.OPEN, 0.001)
	assert_true(f.hits.is_empty(), "far enough from them")


func test_an_arrow_sets_a_keg_off_where_it_is() -> void:
	var f := _fight()
	var k: CrystalFight.Foe = f.foes[f.rise(Salvor.KEG, Vector3(0, 1, -12))]
	k.act = "stalk"
	f.loose(1, Vector3(0, 1.6, 0), Vector3(0, 0.02, -1), 1.0)
	_go_on(f, 0.8)
	assert_false(f.foes.has(k.id))
	assert_eq(_said(f, "keg"), 1)
	assert_true(f.hits.is_empty())


# --- The crab -------------------------------------------------------------------------------------------

func test_its_iron_turns_blows_until_it_is_open() -> void:
	var f := _fight()
	var w := _crab(f, 4.0)
	for act: String in ["stalk", "aim", "go", "jump", "hook", "toss", "whirl", "rest", "reel", "swallow"]:
		w.act = act
		var before := w.hp
		f._blow(w, 4.0, Vector3.ZERO, 1, false)
		assert_near(before - w.hp, {"rest": 4.0, "reel": 4.0 * CrystalFight.OPEN, "swallow": 4.0}.get(act, 4.0 * Salvor.PLATES), 0.001, act)
	var was := w.hp
	f._blow(w, 4.0, Vector3(0, 0, -9), 1, false)
	assert_near(was - w.hp, 4.0 * Salvor.PLATES, 0.001, "into its mouth, not its back")


func test_the_hook_reaches_swimmers_and_misses_who_moves() -> void:
	var f := _fight()
	var w := _crab(f, 10.0)
	var up := Vector3(0, 9, 0)
	Salvor.begin(f, w, "hook", up)
	_go_on(f, 2.0, {1: up})
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "hook"]])
	assert_true((f.hits[0][1] as Vector3).dot((w.pos - up).normalized()) > 0.8, "towards the crab")
	assert_eq(w.act, "rest")
	f.hits.clear()
	Salvor.begin(f, w, "hook", up)
	_go_on(f, 1.1, {1: up})
	assert_true(_said(f, "reach") > 3, "it shows where it aims")
	_go_on(f, 0.5, {1: up + Vector3(4, 0, 0)})
	assert_true(f.hits.is_empty())
	assert_eq(w.act, "reel", "a miss leaves it open")


func test_the_whirlpool_drags_everybody_round_and_throws_them_out() -> void:
	var f := _fight()
	var w := _crab(f, 0.0)
	Salvor.begin(f, w, "whirl", Vector3.ZERO)
	_go_on(f, Salvor.WHIRL + 0.1, {1: Vector3(5, 2, 0), 2: Vector3(40, 2, 0)})
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "whirl"]])
	assert_eq(w.act, "reel", "and is dizzy")
	var from := Vector3(4.5, 5, 0)
	for i in 16:
		from += Salvor.swirl(Vector3.ZERO, Salvor.WHIRL_THROWS + i * DT, from, 1.0) * DT
	assert_true(Vector2(from.x, from.z).length() > 12.0 and from.y > 9.0, "thrown to %s" % from)
	# Somebody who only treads water goes round and in; who swims off at once gets away.
	for flees: bool in [false, true]:
		var at := Vector3(11, 2, 0)
		var least := INF
		var turned := 0.0
		for i in 95:
			var t := i * DT
			var v := Salvor.swirl(Vector3.ZERO, t, at, 1.0)
			assert_true(v.length() < 22.0)
			var was := Vector2(at.x, at.z).angle()
			at += (v + (Vector3(at.x, 0, at.z).normalized() * PlayerController.SWIM_FAST if flees else Vector3.ZERO)) * DT
			turned += absf(angle_difference(was, Vector2(at.x, at.z).angle()))
			least = minf(least, Vector2(at.x, at.z).length())
		if flees:
			assert_true(Vector2(at.x, at.z).length() > Salvor.WHIRL_WIDE - 4.0, "away: %s" % at)
		else:
			assert_true(least < 6.0 and turned > TAU, "in to %.1f, %.1f round" % [least, turned])
	var shown := {4: {"kind": CRAB, "act": "whirl", "pos": Vector3.ZERO, "t": 3.0, "yaw": 0.0}}
	assert_true(Salvor.has_air(shown, Vector3(3, 5, 0)) and not Salvor.has_air(shown, Vector3(15, 5, 0)))
	assert_true(Salvor.pull(shown, Vector3(8, 2, 0)).length() > 5.0)


func test_the_furnace_chokes_on_blows_or_lets_go() -> void:
	var f := _fight()
	var w := _crab(f, 5.0, 1)
	Salvor.begin(f, w, "swallow", Vector3.ZERO)
	_go_on(f, 1.0)
	f._blow(w, Salvor.choke(f) + 0.1, Vector3.ZERO, 1, false)
	_go_on(f, DT)
	assert_eq(w.act, "reel")
	Salvor.begin(f, w, "swallow", Vector3.ZERO)
	f.hits.clear()
	_go_on(f, Salvor.SWALLOW + 0.1)
	assert_eq(f.hits.size(), 1)
	assert_eq(w.act, "stalk")
	assert_true(Salvor.draught(Vector3.ZERO, 2.0, Vector3(6, 0, 0)).x < -3.0, "it pulls")


func test_it_does_everything_and_calls_once() -> void:
	var f := _fight()
	var w := _crab(f, 8.0, 2)
	w.wait = 0.0
	var seen := {}
	var called := 0
	for i in 6000:
		_go_on(f, DT, {1: Vector3(sin(i * 0.02) * 6.0, 0, 0)})
		seen[w.act] = true
		w.hp = w.full * 0.4
		called += _said(f, "call")
		f.events.clear()
		f.hits.clear()
	for act: String in ["aim", "go", "jump", "hook", "toss", "whirl", "swallow", "rest", "reel"]:
		assert_true(seen.has(act), act)
	assert_eq(called, 1)
	assert_false(Salvor.choices(f, w, Vector3(0, 12, 0), 4.0).has("jump"), "it cannot stamp on a swimmer")
	assert_true(Salvor.choices(f, w, Vector3(0, 12, 0), 4.0).has("hook"))


func test_nobody_in_the_city_is_gone_after() -> void:
	var f := _fight()
	f.allowed = func(at: Vector3) -> bool: return at.x > 0.0
	var w := _crab(f, 6.0)
	w.hp = w.full * 0.5
	var was := w.hp
	_go_on(f, 2.0, {1: Vector3(-5, 0, 0)})
	assert_eq([w.act, w.prey], ["stalk", 0])
	assert_true(w.hp > was, "and he mends it meanwhile")


# --- The host's side --------------------------------------------------------------------------------------

class Rig:
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	var tides := TideSync.new()
	var salvor := SalvorSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var told: Array = []
	var prizes: Array = []
	var level: Array = ["normal"]


func _rig() -> Rig:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var r := Rig.new()
	var registry := ItemRegistry.load_file()
	host.add_child(r.building)
	r.building.setup(SEED, registry, Inventory.new(registry))
	r.building.inventories[7] = Inventory.new(registry)
	for peer: int in [1, 7]:
		r.bodies[peer] = Node3D.new()
		host.add_child(r.bodies[peer])
	for n: Node in [r.spires, r.sync, r.tides, r.salvor]:
		host.add_child(n)
		n.set_process(false)
		n.set_physics_process(false)
	var nothing := func(_p: int, _m: StringName, _a: Array) -> void: pass
	r.spires.transport = nothing
	r.spires.setup(r.building, SEED, 1)
	r.sync.bodies = func() -> Dictionary: return r.bodies
	r.sync.transport = nothing
	r.sync.hurt = func(_peer: int, _points: int) -> void: pass
	r.sync.level = func() -> String: return r.level[0]
	r.sync.tides = r.tides
	r.sync.salvor = r.salvor
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	r.tides.combat = r.sync
	r.tides.salvor = r.salvor
	r.tides.bodies = r.sync.bodies
	r.tides.transport = nothing
	r.tides.setup(r.building, SEED, 1)
	r.salvor.combat = r.sync
	r.salvor.bodies = r.sync.bodies
	r.salvor.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.salvor.told.connect(func(what: String) -> void: r.told.append(what))
	r.salvor.prize.connect(func(helm: bool, full: bool) -> void: r.prizes.append([helm, full]))
	r.salvor.setup(r.building, SEED, 1)
	for i in DeepPlaces.COUNT:
		r.tides._win(i, false)
	for b: Node3D in r.bodies.values():
		b.global_position = DeepPlaces.spot(SEED, DeepPlaces.HARBOUR) + Vector3(2, 0, 2)
	return r


func _free(r: Rig) -> void:
	for n: Node in r.bodies.values() + [r.spires, r.sync, r.tides, r.salvor, r.building]:
		n.queue_free()


func test_grapnels_hold_on_to_the_outside_of_the_dome() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	for i in 5:
		var at := Salvor.clamp_at(SEED, i)
		var c := Vector3i((at + Vector3(0, 1.2, 0)).floor())
		assert_true(BlockLibrary.is_water(TerrainGenerator.block_at(SEED, c.x, c.y, c.z)), "free water at %d" % i)
		var found := false
		for k in 14:
			var d := at.lerp(Bellhaven.square_spot(SEED), k * 0.012)
			var cell := Vector3i(d.floor())
			found = found or Bellhaven.is_shell(SEED, cell, TerrainGenerator.block_at(SEED, cell.x, cell.y, cell.z))
		assert_true(found, "the glass is right there at %d" % i)
		assert_true(at.distance_to(DeepPlaces.spot(SEED, DeepPlaces.HARBOUR)) < 75.0)


func test_the_whole_fight_from_the_light_to_his_run() -> void:
	var r := _rig()
	assert_eq(r.tides.handle_use(1, "harbour"), "done", "nobody has heard the bell")
	assert_false(r.tides.in_use("harbour"))
	r.tides.rang = true
	assert_true(r.tides.in_use("harbour"))
	assert_true(r.tides.goals_at(DeepPlaces.spot(SEED, 0)).has("title"))
	assert_eq(r.tides.handle_use(7, "harbour"), "")
	assert_true(r.salvor.is_on())
	assert_eq(r.tides.handle_use(1, "harbour"), "busy")
	assert_true(r.sync.is_dark(Salvor.clamp_at(SEED, 0) + Vector3(0, 2, 0)))
	assert_false(r.sync.is_dark(Bellhaven.square_spot(SEED)))
	var stages := {}
	var clamps := {}
	for i in 9000:
		r.sync.step(DT)
		r.sync.shown = CrystalFight.read_state(r.sync.fight.state())
		for f: CrystalFight.Foe in r.sync.fight.foes.values():
			if f.kind == CRAB:
				stages[f.stage] = true
			if f.kind == Salvor.CLAMP:
				clamps[f.id] = true
			assert_true(r.salvor.goals_at(f.pos).has("title"), "says what to do")
			if f.act == "stalk":
				r.sync.fight.hurt(f, 999.0, 1)
		if r.salvor.beaten:
			break
	assert_eq(clamps.size(), 4, "one more for two of them")
	assert_eq(stages.keys(), [0, 1, 2])
	assert_eq(r.told, ["come", "crab", "half", "last", "beaten"])
	assert_eq((r.building.inventories[7] as Inventory).count("pearl_lamp"), SalvorSync.THANKS.pearl_lamp)
	assert_eq(r.prizes, [[false, false]])
	assert_true(Accessories.all().has(SalvorSync.KEEPSAKE))
	assert_eq(JSON.parse_string(JSON.stringify(r.salvor.to_save())), {"beaten": true})
	assert_eq(r.tides.goals_at(DeepPlaces.spot(SEED, 0)), {}, "nothing is left to do")
	# He can be called back, and leaves when they do.
	assert_eq(r.tides.handle_use(1, "harbour"), "")
	for b: Node3D in r.bodies.values():
		b.global_position = Vector3(0, 60, 0)
	for i in 900:
		r.sync.step(DT)
	assert_false(r.salvor.is_on())
	assert_eq(r.told[-1], "left")
	_free(r)


func test_in_a_peaceful_world_he_sees_that_somebody_lives_there() -> void:
	var r := _rig()
	r.level[0] = "peaceful"
	r.tides.rang = true
	assert_eq(r.tides.handle_use(1, "harbour"), "")
	assert_true(r.salvor.beaten and not r.salvor.is_on())
	assert_eq(r.told, ["peace"])
	_free(r)


func test_guests_hear_of_the_waves_in_the_sea() -> void:
	var s := CombatSync.new()
	for i: int in [CombatSync.STORM, CombatSync.EYE, CombatSync.DEEP, CombatSync.SALVAGE]:
		s.receive_waves(i, 0, 4, 3)
		assert_eq(s.waves.get("spire"), i)
	s.free()


func test_older_saves_have_not_met_him_and_nonsense_is_not_taken() -> void:
	var r: Dictionary = WorldSave.migrate({"format_version": 58, "world_seed": SEED})
	assert_true(r.ok)
	assert_eq((r.envelope as Dictionary).salvor, {})
	var s := SalvorSync.new()
	for bad: Variant in [null, 3, {"beaten": "yes"}, []]:
		s.load_saved(bad)
		assert_false(s.beaten)
	s.free()


## Somebody who plays about as well as a person: they see a blow coming most of the time, and strike while it is open. How long it takes,
## and what it costs, beside the Stormwright, whom the family called just right.
func test_he_is_about_as_hard_as_the_stormwright() -> void:
	var cost := {}
	for kind: String in [GaleWalker.KIND, CRAB]:
		var hearts := 0.0
		var seconds := 0.0
		for round_no in 4:
			for stage in 3:
				var f := _fight()
				f.rng.seed = 11 + round_no * 7 + stage
				var rng := RandomNumberGenerator.new()
				rng.seed = 5 + round_no
				var w: CrystalFight.Foe = f.foes[f.rise(kind, Vector3(0, 0, -9))]
				NightGlass.enter(w, stage)
				var me := Vector3.ZERO
				var ready := false
				var was := ""
				var blow := 0.0
				for i in 6000:
					if w.act != was:
						was = w.act
						ready = rng.randf() < 0.7
					var off := CrystalFight._flat(me - w.pos)
					var out := off.normalized() if off.length() > 0.1 else Vector3.RIGHT
					var go := Vector3.ZERO
					if w.act in ["rest", "reel"] or w.act == "swallow" and ready:
						go = -out if off.length() > 3.2 else Vector3.ZERO
					elif ready and w.act in ["aim", "go", "hook"]:
						go = out.cross(Vector3.UP)
					elif ready or off.length() < 6.0:
						go = out
					me += go * 5.5 * DT
					if kind == CRAB and w.act == "whirl":
						me += Salvor.swirl(w.pos, w.act_t, me, 1.0) * DT
						me.y = 0.0
					blow -= DT
					if blow <= 0.0 and off.length() < 4.6 and (w.act in ["rest", "reel", "swallow"]):
						blow = 0.7
						f.swing(1, me + Vector3(0, 1.6, 0), -out, true)
					f.step(DT, {1: me}, {1: -out})
					for h: Array in f.hits:
						hearts += h[3] * 0.5
					f.hits.clear()
					f.events.clear()
					for g: CrystalFight.Foe in f.foes.values():
						if g != w and g.kind != Salvor.KEG:
							f.foes.erase(g.id)  # (he alone)
					seconds += DT
					if not f.foes.has(w.id):
						break
		cost[kind] = [hearts / 4.0, seconds / 4.0]
	print("    stormwright %.1f hearts %.0f s, salvor %.1f hearts %.0f s" % (cost[GaleWalker.KIND] + cost[CRAB]))
	assert_true(cost[CRAB][0] > cost[GaleWalker.KIND][0] * 0.6 and cost[CRAB][0] < cost[GaleWalker.KIND][0] * 1.7, "hearts: %s" % cost)
	assert_true(cost[CRAB][1] < cost[GaleWalker.KIND][1] * 1.7, "seconds: %s" % cost)
