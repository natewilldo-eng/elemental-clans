class_name EditOverlay
extends RefCounted
## Thread-safe copy of the block edits, grouped by WorldEditLog chunk, for SeedVoxelGenerator to
## read on Voxel Tools worker threads. Without it, an edited chunk that unloads (player walks away)
## would come back as plain terrain. BuildingController is the only writer; it mirrors every
## applied delta here BEFORE touching the loaded voxels.

var _mutex := Mutex.new()
var _chunks: Dictionary = {}  # chunk key (Vector3i) -> {pos (Vector3i) -> block id}


## Records the block now at `pos`.
func set_block(pos: Vector3i, block_id: int) -> void:
	var key := WorldEditLog.chunk_of(pos)
	_mutex.lock()
	if not _chunks.has(key):
		_chunks[key] = {}
	_chunks[key][pos] = block_id
	_mutex.unlock()


## Block id recorded at `pos`, or WorldEditLog.NO_EDIT if that block was never edited.
func get_block(pos: Vector3i) -> int:
	_mutex.lock()
	var id := int(_chunks.get(WorldEditLog.chunk_of(pos), {}).get(pos, WorldEditLog.NO_EDIT))
	_mutex.unlock()
	return id


## Edits in one chunk as {pos -> block id} (a copy, safe to iterate on any thread).
func chunk_edits(chunk_key: Vector3i) -> Dictionary:
	_mutex.lock()
	var out: Dictionary = _chunks.get(chunk_key, {}).duplicate()
	_mutex.unlock()
	return out


## Replaces everything with the edits of `log` (use after loading a save or a snapshot).
func load_from(log: WorldEditLog) -> void:
	var fresh := {}
	for key in log.chunk_keys():
		fresh[key] = log.chunk_edits(key)
	_mutex.lock()
	_chunks = fresh
	_mutex.unlock()
