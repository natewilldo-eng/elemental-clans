class_name DeepWays
extends RefCounted
## S28-1 (terrain version 19, docs/UNDERWORLD.md): the ways down into Underhaven. Pure functions of the seed, on any thread.
##
## Some squares of Regions have one:
##  - "well":  a round shaft in the open country. Its wall has a ledge that winds down it like a stair, and in its middle warm air rises:
##             whoever holds Space in it goes up, and nobody falls fast in it (lift_top).
##  - "cave":  a smaller one of the same kind, in the floor of a natural cave's great hall (Caves).
##  - "crack": a long, narrow crack in the ground, with nothing in it to stand on. A deep pool lies at the foot of it, and in the middle warm air rises.
## And one more, "door", which the seed does not choose: at the bottom of the great hole of Sandhallow. It is shut until the spring runs.
##
## A way: {id: "u<x>_<z>" or "u_door", kind, center: Vector2i, top: the ground there, foot: the floor of the cavern under it, radius, free: how far
##   from the middle a faller meets nothing, turn: how a crack lies, link: Vector2i (the nearest wide cavern, if it opens into rock), name_key, built}.
##
## Version 19 only adds these (and what lies under FROM) to version 18, so an older world is given them, except where someone has built or dug:
## those ways are in `closed`, saved with the world and told to guests.

const CHANCE := 0.75
const TRIES := 40
## A way keeps this far from the edges of its square, so that a column asks about no square but its own (or the door).
const MARGIN := 50
## None nearer than this to where everybody starts.
const HOME := 170.0
const DOOR := "u_door"
## How far round its foot a way changes the cavern.
const REACH := 46.0
## No mushroom's cap comes nearer to its middle than this.
const CLEAR := 13.0
## The winding ledge goes down this much with every turn.
const PITCH := 12
const WALL := 1.7
## How fast the warm air carries somebody up.
const RISE := 15.0
## A crack, half as long and half as wide as it is at most.
const CRACK_LONG := 9.5
const CRACK_WIDE := 2.9
## The pool at the foot of a crack, and of a shaft: how deep.
const POOL := 6
## How thick the floor of the great hole is until the door opens.
const PLUG := 6

static var closed: Dictionary = {}
## Whether the door in Sandhallow is open (SpringSync), and whether the stone lies over it again for as long as Madam Gilt is there.
static var opened := false
static var covered := false
const WORD := "u!open"
static var _known: Dictionary = {}  # Vector3i(seed, x, z) -> way or {}
static var _doors: Dictionary = {}  # seed -> the door, or {}
static var _mutex := Mutex.new()
static var _making := Mutex.new()


static func close(ids: Variant) -> void:
	var out := {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and (id as String).begins_with("u") and id != WORD and (id as String).length() <= 24 and out.size() < 4096:
				out[id] = true
	closed = out


## What a guest is told along with `closed`, and hears (the host's welcome; a save: null or [WORD]).
static func words() -> Array:
	return closed.keys() + ([WORD] if opened else [])


static func know(p_words: Variant) -> void:
	opened = p_words is Array and WORD in p_words
	covered = false


## The way in square `q` of Regions, or {}. (`closed` is not looked at.)
static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	if not Underhaven.exists():
		return {}
	var key := Vector3i(world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _known.get(key)
	_mutex.unlock()
	if known != null:
		return known
	_making.lock()
	_mutex.lock()
	known = _known.get(key)
	_mutex.unlock()
	if known == null:
		known = _find(world_seed, q)
		_mutex.lock()
		_known[key] = known
		_mutex.unlock()
	_making.unlock()
	return known


## The one at the bottom of the great hole of Sandhallow, or {}.
static func door(world_seed: int) -> Dictionary:
	if not Underhaven.exists():
		return {}
	_mutex.lock()
	var known: Variant = _doors.get(world_seed)
	_mutex.unlock()
	if known == null:
		var c := Vector2i(Sandhallow.sink(world_seed).round())
		known = _way(world_seed, DOOR, "door", c, floori(Sandhallow.SINK_LOW))
		_mutex.lock()
		_doors[world_seed] = known
		_mutex.unlock()
	return known


## The way that column x, z could belong to (within REACH of its middle), or {}.
static func over(world_seed: int, x: int, z: int) -> Dictionary:
	if not Underhaven.exists():
		return {}
	var w := by_square(world_seed, x & ~15, z & ~15)
	return w if not w.is_empty() and is_near(w, Vector2(x, z)) else {}


## The way that any column of the 16 x 16 from x, z on could belong to, or {}: ask once for all of them.
static func by_square(world_seed: int, x: int, z: int) -> Dictionary:
	if not Underhaven.exists():
		return {}
	var box := Rect2(x, z, 16, 16)
	var d := door(world_seed)
	if _touches(d, box):
		return d
	var w := in_square(world_seed, Regions.square_of(x, z))
	return w if not w.is_empty() and not closed.has(w.id) and _touches(w, box) else {}


static func _touches(w: Dictionary, box: Rect2) -> bool:
	if box.grow(REACH).has_point(Vector2(w.center)):
		return true
	return w.has("link") and Rect2(Vector2(w.center), Vector2.ZERO).expand(Vector2(w.link)).grow(10.0).intersects(box)


static func is_near(w: Dictionary, at: Vector2) -> bool:
	var c := Vector2(w.center)
	return at.distance_squared_to(c) < REACH * REACH or w.has("link") and at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at, c, Vector2(w.link))) < 100.0


