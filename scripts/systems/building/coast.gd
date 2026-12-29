class_name Coast
extends RefCounted
## S5-3 (terrain version 6): the shape of the Coastal Reaches. Pure functions of the seed.
## TerrainGenerator.out_to_sea() says where the seas are; this class carves them and shapes their
## shores, in three kinds that turn into one another along the coast (character()):
##   beaches      sand sloping into the water, then dunes with beach grass, driftwood, the odd sea glass
##   rocky shores a low shelf of sea stone with tidal pools
##   sea cliffs   sheer sea stone with grass on top, sea stacks standing off them, and sea caves
## Every world has all three on the side of its first sea that faces spawn, and a sea cave in those cliffs
## (first_cave).
##
## A sea cave is a tunnel at the waterline: on one side of it the sea runs in, on the other a ledge just
## above the water leads to a dry chamber. A cave: {id, mouth: Vector2, dir: Vector2 (inland), length,
## bend, side: 1 or -1 (which side the ledge is on), chest: bool, back: Vector2i (the chamber's end)}.

## Shores are shaped this far inland; beyond it the ground is as it was.
const INLAND := 80.0
## character() above CLIFFS is cliff, below BEACH beach, rocky shore between.
const CLIFFS := 0.14
const BEACH := -0.1
const CLIFF_HEIGHT := 13.0
const SEA_DEPTH := 12.0
## The first sea's beach and cliffs: this far (radians, seen from the sea) either side of the shore
## nearest spawn, and how wide they are for certain.
const FIRST_ANGLE := 0.38
const FIRST_REACH := 60.0
const STACK_CELL := 24
const POOL_CELL := 9
const DRIFT_CELL := 14
const CAVE_CELL := 96
## A cave's mouth keeps this far inside its square, so a column only ever asks about its own square.
const CAVE_MARGIN := 34
const CAVE_WIDTH := 2.6
const CHAMBER := 4.6
## The structure whose chest stands in some caves.
const SEA_CAVE := "sea_cave"
const FIRST_CAVE := "sfirst"

static var _caves: Dictionary = {}  # Vector4i(version, seed, cx, cz) -> cave or {}
static var _first: Dictionary = {}  # Vector2i(version, seed) -> cave or {}
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var ACROSS: Array[float] = [-5.0, 0.0, 5.0]
static var ALONG: Array[float] = [5.0, 9.0]


## What the shore is like around x, z: cliffs above CLIFFS, beach below BEACH, rocky between.
static func character(world_seed: int, x: float, z: float) -> float:
	var n := TerrainGenerator._noises_for(world_seed)
	var c: float = n.cliffs.get_noise_2d(x * 0.6 + 4000.0, z * 0.6 - 4000.0)
	var p := Vector2(x, z)
	c += 1.5 * (1.0 - smoothstep(FIRST_REACH, FIRST_REACH + 40.0, p.distance_to(first_shore(world_seed, FIRST_ANGLE))))
	c -= 1.5 * (1.0 - smoothstep(FIRST_REACH, FIRST_REACH + 40.0, p.distance_to(first_shore(world_seed, -FIRST_ANGLE))))
	return c * smoothstep(12.0, 50.0, p.distance_to(first_shore(world_seed, 0.0)))  # rocky between the two


## About where the first sea's shore is, `turn` radians round it from the point nearest spawn.
static func first_shore(world_seed: int, turn: float) -> Vector2:
	var c := TerrainGenerator.first_sea_center(world_seed)
	return c - c.normalized().rotated(turn) * TerrainGenerator.FIRST_SEA_RADIUS


## The ground at x, z once the sea and its shore are shaped into ground at height `ground` (after lakes
## and rivers). `valley`: 0 to 1, how much a river valley runs here (rivers reach the sea at its level).
static func shape(world_seed: int, x: int, z: int, ground: int, valley: float) -> int:
	var s := TerrainGenerator.out_to_sea(world_seed, x, z)
	if s <= -INLAND:
		return ground
	var h := _raw(world_seed, x, z, ground, valley, s)
	if s > -45.0 and s < 12.0:
		var cut := cave_cut(world_seed, x, z)
		if cut != NO_CUT and h > cut.x and h <= cut.y + 1:
			return cut.x  # a cave's mouth, open to the sky
	return h


