extends "res://tests/base_test.gd"
## S22-2: the host's side of fighting on Lightspire (CombatSync): waves while a spire wakes, packs in the dark, weapons, and what is sent.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345


class Rig:
	var spires := LightspireSync.new()
	var sync := CombatSync.new()
	var building := BuildingController.new()
	var bodies: Dictionary = {}
	var sent: Array = []
	var hurts: Array = []
	var level: Array = ["normal"]
	var out: Dictionary = {}


func _rig() -> Rig:
	T.use_version(T.VERSION)
	Lightspire.light([])
	var r := Rig.new()
	var registry := ItemRegistry.load_file()
	host.add_child(r.building)
	r.building.setup(SEED, registry, Inventory.new(registry))
	r.building.inventories[7] = Inventory.new(registry)
	for peer: int in [1, 7]:
		r.bodies[peer] = Node3D.new()
		host.add_child(r.bodies[peer])
		(r.bodies[peer] as Node3D).global_position = Vector3(Lightspire.sites(SEED)[1].heart) + Vector3(2, 0, 2)
	host.add_child(r.spires)
	host.add_child(r.sync)
	r.spires.set_process(false)
	r.sync.set_process(false)
	r.spires.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	r.spires.player_for = func(p: int) -> Node3D: return r.bodies.get(p)
	r.spires.setup(r.building, SEED, 1)
	r.sync.bodies = func() -> Dictionary: return r.bodies
	r.sync.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.sync.hurt = func(peer: int, points: int) -> void: r.hurts.append([peer, points])
	r.sync.level = func() -> String: return r.level[0]
	r.sync.out_of_it = func(p: int) -> bool: return r.out.has(p)
	r.sync.setup(r.building, SEED, r.spires, 1)
	r.sync.rng.seed = 3
	return r


func _run(r: Rig, seconds: float, each: Callable = Callable()) -> void:
	for i in ceili(seconds / 0.05):
		r.sync.step(0.05)
		if each.is_valid():
			each.call()


func test_a_spire_burns_once_its_waves_are_beaten() -> void:
	var r := _rig()
	r.building.inventories[7].add("light_shard", 8)
	assert_eq(r.spires.handle_kindle(7, 1), "")
	assert_true(r.spires.held and r.sync.waves.of == 3)
	r.spires._process(30.0)
	assert_false(Lightspire.lit.has(1), "it waits")
	var most: Array = [0]
	var seen: Dictionary = {}
	_run(r, 60.0, func() -> void:
		r.hurts.clear()
		most[0] = maxi(most[0], r.sync.fight.foes.size())
		if not r.sync.waves.is_empty():
			seen[r.sync.waves.wave] = true
		for f: CrystalFight.Foe in r.sync.fight.foes.values():
			assert_true(r.sync.is_dark(f.pos))
			if f.act_t > 1.0:
				r.sync.fight.hurt(f, 99.0, 7))
	assert_eq(seen.size(), 3)
	assert_true(most[0] >= 1)
	assert_false(r.spires.held)
	assert_true(r.sync.waves.is_empty())
	r.spires._process(6.1)
	assert_true(Lightspire.lit.has(1))
	assert_true(r.building.inventories[7].count("light_shard") >= 10, "what is left of them is for everybody who was there")
	assert_eq(r.building.inventories[7].count("light_shard"), r.building.inventories[1].count("light_shard"))
	Lightspire.light([])


func test_a_spire_nobody_stands_by_falls_asleep_and_nothing_is_lost() -> void:
	var r := _rig()
	r.building.inventories[7].add("light_shard", 8)
	r.spires.handle_kindle(7, 1)
	r.sync.waves.wave = 1
	r.out = {1: true, 7: true}
	_run(r, 12.0)
	assert_eq([r.spires.waking, r.spires.held, r.sync.waves], [-1, false, {}])
	assert_eq(r.building.inventories[7].count("light_shard"), 8)
	assert_true(r.sync.fight.foes.is_empty())
	r.out.clear()
	assert_eq(r.spires.handle_kindle(7, 1), "")
	assert_eq(r.sync.waves.wave, 1, "it goes on where it was")
	Lightspire.light([])


