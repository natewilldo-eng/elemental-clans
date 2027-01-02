extends "res://tests/base_test.gd"
## S23-2: the Storm Isles (StormIsles), and the winds that carry people between them (StormWinds).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345


func _fresh() -> void:
	T.use_version(T.VERSION)
	Lightspire.light([0, 1, 2, 3, 4, 5])


func _at(p: Vector3) -> int:
	return T.block_at(SEED, floori(p.x), floori(p.y), floori(p.z))


func test_the_isles_hang_apart_from_each_other_and_over_every_mountain() -> void:
	_fresh()
	for world_seed: int in [SEED, 777, -5]:
		var all := StormIsles.isles(world_seed)
		assert_eq(all.size(), 6)
		assert_eq(all[5].at, Vector2i(StormIsles.center(world_seed).round()), "the Eye in the middle")
		for a: Dictionary in all:
			assert_eq(StormIsles.at(world_seed, a.at.x, a.at.y).id, a.id)
			var y := StormIsles.surface(world_seed, a, a.at.x, a.at.y)
			assert_true(T.block_at(world_seed, a.at.x, y, a.at.y) != T.AIR)
			assert_eq(T.block_at(world_seed, a.at.x, StormIsles.LEVEL - 34, a.at.y), T.AIR, "open air under it")
			for b: Dictionary in all:
				if a.id < b.id:
					var gap := Vector2(a.at).distance_to(b.at) - float(a.radius) * float(a.long) - float(b.radius) * float(b.long)
					assert_true(gap > 25.0, "isles %d and %d: %f" % [a.id, b.id, gap])


func test_no_ground_is_changed() -> void:
	_fresh()
	var c := Vector2i(StormIsles.center(SEED))
	for i in 60:
		var x := c.x - 240 + i * 8
		var z := c.y + (i * 37) % 200 - 100
		T.use_version(14)
		var was := T.column_at(SEED, x, z)
		var h := T.height_at(SEED, x, z)
		var low := range(h - 3, h + 40).map(func(y: int) -> int: return T.block_in_column(was, x, y, z))
		T.use_version(15)
		var now := T.column_at(SEED, x, z)
		assert_eq(T.height_at(SEED, x, z), h)
		assert_eq(range(h - 3, h + 40).map(func(y: int) -> int: return T.block_in_column(now, x, y, z)), low)
	_fresh()


func test_the_runway_is_level_and_free() -> void:
	_fresh()
	var one: Dictionary = StormIsles.isles(SEED)[StormIsles.LANDING]
	for a in range(-37, 38):
		for b in range(-4, 5):
			var c := StormIsles.spot(one, a, b)
			assert_true(T.block_at(SEED, c.x, one.level, c.y) != T.AIR, "ground at %d, %d" % [a, b])
			for h in range(1, 5):
				assert_eq(T.block_at(SEED, c.x, int(one.level) + h, c.y), T.AIR, "nothing in the way at %d, %d" % [a, b])


func test_a_plane_lands_there_and_starts_again() -> void:
	_fresh()
	var one: Dictionary = StormIsles.isles(SEED)[StormIsles.LANDING]
	var known := {}
	var m := PlaneMotion.new(PlaneMotion.load_rules(), func(c: Vector3i) -> int:
		if not known.has(c):
			known[c] = T.block_at(SEED, c.x, c.y, c.z)
		return known[c])
	m.wind = func(at: Vector3) -> Vector3: return StormIsles.push(SEED, at, true)
	var way := StormIsles.way(SEED)
	m.place(Vector3(one.at.x - way.x * 85.0, float(one.level) + 9.0, one.at.y - way.y * 85.0), atan2(-way.x, -way.y))
	m.in_air = true
	m.manned = true
	m.speed = m.rules.num("slow")
	for i in 900:
		var off := Vector2(m.pos.x, m.pos.z).distance_to(one.at)
		m.climb = -1.0 if m.in_air and off < 58.0 else 0.0
		m.step(1.0 / 60.0, -1.0 if off < 70.0 else 0.0, 0.0, not m.in_air, [])
	assert_false(m.in_air, str(m.pos))
	assert_true(m.at_rest())
	assert_near(m.pos.y, float(one.level) + 1.0, 0.1)
	assert_true(absf(StormIsles.local(one, m.pos.x, m.pos.z).y) < 5.0, "still on the runway")
	m.place(Vector3(one.at.x + way.x * 34.0, float(one.level) + 1.0, one.at.y + way.y * 34.0), atan2(way.x, way.y))
	m.climb = 1.0
	for i in 240:
		m.step(1.0 / 60.0, 1.0, 0.0, false, [])
	assert_true(m.in_air and m.pos.y > float(one.level) + 8.0, "off again: %s" % m.pos)