## The ways this world has within `reach` of `pos` (x, z).
static func near(world_seed: int, pos: Vector2, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not Underhaven.exists():
		return out
	var a := Regions.square_of(floori(pos.x - reach), floori(pos.y - reach))
	var b := Regions.square_of(floori(pos.x + reach), floori(pos.y + reach))
	for qz in range(a.y, b.y + 1):
		for qx in range(a.x, b.x + 1):
			var w := in_square(world_seed, Vector2i(qx, qz))
			if not w.is_empty() and not closed.has(w.id) and pos.distance_to(Vector2(w.center)) <= reach:
				out.append(w)
	if pos.distance_to(Sandhallow.sink(world_seed)) <= reach:
		out.append(door(world_seed))
	return out


## The way called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if id == DOOR:
		return door(world_seed)
	if not id.begins_with("u") or id.length() > 24 or closed.has(id):
		return {}
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var w := in_square(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return w if w.get("id", "") == id else {}


## The ways in whose columns one of the changed cells `edits` (Vector3i) lies, or beside them: someone has built or dug there.
static func closed_by(world_seed: int, edits: Array) -> Array[String]:
	var out: Array[String] = []
	var columns := {}
	for e: Vector3i in edits:
		columns[Vector2i(e.x, e.z)] = true
	for v: Vector2i in columns:
		var w := in_square(world_seed, Regions.square_of(v.x, v.y))
		if not w.is_empty() and not out.has(w.id) and Vector2(v).distance_to(Vector2(w.center)) < (CRACK_LONG if w.kind == "crack" else float(w.radius)) + 5.0:
			out.append(w.id)
	return out


# --- Where ----------------------------------------------------------------------------------------

static func _find(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x0dee9
	if TerrainGenerator.roll(salt, q.x, q.y) >= CHANCE or maxi(absi(q.x), absi(q.y)) > 1000000:
		return {}
	var id := "u%d_%d" % [q.x, q.y]
	var cave := Caves.in_square(world_seed, q)
	if not cave.is_empty() and not Caves.closed.has(cave.id):
		var spot: Variant = _in_hall(world_seed, cave)
		if spot != null:
			return _way(world_seed, id, "cave", spot, floori((cave.hall.at as Vector3).y) - 1)
	var place := Regions.place_in(world_seed, q)
	var maze := Mazes.in_square(world_seed, q)
	var span := Regions.QUARTER - 2 * MARGIN
	for i in TRIES:
		var m := Vector2i(q.x * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 1), q.x, q.y) * span),
			q.y * Regions.QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 2), q.y, q.x) * span))
		if Vector2(m).length() < HOME or not place.is_empty() and Vector2(m).distance_to(Vector2(place.center)) < 70.0 \
				or not maze.is_empty() and Vector2(m).distance_to(Vector2(maze.center)) < 45.0 \
				or not cave.is_empty() and (cave.rect as Rect2i).grow(14).has_point(m) or not _is_open(world_seed, m):
			continue
		var hills := TerrainGenerator.biome_at(world_seed, m.x, m.y) == "highlands"
		var kind := "crack" if TerrainGenerator.roll(salt ^ 5, q.x, q.y) < (0.6 if hills else 0.3) else "well"
		if not _mouth_fits(world_seed, m, 7 if hills else 4):
			continue
		return _way(world_seed, id, kind, m, TerrainGenerator.height_at(world_seed, m.x, m.y))
	return {}


