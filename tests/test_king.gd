extends "res://tests/base_test.gd"
## S14-3: the Hollow King: his halls under the old cities (ThroneHalls), the rules of the fight (HollowKing), and the host running it (KingSync).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const DT := 0.05
const SEED := 12345


func _open_all() -> void:
	T.use_version(T.VERSION)
	Catacombs.close([])
	Mazes.close([])
	Caves.close([])
	ThroneHalls.close([])


func _hall(sd := SEED) -> Dictionary:
	var all := ThroneHalls.near(sd, T.first_ruinwood_center(sd), 500.0)
	return all[0] if not all.is_empty() else {}


# --- His halls ------------------------------------------------------------------------------------

func test_a_stair_leads_from_the_halls_to_his() -> void:
	for sd: int in [SEED, 777]:
		_open_all()
		var p := _hall(sd)
		assert_false(p.is_empty(), "seed %d" % sd)
		var above := Catacombs.by_id(sd, "u" + (p.heart as String).substr(1))
		var gate := {}
		for c: Vector3i in p.gate:
			gate[c] = true
			assert_eq(T.block_at(sd, c.x, c.y, c.z), T.CARVED_STONE)
		for opened: bool in [false, true]:
			var free := func(c: Vector3i) -> bool:
				return opened and gate.has(c) or BlockLibrary.walk_through(T.block_at(sd, c.x, c.y, c.z))
			var seen := {above.entry: true}
			var todo: Array[Vector3i] = [above.entry]
			while not todo.is_empty():
				var c: Vector3i = todo.pop_back()
				for w in BlockLibrary.DIRS:
					for up: int in [0, 1, -1]:
						var n := c + w + Vector3i(0, up, 0)
						if n.y < int(above.level) - 3 and not seen.has(n) and free.call(n) and free.call(n + Vector3i.UP) and not free.call(n + Vector3i.DOWN):
							seen[n] = true
							todo.append(n)
			assert_true(seen.has(Vector3i((p.before as Vector3).floor())), "to the gate, seed %d" % sd)
			assert_eq(seen.has(Vector3i((p.foot as Vector3).floor())), opened)
			for at: Vector3 in HollowKing.MIRRORS + [Vector3(2, 0, -10), Vector3(2, 1, 9)] as Array[Vector3]:
				assert_eq(seen.has(Vector3i(((p.middle as Vector3) + at).floor())), opened, "%s, seed %d" % [at, sd])
		var low: float = (p.box as AABB).position.y
		assert_true(low > -40.0 and (p.box as AABB).end.y <= float(above.floor))
		assert_eq(ThroneHalls.at(sd, p.middle).get("id"), p.id)
		assert_eq(ThroneHalls.at(sd, p.foot).get("id"), p.id)
		assert_true(ThroneHalls.at(sd, Vector3(p.middle.x, above.level + 2, p.middle.z)).is_empty())


func test_the_hall_only_adds_to_the_land_and_is_shut_in() -> void:
	_open_all()
	var p := _hall()
	var m := Vector3i((p.middle as Vector3).floor())
	var n := 0
	for i in 90:
		var x := m.x - 17 + (i * 7) % 35
		var z := m.z - 18 + (i * 11) % 34
		T.use_version(12)
		var was := T.column_at(SEED, x, z)
		T.use_version(13)
		var now := T.column_at(SEED, x, z)
		var mine: Dictionary = p.columns.get(Vector2i(x, z), {})
		assert_eq(now.top, was.top)
		for y in range(-12, int(was.top) + 2):
			var b := T.block_in_column(now, x, y, z)
			assert_eq(b, mine[y] if mine.has(y) else T.block_in_column(was, x, y, z), "%d %d %d" % [x, y, z])
			n += int(mine.has(y))
	assert_true(n > 100)
	for i in HollowKing.GUARDS:  # the rules and the blocks agree about where things stand
		var at := Vector3i(((p.middle as Vector3) + HollowKing.POSTS[i]).floor())
		assert_eq([T.block_at(SEED, at.x, at.y, at.z), T.block_at(SEED, at.x, at.y - 1, at.z)], [T.AIR, T.CARVED_STONE])


