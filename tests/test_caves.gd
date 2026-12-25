extends "res://tests/base_test.gd"
## S8-2: the natural caves of terrain version 11 (Caves).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const SEEDS := [12345, 1, 777]


func _begin() -> void:
	T.use_version(T.VERSION)
	Catacombs.close([])
	Mazes.close([])
	Caves.close([])


func _first(world_seed: int = SEED) -> Dictionary:
	return Caves.near(world_seed, Vector2.ZERO, 1200.0)[0]


## Where one can walk from `from` through the world as it is made, up and down one step.
func _walk(world_seed: int, c: Dictionary, from: Vector3i) -> Dictionary:
	var cols := {}
	var open := func(at: Vector3i) -> bool:
		var v := Vector2i(at.x, at.z)
		if not cols.has(v):
			cols[v] = T.column_at(world_seed, at.x, at.z)
		return BlockLibrary.walk_through(T.block_in_column(cols[v], at.x, at.y, at.z))
	var seen := {from: true}
	var todo: Array[Vector3i] = [from]
	while not todo.is_empty():
		var at: Vector3i = todo.pop_back()
		for w in BlockLibrary.DIRS:
			for up: int in [0, 1, -1]:
				var n := at + w + Vector3i(0, up, 0)
				if (c.columns as Dictionary).has(Vector2i(n.x, n.z)) and not seen.has(n) and open.call(n) and open.call(n + Vector3i.UP) and not open.call(n + Vector3i.DOWN):
					seen[n] = true
					todo.append(n)
	return seen


func test_every_world_has_caves_one_can_walk_to_the_end_of() -> void:
	_begin()
	for sd: int in SEEDS:
		var all := Caves.near(sd, Vector2.ZERO, 1200.0)
		assert_true(all.size() >= 5, "%d in seed %d" % [all.size(), sd])
		for c: Dictionary in all.slice(0, 3):
			var reached := _walk(sd, c, c.mouth)
			for one: Dictionary in c.markers:
				assert_true(reached.has(one.pos), "%s: %s" % [c.id, one.id])
				assert_eq(T.block_at(sd, one.pos.x, one.pos.y, one.pos.z), T.AIR, str(one.id))
				assert_false(BlockLibrary.walk_through(T.block_at(sd, one.pos.x, one.pos.y - 1, one.pos.z)), str(one.id))
			assert_true((c.open as Array).size() > 100 and (c.open as Array).all(func(at: Vector3i) -> bool: return at.y < int(c.below)), "room to stand in, deep down")
			# And in from the open land outside.
			var out := Vector3(c.mouth) - Vector3(cos(c.way), 0, sin(c.way)) * 4.0
			assert_true(absi(T.height_at(sd, roundi(out.x), roundi(out.z)) + 1 - int(c.mouth.y)) <= 4, "the way in is off the ground")
			assert_eq(T.block_at(sd, c.mouth.x, c.mouth.y + 1, c.mouth.z), T.AIR)


func test_words_and_a_chest_that_only_the_dawn_lens_shows() -> void:
	_begin()
	var with := 0
	var all := 0
	var said := {}
	for sd: int in SEEDS:
		for c: Dictionary in Caves.near(sd, Vector2.ZERO, 1200.0):
			all += 1
			var dawn: Array = (c.markers as Array).filter(func(m: Dictionary) -> bool: return m.get("hidden", false))
			if dawn.is_empty():
				continue
			with += 1
			assert_eq(dawn.map(func(m: Dictionary) -> String: return m.id), ["dawn_words", "dawn"])
			var spots := {}
			for m: Dictionary in c.markers:
				assert_false(spots.has(m.pos), "%s: two things at one place" % c.id)
				spots[m.pos] = true
			for m: Dictionary in dawn:
				assert_eq(T.block_at(sd, m.pos.x, m.pos.y, m.pos.z), T.AIR)
				assert_true(BuildingController.is_solid(T.block_at(sd, m.pos.x, m.pos.y - 1, m.pos.z)), "a floor")
			var on: Vector3i = dawn[0].pos + StructureSync._wall_dir(dawn[0])
			assert_true(BuildingController.is_solid(T.block_at(sd, on.x, on.y, on.z)), "a wall")
			assert_true(Vector3(dawn[0].pos).distance_to(c.hall.at) < float(c.hall.radius) + 3.0, "in the great hall")
			assert_true(Strings.has(dawn[0].text) and Strings.has(dawn[0].title), dawn[0].text)
			said[dawn[0].text] = true
	assert_true(with >= all * 0.9, "%d of %d" % [with, all])
	assert_eq(said.size(), 3, "not the same words everywhere")


func test_rock_over_it_and_no_water_near() -> void:
	_begin()
	for sd: int in SEEDS:
		for c: Dictionary in Caves.near(sd, Vector2.ZERO, 1200.0):
			var skylights := 0
			for v: Vector2i in c.columns:
				var h := T.height_at(sd, v.x, v.y)
				assert_false(T.has_water(sd, v.x, v.y), "under water at %s" % v)
				if not c.surface.has(v):
					for y: int in c.columns[v]:
						if y > h - 1:
							skylights += 1
			assert_eq(skylights, 0, c.id)
			assert_true((c.surface as Dictionary).size() < 260, "a mouth, not a quarry (%d)" % c.surface.size())
			assert_true(c.columns.values().all(func(part: Dictionary) -> bool: return (part.keys().min() as int) >= 0))
			assert_eq(Regions.square_of(c.rect.position.x, c.rect.position.y), Regions.square_of(c.rect.end.x, c.rect.end.y), "all in one square")