## Whether there is a wide cavern under `m`.
static func _is_open(world_seed: int, m: Vector2i) -> bool:
	var h := Underhaven.raw(world_seed, m.x, m.y)
	return h.y - h.x > 34


## True if the ground round `m` is dry, open country with nothing else on it, and no more than `slope` higher or lower near its middle.
static func _mouth_fits(world_seed: int, m: Vector2i, slope: int) -> bool:
	if not TerrainGenerator.biome_at(world_seed, m.x, m.y) in ["meadow", "grove", "highlands"] or not Ruins.hearts_near(world_seed, Vector2(m), 110.0).is_empty() \
			or not Grottoes.near(world_seed, Vector2(m), 100.0).is_empty() or not Coast.caves_near(world_seed, Vector2(m), 100.0).is_empty() \
			or not SkyIslands.near(world_seed, Vector2(m), 30.0).is_empty() or StonePlacer.may_be_in(world_seed, Rect2i(m - Vector2i(16, 16), Vector2i(33, 33))):
		return false
	var h := TerrainGenerator.height_at(world_seed, m.x, m.y)
	for dz: int in [-14, -7, 0, 7, 14]:
		for dx: int in [-14, -7, 0, 7, 14]:
			var x := m.x + dx
			var z := m.y + dz
			var here := TerrainGenerator.height_at(world_seed, x, z)
			if here <= TerrainGenerator.SEA_LEVEL + 1 or maxi(absi(dx), absi(dz)) <= 7 and absi(here - h) > slope or Wilds.pond_near(world_seed, x, z, 4) \
					or not PathPlanner.at(world_seed, x, z).is_empty() or StructurePlacer.near(world_seed, x, z, 8) \
					or not Glades.at(world_seed, x, z, 8.0).is_empty() or not TerrainGenerator.falls_water(world_seed, x, z).is_empty():
				return false
	for dz in range(-10, 11, 3):
		for dx in range(-10, 11, 3):
			if not PathPlanner.at(world_seed, m.x + dx, m.y + dz).is_empty():
				return false
	return _nothing_lies(world_seed, m)


## No fallen log, boulder or giant elderwood so near that half of it would hang over the hole.
static func _nothing_lies(world_seed: int, m: Vector2i) -> bool:
	for v: Vector2i in _squares(m, 17, Wilds.LOG_CELL):
		var fallen := Wilds.log_in(world_seed, v)
		if not fallen.is_empty() and Vector2(m).distance_to(Vector2(fallen.at.x, fallen.at.z)) < 17.0:
			return false
	for v: Vector2i in _squares(m, 15, Wilds.BOULDER_CELL):
		var rock := Wilds.boulder_in(world_seed, v)
		if not rock.is_empty() and Vector2(m).distance_to(Vector2(rock.center)) < 15.0:
			return false
	for v: Vector2i in _squares(m, 15, TerrainGenerator.GIANT_CELL):
		var giant := TerrainGenerator.giant_in_cell(world_seed, v.x, v.y)
		if not giant.is_empty() and Vector2(m).distance_to(Vector2(giant.x, giant.z)) < 15.0:
			return false
	return true


## The squares of `cell` blocks that reach within `r` of `m`.
static func _squares(m: Vector2i, r: int, cell: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in range(floori(float(m.y - r) / cell), floori(float(m.y + r) / cell) + 1):
		for x in range(floori(float(m.x - r) / cell), floori(float(m.x + r) / cell) + 1):
			out.append(Vector2i(x, z))
	return out


## Where in the great hall of `cave` there is room for a shaft, clear of its pool and of the ways through it: Vector2i or null.
static func _in_hall(world_seed: int, cave: Dictionary) -> Variant:
	var at: Vector3 = cave.hall.at
	var floor_y := floori(at.y) - 1
	var best: Variant = null
	var most := 0
	for i in 16:
		var p := Vector2i((Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / 16.0) * (float(cave.hall.radius) * 0.55)).floor())
		if not _is_open(world_seed, p):
			continue
		var good := 0
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				if Vector2(dx, dz).length() > 4.2:
					continue
				var col: Dictionary = (cave.columns as Dictionary).get(p + Vector2i(dx, dz), {})
				if col.get(floor_y) == TerrainGenerator.WATER:
					good -= 1000
				elif col.get(floor_y + 1) == TerrainGenerator.AIR and col.get(floor_y + 3) == TerrainGenerator.AIR:
					good += 1
		if good > most:
			most = good
			best = p
	return best if most >= 34 else null


