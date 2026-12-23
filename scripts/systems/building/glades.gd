class_name Glades
extends RefCounted
## Enchanted groves (terrain version 5, S4-10): rare, quiet glades, mostly where the Meadow meets the
## Ancient Grove. A ring of silver-leaved trees around a clearing of flowers, with a memory stone at
## the middle; fireflies at night (GladeEffects), and wild creatures a little easier to befriend.
## Pure functions of the seed, like trees and paths: every peer finds the same glades.
##
## Every world has one within a few minutes' walk of spawn (the first glade); more stand, rarely, in
## the wider world. TerrainGenerator lays out the clearing and the ring; StonePlacer adds the stones.

## The clearing of flowers reaches this far from the middle; the silver trees stand in a ring at RING.
const CLEARING := 6.5
const RING := 10.0
const RING_TREES := 8
## No other trees within this distance of the middle (the ring stands alone).
const CLEAR_OF_TREES := 14.0
## The first glade lies this far from spawn (a few minutes' walk).
const FIRST_MIN := 100.0
const FIRST_MAX := 200.0
## Further glades: one chance in REGION-sized squares, out to FIELD_RADIUS.
const REGION := 320
const CHANCE := 0.35
const FIELD_RADIUS := 960.0
## Where meadow meets grove: grove_weight about BORDER (the first glade looks for the best fit).
const BORDER := 0.4
## Taming inside a glade (PetSync): seconds of patience needed are scaled by PATIENCE_SCALE, and
## visits and games need one fewer (never fewer than one).
const PATIENCE_SCALE := 0.6

static var _cache: Dictionary = {}  # Vector2i(version, seed) -> Array
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var CHECK_RINGS: Array[float] = [CLEARING * 0.5, CLEARING, RING, RING + 2.0]


## The glades of a world: [{center: Vector2i, y: the ground at the middle, key: String, trees: its
## silver trees (ring_trees)}], the first glade first. None before version 5.
static func glades(world_seed: int) -> Array:
	if TerrainGenerator.version < 5:
		return []
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var cached: Variant = _cache.get(key)
	if cached == null:
		cached = _find(world_seed)
		_cache[key] = cached
	_mutex.unlock()
	return cached


## The glade whose ring (out to RING + `margin`) covers column x, z, or {}.
static func at(world_seed: int, x: int, z: int, margin: float = 1.0) -> Dictionary:
	var known := glades(world_seed)
	if TerrainGenerator.version >= 6:
		var place := Regions.place_at(world_seed, x, z)
		if place.has("glade"):
			known = [place.glade]
	for g: Dictionary in known:
		if Vector2(x + 0.5, z + 0.5).distance_to(Vector2(g.center) + Vector2(0.5, 0.5)) <= RING + margin:
			return g
	return {}


## True if a point (world position) is inside a glade: wild creatures there are easier to befriend.
static func inside(world_seed: int, pos: Vector3) -> bool:
	return not at(world_seed, floori(pos.x), floori(pos.z), 0.5).is_empty()


## How much winning a creature's trust takes (PetSpecies.taming_needs for `method`), inside a glade.
static func eased_needs(method: String, needs: float) -> float:
	if method == "patience":
		return needs * PATIENCE_SCALE
	return maxf(1.0, needs - 1.0)


## The silver trees of glade `g`: tree dictionaries as TerrainGenerator uses them (kind "silver").
## `natural`: stand them on the ground before paths and waterfalls (for Regions, where there are none).
static func ring_trees(world_seed: int, g: Dictionary, natural: bool = false) -> Array:
	var out: Array = []
	var turn := TerrainGenerator.roll(world_seed ^ 0x2a3b4c5d, int(g.center.x), int(g.center.y)) * TAU
	for i in RING_TREES:
		var a := turn + TAU * i / RING_TREES
		var x := int(g.center.x) + roundi(cos(a) * RING)
		var z := int(g.center.y) + roundi(sin(a) * RING)
		var size := TerrainGenerator.roll(world_seed ^ 0x11223344, x, z)
		out.append({"x": x, "z": z, "base": (TerrainGenerator._ground_before_falls(world_seed, x, z) if natural else TerrainGenerator.height_at(world_seed, x, z)) + 1,
			"height": 6 + int(size * 3.0), "kind": "silver", "radius": 2})
	return out


static func _find(world_seed: int) -> Array:
	var out: Array = []
	# The first glade: the best spot where meadow meets grove, a few minutes' walk from spawn.
	var best := Vector2i.ZERO
	var best_score := INF
	var turn := TerrainGenerator.roll(world_seed, 4242, 17) * TAU
	for ring in 5:
		var d := lerpf(FIRST_MIN, FIRST_MAX, ring / 4.0)
		for k in 32:
			var a := turn + TAU * k / 32.0
			var c := Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
			if not _fits(world_seed, c):
				continue
			var score := absf(TerrainGenerator.grove_weight(world_seed, c.x, c.y) - BORDER) + d / 2000.0
			if score < best_score:
				best_score = score
				best = c
	if best_score < INF:
		out.append(_glade(world_seed, best, "g0"))
	if TerrainGenerator.version >= 6:
		return out  # further glades are places of the world's regions (Regions)
	# Further glades, rare, at the grove's edge.
	var r := ceili(FIELD_RADIUS / REGION)
	for rx in range(-r, r + 1):
		for rz in range(-r, r + 1):
			if TerrainGenerator._unit(TerrainGenerator._hash(world_seed ^ 0x0badf00d, rx, rz)) >= CHANCE:
				continue
			var c := Vector2i(rx * REGION + 40 + int(TerrainGenerator.roll(world_seed ^ 0x13579bdf, rx, rz) * (REGION - 80)),
				rz * REGION + 40 + int(TerrainGenerator.roll(world_seed ^ 0x2468ace0, rz, rx) * (REGION - 80)))
			if Vector2(c).length() > FIELD_RADIUS or Vector2(c).length() < FIRST_MIN:
				continue
			var w := TerrainGenerator.grove_weight(world_seed, c.x, c.y)
			if w < 0.2 or w > 0.65 or not _fits(world_seed, c):
				continue
			var apart := true
			for g: Dictionary in out:
				if Vector2(g.center).distance_to(Vector2(c)) < 200.0:
					apart = false
			if apart:
				out.append(_glade(world_seed, c, "g%d_%d" % [rx, rz]))
	return out


static func _glade(world_seed: int, c: Vector2i, key: String) -> Dictionary:
	var g := {"center": c, "y": TerrainGenerator.height_at(world_seed, c.x, c.y), "key": key}
	g["trees"] = ring_trees(world_seed, g)
	return g


## True if a glade fits around c: open, fairly level, dry land, off the mountains, away from paths,
## waterfalls and structures.
static func _fits(world_seed: int, c: Vector2i) -> bool:
	if TerrainGenerator.highland_weight(world_seed, c.x, c.y) > 0.0:
		return false
	if StructurePlacer.near(world_seed, c.x, c.y, int(RING) + 6):
		return false
	var mid := TerrainGenerator.height_at(world_seed, c.x, c.y)
	for k in 16:
		var a := TAU * k / 16.0
		for d: float in CHECK_RINGS:
			var x := c.x + roundi(cos(a) * d)
			var z := c.y + roundi(sin(a) * d)
			if TerrainGenerator.is_wet(world_seed, x, z) or TerrainGenerator.highland_weight(world_seed, x, z) > 0.0:
				return false
			if absi(TerrainGenerator.height_at(world_seed, x, z) - mid) > (2 if d <= CLEARING else 3):
				return false
			if not PathPlanner.at(world_seed, x, z).is_empty():
				return false
	return true
