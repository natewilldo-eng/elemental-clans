class_name Lightspire
extends RefCounted
## S22-1 (terrain version 14): Lightspire, the sixth land (docs/LIGHTSPIRE.md): an island in the middle of the first sea, with spires of
## crystal. Pure functions of the seed and of `lit`, which spires burn. Five stand round the rim, each with its own district, and the great
## one in the middle. Where a spire is dark, all crystal of its district is; when it burns the whole district does, and there is a camp.
##
##   Lightspire.on(seed, x, z)     -> true on the island (its beaches too)
##   Lightspire.sites(seed)        -> [{i, at: Vector2i, level, heart: Vector3i, way: Vector3i (from the spire over the heart to the camp)}]
##   Lightspire.district(seed, x, z) -> the spire (0 to 5) whose light falls here
##   Lightspire.changes(seed, i)   -> [[cell, block], ...]: all that is different once spire i burns
##
## Relit districts are no world edits: the host keeps `lit` (LightspireSync), guests hear of it in `welcome`, before any land is made.
## Worlds where somebody had changed something here before there was an island stay version 13 (may_rise).

## Spires round the rim, and the great one, which is the last.
const RIM := 5
const GREAT := 5
## About how far the shore is from the middle, and by how much that varies.
const RADIUS := 150.0
const WOBBLE := 24.0
## How far out the rim's spires stand.
const OUT := 86.0
## The level ground round a spire, and how far it takes to meet the land again.
const FLAT := 17.0
const FLAT_GREAT := 24.0
const EDGE := 14.0
## From the middle of a spire to its heartstone.
const HEART_OUT := 9
const HEART_OUT_GREAT := 15
## How high the spires are over their ground.
const TALL := 31.0
const TALL_GREAT := 62.0
## The small crystals: at most one to a square.
const SMALL_CELL := 18
## The middle of the island is the great spire's.
const MIDDLE := 38.0

## Which spires burn: i -> true. Replaced as a whole, never changed in place: the land is made on many threads.
static var lit: Dictionary = {0: true}
static var _sites: Dictionary = {}  # Vector2i(version, seed) -> Array
static var _crystals: Dictionary = {}  # the same -> {Vector2i(x, z): {y: true}}
static var _mutex := Mutex.new()


## Sets which spires burn (from a save or the host: anything goes). The one where you land always does.
static func light(which: Variant) -> void:
	var out := {0: true}
	if which is Array:
		for w: Variant in which:
			var i := -1
			if w is String and (w as String).length() == 2 and (w as String).begins_with("l"):
				i = (w as String).substr(1).to_int() if (w as String).substr(1).is_valid_int() else -1
			elif w is int or w is float and is_finite(float(w)):
				i = int(w)
			if i >= 0 and i <= GREAT:
				out[i] = true
	lit = out


## The spires that burn, as `welcome` sends them.
static func words() -> Array:
	return lit.keys().map(func(i: int) -> String: return "l%d" % i)


static func center(world_seed: int) -> Vector2:
	return TerrainGenerator.first_sea_center(world_seed)


## How far x, z is out from the island's shore: below 0 on it.
static func shore(world_seed: int, x: int, z: int) -> float:
	var d := Vector2(x, z).distance_to(center(world_seed))
	if d > RADIUS + WOBBLE + 40.0 or d < RADIUS - WOBBLE - 40.0:
		return d - RADIUS
	return d - RADIUS - TerrainGenerator._noises_for(world_seed).bumps.get_noise_2d(x * 0.28 + 700.0, z * 0.28) * WOBBLE


static func on(world_seed: int, x: int, z: int) -> bool:
	return TerrainGenerator.version >= 14 and shore(world_seed, x, z) < 0.0


## 0 off the island, 1 well inside it.
static func weight(world_seed: int, x: int, z: int) -> float:
	return 1.0 - smoothstep(-24.0, 6.0, shore(world_seed, x, z)) if TerrainGenerator.version >= 14 else 0.0


