extends "res://tests/base_test.gd"
## S4-8: waterfalls (terrain version 5). The first Highlands of every world have one: a stream to a
## cliff edge, a column of falling water, a pool at its foot, mist and a rushing sound, and a nook
## behind the falling water with a chest and a note. Placed by the terrain (pure functions); water
## never flows.

const SEEDS := [12345, 777, 1, 42, -5]


func _at(f: Dictionary, u: int, v: int) -> Vector2i:
	return (f.lip as Vector2i) + (f.dir as Vector2i) * u + (f.across as Vector2i) * v


func _block(s: int, f: Dictionary, u: int, v: int, y: int) -> int:
	var p := _at(f, u, v)
	return TerrainGenerator.block_at(s, p.x, y, p.y)


func test_every_world_has_a_waterfall_in_its_first_highlands() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var falls := TerrainGenerator.waterfalls(s)
		assert_eq(falls.size(), 1, "seed %d" % s)
		var f: Dictionary = falls[0]
		var lip: Vector2i = f.lip
		assert_true(TerrainGenerator.is_highlands(s, lip.x, lip.y), "seed %d: in the Highlands" % s)
		assert_eq(int(f.top) - int(f.bottom), TerrainGenerator.FALL_DROP)
		assert_true(Vector2(lip).distance_to(TerrainGenerator.first_highlands_center(s)) < 45.0)
		assert_true(Vector2(lip).length() < TerrainGenerator.first_highlands_center(s).length(), "on the side facing spawn")
	TerrainGenerator.use_version(4)
	assert_eq(TerrainGenerator.waterfalls(12345), [], "none before version 5")
	TerrainGenerator.use_version(5)


func test_the_stream_falls_into_a_pool() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var f: Dictionary = TerrainGenerator.waterfalls(s)[0]
		var top: int = f.top
		var bottom: int = f.bottom
		for v in range(-TerrainGenerator.FALL_HALF_WIDTH, TerrainGenerator.FALL_HALF_WIDTH + 1):
			# The stream runs to the edge between its banks.
			for u in [-10, -3, 0]:
				assert_eq(_block(s, f, u, v, top), TerrainGenerator.WATER, "seed %d: stream at u %d" % [s, u])
				assert_eq(_block(s, f, u, v, top + 1), TerrainGenerator.AIR)
			assert_true(BuildingController.is_solid(_block(s, f, -3, TerrainGenerator.FALL_HALF_WIDTH + 1, top)), "a bank")
			# It falls all the way down just past the edge...
			for y in range(bottom + 1, top + 1):
				assert_eq(_block(s, f, 1, v, y), TerrainGenerator.WATERFALL, "seed %d: falling at y %d" % [s, y])
			# ...into the pool.
			for y in [bottom - 1, bottom]:
				assert_eq(_block(s, f, 1, v, y), TerrainGenerator.WATER)
				assert_eq(_block(s, f, 4, v, y), TerrainGenerator.WATER)
			assert_eq(_block(s, f, 4, v, bottom + 1), TerrainGenerator.AIR, "only the curtain falls")


func test_a_nook_hides_behind_the_falling_water() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var f: Dictionary = TerrainGenerator.waterfalls(s)[0]
		var bottom: int = f.bottom
		for u in range(1 - TerrainGenerator.NOOK_DEPTH, 1):
			for v in range(-TerrainGenerator.FALL_HALF_WIDTH, TerrainGenerator.FALL_HALF_WIDTH + 1):
				assert_true(BuildingController.is_solid(_block(s, f, u, v, bottom)), "seed %d: a floor" % s)
				assert_true(BlockLibrary.walk_through(_block(s, f, u, v, bottom + 1)), "room to stand")
				assert_eq(_block(s, f, u, v, bottom + 2), TerrainGenerator.AIR, "room to stand")
				assert_true(BuildingController.is_solid(_block(s, f, u, v, bottom + 3)) or _block(s, f, u, v, bottom + 3) == TerrainGenerator.AIR)
		# Its floor is level with the pool's surface, and the falling water covers its whole mouth.
		assert_eq(_block(s, f, 1, 0, bottom), TerrainGenerator.WATER)
		for v in range(-TerrainGenerator.FALL_HALF_WIDTH, TerrainGenerator.FALL_HALF_WIDTH + 1):
			for y in range(bottom + 1, bottom + 4):
				assert_eq(_block(s, f, 1, v, y), TerrainGenerator.WATERFALL, "hidden behind the curtain")
		# Rock all round it.
		for v in [-TerrainGenerator.FALL_HALF_WIDTH - 1, TerrainGenerator.FALL_HALF_WIDTH + 1]:
			assert_true(BuildingController.is_solid(_block(s, f, -2, v, bottom + 1)), "a side wall")
		assert_true(BuildingController.is_solid(_block(s, f, -TerrainGenerator.NOOK_DEPTH, 0, bottom + 1)), "a back wall")
		# A chest and a note in it, from the falls_nook structure.
		var nook: StructurePlacer.Placement = null
		for p: StructurePlacer.Placement in StructurePlacer.placements(s):
			if p.id == StructurePlacer.FALLS_NOOK:
				nook = p
		assert_true(nook != null, "seed %d: the nook is placed" % s)
		assert_eq(nook.origin, TerrainGenerator.nook_origin(f))
		assert_eq(nook.structure.markers_of("chest").size(), 1)
		assert_eq(nook.structure.markers_of("note").size(), 1)
		assert_eq((StructurePlacer.placements(s)[0] as StructurePlacer.Placement).id, StructurePlacer.WATCHTOWER, "the tower is still the first")