static func _way(world_seed: int, id: String, kind: String, c: Vector2i, top: int) -> Dictionary:
	var h := Underhaven.raw(world_seed, c.x, c.y)
	var w := {"id": id, "kind": kind, "center": c, "top": top, "foot": clampi(h.x, Underhaven.LAKE + 3, -150), "radius": 3.3 if kind == "cave" else 4.6,
		"free": 1.9 if kind == "cave" else 2.7, "turn": TerrainGenerator.roll(world_seed ^ 0x4c4, c.x, c.y) * PI, "name_key": "landmark.way", "built": true}
	if h.y - h.x < 25:  # a passage to the nearest wide cavern
		for far in range(20, 300, 6):
			for i in 24:
				var p := c + Vector2i((Vector2.from_angle(TAU * i / 24.0) * far).round())
				var there := Underhaven.raw(world_seed, p.x, p.y)
				if there.y - there.x > 30 and there.x > Underhaven.LAKE:
					w["link"] = p
					return w
	return w


# --- What it is made of ---------------------------------------------------------------------------

## The floor and the roof of the cavern round the foot of `w`, where they would be `h`.
static func room(w: Dictionary, x: int, z: int, h: Vector2i) -> Vector2i:
	var at := Vector2(x, z)
	var d := at.distance_to(Vector2(w.center))
	var foot := float(w.foot)
	var out := Vector2(h)
	if w.has("link"):
		var to := Vector2(w.link)
		var p := Geometry2D.get_closest_point_to_segment(at, Vector2(w.center), to)
		var off := at.distance_to(p)
		if off < 8.0:
			var t := p.distance_to(Vector2(w.center)) / Vector2(w.center).distance_to(to)
			var low := lerpf(foot, float(Underhaven.LAKE + 4) if t > 0.999 else float(w.get("link_floor", foot)), t)
			var edge := 1.0 - off / 8.0
			if h.y <= h.x + 12:
				out = Vector2(low, low + 3.0 + 13.0 * sqrt(edge)) if off < 7.0 else out
	if d < REACH:
		var wide := 16.0 if w.kind == "crack" else float(w.radius) + 6.0
		var level := lerpf(foot, out.x, smoothstep(wide, 38.0, d))
		var dome := foot + 60.0 * (1.0 - smoothstep(wide, 44.0, d))
		out = Vector2(level, maxf(out.y, dome))
	return Vector2i(floori(out.x), mini(ceili(out.y), Underhaven.ROOF))


## Puts what `w` has in column x, z below FROM into `parts` (y -> block), where the cavern is `h` (its floor and roof).
static func stand(w: Dictionary, x: int, z: int, h: Vector2i, parts: Dictionary) -> void:
	var off := Vector2(x, z) - Vector2(w.center)
	var d := off.length()
	var foot := int(w.foot)
	if w.kind == "crack":
		var on := off.rotated(-float(w.turn))
		var pool := Vector2(on.x / 14.0, on.y / 9.0).length() + 0.06 * sin(off.angle() * 5.0)
		if pool < 1.0:
			for y in range(foot - POOL + 1 + int(pool * pool * 3.0), foot + 1):
				parts[y] = TerrainGenerator.WATER
			for y in range(foot + 1, mini(h.y, foot + 6)):
				parts.erase(y)
		for y in range(h.y, Underhaven.FROM):
			if _in_crack(w, on, y):
				parts[y] = TerrainGenerator.AIR
		return
	var radius := float(w.radius)
	if d > radius + WALL + 5.0:
		return
	var a := (off.angle() + PI) / TAU
	for y in range(foot - POOL, Underhaven.FROM):
		var id := _in_shaft(w, d, a, off, y, h.y)
		if id >= 0:
			parts[y] = id