func test_an_older_world_is_given_it_except_where_someone_built() -> void:
	_open_all()
	var all := ThroneHalls.near(SEED, T.first_ruinwood_center(SEED), 700.0)
	assert_true(all.size() >= 2)
	var here := Vector3i((all[0].middle as Vector3).floor())
	var dug := Vector3i((all[1].middle as Vector3).floor())
	T.use_version(12)
	var log := WorldEditLog.new(SEED)
	log.terrain_getter = func(pos: Vector3i) -> int: return T.block_at(SEED, pos.x, pos.y, pos.z)
	assert_true(log.request_edit(1, here, T.AIR).ok and log.request_edit(1, here, T.CITY_STONE).ok)
	assert_true(log.request_edit(1, dug, T.AIR).ok)
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	env.erase("closed_thrones")
	env["format_version"] = 45
	var m := WorldSave.migrate(env)
	assert_eq([m.envelope.king, m.envelope.closed_thrones], [{}, []])
	assert_true(WorldSave.use_terrain_of({"envelope": m.envelope, "log": log}))
	assert_eq([T.version, ThroneHalls.closed.keys()], [T.VERSION, [all[0].id]])
	assert_eq(ThroneHalls.by_id(SEED, all[0].id), {})
	assert_false(ThroneHalls.by_id(SEED, all[1].id).is_empty())
	ThroneHalls.close([3, null, "h1_1", "k1_1"])
	assert_eq(ThroneHalls.closed.keys(), ["k1_1"])
	_open_all()


# --- The rules ------------------------------------------------------------------------------------

## Players of ordinary skill: they run, see him a third of a second late, aim a little off, and jump the ring two times out of three.
func _play(k: HollowKing, n: int, most := 240.0, does := true) -> Dictionary:
	var t := 0.0
	var at := {}
	var wait := {}
	for p in range(1, n + 1):
		at[p] = Vector3(-2.0 + p, 0, -7)
		wait[p] = 0.0
	var seen: Array[Vector3] = []
	var hits := {"mace": 0, "wave": 0, "guard": 0}
	while not k.gone and t < most:
		t += DT
		seen.append(k.middle())
		var him := seen[maxi(seen.size() - 7, 0)]
		var taken := {}
		for p: int in at:
			if not does:
				continue
			var here: Vector3 = at[p]
			wait[p] = float(wait[p]) - DT
			here.y = 0.9 if k.wave > 0.0 and absf(Vector2(here.x - k.pos.x, here.z - k.pos.z).length() - k.wave) < 1.2 and (p + int(k.armour * 10.0)) % 3 != 0 else 0.0
			var danger := k.target if k.act in ["walk", "raise"] and k.target >= 0 and k.pos.distance_to(HollowKing.MIRRORS[k.target]) < 3.4 else -1
			var best := -1
			var least := INF
			for i in 4:
				if i == danger or taken.has(i):
					continue
				var far := here.distance_to(HollowKing.MIRRORS[i]) + (0.0 if k.bright[i] else 1.5)
				if far < least:
					least = far
					best = i
			taken[best] = true
			var g := -1
			for i in HollowKing.GUARDS:
				if k.guards_at[i] in [HollowKing.WALK, HollowKing.STONE] and k.guards[i].distance_to(here) < 2.2:
					g = i
			if g >= 0 and wait[p] <= 0.0:
				k.swat(p, g, here)
				wait[p] = 0.8
			var stand: Vector3 = HollowKing.MIRRORS[best] + (HollowKing.MIRRORS[best] - k.pos).normalized() * 1.2
			stand.y = here.y
			if here.distance_to(stand) > 0.8:
				here = here.move_toward(stand, 6.0 * DT)
			if HollowKing.mirror_at(here) == best and wait[p] <= 0.3:
				var wobble := Vector3(sin(t * 1.9 + p), cos(t * 1.3), sin(t * 2.7)) * 0.08
				k.steer(p, here, (him - HollowKing.mirror(best)).normalized() + wobble)
			at[p] = here
		k.step(DT, at)
		for h: Array in k.hits:
			hits[h[2]] += 1
			at[h[0]] = (at[h[0]] as Vector3) + (h[1] as Vector3) * 2.0
		k.hits.clear()
	return {"t": t, "hits": hits}


