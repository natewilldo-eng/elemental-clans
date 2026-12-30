extends "res://tests/base_test.gd"
## S23-4: the Eye of the Storm Isles: the Stormwright in the air (StormKites), in his machine (GaleWalker), the host's side of both
## (WrightSync), the storm that ends (StormSync.calm), and what there is to bring home.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const DT := 0.05
const WALKER := GaleWalker.KIND


# --- In the air ---------------------------------------------------------------------------------------

func _run(f: StormKites, seconds: float, there: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for i in ceili(seconds / DT):
		out.append_array(f.step(DT, there))
	return out


func test_iron_kites_dive_straight_at_where_somebody_was() -> void:
	var f := StormKites.new()
	f.gather(1)
	assert_eq(f.irons.size(), StormKites.IRONS)
	var there := {1: {"pos": Vector3(20, 1, 0), "up": false}}
	assert_true(_run(f, 25.0, there).has(1), "who stands still is reached")
	# Who steps aside once it has turned red is not.
	var g := StormKites.new()
	g.gather(1)
	var caught: Array[int] = []
	var at := Vector3(20, 1, 0)
	var dives := 0
	var was := {}
	for i in 900:
		for k in g.irons.size():
			if g.irons[k].mode == "warn" and g.irons[k].t > StormKites.WARNS * 0.8 and was.get(k) != "gone":
				at = Vector3(-at.z, 1, at.x)  # (far to one side)
				was[k] = "gone"
				dives += 1
			elif g.irons[k].mode == "circle":
				was.erase(k)
		caught.append_array(g.step(DT, {1: {"pos": at, "up": false}}))
	assert_true(dives > 4 and caught.size() <= dives / 3, "%d of %d" % [caught.size(), dives])


func test_flares_bring_the_iron_kites_down_and_then_him() -> void:
	var f := StormKites.new()
	f.gather(1)
	var there := {1: {"pos": Vector3(0, 30, 45), "up": true}}
	_run(f, StormKites.COME + 0.2, there)
	assert_eq(f.act, "fight")
	f._hit(10, {"pos": f.kite, "by": 1})
	assert_eq([f.nerve, f.counts[1]], [1.0, 1], "his iron ones are in the way")
	var seconds := 0.0
	while f.over == "" and seconds < 200.0:
		var mark: Vector3 = f.irons[0].pos if not f.irons.is_empty() else f.kite
		there[1].pos = mark + Vector3(0, 0, 14)
		f.fire(1, there[1].pos, (mark - there[1].pos).normalized())
		_run(f, 0.25, there)
		seconds += 0.25
	assert_eq(f.over, "beaten", "%.0f seconds" % seconds)
	assert_true(f.helped.has(1))
	assert_true(f.kite.distance_to(StormKites.LANDS) < 3.0, "he comes down on the Eye")
	_run(f, 1.0, there)
	assert_true(f.gone)


func test_with_more_people_there_are_more_kites_and_nobody_is_waited_for_for_ever() -> void:
	var f := StormKites.new()
	f.gather(4)
	assert_eq(f.irons.size(), StormKites.IRONS + 3)
	f.leave("left")
	_run(f, 7.0, {})
	assert_true(f.gone and f.over == "left")


func test_the_air_fight_is_sent_and_nonsense_is_not_taken() -> void:
	var f := StormKites.new()
	f.gather(2)
	_run(f, 9.0, {1: {"pos": Vector3(20, 1, 0), "up": false}})
	f.fire(1, Vector3(0, 2, 0), Vector3(0, 1, 0))
	var g := StormKites.new()
	assert_true(g.take(f.state()))
	assert_eq([g.act, g.irons.size(), g.flares.size(), g.kite], [f.act, f.irons.size(), f.flares.size(), f.kite])
	for bad: Variant in [null, [], "x", [1, 2.0], f.state().slice(1)]:
		assert_false(g.take(bad))
	for at: Array in [[0, 77], [5, Vector3(NAN, 0, 0)], [7, [1, 2]], [7, ["a", "b", "c", "d", "e"]], [9, [1]]]:
		var d := f.state()
		d[at[0]] = at[1]
		assert_false(g.take(d), str(at))


# --- On foot --------------------------------------------------------------------------------------------

func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(_at: Vector3, _r: int) -> float: return 0.0
	return f


func _walker(f: CrystalFight, far: float, stage := 0) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(WALKER, Vector3(0, 0, -far))]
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


