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
## stack (the Highlands) asks for the same columns once per chunk. When it grows big it becomes the old one, and what is
## still asked for moves over.
var _columns: Dictionary = {}
var _columns_old: Dictionary = {}
var _columns_mutex := Mutex.new()
const COLUMN_CACHE_MAX := 320
## Block ids to note when placed (S4-12: blocks that give light, for BlockLights). Set before the terrain
## starts. Only blocks from the ground up are looked at (and all of a structure's): no generated light
## is buried.
var report_ids: Dictionary = {}
var _found: Array = []  # [[cell, id], ...] placed since take_found() last ran
var _found_mutex := Mutex.new()
## Set when the world closes. Voxel Tools finishes every chunk it has queued before a world can go, and
## after a long trip that is thousands: from then on they are left empty, so leaving does not hang.
var closing := false


func _init(p_seed: int = 0, p_overlay: EditOverlay = null) -> void:
	world_seed = p_seed
	overlay = p_overlay
	TerrainGenerator.height_at(world_seed, 0, 0)  # warm the noise cache on this thread


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


func _generate_block(out_buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	out_buffer.fill(TerrainGenerator.AIR, VoxelBuffer.CHANNEL_TYPE)
	if closing:
		return
	if lod != 0:
		return  # VoxelTerrain (blocky) only requests LOD 0
	var size: Vector3i = out_buffer.get_size()
	if Underhaven.exists() and origin.y + size.y <= Underhaven.FROM and size == Vector3i(16, 16, 16):  # S28-1
		var lit: Array = []
		Underhaven.fill(out_buffer, world_seed, origin, report_ids, lit)
		if not lit.is_empty():
			_found_mutex.lock()
			_found.append_array(lit)
			_found_mutex.unlock()
		if overlay != null:
			_apply_overlay(out_buffer, origin, size)
		return
	var cols := _columns_for(origin, size)
	var found: Array = []
	for lz in size.z:
		var z := origin.z + lz
		for lx in size.x:
			var x := origin.x + lx
			# The column (ground height, tree, flower), worked out once; everything above its top is air.
			var col: Dictionary = cols[lz * size.x + lx]
			# S22-3: the plain rock under the ground in one go (block_in_column would say the same, one block at a time).
			var solid := mini(size.y, int(col.h) - 3 - origin.y)
			if solid > 0 and col.site == null and not (col.has("ruin") or col.has("cave") or col.has("deep")):
				var rock: int = col.get("rock_block", TerrainGenerator.STONE) if col.get("rock", false) else TerrainGenerator.STONE
				var sky: Vector2i = col.get("sky", Vector2i(1, 0))
				if sky.x <= sky.y and col.get("rock", false):
					solid = mini(solid, sky.x - origin.y)
				if solid > 0:
					out_buffer.fill_area(rock, Vector3i(lx, 0, lz), Vector3i(lx + 1, solid, lz + 1), VoxelBuffer.CHANNEL_TYPE)
					if rock == TerrainGenerator.STONE and col.has("ore"):
						for y: int in col.ore:
							if y >= origin.y and y < origin.y + solid:
								out_buffer.set_voxel(col.ore[y], lx, y - origin.y, lz, VoxelBuffer.CHANNEL_TYPE)
			else:
				solid = 0
			var last := int(col.top)
			if col.has("bath"):  # S24-1: fifty blocks of plain water (and what stands in it) in one go, for the same reason
				last = int(col.h)
				_fill_bath(out_buffer, col, lx, lz, origin, size.y, found)
			for ly in range(maxi(solid, 0), mini(size.y, last - origin.y + 1)):
				var id := TerrainGenerator.block_in_column(col, x, origin.y + ly, z)
				if id != TerrainGenerator.AIR:
					out_buffer.set_voxel(id, lx, ly, lz, VoxelBuffer.CHANNEL_TYPE)
					if (origin.y + ly >= int(col.h) or col.get("site") != null or col.has("deep")) and report_ids.has(id):
						found.append([Vector3i(x, origin.y + ly, z), id])
	if not found.is_empty():
		_found_mutex.lock()
		_found.append_array(found)
		_found_mutex.unlock()
	if overlay != null:
		_apply_overlay(out_buffer, origin, size)


## S24-1: what is over the bed of column `col` (Bellhaven.column): water up to the sea's height, and its "ruin" in it.
func _fill_bath(out: VoxelBuffer, col: Dictionary, lx: int, lz: int, origin: Vector3i, high: int, found: Array) -> void:
	var a := clampi(int(col.h) + 1 - origin.y, 0, high)
	var b := clampi(TerrainGenerator.SEA_LEVEL + 1 - origin.y, 0, high)
	if b > a:
		out.fill_area(TerrainGenerator.WATER, Vector3i(lx, a, lz), Vector3i(lx + 1, b, lz + 1), VoxelBuffer.CHANNEL_TYPE)
	var part: Dictionary = col.get("ruin", {})
	for y: int in part:
		if y > int(col.h) and y >= origin.y and y < origin.y + high:
			out.set_voxel(part[y], lx, y - origin.y, lz, VoxelBuffer.CHANNEL_TYPE)
			if report_ids.has(part[y]):
				found.append([Vector3i(origin.x + lx, y, origin.z + lz), part[y]])


## The noted blocks (report_ids) placed since the last call: [[cell: Vector3i, id], ...]. A chunk that
## is built again is noted again. Safe to call while workers generate.
func take_found() -> Array:
	_found_mutex.lock()
	var out := _found
	_found = []
	_found_mutex.unlock()
	return out


## S22-1: the land made from now on is worked out anew (a spire of Lightspire has woken).
func forget() -> void:
	_columns_mutex.lock()
	_columns = let_go(_columns)
	_columns_old = let_go(_columns_old)
	_columns_mutex.unlock()



## S27-5: an empty Dictionary in place of `old`, which a worker thread takes apart (thousands of columns took up to 85 ms here).
static func let_go(old: Dictionary) -> Dictionary:
	if old.size() > 200:
		WorkerThreadPool.add_task(func() -> void: old.clear(), false, "old columns")
	return {}


## S22-3: whether the columns of the square at `corner` are worked out already, and working them out ahead (LandScout), on any thread.
func knows(corner: Vector2i) -> bool:
	_columns_mutex.lock()
	var out := _columns.has(corner) or _columns_old.has(corner)
	_columns_mutex.unlock()
	return out


func prepare(corner: Vector2i) -> void:
	if not closing and not knows(corner):
		_columns_for(Vector3i(corner.x, 0, corner.y), Vector3i(16, 16, 16))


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
	if cols == null and _columns_old.has(key):
		cols = _columns_old[key]
		_columns[key] = cols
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
		_columns_old = _columns
		_columns = {}
	_columns[key] = made
	_columns_mutex.unlock()
	return made
