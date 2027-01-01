extends "res://tests/base_test.gd"
## S27-3: Madam Gilt and her digging machine in the Sink of Sandhallow: the chase, the hunt from below, the great hole (Borer), and the host's side of it (GiltSync).

const SEED := 12345
const DT := 0.05
const KIND := Borer.KIND
const FLOOR := 20.0


func _in18(what: Callable) -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(18)
	what.call()
	TerrainGenerator.use_version(was)


## On flat ground round the origin.
func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(at: Vector3, r: int) -> float: return FLOOR if absf(at.y - FLOOR) <= r + 0.5 else NAN
	f.peak = Vector3(0, FLOOR, 0)
	for i in Borer.COLUMNS:
		f.column_at.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / Borer.COLUMNS) * Borer.COLUMNS_OUT + Vector3(0, FLOOR + 1, 0))
	return f


func _machine(f: CrystalFight, stage: int, at: Vector3) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(KIND, at)]
	Borer.enter(f, foe, stage)
	foe.act = "stalk"
	return foe


func _go_on(f: CrystalFight, seconds: float, people: Dictionary, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		f.step(DT, people, people.keys().reduce(func(d: Dictionary, p: int) -> Dictionary:
			d[p] = Vector3.FORWARD
			return d, {}))
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _said(f: CrystalFight, what: String) -> int:
	return f.events.filter(func(e: Array) -> bool: return e[0] == what).size()


func _lamps(f: CrystalFight) -> Array:
	return f.foes.values().filter(func(g: CrystalFight.Foe) -> bool: return g.kind == Borer.LAMP and g.act != "sink")


func _kegs(f: CrystalFight) -> Array:
	return f.foes.values().filter(func(g: CrystalFight.Foe) -> bool: return g.kind == Borer.POWDER)


# --- The chase ----------------------------------------------------------------------------------

func test_it_races_round_with_three_lamps_and_drops_kegs() -> void:
	var f := _fight()
	var m := _machine(f, 0, Vector3(Borer.ROUND, FLOOR, 0))
	m.drawn = 99.0
	assert_eq(_lamps(f).size(), 3)
	var people := {1: Vector3(0, FLOOR, 0)}
	var turned := 0.0
	var was := atan2(m.pos.z, m.pos.x)
	for i in 400:
		f.step(DT, people, {1: Vector3.FORWARD})
		var now := atan2(m.pos.z, m.pos.x)
		turned += absf(angle_difference(was, now))
		was = now
		assert_true(absf(Vector2(m.pos.x, m.pos.z).length() - Borer.ROUND) < 3.5, "on its track")
		for l: CrystalFight.Foe in _lamps(f):
			assert_true(l.pos.distance_to(m.pos) < 4.5, "the lamps ride along")
	assert_true(turned > TAU, "once round in 20 seconds: %s" % turned)
	assert_true(_said(f, "keg") >= 3, "kegs lie behind it and go off")
	assert_eq(f.hits.size(), 0, "in the middle nobody is hurt")
	var hp := m.hp
	f.swing(1, m.pos + m.face * 2.5 + Vector3(0, 1.6, 0), -m.face, true)
	assert_eq(m.hp, hp, "nothing gets through its plates now")


func test_without_lamps_it_is_blind_and_the_stage_is_over() -> void:
	var f := _fight()
	var m := _machine(f, 0, Vector3(Borer.ROUND, FLOOR, 0))
	for l: CrystalFight.Foe in _lamps(f):
		f.hurt(l, 99.0, 1)
	assert_eq(_lamps(f).size(), 0)
	_go_on(f, 3.0, {1: Vector3.ZERO + Vector3(0, FLOOR, 0)})
	assert_false(f.foes.has(m.id))


func test_it_warns_before_it_charges_and_who_steps_aside_is_missed() -> void:
	for aside: float in [0.0, 6.0]:
		var f := _fight()
		var m := _machine(f, 0, Vector3(Borer.ROUND, FLOOR, 0))
		m.wait = 99.0
		m.drawn = 0.1
		var people := {1: Vector3(0, FLOOR, 0)}
		_go_on(f, 3.0, people, func() -> bool: return m.act == "aim")
		assert_eq(m.act, "aim")
		var t := _go_on(f, 4.0, people, func() -> bool: return m.act == "go")
		assert_true(t >= CrystalFight.num(KIND, "aim") - 2.0 * DT, "it shows first")
		assert_eq(f.hits.size(), 0)
		var side := m.face.cross(Vector3.UP)
		people[1] += side * aside
		_go_on(f, 4.0, people, func() -> bool: return m.act == "stalk")
		assert_eq(f.hits.size(), 1 if aside == 0.0 else 0, "aside %s" % aside)


# --- Kegs ---------------------------------------------------------------------------------------

func test_a_keg_hisses_before_it_goes_off() -> void:
	var f := _fight()
	_machine(f, 2, Vector3(0, FLOOR, 0)).wait = 99.0
	var at := Vector3(14, FLOOR, 0)
	Borer.drop_keg(f, at, Vector3.ZERO)
	var people := {1: at + Vector3(1.5, 0, 0)}
	var t := _go_on(f, 3.0, people, func() -> bool: return _said(f, "keg") > 0)
	assert_true(t >= Borer.HISS - DT and t < 2.0, str(t))
	assert_eq([f.hits.size(), f.hits[0][2]], [1, Borer.POWDER])


func test_a_keg_struck_into_the_jaws_chokes_it() -> void:
	var f := _fight()
	var m := _machine(f, 2, Vector3(0, FLOOR, 0))
	m.act = "swallow"
	m.drawn = 99.0
	var at := Vector3(0, FLOOR, 9)
	var id := Borer.drop_keg(f, at, Vector3.ZERO)
	f.swing(1, at + Vector3(0, 1.6, 2.2), Vector3.FORWARD, false)
	assert_eq(_said(f, "batted"), 1)
	assert_true(f.foes.has(id))
	_go_on(f, 2.0, {1: at + Vector3(0, 0, 6)}, func() -> bool: return m.act == "reel")
	assert_eq(m.act, "reel")
	assert_true(m.hp < m.full)
	var hp := m.hp
	f.hurt(m, 4.0, 1)
	assert_near(m.hp, hp - 4.0, 0.01, "all of it gets through now")


func test_never_more_kegs_than_can_be_watched() -> void:
	var f := _fight()
	_machine(f, 2, Vector3(0, FLOOR, 0)).wait = 99.0
	for i in 20:
		Borer.drop_keg(f, Vector3(i * 0.5 + 8.0, FLOOR, 0), Vector3.ZERO)
	assert_eq(_kegs(f).size(), Borer.KEGS_MOST)


# --- From below ---------------------------------------------------------------------------------

func test_it_hears_who_runs_and_not_who_stands_still() -> void:
	var f := _fight()
	var m := _machine(f, 1, Vector3(0, FLOOR, 0))
	var people := {1: Vector3(-9, FLOOR, 0), 2: Vector3(9, FLOOR, 0)}
	for i in 30:
		people[2] = Vector3(9, FLOOR, 2.0 * sin(i * 0.2))
		f.step(DT, people, {1: Vector3.FORWARD, 2: Vector3.FORWARD})
	assert_eq(m.prey, 2)
	assert_true(m.pos.x > 2.0, "it goes to whoever is loud")
	_go_on(f, 9.0, {1: people[1]}, func() -> bool: return m.prey == 0)
	assert_eq(m.prey, 0, "and loses whoever stands still")


func test_it_shows_bursts_up_and_throws_whoever_stays() -> void:
	var f := _fight()
	var m := _machine(f, 1, Vector3(0, FLOOR, 0))
	f.pillars.clear()
	m.act = "aim"
	m.act_t = 0.0
	var people := {1: Vector3(1, FLOOR, 0), 2: Vector3(Borer.BURSTS + 1.5, FLOOR, 0)}
	var t := _go_on(f, 3.0, people, func() -> bool: return not f.hits.is_empty())
	assert_true(t >= CrystalFight.num(KIND, "burst") - 2.0 * DT)
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "thrown"]])
	assert_true(CrystalFight.num("thrown", "lift") > 18.0, "high")
	_go_on(f, 1.0, people)
	assert_eq(m.act, "rest", "it does not lie open")


