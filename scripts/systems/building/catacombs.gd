class_name Catacombs
extends RefCounted
## S5-36 (terrain version 9): the halls under Ruinwood's old cities. Pure functions of the seed.
##
## A stairwell in the city square (Ruins' heart) leads down to a maze of small rooms and passages: GRID.x by
## GRID.y squares of PITCH blocks, joined by the seed. Old lamp stands wait for a light (StructureSync "lamp"
## markers); when all burn, the sealed chest in the furthest room opens. One more room is walled up at the edge of
## the halls: only messages that the Dawn Lens shows tell where.
##
## A plan: {id: "u<i>_<j>" (its city heart is "h<i>_<j>"), heart, center: Vector2i, level (of the square), floor (y of the
##   floor blocks), columns: Vector2i -> {y -> block, AIR carved out}, open: Array[Vector3i] (floor cells to
##   stand in), markers, box: AABB, name_key, radius, below, built: true}.
##
## They only ever add to version 8: a world made then can be given them (closed_by), except under a square where
## someone has built or dug. Those hearts are in `closed`, saved with the world and told to guests.

const PITCH := 8
const GRID := Vector2i(5, 5)
const STAIR_FROM := 9  # the first step: this far south of the square's middle
const LEAST_DEPTH := 11
const MOST_DEPTH := 18
## Rock between the halls' ceiling and the lowest ground over them.
const COVER := 4
const ROOM_HEIGHT := 4
const HALL_HEIGHT := 3
const LAMPS := 5
## Gloomwisps keep this far from a lamp that burns.
const LAMP_CLEAR := 12.0
## How far from its heart's middle a plan's blocks may lie.
const REACH := 56.0
## A lesser heart nearer than this to another has no halls of its own.
const GAP := 90.0

## Hearts without halls in this world: id -> true. Replaced as a whole, before the terrain is built.
static var closed: Dictionary = {}
static var _plans: Dictionary = {}  # Vector4i(version, seed, x, z) -> plan or {}
static var _mutex := Mutex.new()
static var _making := Mutex.new()
static var _asked: Dictionary = {}  # the plans being worked out in the background -> their task's id (main thread only)
## Not const: read on many threads (see Ruins.AROUND).
static var WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Sets which hearts have no halls (ids from a save or the host: anything goes).
static func close(ids: Variant) -> void:
	var out := {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and (id as String).begins_with("h") and (id as String).length() <= 24 and out.size() < 4096:
				out[id] = true
	closed = out


## The blocks the halls put in column x, z: {y -> block}, or {}. (Not a copy: do not change it.)
static func column(world_seed: int, x: int, z: int) -> Dictionary:
	if TerrainGenerator.version < 9:
		return {}
	for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(x, z), REACH):
		var d := Vector2i(x, z) - (h.center as Vector2i)
		if absi(d.x) > PITCH * 3 + 4 or d.y > STAIR_FROM + 1:
			continue
		if closed.has(h.id):
			continue
		var part: Variant = (plan(world_seed, h).get("columns", {}) as Dictionary).get(Vector2i(x, z))
		if part != null:
			return part
	return {}


## The halls under heart `h`, or {} where there is no room for them. (`closed` is not looked at.)
static func plan(world_seed: int, h: Dictionary) -> Dictionary:
	var c: Vector2i = h.center
	var key := Vector4i(TerrainGenerator.version, world_seed, c.x, c.y)
	_mutex.lock()
	var known: Variant = _plans.get(key)
	_mutex.unlock()
	if known != null:
		return known
	_making.lock()  # (one thread works it out; the others wait for it instead of doing the same)
	_mutex.lock()
	known = _plans.get(key)
	_mutex.unlock()
	if known == null:
		known = _make(world_seed, h)
		_mutex.lock()
		_plans[key] = known
		_mutex.unlock()
	_making.unlock()
	return known


