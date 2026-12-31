extends "res://tests/base_test.gd"
## S25-3: the Rimewarden on the top of Hoarfell: the slabs, her lances, the avalanche, the giant of ice (Rimewarden), the host's side of it (RimeSync), and
## the hook in things that are no blocks.

const SEED := 12345
const DT := 0.05
const SHE := Rimewarden.KIND
const GIANT := Rimewarden.GIANT
const FLOOR := 100.0


func _in17(what: Callable) -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(17)
	what.call()
	TerrainGenerator.use_version(was)


func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(at: Vector3, r: int) -> float: return FLOOR if absf(at.y - FLOOR) <= r + 0.5 else NAN
	f.peak = Vector3(0, FLOOR + 13, 0)
	return f


func _slabs(f: CrystalFight) -> void:
	for i in 6:
		f.slabs.append({"at": Vector3.FORWARD.rotated(Vector3.UP, i) * 14.0 + Vector3(0, FLOOR + 6 + i * 2, 0), "how": 0, "t": 0.0})


func _one(f: CrystalFight, kind: String, stage: int, at: Vector3) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(kind, at)]
	Rimewarden.enter(f, foe, stage)
	foe.act = "stalk"
	foe.wait = 99.0
	foe.prey = 1
	f.events.clear()
	return foe


func _go_on(f: CrystalFight, seconds: float, people: Dictionary) -> void:
	var looks := {}
	for peer: int in people:
		looks[peer] = Vector3.FORWARD
	for i in ceili(seconds / DT):
		Rimewarden.tend(f, DT)
		f.step(DT, people, looks)


func _said(f: CrystalFight, what: String) -> int:
	return f.events.filter(func(e: Array) -> bool: return e[0] == what).size()


func _hit(f: CrystalFight) -> Array:
	return f.hits.map(func(h: Array) -> Array: return [h[0], h[2]])


# --- The breaking top -------------------------------------------------------------------------------------

func test_a_struck_slab_warns_falls_and_comes_back() -> void:
	var f := _fight()
	_slabs(f)
	Rimewarden.crack(f, 2)
	assert_eq(f.slabs[2].how, Rimewarden.CRACKING)
	_go_on(f, Rimewarden.CRACKS - 0.2, {})
	assert_eq(f.slabs[2].how, Rimewarden.CRACKING, "there is time to leave it")
	_go_on(f, 0.4, {})
	assert_eq(f.slabs[2].how, Rimewarden.FALLEN)
	Rimewarden.crack(f, 2)
	assert_eq(f.slabs[2].how, Rimewarden.FALLEN)
	_go_on(f, Rimewarden.GONE + 0.2, {})
	assert_eq(f.slabs[2].how, Rimewarden.WHOLE_NOW)


func test_she_cracks_the_slab_one_stands_on_or_hangs_from() -> void:
	for hangs: bool in [false, true]:
		var f := _fight()
		_slabs(f)
		var she := _one(f, SHE, 0, Vector3.ZERO)
		assert_eq(she.pos, f.slabs[she.slab].at, "she stands on one of them")
		var top: Vector3 = f.slabs[1].at
		var me := top - Vector3(3.4, 4, 0) if hangs else top
		if hangs:
			f.hooks[1] = top + Vector3(-3.35, 0, 0)
		she.wait = 0.0
		var cracked := false
		for i in 600:
			_go_on(f, DT, {1: me})
			cracked = cracked or f.slabs[1].how == Rimewarden.CRACKING
		assert_true(cracked, "hangs: %s" % hangs)
		assert_true(_said(f, "leap") > 0, "and leaps about")


