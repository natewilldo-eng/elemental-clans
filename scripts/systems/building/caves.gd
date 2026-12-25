class_name Caves
extends RefCounted
## S8-2 (terrain version 11): natural caves in the meadows, groves and mountains of the wider world. Pure functions of the seed.
##
## Some squares of Regions hold one. A mouth in a hump of rock leads down a winding passage to a first chamber, on to a great
## hall with a pool and glow-worms, and from there two ways: to a pocket with skystone in its walls, and to the innermost
## chamber with a chest. Everything but the way in lies COVER blocks or more under the ground, clear of water.
##
## A cave: {id: "c<x>_<z>", center: Vector2i (of its great hall), mouth: Vector3i (the air to walk in at), columns: Vector2i -> {y -> block,
##   AIR where it is hollow}, surface: columns changed at or above the ground (-> true), rim: Rect2i (round those), rect: Rect2i (round all),
##   hall: {at: Vector3 (its middle, on the floor), radius, height}, open: Array[Vector3i] (cells to stand in, in the chambers), markers,
##   chest, name_key, radius, below, built: true}.
##
## Version 11 only adds these to version 10, so an older world is given them, except where someone has built or dug: those caves
## are in `closed`, saved with the world and told to guests.

const CHANCE := 0.75
const TRIES := 14
## Ways into the hill that are tried from one mouth, each deeper than the last.
const WAYS := 4
## A mouth keeps this far from the edges of its square; all of the cave stays inside, so a column only asks about its own.
const MARGIN := 40
const EDGE := 3
## Rock between a cave and the ground over it.
const COVER := 4
const LOWEST := 3
## Trees with their trunk by the mouth are gone; their crowns reached this far.
const CROWN := 9
## How long the way in may lie open to the sky.
const RAMP := 17.0

## Caves that are not in this world: id -> true. Replaced as a whole, before the terrain is built.
static var closed: Dictionary = {}
static var _cache: Dictionary = {}  # Vector4i(version, seed, x, z) -> cave or {}
static var _mutex := Mutex.new()
static var _making := Mutex.new()
## Not const: read on many threads (see Ruins.AROUND).
static var SIDES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]