## The halls (that this world has) whose heart is within `reach` of `pos` (x, z). With `wait` false, those not
## worked out yet are left out and worked out in the background: ask again a little later (the main thread, on the
## way to a new city, would stand still for them).
static func near(world_seed: int, pos: Vector2, reach: float, wait: bool = true) -> Array:
	var out: Array = []
	if TerrainGenerator.version >= 9:
		for h: Dictionary in Ruins.hearts_near(world_seed, pos, reach):
			if not closed.has(h.id):
				if not wait and not _is_known(world_seed, h):
					continue
				var p := plan(world_seed, h)
				if not p.is_empty():
					out.append(p)
	return out


static func _is_known(world_seed: int, h: Dictionary) -> bool:
	var key := Vector4i(TerrainGenerator.version, world_seed, h.center.x, h.center.y)
	_mutex.lock()
	var known := _plans.has(key)
	_mutex.unlock()
	if known and _asked.has(key):
		WorkerThreadPool.wait_for_task_completion(_asked[key])  # (done: this lets go of it)
		_asked.erase(key)
	elif not known and not _asked.has(key):
		_asked[key] = WorkerThreadPool.add_task(plan.bind(world_seed, h), false, "catacombs")
	return known


## Waits for what is being worked out in the background. Must be called before the game closes (FarPlaces does).
static func finish_tasks() -> void:
	for key: Vector4i in _asked:
		WorkerThreadPool.wait_for_task_completion(_asked[key])
	_asked.clear()


## The halls called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if TerrainGenerator.version < 9 or not id.begins_with("u"):
		return {}
	var h := Ruins.heart_by_id(world_seed, "h" + id.substr(1))
	return {} if h.is_empty() or closed.has(h.id) else plan(world_seed, h)


## The halls `pos` is down in, or {}.
static func at(world_seed: int, pos: Vector3) -> Dictionary:
	if TerrainGenerator.version < 9 or pos.y > 60.0:
		return {}
	for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(pos.x, pos.z), REACH):
		if closed.has(h.id) or pos.y > Ruins.heart_level(world_seed, h):  # (up on the land: nothing to work out)
			continue
		var p := plan(world_seed, h)
		if not p.is_empty() and pos.y < p.below and (p.box as AABB).has_point(pos):
			return p
	return {}


## The hearts whose halls would meet one of the changed cells `edits` (Array or keys of Vector3i): where someone
## has built or dug, or stands to lose what is in the stairwell's way.
static func closed_by(world_seed: int, edits: Array) -> Array[String]:
	var out: Array[String] = []
	for e: Vector3i in edits:
		for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(e.x, e.z), REACH):
			if out.has(h.id):
				continue
			var p := plan(world_seed, h)
			if p.is_empty():
				continue
			var d := Vector2i(e.x, e.z) - (h.center as Vector2i)
			var on_stairs := absi(d.x) <= 2 and d.y >= STAIR_FROM - 4 and d.y <= STAIR_FROM + 1 and e.y >= int(p.level) - 1 and e.y <= int(p.level) + 5
			if on_stairs or ((p.columns as Dictionary).get(Vector2i(e.x, e.z), {}) as Dictionary).has(e.y):
				out.append(h.id)
	return out


## True if something standing at `pos` with `room` blocks round it would be in the way of a stairwell's opening.
static func on_stairs(world_seed: int, pos: Vector3, room: float) -> bool:
	for p: Dictionary in near(world_seed, Vector2(pos.x, pos.z), 24.0 + room):
		var h := Ruins.heart_by_id(world_seed, p.heart).center as Vector2i
		var opening := Rect2(h.x - 1, h.y + STAIR_FROM - 4, 3, 6).grow(room)
		if opening.has_point(Vector2(pos.x, pos.z)) and absf(pos.y - float(p.level)) < 6.0:
			return true
	return false


## The things in the halls of plan `p` (chests, carvings, lamps), as a structure's placement.
static func things_of(p: Dictionary) -> StructurePlacer.Placement:
	var s := Structure.new()
	s.id = "catacomb"
	s.name_key = p.name_key
	s.embedded = true
	s.size = Vector3i.ONE
	for m: Dictionary in p.markers:
		s.markers.append(m)
	return StructurePlacer._placement("%s/catacomb" % p.heart, s, Vector3i.ZERO)


