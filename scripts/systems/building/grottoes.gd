class_name Grottoes
extends RefCounted
## S5-11 (terrain version 7): hidden grottoes in the sea cliffs. Pure functions of the seed.
## From outside, a sea cave like any other (Coast); but the tunnel opens into a round, domed hall with a deep
## pool, a ledge all round it, glowcaps, and glow-worms on the ceiling (GrottoEffects). Every world has one in
## the cliffs of its first sea (first()), and more stand along the coasts of the whole world.
##
## A grotto: {id: "g<x>_<z>" or "gfirst", mouth: Vector2, dir: Vector2 (inland), length (of the tunnel),
##   side: 1 or -1 (which side of the tunnel the ledge is on), hall: Vector2 (its middle), center: Vector2i,
##   name_key, radius, below (you have found it only from inside: under this height), built: true}.
##
## They only ever add to version 6: a grotto keeps clear of every sea cave.

const FIRST := "gfirst"
const CELL := 224
## A mouth keeps this far inside its square, so a column only ever asks about its own square.
const MARGIN := 44
const CHANCE := 0.75
const TUNNEL := 2.4
const HALL := 8.0
const POOL := 4.4
## The rock over the hall is at least this high above the sea.
const ROCK := 10
const NO_CUT := Vector2i(-1000, -1000)

static var _cells: Dictionary = {}  # Vector4i(version, seed, qx, qz) -> grotto or {}
static var _first: Dictionary = {}  # Vector2i(version, seed) -> grotto or {}
static var _mutex := Mutex.new()


## The part of a grotto in column x, z: (its floor, its highest open block), or NO_CUT.
static func cut(world_seed: int, x: int, z: int) -> Vector2i:
	if TerrainGenerator.version < 7:
		return NO_CUT
	var c := _cut(first(world_seed), x, z)
	return c if c != NO_CUT else _cut(in_square(world_seed, _square(x, z)), x, z)


static func _square(x: int, z: int) -> Vector2i:
	return Vector2i(floori(float(x) / CELL), floori(float(z) / CELL))


static func _cut(g: Dictionary, x: int, z: int) -> Vector2i:
	if g.is_empty():
		return NO_CUT
	var p := Vector2(x, z)
	var sea := TerrainGenerator.SEA_LEVEL
	var r := p.distance_to(g.hall)
	var rel := p - (g.mouth as Vector2)
	var u := rel.dot(g.dir)
	var v := rel.dot((g.dir as Vector2).orthogonal())
	var out := NO_CUT
	if u >= -7.0 and u <= float(g.length) + 2.0 and absf(v) <= TUNNEL:
		var arch := sqrt(maxf(0.0, 1.0 - pow(v / (TUNNEL + 0.8), 2.0)))
		var ledge := v * float(g.side) > -0.3
		out = Vector2i(sea if ledge and u > -1.0 else sea - 3, sea + 2 + roundi(arch * 2.4))
	if r <= HALL:
		var dome := sea + 3 + roundi(4.0 * sqrt(maxf(0.0, 1.0 - pow(r / (HALL + 0.6), 2.0))))
		var a := (p - (g.hall as Vector2)).angle()
		var edge := POOL + 0.7 * sin(a * 3.0 + float(g.length))
		var bed := sea - (4 if r < edge - 1.6 else 2) if r < edge else sea
		if out != NO_CUT and out.x < sea and bed == sea:
			bed = out.x  # the tunnel's water runs on into the pool
		out = Vector2i(bed, maxi(dome, out.y))
	return out


## True where a glowcap grows on a hall's ledge, in a column whose cut is `c`.
static func glows(world_seed: int, x: int, z: int, c: Vector2i) -> bool:
	return c.x == TerrainGenerator.SEA_LEVEL and TerrainGenerator.roll(world_seed ^ 0x6107ca9, x, z) < 0.13


## The one in the first sea's cliffs that every world has ({} before version 7).
static func first(world_seed: int) -> Dictionary:
	if TerrainGenerator.version < 7:
		return {}
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var known: Variant = _first.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var made := {}
	for i in 160:
		# Out from the middle of the first cliffs, a little further each time, both ways.
		var turn := Coast.FIRST_ANGLE + 0.006 * float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0)
		made = _at(world_seed, Coast.first_shore(world_seed, turn), i)
		if not made.is_empty():
			made["id"] = FIRST
			break
	_mutex.lock()
	_first[key] = made
	_mutex.unlock()
	return made


