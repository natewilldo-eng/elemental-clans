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
## Optional player edits laid over the terrain, so edited chunks reload with their edits.
var overlay: EditOverlay = null
## Columns already worked out, per 16 x 16 square (key Vector2i(origin.x, origin.z)): a tall chunk
## stack (the Highlands) asks for the same columns once per chunk. Cleared when it grows big.
var _columns: Dictionary = {}
var _columns_mutex := Mutex.new()
const COLUMN_CACHE_MAX := 256


func _init(p_seed: int = 0, p_overlay: EditOverlay = null) -> void:
	world_seed = p_seed
	overlay = p_overlay
	TerrainGenerator.height_at(world_seed, 0, 0)  # warm the noise cache on this thread


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


func _generate_block(out_buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	out_buffer.fill(TerrainGenerator.AIR, VoxelBuffer.CHANNEL_TYPE)
	if lod != 0:
		return  # VoxelTerrain (blocky) only requests LOD 0
	var size: Vector3i = out_buffer.get_size()
	var cols := _columns_for(origin, size)
	for lz in size.z:
		var z := origin.z + lz
		for lx in size.x:
			var x := origin.x + lx
			# The column (ground height, tree, flower), worked out once; everything above its top is air.
			var col: Dictionary = cols[lz * size.x + lx]
			for ly in mini(size.y, int(col.top) - origin.y + 1):
				var id := TerrainGenerator.block_in_column(col, x, origin.y + ly, z)
				if id != TerrainGenerator.AIR:
					out_buffer.set_voxel(id, lx, ly, lz, VoxelBuffer.CHANNEL_TYPE)
	if overlay != null:
		_apply_overlay(out_buffer, origin, size)


func _apply_overlay(out_buffer: VoxelBuffer, origin: Vector3i, size: Vector3i) -> void:
	var first := WorldEditLog.chunk_of(origin)
	var last := WorldEditLog.chunk_of(origin + size - Vector3i.ONE)
	for cx in range(first.x, last.x + 1):
		for cy in range(first.y, last.y + 1):
			for cz in range(first.z, last.z + 1):
				var edits := overlay.chunk_edits(Vector3i(cx, cy, cz))
				for pos: Vector3i in edits:
					var local := pos - origin
					if local.x >= 0 and local.y >= 0 and local.z >= 0 \
							and local.x < size.x and local.y < size.y and local.z < size.z:
						out_buffer.set_voxel(edits[pos], local.x, local.y, local.z, VoxelBuffer.CHANNEL_TYPE)


## The columns of the square at `origin` (size.x * size.z of them, row by row), from the cache or
## worked out now. Safe to call from several worker threads.
func _columns_for(origin: Vector3i, size: Vector3i) -> Array:
	var key := Vector2i(origin.x, origin.z)
	_columns_mutex.lock()
	var cols: Variant = _columns.get(key)
	_columns_mutex.unlock()
	if cols != null and (cols as Array).size() == size.x * size.z:
		return cols
	var made: Array = []
	made.resize(size.x * size.z)
	for lz in size.z:
		for lx in size.x:
			made[lz * size.x + lx] = TerrainGenerator.column_at(world_seed, origin.x + lx, origin.z + lz)
	_columns_mutex.lock()
	if _columns.size() >= COLUMN_CACHE_MAX:
		_columns.clear()
	_columns[key] = made
	_columns_mutex.unlock()
	return made