# --- Making a plan --------------------------------------------------------------------------------

static func _make(world_seed: int, h: Dictionary) -> Dictionary:
	var c: Vector2i = h.center
	for o: Dictionary in Ruins.hearts_near(world_seed, Vector2(c), GAP):
		var oc: Vector2i = o.center
		if oc != c and (oc.x < c.x or (oc.x == c.x and oc.y < c.y)):
			return {}
	var level := Ruins.heart_level(world_seed, h)
	var lowest := level
	for dz in range(-60, 13, 4):
		for dx in range(-28, 29, 4):
			lowest = mini(lowest, TerrainGenerator.height_at(world_seed, c.x + dx, c.y + dz))
	var floor_y := mini(level - LEAST_DEPTH, lowest - COVER - ROOM_HEIGHT - 1)
	for corner: Vector2i in [Vector2i(-24, -56), Vector2i(24, -56), Vector2i(-24, 8), Vector2i(24, 8)]:
		if TerrainGenerator.out_to_sea(world_seed, c.x + corner.x, c.y + corner.y) > -45.0:
			floor_y = mini(floor_y, TerrainGenerator.SEA_LEVEL - 12)  # (under the sea caves)
	var depth := level - floor_y
	if depth > MOST_DEPTH:
		return {}
	var salt := world_seed ^ (c.x * 7349 + c.y * 9151)
	var roll := func(a: int, b: int) -> float: return TerrainGenerator.roll(salt ^ 0xca7ac0, a, b)
	# The middles of the squares: the way in is at the south side, in the middle.
	var first := Vector2i(c.x, c.y + STAIR_FROM - depth - 3)
	var middle := func(q: Vector2i) -> Vector2i: return first + Vector2i((q.x - GRID.x / 2) * PITCH, -q.y * PITCH)
	var entry := Vector2i(GRID.x / 2, 0)
	# Which are joined: a tree over all of them, grown from the way in, and a few ways round.
	var joined := {}  # [a, b] (a before b) -> true
	var dist := {entry: 0}
	var stack: Array[Vector2i] = [entry]
	var step := 0
	while not stack.is_empty():
		var q: Vector2i = stack.back()
		var ways: Array[Vector2i] = []
		for w in WAYS:
			var n := q + w
			if n.x >= 0 and n.y >= 0 and n.x < GRID.x and n.y < GRID.y and not dist.has(n):
				ways.append(n)
		if ways.is_empty():
			stack.pop_back()
			continue
		step += 1
		var next: Vector2i = ways[int(roll.call(step, 1) * ways.size())]
		dist[next] = int(dist[q]) + 1
		joined[_pair(q, next)] = true
		stack.append(next)
	for y in GRID.y:
		for x in GRID.x:
			for w: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var n := Vector2i(x, y) + w
				if n.x < GRID.x and n.y < GRID.y and roll.call(x * 8 + w.x, y + 100) < 0.16:
					joined[_pair(Vector2i(x, y), n)] = true
	# The vault: the square furthest in. The walled-up room: beyond the east or west side.
	var vault := entry
	for q: Vector2i in dist:
		if int(dist[q]) > int(dist[vault]) or (dist[q] == dist[vault] and (q.y > vault.y or (q.y == vault.y and q.x > vault.x))):
			vault = q
	var east: bool = roll.call(1, 200) < 0.5
	var beside := Vector2i(GRID.x - 1 if east else 0, 1 + int(roll.call(2, 200) * (GRID.y - 1)))
	if beside == vault:
		beside.y = 1 if vault.y != 1 else 2
	var side := 1 if east else -1
	# Where the lamps stand: in rooms spread over the halls.
	var others: Array = []
	for q: Vector2i in dist:
		if q != entry and q != vault:
			others.append([roll.call(q.x + 10, q.y + 300), q])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var lamp_rooms: Array[Vector2i] = []
	for o: Array in others.slice(0, LAMPS):
		lamp_rooms.append(o[1])
	var half := {}
	for q: Vector2i in dist:
		half[q] = 3 if q in [entry, vault] else (2 if q == beside or lamp_rooms.has(q) or roll.call(q.x + 20, q.y + 300) < 0.4 else 1)
	# Carve: rooms, the ways between them, the walled-up room, the stairs.
	var cells := {}  # Vector3i -> block (AIR carved)
	var stand: Array[Vector3i] = []
	for q: Vector2i in dist:
		var m: Vector2i = middle.call(q)
		var r: int = half[q]
		_carve(cells, stand, Vector2i(m.x - r, m.y - r), Vector2i(m.x + r, m.y + r), floor_y, ROOM_HEIGHT if r > 1 else HALL_HEIGHT)
	for pair: Array in joined:
		var a: Vector2i = middle.call(pair[0])
		var b: Vector2i = middle.call(pair[1])
		var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
		var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
		var wide := Vector2i(0, 1) if lo.x != hi.x else Vector2i(1, 0)
		_carve(cells, stand, lo - wide, hi + wide, floor_y, HALL_HEIGHT)
	var by: Vector2i = middle.call(beside)
	var secret := Vector2i(by.x + side * (int(half[beside]) + 4), by.y)  # (one block of wall between)
	_carve(cells, stand, secret - Vector2i(2, 2), secret + Vector2i(2, 2), floor_y, ROOM_HEIGHT)
	for k in range(1, depth + 1):
		var z := c.y + STAIR_FROM - (k - 1)
		var y := level - k + 1
		for x in range(c.x - 1, c.x + 2):
			for up in range(1, HALL_HEIGHT + 1):
				if y + up <= level + 1:
					cells[Vector3i(x, y + up, z)] = TerrainGenerator.AIR
			if k <= HALL_HEIGHT + 1:
				cells[Vector3i(x, level + 1, z)] = TerrainGenerator.AIR  # (nothing grows in the opening)
			var mossy: bool = roll.call(x, z) < 0.5
			cells[Vector3i(x, y, z)] = (BlockLibrary.MOSSY_CITY_STAIRS if mossy else BlockLibrary.CITY_STAIRS) + 2  # rising to the south
	var foot := c.y + STAIR_FROM - depth
	_carve(cells, stand, Vector2i(c.x - 1, foot - 1), Vector2i(c.x + 1, foot), floor_y, HALL_HEIGHT)
	# Pillars where there is room for them, and what grows and lies about.
	for q: Vector2i in [entry, vault]:
		var m: Vector2i = middle.call(q)
		for dx: int in [-2, 2]:
			for dz: int in [-2, 2]:
				for up in range(1, ROOM_HEIGHT + 1):
					cells[Vector3i(m.x + dx, floor_y + up, m.y + dz)] = TerrainGenerator.CARVED_STONE if up in [1, ROOM_HEIGHT] else TerrainGenerator.CITY_STONE
	# Markers.
	var markers: Array[Dictionary] = []
	for i in lamp_rooms.size():
		var m: Vector2i = middle.call(lamp_rooms[i])
		var post := Vector3i(m.x - 2, floor_y + 1, m.y + 2)
		cells[post] = TerrainGenerator.CARVED_STONE
		markers.append({"type": "lamp", "id": "lamp%d" % i, "pos": post + Vector3i.UP, "small": true})
		if i < 3:  # what the people here left on their walls
			markers.append(_carving("words%d" % i, Vector3i(m.x + 2, floor_y + 2, m.y - 2), Vector3i(0, 0, -1), "words%d" % i))
	var e: Vector2i = middle.call(entry)
	markers.append(_carving("welcome", Vector3i(e.x + 3, floor_y + 2, e.y - 3), Vector3i(0, 0, -1), "welcome"))
	markers.append(_carving("trail", Vector3i(e.x - 3, floor_y + 2, e.y - 3), Vector3i(0, 0, -1), "trail_east" if east else "trail_west", true))
	markers.append(_carving("mark", Vector3i(by.x + side * int(half[beside]), floor_y + 2, by.y), Vector3i(side, 0, 0), "mark", true))
	markers.append(_carving("rest", Vector3i(secret.x, floor_y + 2, secret.y - 2), Vector3i(0, 0, -1), "rest", true))
	var v: Vector2i = middle.call(vault)
	markers.append({"type": "chest", "id": "vault", "lock": "lamps", "pos": Vector3i(v.x, floor_y + 1, v.y),
		"loot": {"carved_stone": 12, "sunrise_lantern": 2, "skystone": 10, "flowering_vines": 6}})
	markers.append({"type": "chest", "id": "secret", "pos": Vector3i(secret.x + side, floor_y + 1, secret.y), "loot": {"elder_sapling": 3, "skystone": 6, "lantern": 4}})
	for at: Vector3i in stand:
		if cells.get(at) == TerrainGenerator.AIR and roll.call(at.x + 5000, at.z) < 0.035 and not markers.any(func(m: Dictionary) -> bool: return m.pos == at) \
				and absi(at.x - c.x) > 1:
			cells[at] = TerrainGenerator.GLOWCAP
	# Walls, floors and ceilings of city stone round everything carved (never in the square itself).
	var shell := {}
	for cell: Vector3i in cells:
		if cell.y >= level or cells[cell] != TerrainGenerator.AIR and cells[cell] != TerrainGenerator.GLOWCAP:
			continue
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var n := cell + Vector3i(dx, dy, dz)
					if n.y < level and not cells.has(n) and not shell.has(n):
						shell[n] = Ruins._aged(world_seed, TerrainGenerator.CITY_STONE, n.x, n.y, n.z)
	cells.merge(shell)
	var columns := {}
	for cell: Vector3i in cells:
		var col: Dictionary = columns.get_or_add(Vector2i(cell.x, cell.z), {})
		col[cell.y] = cells[cell]
	var far := first.y - (GRID.y - 1) * PITCH
	var open: Array[Vector3i] = []
	for at: Vector3i in stand:
		if cells[at] == TerrainGenerator.AIR and (absi(at.x - secret.x) > 2 or absi(at.z - secret.y) > 2):
			open.append(at)
	return {"id": "u" + (h.id as String).substr(1), "heart": h.id, "center": Vector2i(c.x, (first.y + far) / 2), "level": level, "floor": floor_y,
		"columns": columns, "open": open, "markers": markers, "name_key": "landmark.catacombs", "radius": 24.0,
		"below": float(floor_y + ROOM_HEIGHT + 1), "built": true, "secret": Vector3i(secret.x, floor_y + 1, secret.y), "side": side,
		"mark": Vector3i(by.x + side * int(half[beside]), floor_y + 1, by.y), "entry": Vector3i(e.x, floor_y + 1, e.y),
		"box": AABB(Vector3(c.x - 30, floor_y, far - 4), Vector3(61, level - floor_y, c.y + STAIR_FROM + 2 - far + 4))}


static func _pair(a: Vector2i, b: Vector2i) -> Array:
	return [a, b] if a.y < b.y or (a.y == b.y and a.x < b.x) else [b, a]


## Opens the floor from `lo` to `hi` (x, z), `height` blocks high.
static func _carve(cells: Dictionary, stand: Array[Vector3i], lo: Vector2i, hi: Vector2i, floor_y: int, height: int) -> void:
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var on := Vector3i(x, floor_y + 1, z)
			if not cells.has(on):
				stand.append(on)
			for up in range(1, height + 1):
				cells[Vector3i(x, floor_y + up, z)] = TerrainGenerator.AIR


static func _carving(id: String, pos: Vector3i, wall: Vector3i, text: String, hidden: bool = false) -> Dictionary:
	return {"type": "inscription", "id": id, "pos": pos, "wall": [wall.x, wall.y, wall.z], "title": "inscription.catacomb.title",
		"text": "inscription.catacomb." + text, "hidden": hidden}
