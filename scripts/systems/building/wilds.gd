class_name Wilds
extends RefCounted
## S5-5 (terrain version 6): the small things between landmarks, all pure functions of the seed: meadow
## ponds, fallen logs, boulders, tall grass, bushes, reeds by water, and the hanging gardens on cliffs
## (vines, some in flower). TerrainGenerator asks for a column's share of each.
##
## Order matters, so nothing asks for itself: the ground and every landmark are worked out without ponds;
## height_at() lays the ponds on top; logs, boulders and vines stand on that.

# --- Ponds ---
## At most one pond in each square of POND_CELL blocks, POND_CHANCE of the squares that have room for one.
const POND_CELL := 56
const POND_CHANCE := 0.4
const POND_MIN := 3.0
const POND_MAX := 5.5
## No ponds, logs or boulders this near the origin.
const SPAWN_CLEAR := 40.0
# --- Logs and boulders ---
const LOG_CELL := 20
const BOULDER_CELL := 36
const BOULDER_CHANCE := 0.45
# --- Hanging gardens ---
## A cliff is a drop of at least this many blocks to the next column.
const CLIFF := 4
const VINE_MAX := 8
# (Not const: terrain threads read it at once, see Ruins.AROUND.)
static var SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]  # as BlockLibrary.DIRS

static var _ponds: Dictionary = {}  # Vector4i(version, seed, cx, cz) -> pond or {}
static var _logs: Dictionary = {}
static var _boulders: Dictionary = {}


# --- Ponds ------------------------------------------------------------------------------------------

## The pond over column x, z: {water: the y of its surface, bed: the ground under it}, or {}.
static func pond_at(world_seed: int, x: int, z: int) -> Dictionary:
	if TerrainGenerator.version < 6:
		return {}
	var p := pond_in(world_seed, Vector2i(floori(float(x) / POND_CELL), floori(float(z) / POND_CELL)))
	if p.is_empty():
		return {}
	var out := _pond_reach(world_seed, p, x, z)
	if out > 1.0:
		return {}
	return {"water": p.water, "bed": int(p.water) - (2 if out < 0.6 else 1)}


## How far out column x, z is in pond `p`: under 1 is water.
static func _pond_reach(world_seed: int, p: Dictionary, x: int, z: int) -> float:
	var d := Vector2(x, z) - Vector2(p.center)
	var turn := TerrainGenerator.roll(world_seed ^ 0x90d5, int(p.center.x), int(p.center.y)) * TAU
	return d.length() / (float(p.radius) * (1.0 + 0.2 * sin(d.angle() * 2.0 + turn) + 0.1 * sin(d.angle() * 3.0 - turn)))


## The pond in square `q`: {center: Vector2i, radius, water: y}, or {}.
static func pond_in(world_seed: int, q: Vector2i) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	var known: Variant = Ruins._cached(_ponds, key)
	return known if known != null else Ruins._keep(_ponds, key, _find_pond(world_seed, q))


