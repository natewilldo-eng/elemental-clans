class_name Sandhallow
extends RefCounted
## S27-1 (terrain version 18): Sandhallow, the tenth land (docs/SANDHALLOW.md): dunes alone in the open sea beyond Hoarfell, and a city asleep under them:
## houses full of air with passages from one to the next, towers that look out of the sand, and a dry fountain at the bottom of a great hollow. Pure
## functions of the seed. Only open sea is changed.
##
##   Sandhallow.center(seed)          -> Vector2: the dry fountain, in the middle
##   Sandhallow.on(seed, x, z)        -> true on its land
##   Sandhallow.ground(seed, x, z, was)  its height there, where the sea bed was at `was`
##   Sandhallow.column(seed, x, z, h)    a column of it, as TerrainGenerator._column_v4 gives columns
##   Sandhallow.camp_spot(seed, i)    -> Vector3: where one stands beside the well of camp i (0: by the shore, 1: behind the city)
##   Sandhallow.lamps(seed), chests(seed)   what lies under the sand
##
## Worlds where somebody had changed something there before stay version 17 (may_rise).

const REACH := 122.0
## Where the land ends, and how far the city goes from its middle.
const LAND := 98.0
const CITY := 46.0
## The floor of the city, and the sand over it.
const STREET := 24
const OVER := 33.0
const DUNES := 27.0
const HIGHEST := 15.0
## From crest to crest (blocks), and which part of that is the long slope.
const WAVE := 46.0
const GENTLE := 0.72
## The hollow round the fountain: flat to here, and up to the sand's own height there.
const FLAT := 9.5
const RIM := 20.0
## The houses: from middle to middle, and half as wide as one is.
const PITCH := 15
const HALF := 5
## S27-2: the skiff run: how far from the middle it goes round the land, from and to which angle (off the way of the avenue), and its canyons: where, half as
## wide as one is, how deep down, and the ramp before it.
const RUN := 72.0
const RUN_FROM := 3.32
const RUN_TO := 5.83
const GAP := 2.6
const GAP_FLOOR := 25.0
const RAMP := 10.0
const RAMP_HIGH := 2.8
## S27-2: the filling hall: its place in the grid of houses, and how high above the floor its three niches are.
const HALL := Vector2i(2, 2)
const HALL_HALF := 6
const HALL_HIGH := 27
## S27-3: the Sink, a great bowl of nothing but sand beside the city, where Madam Gilt digs: how far out, how wide the bowl is, and what is kept clear.
const SINK := 67.0
const SINK_WIDE := 16.0
const SINK_CLEAR := 27.0
const SINK_ROOM := 34.0
const SINK_LOW := 26.0
const SINK_RIM := 32.0
## Her camp on its rim, towards the avenue: how far from the middle of the Sink, and how wide it lies level.
const DIG := 34.0
const DIG_WIDE := 8.5
const CAMPS := 2
const CAMP := 7.0
const OPEN := 45.0
const TRIES := 420

# (Not const: the terrain is made on many threads, see Ruins.AROUND.)
static var _ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
static var _gaps: Array[float] = [3.95, 4.62, 5.35]
static var _niches: Array[int] = [6, 12, 18]
static var _niche_ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]
static var _centers: Dictionary = {}  # seed -> Vector2
static var _built: Dictionary = {}  # seed -> {cells: {Vector2i: {y: block}}, lamps, chests}
static var _lanes: Dictionary = {}
static var _pools: Dictionary = {}
static var _stood: Dictionary = {}  # seed -> watchers()
static var _mutex := Mutex.new()
## S27-4: the spring runs, and the land is green (SpringSync). What the seed puts here goes by it; `welcome` says it as "green".
static var green := false
static var _wet: Dictionary = {}  # seed -> {Vector2i: {y: block}}: water, palms and the stone over the way down, once it is green
const WORD := "green"
## How wide the water of an oasis is, and how far it makes the sand green.
const OASIS := 4.3
const OASIS_GREEN := 14.0
## The stone over the way down, in the middle of the Sink.
const SEAL := 3.3


static func exists() -> bool:
	return TerrainGenerator.version >= 18


# --- Where --------------------------------------------------------------------------------------

## The `n`-th place where it might be: round Hoarfell, further and further out.
static func maybe(world_seed: int, n: int) -> Vector2:
	var h := Hoarfell.center(world_seed)
	var turn := (h - Bellhaven.center(world_seed)).angle() + TAU * float(n % 20) / 20.0
	return (h + Vector2.from_angle(turn) * (290.0 + 45.0 * floorf(n / 20.0))).round()


## How wide the open sea round `at` is, at its narrowest; -INF where another land is in the way.
static func _open(world_seed: int, at: Vector2) -> float:
	if at.distance_to(Lightspire.center(world_seed)) < REACH + Lightspire.RADIUS or at.distance_to(StormIsles.center(world_seed)) < StormIsles.SHUT + 25.0 \
			or at.distance_to(Bellhaven.center(world_seed)) < REACH + 138.0 or at.distance_to(Hoarfell.center(world_seed)) < REACH + Hoarfell.REACH + 8.0:
		return -INF
	var out := INF
	for k in 17:
		var q := at + (Vector2.from_angle(TAU * k / 16.0) * 95.0 if k < 16 else Vector2.ZERO)
		out = minf(out, TerrainGenerator.out_to_sea(world_seed, roundi(q.x), roundi(q.y)))
		if out < 0.0:
			return out
	return out


static func center(world_seed: int) -> Vector2:
	_mutex.lock()
	var known: Variant = _centers.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var best := maybe(world_seed, 0)
	var most := -INF
	for n in TRIES:
		var p := maybe(world_seed, n)
		var o := _open(world_seed, p)
		if o > most:
			most = o
			best = p
		if o >= OPEN:
			break
	_mutex.lock()
	_centers[world_seed] = best
	_mutex.unlock()
	return best


static func middle(world_seed: int) -> Vector2i:
	return Vector2i(center(world_seed))


static func near(world_seed: int, pos: Vector3, reach := REACH) -> bool:
	return exists() and pos.y >= Underhaven.FROM and Vector2(pos.x, pos.z).distance_squared_to(center(world_seed)) < reach * reach


## The way of the avenue, out of the city to the first camp: the one of the four that leads to Hoarfell the most.
static func face(world_seed: int) -> Vector2i:
	var to := Hoarfell.center(world_seed) - center(world_seed)
	if absf(to.x) > absf(to.y):
		return Vector2i(int(signf(to.x)), 0)
	return Vector2i(0, 1 if to.y >= 0.0 else -1)