func test_what_came_with_it_flees_when_it_breaks() -> void:
	var f := _fight()
	var m := _machine(f, 1, Vector3(0, FLOOR, 0))
	f.rise(SandFoes.DELVER, Vector3(6, FLOOR, 0))
	_go_on(f, 2.0, {1: Vector3(12, FLOOR, 0)})
	f.hurt(m, 999.0, 1)
	_go_on(f, 3.0, {1: Vector3(12, FLOOR, 0)})
	assert_eq(f.foes.size(), 0)


func test_a_column_falls_on_it_and_stands_again_later() -> void:
	var f := _fight()
	var m := _machine(f, 1, Vector3(0, FLOOR, 0))
	m.pos = f.column_at[2] + Vector3(1.0, -1.0, 0)
	m.act = "aim"
	m.act_t = 0.0
	_go_on(f, 3.0, {1: Vector3(0, FLOOR, 0)}, func() -> bool: return m.act == "reel")
	assert_eq(m.act, "reel")
	assert_true(f.pillars[2].down and _said(f, "topples") == 1)
	assert_true(m.hp < m.full)
	assert_eq(f.pillars.filter(func(p: Dictionary) -> bool: return p.down).size(), 1)
	_go_on(f, Borer.GONE + 1.0, {1: Vector3(0, FLOOR, 0)})
	assert_false(f.pillars[2].down)