static func _raw(world_seed: int, x: int, z: int, ground: int, valley: float, s: float) -> int:
	var n := TerrainGenerator._noises_for(world_seed)
	var sea := float(TerrainGenerator.SEA_LEVEL)
	var bump: float = n.bumps.get_noise_2d(x * 1.4, z * 1.4)
	var c := character(world_seed, x, z)
	var cliff := smoothstep(CLIFFS - 0.04, CLIFFS + 0.04, c)
	var beach := 1.0 - smoothstep(BEACH - 0.04, BEACH + 0.04, c)
	if s > 0.0:
		# The sea bed: shelving off a beach, deep at once under a cliff.
		var depth := 0.7 + SEA_DEPTH * smoothstep(-6.0, 95.0, s) + cliff * 3.0 * smoothstep(0.0, 3.0, s) * (1.0 - smoothstep(12.0, 45.0, s))
		var bed := sea - depth + bump * smoothstep(12.0, 40.0, s)
		return maxi(roundi(minf(bed, sea - 1.0)), _stack(world_seed, x, z))
	var d := -s
	var near := 0.0
	if beach > 0.0:
		# A gentle slope, a crest of dunes, then the land behind.
		var dune := smoothstep(9.0, 17.0, d) * (1.0 - smoothstep(34.0, 48.0, d)) * maxf(0.0, n.bumps.get_noise_2d(x * 1.1 + 900.0, z * 1.1) + 0.35)
		near += beach * lerpf(sea + 0.2 + minf(d, 24.0) * 0.12 + dune * 3.6, ground, smoothstep(28.0, 62.0, d))
	var rocky := 1.0 - beach - cliff
	if rocky > 0.0:
		var shelf := sea + 1.0 + maxf(0.0, bump - 0.25) * 4.0
		near += rocky * lerpf(shelf, maxf(ground, sea + 2.0), smoothstep(14.0, 44.0, d))
	if cliff > 0.0:
		var face := smoothstep(0.5, 3.5, d + bump * 1.5)
		var top := maxf(ground, sea + CLIFF_HEIGHT + 4.0 * n.bumps.get_noise_2d(x * 0.4, z * 0.4))
		near += cliff * lerpf(sea - 2.0, lerpf(top, ground, smoothstep(30.0, 78.0, d)), face)
	near = lerpf(near, minf(near, sea + 1.0), valley * (1.0 - smoothstep(20.0, 60.0, d)))
	var h := roundi(near)
	if ground < TerrainGenerator.SEA_LEVEL:
		return mini(h, ground)  # a river's mouth, or a lake by the sea
	if rocky > 0.6 and d > 3.0 and d < 15.0 and h <= TerrainGenerator.SEA_LEVEL + 2:
		h = mini(h, _pool(world_seed, x, z))
	return h


## The top of the sea stack at x, z, or far down if there is none.
static func _stack(world_seed: int, x: int, z: int) -> int:
	var cx := floori(float(x) / STACK_CELL)
	var cz := floori(float(z) / STACK_CELL)
	var salt := world_seed ^ 0x51ac4000
	if TerrainGenerator.roll(salt, cx, cz) > 0.4:
		return -1000
	var mx := cx * STACK_CELL + 6 + int(TerrainGenerator.roll(salt ^ 1, cx, cz) * (STACK_CELL - 12))
	var mz := cz * STACK_CELL + 6 + int(TerrainGenerator.roll(salt ^ 2, cx, cz) * (STACK_CELL - 12))
	var r := 2.0 + TerrainGenerator.roll(salt ^ 3, cx, cz) * 2.6
	var d := Vector2(x - mx, z - mz).length() + (TerrainGenerator.roll(salt ^ 4, x, z) - 0.5) * 0.9
	if d > r + 1.0:
		return -1000
	var out := TerrainGenerator.out_to_sea(world_seed, mx, mz)
	if out < 9.0 or out > 46.0 or character(world_seed, mx, mz) < CLIFFS:
		return -1000
	var top := TerrainGenerator.SEA_LEVEL + 5 + int(TerrainGenerator.roll(salt ^ 5, cx, cz) * 10.0)
	if d > r:
		return TerrainGenerator.SEA_LEVEL - 1 + int(TerrainGenerator.roll(salt ^ 6, x, z) * 3.0)  # fallen rock at its foot
	return top - int(maxf(0.0, d - r * 0.5) * 2.2)


