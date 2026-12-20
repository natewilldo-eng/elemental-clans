extends "res://tests/base_test.gd"

## Golden values: these pin TerrainGenerator output so nobody changes existing worlds by accident.
## If you change the generator on purpose, bump TerrainGenerator.VERSION and regenerate these.
## (Values were produced by Godot 4.4.1's FastNoiseLite; a new Godot version could change them,
## which is itself something you want to find out immediately.)
const SAMPLE_POINTS := [[0, 0], [100, -50], [-300, 421], [17, 17], [5000, 5000]]
const GOLDEN := {
	12345: [28, 28, 23, 32, 30],
	777: [28, 34, 33, 30, 29],
}


func test_golden_heights() -> void:
	for world_seed in GOLDEN:
		var got: Array = []
		for p in SAMPLE_POINTS:
			got.append(TerrainGenerator.height_at(world_seed, p[0], p[1]))
		assert_eq(got, GOLDEN[world_seed], "seed %d" % world_seed)


func test_same_seed_same_world_different_seed_different_world() -> void:
	var same := true
	var differs := false
	for x in range(-50, 50, 7):
		for z in range(-50, 50, 7):
			if TerrainGenerator.height_at(1, x, z) != TerrainGenerator.height_at(1, x, z):
				same = false
			if TerrainGenerator.height_at(1, x, z) != TerrainGenerator.height_at(2, x, z):
				differs = true
	assert_true(same)
	assert_true(differs)


func test_column_structure() -> void:
	for p in SAMPLE_POINTS:
		var h := TerrainGenerator.height_at(12345, p[0], p[1])
		assert_eq(TerrainGenerator.block_at(12345, p[0], h + 1, p[1]), TerrainGenerator.AIR)
		assert_eq(TerrainGenerator.block_at(12345, p[0], h, p[1]), TerrainGenerator.GRASS)
		assert_eq(TerrainGenerator.block_at(12345, p[0], h - 1, p[1]), TerrainGenerator.DIRT)
		assert_eq(TerrainGenerator.block_at(12345, p[0], h - 4, p[1]), TerrainGenerator.STONE)


func test_heights_stay_inside_world_limits_and_are_walkable() -> void:
	var log := WorldEditLog.new()
	for x in range(-2000, 2000, 97):
		for z in range(-2000, 2000, 89):
			var h := TerrainGenerator.height_at(31337, x, z)
			assert_true(h > log.min_y + 8 and h < log.max_y - 32, "height %d at %d,%d" % [h, x, z])
	# Gentle slopes: neighbouring columns never differ by more than 3 blocks.
	for x in range(-200, 200, 5):
		var a := TerrainGenerator.height_at(31337, x, 0)
		var b := TerrainGenerator.height_at(31337, x + 1, 0)
		assert_true(absi(a - b) <= 3, "cliff at x=%d (%d -> %d)" % [x, a, b])


func test_negative_and_huge_seeds_do_not_crash_and_are_stable() -> void:
	for s in [-1, 0, 9007199254740993, -9007199254740993]:
		assert_eq(TerrainGenerator.height_at(s, 10, 10), TerrainGenerator.height_at(s, 10, 10))


func test_terrain_getter_integration_with_edit_log() -> void:
	var log := WorldEditLog.new(12345)
	log.terrain_getter = func(pos: Vector3i): return TerrainGenerator.block_at(12345, pos.x, pos.y, pos.z)
	var h := TerrainGenerator.height_at(12345, 0, 0)
	assert_eq(log.request_edit(1, Vector3i(0, h + 3, 0), TerrainGenerator.AIR).get("error"), "no_change", "breaking air")
	assert_eq(log.request_edit(1, Vector3i(0, h, 0), TerrainGenerator.GRASS).get("error"), "no_change", "placing existing grass")
	assert_true(log.request_edit(1, Vector3i(0, h, 0), TerrainGenerator.AIR)["ok"], "digging the surface is a real edit")
	assert_true(log.request_edit(1, Vector3i(0, h + 1, 0), 4)["ok"], "building on air is a real edit")


## Voxel Tools generates on worker threads while the main thread may add a new seed. Many threads
## creating and reading seeds at once must not crash and must still give the same heights.
## (Threads share no arrays: Godot Arrays are not safe to read from several threads at once.)
func test_concurrent_seeds_are_safe_and_unchanged() -> void:
	var expected := PackedInt32Array()
	for i in 200:
		expected.append(TerrainGenerator.height_at(12345, i * 7, -i * 3))
	var threads: Array[Thread] = []
	for t in 8:
		var thread := Thread.new()
		thread.start(_heights_while_adding_seeds.bind(t))
		threads.append(thread)
	for i in 300:
		TerrainGenerator.height_at(700000 + i, 0, 0)  # main thread adds seeds too
	for t in 8:
		var got: PackedInt32Array = threads[t].wait_to_finish()
		assert_eq(got, expected, "thread %d" % t)


func _heights_while_adding_seeds(t: int) -> PackedInt32Array:
	var heights := PackedInt32Array()
	for i in 200:
		TerrainGenerator.height_at(900000 + t * 1000 + i, i, -i)  # a new seed every call
		heights.append(TerrainGenerator.height_at(12345, i * 7, -i * 3))
	return heights