func test_who_all_stand_still_have_stones_shaken_on_them() -> void:
	var f := _fight()
	_machine(f, 1, Vector3(0, FLOOR, 0))
	_go_on(f, Borer.DEAF + 2.0, {1: Vector3(5, FLOOR, 5), 2: Vector3(-5, FLOOR, 5)}, func() -> bool: return _said(f, "mark") > 0)
	assert_eq([_said(f, "shakes"), _said(f, "mark")], [1, 2])


# --- The great hole -----------------------------------------------------------------------------

func test_the_sand_draws_everybody_in_but_one_can_run_against_it() -> void:
	var mid := Vector3(0, FLOOR, 0)
	assert_eq(Borer.pull(mid, "reel", 1.0, Vector3(5, FLOOR, 0)), Vector3.ZERO)
	assert_eq(Borer.pull(mid, "swallow", 1.0, Vector3(Borer.DRAWS + 1, FLOOR, 0)), Vector3.ZERO)
	for far: float in [3.0, 8.0, 15.0]:
		var by := Borer.pull(mid, "swallow", 1.0, Vector3(far, FLOOR, 0))
		assert_true(by.x < -2.0 and by.length() < PlayerController.WALK_SPEED, "walking is enough, just: %s" % by)
		by = Borer.pull(mid, "surge", 2.0, Vector3(far, FLOOR, 0))
		assert_true(by.length() > PlayerController.WALK_SPEED and by.length() < PlayerController.SPRINT_SPEED, "only who runs gets away: %s" % by)
	assert_eq(Borer.pull(mid, "surge", 0.5, Vector3(8, FLOOR, 0)), Vector3.ZERO, "one breath of warning")


func test_the_jaws_throw_out_whoever_slides_in() -> void:
	var f := _fight()
	var m := _machine(f, 2, Vector3(0, FLOOR, 0))
	m.act = "swallow"
	m.drawn = 99.0
	_go_on(f, 1.0, {1: Vector3(1, FLOOR, 0), 2: Vector3(9, FLOOR, 0)})
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "maw"]], "once, not with every step")


func test_a_fan_on_its_gears_chokes_it_too() -> void:
	var f := _fight()
	var m := _machine(f, 2, Vector3(0, FLOOR, 0))
	m.act = "swallow"
	assert_false(Borer.puff(f, Vector3(Borer.PUFF_NEAR + 1, FLOOR, 0)), "too far off")
	for i in int(Borer.PUFFS):
		assert_eq(m.act, "swallow")
		assert_eq(SandFoes.puff(f, Vector3(5, FLOOR, 0), Vector3(6, FLOOR, 0)), 1)
	assert_eq([m.act, _said(f, "chokes")], ["reel", 1])


func test_whom_it_cannot_reach_it_does_not_wait_for() -> void:
	# It always comes round to what lets it be beaten: kegs.
	var f := _fight()
	var m := _machine(f, 2, Vector3(0, FLOOR, 0))
	var acts := {}
	var thrown := 0
	for i in 1600:
		var was := _kegs(f).size()
		f.step(DT, {1: Vector3(16, FLOOR, 0)}, {1: Vector3.FORWARD})
		thrown += maxi(_kegs(f).size() - was, 0)
		acts[m.act] = true
	assert_true(acts.has("swallow") and acts.has("surge") and acts.has("hurl"), str(acts))
	assert_true(thrown >= 8, str(thrown))


# --- The place ----------------------------------------------------------------------------------

