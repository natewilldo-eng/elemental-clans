class_name TerrainGenerator
extends RefCounted
## Deterministic terrain from a seed. Pure functions, no scene or Voxel Tools dependency, so it can
## be tested headless and used identically by host, clients, and (later) a dedicated server.
##
## VERSIONS. Edits are stored on top of this terrain, so a world must always be built by the terrain
## version that made it. Every world records its version (saves: terrain_version; joining players
## learn it in `welcome`), and the game keeps every version from OLDEST_SUPPORTED to VERSION working:
## `version` is the one in use for the current world (use_version()).
##
## To change the terrain: bump VERSION, put every change behind `if version >= <new VERSION>:` so older
## versions give exactly what they gave before, add golden values for the new version in
## tests/test_terrain.gd (never edit an old version's), keep MultiplayerManager.TERRAIN_VERSION equal
## to VERSION and bump MultiplayerManager.PROTOCOL_VERSION. Dropping an old version (raising
## OLDEST_SUPPORTED) makes its worlds unopenable: don't, unless you mean to.
##
## Version 2, Sunlit Meadows: broad rolling hills with small bumps, groves of round-topped trees,
## patches of wildflowers, and a clear meadow around the world origin where players start.
## Version 3: hand-built structures (StructurePlacer, data/structures/): the watchtower, on ground
## flattened under it, with no trees close by. height_at() is unchanged (it is the natural ground).

## The newest terrain version: new worlds are made with it.
const VERSION := 3
## The oldest version this game can still build. Worlds from before it (v1, v2: Spike 1 and the first
## Spike 2 builds) are refused with a clear message.
const OLDEST_SUPPORTED := 3
const BASE_HEIGHT := 28
## How far the broad hills rise and fall from BASE_HEIGHT, and the small bumps on top of them.
const HILL_AMPLITUDE := 9.0
const BUMP_AMPLITUDE := 2.0

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const LOG := 6
const LEAVES := 7
const FLOWER := 9

## Trees: at most one per TREE_CELL x TREE_CELL square of columns, with its trunk kept away from the
## square's edges so its crown (radius 2) never crosses into a neighbouring square.
const TREE_CELL := 8
const TREE_MIN_HEIGHT := 4
const TREE_MAX_HEIGHT := 6
## No trees within this many blocks of the origin: players spawn there.
const CLEARING_RADIUS := 12

## The noises one seed uses. An object, not an Array, so worker threads can share it safely.
class Noises:
	extends RefCounted
	var hills: FastNoiseLite
	var bumps: FastNoiseLite
	var groves: FastNoiseLite
	var flowers: FastNoiseLite

## The terrain version of the world being played (see VERSIONS above). Set with use_version() before
## the world's terrain is built; worker threads only read it.
static var version := VERSION
static var _noise_cache: Dictionary = {}
## Voxel Tools worker threads call height_at()/block_at() while the main thread may add a new seed
## to the cache, so every cache access is locked. (Does not affect the generated terrain.)
static var _cache_mutex := Mutex.new()


## True if this game can build terrain version `v`.
static func supports(v: Variant) -> bool:
	return v is int and v >= OLDEST_SUPPORTED and v <= VERSION


## Builds terrain as version `v` from now on (a supported version; anything else is refused and
## returns false). Call before the world's terrain is generated.
static func use_version(v: int) -> bool:
	if not supports(v):
		push_error("TerrainGenerator: version %d is not supported" % v)
		return false
	version = v
	return true


## Height of the ground (the grass block) at column x, z.
static func height_at(world_seed: int, x: int, z: int) -> int:
	var n := _noises_for(world_seed)
	var hills: float = n.hills.get_noise_2d(float(x), float(z)) * HILL_AMPLITUDE
	var bumps: float = n.bumps.get_noise_2d(float(x), float(z)) * BUMP_AMPLITUDE
	return BASE_HEIGHT + roundi(hills + bumps)


## Block id at x, y, z.
static func block_at(world_seed: int, x: int, y: int, z: int) -> int:
	return block_in_column(column_at(world_seed, x, z), x, y, z)


## Everything about column x, z that block_in_column() needs, computed once per column:
## {h: natural ground height, top: highest non-air y, tree: tree_in_cell() result or {}, flower: bool,
## site: the StructurePlacer.Placement whose site holds this column, or null}.
static func column_at(world_seed: int, x: int, z: int) -> Dictionary:
	var h := height_at(world_seed, x, z)
	var tree := tree_in_cell(world_seed, floori(float(x) / TREE_CELL), floori(float(z) / TREE_CELL))
	var top := h
	if not tree.is_empty() and absi(x - int(tree.x)) <= 2 and absi(z - int(tree.z)) <= 2:
		top = maxi(top, int(tree.base) + int(tree.height))
	var site := StructurePlacer.at_column(world_seed, x, z)
	if site != null:
		return {"h": h, "top": site.origin.y + site.structure.size.y - 1, "tree": {}, "flower": false, "site": site}
	var flower := _has_flower(world_seed, x, z)
	if flower:
		top = maxi(top, h + 1)
	return {"h": h, "top": top, "tree": tree, "flower": flower, "site": null}


