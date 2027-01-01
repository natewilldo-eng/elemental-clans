class_name Regions
extends RefCounted
## S5-2: places across the whole world (terrain version 6). Around spawn, StructurePlacer, Glades and
## TerrainGenerator.waterfalls give a world its familiar first landmarks. Everywhere else the world is
## cut into QUARTER-sized squares, four to a region (512 blocks), and each may hold one place that
## suits its biome. So however far you travel there is something to find, and nothing needs a list of
## the whole world: a square is worked out from the seed when something first asks about it.
##
##   Regions.place_at(seed, x, z)      -> the place of the square that column is in, or {}
##   Regions.places_near(seed, pos, r) -> every place whose middle is within r blocks
##   Regions.by_id(seed, "q3_-2")      -> the place with that id, or {}
##
## A place: {id: "q<x>_<z>", kind, biome, center: Vector2i, name_key, radius (how near is "there"),
##   built: false while it is only a chosen spot (villages S5-12, lighthouses
##   before version 7: nothing stands there yet and the compass leaves them out)}, and for its kind:
##   falls (as TerrainGenerator.waterfalls), glade (as Glades.glades), structures: Array[Placement].
##
## A place keeps MARGIN blocks from its square's edges, so all of it lies inside its own square and
## a column only ever needs to ask about one. It is worked out from _ground_before_falls and the biome
## weights alone: asking for finished ground here would ask for the place again.

const QUARTER := 256
const MARGIN := 76
## No places with their middle nearer spawn than this: that is the first landmarks' country.
const HOME := 460.0
## Spots tried in each square before it is left empty.
const TRIES := 24
## How often a place is a village, where the ground allows one.
const VILLAGE_CHANCE := 0.3
## How often a square on the coast has a lighthouse.
const LIGHTHOUSE_CHANCE := 0.4
## Version 8: how much the ground under a village may vary, by biome (it is levelled: Villages).
const VILLAGE_ROUGH := 7
const VILLAGE_ROUGH_HIGHLANDS := 26
const VILLAGE_ROUGH_COAST := 10
## How far across a village's fairly level ground is.
const VILLAGE_RADIUS := 22

const VILLAGE := "village"
const LIGHTHOUSE := "lighthouse"
const FALLS := "falls"
const SHRINE := "shrine"
const GLADE := "glade"
const GROVE := "grove"

static var _cache: Dictionary = {}  # Vector4i(version, seed, qx, qz) -> Dictionary
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]


## The square column x, z is in.
static func square_of(x: int, z: int) -> Vector2i:
	return Vector2i(floori(float(x) / QUARTER), floori(float(z) / QUARTER))


static func place_at(world_seed: int, x: int, z: int) -> Dictionary:
	return place_in(world_seed, square_of(x, z))


## The place in square `q`, or {} (none before version 6).
static func place_in(world_seed: int, q: Vector2i) -> Dictionary:
	if TerrainGenerator.version < 6:
		return {}
	var key := Vector4i(TerrainGenerator.version, world_seed, q.x, q.y)
	_mutex.lock()
	var cached: Variant = _cache.get(key)
	_mutex.unlock()
	if cached != null:
		return cached
	# (Two threads may both work one out; they get the same answer.)
	var made := _find(world_seed, q)
	_mutex.lock()
	_cache[key] = made
	_mutex.unlock()
	return made


## Every place whose middle is within `reach` blocks of `pos` (x, z), in a fixed order.
static func places_near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	var a := square_of(floori(pos.x - reach), floori(pos.y - reach))
	var b := square_of(floori(pos.x + reach), floori(pos.y + reach))
	for qz in range(a.y, b.y + 1):
		for qx in range(a.x, b.x + 1):
			var p := place_in(world_seed, Vector2i(qx, qz))
			if not p.is_empty() and pos.distance_to(Vector2(p.center)) <= reach:
				out.append(p)
	return out