func test_he_darkens_the_hall_where_nobody_does_anything() -> void:
	var k := HollowKing.new()
	k.begin(1)
	var r := _play(k, 1, 200.0, false)
	assert_eq([k.over, k.bright.has(true)], ["dark", false])
	assert_true(r.t > 20.0 and r.t < 70.0, str(r))


func test_players_break_his_armour() -> void:
	for n: int in [1, 2, 4]:
		for hard: float in [0.85, 1.0, 1.2]:
			var k := HollowKing.new()
			k.hard = hard
			k.begin(n)
			var r := _play(k, n)
			print("[king] %d players, hard %s: %s after %.0f s, armour %.2f, mirrors %d, %s" % [n, hard, k.over, r.t, k.armour, k.bright.count(true), r.hits])
			assert_eq(k.over, "driven", "%d players, hard %s" % [n, hard])
			assert_true(r.t > 25.0 and r.t < 150.0, str(r))
			assert_eq(k.helped.size(), n)


func _walking(at: Vector3, face: float) -> HollowKing:
	var k := HollowKing.new()
	k.begin(1)
	k.act = "walk"
	k.pos = at
	k.face = face
	k._guard_in = 99.0
	return k


func test_his_shield_stops_the_light_from_before_him() -> void:
	var k := _walking(Vector3(0, 0, 3), PI)  # looking at the door
	var one := HollowKing.MIRRORS[0]
	assert_false(k.steer(1, Vector3(0, 0, 0), Vector3.BACK), "nothing to hold there")
	assert_false(k.steer(1, one, Vector3.ZERO))
	assert_true(k.steer(1, one, k.middle() - HollowKing.mirror(0)))
	assert_false(k.steer(2, one, Vector3.BACK), "one at a time")
	k.step(DT, {1: one})
	assert_eq([k.lit, k.armour], [1, 1.0])
	k.face = 0.0  # his back to it
	k.step(DT, {1: one})
	assert_eq(k.lit, 2)
	assert_true(k.armour < 1.0)
	# From two sides he cannot help it, and reels.
	k = _walking(Vector3(0, 0, 0), atan2(-6, -5.5))
	var there := {1: HollowKing.MIRRORS[0], 2: HollowKing.MIRRORS[3]}
	for i in 60:
		k.steer(1, there[1], k.middle() - HollowKing.mirror(0))
		k.steer(2, there[2], k.middle() - HollowKing.mirror(3))
		k.step(DT, there)
		if k.act == "reel":
			break
	assert_eq(k.act, "reel")


func test_his_mace_blinds_a_mirror_and_it_can_be_set_up_again() -> void:
	var k := _walking(Vector3(-4.8, 0, -4), PI)
	k.target = 0
	var there := {1: HollowKing.MIRRORS[0] + Vector3(0, 0, 1), 2: Vector3(8, 0, 8)}
	k.step(DT, there)
	assert_eq(k.act, "raise")
	while k.act == "raise":
		k.step(DT, there)
	assert_eq([k.act, k.bright], ["stuck", [false, true, true, true] as Array[bool]])
	assert_eq(k.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "mace"]])
	for i in 25:
		k.steer(1, there[1], Vector3.BACK)
		k.step(DT, there)
	assert_true(k.bright[0] and k.helped.has(1))