## The block of a shaft at height y, `d` from its middle, a turn `a` (0 to 1) round it; -1: whatever is there.
static func _in_shaft(w: Dictionary, d: float, a: float, off: Vector2, y: int, roof: int) -> int:
	var foot := int(w.foot)
	var radius := float(w.radius)
	var free := float(w.free)
	if y <= foot:
		if y < foot - POOL + 2 or d > free + 1.0:
			return TerrainGenerator.DEEP_STONE if d <= radius + WALL + 1.0 else -1
		return TerrainGenerator.WATER
	var high := y - foot
	if d <= radius:
		if d > free and y < int(w.top):  # the ledge, winding down
			var s := int(w.top) - floori(PITCH * a) - y
			if s >= 1 and posmod(s, PITCH) == 1:
				return TerrainGenerator.DEEP_STONE if y < 0 else TerrainGenerator.STONE
		return TerrainGenerator.AIR
	if y >= Underhaven.FROM:
		return -1
	# The pillar of rock that it comes down in, through the cavern: wider at its foot, with four ways in and windows higher up.
	if high <= 6 and minf(absf(off.x), absf(off.y)) < (1.6 if high < 5 else 1.0):
		return TerrainGenerator.AIR if d < radius + WALL + 5.0 else -1
	var thick := WALL + 4.0 * pow(maxf(0.0, 1.0 - high / 10.0), 2.0) + 3.0 * pow(maxf(0.0, 1.0 - (roof - y) / 9.0), 2.0) * float(y < roof)
	if d > radius + thick:
		return -1
	var part := a * 6.0
	if high > 9 and y < roof - 4 and posmod(high, 14) in [5, 6, 7, 8, 9, 10] and (int(part) + int(high / 14.0)) % 3 == 0 and absf(part - floorf(part) - 0.5) < 0.34:
		return TerrainGenerator.AIR
	return TerrainGenerator.DEEP_STONE


static func _in_crack(w: Dictionary, on: Vector2, y: int) -> bool:
	var phase := float(w.turn) * 7.0
	if absf(on.x) > CRACK_LONG - 1.6 + 1.5 * sin(y * 0.17 + phase):
		return false
	var half := 2.1 + 0.55 * sin(y * 0.21 + on.x * 0.5 + phase) - 1.1 * pow(absf(on.x) / CRACK_LONG, 2.0)
	return absf(on.y + 0.55 * sin(y * 0.13 + on.x * 0.25)) < half


## True where nothing else may be hollowed out: round a shaft and under its foot.
static func keeps_whole(w: Dictionary, x: int, z: int) -> bool:
	return Vector2(x, z).distance_to(Vector2(w.center)) < 18.0


# --- In the land above ----------------------------------------------------------------------------

## True if column x, z is where a way comes to the surface: nothing else has room there.
static func occupied(world_seed: int, x: int, z: int) -> bool:
	var w := over(world_seed, x, z)
	return not w.is_empty() and w.kind != "cave" and Vector2(x, z).distance_to(Vector2(w.center)) <= (CRACK_LONG + 1.0 if w.kind == "crack" else float(w.radius)) + 2.0