func test_shards_without_room_wait() -> void:
	var r := _rig()
	r.building.inventories[7].add("light_shard", 8)
	r.spires.handle_kindle(7, 1)
	for i in 200:
		r.building.inventories[7].add("dirt", 64)
	r.spires.fall_asleep()
	assert_eq(r.building.inventories[7].count("light_shard"), 0)
	r.building.inventories[7].remove("dirt", 64)
	r.spires._process(0.1)
	assert_eq(r.building.inventories[7].count("light_shard"), 8)


func test_in_peaceful_they_sleep() -> void:
	var r := _rig()
	r.level[0] = "peaceful"
	r.building.inventories[7].add("light_shard", 8)
	r.spires.handle_kindle(7, 1)
	assert_true(r.sync.waves.is_empty() and not r.spires.held)
	_run(r, 60.0)
	assert_true(r.sync.fight.foes.is_empty() and r.hurts.is_empty())
	r.spires._process(6.1)
	assert_true(Lightspire.lit.has(1))
	Lightspire.light([])


func test_packs_only_where_it_is_dark() -> void:
	var r := _rig()
	(r.bodies[7] as Node3D).global_position = Lightspire.camp_spot(SEED, 0)
	r.bodies[1].global_position = Lightspire.camp_spot(SEED, 0)
	_run(r, 40.0)
	assert_true(r.sync.fight.foes.is_empty(), "never where a spire burns")
	var dark := Vector3(Lightspire.sites(SEED)[2].heart) + Vector3(2, 0, 2)
	r.bodies[7].global_position = dark
	_run(r, 9.0)
	assert_true(r.sync.fight.foes.size() >= 1, "a pack")
	for f: CrystalFight.Foe in r.sync.fight.foes.values():
		assert_true(r.sync.is_dark(f.pos) and f.pos.distance_to(dark) < 32.0)
	Lightspire.light(["l2"])
	r.sync._on_woke(2)
	assert_true(r.sync.fight.foes.is_empty(), "they burst when its spire burns")
	Lightspire.light([])


func test_weapons_are_only_for_those_who_have_them() -> void:
	var r := _rig()
	var foe: CrystalFight.Foe = r.sync.fight.foes[r.sync.fight.rise(CrystalFight.SHARDLING, r.bodies[7].global_position + Vector3(0, 0, -2))]
	foe.act = "rest"
	assert_eq(r.sync.handle_swing(7, Vector3.FORWARD, false), -1)
	assert_false(r.sync.handle_guard(7, true) or r.sync.handle_loose(7, Vector3.FORWARD, 1.0))
	var inv: Inventory = r.building.inventories[7]
	for item: String in LightWeapons.HELD:
		inv.add(item, 1)
	assert_false(r.sync.handle_loose(7, Vector3.FORWARD, 1.0), "no arrows")
	inv.add(LightWeapons.ARROW, 2)
	for bad: Array in [[null, 1.0], [Vector3.ZERO, 1.0], [Vector3(NAN, 0, 0), 1.0], [Vector3.FORWARD, NAN], [Vector3.FORWARD, 1]]:
		assert_false(r.sync.handle_loose(7, bad[0], bad[1]))
	assert_eq(r.sync.handle_swing(7, Vector3.FORWARD, false), 1)
	assert_true(r.sync.handle_loose(7, Vector3.UP, 9.0))
	assert_eq(inv.count(LightWeapons.ARROW), 1)
	assert_true(r.sync.handle_guard(7, true) and r.sync.handle_step(7))
	r.out[7] = true
	assert_eq(r.sync.handle_swing(7, Vector3.FORWARD, false), -1, "not while dazed")