func test_the_falls_can_be_walked_to_from_spawn() -> void:
	# On foot: up at most one block a step, down any; water is crossed at its surface.
	TerrainGenerator.use_version(5)
	for s: int in [12345, 42]:
		var f: Dictionary = TerrainGenerator.waterfalls(s)[0]
		var goal := _at(f, 6, 0)  # in the pool
		var lip: Vector2i = f.lip
		var lo := Vector2i(mini(0, lip.x) - 30, mini(0, lip.y) - 30)
		var hi := Vector2i(maxi(0, lip.x) + 30, maxi(0, lip.y) + 30)
		var w := hi.x - lo.x + 1
		var heights := PackedInt32Array()
		heights.resize(w * (hi.y - lo.y + 1))
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var h := maxi(TerrainGenerator.height_at(s, x, z), TerrainGenerator.SEA_LEVEL)
				var water := TerrainGenerator.falls_water(s, x, z)
				if not water.is_empty():
					h = maxi(h, (water.water as Vector2i).y)
				heights[(z - lo.y) * w + (x - lo.x)] = h
		var seen := PackedByteArray()
		seen.resize(heights.size())
		var start := (0 - lo.y) * w + (0 - lo.x)
		var queue: Array[int] = [start]
		seen[start] = 1
		var i := 0
		while i < queue.size():
			var at := queue[i]
			i += 1
			var ax := at % w
			var az := at / w
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var bx := ax + d.x
				var bz := az + d.y
				if bx < 0 or bz < 0 or bx >= w or bz > hi.y - lo.y:
					continue
				var b := bz * w + bx
				if seen[b] == 0 and heights[b] - heights[at] <= 1:
					seen[b] = 1
					queue.append(b)
		assert_eq(seen[(goal.y - lo.y) * w + (goal.x - lo.x)], 1, "seed %d: the pool is reachable on foot" % s)


func test_falling_water_is_water() -> void:
	assert_true(BlockLibrary.is_water(TerrainGenerator.WATERFALL))
	assert_true(BlockLibrary.walk_through(TerrainGenerator.WATERFALL))
	assert_false(BuildingController.is_solid(TerrainGenerator.WATERFALL))
	assert_true(BlockLibrary.block_ids().has(TerrainGenerator.WATERFALL))
	var reg := ItemRegistry.load_file()
	assert_eq(reg.item_for_block(TerrainGenerator.WATERFALL), "", "no item: it cannot be carried")
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	var cell := Vector3i(3, TerrainGenerator.height_at(12345, 3, 3) + 1, 3)
	assert_true(c.world_edit(cell, TerrainGenerator.WATERFALL).ok)
	assert_eq(c.host_edit(2, cell, TerrainGenerator.AIR, null, c.inventory).error, "not_breakable")
	c.free()


func test_no_trees_in_the_falls() -> void:
	TerrainGenerator.use_version(5)
	var s := 12345
	var f: Dictionary = TerrainGenerator.waterfalls(s)[0]
	for u in range(-TerrainGenerator.FALL_STREAM, TerrainGenerator.FALL_BASIN + 1):
		for v in range(-TerrainGenerator.FALL_SIDES, TerrainGenerator.FALL_SIDES + 1):
			var p := _at(f, u, v)
			var col := TerrainGenerator.column_at(s, p.x, p.y)
			for y in range(int(f.bottom) - 2, int(f.top) + 12):
				var id := TerrainGenerator.block_in_column(col, p.x, y, p.y)
				assert_false(id == TerrainGenerator.PINE_LOG or id == TerrainGenerator.LOG, "no trunks at %d,%d" % [u, v])


func test_mist_and_a_rushing_sound() -> void:
	TerrainGenerator.use_version(5)
	var f: Dictionary = TerrainGenerator.waterfalls(12345)[0]
	var e := WaterfallEffects.make(f)
	host.add_child(e)
	assert_true(e.mist.emitting and e.mist.amount > 0, "mist")
	assert_true(e.sound.autoplay, "sound")
	assert_eq(e.sound.max_distance, WaterfallEffects.SOUND_REACH, "heard from a distance, louder up close")
	assert_eq((e.sound.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_near(e.global_position.y, float(f.bottom) + 1.0, 0.01, "where the water lands")
	e.free()