func test_its_plates_turn_blows_until_it_is_open() -> void:
	var f := _fight()
	var w := _walker(f, 4.0)
	for act: String in ["stalk", "aim", "go", "jump", "gale", "rod", "rest", "reel"]:
		w.act = act
		var before := w.hp
		f._blow(w, 4.0, Vector3.ZERO, 1, false)
		assert_near(before - w.hp, {"rest": 4.0, "reel": 4.0 * CrystalFight.OPEN}.get(act, 4.0 * GaleWalker.PLATES), 0.001, act)


func test_its_gale_blows_away_all_but_who_hold_a_shield() -> void:
	var f := _fight()
	var w := _walker(f, 6.0)
	NightGlass.begin(f, w, "gale", Vector3.ZERO)
	f.guard(2, true)
	_go_on(f, GaleWalker.WINDS_UP - 0.1, {1: Vector3.ZERO, 2: Vector3(1, 0, 0)})
	assert_eq(f.hits.size(), 0, "nothing without a warning")
	_go_on(f, 0.5, {1: Vector3.ZERO, 2: Vector3(1, 0, 0), 3: Vector3(0, 0, 30)})
	assert_eq(f.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "gale"]])
	assert_true(CrystalFight.num("gale", "push") > 10.0)
	assert_eq(w.act, "rest", "and then it is open for a moment")


func test_lightning_beside_it_goes_through_its_rod() -> void:
	var f := _fight()
	var w := _walker(f, 6.0, 1)
	NightGlass.begin(f, w, "rod", Vector3.ZERO)
	assert_false(GaleWalker.struck(f, w, w.pos + Vector3(9, 0, 0)), "too far off")
	assert_true(GaleWalker.struck(f, w, w.pos + Vector3(3, 0, 0)))
	assert_eq(w.act, "reel")
	assert_true(w.hp < w.full)
	assert_false(GaleWalker.struck(f, w, w.pos), "only while its rod is up")
	# With no lightning it lets go what it has gathered.
	NightGlass.begin(f, w, "rod", Vector3.ZERO)
	_go_on(f, GaleWalker.HELD_UP + 0.1)
	assert_eq(f.hits.size(), 1)
	assert_eq(w.act, "stalk")


func test_it_does_everything_and_calls_the_storm_once() -> void:
	var f := _fight()
	var w := _walker(f, 8.0, 2)
	w.wait = 0.0
	var seen := {}
	var called := 0
	for i in 4000:
		_go_on(f, DT, {1: Vector3(sin(i * 0.02) * 6.0, 0, 0)})
		seen[w.act] = true
		w.hp = w.full * 0.4
		called += f.events.filter(func(e: Array) -> bool: return e[0] == "call").size()
		f.events.clear()
	for act: String in ["aim", "go", "jump", "gale", "rod", "rest"]:
		assert_true(seen.has(act), act)
	assert_eq(called, 1)
	assert_true(f.foes.values().any(func(o: CrystalFight.Foe) -> bool: return o.kind == CrystalFight.BOLTLING))
	assert_true(CrystalFight.num(WALKER, "hp") * NightGlass.TOUGHER[0] > CrystalFight.num(NightGlass.KIND, "hp") * NightGlass.TOUGHER[0], "a little tougher than the Nightglass")


