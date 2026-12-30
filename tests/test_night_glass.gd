extends "res://tests/base_test.gd"
## S22-5: the great spire: wardens and the Nightglass (CrystalFight, NightGlass), and the host's side of it (CombatSync).

const DT := 0.05
const GLASS := NightGlass.KIND


func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(_at: Vector3, _r: int) -> float: return 0.0
	return f


func _one(f: CrystalFight, kind: String, far: float, stage := 0) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(kind, Vector3(0, 0, -far))]
	if kind == GLASS:
		NightGlass.enter(foe, stage)
	foe.act = "stalk"
	foe.wait = 99.0
	foe.face = Vector3.BACK
	foe.prey = 1
	f.events.clear()
	return foe


func _run(f: CrystalFight, seconds: float, people: Dictionary = {1: Vector3.ZERO}, look: Vector3 = Vector3.FORWARD) -> void:
	for i in ceili(seconds / DT):
		f.step(DT, people, {1: look, 2: look})


func _heard(f: CrystalFight, what: String) -> int:
	return f.events.filter(func(e: Array) -> bool: return e[0] == what).size()


func test_a_warden_is_open_only_from_behind_and_after_its_blow() -> void:
	var f := _fight()
	var w := _one(f, CrystalFight.WARDEN, 3.0)
	var full := w.hp
	f._blow(w, 5.0, Vector3.ZERO, 1, true)
	assert_eq(w.hp, full, "nothing from in front")
	assert_eq(_heard(f, "glance"), 1)
	f._blow(w, 5.0, Vector3(0, 1, -6), 2, false)
	assert_near(w.hp, full - 5.0, 0.001, "a friend has its back")
	w.act = "rest"
	f._blow(w, 5.0, Vector3.ZERO, 1, false)
	assert_near(w.hp, full - 10.0, 0.001, "its wall is down")


func test_a_shield_in_time_throws_a_warden_open() -> void:
	var f := _fight()
	var w := _one(f, CrystalFight.WARDEN, 2.5)
	f._do(w, "go")
	f.guard(1, true)
	_run(f, 0.4)
	assert_eq(w.act, "reel")
	assert_eq(f.hits.size(), 0)


func test_its_shell_turns_blows_until_it_is_open() -> void:
	var f := _fight()
	var g := _one(f, GLASS, 4.0)
	for act: String in ["stalk", "aim", "go", "jump", "rain"]:
		g.act = act
		var before := g.hp
		f._blow(g, 10.0, Vector3.ZERO, 1, false)
		assert_near(before - g.hp, 10.0 * NightGlass.SHELL, 0.001, act)
	for act: String in ["rest", "drink", "reel"]:
		g.act = act
		var before := g.hp
		f._blow(g, 10.0, Vector3.ZERO, 1, false)
		assert_near(before - g.hp, 15.0 if act == "reel" else 10.0, 0.001, act)


func test_a_leap_shows_where_and_strikes_only_in_its_ring() -> void:
	for stands: Array in [[Vector3(0, 0, 0), 1], [Vector3(NightGlass.RING + 0.5, 0, 0), 0]]:
		var f := _fight()
		var g := _one(f, GLASS, 9.0)
		NightGlass.begin(f, g, "jump", Vector3.ZERO)
		assert_eq([f.events[-1][0], f.events[-1][2]], ["jump", Vector3.ZERO])
		_run(f, 0.6)
		assert_eq(f.hits.size(), 0)
		_run(f, 1.0, {1: stands[0]})
		assert_eq(f.hits.size(), stands[1])
		assert_eq([g.act, g.pos, _heard(f, "land")], ["rest", Vector3.ZERO, 1])


func test_a_charge_that_misses_leaves_it_open() -> void:
	var f := _fight()
	var g := _one(f, GLASS, 9.0)
	NightGlass.begin(f, g, "aim", Vector3.ZERO)
	_run(f, 1.2)
	_run(f, 1.4, {1: Vector3(7, 0, 0)})
	assert_eq(g.act, "reel")
	assert_eq(f.hits.size(), 0)