## The bed of the tidal pool at x, z, or far up if there is none. Pools fill with still water up to
## SEA_LEVEL, as all low ground does.
static func _pool(world_seed: int, x: int, z: int) -> int:
	var cx := floori(float(x) / POOL_CELL)
	var cz := floori(float(z) / POOL_CELL)
	var salt := world_seed ^ 0x70015000
	if TerrainGenerator.roll(salt, cx, cz) > 0.6:
		return 1000
	var r := 1.3 + TerrainGenerator.roll(salt ^ 1, cx, cz) * 1.7
	var m := Vector2(cx, cz) * POOL_CELL + Vector2(4, 4) + Vector2(TerrainGenerator.roll(salt ^ 2, cx, cz), TerrainGenerator.roll(salt ^ 3, cx, cz))
	var d := m.distance_to(Vector2(x, z))
	if d > r:
		return 1000
	return TerrainGenerator.SEA_LEVEL - (2 if d < r * 0.55 else 1)


# --- What it is made of -----------------------------------------------------------------------------

## What the shore changes about column x, z, whose ground is at `h`: {} away from the shore, else any of
## {ground: its top block, under: the block a few deep below it, rock: true with rock_block for a body of
## sea stone, plant: what stands on it, surf: true where its water breaks on the beach, cave: Vector2i
## (the cave's floor, its highest open block)}. Without `ground` the land goes on as usual.
static func surface(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var s := TerrainGenerator.out_to_sea(world_seed, x, z)
	if s <= -INLAND:
		return {}
	var sea := TerrainGenerator.SEA_LEVEL
	var c := character(world_seed, x, z)
	var r := TerrainGenerator.roll(world_seed ^ 0x5ea5011d, x, z)
	var d := -s
	var out := {}
	if s > -45.0 and s < 12.0:
		var cut := cave_cut(world_seed, x, z)
		if cut != NO_CUT and h > cut.y:
			out["cave"] = cut
			if TerrainGenerator.version >= 7 and Grottoes.glows(world_seed, x, z, cut) and Grottoes.cut(world_seed, x, z) == cut:
				out["cave_plant"] = TerrainGenerator.GLOWCAP
	var sand := c < BEACH + (r - 0.5) * 0.08
	if s > 0.0 and h >= sea:  # a sea stack
		out.merge({"ground": TerrainGenerator.GRASS if h >= sea + 9 and r < 0.75 else TerrainGenerator.SEA_STONE, "rock": true, "rock_block": TerrainGenerator.SEA_STONE})
		if out.ground == TerrainGenerator.GRASS and r < 0.2:
			out["plant"] = TerrainGenerator.BEACH_GRASS
		return out
	if s > 0.0:
		var stony := not sand and s < 16.0 + r * 8.0
		out.merge({"ground": TerrainGenerator.SEA_STONE if stony else (TerrainGenerator.SHELL_SAND if r < 0.06 else TerrainGenerator.SAND)})
		if stony:
			out.merge({"rock": true, "rock_block": TerrainGenerator.SEA_STONE})
		else:
			out["under"] = TerrainGenerator.SAND
			out["surf"] = s < 9.0 and h >= sea - 2 and _beside_land(world_seed, x, z)
		return out
	if sand:
		if d > 30.0 + r * 9.0:
			return out  # the land behind the dunes
		var shells := TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 1.3, z * 1.3)
		out.merge({"ground": TerrainGenerator.SHELL_SAND if d < 13.0 and (r < 0.05 or (shells > 0.25 and r < 0.6)) else TerrainGenerator.SAND, "under": TerrainGenerator.SAND})
		if h < sea:
			return out
		var log_way := _driftwood(world_seed, x, z, h) if d > 2.0 and d < 16.0 else -1
		if log_way >= 0:
			out["plant"] = TerrainGenerator.DRIFTWOOD + log_way
		elif d > 1.0 and d < 9.0 and TerrainGenerator.roll(world_seed ^ 0x6a5517, x, z) < 0.0025:
			out["plant"] = TerrainGenerator.SEA_GLASS
		elif d > 11.0 and (shells < -0.05 and r > 0.7 or r > 0.96):
			out["plant"] = TerrainGenerator.BEACH_GRASS
		return out
	if c < CLIFFS:
		if d > 15.0 + r * 5.0:
			return out
		out.merge({"ground": TerrainGenerator.SEA_STONE, "rock": true, "rock_block": TerrainGenerator.SEA_STONE})
		if h < sea and r < 0.4:
			out["ground"] = TerrainGenerator.SHELL_SAND
		return out
	if d < 40.0:  # cliffs are sea stone right through; grass grows on top
		out.merge({"rock": true, "rock_block": TerrainGenerator.SEA_STONE})
		if h < sea + 7 or d < 2.5 + r * 2.0:
			out["ground"] = TerrainGenerator.SEA_STONE
	return out


