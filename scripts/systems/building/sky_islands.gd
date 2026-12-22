class_name SkyIslands
extends RefCounted
## S5-5 (terrain version 6): floating rock: rare islands of stone and grass hanging in the air beside the
## Highlands' heights. Pure functions of the seed. Each has higher ground near enough to glide from; many
## have a tree, and some a spring that spills off the edge (you can swim up the falling water).
##
## An island: {id, center: Vector2i, top: the y of its lowest grass, radius, tree: a tree or {},
## fall: {edge: Vector2i, dir: Vector2i, bottom: y} or {}}. At most one in each square of CELL blocks, and
## one by every world's first Highlands (id "first").

const CELL := 160
const CHANCE := 0.6
const MIN_RADIUS := 5.0
const MAX_RADIUS := 9.0
## Open air between the ground and the lowest rock.
const CLEARANCE := 8
## Higher ground to glide from is within this many blocks.
const GLIDE := 46.0
## Never nearer the origin than this.
const SPAWN_CLEAR := 130.0
const FIRST := "first"
## How far from its middle an island's furthest leaf can be.
const REACH := 13

static var _cells: Dictionary = {}  # Vector4i(version, seed, cx, cz) -> island or {}
static var _firsts: Dictionary = {}


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var DISTANCES: Array[float] = [38.0, 46.0, 54.0, 62.0, 70.0]
static var GLIDES: Array[float] = [GLIDE * 0.5, GLIDE * 0.75, GLIDE]
static var BOTH_WAYS: Array[int] = [-1, 1]


## The island over or beside column x, z, or {}.
static func at(world_seed: int, x: int, z: int) -> Dictionary:
	if TerrainGenerator.version < 6:
		return {}
	var one := first(world_seed)
	if not one.is_empty() and _within(one, x, z):
		return one
	one = in_cell(world_seed, Vector2i(floori(float(x) / CELL), floori(float(z) / CELL)))
	return one if not one.is_empty() and _within(one, x, z) else {}


static func _within(one: Dictionary, x: int, z: int) -> bool:
	return absi(x - int(one.center.x)) <= REACH and absi(z - int(one.center.y)) <= REACH


## Every island whose middle is within `reach` of `pos` (x, z).
static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	if TerrainGenerator.version < 6:
		return out
	var one := first(world_seed)
	if not one.is_empty() and pos.distance_to(one.center) <= reach:
		out.append(one)
	for cz in range(floori((pos.y - reach) / CELL), floori((pos.y + reach) / CELL) + 1):
		for cx in range(floori((pos.x - reach) / CELL), floori((pos.x + reach) / CELL) + 1):
			one = in_cell(world_seed, Vector2i(cx, cz))
			if not one.is_empty() and pos.distance_to(one.center) <= reach:
				out.append(one)
	return out


## The island by the first Highlands, nearest their peak that fits ({} only if none does).
static func first(world_seed: int) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, 0, 0)
	var known: Variant = Ruins._cached(_firsts, key)
	if known != null:
		return known
	var peak := TerrainGenerator.first_highlands_center(world_seed)
	var turn := TerrainGenerator.roll(world_seed, 555, 91) * TAU
	var found := {}
	for r: float in DISTANCES:
		for k in 12:
			if found.is_empty():
				found = _fit(world_seed, Vector2i(peak + Vector2.from_angle(turn + TAU * k / 12.0) * r), 7.0, FIRST)
	return Ruins._keep(_firsts, key, found)


static func in_cell(world_seed: int, q: Vector2i) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	var known: Variant = Ruins._cached(_cells, key)
	return known if known != null else Ruins._keep(_cells, key, _find(world_seed, q))


