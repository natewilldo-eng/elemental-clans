class_name Mazes
extends RefCounted
## S7-9 (terrain version 10): overgrown hedge mazes in the meadows and groves of the wider world. Pure functions of the seed.
##
## Some squares of Regions (QUARTER across) hold one, on fairly level ground away from the square's own place. Its hedges
## follow the ground. GRID by GRID cells of PITCH blocks are joined so that there is exactly one way between any two:
## whoever keeps a hand on the hedge gets to the round in the middle, and out again. There stands a chest.
##
## A maze: {id: "m<x>_<z>", center: Vector2i, corner: Vector2i (its north-west column), size, floor (the ground in the middle),
##   columns: Vector2i -> {y -> block, AIR where nothing may be}, gate: Vector3i (the air in the opening), chest: Vector3i,
##   markers, name_key, radius, built: true}.
##
## Version 10 only adds these to version 9, so an older world is given them, except where someone has built or dug: those
## mazes are in `closed`, saved with the world and told to guests.

const GRID := 11
const PITCH := 3
## Blocks across: a hedge round every cell.
const SIZE := GRID * PITCH + 1
## Cells across the round in the middle.
const ROOM := 3
## How often a square has one, where there is room.
const CHANCE := 0.4
## At least this far from the edges of its square, so that a column only needs to ask about its own.
const MARGIN := 34
const TRIES := 14
## The ground under it varies by no more than this, and the maze is this far from anything else (blocks).
const ROUGH := 6
const APART := 66.0
const HEDGE := 3
## Trees with their trunk in a maze are gone; their crowns reached this far.
const CROWN := 9

## Mazes that are not in this world: id -> true. Replaced as a whole, before the terrain is built.
static var closed: Dictionary = {}
static var _cache: Dictionary = {}  # Vector4i(version, seed, x, z) -> maze or {}
static var _mutex := Mutex.new()
## Not const: read on many threads (see Ruins.AROUND).
static var WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Sets which mazes are not there (ids from a save or the host: anything goes).
static func close(ids: Variant) -> void:
	var out := {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and (id as String).begins_with("m") and (id as String).length() <= 24 and out.size() < 4096:
				out[id] = true
	closed = out


## The maze in square `q` of Regions, or {}. (`closed` is not looked at.)
static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	if TerrainGenerator.version < 10:
		return {}
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _cache.get(key)
	_mutex.unlock()
	if known != null:
		return known
	# (Two threads may both work one out; they get the same answer.)
	var made := _find(world_seed, q)
	_mutex.lock()
	_cache[key] = made
	_mutex.unlock()
	return made


## The mazes this world has whose middle is within `reach` of `pos` (x, z).
static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	if TerrainGenerator.version < 10:
		return out
	var a := Regions.square_of(floori(pos.x - reach), floori(pos.y - reach))
	var b := Regions.square_of(floori(pos.x + reach), floori(pos.y + reach))
	for qz in range(a.y, b.y + 1):
		for qx in range(a.x, b.x + 1):
			var m := in_square(world_seed, Vector2i(qx, qz))
			if not m.is_empty() and not closed.has(m.id) and pos.distance_to(Vector2(m.center)) <= reach:
				out.append(m)
	return out


## The maze called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if not id.begins_with("m") or id.length() > 24 or closed.has(id):
		return {}
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var m := in_square(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return m if m.get("id", "") == id else {}


## True if column x, z is in a maze of this world.
static func occupied(world_seed: int, x: int, z: int) -> bool:
	var m := in_square(world_seed, Regions.square_of(x, z))
	return not m.is_empty() and not closed.has(m.id) and (m.columns as Dictionary).has(Vector2i(x, z))


## Puts the maze, if there is one, into `col`, what TerrainGenerator made of column x, z.
static func shape(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	var m := in_square(world_seed, Regions.square_of(x, z))
	if m.is_empty() or closed.has(m.id):
		return
	var ground := Rect2i(m.corner, Vector2i(SIZE, SIZE))
	if not ground.grow(CROWN).has_point(Vector2i(x, z)):
		return
	# No tree that grew where the hedges are now, nor its crown beside them.
	if col.has("trees"):
		col["trees"] = (col.trees as Array).filter(func(t: Dictionary) -> bool: return not _in_the_way(m, t))
	var tree: Dictionary = col.tree
	if not tree.is_empty() and _in_the_way(m, tree):
		col["tree"] = {}
	var part: Variant = (m.columns as Dictionary).get(Vector2i(x, z))
	if part == null:
		return
	var there: Dictionary = (col.get("ruin", {}) as Dictionary).duplicate()
	there.merge(part, true)
	col["ruin"] = there
	col["flower"] = false
	col["top"] = maxi(int(col.top), int(col.h) + HEDGE + 1)


## True if tree `t` stands where the hedges are, or (a young one) right before the way in.
static func _in_the_way(m: Dictionary, t: Dictionary) -> bool:
	var trunk := Vector2i(int(t.x), int(t.z))
	var gate: Vector3i = m.gate
	return Rect2i(m.corner, Vector2i(SIZE, SIZE)).has_point(trunk) or int(t.get("radius", 3)) <= 3 and Rect2i(gate.x - 3, gate.z, 8, 6).has_point(trunk)


## The mazes that one of the changed cells `edits` (Vector3i) lies in: someone has built or dug there.
static func closed_by(world_seed: int, edits: Array) -> Array[String]:
	var out: Array[String] = []
	for e: Vector3i in edits:
		var m := in_square(world_seed, Regions.square_of(e.x, e.z))
		if not m.is_empty() and not out.has(m.id) and Rect2i(m.corner, Vector2i(SIZE, SIZE)).grow(CROWN).has_point(Vector2i(e.x, e.z)):
			out.append(m.id)
	return out


## The chest and the notes of maze `m`, as a structure's placement.
static func things_of(m: Dictionary) -> StructurePlacer.Placement:
	var s := Structure.new()
	s.id = "maze"
	s.name_key = m.name_key
	s.embedded = true
	s.size = Vector3i.ONE
	for one: Dictionary in m.markers:
		s.markers.append(one)
	return StructurePlacer._placement("%s/maze" % m.id, s, Vector3i.ZERO)


# --- Making one -----------------------------------------------------------------------------------

static func _find(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x3a2e0f17
	if TerrainGenerator.roll(salt, q.x, q.y) >= CHANCE or maxi(absi(q.x), absi(q.y)) > 1000000:
		return {}
	var place := Regions.place_in(world_seed, q)
	var span := Regions.QUARTER - 2 * MARGIN
	for i in TRIES:
		var c := Vector2i(q.x * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 1), q.x, q.y) * span),
			q.y * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 2), q.y, q.x) * span))
		if Vector2(c).length() < Regions.HOME or not place.is_empty() and Vector2(c).distance_to(Vector2(place.center)) < APART:
			continue
		if _fits(world_seed, c):
			return _make(world_seed, q, c)
	return {}


