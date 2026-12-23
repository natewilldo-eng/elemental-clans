class_name StonePlacer
extends RefCounted
## Where the small memory stones stand in the meadow and the grove (S3-10). Pure functions of the
## seed: every peer finds the same stones without being told. The world is cut into REGION-sized
## squares; each has a stone with chance CHANCE, on open ground, away from the spawn and from
## structures, within FIELD_RADIUS of the origin.
##
## From terrain version 5 each enchanted grove (Glades) has a stone at its middle too.
##
## Verses are dealt out in turn along the stones (row by row, from a place chosen by the seed), so
## each verse turns up at several stones, spread across the field, and players meet it again.

const REGION := 64  # (S5-23: was 112, and FIELD_RADIUS 640: a stone every minute or so of walking)
const CHANCE := 0.8
const FIELD_RADIUS := 960.0
const SPAWN_CLEAR := 28.0
const STRUCTURE_MARGIN := 8

# (Read on a worker thread, where a const Array may not be: AGENTS.md.)
static var _soil: Array = BlockLibrary.SOIL.duplicate()
static var _cache: Dictionary = {}
static var _mutex := Mutex.new()


## Every stone of the world made from `world_seed`, with `verse_count` verses to share out:
## [{key: "s<rx>_<rz>", cell: Vector3i (the stone stands in this air cell, on the ground),
##   verse_index: int (0..verse_count-1)}], in a fixed order. The first time takes some seconds (it looks at
## land far and wide): the game calls it on a worker thread, and may set `job.stop` to give up (then: []).
static func stones(world_seed: int, verse_count: int, job: Dictionary = {}) -> Array:
	if verse_count <= 0:
		return []
	var cache_key := "%d:%d:%d" % [TerrainGenerator.version, world_seed, verse_count]
	_mutex.lock()
	var cached: Variant = _cache.get(cache_key)
	_mutex.unlock()
	if cached != null:
		return cached
	var out: Array = []
	var r := ceili(FIELD_RADIUS / REGION)
	var shift := posmod(TerrainGenerator._hash(world_seed ^ 0x3c6ef372, 7, 11), verse_count)
	for rx in range(-r, r + 1):
		if job.get("stop", false):
			return []
		for rz in range(-r, r + 1):
			var h := TerrainGenerator._hash(world_seed ^ 0x6a09e667, rx, rz)
			if TerrainGenerator._unit(h) >= CHANCE:
				continue
			var x := rx * REGION + 8 + int(TerrainGenerator.roll(world_seed ^ 0x510e527f, rx, rz) * (REGION - 16))
			var z := rz * REGION + 8 + int(TerrainGenerator.roll(world_seed ^ 0x1f83d9ab, rz, rx) * (REGION - 16))
			var d := Vector2(x, z).length()
			if d < SPAWN_CLEAR or d > FIELD_RADIUS or StructurePlacer.near(world_seed, x, z, STRUCTURE_MARGIN):
				continue
			var y := TerrainGenerator.height_at(world_seed, x, z) + 1
			if TerrainGenerator.block_at(world_seed, x, y, z) != TerrainGenerator.AIR \
					or TerrainGenerator.block_at(world_seed, x, y + 1, z) != TerrainGenerator.AIR \
					or not TerrainGenerator.block_at(world_seed, x, y - 1, z) in _soil:
				continue  # a tree, a flower or a rock is in the way
			out.append({"key": "s%d_%d" % [rx, rz], "cell": Vector3i(x, y, z),
				"verse_index": (out.size() + shift) % verse_count})
	# v5: a stone at the middle of each enchanted grove (S4-10), after the others (so theirs stay the same).
	# v6: those of the wider world too, as far out as version 5 had them (Glades.FIELD_RADIUS).
	var all_glades := Glades.glades(world_seed)
	for p: Dictionary in Regions.places_near(world_seed, Vector2.ZERO, Glades.FIELD_RADIUS):
		if p.has("glade"):
			all_glades = all_glades + [p.glade]
	for g: Dictionary in all_glades:
		var c: Vector2i = g.center
		out.append({"key": "glade_" + String(g.key), "cell": Vector3i(c.x, TerrainGenerator.height_at(world_seed, c.x, c.y) + 1, c.y),
			"verse_index": (out.size() + shift) % verse_count})
	_mutex.lock()
	_cache[cache_key] = out
	_mutex.unlock()
	return out