## True where no tree can stand: in the sea, on sand or bare sea stone.
static func is_bare(world_seed: int, x: int, z: int) -> bool:
	if TerrainGenerator.out_to_sea(world_seed, x, z) <= -INLAND:
		return false
	var made := surface(world_seed, x, z, TerrainGenerator.height_at(world_seed, x, z))
	return made.has("ground")


static func _beside_land(world_seed: int, x: int, z: int) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and TerrainGenerator.height_at(world_seed, x + dx, z + dz) >= TerrainGenerator.SEA_LEVEL:
				return true
	return false


## The way (0 along x, 1 along z) of the driftwood lying on column x, z, or -1. A log is 2 to 4 blocks
## long and lies on level sand.
static func _driftwood(world_seed: int, x: int, z: int, h: int) -> int:
	var cx := floori(float(x) / DRIFT_CELL)
	var cz := floori(float(z) / DRIFT_CELL)
	var salt := world_seed ^ 0x0d21f700
	if TerrainGenerator.roll(salt, cx, cz) > 0.45:
		return -1
	var way := 0 if TerrainGenerator.roll(salt ^ 1, cx, cz) < 0.5 else 1
	var length := 2 + int(TerrainGenerator.roll(salt ^ 2, cx, cz) * 3.0)
	var a := Vector2i(cx, cz) * DRIFT_CELL + Vector2i(1 + int(TerrainGenerator.roll(salt ^ 3, cx, cz) * (DRIFT_CELL - 5)), 1 + int(TerrainGenerator.roll(salt ^ 4, cx, cz) * (DRIFT_CELL - 5)))
	var step := Vector2i(1, 0) if way == 0 else Vector2i(0, 1)
	var off := Vector2i(x, z) - a
	var along := off.x if way == 0 else off.y
	if (off.y if way == 0 else off.x) != 0 or along < 0 or along >= length:
		return -1
	for i in length:
		var q := a + step * i
		var s := TerrainGenerator.out_to_sea(world_seed, q.x, q.y)
		if s > -2.0 or s < -16.0 or character(world_seed, q.x, q.y) > BEACH - 0.05 or TerrainGenerator.height_at(world_seed, q.x, q.y) != h:
			return -1
	return way


# --- Sea caves --------------------------------------------------------------------------------------