static func _find_pond(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x90d00001
	if TerrainGenerator.roll(salt, q.x, q.y) >= POND_CHANCE:
		return {}
	var radius := lerpf(POND_MIN, POND_MAX, TerrainGenerator.roll(salt ^ 1, q.x, q.y))
	var edge := ceili(POND_MAX * 1.3) + 3
	for t in 5:
		var c := q * POND_CELL + Vector2i(edge + int(TerrainGenerator.roll(salt ^ (t * 31 + 2), q.x, q.y) * (POND_CELL - 2 * edge)),
			edge + int(TerrainGenerator.roll(salt ^ (t * 31 + 3), q.y, q.x) * (POND_CELL - 2 * edge)))
		if not _open_meadow(world_seed, c, edge):
			continue
		var p := {"center": c, "radius": radius, "water": 0}
		var lo := 1 << 30
		var hi := -(1 << 30)
		for z in range(c.y - edge, c.y + edge + 1):
			for x in range(c.x - edge, c.x + edge + 1):
				if _pond_reach(world_seed, p, x, z) <= 1.45:  # its water and its banks
					var h := TerrainGenerator.height_before_paths(world_seed, x, z)
					lo = mini(lo, h)
					hi = maxi(hi, h)
					if not PathPlanner.at(world_seed, x, z).is_empty():
						hi = 1 << 20
		if hi - lo > 2 or lo <= TerrainGenerator.SEA_LEVEL + 2:
			continue
		p.water = lo
		return p
	return {}


## True if around `c` there is only meadow: no other biome, landmark, ruin or waterfall within `r`.
static func _open_meadow(world_seed: int, c: Vector2i, r: int) -> bool:
	if Vector2(c).length() < SPAWN_CLEAR + r or StructurePlacer.near(world_seed, c.x, c.y, r + 2):
		return false
	var place := Regions.place_at(world_seed, c.x, c.y)
	if not place.is_empty() and Vector2(c).distance_to(place.center) < float(place.radius) + r + 4.0:
		return false
	for d: Vector2i in [Vector2i.ZERO, Vector2i(r, r), Vector2i(-r, r), Vector2i(r, -r), Vector2i(-r, -r)]:
		var p := c + d
		if TerrainGenerator.grove_weight(world_seed, p.x, p.y) > 0.1 or TerrainGenerator.highland_weight(world_seed, p.x, p.y) > 0.05 \
				or TerrainGenerator.ruinwood_weight(world_seed, p.x, p.y) > 0.05 or TerrainGenerator.coast_weight(world_seed, p.x, p.y) > 0.05 \
				or not TerrainGenerator.falls_at(world_seed, p.x, p.y).is_empty():
			return false
	return true


## True if a pond's water is within `r` blocks of x, z.
static func pond_near(world_seed: int, x: int, z: int, r: int) -> bool:
	if TerrainGenerator.version < 6:
		return false
	var p := pond_in(world_seed, Vector2i(floori(float(x) / POND_CELL), floori(float(z) / POND_CELL)))
	if p.is_empty() or Vector2(x, z).distance_to(p.center) > POND_MAX * 1.3 + r:
		return false
	for d: Vector2i in [Vector2i.ZERO, Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
		if _pond_reach(world_seed, p, x + d.x, z + d.y) <= 1.0:
			return true
	return false


# --- What grows ---------------------------------------------------------------------------------------

## The plant on open ground `ground` (GRASS or MOSS) at x, z where nothing else grows, or AIR.
static func plant_on(world_seed: int, x: int, z: int, ground: int) -> int:
	if ground != TerrainGenerator.GRASS and ground != TerrainGenerator.MOSS or Vector2(x, z).length() < 8.0:
		return TerrainGenerator.AIR
	var r := TerrainGenerator.roll(world_seed ^ 0x6a55, x, z)
	if r > 0.46:
		return TerrainGenerator.AIR  # (more than any of the chances below: most columns are done here)
	if pond_near(world_seed, x, z, 1):
		return TerrainGenerator.REEDS if r < 0.4 else TerrainGenerator.AIR
	var patch: float = TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 0.8 + 900.0, z * 0.8 - 900.0)
	var woods := maxf(TerrainGenerator.grove_weight(world_seed, x, z), TerrainGenerator.ruinwood_weight(world_seed, x, z))
	var bushes := 0.006 + 0.02 * smoothstep(0.1, 0.6, woods)
	if r < bushes:  # one in three with berries
		return TerrainGenerator.RIPE_BERRY_BUSH if TerrainGenerator.roll(world_seed ^ 0xbe44, x, z) < 0.35 else TerrainGenerator.BUSH
	if ground == TerrainGenerator.MOSS:
		return TerrainGenerator.AIR
	var tall := 0.05 + 0.38 * smoothstep(0.02, 0.4, patch)
	tall *= 1.0 - 0.6 * TerrainGenerator.highland_weight(world_seed, x, z)
	return TerrainGenerator.TALL_GRASS if r < bushes + tall else TerrainGenerator.AIR


## True where a water lily floats on still water `depth` deep: in patches on ponds and in the shallows of
## lakes and rivers, never at sea.
static func lily_on(world_seed: int, x: int, z: int, depth: int) -> bool:
	if depth > 3 or TerrainGenerator.roll(world_seed ^ 0x1117, x, z) > 0.4 \
			or TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 1.1 - 500.0, z * 1.1) < 0.05:
		return false
	return TerrainGenerator.coast_weight(world_seed, x, z) < 0.05


## REEDS or AIR on the sandy shore column x, z of a lake or river (its ground above the water).
static func reeds_on(world_seed: int, x: int, z: int) -> int:
	if TerrainGenerator.roll(world_seed ^ 0x4eed, x, z) > 0.6 \
			or TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 1.3, z * 1.3) < 0.0:
		return TerrainGenerator.AIR
	for d in SIDES:
		if TerrainGenerator.has_water(world_seed, x + d.x, z + d.y):
			return TerrainGenerator.REEDS
	return TerrainGenerator.AIR


