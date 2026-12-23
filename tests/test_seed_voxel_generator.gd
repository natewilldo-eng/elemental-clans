extends "res://tests/base_test.gd"

## The voxel generator must reproduce TerrainGenerator voxel-for-voxel, so every peer meshes the
## same world from the same seed. Blocks are chosen to cover air, the surface, and deep stone,
## including negative coordinates.
const ORIGINS := [
	Vector3i(0, 16, 0), Vector3i(0, 32, 0), Vector3i(-16, 16, -16),
	Vector3i(96, 0, -48), Vector3i(-320, 32, 416), Vector3i(0, -64, 0), Vector3i(0, 64, 0),
]


func _generate(world_seed: int, origin: Vector3i) -> VoxelBuffer:
	var buffer := VoxelBuffer.new()
	buffer.create(16, 16, 16)
	SeedVoxelGenerator.new(world_seed).generate_block(buffer, origin, 0)
	return buffer


func test_matches_terrain_generator_voxel_for_voxel() -> void:
	for world_seed in [12345, 777, -1]:
		for origin in ORIGINS:
			var buffer := _generate(world_seed, origin)
			var mismatches := 0
			for z in 16:
				for y in 16:
					for x in 16:
						var want := TerrainGenerator.block_at(world_seed, origin.x + x, origin.y + y, origin.z + z)
						if buffer.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE) != want:
							mismatches += 1
			assert_eq(mismatches, 0, "seed %d block %s" % [world_seed, origin])


func test_same_seed_gives_identical_blocks() -> void:
	for origin in ORIGINS:
		assert_eq(_bytes(_generate(12345, origin)), _bytes(_generate(12345, origin)), "block %s" % origin)


func _bytes(buffer: VoxelBuffer) -> PackedInt32Array:
	# Read voxel by voxel: VoxelBuffer.get_channel_as_byte_array() hits a native assert in 1.4.1.
	var out := PackedInt32Array()
	for z in 16:
		for y in 16:
			for x in 16:
				out.append(buffer.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE))
	return out


func test_block_library_indices_are_block_ids() -> void:
	var library := BlockLibrary.build()
	assert_eq(library.models.size(), BlockLibrary.block_ids().size())
	assert_true(library.get_model(TerrainGenerator.AIR) is VoxelBlockyModelEmpty)
	for id in [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.STONE]:
		assert_true(library.get_model(id) is VoxelBlockyModelCube, "block id %d" % id)
	# Item data must point at the same ids the mesher draws.
	var items := ItemRegistry.load_file()
	assert_eq(items.item_for_block(TerrainGenerator.GRASS), "grass_block")
	assert_eq(items.item_for_block(TerrainGenerator.DIRT), "dirt")
	assert_eq(items.item_for_block(TerrainGenerator.STONE), "stone")


func test_a_closing_world_skips_the_chunks_still_queued() -> void:
	var g := SeedVoxelGenerator.new(12345)
	var buffer := VoxelBuffer.new()
	buffer.create(16, 16, 16)
	g.closing = true
	g.generate_block(buffer, Vector3i(0, 0, 0), 0)
	assert_true(g._columns.is_empty(), "no terrain is worked out")
	assert_eq(buffer.get_voxel(8, 1, 8, VoxelBuffer.CHANNEL_TYPE), TerrainGenerator.AIR)