func test_the_sink_is_an_open_bowl_one_can_walk_out_of() -> void:
	_in18(func() -> void:
		for s: int in [12345, 7, 99]:
			var c := Sandhallow.sink(s)
			var mid := Vector2i(c)
			for k in 16:
				var way := Vector2.from_angle(TAU * k / 16.0)
				var was := Sandhallow._high(s, mid)
				for far in range(1, int(Sandhallow.SINK_CLEAR)):
					var p := Vector2i((c + way * far).floor())
					var y := Sandhallow._high(s, p)
					assert_true(absi(y - was) <= 1, "no wall at %s" % p)
					was = y
					for up in range(1, 9):
						assert_eq(TerrainGenerator.block_at(s, p.x, y + up, p.y), 0, "nothing stands in it: seed %d %s" % [s, p])
			for i in Borer.COLUMNS:
				var at := Borer.columns(s)[i]
				assert_true(Vector2(at.x, at.z).distance_to(c) < Sandhallow.SINK_WIDE)
			var gong := GiltSync.gong(s)
			assert_true(TerrainGenerator.block_at(s, floori(gong.x), floori(gong.y) - 1, floori(gong.z)) != 0 and TerrainGenerator.block_at(s, floori(gong.x), floori(gong.y), floori(gong.z)) == 0, "the gong stands on the sand"))


# --- The host's side -----------------------------------------------------------------------------

class Rig:
	var sync := CombatSync.new()
	var spires := LightspireSync.new()
	var dunes := DuneSync.new()
	var gilt := GiltSync.new()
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
	for n: Node in [r.spires, r.sync, r.dunes, r.gilt]:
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
	r.sync.gilt = r.gilt
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	r.dunes.transport = nothing
	r.dunes.bodies = r.sync.bodies
	r.gilt.combat = r.sync
	r.gilt.dunes = r.dunes
	r.gilt.bodies = r.sync.bodies
	r.gilt.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.gilt.told.connect(func(what: String) -> void: r.told.append(what))
	r.gilt.prize.connect(func(goggles: bool, full: bool) -> void: r.prizes.append([goggles, full]))
	r.gilt.setup(r.building, SEED, 1)
	for b: Node3D in r.bodies.values():
		b.global_position = GiltSync.gong(SEED) + Vector3(1, 0, 0)
	return r


func _free(r: Rig) -> void:
	for n: Node in r.bodies.values() + [r.spires, r.sync, r.dunes, r.gilt, r.building]:
		n.queue_free()


func test_the_whole_fight_from_the_gong_to_the_goggles() -> void:
	_in18(func() -> void:
		var r := _rig()
		var gong := GiltSync.gong(SEED)
		assert_eq(r.gilt.handle_use(1), "not_yet", "first the three keys")
		assert_eq([r.gilt.use_now(), r.gilt.goals_at(gong)], ["", {}])
		r.dunes.ready_now = true
		assert_eq(r.gilt.use_now(), "call")
		assert_true(r.gilt.goals_at(gong).has("title"))
		(r.bodies[7] as Node3D).global_position = gong + Vector3(20, 0, 0)
		assert_eq(r.gilt.handle_use(7), "too_far")
		(r.bodies[7] as Node3D).global_position = gong
		assert_eq(r.gilt.handle_use(7), "")
		assert_true(r.gilt.is_on() and r.gilt.soft(1))
		assert_eq(r.gilt.handle_use(1), "busy")
		var stages := {}
		var columns := 0
		for i in 9000:
			r.gilt._process(DT)
			r.sync.step(DT)
			r.sync.shown = CrystalFight.read_state(r.sync.fight.state())
			columns = maxi(columns, r.gilt.up.size())
			for f: CrystalFight.Foe in r.sync.fight.foes.values():
				if f.kind == KIND:
					stages[f.stage] = true
					assert_true(r.gilt.on_sink(f.pos), "it stays in the Sink: %s" % f.pos)
				assert_true(r.gilt.goals_at(Borer.middle(SEED)).has("title"), "says what to do")
				if f.kind == Borer.LAMP and f.alone > 0.0 or f.act in ["swallow", "tunnel", "stalk"] and (f.kind != KIND or f.stage > 0):
					r.sync.fight.hurt(f, 9999.0, 1)
			if r.gilt.beaten:
				break
		assert_eq(columns, Borer.COLUMNS)
		assert_eq(stages.keys(), [0, 1, 2])
		assert_eq(r.told, ["come", "below", "hole", "beaten"])
		assert_eq(r.gilt.up.size(), 0, "the columns sink")
		assert_eq((r.building.inventories[7] as Inventory).count("sun_lamp"), GiltSync.THANKS.sun_lamp)
		assert_true(r.prizes.size() == 1 and Accessories.all().has(GiltSync.KEEPSAKE))
		assert_eq(r.gilt.use_now(), "again")
		assert_true(r.sent.has([7, &"gilt_now", [true]]))
		assert_eq(JSON.parse_string(JSON.stringify(r.gilt.to_save())), {"beaten": true})
		# Called back, and left alone: she goes.
		assert_eq(r.gilt.handle_use(1), "")
		for b: Node3D in r.bodies.values():
			b.global_position = Vector3(0, 60, 0)
		for i in 900:
			r.gilt._process(DT)
			r.sync.step(DT)
		assert_eq([r.gilt.is_on(), r.told[-1], r.gilt.beaten], [false, "left", true])
		_free(r))