# --- The shape ----------------------------------------------------------------------------------

## Where the middle of the Sink is.
static func sink(world_seed: int) -> Vector2:
	return center(world_seed) + Vector2(face(world_seed)).orthogonal() * -SINK


## The height of the sand at x, z (as a number with a fraction), or null outside.
static func _sand(world_seed: int, x: int, z: int) -> Variant:
	var d := Vector2(x, z).distance_to(sink(world_seed))
	if d >= SINK_ROOM:
		return _by_the_dig(world_seed, x, z)
	var bowl := SINK_LOW + (SINK_RIM - SINK_LOW) * pow(clampf(d / SINK_WIDE, 0.0, 1.0), 1.6)
	return bowl if d <= SINK_CLEAR else lerpf(bowl, _by_the_dig(world_seed, x, z), smoothstep(SINK_CLEAR, SINK_ROOM, d))


## The middle of Madam Gilt's camp.
static func dig(world_seed: int) -> Vector2:
	return sink(world_seed) + Vector2(face(world_seed)) * DIG


## The dunes, but level where her camp is.
static func _by_the_dig(world_seed: int, x: int, z: int) -> Variant:
	var far := Vector2(x, z).distance_to(dig(world_seed))
	var high: Variant = _dunes(world_seed, x, z)
	return high if far >= DIG_WIDE * 2.0 or high == null else lerpf(SINK_RIM, high, smoothstep(DIG_WIDE, DIG_WIDE * 2.0, far))


static func _dunes(world_seed: int, x: int, z: int) -> Variant:
	var off := Vector2(x, z) - center(world_seed)
	var far := off.length()
	if far >= REACH:
		return null
	var n := TerrainGenerator._noises_for(world_seed)
	var r: float = far + n.hills.get_noise_2d(x * 1.6 + 300.0, z * 1.6 - 800.0) * 9.0 * smoothstep(55.0, 85.0, far)
	if r > LAND:  # the beach, and down into the sea
		return 24.0 - (r - LAND) * 0.55
	var bump: float = n.bumps.get_noise_2d(x * 0.8 - 210.0, z * 0.8)
	var way := Vector2(face(world_seed))
	var on := off.dot(way)
	var aside := absf(off.dot(way.orthogonal()))
	# The dunes: a long slope before the wind and a steep one behind, in lines that wander.
	var wind := Vector2.from_angle(way.angle() + 2.2)
	var u: float = off.dot(wind) / WAVE + n.hills.get_noise_2d(x * 1.1 + 70.0, z * 1.1 + 70.0) * 1.1
	var f := u - floorf(u)
	var wave := smoothstep(0.0, 1.0, f / GENTLE) if f < GENTLE else 1.0 - (f - GENTLE) / (1.0 - GENTLE)
	var high: float = HIGHEST * clampf(0.68 + n.flowers.get_noise_2d(x * 0.16, z * 0.16 + 44.0) * 0.6, 0.3, 1.0)
	if on > 0.0:  # (the avenue lies open)
		high *= lerpf(0.15, 1.0, smoothstep(6.0, 17.0, aside))
	for i in CAMPS:
		high *= smoothstep(CAMP - 1.0, CAMP + 13.0, Vector2(x, z).distance_to(Vector2(camp_at(world_seed, i))))
	# The skiff run: lower dunes, and three canyons with a ramp before each.
	var turn := fposmod(Vector2(way).angle_to(off), TAU)
	var track := (1.0 - smoothstep(9.0, 17.0, absf(far - RUN))) * smoothstep(RUN_FROM - 0.3, RUN_FROM - 0.1, turn) * (1.0 - smoothstep(RUN_TO + 0.05, RUN_TO + 0.25, turn))
	high *= lerpf(1.0, 0.42, track)
	var near := 0.0  # (to a canyon the run is level, so that the ramp is all there is)
	if track > 0.0:
		for g in _gaps:
			var to := (turn - g) * RUN
			near = maxf(near, smoothstep(-30.0, -17.0, to) * (1.0 - smoothstep(9.0, 20.0, to)) * track)
	var h := lerpf(DUNES + wave * high + bump * 0.5, DUNES + 1.5, near)
	var city := OVER + wave * 2.5 + bump * 0.8
	h = lerpf(city, h, smoothstep(CITY - 4.0, CITY + 15.0, far))
	h = lerpf(h, 24.0, smoothstep(LAND - 13.0, LAND, r))
	if far > RUN - 11.0 and far < RUN + 18.0:
		for g in _gaps:
			var past := (turn - g) * RUN
			if absf(past) < GAP:
				h = minf(h, GAP_FLOOR)
			elif past < 0.0 and past > -GAP - RAMP and far < RUN + 11.0:
				h += RAMP_HIGH * (1.0 + (past + GAP) / RAMP)
	if far < RIM + 4.0:  # the hollow round the fountain
		h = minf(h, STREET + maxf(0.0, far - FLAT) * 0.95)
	return h


static func on(world_seed: int, x: int, z: int) -> bool:
	if not exists() or Vector2(x, z).distance_squared_to(center(world_seed)) >= REACH * REACH:
		return false
	return roundi(_sand(world_seed, x, z)) >= TerrainGenerator.SEA_LEVEL


## The height of the ground at x, z, where the sea bed was at `was`.
static func ground(world_seed: int, x: int, z: int, was: int) -> int:
	if was >= TerrainGenerator.SEA_LEVEL or Vector2(x, z).distance_squared_to(center(world_seed)) >= REACH * REACH:
		return was
	return maxi(was, roundi(_sand(world_seed, x, z)))


static func camp_at(world_seed: int, i: int) -> Vector2i:
	var way := face(world_seed)
	var side := Vector2i(-way.y, way.x)
	return middle(world_seed) + (way * 80 if i == 0 else -way * 70 + side * 18)


## Where one stands beside its well.
static func camp_spot(world_seed: int, i: int) -> Vector3:
	var m := camp_at(world_seed, i)
	return Vector3(m.x + 2.5, int(DUNES) + 1.05, m.y + 0.5)


## Where somebody who faints at `at` wakes: by the well that is nearer.
static func wake_spot(world_seed: int, at: Vector3) -> Vector3:
	var a := camp_spot(world_seed, 0)
	var b := camp_spot(world_seed, 1)
	return a if a.distance_squared_to(at) <= b.distance_squared_to(at) else b