## Sets which caves are not there (ids from a save or the host: anything goes).
static func close(ids: Variant) -> void:
	var out := {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and (id as String).begins_with("c") and (id as String).length() <= 24 and out.size() < 4096:
				out[id] = true
	closed = out


## The cave in square `q` of Regions, or {}. (`closed` is not looked at.)
static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	if TerrainGenerator.version < 11:
		return {}
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _cache.get(key)
	_mutex.unlock()
	if known != null:
		return known
	_making.lock()  # (one thread works it out; the others wait for it instead of doing the same)
	_mutex.lock()
	known = _cache.get(key)
	_mutex.unlock()
	if known == null:
		known = _find(world_seed, q)
		_mutex.lock()
		_cache[key] = known
		_mutex.unlock()
	_making.unlock()
	return known


static func _here(world_seed: int, x: int, z: int) -> Dictionary:
	var c := in_square(world_seed, Regions.square_of(x, z))
	return {} if c.is_empty() or closed.has(c.id) else c


## The caves this world has whose great hall or mouth is within `reach` of `pos` (x, z).
static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	if TerrainGenerator.version < 11:
		return out
	var a := Regions.square_of(floori(pos.x - reach), floori(pos.y - reach))
	var b := Regions.square_of(floori(pos.x + reach), floori(pos.y + reach))
	for qz in range(a.y, b.y + 1):
		for qx in range(a.x, b.x + 1):
			var c := in_square(world_seed, Vector2i(qx, qz))
			if not c.is_empty() and not closed.has(c.id) \
					and minf(pos.distance_to(Vector2(c.center)), pos.distance_to(Vector2(c.mouth.x, c.mouth.z))) <= reach:
				out.append(c)
	return out


## The cave called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if not id.begins_with("c") or id.length() > 24 or closed.has(id):
		return {}
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var c := in_square(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return c if c.get("id", "") == id else {}


## The cave that `pos` is deep inside of (where no daylight comes), or {}.
static func at(world_seed: int, pos: Vector3) -> Dictionary:
	if TerrainGenerator.version < 11:
		return {}
	var c := _here(world_seed, floori(pos.x), floori(pos.z))
	if c.is_empty() or pos.y >= float(c.below) or not (c.columns as Dictionary).has(Vector2i(floori(pos.x), floori(pos.z))):
		return {}
	return c


## True if column x, z is where a cave comes to the surface: nothing else has room there.
static func occupied(world_seed: int, x: int, z: int) -> bool:
	return (_here(world_seed, x, z).get("surface", {}) as Dictionary).has(Vector2i(x, z))


## Puts the cave, if there is one, into `col`, what TerrainGenerator made of column x, z.
static func shape(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	var c := _here(world_seed, x, z)
	if c.is_empty():
		return
	var v := Vector2i(x, z)
	if (c.rim as Rect2i).grow(CROWN).has_point(v):
		if col.has("trees"):
			col["trees"] = (col.trees as Array).filter(func(t: Dictionary) -> bool: return not _in_the_way(c, t))
		if not (col.tree as Dictionary).is_empty() and _in_the_way(c, col.tree):
			col["tree"] = {}
	var part: Variant = (c.columns as Dictionary).get(v)
	if part == null:
		return
	var there: Dictionary = (col.get("ruin", {}) as Dictionary).duplicate()
	there.merge(part, true)
	col["ruin"] = there
	col["deep"] = true
	if (c.surface as Dictionary).has(v):
		col["flower"] = false
		col["top"] = maxi(int(col.top), int((part as Dictionary).keys().max()))


static func _in_the_way(c: Dictionary, t: Dictionary) -> bool:
	return (c.rim as Rect2i).grow(1).has_point(Vector2i(int(t.x), int(t.z)))


## The caves that one of the changed cells `edits` (Vector3i) lies in, over or beside: someone has built or dug there.
static func closed_by(world_seed: int, edits: Array) -> Array[String]:
	var out: Array[String] = []
	var columns := {}
	for e: Vector3i in edits:
		columns[Vector2i(e.x, e.z)] = true
	for v: Vector2i in columns:
		var c := in_square(world_seed, Regions.square_of(v.x, v.y))
		if c.is_empty() or out.has(c.id):
			continue
		if (c.rim as Rect2i).grow(CROWN).has_point(v) or (c.columns as Dictionary).has(v):
			out.append(c.id)
	return out


## The chest and the notes of cave `c`, as a structure's placement.
static func things_of(c: Dictionary) -> StructurePlacer.Placement:
	var s := Structure.new()
	s.id = "cave"
	s.name_key = c.name_key
	s.embedded = true
	s.size = Vector3i.ONE
	for one: Dictionary in c.markers:
		s.markers.append(one)
	return StructurePlacer._placement("%s/cave" % c.id, s, Vector3i.ZERO)


# --- Making one -----------------------------------------------------------------------------------

static func _find(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x0ca7e5
	if TerrainGenerator.roll(salt, q.x, q.y) >= CHANCE or maxi(absi(q.x), absi(q.y)) > 1000000:
		return {}
	var place := Regions.place_in(world_seed, q)
	var maze := Mazes.in_square(world_seed, q)
	var span := Regions.QUARTER - 2 * MARGIN
	for i in TRIES:
		var m := Vector2i(q.x * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 1), q.x, q.y) * span),
			q.y * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 2), q.y, q.x) * span))
		if Vector2(m).length() < Regions.HOME or not place.is_empty() and Vector2(m).distance_to(Vector2(place.center)) < 60.0 \
				or not maze.is_empty() and Vector2(m).distance_to(Vector2(maze.center)) < 40.0 or not _mouth_fits(world_seed, m):
			continue
		for k in WAYS:
			var made := _make(world_seed, q, m, k)
			if not made.is_empty():
				return made
	return {}