## The place called `id`, or {} if there is none (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if not id.begins_with("q") or id.length() > 24:
		return {}
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var p := place_in(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return p if p.get("id", "") == id else {}


## True if `key` (a chest's, "<place>/<structure>/<marker>") could belong to a place out here.
static func is_place_key(key: String) -> bool:
	var id := key.get_slice("/", 0)
	if id == Coast.FIRST_CAVE or id == Grottoes.FIRST or key.length() <= 80 and Trails.is_id(id):  # (a trail, S6-4)
		return true
	if not (id.begins_with("q") or id.begins_with("s") or id.begins_with("h") or id.begins_with("g") or id.begins_with("m") or id.begins_with("c")) or key.length() > 80:  # (s: a sea cave, Coast; h: a city heart, Ruins; g: a grotto; m: a maze; c: a cave)
		return false
	var parts := id.substr(1).split("_")
	return parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int()


## The structures standing in the square column x, z is in.
static func structures_at(world_seed: int, x: int, z: int) -> Array:
	return place_at(world_seed, x, z).get("structures", [])


# --- Choosing -------------------------------------------------------------------------------------

static func _find(world_seed: int, q: Vector2i) -> Dictionary:
	var salt := world_seed ^ 0x5eed91ac
	var roll := TerrainGenerator.roll(salt, q.x, q.y)
	var village_first := roll < VILLAGE_CHANCE
	for i in TRIES:
		var span := QUARTER - 2 * MARGIN
		var c := Vector2i(q.x * QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 1), q.x, q.y) * span),
			q.y * QUARTER + MARGIN + int(TerrainGenerator.roll(salt ^ (i * 7919 + 2), q.y, q.x) * span))
		if Vector2(c).length() < HOME:
			continue
		var biome := TerrainGenerator.biome_at(world_seed, c.x, c.y)
		if Lightspire.shore(world_seed, c.x, c.y) < 60.0 and TerrainGenerator.version >= 14 or biome in ["lightspire", "hoarfell", "sandhallow"] or not Ruins.hearts_near(world_seed, Vector2(c), 48.0).is_empty():
			continue
		var found := {}
		if village_first and TerrainGenerator.version >= 8:
			found = _village(world_seed, c, biome)
			if found.is_empty() and (i < 10 or biome == "highlands" and i < 18):
				continue  # (a village first, if anywhere here holds one)
		elif village_first and i < 8 and _level(world_seed, c, VILLAGE_RADIUS, 6):
			found = {"kind": VILLAGE}
		if found.is_empty():
			match biome:
				"coast":
					if roll > 1.0 - LIGHTHOUSE_CHANCE:
						found = _lighthouse(world_seed, c)
				"highlands":
					found = _falls(world_seed, c)
					if found.is_empty() and i >= floori(TRIES / 3.0):
						found = _shrine(world_seed, c)
				"ruinwood":
					pass  # its landmarks are the city hearts (Ruins)
				_:
					found = _woods(world_seed, c)
					if found.is_empty() and i == TRIES - 1 and _level(world_seed, c, VILLAGE_RADIUS, 6):
						found = {"kind": VILLAGE} if TerrainGenerator.version < 8 else _village(world_seed, c, biome)
		if found.is_empty():
			continue
		found.merge({"id": "q%d_%d" % [q.x, q.y], "biome": biome, "center": c, "built": not found.kind in [VILLAGE, LIGHTHOUSE] or found.has("floor"),
			"name_key": "", "radius": 18.0, "structures": []})
		_finish(world_seed, found)
		return found
	return {}


## Version 8: a village's spot: dry ground away from cliffs, caves and the old squares, that can be levelled.
static func _village(world_seed: int, c: Vector2i, biome: String) -> Dictionary:
	var most := VILLAGE_ROUGH
	if biome == "highlands":
		most = VILLAGE_ROUGH_HIGHLANDS
	elif biome == "coast":
		most = VILLAGE_ROUGH_COAST
	if not _level(world_seed, c, VILLAGE_RADIUS, most):
		return {}
	var heights: Array[int] = []
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var h := _ground(world_seed, c.x + dx * 11, c.y + dz * 11)
			if h <= TerrainGenerator.SEA_LEVEL + 1:
				return {}  # a river runs through
			heights.append(h)
	heights.sort()
	if heights[-1] - heights[0] > most + 2 or heights[12] >= TerrainGenerator.TREELINE:
		return {}
	if not Ruins.hearts_near(world_seed, Vector2(c), 62.0).is_empty() or not Grottoes.near(world_seed, Vector2(c), 50.0).is_empty() \
			or not Coast.caves_near(world_seed, Vector2(c), 60.0).is_empty():
		return {}
	return {"kind": VILLAGE, "floor": heights[12]}


static func _ground(world_seed: int, x: int, z: int) -> int:
	return TerrainGenerator._ground_before_falls(world_seed, x, z)


## True if the ground within `radius` of `c` is dry and varies by at most `most`.
static func _level(world_seed: int, c: Vector2i, radius: int, most: int) -> bool:
	var lo := 1 << 30
	var hi := -(1 << 30)
	for dz: int in [-radius, 0, radius]:
		for dx: int in [-radius, 0, radius]:
			if TerrainGenerator.out_to_sea(world_seed, c.x + dx, c.y + dz) > -6.0:
				return false
			var h := _ground(world_seed, c.x + dx, c.y + dz)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	return lo > TerrainGenerator.SEA_LEVEL + 1 and hi - lo <= most


## A headland: a few steps back from the sea.
static func _lighthouse(world_seed: int, c: Vector2i) -> Dictionary:
	var s := TerrainGenerator.out_to_sea(world_seed, c.x, c.y)
	if s <= -26.0 or s >= -8.0:
		return {}
	if TerrainGenerator.version < 7:
		return {"kind": LIGHTHOUSE}
	var y := StructurePlacer.lighthouse_floor(world_seed, c)
	var one := StructurePlacer.first_lighthouse(world_seed)
	if y < 0 or one != Vector3i.ZERO and Vector2(one.x, one.z).distance_to(c) < 200.0:
		return {}
	return {"kind": LIGHTHOUSE, "floor": y}