## True if the ground round `c` is dry, fairly level, open country with nothing else on it.
static func _fits(world_seed: int, c: Vector2i) -> bool:
	if not TerrainGenerator.biome_at(world_seed, c.x, c.y) in ["meadow", "grove"] or not Ruins.hearts_near(world_seed, Vector2(c), 90.0).is_empty() \
			or not Grottoes.near(world_seed, Vector2(c), 60.0).is_empty() or not Coast.caves_near(world_seed, Vector2(c), 60.0).is_empty():
		return false
	if StonePlacer.may_be_in(world_seed, Rect2i(c - Vector2i(SIZE, SIZE) / 2, Vector2i(SIZE, SIZE)).grow(CROWN)):
		return false
	if not Regions._level(world_seed, c, SIZE / 2 + 1, ROUGH):
		return false
	var lo := 1 << 30
	var hi := -(1 << 30)
	for dz in range(-SIZE / 2 - 2, SIZE / 2 + 3, 3):
		for dx in range(-SIZE / 2 - 2, SIZE / 2 + 3, 3):
			var x := c.x + dx
			var z := c.y + dz
			var h := TerrainGenerator.height_at(world_seed, x, z)
			lo = mini(lo, h)
			hi = maxi(hi, h)
			if hi - lo > ROUGH or lo <= TerrainGenerator.SEA_LEVEL + 1 or Wilds.pond_near(world_seed, x, z, 3) \
					or not TerrainGenerator.biome_at(world_seed, x, z) in ["meadow", "grove"] or not PathPlanner.at(world_seed, x, z).is_empty() \
					or StructurePlacer.near(world_seed, x, z, 4) or not Glades.at(world_seed, x, z, 6.0).is_empty():
				return false
	return true