func test_a_lance_flies_where_it_was_aimed() -> void:
	for moves: bool in [false, true]:
		var f := _fight()
		_slabs(f)
		var she := _one(f, SHE, 0, Vector3.ZERO)
		var me := she.pos + Vector3(12, -6, 0)
		Rimewarden.begin(f, she, "lance")
		_go_on(f, Rimewarden.LANCE_LOCK + 0.1, {1: me})
		assert_true(_said(f, "points") > 2 and f.hits.is_empty(), "it is shown first")
		if moves:
			me += Vector3(0, 0, 3)
		_go_on(f, 0.5, {1: me})
		assert_eq(_hit(f), [] if moves else [[1, "lance"]])
	var f := _fight()
	_slabs(f)
	f.wall = func(from: Vector3, to: Vector3) -> Variant: return from.lerp(to, 0.2)
	var she := _one(f, SHE, 0, Vector3.ZERO)
	Rimewarden.begin(f, she, "lance")
	_go_on(f, 1.5, {1: she.pos + Vector3(12, -6, 0)})
	assert_eq(_hit(f), [], "something stood between them")


func test_her_slab_can_fall_from_under_her() -> void:
	var f := _fight()
	_slabs(f)
	var she := _one(f, SHE, 0, Vector3.ZERO)
	var was := she.slab
	Rimewarden.crack(f, was)
	_go_on(f, Rimewarden.CRACKS + 1.4, {1: Vector3(5, FLOOR, 0)})
	assert_true(she.slab != was and she.pos == f.slabs[she.slab].at, "she is on another")


# --- The avalanche ------------------------------------------------------------------------------------------

func test_the_avalanche_takes_who_stands_there_and_leaves_who_hangs() -> void:
	var f := _fight()
	var she := _one(f, SHE, 1, Vector3(5, FLOOR, 5))
	she.turns = Rimewarden.TURNS
	she.wait = 0.0
	var people := {1: Vector3(12, FLOOR, 3), 2: Vector3(12, FLOOR + 4.5, 3), 3: Vector3.ZERO}
	var leapt := false
	for i in 60:
		_go_on(f, DT, people)
		leapt = leapt or she.act == "hop"
		if she.act == "surge":
			break
	assert_true(leapt)
	assert_eq(she.act, "surge")
	assert_eq(she.pos, f.peak)
	people[3] = Vector3(0, FLOOR, 0) + she.face * 5.5  # (right behind the beacon)
	_go_on(f, Rimewarden.SURGE_AT, people)
	assert_eq(_hit(f), [], "one sees it come for %.1f seconds" % Rimewarden.SURGE_AT)
	_go_on(f, Rimewarden.SURGE - Rimewarden.SURGE_AT - 0.1, people)
	assert_eq(_hit(f), [[1, "snow"]])
	_go_on(f, 1.2, people)
	assert_eq(she.act, "reel", "it has taken all her strength")
	assert_near(she.pos.y, FLOOR, 0.01)


func test_the_snow_pushes_over_the_edge() -> void:
	var mid := Vector3(0, FLOOR, 0)
	for from: Vector3 in [Vector3(0, 0, 0), Vector3(-15, 0, 4), Vector3(8, 0, -14)]:
		var at := mid + from + Vector3(0, 0, 5) * float(from == Vector3.ZERO)
		var most := 0.0
		for i in ceili(Rimewarden.SURGE / DT):
			var by := Rimewarden.surge(mid, Vector3.RIGHT, i * DT, at)
			at += by * DT
			most = maxf(most, by.length())
		assert_near(most, Rimewarden.SURGE_PUSH, 0.01)
		assert_true(Vector2(at.x, at.z).length() > Hoarfell.EDGES[3], "from %s over the edge, not %s" % [from, at])


# --- The giant ------------------------------------------------------------------------------------------------

func _pull(people: int, seconds: float, gap: float) -> Array:
	var f := _fight()
	f.crowd = people
	var g := _one(f, GIANT, 2, Vector3(0, FLOOR, 0))
	var all := {}
	for i in people:
		all[i + 1] = Vector3(4, FLOOR, 5)
	var off := 0.0
	var t := 0.0
	while t < seconds and g.act != "reel":
		off -= DT
		for p: int in all:
			if off <= 0.0:
				f.hooks[p] = Rimewarden.hand(g.pos, atan2(g.face.x, g.face.z), g.act, g.act_t, p % 2)
		_go_on(f, DT, all)
		if f.hooks.is_empty() and off <= 0.0:
			off = gap
		t += DT
	return [g.act, t, _said(f, "fling"), f, g]


