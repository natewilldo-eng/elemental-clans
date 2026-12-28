extends "res://tests/base_test.gd"
## S14-2: the Mist Captain: the rules of the fight (MistShip), and the host bringing him to a lighthouse (ShipSync).

const DT := 0.05
const LAMP := Vector3(100.5, 60.6, 100.5)
const FLOOR := Vector3(100.5, 59.0, 100.5)


func _ship(n := 1) -> MistShip:
	var s := MistShip.new()
	s.begin("k", LAMP, 0.7, n)
	return s


## Players of ordinary skill in the lamp room: the first holds the beam, seeing everything a third of a second late and not quite straight; the
## others swat what comes in, one thing every 1.3 s. Alone, one does both, notices a hand only once it is on the lamp, and meanwhile lets go of the beam.
func _play(s: MistShip, n: int, most: float) -> float:
	var t := 0.0
	var seen: Array = []
	var wait := {}
	var aim := s.beam
	while not s.gone and t < most:
		t += DT
		seen.append([s.ship(), s.balls.duplicate(), s.hands_at.duplicate(), s.act])
		var o: Array = seen[maxi(seen.size() - 7, 0)]
		for peer in range(1, n + 1):
			wait[peer] = float(wait.get(peer, 0.0)) - DT
			if wait[peer] > 0.0:
				continue
			var hand := -1
			for i in MistShip.HANDS:
				if o[2][i] >= (MistShip.ON if n == 1 else MistShip.IN) and (n == 1 or i % (n - 1) == peer - 2):
					hand = i
			for i in MistShip.SHOTS:
				if peer > 1 and s.balls[i].distance_to(LAMP) < 4.0:
					hand = MistShip.HANDS + i
			if hand >= 0 and (peer > 1 or n == 1):
				s.swat(peer, hand, FLOOR + ((s.hands[hand] if hand < MistShip.HANDS else LAMP) - LAMP) * Vector3(0.5, 0, 0.5))
				wait[peer] = 1.3
			elif peer == 1:
				var to: Vector3 = o[0]
				for b: Vector3 in o[1]:
					if b != MistShip.NOWHERE and b.distance_to(LAMP) < 17.0:
						to = b
				var wobble := Vector3(sin(t * 1.9), cos(t * 1.3), sin(t * 2.7)) * 0.1
				aim = aim.slerp((to - LAMP).normalized(), 0.22).normalized()
				s.steer(1, FLOOR, aim + wobble)
		s.step(DT)
	return t


func test_he_takes_the_lamp_where_nobody_does_anything() -> void:
	var s := _ship()
	var t := _play(s, 0, 200.0)
	assert_eq([s.over, s.flame], ["gone", 0.0])
	assert_true(t > 25.0 and t < 90.0, str(t))


func test_players_burn_his_ship_away() -> void:
	for n: int in [1, 2, 4]:
		for hard: float in [0.85, 1.0, 1.2]:
			var s := _ship(n)
			s.hard = hard
			var t := _play(s, n, 300.0)
			print("[ship] %d players, hard %s: %s after %.0f s, flame %.2f, hull %.2f" % [n, hard, s.over, t, s.flame, s.hull])
			assert_eq(s.over, "driven", "%d players, hard %s" % [n, hard])
			assert_true(t > 25.0 and t < 150.0, str(t))
			assert_eq(s.helped.size(), n)


func test_one_at_a_time_holds_the_beam() -> void:
	var s := _ship(2)
	assert_false(s.steer(1, FLOOR + Vector3(0, -12, 0), Vector3.RIGHT), "not from the stair")
	assert_false(s.steer(1, FLOOR, Vector3.ZERO))
	assert_true(s.steer(1, FLOOR + Vector3(4, 0, 0), s.ship() - LAMP))
	assert_false(s.steer(2, FLOOR, Vector3.RIGHT))
	var before := s.beam.angle_to(s.ship() - LAMP)
	s.step(DT)
	assert_near(s.beam.angle_to(s.ship() - LAMP), before - MistShip.BEAM_TURNS * DT, 0.02, "it is a heavy lamp")
	assert_eq(s.lit, false)
	for i in 12:
		s.step(DT)
	assert_eq(s.keeper, 0, "let go")
	assert_true(s.steer(2, FLOOR, s.ship() - LAMP))
	for i in 80:
		s.steer(2, FLOOR, s.ship() - LAMP)
		s.step(DT)
	assert_true(s.lit and s.hull < 1.0 and s.helped == {2: true})