func test_glass_rains_where_they_stood() -> void:
	var f := _fight()
	var g := _one(f, GLASS, 9.0, 1)
	NightGlass.begin(f, g, "rain", Vector3.ZERO)
	_run(f, NightGlass.RAIN + NightGlass.FALL)
	assert_true(_heard(f, "mark") >= 4 and _heard(f, "burst") >= 4)
	assert_true(f.hits.size() >= 4 and f.hits.all(func(h: Array) -> bool: return h[2] == "rain"), "who stands still is struck")
	f.hits.clear()
	NightGlass.begin(f, g, "rain", Vector3.ZERO)
	for i in 90:
		f.step(DT, {1: Vector3(i * DT * 5.0, 0, 0)}, {1: Vector3.FORWARD})
	assert_eq(f.hits.size(), 0, "who keeps moving is not")


func test_drinking_heals_it_unless_it_chokes() -> void:
	var f := _fight()
	var g := _one(f, GLASS, 5.0, 2)
	g.hp = g.full * 0.5
	NightGlass.begin(f, g, "drink", Vector3.ZERO)
	_run(f, NightGlass.DRINK + 0.1)
	assert_true(g.hp > g.full * 0.6 and _heard(f, "pulse") == 1 and f.hits.size() == 1)
	var before := g.hp
	NightGlass.begin(f, g, "drink", Vector3.ZERO)
	_run(f, 1.0)
	f.hurt(g, NightGlass.choke(f), 1)
	_run(f, 0.1)
	assert_eq([g.act, _heard(f, "spill")], ["reel", 1])
	assert_true(g.hp < before)


func test_a_quick_step_and_a_shield_hold_against_a_blast() -> void:
	var f := _fight()
	f.sidestep(1)
	f.guard(2, true)
	f.blast(null, Vector3(0, 0, -1), 5.0, 3.0, {1: Vector3.ZERO, 2: Vector3.ZERO, 3: Vector3(0, 9, 0)}, {})
	assert_eq(f.hits.size(), 0)
	assert_true(f.hands_of(2).power < 1.0)


func test_each_stage_is_harder_and_only_the_last_shatters() -> void:
	var f := _fight()
	var hp: Array[float] = []
	for k in NightGlass.STAGES:
		f.events.clear()
		var g := _one(f, GLASS, 5.0, k)
		hp.append(g.full)
		f.hurt(g, 9999.0, 1)
		assert_eq([_heard(f, "crack"), _heard(f, "shatter")], [0, 1] if k == NightGlass.STAGES - 1 else [1, 0])
	assert_true(hp[0] < hp[1] and hp[1] < hp[2])
	f.crowd = 4
	assert_true(_one(f, GLASS, 5.0).full > hp[0] * 2.0, "stronger for four")
	for k in CrystalFight.GREAT_WAVES:
		for n in range(1, 7):
			var w := CrystalFight.great_wave(k, n)
			assert_eq(w.count(GLASS), 1 if k > 0 else 0)
			assert_true(w.size() > 0 and w.size() <= CrystalFight.MOST)
	assert_true(CrystalFight.great_wave(0, 1).has(CrystalFight.WARDEN))


func test_whatever_it_does_it_stays_in_its_place_and_goes_on() -> void:
	var did := {}
	for s in 4:
		var f := _fight()
		f.rng.seed = s
		f.stay = true
		f.allowed = func(at: Vector3) -> bool: return Vector2(at.x, at.z).length() < 24.0
		var g := _one(f, GLASS, 8.0, 2)
		g.wait = 0.0
		for i in 2400:
			g.hp = maxf(g.hp, g.full * 0.3) if i < 1200 else minf(g.hp, g.full * 0.6)
			f.step(DT, {1: Vector3(sin(i * 0.02) * 30.0, 0, cos(i * 0.013) * 30.0)}, {1: Vector3.FORWARD})
			did[g.act] = true
			assert_true(Vector2(g.pos.x, g.pos.z).length() < 24.5 and g.pos.is_finite())
			f.hits.clear()
			f.events.clear()
		_run(f, 20.0, {})
		assert_true(f.foes.has(g.id), "it waits though nobody is there")
	for act: String in ["stalk", "aim", "go", "jump", "rest", "rain", "drink"]:
		assert_true(did.has(act), act)