func test_hooks_in_its_hands_pull_it_over() -> void:
	var alone := _pull(1, 20.0, 1.8)
	assert_eq(alone[0], "reel", "alone it can be done too")
	assert_eq(alone[2], 1, "not in one go: it shakes one off")
	for n in [2, 4, 6]:
		var many := _pull(n, 20.0, 1.8)
		assert_eq(many[0], "reel")
		assert_true(many[1] < float(alone[1]) + 0.1, "%d: %.1f s, alone %.1f s" % [n, many[1], alone[1]])
	var f: CrystalFight = alone[3]
	var g: CrystalFight.Foe = alone[4]
	assert_true(_hit(f).has([1, "fling"]), "whoever is shaken off flies")
	assert_true(CrystalFight.middle(g).y < FLOOR + 2.0, "it lies where a blade reaches it")
	var was := g.hp
	f._blow(g, 4.0, g.pos + Vector3(0, 0, 4), 1, true)
	assert_near(was - g.hp, 4.0 * CrystalFight.OPEN, 0.001)
	g.act = "stalk"
	was = g.hp
	f._blow(g, 4.0, g.pos + Vector3(0, 0, 4), 1, true)
	assert_near(was - g.hp, 4.0 * Rimewarden.ICE, 0.001)


func test_it_does_everything_and_shows_it_first() -> void:
	for how: Array in [["slam", Rimewarden.SLAM], ["sweep", Rimewarden.SWEEP], ["breath", Rimewarden.BREATH_AT], ["hurl", Rimewarden.HURLS]]:
		var f := _fight()
		var g := _one(f, GIANT, 2, Vector3(0, FLOOR, 0))
		g.face = Vector3.BACK
		Rimewarden.begin(f, g, how[0])
		g.mark = Vector3(0, FLOOR, 5)
		_go_on(f, float(how[1]) - 0.15, {1: Vector3(0, FLOOR, 5)})
		assert_eq(_hit(f), [], "%s is shown first" % how[0])
		_go_on(f, 2.0, {1: Vector3(0, FLOOR, 5)})
		assert_true(not f.hits.is_empty(), "%s reaches who stays" % how[0])
	var f := _fight()
	_slabs(f)
	var g := _one(f, GIANT, 2, Vector3(0, FLOOR, 0))
	g.wait = 0.0
	var done := {}
	for i in 4000:
		done[g.act] = true
		_go_on(f, DT, {1: Vector3(6, FLOOR, 0).rotated(Vector3.UP, i * 0.01), 2: (f.slabs[1].at as Vector3)})
	for what: String in ["stalk", "slam", "sweep", "breath", "hurl"]:
		assert_true(done.has(what), what)
	assert_eq(_said(f, "call"), 0, "nobody is called while it is whole")
	assert_true(_said(f, "cracks") > 0, "whoever hides on a slab is found")


func test_breath_stops_at_its_edges() -> void:
	var at := Vector3(0, FLOOR, 0)
	assert_true(Rimewarden.breath(at, Vector3.BACK, 2.0, at + Vector3(0, 0, 8)).z > 0.0)
	assert_eq(Rimewarden.breath(at, Vector3.BACK, 0.5, at + Vector3(0, 0, 8)), Vector3.ZERO)
	assert_eq(Rimewarden.breath(at, Vector3.BACK, 2.0, at + Vector3(8, 0, 0)), Vector3.ZERO)
	assert_eq(Rimewarden.breath(at, Vector3.BACK, 2.0, at + Vector3(0, 0, 20)), Vector3.ZERO)


# --- The host's side --------------------------------------------------------------------------------------