func test_a_wind_blade_blows_them_back() -> void:
	var f := _fight()
	var b: CrystalFight.Foe = f.foes[f.rise(CrystalFight.SHARDLING, Vector3(0, 0, -4))]
	var behind: CrystalFight.Foe = f.foes[f.rise(CrystalFight.SHARDLING, Vector3(0, 0, 4))]
	b.act = "aim"
	behind.act = "aim"
	assert_eq(f.gust(Vector3(0, 1.6, 0), Vector3.FORWARD), 1)
	assert_near(b.pos.z, -4.0 - LightWeapons.num("wind", "push"), 0.1)
	assert_eq([b.act, behind.act, behind.pos.z], ["rest", "aim", 4.0])
	var w := _walker(f, 3.0)
	f.gust(Vector3(0, 1.6, 0), Vector3.FORWARD)
	assert_eq([w.act, w.pos.z], ["stalk", -3.0], "the machine is too heavy")


# --- The host's side --------------------------------------------------------------------------------------

class Rig:
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	var storm := StormSync.new()
	var wright := WrightSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var hurts: Array = []
	var told: Array = []
	var prizes: Array = []
	var level: Array = ["normal"]


func _rig() -> Rig:
	T.use_version(T.VERSION)
	Lightspire.light([0, 1, 2, 3, 4, 5])
	var r := Rig.new()
	var registry := ItemRegistry.load_file()
	host.add_child(r.building)
	r.building.setup(SEED, registry, Inventory.new(registry))
	r.building.inventories[7] = Inventory.new(registry)
	for peer: int in [1, 7]:
		r.bodies[peer] = Node3D.new()
		host.add_child(r.bodies[peer])
	for n: Node in [r.spires, r.sync, r.storm, r.wright]:
		host.add_child(n)
		n.set_process(false)
		n.set_physics_process(false)
	var nothing := func(_p: int, _m: StringName, _a: Array) -> void: pass
	r.spires.transport = nothing
	r.spires.setup(r.building, SEED, 1)
	r.sync.bodies = func() -> Dictionary: return r.bodies
	r.sync.transport = nothing
	r.sync.hurt = func(peer: int, points: int) -> void: r.hurts.append([peer, points])
	r.sync.level = func() -> String: return r.level[0]
	r.sync.storm = r.storm
	r.sync.wright = r.wright
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	r.storm.combat = r.sync
	r.storm.wright = r.wright
	r.storm.bodies = r.sync.bodies
	r.storm.transport = nothing
	r.storm.setup(r.building, SEED, 1)
	r.storm.rng.seed = 4
	r.wright.storm = r.storm
	r.wright.combat = r.sync
	r.wright.building = r.building
	r.wright.bodies = r.sync.bodies
	r.wright.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.wright.told.connect(func(what: String) -> void: r.told.append(what))
	r.wright.prize.connect(func(cloak: bool, full: bool) -> void: r.prizes.append([cloak, full]))
	return r


func _free(r: Rig) -> void:
	for n: Node in r.bodies.values() + [r.spires, r.sync, r.storm, r.wright, r.building]:
		n.queue_free()
	Lightspire.light([])
	StormIsles.eye_open = false
	StormIsles.calm_on = {}


func _put(r: Rig, at: Vector3) -> void:
	for b: Node3D in r.bodies.values():
		b.global_position = at


func test_the_eye_opens_when_all_four_towers_turn() -> void:
	var r := _rig()
	var c := StormTowers.eye_ground(SEED)
	assert_true(StormIsles.push(SEED, c + Vector3(20, 3, 0), true) != Vector3.ZERO, "the storm throws everybody back")
	_put(r, StormTowers.engine(SEED))
	assert_eq(r.storm.handle_use(1, "engine"), "shut")
	for i in StormTowers.TOWERS:
		assert_false(StormIsles.eye_open)
		r.storm.wake(i)
	assert_true(StormIsles.eye_open)
	assert_eq(StormIsles.push(SEED, c + Vector3(20, 3, 0), true), Vector3.ZERO)
	var ways := StormIsles.lanes(SEED).filter(func(l: Dictionary) -> bool: return l.has("eye"))
	assert_eq(ways.map(func(l: Dictionary) -> Array: return [l.from, l.to]), [[0, 5], [5, 0]])
	for l: Dictionary in ways:
		for p: Vector3 in l.points:
			var cell := Vector3i(p.floor())
			assert_true(BlockLibrary.walk_through(T.block_at(SEED, cell.x, cell.y, cell.z)), "%s at %s" % [l.from, cell])
	assert_true(StormIsles.on_eye(SEED, StormTowers.engine(SEED)))
	var e := Vector3i(StormTowers.engine(SEED).floor())
	assert_eq([T.block_at(SEED, e.x, e.y - 1, e.z), T.block_at(SEED, e.x, e.y, e.z), T.block_at(SEED, e.x, e.y + 1, e.z)].slice(1), [0, 0])
	assert_true(BlockLibrary.walk_through(T.block_at(SEED, e.x, e.y, e.z)) and not BlockLibrary.walk_through(T.block_at(SEED, e.x, e.y - 1, e.z)))
	_free(r)