func test_hands_and_balls_of_fog_can_be_swatted() -> void:
	var s := _ship()
	s.hands_at[2] = MistShip.IN
	s.hands[2] = LAMP + Vector3(3, 0, 0)
	s.balls[1] = LAMP + Vector3(0, 0, 3)
	assert_eq(s.aimed_at(FLOOR, Vector3.RIGHT), 2)
	assert_eq(s.aimed_at(FLOOR, Vector3.BACK), MistShip.HANDS + 1)
	assert_eq(s.aimed_at(FLOOR, Vector3.LEFT), -1)
	assert_eq(s.aimed_at(FLOOR + Vector3(0, -15, 0), Vector3.UP), -1)
	assert_false(s.swat(1, 2, FLOOR - Vector3(9, 0, 0)))
	assert_true(s.swat(1, 2, FLOOR))
	assert_true(s.swat(1, MistShip.HANDS + 1, FLOOR))
	for bad: int in [2, MistShip.HANDS + 1, -1, 99]:
		assert_false(s.swat(1, bad, FLOOR), str(bad))
	# Hands on the lamp make it dimmer, and the flame smaller.
	s.hands_at[0] = MistShip.ON
	s.hands[0] = LAMP + Vector3(1, 0, 0)
	assert_near(s.power(), 1.0 - MistShip.HAND_DIMS, 0.001)
	for i in 20:
		s.step(DT)
	assert_near(s.flame, 1.0 - MistShip.HAND_DRAIN, 0.005)


func test_the_state_travels_whole_or_not_at_all() -> void:
	var s := _ship(2)
	_play(s, 2, 20.0)
	var g := MistShip.new()
	assert_true(g.take(bytes_to_var(var_to_bytes(s.state()))))
	assert_eq(g.state(), s.state())
	for bad: Variant in [null, [], [1, 2], s.state().slice(1)]:
		assert_false(g.take(bad))
	for k in s.state().size():
		var d := s.state()
		d[k] = {"x": 1}
		assert_false(g.take(d), "entry %d" % k)
	var d := s.state()
	d[13] = PackedInt32Array([0, 0, 9, 0, 0])
	assert_false(g.take(d))
	assert_eq(g.state(), s.state())


# --- At a lighthouse of the world -----------------------------------------------------------------

func test_he_sails_where_the_land_lies_low() -> void:
	var a := ShipSync.open_side(Vector3i(0, 50, 0), func(x: int, _z: int) -> int: return 10 if x > 10 else 45)
	assert_near(sin(a), 1.0, 0.1)


func test_his_nights() -> void:
	var cell := Vector3i(300, 90, 300)
	var structures := StructureSync.new()
	structures.lamps = {"lh/lamp": {"cell": cell, "lit": true, "kind": "lighthouse"}, "cat/lamp": {"cell": Vector3i(330, 90, 300), "lit": true, "small": true}}
	var s := ShipSync.new()
	s.structures = structures
	s.building = BuildingController.new()
	host.add_child(s.building)
	var reg := ItemRegistry.load_file()
	s.building.setup(12345, reg, Inventory.new(reg))
	var lantern := reg.block_id("lantern")
	s.building.world_edit(cell, lantern)
	var bodies := {}
	for peer: int in [1, 7]:
		bodies[peer] = Node3D.new()
		host.add_child(bodies[peer])
		(bodies[peer] as Node3D).global_position = Vector3(330, 89, 300)
		s.building.inventories[peer] = Inventory.new(reg)
	s.bodies = func() -> Dictionary: return bodies
	var time := [50.9]
	s.now = func() -> float: return time[0]
	s.ship_days = func() -> float: return 3.0
	var sent: Array = []
	s.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(s)
	s.set_physics_process(false)
	var told: Array = []
	s.told.connect(func(what: String) -> void: told.append(what))
	var gifts: Array = []
	s.prize.connect(func(glass: bool, full: bool) -> void: gifts.append([glass, full]))
	s.tick()
	assert_true(s.fight == null, "not on the first night of all")
	time[0] = 52.82
	s.tick()
	s.tick()
	assert_eq(told, ["dusk"])
	time[0] = 52.9
	s.busy = func() -> bool: return true
	s.tick()
	assert_true(s.fight == null)
	s.busy = Callable()
	s.tick()
	assert_eq(told, ["dusk", "out"])
	assert_eq(s.fight.key, "lh/lamp")
	var up := s.fight.lamp - Vector3(0, 1.6, 0)
	assert_eq([s.goals_at(Vector3(330, 70, 300)).lines.size(), s.goals_at(up).lines.size(), s.goals_at(Vector3(900, 70, 300))], [3, 2, {}])
	for peer: int in bodies:
		(bodies[peer] as Node3D).global_position = up
	assert_eq([s.goal(up), s.goal(up + Vector3(0, -20, 0))], [s.fight.ship(), s.fight.lamp])
	assert_false(s.handle_swat(1, 0))
	assert_false(s.handle_steer(99, Vector3.RIGHT))
	var steps := 0
	while s.fight != null and steps < 3000:
		steps += 1
		s.handle_steer(1, s.fight.ship() - s.fight.lamp)
		for i in MistShip.HANDS + MistShip.SHOTS:
			s.handle_swat(7, i)
		s.step(0.1)
	assert_eq(told[-1], "driven")
	assert_eq(gifts, [[true, false]])
	assert_eq([s.building.inventories[1].count(ShipSync.GLASS), s.building.inventories[7].count(ShipSync.GLASS), s.building.inventories[7].count("sea_glass")], [1, 1, 6])
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"ship_prize" and m[0] == 7))
	s.tick()
	assert_true(s.fight == null, "not again tonight")
	# If he wins, the lamp is out, and its lantern somebody's again; he is back the next night. And a guest sees it all.
	time[0] = 55.9
	s.tick()
	steps = 0
	while s.fight != null and steps < 3000:
		steps += 1
		s.step(0.1)
	assert_eq(told[-1], "gone")
	assert_eq(s.building.block_at(cell), TerrainGenerator.AIR)
	assert_eq(s.building.inventories[1].count("lantern") + s.building.inventories[7].count("lantern"), 1)
	assert_near(s.last, 53.9, 0.001)
	structures.lamps["lh/lamp"].lit = false
	assert_false(s.begin(true), "there is no light to take")
	var g := ShipSync.new()
	g.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	g.load_saved({"last": "x"})
	assert_near(g.last, 53.9, 0.001)
	g.is_host = false
	var states := sent.filter(func(m: Array) -> bool: return m[1] == &"ship_state")
	g.receive_state(states[2][2][0])
	g.receive_state([1])
	assert_true(g.fight != null)
	g.receive_state(states[-1][2][0])
	assert_true(g.fight == null)
	g.free()
	s.building.free()
	s.free()
	structures.free()
	for peer: int in bodies:
		(bodies[peer] as Node3D).free()