static func district(world_seed: int, x: int, z: int) -> int:
	var c := center(world_seed)
	var p := Vector2(x, z)
	if p.distance_to(c) < MIDDLE:
		return GREAT
	return posmod(roundi((p - c).angle_to(-c) / TAU * -RIM), RIM)


## Whether x, z lies in the light: the district's spire burns.
static func is_lit(world_seed: int, x: int, z: int) -> bool:
	return lit.has(district(world_seed, x, z))


# --- The ground ---------------------------------------------------------------------------------

## The ground of the island at x, z.
static func ground(world_seed: int, x: int, z: int) -> int:
	var h := _bare(world_seed, x, z)
	for s: Dictionary in sites(world_seed):
		var flat := FLAT_GREAT if s.i == GREAT else FLAT
		var d := Vector2(x, z).distance_to(s.at)
		if d < flat + EDGE:
			return roundi(lerpf(s.level, h, smoothstep(flat, flat + EDGE, d)))
	return h


## The same before the ground round the spires was levelled: up from the shore in broad steps, with its beaches and cliffs (Coast).
static func _bare(world_seed: int, x: int, z: int) -> int:
	var n := TerrainGenerator._noises_for(world_seed)
	var deep := -shore(world_seed, x, z)
	var v := 5.0 + 15.0 * smoothstep(10.0, 130.0, deep) + n.hills.get_noise_2d(x * 1.7, z * 1.7) * 8.0 * smoothstep(20.0, 70.0, deep)
	var step := v / 5.0
	var k := floorf(step)
	v = (k + smoothstep(0.4, 1.0, step - k)) * 5.0 + n.bumps.get_noise_2d(x, z) * 0.9
	var h := maxi(TerrainGenerator.SEA_LEVEL + 3, TerrainGenerator.SEA_LEVEL + roundi(v))
	var s := TerrainGenerator.out_to_sea(world_seed, x, z)
	return Coast._raw(world_seed, x, z, h, 0.0, s) if s > -Coast.INLAND else h


static func sites(world_seed: int) -> Array:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var known: Variant = _sites.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var c := center(world_seed)
	var out: Array = []
	for i in RIM + 1:
		var way := -c.normalized().rotated(TAU * i / RIM)
		var at := Vector2i((c + way * (OUT + 8.0 * (TerrainGenerator.roll(world_seed ^ 0x11657, i, 3) - 0.5))).round()) if i != GREAT else Vector2i(c.round())
		if i == GREAT:
			way = -c.normalized()
		var dir := Vector3i(signi(roundi(way.x * 100)), 0, 0) if absf(way.x) > absf(way.y) else Vector3i(0, 0, signi(roundi(way.y * 100)))
		var level := _bare(world_seed, at.x, at.y)
		var heart := Vector3i(at.x, level + 1, at.y) + dir * (HEART_OUT_GREAT if i == GREAT else HEART_OUT)
		out.append({"i": i, "at": at, "level": level, "heart": heart, "way": dir})
	_mutex.lock()
	_sites[key] = out
	_mutex.unlock()
	return out


# --- Crystals -----------------------------------------------------------------------------------

## Every cell of crystal on the island: Vector2i(x, z) -> {y: true}. (Not a copy.)
static func crystals(world_seed: int) -> Dictionary:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	if not _crystals.has(key):  # (whoever asks first makes them; the others wait)
		_mutex.unlock()
		var all := sites(world_seed)
		var made := _grow(world_seed, all)
		_mutex.lock()
		if not _crystals.has(key):
			_crystals[key] = made
	var out: Dictionary = _crystals[key]
	_mutex.unlock()
	return out


