extends "res://tests/base_test.gd"
## S7-9: the hedge mazes of terrain version 10 (Mazes).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const SEEDS := [12345, 1, 777]


func _begin() -> void:
	T.use_version(T.VERSION)
	Catacombs.close([])
	Mazes.close([])


func _first(world_seed: int = SEED) -> Dictionary:
	return Mazes.near(world_seed, Vector2.ZERO, 1500.0)[0]


## Where one can walk from `from`, up and down one step: cell -> the cell before it.
func _walk(world_seed: int, m: Dictionary, from: Vector3i) -> Dictionary:
	var cols := {}
	var open := func(c: Vector3i) -> bool:
		var v := Vector2i(c.x, c.z)
		if not cols.has(v):
			cols[v] = T.column_at(world_seed, c.x, c.z)
		return BlockLibrary.walk_through(T.block_in_column(cols[v], c.x, c.y, c.z))
	var seen := {from: from}
	var todo: Array[Vector3i] = [from]
	while not todo.is_empty():
		var c: Vector3i = todo.pop_back()
		for w in BlockLibrary.DIRS:
			for up: int in [0, 1, -1]:
				var n := c + w + Vector3i(0, up, 0)
				if (m.columns as Dictionary).has(Vector2i(n.x, n.z)) and not seen.has(n) and open.call(n) and open.call(n + Vector3i.UP) and not open.call(n + Vector3i.DOWN):
					seen[n] = c
					todo.append(n)
	return seen


func test_every_world_has_mazes_that_lead_to_their_middle() -> void:
	_begin()
	for sd: int in SEEDS:
		var all := Mazes.near(sd, Vector2.ZERO, 1500.0)
		assert_true(all.size() >= 3, "%d in seed %d" % [all.size(), sd])
		for m: Dictionary in all.slice(0, 3):
			var reached := _walk(sd, m, m.gate)
			assert_true(reached.has(m.chest), "%s, seed %d" % [m.id, sd])
			var steps := 0
			var at: Vector3i = m.chest
			while reached.has(at) and at != m.gate and steps < 2000:
				at = reached[at]
				steps += 1
			assert_true(steps > 40, "not straight there (%d)" % steps)
			# No other way in: every other edge column is hedge, too high to climb.
			var gaps := 0
			for v: Vector2i in m.columns:
				var d := v - (m.corner as Vector2i)
				if d.x in [0, Mazes.SIZE - 1] or d.y in [0, Mazes.SIZE - 1]:
					var h := T.height_at(sd, v.x, v.y)
					if not range(1, Mazes.HEDGE + 1).all(func(up: int) -> bool: return m.columns[v][h + up] == T.LEAVES):
						gaps += 1
			assert_eq(gaps, 2)
			for one: Dictionary in m.markers:
				assert_eq(T.block_at(sd, one.pos.x, one.pos.y, one.pos.z), T.AIR, str(one.id))
				assert_false(BlockLibrary.walk_through(T.block_at(sd, one.pos.x, one.pos.y - 1, one.pos.z)), str(one.id))


func test_they_only_add_to_the_land_as_it_was() -> void:
	_begin()
	var m := _first()
	T.use_version(10)
	var c: Vector2i = m.center
	for i in 400:
		var x := c.x - 34 + (i * 7) % 69
		var z := c.y - 34 + (i * 13) % 69
		var now := T.column_at(SEED, x, z)
		T.use_version(9)
		var was := T.column_at(SEED, x, z)
		T.use_version(10)
		assert_eq(now.h, was.h)
		var inside: bool = m.columns.has(Vector2i(x, z))
		for y in range(int(was.h) - 6, int(maxi(was.top, now.top)) + 2):
			var a := T.block_in_column(was, x, y, z)
			var b := T.block_in_column(now, x, y, z)
			if a != b:
				assert_true(y > int(was.h), "the ground stays")
				if not inside:
					assert_eq(b, T.AIR, "only the crown of a tree that is gone")
	var far := c + Vector2i(60, 0)
	assert_false(Mazes.occupied(SEED, far.x, far.y))
	assert_true(Mazes.occupied(SEED, c.x, c.y))


func test_the_memory_stones_stay_as_they_were() -> void:
	_begin()
	var now := StonePlacer.stones(SEED, 40)
	T.use_version(9)
	var was := StonePlacer.stones(SEED, 40)
	T.use_version(10)
	assert_true(was.size() > 100)
	assert_eq(now, was)


func test_an_older_world_is_given_them_except_where_someone_built() -> void:
	_begin()
	var all := Mazes.near(SEED, Vector2.ZERO, 1500.0)
	var mine: Dictionary = all[0]
	var other: Dictionary = all[1]
	for from: int in [8, 9]:
		Mazes.close([])
		T.use_version(from)
		assert_eq(Mazes.in_square(SEED, Regions.square_of(mine.center.x, mine.center.y)), {})
		var log := WorldEditLog.new(SEED)
		log.request_edit(1, mine.chest, T.STONE)
		var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
		env.erase("closed_mazes")
		env["format_version"] = 31
		var save := {"envelope": WorldSave.migrate(env).envelope, "log": log}
		assert_eq([save.envelope.format_version, save.envelope.closed_mazes], [WorldSave.FORMAT_VERSION, []])
		assert_true(WorldSave.use_terrain_of(save))
		assert_eq([T.version, int(save.envelope.terrain_version)], [T.VERSION, T.VERSION])
		assert_eq(Mazes.closed.keys(), [mine.id])
		assert_eq(Mazes.by_id(SEED, mine.id), {})
		assert_false(Mazes.occupied(SEED, mine.center.x, mine.center.y))
		assert_eq(Mazes.by_id(SEED, other.id).id, other.id)
		# Saved and opened again: the same ones, whatever has been built since.
		log.request_edit(1, other.chest, T.STONE)
		env = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
		Mazes.close([])
		assert_true(WorldSave.use_terrain_of({"envelope": env, "log": log}))
		assert_eq(Mazes.closed.keys(), [mine.id])
	Mazes.close([3, "x", null, "m1_2"])
	assert_eq(Mazes.closed.keys(), ["m1_2"])
	Mazes.close([])
	for bad: String in ["", "m", "m1", "m1_", "mx_2", "m1_2_3", "q1_2", "m01_2"]:
		assert_eq(Mazes.by_id(SEED, bad), {}, bad)


func test_its_chest_and_its_place_on_the_compass() -> void:
	_begin()
	var m := _first()
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, null, 1)
	var things := Mazes.things_of(m)
	s.add_placement(things)
	assert_true(s.spots.has(things.id + "/chest"))
	assert_true(Regions.is_place_key(things.id + "/chest"), "remembered in the save")
	for one: Dictionary in m.markers:
		if one.type == "note":
			assert_true(Strings.t(one.text) != one.text and Strings.t(one.title) != one.title)
	var l := Landmarks.far(SEED, m.id)
	assert_eq(l.name_key, "landmark.maze")
	assert_true(Strings.t(l.name_key) != l.name_key)
	assert_true(Landmarks.around(SEED, Vector3(m.gate)).any(func(o: Dictionary) -> bool: return o.id == m.id))
	s.free()