func test_the_storm_turns_planes_round() -> void:
	_fresh()
	for open: bool in [true, false]:
		var m := PlaneMotion.new(PlaneMotion.load_rules(), func(_c: Vector3i) -> int: return T.AIR)
		m.wind = func(at: Vector3) -> Vector3: return StormIsles.push(SEED, at, open)
		var c := StormIsles.center(SEED)
		m.place(Vector3(c.x + 380.0, 170.0, c.y + 12.0), PI / 2.0)
		m.in_air = true
		m.manned = true
		var least := INF
		for i in 2400:
			m.step(1.0 / 60.0, 1.0, 0.0, false, [])
			least = minf(least, Vector2(m.pos.x, m.pos.z).distance_to(c))
		var wall := StormIsles.WALL if open else StormIsles.SHUT
		assert_true(least > wall - 14.0 and least < wall + 1.0, "as far as the storm and no farther: %f" % least)
		assert_true(Vector2(m.pos.x, m.pos.z).distance_to(c) > wall + 60.0, "and away again")


func test_every_isle_can_be_reached_by_wind_and_left_again() -> void:
	_fresh()
	var lanes := StormIsles.lanes(SEED)
	var seen := {0: true}
	for round_nr in 5:
		for l: Dictionary in lanes:
			if seen.has(l.from) and l.to != StormIsles.HOME:
				seen[l.to] = true
	assert_eq(seen.size(), 6)
	for l: Dictionary in lanes:
		assert_true(lanes.any(func(b: Dictionary) -> bool: return b.from == l.to and b.to == l.from) or l.to == StormIsles.HOME)
		var points: PackedVector3Array = l.points
		for i in points.size():
			assert_true(BlockLibrary.walk_through(_at(points[i])), "nothing in the way of %d to %d" % [l.from, l.to])
			assert_true(l.has("eye") or Vector2(points[i].x, points[i].z).distance_to(StormIsles.center(SEED)) > StormIsles.WALL + 5.0, "clear of the storm")
		if l.to != StormIsles.HOME:
			var end := points[points.size() - 1]
			assert_false(BlockLibrary.walk_through(_at(end + Vector3.DOWN * 0.5)), "firm ground where it sets you down")
			assert_true(lanes.all(func(b: Dictionary) -> bool: return (b.points[0] as Vector3).distance_to(end) > StormWinds.TAKES * 2.0), "and not in the next wind")


# --- The winds ----------------------------------------------------------------------------------

func _winds(p: PlayerController) -> StormWinds:
	var w := StormWinds.new()
	w.me = func() -> PlayerController: return p
	w.setup(SEED, false)
	host.add_child(w)
	w.set_physics_process(false)
	return w


func _player(at: Vector3) -> PlayerController:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.global_position = at
	return p


func test_a_wind_carries_you_to_the_next_isle() -> void:
	_fresh()
	var lane: Dictionary = StormIsles.lanes(SEED)[0]
	var p := _player(lane.points[0] + Vector3(0.5, -1.0, 0.3))
	var w := _winds(p)
	w.step(p, 0.05)
	assert_true(p.riding and p.gliding)
	var seconds := 0.0
	while not w.ride.is_empty() and seconds < 30.0:
		w.step(p, 0.05)
		seconds += 0.05
	assert_true(seconds > 4.0 and seconds < 14.0, "%f s" % seconds)
	assert_false(p.riding or p.gliding)
	assert_near(p.global_position.distance_to(lane.points[lane.points.size() - 1]), 0.0, 0.3)
	w.step(p, 0.05)
	assert_true(w.ride.is_empty(), "it does not take you back at once")
	w.queue_free()
	p.queue_free()


