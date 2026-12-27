class_name ThroneHalls
extends RefCounted
## S14-3 (terrain version 13): the Hollow King's hall, under the halls of Ruinwood's old cities (Catacombs). Pure functions of the seed.
##
## A gate of carved stone in the north wall of the halls, a stair behind it, down to the east, and at its foot a door to the south: one great
## room right under the maze, so that there is always rock enough over it. Mirrors, guards and the king himself are no blocks (KingView).
## The gate opens (as world edits: KingSync) once every old lamp up in the halls burns.
##
## A plan: {id: "k<i>_<j>", heart: "h<i>_<j>", columns: Vector2i -> {y -> block}, gate: Array[Vector3i], middle: Vector3 (of the floor),
##   foot: Vector3 (of the stair), before: Vector3 (the halls' side of the gate), box: AABB (the room itself)}.
##
## They only add to version 12: a world made then can be given them (closed_by), except where someone has built. Those are in `closed`.

## How far under the floor of the halls the hall's own floor lies, and how high the hall is.
const DOWN := 10
const HIGH := 8
## Half as wide and as long, not counting its middle.
const HALF := 11
## The guards' plinths and the pillars, from the middle of the room.
static var PLINTHS: Array[Vector2i] = [Vector2i(-9, -4), Vector2i(9, -4), Vector2i(-9, 4), Vector2i(9, 4), Vector2i(-6, 10), Vector2i(6, 10)]
static var PILLARS: Array[Vector2i] = [Vector2i(-9, -8), Vector2i(9, -8), Vector2i(-9, 0), Vector2i(9, 0), Vector2i(-9, 8), Vector2i(9, 8)]

## Halls that are not in this world: id -> true. Replaced as a whole, before the terrain is built.
static var closed: Dictionary = {}
static var _plans: Dictionary = {}  # Vector4i(version, seed, x, z) -> plan or {}
static var _mutex := Mutex.new()


## Sets which halls are not there (ids from a save or the host: anything goes).
static func close(ids: Variant) -> void:
	var out := {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and (id as String).begins_with("k") and (id as String).length() <= 24 and out.size() < 4096:
				out[id] = true
	closed = out


## The hall under heart `h`, or {} if the city has no halls for it to lie under. (`closed` is not looked at.)
static func plan(world_seed: int, h: Dictionary) -> Dictionary:
	var c: Vector2i = h.center
	var key := Vector4i(TerrainGenerator.version, world_seed, c.x, c.y)
	_mutex.lock()
	var known: Variant = _plans.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var above := Catacombs.plan(world_seed, h)
	var made := {} if above.is_empty() else _make(world_seed, h, above)
	_mutex.lock()
	_plans[key] = made
	_mutex.unlock()
	return made


## What the hall puts in column x, z: {y -> block}, or {}. (Not a copy: do not change it.)
static func column(world_seed: int, x: int, z: int) -> Dictionary:
	if TerrainGenerator.version < 13:
		return {}
	for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(x, z), Catacombs.REACH):
		var d := Vector2i(x, z) - (h.center as Vector2i)
		if absi(d.x) > 20 or d.y > 0 or Catacombs.closed.has(h.id) or closed.has(_id(h.id)):
			continue
		var part: Variant = (plan(world_seed, h).get("columns", {}) as Dictionary).get(Vector2i(x, z))
		if part != null:
			return part
	return {}


## The halls (that this world has) whose city's heart is within `reach` of `pos`. Slow the first time: `wait` as in Catacombs.near.
static func near(world_seed: int, pos: Vector2, reach: float, wait: bool = true) -> Array:
	var out: Array = []
	if TerrainGenerator.version >= 13:
		for u: Dictionary in Catacombs.near(world_seed, pos, reach, wait):
			if not closed.has(_id(u.heart)):
				out.append(plan(world_seed, Ruins.heart_by_id(world_seed, u.heart)))
	return out


## The hall `pos` is in (its stair counts too), or {}.
static func at(world_seed: int, pos: Vector3) -> Dictionary:
	if TerrainGenerator.version < 13 or pos.y > 60.0:
		return {}
	for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(pos.x, pos.z), Catacombs.REACH):
		if Catacombs.closed.has(h.id) or closed.has(_id(h.id)) or pos.y > Ruins.heart_level(world_seed, h):
			continue
		var p := plan(world_seed, h)
		if not p.is_empty() and (p.box as AABB).merge(p.stair).has_point(pos):
			return p
	return {}


static func by_id(world_seed: int, id: String) -> Dictionary:
	if TerrainGenerator.version < 13 or not id.begins_with("k") or closed.has(id):
		return {}
	var h := Ruins.heart_by_id(world_seed, "h" + id.substr(1))
	return {} if h.is_empty() or Catacombs.closed.has(h.id) else plan(world_seed, h)


## The halls that would meet something players have put in place: `edits` is cell -> block. What they only dug away is in nobody's way.
static func closed_by(world_seed: int, edits: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for e: Vector3i in edits:
		if e.y > 40 or edits[e] == TerrainGenerator.AIR:
			continue
		for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(e.x, e.z), Catacombs.REACH):
			var id := _id(h.id)
			if not out.has(id) and not Catacombs.closed.has(h.id) and ((plan(world_seed, h).get("columns", {}) as Dictionary).get(Vector2i(e.x, e.z), {}) as Dictionary).has(e.y):
				out.append(id)
	return out


static func _id(heart: String) -> String:
	return "k" + heart.substr(1)