static func _find(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x15f10a7
	if TerrainGenerator.roll(salt, q.x, q.y) >= CHANCE:
		return {}
	var room := CELL - 2 * (REACH + 1)
	for t in 8:
		var c := q * CELL + Vector2i(REACH + 1 + int(TerrainGenerator.roll(salt ^ (t * 17 + 1), q.x, q.y) * room),
			REACH + 1 + int(TerrainGenerator.roll(salt ^ (t * 17 + 2), q.y, q.x) * room))
		if TerrainGenerator.highland_weight(world_seed, c.x, c.y) < 0.5:
			continue
		var made := _fit(world_seed, c, lerpf(MIN_RADIUS, MAX_RADIUS, TerrainGenerator.roll(salt ^ (t * 17 + 3), q.x, q.y)), "i%d_%d" % [q.x, q.y])
		var one := first(world_seed)
		if not made.is_empty() and (one.is_empty() or Vector2(c).distance_to(one.center) > 60.0):
			return made
	return {}


## An island of `radius` over `c`, or {} if it would touch the ground, crowd a landmark, or hang where no
## higher ground is near.
static func _fit(world_seed: int, c: Vector2i, radius: float, id: String) -> Dictionary:
	if Vector2(c).length() < SPAWN_CLEAR or StructurePlacer.near(world_seed, c.x, c.y, REACH + 6):
		return {}
	for p: Dictionary in Regions.places_near(world_seed, Vector2(c), 60.0):
		if Vector2(c).distance_to(p.center) < float(p.radius) + REACH + 4.0:
			return {}
	var ground := 0
	for z in range(c.y - REACH, c.y + REACH + 1, 3):
		for x in range(c.x - REACH, c.x + REACH + 1, 3):
			if not TerrainGenerator.falls_at(world_seed, x, z).is_empty():
				return {}
			ground = maxi(ground, TerrainGenerator.height_at(world_seed, x, z))
	var top := ground + 2 + CLEARANCE + ceili(_depth(radius, 0.0) + 1.0)
	var high := 0
	for r: float in GLIDES:
		for k in 16:
			var p := Vector2(c) + Vector2.from_angle(TAU * k / 16.0) * r
			high = maxi(high, TerrainGenerator.height_at(world_seed, roundi(p.x), roundi(p.y)))
	if high < top:
		return {}
	top += int(TerrainGenerator.roll(world_seed ^ 0x3a1, c.x, c.y) * mini(6, high - top + 1))
	var one := {"id": id, "center": c, "top": top, "radius": radius, "tree": {}, "fall": {}}
	if id == FIRST or TerrainGenerator.roll(world_seed ^ 0x3a2, c.x, c.y) < 0.7:
		var kind := "oak" if TerrainGenerator.roll(world_seed ^ 0x3a3, c.x, c.y) < 0.6 else "birch"
		one.tree = {"x": c.x, "z": c.y, "base": _surface(world_seed, one, c.x, c.y) + 1, "height": 5 + int(TerrainGenerator.roll(world_seed ^ 0x3a4, c.x, c.y) * 3.0),
			"kind": kind, "radius": 3 if kind == "oak" else 2}
	if TerrainGenerator.roll(world_seed ^ 0x3a5, c.x, c.y) < 0.6:
		one.fall = _spring(world_seed, one)
	return one


## How many blocks of rock hang below the grass `out` of the way from the middle (0) to the edge (1).
static func _depth(radius: float, out: float) -> float:
	return 1.0 + (1.0 - pow(out, 1.6)) * radius * 0.9


## How far out x, z is on the island: under 1 is on it.
static func _out(world_seed: int, one: Dictionary, x: int, z: int) -> float:
	var d := Vector2(x, z) - Vector2(one.center)
	var turn := TerrainGenerator.roll(world_seed ^ 0x3a6, int(one.center.x), int(one.center.y)) * TAU
	return d.length() / (float(one.radius) * (1.0 + 0.14 * sin(d.angle() * 3.0 + turn) + 0.08 * sin(d.angle() * 5.0 - turn)))


## The y of the grass at x, z (a gentle dome), or -1 off the island.
static func _surface(world_seed: int, one: Dictionary, x: int, z: int) -> int:
	var out := _out(world_seed, one, x, z)
	return int(one.top) + int((1.0 - out) * 1.7) if out <= 1.0 else -1


## Where a spring runs off the island's edge, along one of the four ways, or {} if none suits.
static func _spring(world_seed: int, one: Dictionary) -> Dictionary:
	var c: Vector2i = one.center
	var start := int(TerrainGenerator.roll(world_seed ^ 0x3a7, c.x, c.y) * 4.0)
	for i in 4:
		var dir := Wilds.SIDES[(start + i) % 4]
		var k := 2
		while _surface(world_seed, one, c.x + dir.x * (k + 1), c.y + dir.y * (k + 1)) >= 0:
			k += 1
		var edge := c + dir * k
		var side := Vector2i(-dir.y, dir.x)
		var banks := true
		for b in 3:
			for s: int in BOTH_WAYS:
				var p := edge - dir * b + side * s
				banks = banks and _surface(world_seed, one, p.x, p.y) >= 0
		if banks:
			var foot := edge + dir
			return {"edge": edge, "dir": dir, "bottom": maxi(TerrainGenerator.height_at(world_seed, foot.x, foot.y),
				TerrainGenerator.SEA_LEVEL if TerrainGenerator.has_water(world_seed, foot.x, foot.y) else 0) + 1}
	return {}


## The part of island `one` in column x, z: {y -> block}, its plants and its falling water too.
static func column(world_seed: int, one: Dictionary, x: int, z: int) -> Dictionary:
	var out := {}
	var top: int = one.top
	var fall: Dictionary = one.fall
	var stream := -1  # how many blocks back from the edge along the spring, 0 to 2; -2 the falling water
	if not fall.is_empty():
		var d := Vector2i(x, z) - (fall.edge as Vector2i)
		var dir: Vector2i = fall.dir
		if d.x * dir.y == 0 and d.y * dir.x == 0:
			var u := d.x * dir.x + d.y * dir.y
			if u == 1:
				stream = -2
			elif u <= 0 and u >= -2:
				stream = -u
	if stream == -2:
		for y in range(int(fall.bottom), top + 1):
			out[y] = TerrainGenerator.WATERFALL
		return out
	var grass := _surface(world_seed, one, x, z)
	if grass < 0:
		_trail(world_seed, one, x, z, out)
		return out
	var from_edge := _out(world_seed, one, x, z)
	var low := top - int(_depth(one.radius, from_edge) + TerrainGenerator.roll(world_seed ^ 0x3a8, x, z) * 1.4 * (1.0 - from_edge))
	for y in range(low, grass + 1):
		if y >= grass - 2:
			out[y] = TerrainGenerator.GRASS if y == grass else TerrainGenerator.DIRT
		else:
			out[y] = TerrainGenerator.SKYSTONE if TerrainGenerator.roll(world_seed ^ (y * 613), x, z) < 0.12 else TerrainGenerator.STONE
	if low == grass:
		out[low - 1] = TerrainGenerator.DIRT
	if stream >= 0:
		for y in range(top, grass + 1):
			out.erase(y)
		out[top - 1] = TerrainGenerator.STONE
		out[top] = TerrainGenerator.WATER
		return out
	var r := TerrainGenerator.roll(world_seed ^ 0x3a9, x, z)
	if Vector2i(x, z) != one.center and r < 0.45:
		out[grass + 1] = TerrainGenerator.FLOWER if r < 0.15 else TerrainGenerator.TALL_GRASS
	return out


## Vines trailing from the island's rim into the open column beside it.
static func _trail(world_seed: int, one: Dictionary, x: int, z: int, out: Dictionary) -> void:
	for i in 4:
		if TerrainGenerator.roll(world_seed ^ (0x3b0 + i), x, z) > 0.45:
			continue
		var n := Vector2i(x, z) + Wilds.SIDES[i]
		var grass := _surface(world_seed, one, n.x, n.y)
		if grass < 0:
			continue
		var low := int(one.top) - int(_depth(one.radius, _out(world_seed, one, n.x, n.y)))
		for y in range(mini(low, grass - 1), grass + 1):
			if not out.has(y):
				out[y] = (TerrainGenerator.FLOWERING_VINES if TerrainGenerator.roll(world_seed ^ (y * 31), x, z) < 0.3 else TerrainGenerator.VINES) + i