func test_the_whole_fight_from_the_lever_to_the_blue_sky() -> void:
	var r := _rig()
	for i in StormTowers.TOWERS:
		r.storm.wake(i)
	_put(r, StormTowers.engine(SEED))
	assert_eq(r.storm.handle_use(7, "engine"), "")
	assert_true(r.wright.is_on(), "on")
	assert_eq(r.storm.handle_use(1, "engine"), "busy")
	assert_true(r.wright.goals_at(StormTowers.engine(SEED)).has("title"))
	for i in 3000:
		var f := r.wright.fight
		if f == null:
			break
		if f.act in ["fight", "chase"] and i % 8 == 0:
			f._hit(100 if not f.irons.is_empty() else 10, {"pos": Vector3.ZERO, "by": 1})
		r.wright.step(DT)
	assert_eq(r.sync.waves.get("spire"), CombatSync.EYE)
	var stages := {}
	for i in 6000:
		r.sync.step(DT)
		for f: CrystalFight.Foe in r.sync.fight.foes.values():
			if f.kind == WALKER:
				stages[f.stage] = true
				assert_true(r.sync.goals_at(StormTowers.engine(SEED)).has("title"), "says what to do")
			if f.act == "stalk":
				r.sync.fight.hurt(f, 999.0, 1)
		if r.storm.calm:
			break
	assert_eq(stages.keys(), [0, 1, 2])
	assert_true(r.storm.calm and StormIsles.calm_on.has(StormIsles.EYE), "calm")
	assert_eq(r.told, ["come", "chase", "sink", "walker", "beaten"])
	assert_eq((r.building.inventories[7] as Inventory).count("storm_glass"), WrightSync.THANKS.storm_glass)
	assert_eq(r.prizes, [[false, false]])
	# It is kept; and he can be called back, and gives up again if they leave.
	assert_eq((JSON.parse_string(JSON.stringify(r.storm.to_save())) as Dictionary).calm, true)
	assert_eq(r.storm.handle_use(1, "engine"), "")
	assert_false(StormIsles.calm_on.has(StormIsles.EYE), "the storm is back while he is")
	assert_eq(r.storm.to_save().calm, true)
	_put(r, Vector3(0, 60, 0))
	for i in 1200:
		if r.wright.fight != null:
			r.wright.step(DT)
	assert_true(r.wright.fight == null, "he gave up")
	assert_true(StormIsles.calm_on.has(StormIsles.EYE))
	_free(r)


func test_in_a_peaceful_world_the_lever_stops_the_storm() -> void:
	var r := _rig()
	r.level[0] = "peaceful"
	for i in StormTowers.TOWERS:
		r.storm.wake(i)
	_put(r, StormTowers.engine(SEED))
	assert_eq(r.storm.handle_use(1, "engine"), "")
	assert_true(r.storm.calm and not r.wright.is_on())
	_free(r)