func test_who_falls_is_caught() -> void:
	_fresh()
	for i in 5:
		var one: Dictionary = StormIsles.isles(SEED)[i]
		var p := _player(Vector3(one.at.x + 20.0, float(one.level) - StormWinds.FALLEN - 1.0, one.at.y + 40.0))
		var w := _winds(p)
		var said: Array = []
		w.told.connect(func(what: String) -> void: said.append(what))
		w._isle = one
		w.step(p, 0.05)
		assert_eq(said, ["caught"])
		var seconds := 0.0
		while not w.ride.is_empty() and seconds < 30.0:
			w.step(p, 0.05)
			seconds += 0.05
			if seconds > 0.3:
				assert_true(p.riding or w.ride.is_empty())
		assert_true(seconds < 12.0, "%f s" % seconds)
		var at := p.global_position
		assert_eq(StormIsles.at(SEED, floori(at.x), floori(at.z)).get("id"), i, "back on the same isle")
		assert_true(BlockLibrary.walk_through(_at(at + Vector3.UP * 0.3)) and BlockLibrary.walk_through(_at(at + Vector3.UP * 1.3)), "with room to stand on %d" % i)
		assert_false(BlockLibrary.walk_through(_at(at + Vector3.DOWN * 0.5)), "on firm ground")
		w.queue_free()
		p.queue_free()


func test_a_ride_ends_when_they_are_taken_elsewhere() -> void:
	_fresh()
	var lane: Dictionary = StormIsles.lanes(SEED)[0]
	var p := _player(lane.points[0])
	var w := _winds(p)
	w.step(p, 0.05)
	p.respawn(Vector3(0, 40, 0))
	w.step(p, 0.05)
	assert_true(w.ride.is_empty() and p.global_position == Vector3(0, 40, 0))
	w.queue_free()
	p.queue_free()


func test_home_and_up_again() -> void:
	_fresh()
	var home: Dictionary = StormIsles.lanes(SEED).back()
	assert_eq(home.to, StormIsles.HOME)
	var p := _player(home.points[0])
	var w := _winds(p)
	for i in 400:
		w.step(p, 0.05)
	assert_near(p.global_position.distance_to(Lightspire.camp_spot(SEED, 0)), 0.0, 0.1)
	var up := StormIsles.up_lane(SEED)
	p.global_position = up.points[0]
	w.step(p, 0.05)
	assert_true(w.ride.is_empty(), "only for whoever has been there")
	w.been = func() -> bool: return true
	for i in 400:
		w.step(p, 0.05)
	assert_near(p.global_position.distance_to(StormIsles.camp_spot(SEED)), 0.0, 0.1)
	w.queue_free()
	p.queue_free()


func test_pets_come_along_and_land_softly() -> void:
	_fresh()
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var s := PetSync.new()
	host.add_child(s)
	s.setup(c, Vector3(0, 40, 0), null, 1)
	s.world_seed = SEED
	var p := s._add_wild({"key": "w1_0_0", "pos": Vector3(0, 40, 0), "species": "cat", "coat_roll": 1})
	p.wild = false
	p.leader_id = 1
	var who := _player(StormIsles.camp_spot(SEED))
	var w := _winds(who)
	w.pets = s
	w.bodies = func() -> Dictionary: return {1: who}
	w.bring_pets()
	assert_true(p.body.global_position.distance_to(who.global_position) < 2.0, "it is up there too")
	p.body.landed.emit(90.0)
	assert_eq(p.brain.machine.state, PetStateMachine.State.FOLLOWING, "unhurt")
	p.body.global_position = Vector3(0, 40, 0)
	who.riding = true
	w.bring_pets()
	assert_eq(p.body.global_position, Vector3(0, 40, 0), "in a plane they have their own seats")
	p.body.landed.emit(90.0)
	assert_eq(p.brain.machine.state, PetStateMachine.State.INJURED, "elsewhere a long fall is one")
	w.queue_free()
	who.queue_free()
	s.queue_free()
	c.queue_free()


# --- Older worlds -------------------------------------------------------------------------------

func _older(edit: Vector3i) -> Dictionary:
	T.use_version(14)
	var log := WorldEditLog.new(SEED)
	log.terrain_getter = func(pos: Vector3i) -> int: return T.block_at(SEED, pos.x, pos.y, pos.z)
	assert_true(log.request_edit(1, edit, BlockLibrary.PLANKS).ok)
	return {"envelope": JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log))), "log": log}


func test_an_older_world_is_given_the_isles_unless_somebody_built_there() -> void:
	var save := _older(Vector3i(10, 60, 10))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, save.envelope.terrain_version], [TerrainGenerator.VERSION, TerrainGenerator.VERSION])
	var c := Vector2i(StormIsles.center(SEED))
	save = _older(Vector3i(c.x + 60, StormIsles.LEVEL, c.y))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, int(save.envelope.terrain_version)], [14, 14])
	assert_false(StormIsles.exists())
	assert_eq(StormIsles.at(SEED, c.x, c.y), {})
	save = _older(Vector3i(c.x + 60, 60, c.y))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq(T.version, T.VERSION, "a house on the ground is not in the way")
	_fresh()