## True if the ground round `m` is dry, open country with nothing else on it.
static func _mouth_fits(world_seed: int, m: Vector2i) -> bool:
	if not TerrainGenerator.biome_at(world_seed, m.x, m.y) in ["meadow", "grove", "highlands"] or not Ruins.hearts_near(world_seed, Vector2(m), 100.0).is_empty() \
			or not Grottoes.near(world_seed, Vector2(m), 100.0).is_empty() or not Coast.caves_near(world_seed, Vector2(m), 100.0).is_empty() \
			or StonePlacer.may_be_in(world_seed, Rect2i(m - Vector2i(20, 20), Vector2i(41, 41))):
		return false
	var h := TerrainGenerator.height_at(world_seed, m.x, m.y)
	for dz: int in [-12, -6, 0, 6, 12]:
		for dx: int in [-12, -6, 0, 6, 12]:
			var x := m.x + dx
			var z := m.y + dz
			var here := TerrainGenerator.height_at(world_seed, x, z)
			if here <= TerrainGenerator.SEA_LEVEL + 1 or maxi(absi(dx), absi(dz)) <= 6 and absi(here - h) > 10 or Wilds.pond_near(world_seed, x, z, 4) \
					or not PathPlanner.at(world_seed, x, z).is_empty() or StructurePlacer.near(world_seed, x, z, 5) \
					or not Glades.at(world_seed, x, z, 6.0).is_empty() or not TerrainGenerator.falls_water(world_seed, x, z).is_empty():
				return false
	return true