class Rig:
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	var frost := FrostSync.new()
	var rime := RimeSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var told: Array = []
	var prizes: Array = []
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
	for n: Node in [r.spires, r.sync, r.frost, r.rime]:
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
	r.sync.frost = r.frost
	r.sync.rime = r.rime
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	r.frost.combat = r.sync
	r.frost.bodies = r.sync.bodies
	r.frost.transport = nothing
	r.frost.setup(r.building, SEED, 1)
	r.rime.combat = r.sync
	r.rime.frost = r.frost
	r.rime.bodies = r.sync.bodies
	r.rime.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.rime.told.connect(func(what: String) -> void: r.told.append(what))
	r.rime.prize.connect(func(mantle: bool, full: bool) -> void: r.prizes.append([mantle, full]))
	r.rime.setup(r.building, SEED, 1)
	for b: Node3D in r.bodies.values():
		b.global_position = FrostTrials.beacon(SEED) + Vector3(2, 0, 0)
	return r


func _ready_beacon(r: Rig) -> void:
	for i in FrostTrials.COUNT:
		r.frost._win(i, false)
	r.frost.ready_now = true


func _free(r: Rig) -> void:
	Hoarfell.calm = false
	for n: Node in r.bodies.values() + [r.spires, r.sync, r.frost, r.rime, r.building]:
		n.queue_free()


func test_slabs_hang_in_free_air_within_reach_of_each_other() -> void:
	_in17(func() -> void:
		var spots := Rimewarden.slab_spots(SEED)
		assert_eq(spots.size(), Rimewarden.SLABS)
		for i in spots.size():
			var at := spots[i]
			for dx in range(-3, 4):
				for dz in range(-3, 4):
					for dy in range(-4, 4):
						var c := Vector3i((at + Vector3(dx, dy, dz)).floor())
						assert_false(Grapple.stops(TerrainGenerator.block_at(SEED, c.x, c.y, c.z)), "slab %d is free at %s" % [i, c])
			for f: Vector3i in Hoarfell.fires(SEED):
				assert_true(Vector2(at.x - f.x, at.z - f.z).length() > 6.0 or f.y < Hoarfell.TOP - 10, "not over the camp")
			if i > 0:
				assert_true(at.distance_to(spots[i - 1]) < Grapple.REACH - 8.0)
		assert_true(spots[0].y < Hoarfell.TOP + 8.0, "the first from the ground"))


func test_the_whole_fight_from_the_beacon_to_the_light() -> void:
	_in17(func() -> void:
		var r := _rig()
		var top := FrostTrials.beacon(SEED)
		assert_eq(r.rime.handle_use(1), "not_yet")
		assert_eq(r.rime.goals_at(top), {})
		_ready_beacon(r)
		assert_eq(r.rime.use_now(), "call")
		assert_true(r.rime.goals_at(top).has("title"))
		(r.bodies[7] as Node3D).global_position = top + Vector3(30, 0, 0)
		assert_eq(r.rime.handle_use(7), "too_far")
		(r.bodies[7] as Node3D).global_position = top + Vector3(0, 0, 2)
		assert_eq(r.rime.handle_use(7), "")
		assert_true(r.rime.is_on() and r.rime.soft(1))
		assert_eq(r.rime.handle_use(1), "busy")
		var stages := {}
		var slabs := 0
		for i in 9000:
			r.rime._process(DT)
			r.sync.step(DT)
			r.sync.shown = CrystalFight.read_state(r.sync.fight.state())
			slabs = maxi(slabs, r.rime.slabs.size())
			for f: CrystalFight.Foe in r.sync.fight.foes.values():
				if CrystalFight.is_great(f.kind):
					stages[f.stage] = f.kind
				assert_true(r.rime.goals_at(f.pos).has("title"), "says what to do")
				if f.act in ["stalk", "lurk"]:
					r.sync.fight.hurt(f, 999.0, 1)
			if r.rime.beaten:
				break
		assert_eq(slabs, Rimewarden.SLABS)
		assert_eq(stages, {0: SHE, 1: SHE, 2: GIANT})
		assert_eq(r.told, ["come", "snow", "giant", "beaten"])
		assert_eq(r.rime.slabs.size(), 0, "they come down")
		assert_true(r.rime.soft(1), "whoever still falls lands softly")
		assert_eq((r.building.inventories[7] as Inventory).count("skystone"), RimeSync.THANKS.skystone)
		assert_true(r.prizes.size() == 1 and Accessories.all().has(RimeSync.KEEPSAKE))
		# The beacon is lit, and the mountain is at peace.
		assert_false(Hoarfell.calm)
		var wild := FrostTrials.spot(SEED, 1)
		assert_eq(r.rime.use_now(), "light")
		assert_eq(r.rime.handle_use(1), "")
		assert_true(r.rime.lit and Hoarfell.calm and r.told[-1] == "lit")
		assert_false(r.frost.is_wild(wild))
		assert_eq(r.frost.wind_at(FrostTrials.winches(SEED)[0] + Vector3(2, 0, 2)), Vector3.ZERO)
		assert_true(r.sent.has([7, &"rime_now", [true, true]]))
		assert_eq(JSON.parse_string(JSON.stringify(r.rime.to_save())), {"beaten": true, "lit": true})
		# She can be called back, and stays the winner if they all go. The light burns on.
		assert_eq(r.rime.handle_use(1), "")
		for b: Node3D in r.bodies.values():
			b.global_position = Vector3(0, 60, 0)
		for i in 900:
			r.rime._process(DT)
			r.sync.step(DT)
		assert_false(r.rime.is_on())
		assert_eq(r.told[-1], "left")
		assert_true(r.rime.lit)
		_free(r))