func test_they_only_add_to_the_land_as_it_was() -> void:
	_begin()
	var c := _first()
	T.use_version(11)
	var r: Rect2i = c.rect
	for i in 700:
		var x := r.position.x - 12 + (i * 7) % (r.size.x + 24)
		var z := r.position.y - 12 + (i * 13) % (r.size.y + 24)
		var now := T.column_at(SEED, x, z)
		T.use_version(10)
		var was := T.column_at(SEED, x, z)
		T.use_version(11)
		assert_eq(now.h, was.h)
		for y in range(0, int(maxi(was.top, now.top)) + 2):
			var a := T.block_in_column(was, x, y, z)
			var b := T.block_in_column(now, x, y, z)
			if a != b:
				var part: Dictionary = c.columns.get(Vector2i(x, z), {})
				assert_true(part.has(y) or b == T.AIR and y > int(was.h), "%d %d %d" % [x, y, z])
	var far: Vector2i = r.end + Vector2i(30, 30)
	assert_false(Caves.occupied(SEED, far.x, far.y))
	assert_true(Caves.occupied(SEED, c.mouth.x, c.mouth.z))


func test_the_memory_stones_stay_as_they_were() -> void:
	_begin()
	var now := StonePlacer.stones(SEED, 40)
	T.use_version(10)
	var was := StonePlacer.stones(SEED, 40)
	T.use_version(11)
	assert_eq(now, was)


func test_an_older_world_is_given_them_except_where_someone_built() -> void:
	_begin()
	var all := Caves.near(SEED, Vector2.ZERO, 1200.0)
	var mine: Dictionary = all[0]
	var other: Dictionary = all[1]
	Caves.close([])
	T.use_version(10)
	assert_eq(Caves.in_square(SEED, Regions.square_of(mine.mouth.x, mine.mouth.z)), {})
	var log := WorldEditLog.new(SEED)
	var roof := Vector3i(mine.center.x, T.height_at(SEED, mine.center.x, mine.center.y) + 1, mine.center.y)
	log.request_edit(1, roof, T.STONE)  # a floor laid high over the great hall
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	env.erase("closed_caves")
	env["format_version"] = 35
	var save := {"envelope": WorldSave.migrate(env).envelope, "log": log}
	assert_eq([save.envelope.format_version, save.envelope.closed_caves], [WorldSave.FORMAT_VERSION, []])
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, int(save.envelope.terrain_version)], [T.VERSION, T.VERSION])
	assert_eq(Caves.closed.keys(), [mine.id])
	assert_eq(Caves.by_id(SEED, mine.id), {})
	assert_eq(T.block_at(SEED, mine.mouth.x, mine.mouth.y - 1, mine.mouth.z), T.block_in_column(T._column_v4(SEED, mine.mouth.x, mine.mouth.z), mine.mouth.x, mine.mouth.y - 1, mine.mouth.z), "the land is as it was")
	assert_eq(Caves.by_id(SEED, other.id).id, other.id)
	# Saved and opened again: the same ones, whatever has been built since.
	log.request_edit(1, other.mouth, T.STONE)
	env = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	Caves.close([])
	assert_true(WorldSave.use_terrain_of({"envelope": env, "log": log}))
	assert_eq(Caves.closed.keys(), [mine.id])
	Caves.close([3, "x", null, "c1_2", "m1_2"])
	assert_eq(Caves.closed.keys(), ["c1_2"])
	Caves.close([])
	for bad: String in ["", "c", "c1", "c1_", "cx_2", "c1_2_3", "q1_2", "c01_2"]:
		assert_eq(Caves.by_id(SEED, bad), {}, bad)


func test_its_chest_its_place_on_the_compass_and_its_dark() -> void:
	_begin()
	var c := _first()
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, null, 1)
	var things := Caves.things_of(c)
	s.add_placement(things)
	assert_true(s.spots.has(things.id + "/chest"))
	assert_true(Regions.is_place_key(things.id + "/chest"), "remembered in the save")
	for one: Dictionary in c.markers:
		if one.type == "note":
			assert_true(Strings.t(one.text) != one.text and Strings.t(one.title) != one.title)
	assert_eq(Landmarks.far(SEED, c.id).name_key, "landmark.cave")
	var inside: Vector3 = c.hall.at + Vector3(0, 1, 0)
	assert_eq(Caves.at(SEED, inside).id, c.id, "dark in there, at every hour")
	assert_true(Landmarks.around(SEED, inside).any(func(o: Dictionary) -> bool: return o.id == c.id))
	assert_eq(Caves.at(SEED, Vector3(c.mouth)), {}, "daylight at the mouth")
	assert_eq(Caves.at(SEED, Vector3(inside.x, T.height_at(SEED, int(inside.x), int(inside.z)) + 2, inside.z)), {}, "and on the land over it")
	var fx := GrottoEffects.for_cave(SEED, c)
	host.add_child(fx)
	assert_true((fx.find_child("Worms", true, false) as MultiMeshInstance3D).multimesh.instance_count > 60)
	fx.free()
	s.free()