# --- The host ---------------------------------------------------------------------------------------

const SEED := 12345


func test_the_great_spire_from_the_shards_to_the_light() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	Lightspire.light([1, 2, 3])
	var registry := ItemRegistry.load_file()
	var b := BuildingController.new()
	host.add_child(b)
	b.setup(SEED, registry, Inventory.new(registry))
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(Lightspire.sites(SEED)[Lightspire.GREAT].heart) + Vector3(2, 0, 2)
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	host.add_child(spires)
	host.add_child(sync)
	spires.set_process(false)
	sync.set_process(false)
	spires.player_for = func(_p: int) -> Node3D: return body
	spires.setup(b, SEED, 1)
	sync.bodies = func() -> Dictionary: return {1: body}
	sync.level = func() -> String: return "normal"
	var prizes: Array = []
	sync.prize.connect(func(circlet: bool, full: bool) -> void: prizes.append([circlet, full]))
	sync.setup(b, SEED, spires, 1)
	var inv: Inventory = b.inventories[1]
	inv.add("light_shard", 8)
	assert_eq(spires.handle_kindle(1, Lightspire.GREAT), "great", "one round it is dark")
	Lightspire.light([1, 2, 3, 4])
	assert_eq(spires.goals_at(body.global_position).lines.size(), 3)
	assert_eq(spires.handle_kindle(1, Lightspire.GREAT), "")
	assert_eq(sync.waves.of, CrystalFight.GREAT_WAVES)
	var stages := {}
	for i in 2400:
		sync.step(DT)
		for f: CrystalFight.Foe in sync.fight.foes.values():
			assert_true(sync.is_dark(f.pos))
			if f.kind == GLASS:
				stages[f.stage] = true
			if f.act_t > 1.2:
				sync.fight.hurt(f, 999.0, 1)
		if sync.waves.is_empty():
			break
	assert_eq(stages.size(), NightGlass.STAGES)
	assert_eq(prizes, [[false, false]])
	assert_true(inv.count("light_shard") >= 24 and inv.count("skystone") == 4)
	spires._process(6.1)
	assert_true(Lightspire.lit.has(Lightspire.GREAT))
	assert_eq(spires.goals_at(body.global_position), {})
	# Glintfawns live there now, and did not before.
	var living := WildSpawner.by_biome(PetSpecies.load_all())
	var c := Lightspire.center(SEED)
	var now := WildSpawner.spots_near(SEED, Vector3(c.x, 30, c.y), 150.0, living).filter(func(s: Dictionary) -> bool: return s.species == "glintfawn")
	assert_true(now.size() >= 2, str(now.size()))
	Lightspire.light([])
	assert_true(WildSpawner.spots_near(SEED, Vector3(c.x, 30, c.y), 150.0, living).all(func(s: Dictionary) -> bool: return s.species != "glintfawn"))
	for n: Node in [sync, spires, body, b]:
		n.free()


func test_the_bodies_can_do_everything() -> void:
	for kind: String in [CrystalFight.WARDEN, GLASS]:
		var b := CrystalBody.new()
		b.build(kind)
		host.add_child(b)
		for act: String in CrystalFight.ACTS:
			for i in 6:
				b.show_state({"kind": kind, "act": act, "t": i * 0.2, "pos": Vector3.ZERO, "yaw": 0.0, "whole": 0.4}, 0.05, i == 0)
			assert_true(b.global_transform.is_finite(), act)
		b.free()
	assert_true(Accessories.all().has(CombatSync.KEEPSAKE))