## The cave whose mouth is at `m`, going in its `nth` way, or {} if the land there would not hold it.
static func _make(world_seed: int, q: Vector2i, m: Vector2i, nth: int) -> Dictionary:
	var salt := world_seed ^ (m.x * 6151 + m.y * 3079) ^ 0xca7e
	var roll := func(a: int, b: int) -> float: return TerrainGenerator.roll(salt, a, b)
	var ground := TerrainGenerator.height_at(world_seed, m.x, m.y)
	# In under the land where it rises most.
	var way := 0.0
	var best := -1000.0
	for i in 12:
		var a := TAU * i / 12.0
		var rise := roll.call(i, 1) as float
		for far: float in [10.0, 24.0, 45.0]:
			var p := Vector2(m) + Vector2.from_angle(a) * far
			rise += clampf(TerrainGenerator.height_at(world_seed, roundi(p.x), roundi(p.y)) - ground, -12.0, 12.0) * (1.6 if far < 20.0 else 1.0)
		if rise > best:
			best = rise
			way = a
	way += [0.0, 0.7, -0.7, 1.4][nth]
	var front := Vector2(m) - Vector2.from_angle(way) * 4.0
	var step := TerrainGenerator.height_at(world_seed, roundi(front.x), roundi(front.y)) - ground
	if step > 1 or step < -4:
		return {}  # (nobody could walk in)
	var deep := 14 + nth + int(roll.call(1, 2) * 4.0)
	var bed := ground - deep  # of the first chamber
	if bed < LOWEST + 4:
		return {}
	# The line through the middle of it all: [place, floor, radius, height].
	var beads: Array = []
	var pen := {"at": Vector2(m) + Vector2(0.5, 0.5) - Vector2.from_angle(way) * 2.0, "a": way, "n": 0}
	var walk := func(length: float, from: float, to: float, radius: float, height: float, bend: float) -> void:
		var steps := ceili(length * 2.0)
		var turn := (roll.call(int(pen.n), 7) as float - 0.5) * bend
		for i in steps:
			var t := float(i) / steps
			pen.at += Vector2.from_angle(pen.a) * 0.5
			pen.a += turn / steps + sin(t * TAU + float(pen.n)) * 0.012 * minf(bend, 1.0)
			pen.n = int(pen.n) + 1
			beads.append([pen.at, roundi(lerpf(from, to, t)), radius + 0.35 * sin(float(pen.n) * 0.31), height])
	walk.call(5.0, ground, ground, 2.4, 4.6, 0.0)
	walk.call(deep * 2.0, ground, bed, 2.2, 4.4, 0.9)
	var rooms: Array = []
	var room := func(radius: float, height: float) -> void:
		var middle: Vector2 = pen.at + Vector2.from_angle(pen.a) * (radius - 1.0)
		var y: int = beads.back()[1]
		beads.append([middle, y, radius, height])
		rooms.append({"at": middle, "y": y, "radius": radius, "height": height, "a": pen.a})
		pen.at = middle
	room.call(5.5 + roll.call(2, 2), 5.5)
	pen.a += 0.5 - roll.call(3, 2)
	var low := bed - int(roll.call(4, 2) * 4.0)
	walk.call(17.0 + roll.call(5, 2) * 6.0, bed, low, 2.1, 3.8, 1.4)
	room.call(9.0 + roll.call(6, 2) * 1.5, 8.5)
	var hall: Dictionary = rooms[1]
	var onward: float = pen.a
	var side := 1.0 if roll.call(7, 2) < 0.5 else -1.0
	pen.a = onward + side * 0.75
	walk.call(19.0 + roll.call(8, 2) * 5.0, low, low + 2, 1.9, 3.4, 0.5)
	room.call(4.6, 4.8)
	pen.at = hall.at
	pen.a = onward - side * 0.95
	walk.call(16.0 + roll.call(9, 2) * 4.0, low, low - 1, 1.8, 3.2, 0.5)
	room.call(3.4, 4.0)
	# Is there rock enough all the way?
	var square := Rect2i(q * Regions.QUARTER, Vector2i(Regions.QUARTER, Regions.QUARTER)).grow(-EDGE)
	for i in beads.size():
		var b: Array = beads[i]
		var p := Vector2i((b[0] as Vector2).floor())
		if not square.has_point(p) or b[1] < LOWEST:
			return {}
		if Vector2(p).distance_to(Vector2(m)) > RAMP and i % 6 == 0 and TerrainGenerator.height_at(world_seed, p.x, p.y) < b[1] + ceili(b[3]) + COVER:
			return {}
	# Hollow it out.
	var cells := {}
	for b: Array in beads:
		var c: Vector2 = b[0]
		var r: float = b[2]
		var reach := r * 1.2 + 1.0
		for z in range(floori(c.y - reach), ceili(c.y + reach) + 1):
			for x in range(floori(c.x - reach), ceili(c.x + reach) + 1):
				var off := Vector2(x + 0.5, z + 0.5) - c
				var edge := r * (1.0 + 0.13 * sin(off.angle() * 3.0 + c.x * 0.2) + 0.06 * sin(off.angle() * 7.0 + c.y * 0.3)) if r > 3.0 else r
				var d := off.length()
				if d > edge:
					continue
				var up := maxi(2, roundi(float(b[3]) * sqrt(maxf(0.0, 1.0 - pow(d / (edge + 0.7), 2.0)))))
				var lip := 1 if r > 3.0 and d > edge - 1.3 and up > 3 else 0  # (the floor rises to the wall)
				for y in range(b[1] + 1 + lip, b[1] + up + 1):
					cells[Vector3i(x, y, z)] = TerrainGenerator.AIR
	# The middle of the way stays clear, whatever stands or lies about.
	var clear := {}
	for b: Array in beads:
		var c := Vector2i((b[0] as Vector2).floor())
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				clear[c + Vector2i(dx, dz)] = true
	# The pool in the great hall, to one side.
	var pool: Vector2 = hall.at + Vector2.from_angle(float(hall.a) + side * 1.9) * (float(hall.radius) * 0.52)
	var level: int = hall.y
	for z in range(floori(pool.y) - 5, floori(pool.y) + 6):
		for x in range(floori(pool.x) - 5, floori(pool.x) + 6):
			var d := Vector2(x + 0.5, z + 0.5).distance_to(pool)
			if d < float(hall.radius) * 0.42 and not clear.has(Vector2i(x, z)) and cells.has(Vector3i(x, level + 1, z)):
				cells[Vector3i(x, level, z)] = TerrainGenerator.WATER
				if d < float(hall.radius) * 0.28:
					cells[Vector3i(x, level - 1, z)] = TerrainGenerator.WATER
	# Stone that has dripped down and grown up, and glowcaps.
	var open: Array[Vector3i] = []
	for i in rooms.size():
		var one: Dictionary = rooms[i]
		var reach := ceili(float(one.radius) * 1.2)
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var v := Vector2i((one.at as Vector2).floor()) + Vector2i(dx, dz)
				var foot := Vector3i(v.x, int(one.y) + 1, v.y)
				if cells.get(foot) != TerrainGenerator.AIR or cells.get(foot + Vector3i.DOWN) == TerrainGenerator.WATER:
					continue
				if clear.has(v):
					open.append(foot)
					continue
				var top := foot.y
				while cells.get(Vector3i(v.x, top + 1, v.y)) == TerrainGenerator.AIR:
					top += 1
				var luck: float = roll.call(v.x, v.y + 9000)
				var tall := top - foot.y + 1
				if luck < 0.09 and tall >= 4:
					for k in 1 + int(luck * 700.0) % 2:
						cells[Vector3i(v.x, foot.y + k, v.y)] = TerrainGenerator.STONE
					for k in 1 + int(luck * 1300.0) % 3:
						cells[Vector3i(v.x, top - k, v.y)] = TerrainGenerator.STONE
				elif luck < 0.1 and tall >= 3 and i == 1:
					for y in range(foot.y, top + 1):
						cells[Vector3i(v.x, y, v.y)] = TerrainGenerator.STONE  # (they have met)
				elif luck < 0.15:
					cells[foot] = TerrainGenerator.GLOWCAP
				else:
					open.append(foot)
	for i in range(30, beads.size(), 9):  # a light now and then along the way
		var b: Array = beads[i]
		if b[2] > 3.0:
			continue
		var off := Vector2.from_angle(roll.call(i, 11) * TAU) * (float(b[2]) - 0.4)
		var foot := Vector3i(floori(b[0].x + off.x), int(b[1]) + 1, floori(b[0].y + off.y))
		if cells.get(foot) == TerrainGenerator.AIR and not cells.has(foot + Vector3i.DOWN) and not clear.has(Vector2i(foot.x, foot.z)):
			cells[foot] = TerrainGenerator.GLOWCAP
	# The hump of rock over the way in.
	var ahead := Vector2.from_angle(way)
	var hump := {}
	for dz in range(-15, 16):
		for dx in range(-15, 16):
			var v := m + Vector2i(dx, dz)
			var u := Vector2(dx, dz).dot(ahead)
			var w := Vector2(dx, dz).dot(ahead.orthogonal())
			var dome := 1.0 - pow((u - 7.0) / 7.5, 2.0) - pow(w / 5.6, 2.0)
			if dome <= 0.0:
				continue
			var high := ground + roundi(6.6 * sqrt(dome) + roll.call(v.x, v.y + 400) * 0.8)
			var h := TerrainGenerator.height_at(world_seed, v.x, v.y)
			for y in range(h, high + 1):
				var cell := Vector3i(v.x, y, v.y)
				if not cells.has(cell):
					hump[cell] = TerrainGenerator.MOSS if y == high and roll.call(v.x + 77, v.y) < 0.45 else TerrainGenerator.STONE
	# Walls of stone in layers, with skystone here and there, most of it round the pocket.
	var pocket: Dictionary = rooms[3]
	var walls := {}
	for cell: Vector3i in cells:
		if cells[cell] != TerrainGenerator.AIR and cells[cell] != TerrainGenerator.WATER:
			continue
		for s in SIDES:
			var n := cell + s
			if cells.has(n) or hump.has(n) or walls.has(n) or cells[cell] == TerrainGenerator.WATER and s.y > 0:
				continue
			var r := TerrainGenerator.roll(salt ^ (n.y * 977), n.x, n.z)
			var rich := 0.13 if Vector2(n.x, n.z).distance_to(pocket.at) < float(pocket.radius) + 2.5 else 0.006
			walls[n] = TerrainGenerator.SAND if cells[cell] == TerrainGenerator.WATER and s.y < 0 else TerrainGenerator.SKYSTONE if r < rich \
				else TerrainGenerator.ROAD if posmod(n.y + int(3.0 * sin((n.x + n.z) * 0.12)), 6) == 0 else TerrainGenerator.STONE
	# Under the open sky the ground stays as it is, but for what was hollowed out.
	var heights := {}
	for cell: Vector3i in walls:
		var v := Vector2i(cell.x, cell.z)
		if not heights.has(v):
			heights[v] = TerrainGenerator.height_at(world_seed, v.x, v.y)
		if cell.y < int(heights[v]):
			cells[cell] = walls[cell]
	cells.merge(hump)
	# It holds, and one can walk to the end of it.
	var columns := {}
	var surface := {}
	var rect := Rect2i(m, Vector2i.ONE)
	var rim := Rect2i(m, Vector2i.ONE)
	for cell: Vector3i in cells:
		var v := Vector2i(cell.x, cell.z)
		if not columns.has(v):
			columns[v] = {}
			rect = rect.expand(v).expand(v + Vector2i.ONE)
			if not heights.has(v):
				heights[v] = TerrainGenerator.height_at(world_seed, v.x, v.y)
		columns[v][cell.y] = cells[cell]
		if cell.y >= int(heights[v]):
			surface[v] = true
			rim = rim.expand(v).expand(v + Vector2i.ONE)
	for v: Vector2i in columns:
		var highest := -1000
		for y: int in columns[v]:
			if columns[v][y] == TerrainGenerator.AIR:
				highest = maxi(highest, y)
		if Vector2(v).distance_to(Vector2(m)) > RAMP + 4.0 and highest + COVER > int(heights[v]) or not square.has_point(v) or TerrainGenerator.has_water(world_seed, v.x, v.y) \
				or not TerrainGenerator.falls_water(world_seed, v.x, v.y).is_empty() or not Wilds.pond_at(world_seed, v.x, v.y).is_empty():
			return {}
	var last: Dictionary = rooms[2]
	var stand := func(at: Vector2, y: int) -> Vector3i: return Vector3i(floori(at.x), y + 1, floori(at.y))
	var mouth := Vector3i(m.x, ground + 1, m.y)
	var chest: Vector3i = stand.call(last.at + Vector2.from_angle(last.a) * 2.0, last.y)
	var first: Dictionary = rooms[0]
	var note: Vector3i = stand.call(first.at + Vector2.from_angle(float(first.a) + 1.6) * 2.4, first.y)
	var words: Vector3i = stand.call(last.at + Vector2.from_angle(float(last.a) + 1.6) * 2.0, last.y)
	for at: Vector3i in [chest, note, words]:
		cells[at] = TerrainGenerator.AIR
		columns[Vector2i(at.x, at.z)][at.y] = TerrainGenerator.AIR
		open.erase(at)
	var reached := _walk(cells, mouth)
	for at: Vector3i in [chest, note, words, stand.call(pocket.at, pocket.y), stand.call(hall.at, hall.y)]:
		if not reached.has(at):
			return {}
	var markers: Array[Dictionary] = [
		{"type": "chest", "id": "chest", "pos": chest, "loot": {"skystone": 8, "glowcap": 8, "sunrise_lantern": 1, "carved_stone": 8}},
		{"type": "note", "id": "first", "pos": note, "title": "note.cave.title", "text": "note.cave.first"},
		{"type": "note", "id": "last", "pos": words, "title": "note.cave.title", "text": "note.cave.last"}]
	markers.append_array(_dawn(world_seed, cells, reached, [hall, pocket], [chest, note, words]))
	return {"id": "c%d_%d" % [q.x, q.y], "center": Vector2i((hall.at as Vector2).floor()), "mouth": mouth, "way": way, "columns": columns, "surface": surface,
		"rim": rim, "rect": rect, "hall": {"at": Vector3(hall.at.x, level + 1, hall.at.y), "radius": hall.radius, "height": hall.height}, "open": open.filter(func(c: Vector3i) -> bool: return reached.has(c)),
		"markers": markers, "chest": chest, "name_key": "landmark.cave", "radius": 14.0, "below": float(ground - 6), "built": true}