func test_in_a_peaceful_world_she_lets_herself_be_talked_round() -> void:
	_in17(func() -> void:
		var r := _rig()
		_ready_beacon(r)
		r.level[0] = "peaceful"
		assert_eq(r.rime.handle_use(1), "")
		assert_true(r.rime.beaten and not r.rime.is_on() and not r.rime.lit)
		assert_eq(r.rime.handle_use(1), "")
		assert_true(r.rime.lit)
		assert_eq(r.told, ["peace", "lit"])
		_free(r))


func test_older_saves_have_not_met_her_and_nonsense_is_not_taken() -> void:
	var m: Dictionary = WorldSave.migrate({"format_version": 62, "world_seed": SEED})
	assert_true(m.ok)
	assert_eq((m.envelope as Dictionary).rime, {})
	var s := RimeSync.new()
	for bad: Variant in [null, 3, {"beaten": "yes"}, [], {"lit": true}, {"beaten": 1, "lit": true}]:
		s.load_saved(bad)
		assert_false(s.beaten or s.lit, str(bad))
	s.spots.assign([Vector3.ZERO, Vector3.ONE])
	for bad: Variant in [null, 3, [1], [0, 5], [0, -1], [0, "a"], [0, 1, 0]]:
		s.receive_slabs(bad)
		assert_eq(s.slabs, [] as Array[int], str(bad))
	s.receive_slabs([0, 2])
	assert_eq(s.slabs, [0, 2] as Array[int])
	s.rime_told({"a": 1})
	s.rime_prize("x", 3)
	var c := CombatSync.new()
	c.receive_waves(CombatSync.RIME, 1, 3, 1)
	assert_eq(c.waves.get("spire"), CombatSync.RIME, "guests hear of it")
	c.free()
	s.free()


# --- The hook ----------------------------------------------------------------------------------------------