func test_armour_takes_half() -> void:
	var r := _rig()
	r.sync._strike([7, Vector3.FORWARD, CrystalFight.LANCER, 3])
	r.building.inventories[7].add(LightWeapons.ARMOR, 1)
	for i in 4:
		r.sync._strike([7, Vector3.FORWARD, CrystalFight.SHARDLING, 1])
	assert_eq(r.hurts, [[7, 3], [7, 1], [7, 1]])
	assert_eq(r.sent.filter(func(m: Array) -> bool: return m[1] == &"combat_knock").size(), 5)


func test_arrows_stop_at_blocks_and_meet_gloomwisps() -> void:
	var r := _rig()
	var at := Vector3(0.5, float(T.height_at(SEED, 0, 0)) + 2.0, 0.5)
	assert_true(r.sync.wall(at, at + Vector3.UP * 5.0) == null)
	assert_true(r.sync.wall(at, at + Vector3.DOWN * 5.0) is Vector3)
	var shadows := ShadowSync.new()
	var id := shadows.spawn(Vector3(0, 10, -5))
	shadows.rules = ShadowRules.load_file()
	assert_false(shadows.arrow_strikes(Vector3(5, 10, 0), Vector3(5, 10, -9), 7))
	assert_true(shadows.arrow_strikes(Vector3(0, 10, 0), Vector3(0, 10, -9), 7))
	assert_true(shadows.wisps[id].fading > 0.0)
	shadows.free()


func test_what_a_guest_reads() -> void:
	var r := _rig()
	r.sync.is_host = false
	r.sync.fight.rise(CrystalFight.LANCER, Vector3(1, 2, 3))
	r.sync.receive_state(r.sync.fight.state())
	assert_eq(r.sync.shown.size(), 1)
	assert_true(r.sync.danger(Vector3(1, 2, 9)) and not r.sync.danger(Vector3(90, 2, 3)))
	r.sync.receive_state("junk")
	assert_eq(r.sync.shown.size(), 1)
	var heard: Array = []
	r.sync.happened.connect(func(list: Array) -> void: heard.append(list))
	r.sync.receive_events([["rise", 1, Vector3.ZERO]])
	for bad: Variant in [null, [1], [["rise", 1]], [["rise", "1", Vector3.ZERO]], [["rise", 1, Vector3(INF, 0, 0)]]]:
		r.sync.receive_events(bad)
	assert_eq(heard.size(), 1)
	r.sync.receive_waves(2, 0, 3, 4)
	assert_eq(r.sync.goals_at(Vector3(Lightspire.sites(SEED)[2].heart)).title, Strings.t("combat.goal.title"))
	r.sync.receive_waves(99, 0, 3, 4)
	assert_eq(r.sync.waves.spire, 2)
	r.sync.receive_waves(-1, 0, 0, 0)
	assert_true(r.sync.waves.is_empty())
	r.spires.is_host = false
	var began: Array = []
	r.spires.gathering.connect(func(i: int) -> void: began.append(i))
	r.spires.receive_state([], 3, -1.0)
	assert_eq([r.spires.held, began], [true, []], "it waits for the fight")
	r.spires.receive_state([], 3, 6.0)
	assert_eq([r.spires.held, began], [false, [3]])


func test_looks_can_be_made() -> void:
	for kind: String in CrystalFight.KINDS:
		var b := CrystalBody.new()
		host.add_child(b)
		b.build(kind)
		for act: String in CrystalFight.ACTS:
			b.show_state({"act": act, "t": 0.4, "pos": Vector3.ZERO, "yaw": 0.0, "whole": 0.5}, 0.016, false)
	for item: String in LightWeapons.HELD:
		var h := HeldTool.new()
		host.add_child(h)
		h.show_word(item)
		assert_eq([h.item, h.get_child_count()], [item, 1])
	CombatSfx.warm()
	for kind in CombatSfx.KINDS:
		assert_true(CombatSfx.pick(kind).data.size() > 1000, kind)
	var f := PersonFigure.new()
	host.add_child(f)
	f.build(PlayerLook.colors(PlayerLook.for_id("x")))
	f.arm(true)
	f.stance = "guard"
	f._process(0.1)
	f.stance = "draw"
	f._process(0.1)
	f.arm(false)
