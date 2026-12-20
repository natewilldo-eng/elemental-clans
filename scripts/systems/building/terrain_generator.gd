class_name TerrainGenerator
extends RefCounted
## Deterministic terrain from a seed. Pure functions, no scene or Voxel Tools dependency, so it can
## be tested headless and used identically by host, clients, and (later) a dedicated server.
##
## CHANGING THE OUTPUT OF THIS CLASS CHANGES EVERY EXISTING WORLD: edits are stored on top of this
## terrain. Bump VERSION whenever height_at()/block_at() results change.

const VERSION := 1
const BASE_HEIGHT := 28
const AMPLITUDE := 12

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3

static var _noise_cache: Dictionary = {}
## Voxel Tools worker threads call height_at()/block_at() while the main thread may add a new seed
## to the cache, so every cache access is locked. (Does not affect the generated terrain.)
static var _cache_mutex := Mutex.new()


static func height_at(world_seed: int, x: int, z: int) -> int:
	var n: FastNoiseLite = _noise_for(world_seed)
	return BASE_HEIGHT + roundi(n.get_noise_2d(float(x), float(z)) * AMPLITUDE)


static func block_at(world_seed: int, x: int, y: int, z: int) -> int:
	var h := height_at(world_seed, x, z)
	if y > h:
		return AIR
	if y == h:
		return GRASS
	if y >= h - 3:
		return DIRT
	return STONE


static func _noise_for(world_seed: int) -> FastNoiseLite:
	_cache_mutex.lock()
	var cached: FastNoiseLite = _noise_cache.get(world_seed)
	if cached == null:
		cached = _make_noise(world_seed)
		_noise_cache[world_seed] = cached
	_cache_mutex.unlock()
	return cached


static func _make_noise(world_seed: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = world_seed & 0x7fffffff
	n.frequency = 0.012
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 3
	return n