func test_a_hook_holds_in_slabs_and_hands_until_they_are_gone() -> void:
	_in17(func() -> void:
		var r := _rig()
		_ready_beacon(r)
		var eye := FrostTrials.beacon(SEED) + Vector3(9, 1.6, 0)
		assert_eq(r.rime.hold_for(eye, Vector3.UP), {}, "nothing is there before she comes")
		r.rime.begin()
		r.rime._process(DT)
		var top := r.rime.spots[0]
		var way := eye.direction_to(top - Vector3(1.5, 1.0, 0.4))
		var hit := r.rime.hold_for(eye, way)
		assert_true(hit.has("key") and hit.key[0] == "slab" and hit.key[1] == 0)
		var off := (hit.point as Vector3) - top
		assert_near(off.y, 0.0, 0.001)
		assert_true(maxf(absf(off.x), absf(off.z)) > Rimewarden.SLAB.x / 2.0, "it hangs from the rim: %s" % off)
		assert_eq(r.rime.ledge_of(hit.key, (hit.point as Vector3) - Vector3(0, 6, 0)), null, "too far down")
		var onto: Variant = r.rime.ledge_of(hit.key, (hit.point as Vector3) - Vector3(0, 1, 0))
		assert_true(onto is Vector3 and Rimewarden.on_slab(top, onto), "up onto it")
		var falls := r.rime.slabs.duplicate()
		falls[0] = Rimewarden.FALLEN
		r.rime.receive_slabs(falls)
		assert_eq(r.rime.holds_at(hit.key), null, "gone with the slab")
		# a hand of the giant, wherever it goes
		r.sync.shown = {4: {"kind": GIANT, "act": "stalk", "t": 0.0, "pos": eye + Vector3(9, -1.6, 0), "yaw": -PI / 2.0, "whole": 1.0}}
		var hand := Rimewarden.hand(eye + Vector3(9, -1.6, 0), -PI / 2.0, "stalk", 0.0, 1)
		hit = r.rime.hold_for(eye, eye.direction_to(hand + Vector3(0, 0.8, 0)))
		assert_eq(hit.get("key"), ["hand", 4, 1])
		assert_near((hit.point as Vector3).distance_to(hand), 0.0, 0.001)
		r.sync.shown[4].act = "reel"
		assert_eq(r.rime.holds_at(hit.key), null, "it lies: nothing to hang from")
		_free(r))


func test_a_player_hangs_from_a_slab_climbs_it_and_falls_with_it() -> void:
	_in17(func() -> void:
		var r := _rig()
		_ready_beacon(r)
		r.rime.begin()
		r.rime._process(DT)
		var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
		host.add_child(p)
		p.block_at = func(_c: Vector3i) -> int: return TerrainGenerator.AIR
		p.more_holds = r.rime.hold_for
		p.hold_at = r.rime.holds_at
		p.hold_onto = r.rime.ledge_of
		var top := r.rime.spots[0]
		p.global_position = top + Vector3(-9, -7, 0)
		p.head.look_at(top - Vector3(2.5, 0.8, 0))
		p.throw_hook()
		assert_true(p.hook != Vector3.ZERO)
		for i in 40:
			p._on_the_rope(1.0 / 60.0, true)
		assert_true(p.is_holding() and p.hook_key()[0] == "slab")
		assert_true(r.frost != null and p.hook.distance_to(top) < 5.0)
		Input.action_press("jump")
		for i in 240:
			if p.hook == Vector3.ZERO:
				break
			p._on_the_rope(1.0 / 60.0, false)
		Input.action_release("jump")
		assert_true(p.hook == Vector3.ZERO and Rimewarden.on_slab(top, p.global_position), "it stands on it: %s" % (p.global_position - top))
		p.global_position = top + Vector3(-9, -7, 0)
		p.throw_hook()
		for i in 40:
			p._on_the_rope(1.0 / 60.0, true)
		assert_true(p.is_holding())
		var falls := r.rime.slabs.duplicate()
		falls[0] = Rimewarden.FALLEN
		r.rime.receive_slabs(falls)
		p._on_the_rope(1.0 / 60.0, true)
		assert_eq(p.hook, Vector3.ZERO, "and down")
		p.queue_free()
		_free(r))


# --- How hard it is --------------------------------------------------------------------------------------------