# --- Logs and boulders ----------------------------------------------------------------------------------

## True where a log or a boulder has room on column x, z: dry, open ground, clear of landmarks and ruins.
static func _room(world_seed: int, x: int, z: int) -> bool:
	return Vector2(x, z).length() > SPAWN_CLEAR and not TerrainGenerator.is_wet(world_seed, x, z) \
		and TerrainGenerator.coast_weight(world_seed, x, z) < 0.3 and TerrainGenerator.falls_at(world_seed, x, z).is_empty() \
		and not StructurePlacer.near(world_seed, x, z, 3) and not TerrainGenerator._near_route(world_seed, x, z, 1) \
		and Glades.at(world_seed, x, z, 3.0).is_empty() and not Ruins.occupied(world_seed, x, z) \
		and Ruins.over(world_seed, x, z, TerrainGenerator.height_at(world_seed, x, z)).is_empty()


## True if a tree's trunk stands on column x, z.
static func _trunk(world_seed: int, x: int, z: int) -> bool:
	var t := TerrainGenerator.tree_in_cell(world_seed, floori(float(x) / TerrainGenerator.TREE_CELL), floori(float(z) / TerrainGenerator.TREE_CELL))
	if not t.is_empty() and int(t.x) == x and int(t.z) == z:
		return true
	var g := TerrainGenerator.giant_in_cell(world_seed, floori(float(x) / TerrainGenerator.GIANT_CELL), floori(float(z) / TerrainGenerator.GIANT_CELL))
	return not g.is_empty() and x - int(g.x) in [0, 1] and z - int(g.z) in [0, 1]


## The fallen log in square `q` of LOG_CELL: {at: Vector3i, way: 0 along x or 1 along z, length}, or {}.
static func log_in(world_seed: int, q: Vector2i) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	var known: Variant = Ruins._cached(_logs, key)
	return known if known != null else Ruins._keep(_logs, key, _find_log(world_seed, q))