static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	if TerrainGenerator.version < 7:
		return {}
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _cells.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var made := {}
	var salt := world_seed ^ 0x6107700
	var span := CELL - 2 * MARGIN
	if TerrainGenerator.roll(salt, q.x, q.y) < CHANCE:
		for i in 16:
			var p := Vector2(q * CELL) + Vector2.ONE * MARGIN + Vector2(TerrainGenerator.roll(salt ^ (i * 2 + 1), q.x, q.y), TerrainGenerator.roll(salt ^ (i * 2 + 2), q.x, q.y)) * span
			if absf(TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y))) > 70.0:
				continue
			var found := _at(world_seed, p, q.x * 37 + q.y * 5 + i)
			if found.is_empty():
				continue
			var local := (found.mouth as Vector2) - Vector2(q * CELL)
			var one := first(world_seed)
			if minf(local.x, local.y) < MARGIN or maxf(local.x, local.y) > CELL - MARGIN \
					or not one.is_empty() and (one.mouth as Vector2).distance_to(found.mouth) < 180.0:
				continue
			found["id"] = "g%d_%d" % [q.x, q.y]
			made = found
			break
	_mutex.lock()
	_cells[key] = made
	_mutex.unlock()
	return made


## A grotto into the cliff at the shore nearest `p`, or {} if the cliff there would not hold one.
static func _at(world_seed: int, p: Vector2, salt: int) -> Dictionary:
	var out_way := Vector2.ZERO
	for i in 8:  # walk to the waterline
		var x := roundi(p.x)
		var z := roundi(p.y)
		var s := TerrainGenerator.out_to_sea(world_seed, x, z)
		out_way = Vector2(TerrainGenerator.out_to_sea(world_seed, x + 4, z) - TerrainGenerator.out_to_sea(world_seed, x - 4, z),
			TerrainGenerator.out_to_sea(world_seed, x, z + 4) - TerrainGenerator.out_to_sea(world_seed, x, z - 4)).normalized()
		if absf(s) < 0.8:
			break
		p -= out_way * clampf(s, -12.0, 12.0)
	if out_way == Vector2.ZERO or absf(TerrainGenerator.out_to_sea(world_seed, roundi(p.x), roundi(p.y))) > 1.5 \
			or Coast.character(world_seed, p.x, p.y) < Coast.CLIFFS \
			or TerrainGenerator.version >= 14 and Lightspire.shore(world_seed, roundi(p.x), roundi(p.y)) < 40.0:
		return {}
	var length := 11.0 + TerrainGenerator.roll(world_seed ^ 0x6107701, salt, 1) * 3.0
	var hall := p - out_way * (length + HALL - 2.0)
	var need := TerrainGenerator.SEA_LEVEL + ROCK
	for k in 9:
		var q := hall + (Vector2.from_angle(TAU * k / 8.0) * (HALL + 1.0) if k < 8 else Vector2.ZERO)
		if Coast._solid(world_seed, roundi(q.x), roundi(q.y)) < need:
			return {}
	for u: float in [5.0, 9.0]:
		var rock := p - out_way * u
		var open := p + out_way * u
		if Coast._solid(world_seed, roundi(rock.x), roundi(rock.y)) < TerrainGenerator.SEA_LEVEL + 7 \
				or Coast._solid(world_seed, roundi(open.x), roundi(open.y)) > TerrainGenerator.SEA_LEVEL - 2:
			return {}
	for cave: Dictionary in Coast.caves_near(world_seed, hall, 60.0):
		for at: Vector2 in [cave.mouth, Vector2(cave.back), (cave.mouth as Vector2).lerp(Vector2(cave.back), 0.5)]:
			if at.distance_to(hall) < HALL + 8.0 or at.distance_to(p) < 12.0:
				return {}
	return {"mouth": p, "dir": -out_way, "length": length, "side": 1 if TerrainGenerator.roll(world_seed ^ 0x6107702, salt, 2) < 0.5 else -1,
		"hall": hall, "center": Vector2i(hall.round()), "name_key": "landmark.grotto", "radius": 12.0,
		"below": TerrainGenerator.SEA_LEVEL + 8.0, "built": true}


## Every grotto whose hall is within `reach` blocks of `pos` (x, z).
static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	var one := first(world_seed)
	if not one.is_empty() and pos.distance_to(one.hall) <= reach:
		out.append(one)
	if TerrainGenerator.version >= 7:
		var a := _square(floori(pos.x - reach - 30.0), floori(pos.y - reach - 30.0))
		var b := _square(floori(pos.x + reach + 30.0), floori(pos.y + reach + 30.0))
		for qz in range(a.y, b.y + 1):
			for qx in range(a.x, b.x + 1):
				var g := in_square(world_seed, Vector2i(qx, qz))
				if not g.is_empty() and pos.distance_to(g.hall) <= reach:
					out.append(g)
	return out


## The grotto called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if TerrainGenerator.version < 7 or not id.begins_with("g") or id.length() > 24:
		return {}
	if id == FIRST:
		return first(world_seed)
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var g := in_square(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return g if g.get("id", "") == id else {}


## The chest and note on grotto `g`'s ledge, at the far side from the way in.
static func things_of(g: Dictionary) -> StructurePlacer.Placement:
	var s := StructurePlacer.structure("grotto")
	var at := (g.hall as Vector2) + (g.dir as Vector2) * 6.4
	return StructurePlacer._placement("%s/grotto" % g.id, s, Vector3i(roundi(at.x) - 1, TerrainGenerator.SEA_LEVEL + 1, roundi(at.y)))
