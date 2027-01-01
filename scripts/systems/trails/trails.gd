class_name Trails
extends RefCounted
## S6-4: scavenger trails, from the seed (pure functions; TrailSync brings them to life). A trail is a row of 3 or 4
## posts with a ribbon and a note, each beside a place worth seeing (Landmarks, Regions, city hearts). Every note tells
## the way to the next, and the last one says where to dig. Nothing of a trail is terrain: posts stand on whatever ground
## there is, so older worlds have them too.
##
##   Trails.near(seed, pos, reach)   -> the trails that may have a post within reach of pos
##   Trails.by_id(seed, "t1_-2")     -> that trail, or {}
##   Trails.note(trail, i)           -> what note i says
##
## A trail: {id, theme (index in data/trails.json), stops: [{name_key, at: Vector3i (the air a post stands in)}],
##   chest: Vector3i (a cell in the ground), paces: int, dir: 0..3 (north, east, south, west; from the last post)}.
## The first one (HOME) leads round the landmarks near spawn, from the one nearest to it. Elsewhere the world is cut
## into CELL-sized squares, and one with enough places has a trail that stays inside it.

const PATH := "res://data/trails.json"
const HOME := "trail0"
## Three squares of Regions across.
const CELL := 3 * Regions.QUARTER
const LEAST := 3
const MOST := 4
## How far apart two stops on a trail may be.
const NEAREST := 60.0
const FURTHEST := 620.0
const PACES_LEAST := 6
const PACES_MOST := 16
const TRIES := 40

static var _data: Dictionary = {}
static var _cache: Dictionary = {}  # [version, seed, id] -> Dictionary
static var _mutex := Mutex.new()
## (Not const: read on worker threads.)
static var WAYS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
static var OPEN_GROUND: Array[int] = [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.SAND,
	TerrainGenerator.STONE, TerrainGenerator.MOSS, TerrainGenerator.SNOW, TerrainGenerator.SHELL_SAND, TerrainGenerator.SEA_STONE]


static func data() -> Dictionary:
	_mutex.lock()
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Trails: cannot read %s" % PATH)
	_mutex.unlock()
	return _data


## True if `id` could be a trail's (ids come from saves and the network: anything goes).
static func is_id(id: String) -> bool:
	if id == HOME:
		return true
	if not id.begins_with("t") or id.length() > 24:
		return false
	var parts := id.substr(1).split("_")
	return parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int()


## The ids of the trails that may have a post within `reach` of `pos` (x, z). Quick: nothing is worked out.
static func ids_near(pos: Vector2, reach: float) -> Array[String]:
	var out: Array[String] = []
	if pos.length() < Regions.HOME + 300.0 + reach:
		out.append(HOME)
	if TerrainGenerator.version >= 6:
		for cz in range(floori((pos.y - reach) / CELL), floori((pos.y + reach) / CELL) + 1):
			for cx in range(floori((pos.x - reach) / CELL), floori((pos.x + reach) / CELL) + 1):
				out.append("t%d_%d" % [cx, cz])
	return out


static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	return ids_near(pos, reach).map(func(id: String) -> Dictionary: return by_id(world_seed, id)) \
		.filter(func(t: Dictionary) -> bool: return not t.is_empty())


## The trail `id`, or {} if there is none. The first time this takes a while (many places are worked out).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if not is_id(id):
		return {}
	var key := [TerrainGenerator.version, world_seed, id]
	_mutex.lock()
	var cached: Variant = _cache.get(key)
	_mutex.unlock()
	if cached != null:
		return cached
	var made := _make(world_seed, id)
	_mutex.lock()
	_cache[key] = made
	_mutex.unlock()
	return made


static func _make(world_seed: int, id: String) -> Dictionary:
	var cell := Vector2i(9001, 9001)
	var places: Array = []
	if id == HOME:
		# (not to Lightspire, over the sea, nor up to the Storm Isles; and worlds from before it keep the trail they had)
		places = Landmarks.all(world_seed).filter(func(l: Dictionary) -> bool: return not l.id in ["lightspire", "storm", "bellhaven", "hoarfell", "sandhallow"])
	else:
		var parts := id.substr(1).split("_")
		cell = Vector2i(parts[0].to_int(), parts[1].to_int())
		if TerrainGenerator.version < 6 or "t%d_%d" % [cell.x, cell.y] != id or maxi(absi(cell.x), absi(cell.y)) > 100000:
			return {}
		for qz in 3:
			for qx in 3:
				var p := Regions.place_in(world_seed, cell * 3 + Vector2i(qx, qz))
				if not p.is_empty() and p.built:
					places.append(Landmarks._of_place(p))
		var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
		for h: Dictionary in Ruins.hearts_near(world_seed, middle, CELL):
			if Rect2(Vector2(cell * CELL), Vector2(CELL, CELL)).has_point(Vector2(h.center)):
				places.append(Landmarks._of_place(h))
	var salt := world_seed ^ 0x7a11b0c5
	# In an order of its own; the first trail begins at the place nearest spawn.
	var order := {}
	for i in places.size():
		order[places[i].id] = (places[i].center as Vector2).length() / 100000.0 - 1.0 if id == HOME else TerrainGenerator.roll(salt ^ (i * 977 + 5), cell.x, cell.y)
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return order[a.id] < order[b.id])
	if id == HOME and places.size() > 1:  # (after the start, not simply by distance)
		var rest := places.slice(1)
		for i in rest.size():
			order[rest[i].id] = TerrainGenerator.roll(salt ^ (i * 977 + 5), 11, 13)
		rest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return order[a.id] < order[b.id])
		places = [places[0]] + rest
	var stops: Array = []
	var kinds := {}
	for round_of in 2:  # (first places of different kinds, then any)
		for i in places.size():
			var p: Dictionary = places[i]
			if stops.size() >= MOST or stops.any(func(s: Dictionary) -> bool: return s.place == p.id) or round_of == 0 and kinds.has(p.name_key):
				continue
			if not stops.is_empty():
				var d := (p.center as Vector2).distance_to(stops[-1].center)
				if d < NEAREST or d > FURTHEST:
					continue
			var at := _spot(world_seed, p, salt ^ (i * 31 + 7))
			if at != Vector3i.ZERO:
				stops.append({"place": p.id, "name_key": p.name_key, "center": p.center, "at": at})
				kinds[p.name_key] = true
	while stops.size() >= LEAST:
		var hidden := _dig_spot(world_seed, stops[-1].at, salt)
		if not hidden.is_empty():
			var trail := {"id": id, "theme": int(TerrainGenerator.roll(salt ^ 71, cell.x, cell.y) * (data().themes as Array).size()), "stops": stops,
				"tool": int(TerrainGenerator.roll(salt ^ 73, cell.x, cell.y) * (data().tools as Array).size())}
			trail.merge(hidden)
			return trail
		stops.pop_back()  # (nowhere to dig there: it ends one stop sooner)
	return {}