func test_in_a_peaceful_world_she_lets_herself_be_talked_round() -> void:
	_in18(func() -> void:
		var r := _rig()
		r.dunes.ready_now = true
		r.level[0] = "peaceful"
		assert_eq(r.gilt.handle_use(1), "")
		assert_true(r.gilt.beaten and not r.gilt.is_on())
		assert_eq(r.told, ["peace"])
		_free(r))


func test_a_hook_holds_in_a_column_until_it_falls() -> void:
	_in18(func() -> void:
		var r := _rig()
		var top := Borer.columns(SEED)[1]
		var eye := top + Vector3(8, 1.0, 0)
		var way := eye.direction_to(top + Vector3(0, 4.0, 0))
		assert_eq(r.gilt.hold_for(eye, way), {})
		r.dunes.ready_now = true
		assert_eq(r.gilt.handle_use(1), "")
		var all: Array[bool] = []
		for i in Borer.COLUMNS:
			all.append(true)
		r.gilt.receive_columns(all)
		var hit := r.gilt.hold_for(eye, way)
		assert_eq([hit.key[0], hit.key[1]], ["column", 1])
		assert_near((hit.point as Vector3).y, top.y + 4.0, 0.4)
		assert_true(r.gilt.holds_at(hit.key) is Vector3)
		all[1] = false
		r.gilt.receive_columns(all)
		assert_eq(r.gilt.holds_at(hit.key), null)
		_free(r))


func test_older_saves_have_not_met_her_and_nonsense_is_not_taken() -> void:
	var m: Dictionary = WorldSave.migrate({"format_version": 64, "world_seed": SEED})
	assert_true(m.ok)
	assert_eq((m.envelope as Dictionary).gilt, {})
	var s := GiltSync.new()
	for bad: Variant in [null, 3, {"beaten": "yes"}, [], {"beaten": 1}]:
		s.load_saved(bad)
		assert_false(s.beaten, str(bad))
	s.spots.assign([Vector3.ZERO, Vector3.ONE])
	for bad: Variant in [null, 3, [true], [1, 0], [true, "a"], [true, true, true]]:
		s.receive_columns(bad)
		assert_eq(s.up, [] as Array[bool], str(bad))
	s.receive_columns([true, false])
	assert_eq(s.up, [true, false] as Array[bool])
	s.gilt_told({"a": 1})
	s.gilt_prize("x", 3)
	var c := CombatSync.new()
	c.receive_waves(CombatSync.GILT, 1, 3, 1)
	assert_eq(c.waves.get("spire"), CombatSync.GILT, "guests hear of it")
	c.free()
	s.free()


func test_it_can_be_seen() -> void:
	_in18(func() -> void:
		var r := _rig()
		var v := GiltView.new()
		host.add_child(v)
		v.setup(r.gilt)
		r.dunes.ready_now = true
		r.gilt.begin()
		for wave in 3:
			r.sync.waves.wave = wave
			var all: Array[bool] = []
			for i in (Borer.COLUMNS if wave > 0 else 0):
				all.append(i != wave)
			r.gilt.receive_columns(all)
			for act: String in ["aim", "go", "swallow", "surge", "reel"]:
				r.sync.shown = {3: {"kind": KIND, "act": act, "t": 0.9, "pos": Borer.middle(SEED), "yaw": 0.4, "whole": 0.5}}
				v._process(0.1)
		v._says("beaten")
		v.queue_free()
		for stage in 3:
			var b := BorerBody.new()
			host.add_child(b)
			b.build(KIND)
			b.stage = stage
			for act: String in ["rise", "stalk", "tunnel", "aim", "go", "rest", "swallow", "surge", "hurl", "reel", "sink"]:
				b.show_state({"kind": KIND, "act": act, "t": 0.4, "pos": Vector3.ZERO, "yaw": 0.0, "whole": 0.5}, 0.05, act == "rise")
			b.queue_free()
		_free(r))