## Block id at x, y, z given that column's column_at() result.
static func block_in_column(col: Dictionary, x: int, y: int, z: int) -> int:
	var h: int = col.h
	var site: StructurePlacer.Placement = col.site
	if site != null:
		# A structure's site: flattened ground (grass on dirt) up to its floor, then the structure.
		var base := site.origin.y
		if y >= base:
			return site.structure.block_at(Vector3i(x, y, z) - site.origin)
		if y == base - 1:
			return GRASS
		if y >= base - 4:
			return DIRT
		return STONE if y <= h else DIRT
	if y <= h:
		if y == h:
			return GRASS
		return DIRT if y >= h - 3 else STONE
	var tree: Dictionary = col.tree
	if not tree.is_empty():
		var part := tree_block(tree, x, y, z)
		if part != AIR:
			return part
	if col.flower and y == h + 1:
		return FLOWER
	return AIR


## The tree in square (cx, cz) of TREE_CELL columns, or {} if it has none:
## {x, z: trunk column, base: first trunk block y, height: trunk length}.
static func tree_in_cell(world_seed: int, cx: int, cz: int) -> Dictionary:
	var n := _noises_for(world_seed)
	var center := Vector2((cx + 0.5) * TREE_CELL, (cz + 0.5) * TREE_CELL)
	if center.length() < CLEARING_RADIUS + TREE_CELL / 2.0:
		return {}
	# Groves: a slow noise makes some areas wooded and leaves others open meadow.
	var grove: float = n.groves.get_noise_2d(center.x, center.y)
	var chance := clampf(0.06 + grove * 0.9, 0.0, 0.75)
	var r := _hash(world_seed, cx, cz)
	if _unit(r) >= chance:
		return {}
	var tx := cx * TREE_CELL + 2 + (r >> 8) % (TREE_CELL - 4)
	var tz := cz * TREE_CELL + 2 + (r >> 16) % (TREE_CELL - 4)
	if StructurePlacer.near(world_seed, tx, tz, StructurePlacer.TREE_MARGIN):
		return {}  # no trees crowding a structure
	var height := TREE_MIN_HEIGHT + (r >> 24) % (TREE_MAX_HEIGHT - TREE_MIN_HEIGHT + 1)
	return {"x": tx, "z": tz, "base": height_at(world_seed, tx, tz) + 1, "height": height}


## LOG, LEAVES or AIR for `tree` ({x, z, base, height}, as tree_in_cell() gives) at x, y, z. Saplings
## that grow (SaplingGrower) use the same shape.
static func tree_block(tree: Dictionary, x: int, y: int, z: int) -> int:
	var dx := absi(x - int(tree.x))
	var dz := absi(z - int(tree.z))
	var top: int = int(tree.base) + int(tree.height) - 1  # last trunk block
	if dx == 0 and dz == 0 and y >= int(tree.base) and y <= top:
		return LOG
	# A rounded crown: three wide layers around the top of the trunk (corners cut), a small cap.
	var layer := y - top
	if layer >= -2 and layer <= 0 and dx <= 2 and dz <= 2 and not (dx == 2 and dz == 2):
		return LEAVES
	if layer == 1 and dx <= 1 and dz <= 1:
		return LEAVES
	return AIR


static func _has_flower(world_seed: int, x: int, z: int) -> bool:
	var n := _noises_for(world_seed)
	var patch: float = n.flowers.get_noise_2d(float(x), float(z))
	var r := _unit(_hash(world_seed ^ 0x5f3759df, x, z))
	if patch > 0.3:
		return r < 0.35  # a patch of wildflowers
	return r < 0.012     # the odd one on its own


## 0..1 from three ints, the same every time: a repeatable roll for drops and sapling growth.
static func roll(s: int, a: int, b: int) -> float:
	return _unit(_hash(s, a, b))


## A deterministic, well-mixed non-negative int from three ints (same on every PC and run). Every
## product stays below 2^63, so nothing overflows.
static func _hash(s: int, a: int, b: int) -> int:
	var h := (s & 0x7fffffff) * 0x27D4EB2D + (a & 0x7fffffff) * 0x165667B1 + (b & 0x7fffffff) * 0x1B873593
	h = (h ^ (h >> 15)) & 0xffffffff
	h = (h * 0x2C1B3C6D) & 0xffffffff
	h = h ^ (h >> 13)
	return h & 0x7fffffff


## 0..1 from a _hash() result.
static func _unit(h: int) -> float:
	return float(h % 1000003) / 1000003.0


## The noises for a seed, made once and cached.
static func _noises_for(world_seed: int) -> Noises:
	_cache_mutex.lock()
	var cached: Noises = _noise_cache.get(world_seed)
	if cached == null:
		cached = _make_noises(world_seed)
		_noise_cache[world_seed] = cached
	_cache_mutex.unlock()
	return cached


static func _make_noises(world_seed: int) -> Noises:
	var s := world_seed & 0x7fffffff
	var hills := FastNoiseLite.new()
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.seed = s
	hills.frequency = 0.006
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 4
	var bumps := FastNoiseLite.new()
	bumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bumps.seed = s ^ 0x1234
	bumps.frequency = 0.04
	bumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	var groves := FastNoiseLite.new()
	groves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	groves.seed = s ^ 0x2345
	groves.frequency = 0.012
	groves.fractal_type = FastNoiseLite.FRACTAL_NONE
	var flowers := FastNoiseLite.new()
	flowers.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	flowers.seed = s ^ 0x3456
	flowers.frequency = 0.05
	flowers.fractal_type = FastNoiseLite.FRACTAL_NONE
	var out := Noises.new()
	out.hills = hills
	out.bumps = bumps
	out.groves = groves
	out.flowers = flowers
	return out