## S8-10: what only the Dawn Lens shows: words on a wall of the great hall, and what they tell of, a chest in the glittering
## pocket. They change nothing about the rock. [] where there is no fitting wall.
static func _dawn(world_seed: int, cells: Dictionary, reached: Dictionary, places: Array, taken: Array) -> Array[Dictionary]:
	var at: Array[Vector3i] = []
	var wall := Vector3i.ZERO
	for i in places.size():
		var fit: Array = []
		for c: Vector3i in reached:
			if cells.get(c) != TerrainGenerator.AIR or taken.has(c) or Vector2(c.x + 0.5, c.z + 0.5).distance_to(places[i].at) > float(places[i].radius) + 1.0:
				continue
			if c.y != int(places[i].y) + 1:
				continue
			for side: Vector3i in SIDES:
				if _is_rock(cells, c + side) and _is_rock(cells, c + side + Vector3i.UP) and _is_rock(cells, c + Vector3i.DOWN):
					fit.append([c, side])
					break
		if fit.is_empty():
			return []
		fit.sort()
		var one: Array = fit[posmod(hash([world_seed, floori(places[i].at.x), floori(places[i].at.y), i]), fit.size())]
		at.append(one[0])
		if i == 0:
			wall = one[1]
	var words := posmod(hash([world_seed, at[0]]), 3)
	return [{"type": "inscription", "id": "dawn_words", "pos": at[0], "wall": [wall.x, wall.y, wall.z], "title": "inscription.dawn.title", "text": "inscription.dawn.cave%d" % words, "hidden": true},
		{"type": "chest", "id": "dawn", "pos": at[1], "hidden": true, "loot": {"skystone": 4, "glowcap": 4, "lantern": 2}}]