static func _grow(world_seed: int, all: Array) -> Dictionary:
	var cells := {}
	var salt := world_seed ^ 0x5b17e5
	for s: Dictionary in all:
		var great: bool = s.i == GREAT
		var base := Vector3(s.at.x, s.level, s.at.y)
		var tall := TALL_GREAT if great else TALL + 6.0 * (TerrainGenerator.roll(salt, s.i, 1) - 0.5)
		var turn := TerrainGenerator.roll(salt, s.i, 2) * TAU
		_prism(cells, base, Vector3(cos(turn) * 0.05, 1.0, sin(turn) * 0.05), tall, 6.6 if great else 3.3)
		var round_it := 9 if great else 6
		for k in round_it:
			var a := turn + TAU * (k + 0.5 * TerrainGenerator.roll(salt ^ 7, s.i, k)) / round_it
			var out := Vector3(cos(a), 0.0, sin(a))
			if out.dot(Vector3(s.way)) > 0.72:
				continue  # (the way to the heartstone is open)
			var r := TerrainGenerator.roll(salt ^ 11, s.i, k)
			_prism(cells, base + out * (7.5 if great else 3.6), out * (0.28 + 0.3 * r) + Vector3.UP, (16.0 + 17.0 * r) if great else (8.0 + 8.0 * r), (2.3 + r) if great else (1.4 + 0.6 * r))
	var c := Vector2i(center(world_seed))
	var reach := ceili((RADIUS + WOBBLE) / SMALL_CELL)
	var mid := Vector2i(floori(float(c.x) / SMALL_CELL), floori(float(c.y) / SMALL_CELL))
	for cz in range(mid.y - reach, mid.y + reach + 1):
		for cx in range(mid.x - reach, mid.x + reach + 1):
			if TerrainGenerator.roll(salt ^ 21, cx, cz) > 0.5:
				continue
			var at := Vector2i(cx * SMALL_CELL + 4 + int(TerrainGenerator.roll(salt ^ 22, cx, cz) * (SMALL_CELL - 8)), cz * SMALL_CELL + 4 + int(TerrainGenerator.roll(salt ^ 23, cx, cz) * (SMALL_CELL - 8)))
			if shore(world_seed, at.x, at.y) > -14.0 or all.any(func(s: Dictionary) -> bool: return Vector2(at).distance_to(s.at) < (FLAT_GREAT if s.i == GREAT else FLAT) + 6.0):
				continue
			var base := Vector3(at.x, ground(world_seed, at.x, at.y), at.y)
			for k in 1 + int(TerrainGenerator.roll(salt ^ 24, cx, cz) * 3.0):
				var a := TAU * TerrainGenerator.roll(salt ^ (25 + k), cx, cz)
				var r := TerrainGenerator.roll(salt ^ (35 + k), cx, cz)
				var out := Vector3(cos(a), 0.0, sin(a))
				_prism(cells, base + out * (1.6 if k > 0 else 0.0), out * (0.15 + 0.4 * r) + Vector3.UP, 3.0 + 6.5 * r * (1.0 if k == 0 else 0.6), 0.8 + 0.9 * r)
	return cells


## Adds a six-sided crystal: from a little under `base` along `way`, `length` long, `wide` from its middle to a side, with a point.
static func _prism(cells: Dictionary, base: Vector3, way: Vector3, length: float, wide: float) -> void:
	var dir := way.normalized()
	var foot := base - dir * 3.0
	var full := length + 3.0
	var u := dir.cross(Vector3(0.31, 0.0, 0.95)).normalized()
	var v := dir.cross(u)
	var a := foot.min(foot + dir * full) - Vector3.ONE * (wide * 1.2 + 1.0)
	var b := foot.max(foot + dir * full) + Vector3.ONE * (wide * 1.2 + 1.0)
	for z in range(floori(a.z), ceili(b.z) + 1):
		for x in range(floori(a.x), ceili(b.x) + 1):
			for y in range(floori(a.y), ceili(b.y) + 1):
				var rel := Vector3(x, y, z) - foot
				var t := rel.dot(dir)
				if t < 0.0 or t > full:
					continue
				var p := rel.dot(u)
				var q := rel.dot(v) * 0.866
				if maxf(absf(p), maxf(absf(p * 0.5 + q), absf(p * 0.5 - q))) <= maxf(0.45, wide * minf(1.0, (full - t) / (full * 0.3))):
					(cells.get_or_add(Vector2i(x, z), {}) as Dictionary)[y] = true