## Column x, z of this land, its ground at `h`.
static func column(world_seed: int, x: int, z: int, h: int, as_green := green) -> Dictionary:
	var col := {"h": h, "top": h, "tree": {}, "trees": [], "flower": false, "plant": TerrainGenerator.AIR, "ground": TerrainGenerator.SAND, "rock": true,
		"rock_block": TerrainGenerator.SANDSTONE, "sky": Vector2i(1, 0), "site": null, "falls": {}, "under": TerrainGenerator.SAND}
	var off := Vector2(x, z) - center(world_seed)
	var far := off.length()
	col["sand_from"] = STREET + 1 if far < CITY + 4.0 else mini(h - 4, int(DUNES) - 1)
	if far < CITY + 4.0 and h <= STREET:
		col.ground = TerrainGenerator.SANDSTONE
		col.under = TerrainGenerator.SANDSTONE
	var part: Dictionary = (_all(world_seed).cells as Dictionary).get(Vector2i(x, z), {})
	var wet: Dictionary = _water(world_seed).get(Vector2i(x, z), {}) if as_green else {}
	var lush := wet.is_empty() and part.is_empty() and as_green and is_lush(world_seed, x, z, h)
	if lush:
		col.ground = TerrainGenerator.GRASS
		col.under = TerrainGenerator.DIRT
	if not part.is_empty() or not wet.is_empty():
		part = part.merged(wet, true)
		col["ruin"] = part
		for y: int in part:
			if part[y] != TerrainGenerator.AIR:
				col.top = maxi(int(col.top), y)
	elif lush:
		var r := TerrainGenerator.roll(world_seed ^ 0x6ee, x, z)
		if r < 0.27:
			col.flower = true
			col.plant = TerrainGenerator.FLOWER if r < 0.08 else TerrainGenerator.BUSH if r < 0.095 else TerrainGenerator.TALL_GRASS
			col.top = h + 1
	elif far > CITY and h > TerrainGenerator.SEA_LEVEL + 2 and TerrainGenerator.roll(world_seed ^ 0xd57, x, z) < 0.006 and Vector2(x, z).distance_to(sink(world_seed)) > SINK_CLEAR and Vector2(x, z).distance_to(dig(world_seed)) > DIG_WIDE + 1.0:
		col.flower = true
		col.plant = TerrainGenerator.DRY_BUSH
		col.top = h + 1
	return col


# --- When the spring runs (S27-4) ----------------------------------------------------------------

## What `welcome` or a save says of it: a list with "green" in it, or not.
static func know(words: Variant) -> void:
	green = words is Array and WORD in words


## Whether grass grows at x, z once the spring runs: thick round the fountain and every oasis, in wandering patches over the dunes; never in the Sink, at
## Madam Gilt's camp, on the shore, or where the skiffs run.
static func is_lush(world_seed: int, x: int, z: int, h: int) -> bool:
	var at := Vector2(x, z)
	var off := at - center(world_seed)
	var far := off.length()
	if h < TerrainGenerator.SEA_LEVEL + 2 or far > LAND - 3.0 or at.distance_to(sink(world_seed)) < SINK_CLEAR or at.distance_to(dig(world_seed)) < DIG_WIDE or on_run(world_seed, Vector2i(x, z), 0.0):
		return false
	var near := 1.0 - smoothstep(RIM - 1.0, RIM + 9.0, far)
	for i in CAMPS:
		near = maxf(near, 1.0 - smoothstep(CAMP + 1.0, CAMP + 10.0, at.distance_to(Vector2(camp_at(world_seed, i)))))
	for p in pools(world_seed):
		near = maxf(near, 1.0 - smoothstep(OASIS + 2.0, OASIS_GREEN, at.distance_to(Vector2(p.x, p.z))))
	var n := TerrainGenerator._noises_for(world_seed)
	return near * 0.95 + n.hills.get_noise_2d(x * 2.3 - 900.0, z * 2.3 + 500.0) * 1.1 + (TerrainGenerator.roll(world_seed ^ 0x9e1, x, z) - 0.5) * 0.22 > (0.1 if far > CITY else 0.26)


## Where the water of oasis `p` (one of pools()) stands: as high as the lowest sand round it.
static func oasis_level(world_seed: int, p: Vector3) -> int:
	var c := Vector2i(floori(p.x), floori(p.z))
	var low := 999
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			if Vector2(dx, dz).length() < OASIS + 1.6:
				low = mini(low, _high(world_seed, c + Vector2i(dx, dz)))
	return low


## The middle of the stone over the way down: its top.
static func seal(world_seed: int) -> Vector3:
	var c := Vector2i(sink(world_seed).round())
	return Vector3(c.x + 0.5, _high(world_seed, c) + 1.0, c.y + 0.5)


static func _water(world_seed: int) -> Dictionary:
	_mutex.lock()
	var known: Variant = _wet.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var cells := {}
	_spring(world_seed, cells)
	var k := 20
	for p in pools(world_seed):
		_oasis(world_seed, cells, p, k)
		k += 5
	var s := Vector2i(sink(world_seed).round())
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var d := Vector2(dx, dz).length()
			if d <= SEAL:
				_put(cells, s.x + dx, int(seal(world_seed).y) - 1, s.y + dz, TerrainGenerator.CARVED_STONE if d > 2.3 or d < 1.1 else TerrainGenerator.CITY_STONE)
	_mutex.lock()
	_wet[world_seed] = cells
	_mutex.unlock()
	return cells


