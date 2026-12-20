extends "res://tests/base_test.gd"

## Golden values: these pin TerrainGenerator output so nobody changes existing worlds by accident.
## If you change the generator on purpose, bump TerrainGenerator.VERSION and regenerate these.
## (Values were produced by Godot 4.4.1's FastNoiseLite; a new Godot version could change them,
## which is itself something you want to find out immediately.)
const SAMPLE_POINTS := [[0, 0], [100, -50], [-300, 421], [17, 17], [5000, 5000]]
const GOLDEN := {
	12345: [28, 24, 27, 31, 28],
	777: [28, 26, 31, 27, 30],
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
		var above := TerrainGenerator.block_at(12345, p[0], h + 1, p[1])
		assert_true(above in [TerrainGenerator.AIR, TerrainGenerator.FLOWER, TerrainGenerator.LOG, TerrainGenerator.LEAVES], "only air, a flower or a tree on the grass")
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


# --- Sunlit Meadows (terrain v2): trees, flowers, the spawn clearing --------------------------

const MM := preload("res://scripts/autoload/multiplayer_manager.gd")


func test_terrain_version_is_part_of_the_join_protocol() -> void:
	assert_eq(MM.TERRAIN_VERSION, TerrainGenerator.VERSION,
		"terrain changed: set MultiplayerManager.TERRAIN_VERSION and bump PROTOCOL_VERSION")


func test_golden_tree() -> void:
	# Pins tree placement (the hash and the grove noise) like the golden heights pin the ground.
	assert_eq(TerrainGenerator.tree_in_cell(12345, -8, -7), {"x": -60, "z": -51, "base": 24, "height": 5})


func test_trees_stand_on_the_ground_inside_their_square() -> void:
	var cell := TerrainGenerator.TREE_CELL
	var found := 0
	for cx in range(-10, 10):
		for cz in range(-10, 10):
			var t := TerrainGenerator.tree_in_cell(12345, cx, cz)
			if t.is_empty():
				continue
			found += 1
			assert_eq(t, TerrainGenerator.tree_in_cell(12345, cx, cz), "deterministic")
			assert_eq(t.base, TerrainGenerator.height_at(12345, t.x, t.z) + 1, "trunk starts on the ground")
			# The crown reaches 2 blocks from the trunk: it must stay inside the tree's own square.
			assert_true(t.x - 2 >= cx * cell and t.x + 2 < (cx + 1) * cell, "crown inside square x")
			assert_true(t.z - 2 >= cz * cell and t.z + 2 < (cz + 1) * cell, "crown inside square z")
			assert_true(t.height >= TerrainGenerator.TREE_MIN_HEIGHT and t.height <= TerrainGenerator.TREE_MAX_HEIGHT)
			for y in range(t.base, t.base + t.height):
				assert_eq(TerrainGenerator.block_at(12345, t.x, y, t.z), TerrainGenerator.LOG)
			assert_eq(TerrainGenerator.block_at(12345, t.x, t.base + t.height, t.z), TerrainGenerator.LEAVES, "crown on top")
	assert_true(found > 20 and found < 250, "a meadow with groves, not bare or a forest (%d trees)" % found)


func test_players_start_in_a_clearing() -> void:
	for x in range(-8, 9):
		for z in range(-8, 9):
			var col := TerrainGenerator.column_at(12345, x, z)
			for y in range(int(col.h) + 1, int(col.h) + 10):
				var b := TerrainGenerator.block_in_column(col, x, y, z)
				assert_true(b == TerrainGenerator.AIR or b == TerrainGenerator.FLOWER, "no tree at %d,%d,%d" % [x, y, z])


func test_flowers_grow_only_on_grass() -> void:
	var flowers := 0
	for x in range(-40, 40):
		for z in range(-40, 40):
			var col := TerrainGenerator.column_at(12345, x, z)
			if not col.flower:
				continue
			var b := TerrainGenerator.block_in_column(col, x, int(col.h) + 1, z)
			if b == TerrainGenerator.FLOWER:
				flowers += 1
				assert_eq(TerrainGenerator.block_in_column(col, x, int(col.h), z), TerrainGenerator.GRASS)
	assert_true(flowers > 50, "patches of wildflowers (%d)" % flowers)


func test_column_top_covers_every_block() -> void:
	# SeedVoxelGenerator only generates up to `top`: anything above it would be lost.
	for x in range(-70, -40):
		for z in range(-60, -40):
			var col := TerrainGenerator.column_at(12345, x, z)
			for y in range(int(col.top) + 1, int(col.top) + 12):
				assert_eq(TerrainGenerator.block_in_column(col, x, y, z), TerrainGenerator.AIR, "above top at %d,%d,%d" % [x, y, z])
			assert_true(int(col.top) >= int(col.h))