## True if nothing was hollowed out of the hill at `c`, and nothing grows there.
static func _is_rock(cells: Dictionary, c: Vector3i) -> bool:
	return not int(cells.get(c, TerrainGenerator.STONE)) in [TerrainGenerator.AIR, TerrainGenerator.GLOWCAP, TerrainGenerator.WATER]


## Where one can walk from `from` through the hollow of `cells`, up and down one step: cell -> true.
static func _walk(cells: Dictionary, from: Vector3i) -> Dictionary:
	var open := func(c: Vector3i) -> bool: return cells.get(c, -1) in [TerrainGenerator.AIR, TerrainGenerator.GLOWCAP]
	var seen := {from: true}
	var todo: Array[Vector3i] = [from]
	while not todo.is_empty():
		var c: Vector3i = todo.pop_back()
		for i in 4:
			for up: int in [0, 1, -1]:
				var n := c + SIDES[i] + Vector3i(0, up, 0)
				if not seen.has(n) and open.call(n) and open.call(n + Vector3i.UP) and not open.call(n + Vector3i.DOWN) and cells.get(n + Vector3i.DOWN, -1) != TerrainGenerator.WATER \
						and (up != 1 or open.call(c + Vector3i(0, 2, 0))) and (up != -1 or open.call(n + Vector3i(0, 2, 0))):
					seen[n] = true
					todo.append(n)
	return seen