## The fountain full, its channels too, and palms round the square.
static func _spring(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for dx in range(-9, 10):
		for dz in range(-9, 10):
			var d := Vector2(dx, dz).length()
			if d > FLAT:
				continue
			var cross := mini(absi(dx), absi(dz)) == 0
			if d <= 4.5:
				_put(cells, c.x + dx, STREET + 1, c.y + dz, TerrainGenerator.WATER)
				_put(cells, c.x + dx, STREET + 2, c.y + dz, TerrainGenerator.AIR)
			elif d < 5.6:
				_put(cells, c.x + dx, STREET + 1, c.y + dz, TerrainGenerator.CARVED_SAND)
			if cross and d > 5.5:
				_put(cells, c.x + dx, STREET, c.y + dz, TerrainGenerator.WATER)
				_put(cells, c.x + dx, STREET - 1, c.y + dz, TerrainGenerator.SUN_TILE)
	for k in 8:
		var p := c + Vector2i((Vector2.from_angle(TAU * (k + 0.5) / 8.0) * (12.5 + (k % 3))).round())
		_palm(world_seed, cells, p, _high(world_seed, p), k)


## Water where there only seemed to be some, with reeds and palms on its bank.
static func _oasis(world_seed: int, cells: Dictionary, p: Vector3, k: int) -> void:
	var c := Vector2i(floori(p.x), floori(p.z))
	var level := oasis_level(world_seed, p)
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var q := c + Vector2i(dx, dz)
			var d := Vector2(dx, dz).length() + (TerrainGenerator.roll(world_seed ^ 0x0a5, q.x, q.y) - 0.5) * 1.1
			var high := _high(world_seed, q)
			if d < OASIS:
				for y in range(level + 1, high + 1):
					_put(cells, q.x, y, q.y, TerrainGenerator.AIR)
				_put(cells, q.x, level, q.y, TerrainGenerator.WATER)
				if d < OASIS - 1.2:
					_put(cells, q.x, level - 1, q.y, TerrainGenerator.WATER)
				if d > 1.5 and TerrainGenerator.roll(world_seed ^ 0x117, q.x, q.y) < 0.12:
					_put(cells, q.x, level + 1, q.y, TerrainGenerator.WATER_LILY)
			elif d < OASIS + 1.2 and TerrainGenerator.roll(world_seed ^ 0x2ee, q.x, q.y) < 0.3:
				_put(cells, q.x, high, q.y, TerrainGenerator.GRASS)
				_put(cells, q.x, high + 1, q.y, TerrainGenerator.REEDS)
	for dx in range(-7, 8):  # (no cactus stands in the water)
		for dz in range(-7, 8):
			var q := c + Vector2i(dx, dz)
			var part: Dictionary = (_all(world_seed).cells as Dictionary).get(q, {})
			for y: int in part:
				if int(part[y]) in [TerrainGenerator.CACTUS, TerrainGenerator.FRUIT_CACTUS] and not (cells.get(q, {}) as Dictionary).has(y):
					_put(cells, q.x, y, q.y, TerrainGenerator.AIR)
	for i in 3:
		var q := c + Vector2i((Vector2.from_angle(TAU * (i + TerrainGenerator.roll(world_seed ^ 0x3a1, k, i) * 0.6) / 3.0) * (OASIS + 2.4)).round())
		_palm(world_seed, cells, q, _high(world_seed, q), k + i)


## All that changes when the spring runs: [[cell, block], ...], from the fountain outwards. Takes some seconds: ask on a worker thread.
static func changes(world_seed: int) -> Array:
	var out: Array = []
	var c := middle(world_seed)
	var reach := int(LAND) + 3
	for z in range(c.y - reach, c.y + reach + 1):
		for x in range(c.x - reach, c.x + reach + 1):
			if Vector2(x - c.x, z - c.y).length() > reach:
				continue
			var h := roundi(_sand(world_seed, x, z))
			if h < TerrainGenerator.SEA_LEVEL:
				continue
			var now := column(world_seed, x, z, h, true)
			var before := column(world_seed, x, z, h, false)
			if now.ground == before.ground and now.plant == before.plant and not _water(world_seed).has(Vector2i(x, z)):
				continue
			for y in range(h - 4, maxi(int(now.top), int(before.top)) + 1):
				var b := TerrainGenerator.block_in_column(now, x, y, z)
				if b != TerrainGenerator.block_in_column(before, x, y, z):
					out.append([Vector3i(x, y, z), b])
	var from := Vector3i(c.x, STREET, c.y)
	out.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3i).distance_squared_to(from) < (b[0] as Vector3i).distance_squared_to(from))
	return out


# --- What stands there --------------------------------------------------------------------------

## The lamps that still burn in the houses. (Not a copy.)
static func lamps(world_seed: int) -> Array:
	return _all(world_seed).lamps


## Where the chests stand.
static func chests(world_seed: int) -> Array:
	return _all(world_seed).chests


## The same, as structures to be found (StructureSync), with what is in each.
static func hidden(world_seed: int) -> Array[StructurePlacer.Placement]:
	var gifts := [{"sun_lamp": 2, "sun_tile": 8}, {"iron_ingot": 3, "sun_lamp": 1}, {"storm_glass": 1, "carved_sandstone": 8}, {"light_shard": 4, "sun_tile": 6}, {"skystone": 3, "honey": 2}]
	var out: Array[StructurePlacer.Placement] = []
	var all := chests(world_seed)
	for i in all.size():
		var s := Structure.new()
		s.id = "sandhallow"
		s.size = Vector3i.ONE
		s.markers = [{"type": "chest", "id": "chest", "pos": Vector3i.ZERO, "loot": gifts[i % gifts.size()]}]
		out.append(StructurePlacer._placement("story/sand%d" % i, s, all[i]))
	return out


static func _all(world_seed: int) -> Dictionary:
	_mutex.lock()
	var known: Variant = _built.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var all := {"cells": {}, "lamps": [], "chests": []}
	_rocks(world_seed, all.cells)
	_avenue(world_seed, all.cells)
	_watchers(world_seed, all.cells)
	_cactuses(world_seed, all.cells)
	_city(world_seed, all)
	_fountain(world_seed, all.cells)
	for i in CAMPS:
		_camp(world_seed, i, all.cells)
	_mutex.lock()
	if not _built.has(world_seed):
		_built[world_seed] = all
	var out: Dictionary = _built[world_seed]
	_mutex.unlock()
	return out


static func _put(cells: Dictionary, x: int, y: int, z: int, block: int) -> void:
	(cells.get_or_add(Vector2i(x, z), {}) as Dictionary)[y] = block


static func _high(world_seed: int, p: Vector2i) -> int:
	return roundi(_sand(world_seed, p.x, p.y))


## Whether something may stand at `p`, out among the dunes.
static func _free(world_seed: int, p: Vector2i, room: float) -> bool:
	var off := Vector2(p - middle(world_seed))
	var way := Vector2(face(world_seed))
	if off.length() < CITY + room or off.length() > LAND - 12.0 or off.dot(way) > 0.0 and absf(off.dot(way.orthogonal())) < 9.0 + room:
		return false
	if Vector2(p).distance_to(sink(world_seed)) < SINK_ROOM + room or Vector2(p).distance_to(dig(world_seed)) < DIG_WIDE + 2.0 + room:
		return false
	for i in CAMPS:
		if p.distance_to(camp_at(world_seed, i)) < CAMP + room + 2.0:
			return false
	if off.dot(way) > 0.0 and absf(off.dot(way.orthogonal())) < 17.0 + room:  # (the watchers)
		return false
	return true