const NO_CUT := Vector2i(-1000, -1000)


## The part of a sea cave in column x, z: (its floor, its highest open block), or NO_CUT.
static func cave_cut(world_seed: int, x: int, z: int) -> Vector2i:
	var cut := _cut(first_cave(world_seed), x, z)
	if cut != NO_CUT:
		return cut
	cut = _cut(cave_in(world_seed, Vector2i(floori(float(x) / CAVE_CELL), floori(float(z) / CAVE_CELL))), x, z)
	return cut if cut != NO_CUT else Grottoes.cut(world_seed, x, z)  # v7: a grotto


static func _cut(cave: Dictionary, x: int, z: int) -> Vector2i:
	if cave.is_empty():
		return NO_CUT
	var rel := Vector2(x, z) - (cave.mouth as Vector2)
	var dir: Vector2 = cave.dir
	var length: float = cave.length
	var u := rel.dot(dir)
	if u < -7.0 or u > length + CHAMBER:
		return NO_CUT
	var v := rel.dot(dir.orthogonal()) - _bend(cave, u)
	var w := CAVE_WIDTH if u <= length else 0.0
	var from_end := absf(u - length)
	if from_end < CHAMBER:
		w = maxf(w, sqrt(CHAMBER * CHAMBER - from_end * from_end))
	if absf(v) > w:
		return NO_CUT
	var sea := TerrainGenerator.SEA_LEVEL
	var ledge := v * float(cave.side) > -0.3 or u > length - 1.5
	var arch := sqrt(maxf(0.0, 1.0 - pow(v / (w + 0.8), 2.0)))
	var roof := sea + 2 + roundi(arch * (3.2 if u > length - CHAMBER else 2.6))
	return Vector2i(sea if ledge and u > -1.0 else sea - 3, roof)


static func _bend(cave: Dictionary, u: float) -> float:
	var t := clampf(u / float(cave.length), 0.0, 1.0)
	return float(cave.bend) * t * t


## The cave in the first sea's cliffs that every world has.
static func first_cave(world_seed: int) -> Dictionary:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var cached: Variant = _first.get(key)
	_mutex.unlock()
	if cached != null:
		return cached
	var made := {}
	for i in 40:
		# Out from the middle of the first cliffs, a little further each time, both ways.
		var turn := FIRST_ANGLE + 0.008 * float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0)
		made = _cave_at(world_seed, first_shore(world_seed, turn), i)
		if not made.is_empty():
			made["id"] = FIRST_CAVE
			made["chest"] = true
			break
	_mutex.lock()
	_first[key] = made
	_mutex.unlock()
	return made


## The cave of square `q` (CAVE_CELL across), or {}.
static func cave_in(world_seed: int, q: Vector2i) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	_mutex.lock()
	var cached: Variant = _caves.get(key)
	_mutex.unlock()
	if cached != null:
		return cached
	var made := {}
	var salt := world_seed ^ 0x5eacafe
	var span := CAVE_CELL - 2 * CAVE_MARGIN
	for i in 6:
		var p := Vector2(q * CAVE_CELL) + Vector2.ONE * CAVE_MARGIN + Vector2(TerrainGenerator.roll(salt ^ (i * 2 + 1), q.x, q.y), TerrainGenerator.roll(salt ^ (i * 2 + 2), q.x, q.y)) * span
		if absf(TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y))) > 60.0:
			continue
		var found := _cave_at(world_seed, p, q.x * 31 + q.y + i)
		if found.is_empty():
			continue
		var local := (found.mouth as Vector2) - Vector2(q * CAVE_CELL)
		if minf(local.x, local.y) < CAVE_MARGIN or maxf(local.x, local.y) > CAVE_CELL - CAVE_MARGIN:
			continue
		var first := first_cave(world_seed)
		if not first.is_empty() and (first.mouth as Vector2).distance_to(found.mouth) < 70.0:
			continue
		found["id"] = "s%d_%d" % [q.x, q.y]
		found["chest"] = TerrainGenerator.roll(salt, q.x, q.y) < 0.5
		made = found
		break
	_mutex.lock()
	_caves[key] = made
	_mutex.unlock()
	return made