# --- What it is made of -------------------------------------------------------------------------

## Column x, z of the island, as TerrainGenerator._column_v4 gives columns; its ground is at `h`. `burns`: whether the district's
## spire does (null: as it is now).
static func column(world_seed: int, x: int, z: int, h: int, burns: Variant = null) -> Dictionary:
	var home := district(world_seed, x, z)
	var bright: bool = lit.has(home) if burns == null else burns
	var coast := Coast.surface(world_seed, x, z, h)
	var r := TerrainGenerator.roll(world_seed ^ 0x3f11c9, x, z)
	var plant := TerrainGenerator.AIR
	var top_block: int = TerrainGenerator.GLIMMER_TURF
	var ruin := {}
	var col := {"h": h, "top": h, "tree": {}, "trees": [], "flower": false, "plant": plant, "site": null, "sky": Vector2i(1, 0), "falls": {},
		"rock": true, "rock_block": TerrainGenerator.SPIRESTONE}
	if coast.has("ground"):
		top_block = coast.ground
		plant = coast.get("plant", TerrainGenerator.AIR)
		if not coast.get("rock", false):
			col.rock = false
			col["under"] = coast.get("under", TerrainGenerator.SAND)
	else:
		var n := TerrainGenerator._noises_for(world_seed)
		if absf(n.rivers.get_noise_2d(x * 6.0, z * 6.0)) < 0.022:
			top_block = TerrainGenerator.LIGHT_VEIN if bright else TerrainGenerator.DULL_VEIN
		elif n.cliffs.get_noise_2d(x * 2.0, z * 2.0) + r * 0.2 > 0.45:
			top_block = TerrainGenerator.SPIRESTONE
		var thick := 0.10 if n.flowers.get_noise_2d(x, z) > 0.18 else 0.008
		if r < thick:
			plant = TerrainGenerator.LIGHT_SHARDS if bright else TerrainGenerator.DARK_SHARDS
	for s: Dictionary in sites(world_seed):
		var d := Vector2i(x - s.at.x, z - s.at.y)
		if absi(d.x) > 26 or absi(d.y) > 26:
			continue
		var heart: Vector3i = s.heart
		var from_heart := Vector2(x - heart.x, z - heart.z)
		if from_heart.length() < 3.3:
			top_block = TerrainGenerator.SPIRE_BRICKS
			plant = TerrainGenerator.AIR
		if x == heart.x and z == heart.z:
			ruin[h + 1] = TerrainGenerator.HEARTSTONE_LIT if bright else TerrainGenerator.HEARTSTONE
		if s.i != GREAT:
			var way: Vector3i = s.way
			var along := int(from_heart.x) * way.x + int(from_heart.y) * way.z
			var across := int(from_heart.x) * -way.z + int(from_heart.y) * way.x
			if along >= 3 and along <= 9 and absi(across) <= 5:
				plant = TerrainGenerator.AIR
				if bright:
					_camp(ruin, h, along, across, way)
	var crystal: Dictionary = crystals(world_seed).get(Vector2i(x, z), {})
	for y: int in crystal:
		if not ruin.has(y):
			ruin[y] = TerrainGenerator.LIGHT_CRYSTAL if bright else TerrainGenerator.DARK_CRYSTAL
	if ruin.has(h + 1):
		plant = TerrainGenerator.AIR
	col["ground"] = top_block
	if plant != TerrainGenerator.AIR:
		col.plant = plant
		col.flower = true
		col.top = h + 1
	if not ruin.is_empty():
		col["ruin"] = ruin
		col.top = maxi(int(col.top), ruin.keys().max() as int)
		col["deep"] = true  # (its lights are looked for everywhere)
	if h < TerrainGenerator.SEA_LEVEL:
		col["water"] = true
		col["surf"] = coast.get("surf", false)
		col.top = maxi(int(col.top), TerrainGenerator.SEA_LEVEL)
	return col