## Whether `p` is where the skiff run goes, or within `room` of it.
static func on_run(world_seed: int, p: Vector2i, room: float) -> bool:
	var off := Vector2(p - middle(world_seed))
	var turn := fposmod(Vector2(face(world_seed)).angle_to(off), TAU)
	return absf(off.length() - RUN) < 9.0 + room and turn > RUN_FROM - 0.25 - room / RUN and turn < RUN_TO + 0.15 + room / RUN


## Where the run is `turn` (an angle) round the land, `aside` further out.
static func run_at(world_seed: int, turn: float, aside := 0.0) -> Vector3:
	var p := center(world_seed) + Vector2(face(world_seed)).rotated(turn) * (RUN + aside)
	return Vector3(p.x, _high(world_seed, Vector2i(p.floor())) + 1.0, p.y)


## Tables of sandstone, and now and then two with a bridge between them. Nothing that swims in the sand comes up through them.
static func _rocks(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for k in 16:
		var far := lerpf(CITY + 9.0, LAND - 14.0, TerrainGenerator.roll(world_seed ^ 0x50c, k, 1))
		var p := c + Vector2i((Vector2.from_angle(k * 2.4 + 0.5) * far).round())
		if not _free(world_seed, p, 5.0) or on_run(world_seed, p, 5.0):
			continue
		var base := _high(world_seed, p)
		var tall := 5 + int(TerrainGenerator.roll(world_seed ^ 0x50d, k, 2) * 5.0)
		_table(world_seed, cells, p, base + tall, 2.6 + TerrainGenerator.roll(world_seed ^ 0x50e, k, 3) * 1.8)
		var q := p + Vector2i((Vector2.from_angle(k * 1.7) * 9.0).round())
		if k % 3 == 0 and _free(world_seed, q, 5.0) and not on_run(world_seed, q, 5.0):
			_table(world_seed, cells, q, base + tall, 2.4)
			for i in 19:
				var at := Vector2(p).lerp(Vector2(q), i / 18.0)
				for dx in 2:
					for dz in 2:
						for y in range(base + tall - 1 - int(i < 5 or i > 13), base + tall + 1):
							_put(cells, floori(at.x) + dx, y, floori(at.y) + dz, TerrainGenerator.SANDSTONE)


static func _table(world_seed: int, cells: Dictionary, p: Vector2i, top: int, wide: float) -> void:
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var d := Vector2(dx, dz).length() + (TerrainGenerator.roll(world_seed ^ 0x50f, p.x + dx, p.y + dz) - 0.5) * 0.7
			if d > wide + 0.8:
				continue
			for y in range(_high(world_seed, p + Vector2i(dx, dz)) - 2, top + 1):
				var narrow := 0.9 if posmod(y, 4) == 1 else 0.0  # (worn in bands)
				if d <= wide + (0.8 if y >= top - 1 else 0.0) - narrow:
					_put(cells, p.x + dx, y, p.y + dz, TerrainGenerator.SANDSTONE)


## Columns on both sides of the way in, some of them broken, and its old paving where the sand is thin.
static func _avenue(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	var way := face(world_seed)
	var side := Vector2i(-way.y, way.x)
	for k in 5:
		for s: int in [-1, 1]:
			var p := c + way * (36 + k * 9) + side * s * 6
			var base := _high(world_seed, p)
			var whole := TerrainGenerator.roll(world_seed ^ 0xa7e, k, s) < 0.6
			var tall := 8 if whole else 3 + int(TerrainGenerator.roll(world_seed ^ 0xa7f, k, s) * 3.0)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for y in [base, base + 1] + ([base + tall + 1] if whole else []):
						_put(cells, p.x + dx, y, p.y + dz, TerrainGenerator.CARVED_SAND if y > base else TerrainGenerator.SAND_BRICKS)
			for y in range(base + 2, base + tall + 1):
				_put(cells, p.x, y, p.y, TerrainGenerator.SAND_BRICKS)
	for on in range(50, 78):
		for s in range(-2, 3):
			var p := c + way * on + side * s
			if TerrainGenerator.roll(world_seed ^ 0xa80, p.x, p.y) < 0.55:
				_put(cells, p.x, _high(world_seed, p), p.y, TerrainGenerator.SUN_TILE if s == 0 and on % 3 == 0 else TerrainGenerator.SANDSTONE)


static func _cactuses(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for k in 46:
		var far := lerpf(CITY + 4.0, LAND - 13.0, TerrainGenerator.roll(world_seed ^ 0xcac, k, 1))
		var p := c + Vector2i((Vector2.from_angle(k * 2.4 + 1.9) * far).round())
		if not _free(world_seed, p, 1.0) or cells.has(p) or on_run(world_seed, p, 2.0):
			continue
		var base := _high(world_seed, p)
		var tall := 2 + int(TerrainGenerator.roll(world_seed ^ 0xcad, k, 2) * 3.0)
		for y in range(base + 1, base + tall + 1):
			_put(cells, p.x, y, p.y, TerrainGenerator.CACTUS if y < base + tall or k % 2 == 0 else TerrainGenerator.FRUIT_CACTUS)
		var arm: Vector2i = _ways[k % 4]
		if tall > 3 and not cells.has(p + arm) and _high(world_seed, p + arm) < base + 2:
			_put(cells, p.x + arm.x, base + 2, p.y + arm.y, TerrainGenerator.CACTUS)
			_put(cells, p.x + arm.x, base + 3, p.y + arm.y, TerrainGenerator.CACTUS)


# --- The city -----------------------------------------------------------------------------------

## The houses, by their place in the grid: {Vector2i: {at, half, high, tower}}.
static func houses(world_seed: int) -> Dictionary:
	var c := middle(world_seed)
	var out := {}
	for i in range(-2, 3):
		for j in range(-2, 3):
			var g := Vector2i(i, j)
			if g == HALL:
				out[g] = {"at": c + g * PITCH, "half": HALL_HALF, "high": HALL_HIGH, "tower": false, "hall": true}
				continue
			if g == Vector2i.ZERO or absi(i) + absi(j) > 3:
				continue
			var r := TerrainGenerator.roll(world_seed ^ 0x70e, i, j)
			var tower := absi(i) + absi(j) >= 2 and posmod(i * 2 + j, 5) == 1
			out[g] = {"at": c + g * PITCH, "half": 3 if tower else HALF, "high": 16 + int(r * 5.0) if tower else 6 + int(r * 3.0), "tower": tower}
	return out


## Whether a passage leads from house `a` to its neighbour `b`. Every house can be reached from the fountain on foot: each has one towards the middle.
static func passage(world_seed: int, a: Vector2i, b: Vector2i) -> bool:
	if a == Vector2i.ZERO or b == Vector2i.ZERO:
		return false
	var outer := a if absi(a.x) + absi(a.y) > absi(b.x) + absi(b.y) else b
	var inner := b if outer == a else a
	var home := Vector2i(outer.x - signi(outer.x), outer.y) if absi(outer.x) >= absi(outer.y) else Vector2i(outer.x, outer.y - signi(outer.y))
	if inner == home:
		return true
	return TerrainGenerator.roll(world_seed ^ 0x9a5, a.x * 7 + b.x, a.y * 7 + b.y) < 0.35


static func _city(world_seed: int, all: Dictionary) -> void:
	var cells: Dictionary = all.cells
	var hs := houses(world_seed)
	for g: Vector2i in hs:
		if g == HALL:
			_hall(hs[g], all)
		else:
			_house(world_seed, g, hs[g], all)
	for g: Vector2i in hs:
		for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if hs.has(g + way) and passage(world_seed, g, g + way):
				_passage(cells, hs[g], hs[g + way], way)
	# The four round the fountain open onto it.
	for way: Vector2i in _ways:
		var h: Dictionary = hs[way]
		var door: Vector2i = h.at - way * int(h.half)
		for y in range(STREET + 1, STREET + 4):
			_put(cells, door.x, y, door.y, TerrainGenerator.AIR)
			_put(cells, door.x - way.x, y, door.y - way.y, TerrainGenerator.AIR)


static func _house(world_seed: int, g: Vector2i, h: Dictionary, all: Dictionary) -> void:
	var cells: Dictionary = all.cells
	var at: Vector2i = h.at
	var half: int = h.half
	var top: int = STREET + int(h.high)
	var salt := world_seed ^ 0x40e5 ^ (g.x * 31 + g.y * 977)
	for dx in range(-half, half + 1):
		for dz in range(-half, half + 1):
			var x := at.x + dx
			var z := at.y + dz
			var edge := maxi(absi(dx), absi(dz)) == half
			var corner := absi(dx) == half and absi(dz) == half
			var drift := 0  # (sand run in, always to be walked over, and none along the walls)
			if not edge:
				drift = mini(int(maxf(0.0, TerrainGenerator._noises_for(world_seed).bumps.get_noise_2d(x * 1.5, z * 1.5 + 600.0)) * 8.0), half - 1 - maxi(absi(dx), absi(dz)))
			_put(cells, x, STREET, z, TerrainGenerator.SUN_TILE if (dx + dz) % 4 == 0 and not edge else TerrainGenerator.SANDSTONE)
			for y in range(STREET + 1, top + 1):
				var b: int = TerrainGenerator.AIR
				if edge:
					b = TerrainGenerator.CARVED_SAND if corner or y == top - 1 else TerrainGenerator.SAND_BRICKS
					if h.tower and y > STREET + 10 and y < top - 1 and (dx == 0 or dz == 0) and y % 4 != 0:
						b = TerrainGenerator.AIR  # (windows, over the sand)
				elif y == top:
					b = TerrainGenerator.SAND_BRICKS
				elif y - STREET <= drift and not h.tower:
					b = TerrainGenerator.SAND
				_put(cells, x, y, z, b)
			if edge and (corner or (dx + dz) % 2 == 0):  # the battlements
				_put(cells, x, top + 1, z, TerrainGenerator.SAND_BRICKS)
	var lamp := Vector3i(at.x + half - 1, STREET + 1, at.y + half - 1)
	_put(cells, lamp.x, lamp.y, lamp.z, TerrainGenerator.SUN_LAMP)
	all.lamps.append(lamp)
	if h.tower:  # a ladder from the floor out onto the roof
		for y in range(STREET + 1, top + 1):
			_put(cells, at.x + half - 1, y, at.y - half + 1, BlockLibrary.LADDER + 3)
			_put(cells, at.x + half - 1, y, at.y - half, TerrainGenerator.SAND_BRICKS)
		_put(cells, at.x + half - 1, top + 1, at.y - half, TerrainGenerator.AIR)
		var high := Vector3i(at.x + 1, top + 1, at.y + 1)
		_put(cells, high.x, high.y, high.z, TerrainGenerator.SUN_LAMP)
		all.lamps.append(high)
	elif TerrainGenerator.roll(salt, 3, 3) < 0.5:  # a hole in the roof, with sand run in through it
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				_put(cells, at.x + dx, top, at.y + dz, TerrainGenerator.SAND)
				if maxi(absi(dx), absi(dz)) == 0:
					for y in range(STREET + 1, top):
						_put(cells, at.x, y, at.y, TerrainGenerator.SAND)
	if absi(g.x) + absi(g.y) >= 2 and (h.tower or absi(g.x) + absi(g.y) == 3):
		var spot := Vector3i(at.x - half + 1, STREET + 1, at.y + half - 1)
		for y in 3:
			_put(cells, spot.x, spot.y + y, spot.z, TerrainGenerator.AIR)
			_put(cells, spot.x + 1, spot.y + y, spot.z, TerrainGenerator.AIR)
		all.chests.append(spot)


## Where niche `i` of the filling hall is: the middle of its floor, where one stands in it.
static func niche(world_seed: int, i: int) -> Vector3:
	var at := middle(world_seed) + HALL * PITCH + _niche_ways[i] * (HALL_HALF + 1)
	return Vector3(at.x + 0.5, STREET + _niches[i] + 1.0, at.y + 0.5)


static func niche_way(i: int) -> Vector2i:
	return _niche_ways[i]


## S27-2: the filling hall: one high room, with three niches in its walls, each higher than the last and across from it.
static func _hall(h: Dictionary, all: Dictionary) -> void:
	var cells: Dictionary = all.cells
	var at: Vector2i = h.at
	var top := STREET + HALL_HIGH
	for dx in range(-HALL_HALF, HALL_HALF + 1):
		for dz in range(-HALL_HALF, HALL_HALF + 1):
			var far := maxi(absi(dx), absi(dz))
			var edge := far == HALL_HALF
			var corner := absi(dx) == HALL_HALF and absi(dz) == HALL_HALF
			_put(cells, at.x + dx, STREET, at.y + dz, TerrainGenerator.SUN_TILE if far == 4 or far == 0 else TerrainGenerator.SANDSTONE)
			for y in range(STREET + 1, top + 1):
				var b: int = TerrainGenerator.AIR
				if edge:
					b = TerrainGenerator.CARVED_SAND if corner or (y - STREET) % 6 == 5 else TerrainGenerator.SAND_BRICKS
					if y > STREET + 22 and y < top - 1 and mini(absi(dx), absi(dz)) % 3 == 0:
						b = TerrainGenerator.AIR  # (light from above)
				elif y == top:
					b = TerrainGenerator.SAND_BRICKS
				_put(cells, at.x + dx, y, at.y + dz, b)
			if edge and (corner or (dx + dz) % 2 == 0):
				_put(cells, at.x + dx, top + 1, at.y + dz, TerrainGenerator.SAND_BRICKS)
	for i in _niches.size():
		var way := _niche_ways[i]
		var side := Vector2i(-way.y, way.x)
		for out in range(HALL_HALF, HALL_HALF + 3):
			for s in range(-2, 3):
				var p := at + way * out + side * s
				for y in range(0, 5):
					var open := absi(s) < 2 and y > 0 and y < 4 and out < HALL_HALF + 2
					if open or out > HALL_HALF:
						_put(cells, p.x, STREET + _niches[i] + y, p.y, TerrainGenerator.AIR if open else TerrainGenerator.CARVED_SAND if y == 4 or y == 0 else TerrainGenerator.SAND_BRICKS)
	for s: int in [-1, 1]:
		var lamp := Vector3i(at.x + (HALL_HALF - 1) * s, STREET + 1, at.y + HALL_HALF - 1)
		_put(cells, lamp.x, lamp.y, lamp.z, TerrainGenerator.SUN_LAMP)
		all.lamps.append(lamp)


## S27-2: a slab under each of the six stone watchers, and the sand over it.
static func _watchers(world_seed: int, cells: Dictionary) -> void:
	for p in watchers(world_seed):
		var m := Vector2i(floori(p.x), floori(p.z))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				_put(cells, m.x + dx, floori(p.y) - 1, m.y + dz, TerrainGenerator.CARVED_SAND if dx == 0 and dz == 0 else TerrainGenerator.SANDSTONE)


## Where the six watchers stand (their feet), three on each side of the avenue: 0 to 2 on the one, 3 to 5 on the other, from the city outwards.
static func watchers(world_seed: int) -> Array[Vector3]:
	_mutex.lock()
	var known: Variant = _stood.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var out: Array[Vector3] = []
	var way := face(world_seed)
	var side := Vector2i(-way.y, way.x)
	for s: int in [-1, 1]:
		for k in 3:
			var p := middle(world_seed) + way * (44 + 13 * k) + side * s * 13
			out.append(Vector3(p.x + 0.5, _high(world_seed, p) - 2.0, p.y + 0.5))
	_mutex.lock()
	_stood[world_seed] = out
	_mutex.unlock()
	return out


## A covered way from one house to the next, under the street.
static func _passage(cells: Dictionary, a: Dictionary, b: Dictionary, way: Vector2i) -> void:
	var side := Vector2i(way.y, way.x)
	var from: Vector2i = a.at + way * int(a.half)
	var far: int = PITCH - int(a.half) - int(b.half)
	for i in far + 1:
		var p := from + way * i
		for s in range(-1, 2):
			var q := p + side * s
			if s != 0 and (i == 0 or i == far):
				continue  # (the walls of the houses)
			_put(cells, q.x, STREET, q.y, TerrainGenerator.SANDSTONE)
			for y in range(STREET + 1, STREET + 5):
				if i == 0 or i == far:
					if y < STREET + 4:
						_put(cells, q.x, y, q.y, TerrainGenerator.AIR)
				else:
					_put(cells, q.x, y, q.y, TerrainGenerator.AIR if s == 0 and y < STREET + 4 else TerrainGenerator.SAND_BRICKS)
	for p: Vector2i in [from - way, from + way * (far + 1)]:  # (no sand in the way just inside)
		for y in range(STREET + 1, STREET + 4):
			if int((cells[p] as Dictionary).get(y, 0)) == TerrainGenerator.SAND:
				_put(cells, p.x, y, p.y, TerrainGenerator.AIR)


## The dry fountain: three rings of steps round a stone lid, and four channels of blue tiles that lead away from it, without a drop in them.
static func _fountain(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for dx in range(-9, 10):
		for dz in range(-9, 10):
			var d := Vector2(dx, dz).length()
			if d > FLAT:
				continue
			var cross := mini(absi(dx), absi(dz)) == 0
			_put(cells, c.x + dx, STREET, c.y + dz, TerrainGenerator.SUN_TILE if cross or d < 5.5 and d > 2.5 else TerrainGenerator.SANDSTONE)
			if d < 5.6 and d > 4.5:
				_put(cells, c.x + dx, STREET + 1, c.y + dz, TerrainGenerator.CARVED_SAND if not cross else TerrainGenerator.AIR)
			elif d < 2.3:
				_put(cells, c.x + dx, STREET + 1, c.y + dz, TerrainGenerator.SAND_BRICKS)
				if d < 1.2:
					_put(cells, c.x + dx, STREET + 2, c.y + dz, TerrainGenerator.CARVED_SAND)


# --- The camps ----------------------------------------------------------------------------------

## Camp `i`: a well under a little roof, palms, a hearth and two beds.
static func _camp(world_seed: int, i: int, cells: Dictionary) -> void:
	var m := camp_at(world_seed, i)
	var y := int(DUNES)
	for dx in range(-7, 8):
		for dz in range(-7, 8):
			var d := Vector2(dx, dz).length()
			if d > CAMP:
				continue
			var there := {}
			cells[m + Vector2i(dx, dz)] = there
			for h in range(1, 5):
				there[y + h] = TerrainGenerator.AIR
			if d < 3.3 + TerrainGenerator.roll(world_seed ^ 0xca2, m.x + dx, m.y + dz):
				there[y] = TerrainGenerator.SANDSTONE
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			_put(cells, m.x + dx, y + 1, m.y + dz, TerrainGenerator.SAND_BRICKS)
			_put(cells, m.x + dx, y + 4, m.y + dz, BlockLibrary.PLANK_SLAB)
	_put(cells, m.x, y + 1, m.y, TerrainGenerator.WATER)
	_put(cells, m.x, y, m.y, TerrainGenerator.WATER)
	_put(cells, m.x, y - 1, m.y, TerrainGenerator.SANDSTONE)
	for dx: int in [-1, 1]:
		for h: int in [2, 3]:
			_put(cells, m.x + dx, y + h, m.y + dx, BlockLibrary.FENCE)
	_put(cells, m.x - 4, y + 1, m.y, BlockLibrary.HEARTH)
	for s: int in [-1, 1]:
		_put(cells, m.x - 4 + s, y + 1, m.y + 3, BlockLibrary.BED)
		_put(cells, m.x - 4 + s, y + 1, m.y + 4, BlockLibrary.BED_HEAD)
	_put(cells, m.x - 3, y + 1, m.y - 4, TerrainGenerator.SUN_LAMP)
	for k in 3:
		var a := 0.7 + k * 1.1 - 1.5
		_palm(world_seed, cells, m + Vector2i((Vector2.from_angle(a) * 5.6).round()), y, k + i * 3)


static func _palm(world_seed: int, cells: Dictionary, p: Vector2i, y: int, k: int) -> void:
	var tree := palm_cells(Vector3i(p.x, y + 1, p.y), 6 + int(TerrainGenerator.roll(world_seed ^ 0x9a1, k, 7) * 3.0), k)
	for c: Vector3i in tree:
		_put(cells, c.x, c.y, c.z, int(tree[c]))


## The blocks of a palm `tall` blocks high that stands in `foot` and leans the way `k` says: {cell: block}, the trunk first.
static func palm_cells(foot: Vector3i, tall: int, k: int) -> Dictionary:
	var out := {}
	var lean: Vector2i = _ways[posmod(k, 4)]
	var on := Vector3i(lean.x, 0, lean.y)
	var at := foot
	for h in range(1, tall + 1):
		if h == 3 or h == tall - 1:
			at += on
			out[at + Vector3i(0, h - 2, 0)] = TerrainGenerator.PALM_LOG
		out[at + Vector3i(0, h - 1, 0)] = TerrainGenerator.PALM_LOG
	at.y += tall
	out[at] = TerrainGenerator.PALM_LEAVES
	for way: Vector2i in _ways:
		var d := Vector3i(way.x, 0, way.y)
		var side := Vector3i(-way.y, 0, way.x)
		for i in range(1, 4):
			out[at + d * i + (Vector3i.ZERO if i < 3 else Vector3i.DOWN)] = TerrainGenerator.PALM_LEAVES
		out[at + d + side] = TerrainGenerator.PALM_LEAVES
		out[at + (d + side) * 2 + Vector3i.DOWN] = TerrainGenerator.PALM_LEAVES
	return out


## The low places where there seems to be water on hot days, and is none: [where the middle of each lies].
static func pools(world_seed: int) -> Array[Vector3]:
	_mutex.lock()
	var known: Variant = _pools.get(world_seed)
	_mutex.unlock()
	if known == null:
		var out: Array[Vector3] = []
		var c := middle(world_seed)
		var stands: Dictionary = _all(world_seed).cells  # (rocks, arches and cactuses)
		for k in 7:
			var best := Vector3.INF
			for i in 30:
				var p := c + Vector2i((Vector2.from_angle(TAU * (k + (i % 6) / 6.0) / 7.0) * (CITY + 9.0 + floorf(i / 6.0) * 6.0)).round())
				if not _free(world_seed, p, 4.0) or on_run(world_seed, p, 8.0):
					continue
				var high := 0
				for d: Vector2i in [Vector2i.ZERO, Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5), Vector2i(3, 3), Vector2i(-3, -3)]:
					high = maxi(high, _high(world_seed, p + d) + (100 if stands.has(p + d) else 0))
				if high < best.y:
					best = Vector3(p.x + 0.5, high + 1.12, p.y + 0.5)
			if best != Vector3.INF and best.y < DUNES + 8.0:
				out.append(best)
		_mutex.lock()
		_pools[world_seed] = out
		_mutex.unlock()
		known = out
	return known


# --- The way there ------------------------------------------------------------------------------

## The warm wind from Hoarfell's first camp to the first one here, and the one back, as StormIsles.lanes gives them (once the beacon burns).
static func lanes(world_seed: int) -> Array:
	if not _lanes.has(world_seed):  # (only ever asked on the main thread)
		var cold := Hoarfell.camp_spot(world_seed, 0)
		var out := (Vector2(cold.x, cold.z) - Hoarfell.center(world_seed)).normalized()
		var aside := Vector3(-out.y, 0, out.x)
		var from := cold - aside * 7.0
		from.y = TerrainGenerator.height_at(world_seed, floori(from.x), floori(from.z)) + 2.2
		var land := camp_spot(world_seed, 0) + Vector3(0, 0, 3.0)
		var off := camp_spot(world_seed, 0) + Vector3(5.5, 0, -5.5)
		off.y = TerrainGenerator.height_at(world_seed, floori(off.x), floori(off.z)) + 2.2
		var back := cold - aside * 2.0
		var high := Vector3.UP * 40.0
		_lanes[world_seed] = [{"from": StormIsles.SEA, "to": StormIsles.SEA, "points": StormIsles._curve(from, from.lerp(land, 0.2) + high, from.lerp(land, 0.8) + high, land)},
			{"from": StormIsles.SEA, "to": StormIsles.SEA, "points": StormIsles._curve(off, off.lerp(back, 0.2) + high, off.lerp(back, 0.8) + high, back)}]
	return _lanes[world_seed]


## Whether `pos` is in one of those winds, high over the sea: nobody could follow there.
static func in_wind(world_seed: int, pos: Vector3) -> bool:
	if not exists() or pos.y < TerrainGenerator.SEA_LEVEL + 14.0:
		return false
	for l: Dictionary in lanes(world_seed):
		var points: PackedVector3Array = l.points
		for i in points.size() - 1:
			if Geometry3D.get_closest_point_to_segment(pos, points[i], points[i + 1]).distance_squared_to(pos) < 16.0:
				return true
	return false


# --- Older worlds -------------------------------------------------------------------------------

## Whether the desert can be there in a world where the cells of `edits` have been changed.
static func may_rise(world_seed: int, edits: Array) -> bool:
	var c := center(world_seed)
	return not edits.any(func(e: Vector3i) -> bool: return Vector2(e.x, e.z).distance_squared_to(c) < REACH * REACH)


## Where somebody at `pos` is once it is there: beside it if they were in its way.
static func clear_of(world_seed: int, pos: Vector3) -> Vector3:
	var c := center(world_seed)
	var off := Vector2(pos.x, pos.z) - c
	if off.length() >= REACH or pos.y > OVER + 45.0:
		return pos
	var p := c + (off.normalized() if off.length() > 0.5 else Vector2.RIGHT) * (REACH + 2.0)
	return Vector3(p.x, maxf(pos.y, TerrainGenerator.SEA_LEVEL + 0.6), p.y)
