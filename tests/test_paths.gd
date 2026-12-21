extends "res://tests/base_test.gd"
## S4-9: worn paths and the old road (terrain version 5, PathPlanner). Worked out from the seed: from
## spawn to the watchtower, on to the first grove and the first lake (and round it, over the river),
## and the old road to the waterfall. Connected, never too steep to walk, bridges over water.

const SEEDS := [12345, 777, 1, 42, -5]


func _walk(s: int, p: Vector2i) -> int:
	var r := PathPlanner.at(s, p.x, p.y)
	return int(r.deck) if r.get("bridge", false) else TerrainGenerator.height_at(s, p.x, p.y)


func test_routes_link_spawn_the_tower_and_the_places_beyond() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var places := PathPlanner.places(s)
		var reached := {"spawn": true}
		for _round in 6:  # follow the routes out from spawn, whatever order they were laid in
			for r: Dictionary in PathPlanner.routes(s):
				if reached.has(r.from):
					reached[r.to] = true
		var kinds := {}
		for r: Dictionary in PathPlanner.routes(s):
			kinds[r.kind] = kinds.get(r.kind, 0) + 1
			var line: Array = r.line
			assert_eq(line[0], places[r.from], "starts at %s" % r.from)
			assert_eq(line[-1], places[r.to], "ends at %s" % r.to)
			for i in range(1, line.size()):
				var d: Vector2i = (line[i] as Vector2i) - (line[i - 1] as Vector2i)
				assert_eq(absi(d.x) + absi(d.y), 1, "seed %d: one block a step, no gaps" % s)
		for place in ["tower", "grove", "lake", "far_bank", "falls"]:
			assert_true(reached.has(place), "seed %d: a route reaches %s" % [s, place])
		assert_eq(kinds.get("road", 0), 1, "the old road")
	TerrainGenerator.use_version(4)
	assert_eq(PathPlanner.routes(12345), [], "none before version 5")
	assert_eq(PathPlanner.at(12345, 0, 0), {})
	TerrainGenerator.use_version(5)


func test_routes_are_never_too_steep_to_walk() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		for r: Dictionary in PathPlanner.routes(s):
			var line: Array = r.line
			for i in range(1, line.size()):
				var step := absi(_walk(s, line[i]) - _walk(s, line[i - 1]))
				assert_true(step <= 1, "seed %d %s->%s: a step of %d at %s" % [s, r.from, r.to, step, line[i]])


func test_water_is_crossed_on_bridges() -> void:
	TerrainGenerator.use_version(5)
	var bridged := 0
	for s: int in SEEDS:
		for r: Dictionary in PathPlanner.routes(s):
			for p: Vector2i in r.line:
				var under := TerrainGenerator.height_before_paths(s, p.x, p.y)
				if under < TerrainGenerator.SEA_LEVEL and Vector2(p).length() > TerrainGenerator.DRY_RADIUS:
					bridged += 1
					var e := PathPlanner.at(s, p.x, p.y)
					assert_true(e.get("bridge", false), "seed %d: a bridge at %s" % [s, p])
					assert_eq(TerrainGenerator.block_at(s, p.x, TerrainGenerator.SEA_LEVEL + 1, p.y), BlockLibrary.PLANKS, "its deck")
					assert_eq(TerrainGenerator.block_at(s, p.x, TerrainGenerator.SEA_LEVEL, p.y), TerrainGenerator.WATER, "water under it")
					assert_eq(TerrainGenerator.block_at(s, p.x, TerrainGenerator.SEA_LEVEL + 2, p.y), TerrainGenerator.AIR, "room to walk")
	assert_true(bridged >= 10, "bridges over the river by the first lake (%d columns)" % bridged)
	# Rails along a bridge's sides.
	var rails := 0
	for s: int in SEEDS:
		for r: Dictionary in PathPlanner.routes(s):
			for p: Vector2i in r.line:
				if PathPlanner.at(s, p.x, p.y).get("bridge", false):
					for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var id := TerrainGenerator.block_at(s, p.x + d.x, TerrainGenerator.SEA_LEVEL + 2, p.y + d.y)
						if BlockLibrary.run_start(id) == BlockLibrary.FENCE:
							rails += 1
	assert_true(rails > 0, "rails")


func test_what_paths_and_the_road_are_made_of() -> void:
	TerrainGenerator.use_version(5)
	var s := 12345
	for r: Dictionary in PathPlanner.routes(s):
		var line: Array = r.line
		for i in range(0, line.size(), 3):
			var p: Vector2i = line[i]
			var e := PathPlanner.at(s, p.x, p.y)
			if e.get("bridge", false) or StructurePlacer.at_column(s, p.x, p.y) != null or not TerrainGenerator.falls_at(s, p.x, p.y).is_empty():
				continue
			var h := TerrainGenerator.height_at(s, p.x, p.y)
			var top := TerrainGenerator.block_at(s, p.x, h, p.y)
			if r.kind == "road" and e.kind == "road":
				assert_true(top == TerrainGenerator.ROAD or top == TerrainGenerator.PATH, "worn stone at %s (%d)" % [p, top])
			elif e.kind == "path":
				assert_true(top == TerrainGenerator.PATH or top == TerrainGenerator.SAND, "packed dirt at %s (%d)" % [p, top])
			for y in range(h + 1, h + 4):
				assert_false(BlockLibrary.walk_through(TerrainGenerator.block_at(s, p.x, y, p.y)) == false, "nothing in the way at %s y %d" % [p, y])
	# The old road is five wide.
	var road: Dictionary = PathPlanner.routes(s).filter(func(r: Dictionary) -> bool: return r.kind == "road")[0]
	var mid: Vector2i = road.line[road.line.size() / 2]
	var wide := 0
	for d in range(-3, 4):
		if PathPlanner.at(s, mid.x + d, mid.y).get("kind", "") == "road" or PathPlanner.at(s, mid.x, mid.y + d).get("kind", "") == "road":
			wide += 1
	assert_true(wide >= 5, "wide enough for a jeep")


func test_the_spawn_meadow_keeps_its_ground() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		for x in range(-70, 71, 2):
			for z in range(-70, 71, 2):
				if Vector2(x, z).length() > TerrainGenerator.DRY_RADIUS:
					continue
				assert_eq(TerrainGenerator.height_at(s, x, z), TerrainGenerator.height_before_paths(s, x, z), "seed %d %d,%d" % [s, x, z])


func test_paths_are_safe_to_work_out_on_many_threads() -> void:
	TerrainGenerator.use_version(5)
	var seeds := [3001, 3002, 3003]
	var threads: Array[Thread] = []
	for t in 4:
		var thread := Thread.new()
		thread.start(_route_lengths.bind(seeds))
		threads.append(thread)
	var mine := _route_lengths(seeds)
	for t in 4:
		assert_eq(threads[t].wait_to_finish(), mine, "thread %d" % t)


func _route_lengths(seeds: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for s: int in seeds:
		for r: Dictionary in PathPlanner.routes(s):
			out.append((r.line as Array).size())
		out.append(TerrainGenerator.height_at(s, 0, 0))
	return out