func test_the_ring_is_jumped_over() -> void:
	var k := _walking(Vector3.ZERO, 0.0)
	k.act = "stamp"
	k.act_t = 0.0
	for i in 60:
		k.step(DT, {1: Vector3(5, 0, 0), 2: Vector3(-5, 1.0, 0)})
	assert_eq(k.hits.map(func(h: Array) -> Array: return [h[0], h[2]]), [[1, "wave"]])


func test_light_turns_a_guard_to_stone_and_a_swing_knocks_it_down() -> void:
	var k := _walking(Vector3(9, 0, 9), 0.0)
	k._time = 1.0
	k.guards_at[0] = HollowKing.WALK
	k.guards[0] = Vector3(-6, 0, 0)
	k.bright = [true, false, false, true]
	var one := HollowKing.MIRRORS[0]
	for i in 8:
		k.steer(1, one, k.guards[0] + Vector3(0, 1.1, 0) - HollowKing.mirror(0))
		k.step(DT, {1: one})
	assert_eq(k.guards_at[0], HollowKing.STONE)
	var where := k.guards[0]
	for i in 20:
		k.step(DT, {1: one})
	assert_eq(k.guards[0], where, "it stands still")
	assert_false(k.swat(1, 0, Vector3(9, 0, 9)))
	assert_eq(k.aimed_at(where + Vector3(0, 0, -2), Vector3.BACK), 0)
	assert_true(k.swat(1, 0, where + Vector3(0, 0, -2)))
	assert_eq(k.guards_at[0], HollowKing.DOWN)
	for bad: int in [0, -1, 77]:
		assert_false(k.swat(1, bad, where))
	# One that walks reaches whoever stands still.
	k.guards_at[1] = HollowKing.WALK
	k.guards[1] = Vector3(-6, 0, -1)
	for i in 60:
		k.step(DT, {1: one})
	assert_true(k.hits.any(func(h: Array) -> bool: return h[2] == "guard"))


func test_the_state_travels_whole_or_not_at_all() -> void:
	var k := HollowKing.new()
	k.begin(2)
	_play(k, 2, 20.0)
	var g := HollowKing.new()
	assert_true(g.take(bytes_to_var(var_to_bytes(k.state()))))
	assert_eq(g.state(), k.state())
	for bad: Variant in [null, [], [1, 2], k.state().slice(1)]:
		assert_false(g.take(bad))
	for i in k.state().size():
		var d := k.state()
		d[i] = {"x": 1}
		assert_false(g.take(d), "entry %d" % i)
	assert_eq(g.state(), k.state())


# --- In a world -----------------------------------------------------------------------------------