## Somebody who sees seven blows in ten coming. Rough, but it says whether a stage is a walk or a wall.
func test_how_hard_it_is() -> void:
	var out: Array = []
	for stage in 3:
		var hearts := 0.0
		var seconds := 0.0
		for round_no in 4:
			var f := _fight()
			_slabs(f)
			f.rng.seed = 11 + round_no * 7 + stage
			var rng := RandomNumberGenerator.new()
			rng.seed = 5 + round_no
			var w := _one(f, GIANT if stage == 2 else SHE, stage, Vector3(0, FLOOR, -9))
			w.wait = 1.0
			var me := Vector3(3, FLOOR, 6)
			var here := -1  # the slab they are on
			var away := 0.0  # seconds until they are where they want to be
			var ready := false
			var was := ""
			var blow := 0.0
			for i in 8000:
				if w.act != was:
					was = w.act
					ready = rng.randf() < 0.7
				var off := CrystalFight._flat(me - w.pos)
				var to := off.normalized() if off.length() > 0.1 else Vector3.RIGHT
				blow -= DT
				away -= DT
				f.hooks.clear()
				if away <= 0.0:
					if stage == 0:
						if here < 0 or f.slabs[here].how != Rimewarden.WHOLE_NOW and ready:
							here = (here + 1) % f.slabs.size()
							me = f.slabs[here].at
							away = 2.0
						elif f.slabs[here].how == Rimewarden.FALLEN:
							here = -1
							me = Vector3(3, FLOOR, 6)
							away = 3.0
						elif w.act == "lance" and ready:
							me = (f.slabs[here].at as Vector3) + Vector3(2.5 * sin(i * 0.05), 0, 0)
						if blow <= 0.0 and here >= 0:  # (arrows)
							blow = 1.6
							f._blow(w, 3.0, me, 1, false)
					elif stage == 1:
						if w.act == "surge":
							me.y = FLOOR + 5.0 if ready and w.act_t > 1.0 else FLOOR
							if not ready and w.act_t > 4.0:
								away = 12.0  # (swept down, and up again)
						else:
							me.y = FLOOR
							me += (to.cross(Vector3.UP) if ready and w.act in ["aim", "go", "lance"] else to if ready and w.act == "nova" else -to if off.length() > 3.0 else Vector3.ZERO) * 5.5 * DT
							if blow <= 0.0 and off.length() < 4.4 and absf(w.pos.y - me.y) < 2.0:
								blow = 0.7
								f._blow(w, 5.0, me, 1, true)
					else:
						if w.act == "reel":
							me += -to * 5.5 * DT if off.length() > 3.0 else Vector3.ZERO
							if blow <= 0.0 and off.length() < 4.6:
								blow = 0.7
								f._blow(w, 5.0, me, 1, true)
						elif ready and w.act in ["sweep", "slam", "breath"]:
							me += to * 5.5 * DT
						elif w.act == "stalk" or not ready:
							if off.length() > 9.0:
								me += -to * 5.5 * DT
							f.hooks[1] = Rimewarden.hand(w.pos, atan2(w.face.x, w.face.z), w.act, w.act_t, 0)
				var there := away <= 0.0 or stage == 0
				Rimewarden.tend(f, DT)
				f.step(DT, {1: me} if there else {}, {1: -to})
				for h: Array in f.hits:
					hearts += h[3] * 0.5
					if h[2] == "fling":
						away = 2.2
				f.hits.clear()
				f.events.clear()
				for g: CrystalFight.Foe in f.foes.values():
					if g != w:
						f.foes.erase(g.id)  # (alone)
				seconds += DT
				if not f.foes.has(w.id):
					break
		out.append([hearts / 4.0, seconds / 4.0])
	print("    slabs %.1f hearts %.0f s, avalanche %.1f hearts %.0f s, giant %.1f hearts %.0f s" % (out[0] + out[1] + out[2]))
	for o: Array in out:
		assert_true(o[0] > 2.0 and o[0] < 25.0, "hearts: %s" % str(out))
		assert_true(o[1] > 15.0 and o[1] < 200.0, "seconds: %s" % str(out))
