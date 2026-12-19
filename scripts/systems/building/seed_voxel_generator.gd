class_name SeedVoxelGenerator
extends VoxelGeneratorScript
## Voxel Tools generator that asks TerrainGenerator for every voxel, so the meshed world is exactly
## the deterministic terrain every peer computes from the shared seed. It adds no terrain logic of
## its own: TerrainGenerator stays the single source of truth (and is golden-value tested).
##
## Voxel Tools calls _generate_block() on worker threads. This class only reads; the noise object
## TerrainGenerator caches per seed is created in _init() on the calling thread, before any worker
## can touch it.

## Seed of the world being generated. Set it through the constructor, before the terrain starts.
var world_seed: int = 0


func _init(p_seed: int = 0) -> void:
	world_seed = p_seed
	TerrainGenerator.height_at(world_seed, 0, 0)  # warm the noise cache on this thread


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


func _generate_block(out_buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	out_buffer.fill(TerrainGenerator.AIR, VoxelBuffer.CHANNEL_TYPE)
	if lod != 0:
		return  # VoxelTerrain (blocky) only requests LOD 0
	var size: Vector3i = out_buffer.get_size()
	for lz in size.z:
		var z := origin.z + lz
		for lx in size.x:
			var x := origin.x + lx
			# Everything above the column's surface is air: skip those calls entirely.
			var top := TerrainGenerator.height_at(world_seed, x, z)
			for ly in mini(size.y, top - origin.y + 1):
				var id := TerrainGenerator.block_at(world_seed, x, origin.y + ly, z)
				if id != TerrainGenerator.AIR:
					out_buffer.set_voxel(id, lx, ly, lz, VoxelBuffer.CHANNEL_TYPE)