## Puts the way, if there is one, into `col`, what TerrainGenerator made of column x, z.
static func shape(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	var w := over(world_seed, x, z)
	if w.is_empty():
		return
	var off := Vector2(x, z) - Vector2(w.center)
	var d := off.length()
	var reach := CRACK_LONG + 1.0 if w.kind == "crack" else float(w.radius)
	if w.kind in ["well", "crack"] and d < reach + 7.0:
		if col.has("trees"):
			col["trees"] = (col.trees as Array).filter(func(t: Dictionary) -> bool: return Vector2(t.x, t.z).distance_to(Vector2(w.center)) > reach + 2.0)
		if not (col.tree as Dictionary).is_empty() and Vector2(col.tree.x, col.tree.z).distance_to(Vector2(w.center)) <= reach + 2.0:
			col["tree"] = {}
	if d > reach + 1.5:
		return
	var h := int(col.h)
	var cells := _cells(w, off, h)
	if w.kind == "well" and cells.is_empty() and d <= reach + 1.5 or w.kind == "crack" and cells.is_empty() and absf(off.rotated(-float(w.turn)).y) < 3.6:
		var r := TerrainGenerator.roll(world_seed ^ 0x6b6, x, z)
		if r < 0.75:  # bare rock round the edge
			cells[h] = TerrainGenerator.MOSS if r < 0.25 else TerrainGenerator.STONE
	if cells.is_empty():
		return
	var there: Dictionary = (col.get("ruin", {}) as Dictionary).duplicate()
	there.merge(cells, true)
	col["ruin"] = there
	col["deep"] = true
	if w.kind != "cave":
		col["flower"] = false


static func _cells(w: Dictionary, off: Vector2, h: int) -> Dictionary:
	var cells := {}
	if w.kind == "crack":
		var on := off.rotated(-float(w.turn))
		for y in range(Underhaven.FROM, h + 6):
			if _in_crack(w, on, y):
				cells[y] = TerrainGenerator.AIR
		return cells
	var d := off.length()
	if d > float(w.radius):
		return cells
	var a := (off.angle() + PI) / TAU
	var to := h + 6  # (whatever stood at its edge)
	if w.kind == "cave":
		to = int(w.top) + 1
	elif w.kind == "door":
		to = (h if opened else int(w.top) - PLUG) + 1
	for y in range(Underhaven.FROM, to):
		cells[y] = _in_shaft(w, d, a, off, y, Underhaven.ROOF)
	if w.kind == "door" and opened and covered:
		cells[h] = TerrainGenerator.CARVED_STONE
		cells[h - 1] = TerrainGenerator.CITY_STONE
	return cells


## What lies in the door at the bottom of the great hole now: [[cell, block], ...], to be laid over the loaded land when it opens or is covered.
static func opening(world_seed: int) -> Array:
	var w := door(world_seed)
	var out: Array = []
	if w.is_empty():
		return out
	var c: Vector2i = w.center
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var off := Vector2(dx, dz)
			if off.length() <= float(w.radius):
				var cells := _cells(w, off, TerrainGenerator.height_at(world_seed, c.x + dx, c.y + dz))
				for y: int in cells:
					if y >= int(w.top) - PLUG:
						out.append([Vector3i(c.x + dx, y, c.y + dz), cells[y]])
	return out


# --- The warm air in it ---------------------------------------------------------------------------

## How high the warm air at `at` carries whoever is in it (y), or -INF where there is none.
static func lift_top(world_seed: int, at: Vector3) -> float:
	var w := over(world_seed, floori(at.x), floori(at.z))
	if w.is_empty() or w.kind == "door" and (not opened or covered and at.y > float(w.top) - 3.0):
		return -INF
	if Vector2(at.x - 0.5, at.z - 0.5).distance_to(Vector2(w.center)) > (1.8 if w.kind == "crack" else float(w.radius) + 0.4) or at.y < float(w.foot) or at.y > float(w.top) + 5.0:
		return -INF
	return float(w.top) + (-3.0 if covered and w.kind == "door" else 5.0)


## True in the shaft itself, above the cavern's floor and below the daylight: who is there falls, rises or climbs, and no pet comes after them.
static func on_the_way(world_seed: int, at: Vector3) -> bool:
	var w := over(world_seed, floori(at.x), floori(at.z))
	return not w.is_empty() and at.y < float(w.top) - 2.0 and at.y > float(w.foot) + 3.0 and Vector2(at.x - 0.5, at.z - 0.5).distance_to(Vector2(w.center)) < (CRACK_LONG if w.kind == "crack" else float(w.radius)) + 1.0


## How far down the way `at` is, from 0 (daylight) to 1 (none of it is left); 0 outside of any.
static func gloom(world_seed: int, at: Vector3) -> float:
	if not Underhaven.exists():
		return 0.0
	if at.y < Underhaven.FROM:
		return 1.0
	var w := over(world_seed, floori(at.x), floori(at.z))
	if w.is_empty() or Vector2(at.x - 0.5, at.z - 0.5).distance_to(Vector2(w.center)) > (CRACK_LONG if w.kind == "crack" else float(w.radius)) + 1.0:
		return 0.0
	return smoothstep(float(w.top) - 4.0, float(w.top) - 32.0, at.y)