## A cave into the cliff at the shore nearest `p`, or {} if the cliff there would not hold one.
static func _cave_at(world_seed: int, p: Vector2, salt: int) -> Dictionary:
	var out_way := Vector2.ZERO
	for i in 8:  # walk to the waterline
		var s := TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y))
		out_way = Vector2(TerrainGenerator.out_to_sea(world_seed, roundi(p.x) + 4, roundi(p.y)) - TerrainGenerator.out_to_sea(world_seed, roundi(p.x) - 4, roundi(p.y)),
			TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y) + 4) - TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y) - 4)).normalized()
		if absf(s) < 0.8:
			break
		p -= out_way * clampf(s, -12.0, 12.0)
	if out_way == Vector2.ZERO or absf(TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y))) > 1.5:
		return {}
	if TerrainGenerator.version >= 14 and Lightspire.shore(world_seed, roundi(p.x), roundi(p.y)) < 40.0:
		return {}  # (none in the shores of Lightspire)
	var cave := {"mouth": p, "dir": -out_way, "length": 13.0 + TerrainGenerator.roll(world_seed ^ 0xcafe01, salt, 1) * 7.0,
		"bend": (TerrainGenerator.roll(world_seed ^ 0xcafe02, salt, 2) - 0.5) * 9.0, "side": 1 if TerrainGenerator.roll(world_seed ^ 0xcafe03, salt, 3) < 0.5 else -1}
	# Rock enough above and around all of it, and open sea in front.
	var across := (cave.dir as Vector2).orthogonal()
	for u in range(5, int(cave.length) + 7, 3):
		for v: float in ACROSS:
			var q := p + (cave.dir as Vector2) * u + across * (_bend(cave, u) + v)
			if _solid(world_seed, roundi(q.x), roundi(q.y)) < TerrainGenerator.SEA_LEVEL + 9:
				return {}
	for u: float in ALONG:
		var q := p - (cave.dir as Vector2) * u
		if _solid(world_seed, roundi(q.x), roundi(q.y)) > TerrainGenerator.SEA_LEVEL - 2:
			return {}
	var back := p + (cave.dir as Vector2) * (float(cave.length) + 2.0) + across * _bend(cave, float(cave.length) + 2.0)
	cave["back"] = Vector2i(roundi(back.x), roundi(back.y))
	return cave


## The ground at x, z before caves are cut.
static func _solid(world_seed: int, x: int, z: int) -> int:
	return TerrainGenerator._ground_before_falls(world_seed, x, z, false)


## Every sea cave whose mouth is within `reach` blocks of `pos` (x, z), the first one included.
static func caves_near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	if TerrainGenerator.version < 6:
		return out
	var first := first_cave(world_seed)
	if not first.is_empty() and pos.distance_to(first.mouth) <= reach:
		out.append(first)
	for qz in range(floori((pos.y - reach) / CAVE_CELL), floori((pos.y + reach) / CAVE_CELL) + 1):
		for qx in range(floori((pos.x - reach) / CAVE_CELL), floori((pos.x + reach) / CAVE_CELL) + 1):
			var c := cave_in(world_seed, Vector2i(qx, qz))
			if not c.is_empty() and pos.distance_to(c.mouth) <= reach:
				out.append(c)
	return out


## The chest standing in `cave`, as a structure for StructureSync, or null.
static func chest_of(cave: Dictionary) -> StructurePlacer.Placement:
	var s := StructurePlacer.structure(SEA_CAVE) if cave.get("chest", false) else null
	if s == null:
		return null
	var at: Vector2i = cave.back
	return StructurePlacer._placement("%s/%s" % [cave.id, SEA_CAVE], s, Vector3i(at.x, TerrainGenerator.SEA_LEVEL + 1, at.y))
