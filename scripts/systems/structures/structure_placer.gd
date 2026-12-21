class_name StructurePlacer
extends RefCounted
## Where a world's structures stand. Deterministic: the same seed always gives the same places, on
## every PC (integer maths only), so every player sees the ruin in the same spot and none of it is
## stored as edits. TerrainGenerator asks this class about every column.
##
## A world has the watchtower, on the first fairly flat site found on rings
## around the spawn meadow, close enough to see from spawn. Its site is flattened to one ground level
## (TerrainGenerator does that), and no generated tree grows within TREE_MARGIN blocks of it.
##
## Changing placement or a structure's data changes generated worlds: treat it as a terrain change
## (TerrainGenerator, VERSIONS): bump TerrainGenerator.VERSION and keep older versions placing exactly
## as before. Placements are cached per seed and terrain version.

const WATCHTOWER := "watchtower"
## The nook behind a waterfall (terrain version 5, TerrainGenerator.waterfalls).
const FALLS_NOOK := "falls_nook"
## Distances from the world origin tried, nearest first.
const RINGS: Array[int] = [34, 40, 46, 52]
## The ground across a site may vary by at most this much before it is flattened.
const MAX_ROUGHNESS := 2
const TREE_MARGIN := 3


## One structure in one world.
class Placement:
	extends RefCounted
	var id: String
	var structure: Structure
	## World position of the structure's local (0, 0, 0): its floor layer, one block above the
	## flattened ground.
	var origin: Vector3i

	## True if column x, z is inside the structure's site, grown by `margin` blocks.
	func covers(x: int, z: int, margin: int = 0) -> bool:
		return x >= origin.x - margin and x < origin.x + structure.size.x + margin \
			and z >= origin.z - margin and z < origin.z + structure.size.z + margin

	## World position of a local position (a marker's pos, say).
	func to_world(local: Vector3i) -> Vector3i:
		return origin + local

	## The middle of the site at floor level, in world space.
	func center() -> Vector3:
		return Vector3(origin) + Vector3(structure.size.x, 0, structure.size.z) * 0.5


static var _placements: Dictionary = {}  # terrain version -> {seed -> Array[Placement]}
static var _structures: Dictionary = {}  # id -> Structure
## Voxel Tools worker threads ask from several threads at once (see TerrainGenerator).
static var _mutex := Mutex.new()


## Every structure in the world made from `world_seed`.
static func placements(world_seed: int) -> Array:
	_mutex.lock()
	var by_seed: Dictionary = _placements.get_or_add(TerrainGenerator.version, {})
	var cached: Variant = by_seed.get(world_seed)
	if cached == null:
		cached = _place_all(world_seed)
		by_seed[world_seed] = cached
	_mutex.unlock()
	return cached


## The structure whose site holds column x, z, or null.
static func at_column(world_seed: int, x: int, z: int) -> Placement:
	for p: Placement in placements(world_seed):
		if p.covers(x, z):
			return p
	return null


## True if column x, z is within `margin` blocks of a structure's site.
static func near(world_seed: int, x: int, z: int, margin: int) -> bool:
	for p: Placement in placements(world_seed):
		if p.covers(x, z, margin):
			return true
	return false


## The structure `id` (loaded once). Null if its data is unusable.
static func structure(id: String) -> Structure:
	_mutex.lock()
	var s: Variant = _structures.get(id)
	if s == null:
		s = Structure.load_id(id, ItemRegistry.load_file())
		_structures[id] = s
	_mutex.unlock()
	return s


static func _place_all(world_seed: int) -> Array:
	var out: Array = []
	var tower := structure(WATCHTOWER)  # (re-entrant lock: Godot's Mutex allows it)
	if tower == null:
		return out
	var p := Placement.new()
	p.id = WATCHTOWER
	p.structure = tower
	p.origin = _find_site(world_seed, tower.size)
	out.append(p)
	var nook := structure(FALLS_NOOK)
	if nook != null:
		for f: Dictionary in TerrainGenerator.waterfalls(world_seed):  # (none before version 5)
			var n := Placement.new()
			n.id = FALLS_NOOK
			n.structure = nook
			n.origin = TerrainGenerator.nook_origin(f)
			out.append(n)
	return out


## The first site on RINGS (8 directions each, starting from a direction the seed picks) whose ground
## varies by at most MAX_ROUGHNESS; otherwise the smoothest one tried. Returns the structure origin.
static func _find_site(world_seed: int, size: Vector3i) -> Vector3i:
	var dirs: Array[Vector2i] = [Vector2i(10, 0), Vector2i(7, 7), Vector2i(0, 10), Vector2i(-7, 7),
		Vector2i(-10, 0), Vector2i(-7, -7), Vector2i(0, -10), Vector2i(7, -7)]
	var start := floori(TerrainGenerator.roll(world_seed, 4242, 17) * 8.0) % 8
	var best := Vector3i.ZERO
	var best_rough := 1 << 30
	for r in RINGS:
		for k in range(8):
			var d := dirs[(start + k) % 8]
			# Integer maths only: the same site on every PC.
			var cx := floori(d.x * r / 10.0)
			var cz := floori(d.y * r / 10.0)
			var ox := cx - floori(size.x / 2.0)
			var oz := cz - floori(size.z / 2.0)
			var lo := 1 << 30
			var hi := -(1 << 30)
			for z in range(oz, oz + size.z):
				for x in range(ox, ox + size.x):
					var h := TerrainGenerator.height_before_paths(world_seed, x, z)  # (paths are worked out from the sites)
					lo = mini(lo, h)
					hi = maxi(hi, h)
			var site := Vector3i(ox, hi + 1, oz)
			if hi - lo <= MAX_ROUGHNESS:
				return site
			if hi - lo < best_rough:
				best_rough = hi - lo
				best = site
	return best