## Open, dry, fairly level ground just outside place `p` for a post: the air above it, or ZERO.
static func _spot(world_seed: int, p: Dictionary, salt: int) -> Vector3i:
	var inner := maxf(float(p.radius) - Landmarks.REACH + 3.0, 6.0)
	var c: Vector2 = p.center
	for i in TRIES:
		var a := TerrainGenerator.roll(salt, i, 1) * TAU
		var v := c + Vector2.from_angle(a) * (inner + TerrainGenerator.roll(salt, i, 2) * (4.0 + i * 0.25))
		var y := _open_ground(world_seed, floori(v.x), floori(v.y))
		if y > 0:
			return Vector3i(floori(v.x), y + 1, floori(v.y))
	return Vector3i.ZERO


## Where the chest lies: PACES in a straight line from the last post `at`: {chest, paces, dir}, or {}.
static func _dig_spot(world_seed: int, at: Vector3i, salt: int) -> Dictionary:
	for i in TRIES:
		var dir := int(TerrainGenerator.roll(salt ^ 501, i, at.x) * 4.0)
		var paces := PACES_LEAST + int(TerrainGenerator.roll(salt ^ 503, i, at.z) * (PACES_MOST - PACES_LEAST + 1))
		var to := Vector2i(at.x, at.z) + WAYS[dir] * paces
		var y := _open_ground(world_seed, to.x, to.y)
		if y > 0 and absi(y + 1 - at.y) <= 5:
			return {"chest": Vector3i(to.x, y - 1, to.y), "paces": paces, "dir": dir}
	return {}


## The height of the ground at x, z if it is dry, natural, open to the sky and easy to walk to, else -1.
static func _open_ground(world_seed: int, x: int, z: int) -> int:
	var col := TerrainGenerator.column_at(world_seed, x, z)
	var h: int = col.h
	if h <= TerrainGenerator.SEA_LEVEL or int(col.top) > h + 1 or col.get("site") != null:
		return -1
	for y in [h, h - 1, h - 2]:
		if not OPEN_GROUND.has(TerrainGenerator.block_in_column(col, x, y, z)):
			return -1
	var above := TerrainGenerator.block_in_column(col, x, h + 1, z)
	if above in [TerrainGenerator.WATER, TerrainGenerator.WATERFALL] or BuildingController.is_solid(above):
		return -1
	var level := 0
	for way in WAYS:
		if absi(TerrainGenerator.height_at(world_seed, x + way.x, z + way.y) - h) <= 1:
			level += 1
	return h if level >= 3 else -1


# --- What the notes say ---------------------------------------------------------------------------

static func color_of(trail: Dictionary) -> Color:
	return Color(str(data().themes[trail.theme].color))


static func name_of(trail: Dictionary) -> String:
	return _named(trail, "name")


static func _named(trail: Dictionary, part: String) -> String:
	return Strings.t("%s.%s.%s" % ["trail", str(data().themes[trail.theme].id), part])


## The way to go after note `i`: to the next post, or where to dig.
static func clue(trail: Dictionary, i: int) -> String:
	var stops: Array = trail.stops
	if i >= stops.size() - 1:
		return Strings.t("trail.dig", {"paces": trail.paces, "way": _way(int(trail.dir) * 2)})
	var v := Vector3(stops[i + 1].at - stops[i].at)
	var paces := maxi(roundi(Vector2(v.x, v.z).length() / 10.0) * 10, 10)
	return Strings.t("trail.go", {"way": _way(posmod(roundi(CompassMath.bearing(v) / (PI / 4.0)), 8)), "paces": paces, "to": _place_riddle(str(stops[i + 1].name_key))})


static func _way(eighth: int) -> String:
	var prefix := "trail.way."
	return Strings.t(prefix + str(eighth))


static func _place_riddle(name_key: String) -> String:
	var prefix := "trail.to."
	return Strings.t(prefix + name_key)


## All of note `i`: a piece of the story, then the way on.
static func note(trail: Dictionary, i: int) -> String:
	var last := (trail.stops as Array).size() - 1
	var part := "first" if i == 0 else "last" if i == last else "mid%d" % i
	return _named(trail, part) + "\n\n" + clue(trail, i)