static func _make(world_seed: int, h: Dictionary, above: Dictionary) -> Dictionary:
	var c: Vector2i = h.center
	var up: int = above.floor
	var down := up - DOWN
	var far := int((above.box as AABB).position.z) + 4  # (the middle of the northernmost rooms)
	var gx := c.x - Catacombs.PITCH
	var cells := {}
	var carve := func(lo: Vector3i, hi: Vector3i) -> void:
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				for x in range(lo.x, hi.x + 1):
					cells[Vector3i(x, y, z)] = TerrainGenerator.AIR
	# From the last room to the gate, the landing behind it, and the stair to the east.
	carve.call(Vector3i(gx - 1, up + 1, far - 3), Vector3i(gx + 1, up + 3, far - 2))
	carve.call(Vector3i(gx - 1, up + 1, far - 7), Vector3i(gx + 1, up + 3, far - 5))
	for k in range(1, DOWN + 1):
		var y := up - k + 1
		carve.call(Vector3i(gx + 1 + k, y + 1, far - 7), Vector3i(gx + 1 + k, y + 4, far - 5))
		for z in range(far - 7, far - 4):
			cells[Vector3i(gx + 1 + k, y, z)] = BlockLibrary.CITY_STAIRS + BlockLibrary.DIRS.find(Vector3i(-1, 0, 0))
	var door := gx + DOWN + 3
	carve.call(Vector3i(door - 1, down + 1, far - 7), Vector3i(door + 1, down + 4, far - 4))
	# The room.
	var m := Vector3i(door, down, far - 3 + HALF)
	carve.call(m + Vector3i(-HALF, 1, -HALF), m + Vector3i(HALF, HIGH, HALF))
	var floors := {}
	for z in range(-HALF, 8):
		for x in range(-1, 2):
			floors[m + Vector3i(x, 0, z)] = TerrainGenerator.CARVED_STONE
	for at in PILLARS:
		for y in range(1, HIGH + 1):
			cells[m + Vector3i(at.x, y, at.y)] = TerrainGenerator.CARVED_STONE if y in [1, HIGH] else TerrainGenerator.CITY_STONE
	for at in PLINTHS:
		cells[m + Vector3i(at.x, 1, at.y)] = TerrainGenerator.CARVED_STONE
	for x in range(-3, 4):
		cells[m + Vector3i(x, 1, 8)] = BlockLibrary.CITY_STAIRS + BlockLibrary.DIRS.find(Vector3i(0, 0, 1))
		for z in range(9, HALF + 1):
			cells[m + Vector3i(x, 1, z)] = TerrainGenerator.CARVED_STONE
	# His throne: a seat, its arms, and a high back with a point.
	for x in range(-1, 2):
		cells[m + Vector3i(x, 2, 11)] = TerrainGenerator.CARVED_STONE
		cells[m + Vector3i(x, 3, 11)] = TerrainGenerator.CITY_STONE
		cells[m + Vector3i(x, 4, 11)] = TerrainGenerator.CITY_STONE
		cells[m + Vector3i(x, 5, 11)] = TerrainGenerator.CARVED_STONE if x != 0 else TerrainGenerator.CITY_STONE
	cells[m + Vector3i(0, 6, 11)] = TerrainGenerator.CARVED_STONE
	cells[m + Vector3i(0, 2, 10)] = BlockLibrary.CITY_SLAB
	for x: int in [-1, 1]:
		cells[m + Vector3i(x, 2, 10)] = TerrainGenerator.CARVED_STONE
	for z in range(-HALF + 1, 8):  # a red carpet to it
		cells[m + Vector3i(0, 1, z)] = BlockLibrary.RUG_RED
	cells[Vector3i(gx - 1, up + 1, far - 7)] = TerrainGenerator.GLOWCAP
	cells[Vector3i(door + 1, down + 1, far - 7)] = TerrainGenerator.GLOWCAP
	# The gate, last: everything round what is open is city stone.
	var gate: Array[Vector3i] = []
	for y in range(up + 1, up + 4):
		for x in range(gx - 1, gx + 2):
			gate.append(Vector3i(x, y, far - 4))
			cells[Vector3i(x, y, far - 4)] = TerrainGenerator.CARVED_STONE
	var shell := {}
	var halls: Dictionary = above.columns
	for cell: Vector3i in cells:
		if cells[cell] != TerrainGenerator.AIR and cells[cell] != BlockLibrary.RUG_RED and cells[cell] != TerrainGenerator.GLOWCAP:
			continue
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var n := cell + Vector3i(dx, dy, dz)
					if not cells.has(n) and not shell.has(n) and not (halls.get(Vector2i(n.x, n.z), {}) as Dictionary).has(n.y):
						shell[n] = floors.get(n, Ruins._aged(world_seed, TerrainGenerator.CITY_STONE, n.x, n.y, n.z))
	cells.merge(shell)
	var columns := {}
	for cell: Vector3i in cells:
		var col: Dictionary = columns.get_or_add(Vector2i(cell.x, cell.z), {})
		col[cell.y] = cells[cell]
	return {"id": _id(h.id), "heart": h.id, "columns": columns, "gate": gate,
		"middle": Vector3(m) + Vector3(0.5, 1.0, 0.5), "foot": Vector3(door + 0.5, down + 1, far - 5.5), "before": Vector3(gx + 0.5, up + 1, far - 1.5),
		"box": AABB(Vector3(m) + Vector3(-HALF, 1, -HALF), Vector3(HALF * 2 + 1, HIGH, HALF * 2 + 1)),
		"stair": AABB(Vector3(gx - 1, down + 1, far - 7), Vector3(DOWN + 6, DOWN + 3, 4))}