## The camp of a spire that burns: a roof on four posts, two beds, a hearth, a chest and lamps. `along`: from the heartstone outwards.
static func _camp(ruin: Dictionary, h: int, along: int, across: int, way: Vector3i) -> void:
	var side := absi(across)
	if along in [4, 8] and side == 4:
		for y in range(1, 4):
			ruin[h + y] = TerrainGenerator.SPIRE_BRICKS
	if along >= 4 and along <= 8 and side <= 4:
		ruin[h + 4] = BlockLibrary.PLANK_SLAB
	if side == 2 and along == 6:
		ruin[h + 1] = BlockLibrary.BED
	elif side == 2 and along == 7:
		ruin[h + 1] = BlockLibrary.BED_HEAD
	elif side == 0 and along == 6:
		ruin[h + 1] = BlockLibrary.HEARTH
	elif across == 0 and along == 8:
		ruin[h + 1] = BlockLibrary.CHEST + BlockLibrary.DIRS.find(way)
	elif across == 4 and along == 6 or side == 5 and along == 3:
		ruin[h + 1] = TerrainGenerator.CRYSTAL_LAMP


## Where somebody wakes in the camp of spire `i`: standing on the paving before its heartstone.
static func camp_spot(world_seed: int, i: int) -> Vector3:
	var s: Dictionary = sites(world_seed)[i]
	return Vector3(s.heart as Vector3i + (s.way as Vector3i) * 2) + Vector3(0.5, 0.05, 0.5)


## All that spire `i` changes when it begins to burn: [[cell, block], ...], from its heart outwards. Takes a second or so: ask on a worker thread.
static func changes(world_seed: int, i: int) -> Array:
	var out: Array = []
	var c := center(world_seed)
	var reach := ceili(RADIUS + WOBBLE)
	var heart: Vector3i = sites(world_seed)[i].heart
	for z in range(int(c.y) - reach, int(c.y) + reach + 1):
		for x in range(int(c.x) - reach, int(c.x) + reach + 1):
			if district(world_seed, x, z) != i or not on(world_seed, x, z):
				continue
			var h := TerrainGenerator.height_at(world_seed, x, z)
			var now := column(world_seed, x, z, h, true)
			var before := column(world_seed, x, z, h, false)
			if now.ground == before.ground and now.plant == before.plant and not now.has("ruin"):
				continue
			for y in range(h - 6, maxi(int(now.top), int(before.top)) + 1):
				var b := TerrainGenerator.block_in_column(now, x, y, z)
				if b != TerrainGenerator.block_in_column(before, x, y, z):
					out.append([Vector3i(x, y, z), b])
	out.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3i).distance_squared_to(heart) < (b[0] as Vector3i).distance_squared_to(heart))
	return out


# --- Worlds from before there was an island -----------------------------------------------------

## Whether the island can come up in a world where the cells of `edits` have been changed.
static func may_rise(world_seed: int, edits: Array) -> bool:
	return not edits.any(func(e: Vector3i) -> bool: return shore(world_seed, e.x, e.z) < 12.0)


## A place at sea off the island's shore for what would be inside it at `at`; `at` itself if it would not.
static func clear_of(world_seed: int, at: Vector3) -> Vector3:
	if shore(world_seed, floori(at.x), floori(at.z)) > 10.0:
		return at
	var c := center(world_seed)
	var way := (Vector2(at.x, at.z) - c).normalized()
	var p := c + (way if way != Vector2.ZERO else Vector2.RIGHT) * (RADIUS + WOBBLE + 14.0)
	return Vector3(p.x, maxf(at.y, TerrainGenerator.SEA_LEVEL + 1.0), p.y)
