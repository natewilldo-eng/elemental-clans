extends "res://tests/base_test.gd"
## S22-3: land that is ready where somebody flies to (LandScout), and FarLand where it is not.


func test_the_land_is_loaded_ahead_and_near_the_ground() -> void:
	var flat := func(_x: int, _z: int) -> Variant: return 28.0
	var at := Vector3(10, 120, 10)
	assert_eq(LandScout.aim(Vector3(10, 29, 10), Vector3.ZERO, 50.0, flat), Vector3(10, 29, 10), "standing: where they are")
	assert_eq(LandScout.aim(Vector3(10, 29, 10), Vector3(5, 0, 0), 50.0, flat), Vector3(10, 29, 10), "walking too")
	var fast := LandScout.aim(at, Vector3(22, 0, 0), 30.0, flat)
	assert_near(fast.x, 10 + LandScout.MOST_LEAD, 0.1, "ahead")
	assert_near(fast.y, 28 + 30.0 * LandScout.ABOVE, 0.1, "down near the ground")
	assert_true(LandScout.aim(at, Vector3.ZERO, 50.0, flat).y < 60.0, "high up on a kite that stands still too")
	var hill := func(x: int, _z: int) -> Variant: return 90.0 if x > 30 else null
	assert_near(LandScout.aim(at, Vector3(22, 0, 0), 30.0, hill).y, 90 + 30.0 * LandScout.ABOVE, 0.1, "over the mountain ahead, not in it")
	assert_true(LandScout.aim(at, Vector3(22, 0, 0), 30.0, func(_x: int, _z: int) -> Variant: return null).is_finite(), "nobody knows the ground yet")


func test_a_helper_takes_what_lies_ahead_nearest_first() -> void:
	var some := LandScout.squares(Vector3(8, 30, 8), Vector3(20, 0, 0), 64.0)
	assert_eq(some[0], Vector2i(0, 0))
	assert_true(some.has(Vector2i(64, 0)) and not some.has(Vector2i(-64, 0)), "not what lies behind")


func test_land_made_ahead_is_the_same_land() -> void:
	var g := SeedVoxelGenerator.new(12345)
	assert_false(g.knows(Vector2i(320, -160)))
	g.prepare(Vector2i(320, -160))
	assert_true(g.knows(Vector2i(320, -160)))
	# Rock filled in one go, and everything else, is what TerrainGenerator says of each block.
	for corner: Vector2i in [Vector2i(320, -160), Vector2i(TerrainGenerator.first_highlands_center(12345) / 16.0) * 16]:
		var wrong := 0
		for y in [-32, 0, 16, 32]:
			var b := VoxelBuffer.new()
			b.create(16, 16, 16)
			g._generate_block(b, Vector3i(corner.x, y, corner.y), 0)
			for z in range(0, 16, 5):
				for x in range(0, 16, 5):
					for ly in 16:
						if b.get_voxel(x, ly, z, VoxelBuffer.CHANNEL_TYPE) != TerrainGenerator.block_at(12345, corner.x + x, y + ly, corner.y + z):
							wrong += 1
		assert_eq(wrong, 0, str(corner))


func test_far_land_fills_only_the_holes() -> void:
	var f := FarLand.new()
	f.setup(12345)
	host.add_child(f)
	f.near = 64.0
	f.is_drawn = func(box: AABB) -> bool: return box.position.x >= 0.0
	for i in 600:  # (new ground is asked about on a worker thread, some squares at a time; the seed takes a second or two at first)
		f._find_holes(Vector2(0, 0))
		if f._asking < 0:
			break
		await host.get_tree().create_timer(0.02).timeout
	var mid := FarLand.HOLES >> 1
	assert_near(f._drawn.get_pixel(mid + 1, mid).r, 1.0, 0.01, "the real land is there")
	assert_near(f._drawn.get_pixel(mid - 2, mid).r, 0.0, 0.01, "not there yet")
	f.queue_free()
