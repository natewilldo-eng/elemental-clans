extends "res://tests/base_test.gd"
## S23-3: waking the wind towers of the Storm Isles (StormTowers, StormSync), and the creatures of the storm (CrystalFight's boltling, squall).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345


class Rig:
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	var storm := StormSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var hurts: Array = []
	var told: Array = []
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
	host.add_child(r.spires)
	host.add_child(r.sync)
	host.add_child(r.storm)
	for n: Node in [r.spires, r.sync, r.storm]:
		n.set_process(false)
	r.spires.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	r.spires.setup(r.building, SEED, 1)
	r.sync.bodies = func() -> Dictionary: return r.bodies
	r.sync.transport = r.spires.transport
	r.sync.hurt = func(peer: int, points: int) -> void: r.hurts.append([peer, points])
	r.sync.level = func() -> String: return r.level[0]
	r.sync.storm = r.storm
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	r.storm.combat = r.sync
	r.storm.bodies = r.sync.bodies
	r.storm.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.storm.told.connect(func(what: String) -> void: r.told.append(what))
	r.storm.setup(r.building, SEED, 1)
	r.storm.rng.seed = 4
	return r


func _free(r: Rig) -> void:
	for n: Node in r.bodies.values() + [r.spires, r.sync, r.storm, r.building]:
		n.queue_free()
	Lightspire.light([])


func _put(r: Rig, at: Vector3) -> void:
	for b: Node3D in r.bodies.values():
		b.global_position = at


func _free_to_stand(at: Vector3) -> bool:
	var c := Vector3i(at.floor())
	return BlockLibrary.walk_through(T.block_at(SEED, c.x, c.y, c.z)) and BlockLibrary.walk_through(T.block_at(SEED, c.x, c.y + 1, c.z)) \
		and not BlockLibrary.walk_through(T.block_at(SEED, c.x, c.y - 1, c.z))


func test_everything_lies_where_one_can_get_at_it() -> void:
	T.use_version(T.VERSION)
	for what: String in ["sail_0", "sail_1", "sail_2", "sail_3", "wheel_0", "wheel_1", "wheel_2", "brake"]:
		var at: Vector3 = StormTowers.thing(SEED, what)
		assert_true(_free_to_stand(at), what)
		assert_eq(StormTowers.isle_of(SEED, at), {"s": 2, "w": 3, "b": 4}[what[0]])
	for bad: String in ["", "sail_4", "sail_-1", "wheel_3", "brakes", "sail_", "wheel_x9"]:
		assert_eq(StormTowers.thing(SEED, bad), null, bad)
	for i in 4:
		for k in i:
			assert_true(StormTowers.sails(SEED)[i].distance_to(StormTowers.sails(SEED)[k]) > 10.0, "the sails lie apart")
	assert_true(StormTowers.rods(SEED).size() >= 3)
	for rod in StormTowers.rods(SEED):
		assert_eq(T.block_at(SEED, floori(rod.x), floori(rod.y) - 1, floori(rod.z)), T.IRON_ORE)
	for world_seed: int in [777, -5]:
		for i in 4:
			assert_true(StormIsles.out_of(world_seed, StormIsles.isles(world_seed)[2], StormTowers.sails(world_seed)[i].x, StormTowers.sails(world_seed)[i].z) < 0.9)


func test_lightning_led_into_every_rod_wakes_the_anvil() -> void:
	var r := _rig()
	var rods := StormTowers.rods(SEED)
	for i in rods.size():
		assert_false(r.storm.turning.has(StormTowers.ANVIL))
		var foot := Vector3(rods[i].x + 1.2, 0, rods[i].z)
		foot.y = StormIsles.surface(SEED, StormIsles.isles(SEED)[1], floori(foot.x), floori(foot.z)) + 1.0
		_put(r, foot)
		var marks: Array = []
		r.storm.marked.connect(func(at: Vector3) -> void: marks.append(at))
		while marks.is_empty():
			r.storm.lighten(0.1)
		assert_true((marks[0] as Vector3).distance_to(foot) < 1.5, "where they stand")
		_put(r, foot + Vector3(0, 0, 60))  # (away)
		for k in 30:
			r.storm.lighten(0.1)
		assert_true(r.storm.rods.has(i))
	assert_true(r.storm.turning.has(StormTowers.ANVIL))
	r.sync.step(0.05)
	assert_eq(r.hurts, [], "nobody stood there any more")
	assert_eq(r.sent.filter(func(m: Array) -> bool: return m[1] == &"storm_now").back()[2][0].turning, [1])
	_free(r)