func test_flares_are_only_taken_from_where_somebody_is() -> void:
	var r := _rig()
	for i in StormTowers.TOWERS:
		r.storm.wake(i)
	var at := StormTowers.engine(SEED)
	_put(r, at)
	assert_false(r.wright.handle_fire(1, at, Vector3.UP), "he is not here")
	r.wright.begin()
	assert_true(r.wright.handle_fire(1, at + Vector3(0, 1.6, 0), Vector3.UP))
	assert_false(r.wright.handle_fire(7, at + Vector3(40, 0, 0), Vector3.UP))
	for bad: Array in [[null, Vector3.UP], [at, 3], [Vector3(NAN, 0, 0), Vector3.UP]]:
		assert_false(r.wright.handle_fire(7, bad[0], bad[1]))
	_free(r)


# --- What there is to bring home --------------------------------------------------------------------------

func test_nimbucks_live_on_the_green_isles_once_it_is_calm() -> void:
	T.use_version(T.VERSION)
	var species := PetSpecies.load_all()
	assert_eq((species.nimbuck as PetSpecies).home_biome, "storm")
	var living := WildSpawner.by_biome(species)
	var one: Dictionary = StormIsles.isles(SEED)[2]
	var at := Vector3(one.at.x, one.level, one.at.y)
	var there := func() -> Array: return WildSpawner.spots_near(SEED, at, 60.0, living).filter(func(s: Dictionary) -> bool: return s.species == "nimbuck")
	StormIsles.calm_on = {}
	assert_eq((there.call() as Array).size(), 0)
	StormIsles.calm_on = {StormIsles.EYE: true}
	var spots: Array = there.call()
	assert_eq(spots.size(), WildSpawner.STORM_SLOTS)
	for s: Dictionary in spots:
		assert_true(WildSpawner.is_valid_key(s.key))
		assert_eq(StormTowers.isle_of(SEED, s.pos), 2)
		assert_true(WildSpawner.has_spot(SEED, s.key, "nimbuck", living))
	StormIsles.calm_on = {}


func test_what_storm_glass_makes() -> void:
	var registry := ItemRegistry.load_file()
	assert_eq([registry.block_id("wind_chimes"), registry.block_id("weather_vane")], [BlockLibrary.WIND_CHIMES, BlockLibrary.WEATHER_VANE])
	assert_true(LightWeapons.is_weapon("wind_blade") and LightWeapons.is_blade("wind_blade") and not LightWeapons.is_blade("light_bow"))
	assert_true(Accessories.all().has(WrightSync.KEEPSAKE))
	var c := BuildingController.new()
	host.add_child(c)
	c.setup(SEED, registry, Inventory.new(registry))
	var chimes := WindChimes.new()
	host.add_child(chimes)
	chimes.set_process(false)
	c.world_edit(Vector3i(3, 60, 3), BlockLibrary.WIND_CHIMES)
	chimes.setup(c)
	c.world_edit(Vector3i(8, 60, 3), BlockLibrary.WIND_CHIMES)
	assert_eq(chimes.cells.size(), 2)
	assert_eq(chimes.nearest(Vector3(9, 60, 3)), Vector3i(8, 60, 3))
	c.world_edit(Vector3i(8, 60, 3), 0)
	assert_eq(chimes.nearest(Vector3(9, 60, 3)), Vector3i(3, 60, 3))
	assert_eq(chimes.nearest(Vector3(90, 60, 3)), null)
	assert_true(WindChimes.tone(2).data.size() > 1000)
	chimes.queue_free()
	c.queue_free()


## The lever stands in the open: once it was inside the tower, where nobody could have pulled it.
func test_one_can_walk_up_to_the_lever() -> void:
	for s: int in [SEED, 777, 2026]:
		var at := StormTowers.engine(s)
		var built := {}
		for x in range(-2, 3):
			for z in range(-1, 5):
				var c := Vector3i(at.floor()) + Vector3i(x, 0, z)
				for y in range(0, 3):
					built[Vector2i(x, z)] = built.get(Vector2i(x, z), true) and BlockLibrary.walk_through(TerrainGenerator.block_at(s, c.x, c.y + y, c.z))
		assert_true(built[Vector2i(0, 1)] and built[Vector2i(0, 2)] and built[Vector2i(0, 3)], "free before it in world %d" % s)
		assert_true(at.distance_to(StormTowers.eye_ground(s)) > 7.0, "outside the tower")