func test_the_gate_the_fight_and_the_crown() -> void:
	_open_all()
	var p := _hall()
	var s := KingSync.new()
	s.world_seed = SEED
	var reg := ItemRegistry.load_file()
	s.building = BuildingController.new()
	host.add_child(s.building)
	s.building.setup(SEED, reg, Inventory.new(reg))
	s.structures = StructureSync.new()
	var key := "%s/catacomb/lamp" % p.heart
	s.structures.lamps = {key + "0": {"lit": true, "small": true}, key + "1": {"lit": false, "small": true}}
	var bodies := {}
	for peer: int in [1, 7]:
		bodies[peer] = Node3D.new()
		host.add_child(bodies[peer])
		(bodies[peer] as Node3D).global_position = p.before
		s.building.inventories[peer] = Inventory.new(reg)
	s.bodies = func() -> Dictionary: return bodies
	var time := [10.0]
	s.now = func() -> float: return time[0]
	var days := [0.0]
	s.king_days = func() -> float: return days[0]
	var sent: Array = []
	s.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(s)
	s.set_physics_process(false)
	var told: Array = []
	s.told.connect(func(what: String) -> void: told.append(what))
	var went: Array = []
	s.go.connect(func(at: Vector3, _yaw: float) -> void: went.append(at))
	var gifts: Array = []
	s.prize.connect(func(crown: bool, full: bool) -> void: gifts.append([crown, full]))
	s.tick()
	assert_eq([s.is_open(p), s.lamps_of(p), told], [false, Vector2i(1, 2), []])
	assert_eq(s.goals_at(p.before).lines.size(), 1)
	s.structures.lamps[key + "1"].lit = true
	s.tick()
	assert_eq([s.is_open(p), told], [true, ["gate"]])
	assert_true(sent.any(func(m: Array) -> bool: return m[0] == 7 and m[1] == &"king_told"))
	for peer: int in bodies:
		(bodies[peer] as Node3D).global_position = p.middle
	s.tick()
	assert_true(s.fight == null and not s.home, "never in a Peaceful world")
	days[0] = 3.0
	(bodies[1] as Node3D).global_position = p.foot
	(bodies[7] as Node3D).global_position = p.foot
	s.tick()
	assert_true(s.home and s.fight == null, "not before they are well inside")
	assert_eq(s.goal(p.foot), p.foot)
	(bodies[1] as Node3D).global_position = p.middle
	(bodies[7] as Node3D).global_position = p.middle
	s.tick()
	assert_eq([told[-1], s.home, s.fight.players], ["out", false, 2])
	assert_eq(s.goals_at(p.middle).lines.size(), 3)
	assert_false(s.handle_steer(99, Vector3.RIGHT))
	# He wins: they stand outside again, and may come back at once.
	var steps := 0
	while s.fight != null and steps < 3000:
		steps += 1
		s.step(0.1)
	assert_eq(told[-1], "dark")
	assert_true(went.size() == 1 and (went[0] as Vector3).distance_to(p.before) < 2.0)
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"king_out" and m[0] == 7))
	s.tick()
	assert_eq(told[-1], "out")
	# They win.
	(bodies[1] as Node3D).global_position = (p.middle as Vector3) + HollowKing.MIRRORS[0]
	s.fight.armour = 0.001
	s.fight.act = "stuck"
	s.fight.act_t = 0.0
	s.fight.pos = Vector3(-2, 0, -4)
	steps = 0
	while s.fight != null and steps < 400:
		steps += 1
		s.handle_steer(1, s.fight.middle() - HollowKing.mirror(0))
		s.step(0.1)
	assert_eq([told[-1], s.fight, gifts], ["driven", null, [[false, false]]])
	assert_eq([s.building.inventories[1].count("skystone"), s.building.inventories[7].count("skystone")], [4, 0], "only who helped")
	s.tick()
	assert_true(s.fight == null and not s.home, "not again so soon")
	time[0] = 13.0
	(bodies[1] as Node3D).global_position = p.foot
	(bodies[7] as Node3D).global_position = p.foot
	s.tick()
	assert_true(s.home)
	# A guest sees it; and it is remembered.
	var g := KingSync.new()
	g.world_seed = SEED
	g.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	g.load_saved({"last": "x"})
	assert_near(g.last, 10.0, 0.001)
	g.is_host = false
	var states := sent.filter(func(m: Array) -> bool: return m[1] == &"king_state")
	g.receive_state("k9_9x", states[2][2][1])
	assert_true(g.fight == null)
	g.receive_state(states[2][2][0], states[2][2][1])
	g.receive_state(states[2][2][0], [1])
	assert_true(g.fight != null and g.hall.id == p.id)
	g.receive_state(states[-1][2][0], states[-1][2][1])
	assert_true(g.fight == null)
	g.free()
	s.structures.free()
	s.building.free()
	s.free()
	for peer: int in bodies:
		(bodies[peer] as Node3D).free()


func test_the_crown_can_be_worn_and_is_no_prize_for_tasks() -> void:
	assert_eq([Accessories.all()[KingSync.KEEPSAKE].slot, Accessories.prizes().has(KingSync.KEEPSAKE)], ["head", false])
	for what: String in ["gate", "out", "driven", "dark", "left"]:
		assert_true(Strings.has("king.told.%s" % what))