func test_who_stays_is_struck_and_a_shield_helps() -> void:
	var r := _rig()
	var at := StormTowers.hub(SEED, 1) + Vector3(0, -16.4, 0)
	_put(r, at)
	r.storm.strike(at, r.sync._people(r.bodies))
	r.sync.step(0.05)
	assert_eq(r.hurts, [[1, 2], [7, 2]])
	r.hurts.clear()
	r.sync.fight.guard(1, true)
	r.storm.strike(at, r.sync._people(r.bodies))
	r.sync.step(0.05)
	assert_eq(r.hurts, [[7, 2]])
	r.hurts.clear()
	r.level[0] = "peaceful"
	r.storm.strike(at, r.sync._people(r.bodies))
	r.sync.step(0.05)
	assert_eq(r.hurts, [], "in a peaceful world it is only light")
	_free(r)


func test_the_sails_and_the_wheels() -> void:
	var r := _rig()
	assert_eq(r.storm.handle_use(7, "sail_0"), "too_far")
	assert_eq(r.storm.handle_use(7, 3), "malformed")
	for i in 4:
		_put(r, StormTowers.sails(SEED)[i])
		assert_eq(r.storm.handle_use(7, "sail_%d" % i), "")
		if i < 3:
			assert_eq(r.storm.handle_use(7, "sail_%d" % i), "done")
	assert_eq(r.storm.turning.keys(), [2])
	assert_true((r.building.inventories[7] as Inventory).count("skystone") > 0, "thanks for everybody there")
	# The wheels: too slowly, and then in time.
	for i in 3:
		_put(r, StormTowers.wheels(SEED)[i])
		assert_eq(r.storm.handle_use(7, "wheel_%d" % i), "")
		r.storm._process(StormTowers.RUNS * 0.6)
	assert_false(r.storm.turning.has(3), "the first had stopped")
	for i in 3:
		_put(r, StormTowers.wheels(SEED)[i])
		r.storm.handle_use(7, "wheel_%d" % i)
		r.storm._process(8.0)
	assert_true(r.storm.turning.has(3))
	_free(r)


func test_the_gusts_leave_time_to_walk_and_walls_give_shelter() -> void:
	T.use_version(T.VERSION)
	var calm := 0
	for i in 100:
		calm += 1 if StormTowers.gust(i * 0.05) < 0.02 else 0
	assert_true(calm > 50 and calm < 75, str(calm))
	var solid := func(c: Vector3i) -> bool: return BuildingController.is_solid(T.block_at(SEED, c.x, c.y, c.z))
	for at in StormTowers.wheels(SEED):
		assert_true(StormTowers.in_lee(SEED, at, solid), "a wheel stands behind its wall")
	assert_false(StormTowers.in_lee(SEED, StormTowers.wheels(SEED)[0] + Vector3(0, 12, 0), solid))