func test_his_wreck_comes_ashore() -> void:
	TerrainGenerator.version = TerrainGenerator.VERSION
	var light := StructurePlacer.first_lighthouse(12345)
	var began := Time.get_ticks_msec()
	var places := Shipwreck.where(12345, light + Vector3i(0, 20, 0))
	print("[wreck] %d places in %d ms: %s, lighthouse %s" % [places.size(), Time.get_ticks_msec() - began, places, light])
	assert_false(places.is_empty())
	var reg := ItemRegistry.load_file()
	var building := BuildingController.new()
	host.add_child(building)
	building.setup(12345, reg, Inventory.new(reg))
	var structures := StructureSync.new()
	host.add_child(structures)
	structures.building = building
	structures.lamps = {"lh/lamp": {"cell": light + Vector3i(0, 20, 0), "lit": true, "kind": "lighthouse"}}
	var s := ShipSync.new()
	s.structures = structures
	s.building = building
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(light) + Vector3(0, 20, 0)
	s.bodies = func() -> Dictionary: return {1: body, 7: body}
	var sent: Array = []
	s.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(s)
	s.set_physics_process(false)
	building.inventories[1] = Inventory.new(reg)
	s._look_after_wreck()
	assert_eq(s._places_job, -1, "not before he is beaten")
	building.inventories[1].add(ShipSync.GLASS, 1)
	building.world_edit(places[0][0] + Vector3i(3, 5, 3), TerrainGenerator.STONE)
	s._look_after_wreck()
	while not WorkerThreadPool.is_task_completed(s._places_job):
		OS.delay_msec(5)
	s._look_after_wreck()
	assert_true(s.wreck != null)
	assert_true(s.wreck.origin != places[0][0], "not where somebody has built")
	assert_eq(sent, [[7, &"wreck_now", s._wreck_args(true)]])
	var p := s.wreck
	for cell: Vector3i in p.structure.blocks:
		assert_eq(building.block_at(p.origin + cell), int(p.structure.blocks[cell]))
	for cell: Vector3i in p.structure.carve:
		assert_eq(building.block_at(p.origin + cell), TerrainGenerator.AIR)
	for m in p.structure.markers_of("chest") + p.structure.markers_of("note"):
		assert_eq(building.block_at(p.to_world(m.pos)), TerrainGenerator.AIR, m.id)
		assert_false(BlockLibrary.walk_through(building.block_at(p.to_world(m.pos) + Vector3i.DOWN)), m.id)
	s._physics_process(0.0)
	assert_true(structures.spots.has("story/wreck/cabin") and structures.spots.has("story/wreck/log"))
	assert_true(s.wreck_goal(p.center()) != null)
	structures.opened["story/wreck/cabin"] = true
	assert_true(s.wreck_goal(p.center()) == null, "found")
	var again := ShipSync.new()
	again.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	assert_eq([again.wreck.origin, again.wreck.structure.size], [p.origin, p.structure.size])
	var guest := ShipSync.new()
	guest.is_host = false
	guest.structures = structures
	var asked: Array = []
	guest.transport = func(peer: int, m: StringName, _args: Array) -> void: asked.append([peer, m])
	guest._physics_process(0.0)
	guest._physics_process(0.0)
	assert_eq(asked, [[1, &"req_wreck"]], "asks once")
	guest.callv(&"wreck_now", s._wreck_args(false))
	assert_eq(guest.wreck.structure.size, p.structure.size)
	guest.wreck_now("x", 3, null)
	for n: Node in [again, guest, s, structures, building, body]:
		n.free()