static func _make(world_seed: int, q: Vector2i, c: Vector2i) -> Dictionary:
	var salt := world_seed ^ (c.x * 6151 + c.y * 3079)
	var roll := func(a: int, b: int) -> float: return TerrainGenerator.roll(salt ^ 0x6d617a65, a, b)
	var corner := c - Vector2i(SIZE, SIZE) / 2
	var first := (GRID - ROOM) / 2
	var room := Rect2i(first, first, ROOM, ROOM)
	var entry := Vector2i(GRID / 2, GRID - 1)
	# One way between any two cells: a tree grown from the way in, round the room in the middle.
	var open := {}  # columns of the maze's own that are not hedge
	var dist := {entry: 0}
	var ways_out := {entry: 1}  # (the way in is one)
	var stack: Array[Vector2i] = [entry]
	var step := 0
	while not stack.is_empty():
		var at: Vector2i = stack.back()
		var ways: Array[Vector2i] = []
		for w in WAYS:
			var n := at + w
			if Rect2i(0, 0, GRID, GRID).has_point(n) and not room.has_point(n) and not dist.has(n):
				ways.append(n)
		if ways.is_empty():
			stack.pop_back()
			continue
		step += 1
		var next: Vector2i = ways[int(roll.call(step, 1) * ways.size())]
		dist[next] = int(dist[at]) + 1
		ways_out[at] = int(ways_out[at]) + 1
		ways_out[next] = 1
		_join(open, at, next)
		stack.append(next)
	# The room opens from the cell beside it that is furthest in.
	var door := Vector2i(-1, -1)
	var into := Vector2i.ZERO
	for cell: Vector2i in dist:
		for w in WAYS:
			if room.has_point(cell + w) and (door.x < 0 or int(dist[cell]) > int(dist[door])):
				door = cell
				into = w
	_join(open, door, door + into)
	ways_out[door] = int(ways_out[door]) + 1
	for z in range(first * PITCH + 1, (first + ROOM) * PITCH):
		for x in range(first * PITCH + 1, (first + ROOM) * PITCH):
			open[Vector2i(x, z)] = true
	for dx: int in [1, 2]:
		open[Vector2i(entry.x * PITCH + dx, SIZE - 1)] = true  # the way in, on the south side
	# The hedges, on the ground as it is.
	var columns := {}
	var floors := {}
	for z in SIZE:
		for x in SIZE:
			var v := corner + Vector2i(x, z)
			var h := TerrainGenerator.height_at(world_seed, v.x, v.y)
			floors[Vector2i(x, z)] = h
			var part := {}
			var tall := 0 if open.has(Vector2i(x, z)) else HEDGE + (1 if roll.call(x + 100, z) < 0.22 else 0)
			for up in range(1, HEDGE + 2):
				part[h + up] = TerrainGenerator.LEAVES if up <= tall else TerrainGenerator.AIR
			if tall == 0 and roll.call(x + 200, z) < 0.13:
				part[h + 1] = TerrainGenerator.TALL_GRASS
			columns[v] = part
	var put := func(x: int, z: int, up: int, block: int) -> void:
		columns[corner + Vector2i(x, z)][int(floors[Vector2i(x, z)]) + up] = block
	# Something small where a way ends: light, or berries for the walk back.
	for cell: Vector2i in dist:
		if ways_out[cell] == 1 and cell != entry:
			put.call(cell.x * PITCH + 1, cell.y * PITCH + 1, 1, TerrainGenerator.RIPE_BERRY_BUSH if roll.call(cell.x, cell.y + 300) < 0.35 else TerrainGenerator.GLOWCAP)
	# The round in the middle: a post of carved stone with a glowcap in each corner, flowers, and the chest.
	var a := first * PITCH + 2
	var b := (first + ROOM) * PITCH - 2
	for z in range(a - 1, b + 2):
		for x in range(a - 1, b + 2):
			put.call(x, z, 1, TerrainGenerator.FLOWER if roll.call(x, z + 400) < 0.3 else TerrainGenerator.AIR)
	for z: int in [a, b]:
		for x: int in [a, b]:
			put.call(x, z, 1, TerrainGenerator.CARVED_STONE)
			put.call(x, z, 2, TerrainGenerator.GLOWCAP)
	var mid := SIZE / 2
	var chest := Vector3i(corner.x + mid, int(floors[Vector2i(mid, mid)]) + 1, corner.y + mid)
	put.call(mid, mid, 1, TerrainGenerator.AIR)
	var note := Vector2i(mid - 1, mid + 1)
	put.call(note.x, note.y, 1, TerrainGenerator.AIR)
	var gate := Vector2i(entry.x * PITCH + 1, SIZE - 1)
	put.call(gate.x, gate.y, 1, TerrainGenerator.AIR)
	put.call(gate.x + 1, gate.y, 1, TerrainGenerator.AIR)
	var id := "m%d_%d" % [q.x, q.y]
	var at_of := func(v: Vector2i) -> Vector3i: return Vector3i(corner.x + v.x, int(floors[v]) + 1, corner.y + v.y)
	var markers: Array[Dictionary] = [
		{"type": "chest", "id": "chest", "pos": chest, "loot": {"skystone": 8, "elder_sapling": 2, "flowering_vines": 6, "sunrise_lantern": 1}},
		{"type": "note", "id": "gate", "pos": at_of.call(gate), "title": "note.maze.title", "text": "note.maze.gate"},
		{"type": "note", "id": "middle", "pos": at_of.call(note), "title": "note.maze.title", "text": "note.maze.middle"}]
	return {"id": id, "center": c, "corner": corner, "size": SIZE, "floor": int(floors[Vector2i(mid, mid)]), "columns": columns, "gate": at_of.call(gate),
		"chest": chest, "markers": markers, "name_key": "landmark.maze", "radius": SIZE * 0.5 + Landmarks.REACH, "built": true}


## Takes the hedge away between two cells side by side, and in both.
static func _join(open: Dictionary, a: Vector2i, b: Vector2i) -> void:
	for z in range(mini(a.y, b.y) * PITCH + 1, (maxi(a.y, b.y) + 1) * PITCH):
		for x in range(mini(a.x, b.x) * PITCH + 1, (maxi(a.x, b.x) + 1) * PITCH):
			open[Vector2i(x, z)] = true