func test_the_wreck_is_fought_for() -> void:
	var r := _rig()
	_put(r, StormTowers.brake(SEED) + Vector3(1, 0, 0))
	assert_eq(r.storm.handle_use(1, "brake"), "")
	assert_eq(r.sync.waves.spire, CombatSync.STORM)
	assert_eq(r.storm.handle_use(1, "brake"), "busy")
	var kinds := {}
	for i in 4000:
		r.sync.step(0.05)
		for f: CrystalFight.Foe in r.sync.fight.foes.values():
			kinds[f.kind] = true
			assert_eq(StormTowers.isle_of(SEED, f.pos), 4)
			if f.act == "stalk":
				r.sync.fight.hurt(f, 99.0, 1)
		if r.storm.turning.has(4):
			break
	assert_true(r.storm.turning.has(4), "wave by wave")
	assert_true(kinds.has("boltling") and kinds.has("squall"))
	assert_true(r.sync.waves.is_empty())
	# Left alone it jams again; and in a peaceful world it simply comes loose.
	r.storm.turning.clear()
	r.storm.handle_use(1, "brake")
	_put(r, Vector3(0, 60, 0))
	for i in 300:
		r.sync.step(0.05)
	assert_true(r.sync.waves.is_empty() and not r.storm.turning.has(4))
	r.level[0] = "peaceful"
	_put(r, StormTowers.brake(SEED))
	r.storm.handle_use(1, "brake")
	assert_true(r.storm.turning.has(4))
	_free(r)


func test_where_a_tower_turns_nothing_comes() -> void:
	var r := _rig()
	var at := StormTowers.hub(SEED, 3) + Vector3(0, -16.4, 0)
	assert_true(r.storm.is_wild(at) and r.sync.is_dark(at))
	assert_false(r.storm.is_wild(StormIsles.camp_spot(SEED)), "never at the camp")
	assert_true(r.sync.pack(at, 1) > 0)
	assert_true(r.sync.fight.foes.values().all(func(f: CrystalFight.Foe) -> bool: return f.kind in ["boltling", "squall"]))
	r.storm.wake(3)
	assert_false(r.sync.is_dark(at))
	_free(r)


func test_a_squall_throws_and_blows_go_through_it_while_it_whirls() -> void:
	var fight := CrystalFight.new()
	var id := fight.rise("squall", Vector3.ZERO)
	var f: CrystalFight.Foe = fight.foes[id]
	f.act = "stalk"
	fight.swing(1, Vector3(0, 1.6, 2.0), Vector3(0, -0.2, -1), false)
	assert_near(f.hp, f.full - 2.0 * CrystalFight.GLANCES, 0.01)
	f.act = "rest"
	fight.hands_of(1).swing_wait = 0.0
	fight.swing(1, Vector3(0, 1.6, 2.0), Vector3(0, -0.2, -1), false)
	assert_true(f.hp < f.full - 2.0, "when it slows it can be struck")
	assert_true(CrystalFight.num("squall", "lift") > 6.0)
	var b: CrystalFight.Foe = fight.foes[fight.rise("boltling", Vector3(0, 0, 3))]
	assert_eq(fight._nearest(b, {5: Vector3(0, 0, 8), 6: Vector3(0, 4, 11)}), 6, "it goes for whoever stands highest")


func test_how_things_stand_is_kept_and_sent() -> void:
	var r := _rig()
	r.storm.sails = {1: true}
	r.storm.wake(1)
	var d: Dictionary = JSON.parse_string(JSON.stringify(r.storm.to_save()))
	var other := StormSync.new()
	host.add_child(other)
	other.set_process(false)
	var woke: Array = []
	other.woke.connect(func(i: int) -> void: woke.append(i))
	other.receive(d, false)
	assert_eq([other.turning, other.sails, woke], [{1: true}, {1: true}, []])
	other.receive({"turning": [1, 4, 9, "x"], "rods": [NAN], "sails": 3, "wheels": [1.0]})
	assert_eq([other.turning, other.sails, other.rods, woke], [{1: true, 4: true}, {}, {}, [4]])
	other.receive("nonsense")
	other.queue_free()
	assert_eq(WorldSave.migrate({"format_version": 55, "terrain_version": 14}).envelope.get("storm"), {})
	_free(r)


func test_every_isle_says_what_to_do() -> void:
	var r := _rig()
	for i in 5:
		var one: Dictionary = StormIsles.isles(SEED)[i]
		var g := r.storm.goals_at(Vector3(one.at.x, float(one.level) + 2.0, one.at.y))
		assert_true(g.has("title") and (g.lines as Array).size() > 0, "isle %d" % i)
	assert_eq(r.storm.goals_at(Vector3(0, 40, 0)), {})
	_free(r)