## A waterfall where the mountain drops away enough for the cliff and for its ravine to run out onto
## open ground.
static func _falls(world_seed: int, c: Vector2i) -> Dictionary:
	var top := _ground(world_seed, c.x, c.y)
	var bottom := top - TerrainGenerator.FALL_DROP
	if bottom < TerrainGenerator.SEA_LEVEL + 18:
		return {}
	for dir: Vector2i in SIDES:
		var foot := c + dir * TerrainGenerator.FALL_GULLY
		if _ground(world_seed, foot.x, foot.y) > bottom - 8 or not Ruins.hearts_near(world_seed, Vector2(foot), 40.0).is_empty():
			continue
		var back := c - dir * TerrainGenerator.FALL_STREAM
		if absi(_ground(world_seed, back.x, back.y) - top) > 8:
			continue  # the stream needs somewhere to come from
		return {"kind": FALLS, "falls": {"lip": c, "dir": dir, "across": Vector2i(-dir.y, dir.x), "top": top, "bottom": bottom}}
	return {}


## A shrine on a ledge with a view (as the first one).
static func _shrine(world_seed: int, c: Vector2i) -> Dictionary:
	var s := StructurePlacer.structure(StructurePlacer.SHRINE)
	if s == null:
		return {}
	var o := c - Vector2i(s.size.x, s.size.z) / 2
	var lo := 1 << 30
	var hi := -(1 << 30)
	for z in range(o.y, o.y + s.size.z):
		for x in range(o.x, o.x + s.size.x):
			var h := _ground(world_seed, x, z)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	var floor_y := floori((lo + hi) / 2.0)
	if hi - lo > StructurePlacer.SHRINE_ROUGHNESS or floor_y > TerrainGenerator.SNOW_LINE - StructurePlacer.SHRINE_BELOW_SNOW:
		return {}
	var low := floor_y
	for k in 8:
		var v := Vector2(c) + Vector2.from_angle(TAU * k / 8.0) * StructurePlacer.SHRINE_VIEW_REACH
		low = mini(low, _ground(world_seed, roundi(v.x), roundi(v.y)))
	if floor_y - low < StructurePlacer.SHRINE_DROP:
		return {}
	return {"kind": SHRINE, "origin": Vector3i(o.x, floor_y + 1, o.y)}


## The meadow and the grove: an enchanted grove at the woods' edge, or the heart of an Ancient Grove.
static func _woods(world_seed: int, c: Vector2i) -> Dictionary:
	var w := TerrainGenerator.grove_weight(world_seed, c.x, c.y)
	if w > 0.92:
		return {"kind": GROVE}
	if w < 0.2 or w > 0.65 or TerrainGenerator.highland_weight(world_seed, c.x, c.y) > 0.0:
		return {}
	return {"kind": GLADE} if _level(world_seed, c, int(Glades.RING) + 2, 4) and _level(world_seed, c, int(Glades.CLEARING), 2) else {}


## Fills in what a place of its kind needs.
static func _finish(world_seed: int, p: Dictionary) -> void:
	var c: Vector2i = p.center
	match p.kind:
		VILLAGE:
			var v := Villages.build(world_seed, p) if p.has("floor") else null
			if v != null:
				p.name_key = v.name_key
				p.radius = 14.0 + Landmarks.REACH
				p.structures = [_placement(p.id, "village", v, Vector3i(c.x - Villages.MID, p.floor, c.y - Villages.MID))]
		LIGHTHOUSE:
			var l := StructurePlacer.structure(StructurePlacer.LIGHTHOUSE) if p.has("floor") else null
			if l != null:
				p.name_key = l.name_key
				p.radius = l.size.x * 0.5 + Landmarks.REACH
				p.structures = [_placement(p.id, StructurePlacer.LIGHTHOUSE, l, StructurePlacer.lighthouse_origin(c, p.floor))]
		FALLS:
			p.name_key = "landmark.falls"
			p.radius = 6.0 + Landmarks.REACH
			var nook := StructurePlacer.structure(StructurePlacer.FALLS_NOOK)
			if nook != null:
				p.structures = [_placement(p.id, StructurePlacer.FALLS_NOOK, nook, TerrainGenerator.nook_origin(p.falls))]
		SHRINE:
			var s := StructurePlacer.structure(StructurePlacer.SHRINE)
			p.name_key = s.name_key
			p.radius = maxf(s.size.x, s.size.z) * 0.5 + Landmarks.REACH
			p.structures = [_placement(p.id, StructurePlacer.SHRINE, s, p.origin)]
		GLADE:
			p.name_key = "landmark.glade"
			p.radius = 8.0 + Landmarks.REACH
			var g := {"center": c, "y": _ground(world_seed, c.x, c.y), "key": p.id}
			g["trees"] = Glades.ring_trees(world_seed, g, true)
			p["glade"] = g
		GROVE:
			p.name_key = "landmark.grove"
			p.radius = 24.0 + Landmarks.REACH


## A structure of place `place_id`. Its id is "<place>/<structure>", so its chests and notes have
## names of their own.
static func _placement(place_id: String, id: String, s: Structure, origin: Vector3i) -> StructurePlacer.Placement:
	return StructurePlacer._placement("%s/%s" % [place_id, id], s, origin)