static func _find_log(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x106f
	var way := int(TerrainGenerator.roll(salt ^ 1, q.x, q.y) * 2.0)
	var length := 3 + int(TerrainGenerator.roll(salt ^ 2, q.x, q.y) * 3.0)
	var at := q * LOG_CELL + Vector2i(1 + int(TerrainGenerator.roll(salt ^ 3, q.x, q.y) * (LOG_CELL - 7)),
		1 + int(TerrainGenerator.roll(salt ^ 4, q.y, q.x) * (LOG_CELL - 7)))
	var woods := maxf(TerrainGenerator.grove_weight(world_seed, at.x, at.y), TerrainGenerator.ruinwood_weight(world_seed, at.x, at.y))
	if TerrainGenerator.roll(salt, q.x, q.y) >= 0.1 + 0.4 * woods or TerrainGenerator.highland_weight(world_seed, at.x, at.y) > 0.2:
		return {}
	var h := TerrainGenerator.height_at(world_seed, at.x, at.y)
	for i in length:
		var c := at + (Vector2i(i, 0) if way == 0 else Vector2i(0, i))
		if TerrainGenerator.height_at(world_seed, c.x, c.y) != h or not _room(world_seed, c.x, c.y) or _trunk(world_seed, c.x, c.y) or not _rock_on(world_seed, c.x, c.y, h).is_empty():
			return {}
	return {"at": Vector3i(at.x, h + 1, at.y), "way": way, "length": length}


## The boulder in square `q` of BOULDER_CELL: {center: Vector2i, base: y, size: Vector3}, or {}.
static func boulder_in(world_seed: int, q: Vector2i) -> Dictionary:
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	var known: Variant = Ruins._cached(_boulders, key)
	return known if known != null else Ruins._keep(_boulders, key, _find_boulder(world_seed, q))


static func _find_boulder(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0xb01de4
	if TerrainGenerator.roll(salt, q.x, q.y) >= BOULDER_CHANCE:
		return {}
	var c := q * BOULDER_CELL + Vector2i(4 + int(TerrainGenerator.roll(salt ^ 1, q.x, q.y) * (BOULDER_CELL - 8)),
		4 + int(TerrainGenerator.roll(salt ^ 2, q.y, q.x) * (BOULDER_CELL - 8)))
	var size := Vector3(1.2 + TerrainGenerator.roll(salt ^ 3, q.x, q.y) * 1.4, 1.1 + TerrainGenerator.roll(salt ^ 4, q.x, q.y) * 1.5,
		1.2 + TerrainGenerator.roll(salt ^ 5, q.x, q.y) * 1.4)
	var lo := 1 << 30
	var hi := -(1 << 30)
	for z in range(c.y - 2, c.y + 3):
		for x in range(c.x - 2, c.x + 3):
			if Vector2((x - c.x) / size.x, (z - c.y) / size.z).length() > 1.0:
				continue
			if not _room(world_seed, x, z) or _trunk(world_seed, x, z):
				return {}
			var h := TerrainGenerator.height_at(world_seed, x, z)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	return {"center": c, "base": lo + 1, "size": size} if hi - lo <= 1 else {}


## True where a log or boulder lies on column x, z: no creature or stone goes there.
static func occupied(world_seed: int, x: int, z: int) -> bool:
	return TerrainGenerator.version >= 6 and not _lying(world_seed, x, z, TerrainGenerator.height_at(world_seed, x, z)).is_empty()


## The log or boulder on column x, z, whose ground is at `h`: {y -> block}.
static func _lying(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := {}
	var fallen := log_in(world_seed, Vector2i(floori(float(x) / LOG_CELL), floori(float(z) / LOG_CELL)))
	if not fallen.is_empty():
		var at: Vector3i = fallen.at
		var along := x - at.x if fallen.way == 0 else z - at.z
		if along >= 0 and along < int(fallen.length) and (z == at.z if fallen.way == 0 else x == at.x):
			out[at.y] = TerrainGenerator.FALLEN_LOG + int(fallen.way)
	out.merge(_rock_on(world_seed, x, z, h))
	return out


## The boulder's part of column x, z: {y -> block}.
static func _rock_on(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := {}
	var rock := boulder_in(world_seed, Vector2i(floori(float(x) / BOULDER_CELL), floori(float(z) / BOULDER_CELL)))
	if rock.is_empty():
		return out
	var c: Vector2i = rock.center
	var size: Vector3 = rock.size
	var flat := Vector2((x - c.x) / size.x, (z - c.y) / size.z).length_squared()
	if flat <= 1.0:
		for y in range(h + 1, int(rock.base) + ceili(size.y)):
			if flat + pow((y - int(rock.base)) / size.y, 2) <= 1.0:
				out[y] = TerrainGenerator.STONE
	return out


# --- All of it --------------------------------------------------------------------------------------------

## The log, boulder and hanging vines in column x, z, whose ground is at `h`: {y -> block}.
static func over(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := _lying(world_seed, x, z, h)
	if out.is_empty() and gardens(world_seed, x, z):
		_hang(world_seed, x, z, h, out)
	return out


## True where cliffs are hung with vines: in patches, in the Highlands and along the sea's cliffs.
static func gardens(world_seed: int, x: int, z: int) -> bool:
	if TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 0.22 - 300.0, z * 0.22 + 300.0) < 0.12:
		return false
	if TerrainGenerator.highland_weight(world_seed, x, z) > 0.4:
		return true
	var s := TerrainGenerator.out_to_sea(world_seed, x, z)
	return s > -Coast.INLAND and s < 14.0 and Coast.character(world_seed, x, z) > Coast.CLIFFS


static func _hang(world_seed: int, x: int, z: int, h: int, out: Dictionary) -> void:
	if not TerrainGenerator.falls_at(world_seed, x, z).is_empty() or StructurePlacer.near(world_seed, x, z, 2):
		return
	var least := maxi(h, TerrainGenerator.SEA_LEVEL if h < TerrainGenerator.SEA_LEVEL else h) + 1
	for i in 4:
		if TerrainGenerator.roll(world_seed ^ (0x4a9e + i), x, z) > 0.62:
			continue
		var n := Vector2i(x, z) + SIDES[i]
		var top := TerrainGenerator.height_at(world_seed, n.x, n.y)
		if top - h < CLIFF or Coast.cave_cut(world_seed, n.x, n.y) != Coast.NO_CUT \
				or not TerrainGenerator.falls_at(world_seed, n.x, n.y).is_empty():
			continue
		var length := 2 + int(TerrainGenerator.roll(world_seed ^ (0x4aae + i), x, z) * (VINE_MAX - 1))
		for y in range(top, maxi(least, top - length + 1) - 1, -1):
			if not out.has(y):
				var bloom := TerrainGenerator.roll(world_seed ^ (y * 7919 + 5), x, z) < 0.3
				out[y] = (TerrainGenerator.FLOWERING_VINES if bloom else TerrainGenerator.VINES) + i
