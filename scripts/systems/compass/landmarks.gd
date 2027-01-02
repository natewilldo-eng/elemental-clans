class_name Landmarks
extends RefCounted
## The places the compass bar (S4-14) can show once a player has found them: the watchtower, the
## ruined library, the old stone bridge, the overlook shrine, the Ancient Grove, the waterfall and the
## enchanted groves. All from the seed (pure functions), so every peer has the same list. The nook
## behind the falls is left out: it is a secret.
##
##   for l: Dictionary in Landmarks.all(seed):  # {id, name_key, center: Vector2, radius: float}
##   Landmarks.reached(list, player_position, already_found)  -> ids newly reached
##   Landmarks.around(seed, player_position)              -> landmarks of the wider world near there (v6)
##   Landmarks.find(seed, list, id)                       -> the landmark `id`, near spawn or far away

## How close (blocks, across the ground) counts as reaching a place, beyond its own size.
const REACH := 10.0

static var _cache: Dictionary = {}  # Vector2i(version, seed) -> Array
static var _mutex := Mutex.new()


## Every landmark near spawn (before terrain version 6: every one there is), in a fixed order: [{id: String, name_key: String (data/strings.json),
## center: Vector2 (x, z), radius: float}].
static func all(world_seed: int) -> Array:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var cached: Variant = _cache.get(key)
	_mutex.unlock()
	if cached != null:
		return cached
	var out: Array = []
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if p.id == StructurePlacer.FALLS_NOOK:
			continue
		var c := p.center()
		out.append({"id": p.id, "name_key": p.structure.name_key, "center": Vector2(c.x, c.z),
			"radius": maxf(p.structure.size.x, p.structure.size.z) * 0.5 + REACH})
	if TerrainGenerator.version >= 4:
		out.append({"id": "grove", "name_key": "landmark.grove", "center": TerrainGenerator.first_grove_center(world_seed),
			"radius": 24.0 + REACH})
	var falls := TerrainGenerator.waterfalls(world_seed)
	for i in falls.size():
		var lip: Vector2i = falls[i].lip
		out.append({"id": "falls" if i == 0 else "falls_%d" % i, "name_key": "landmark.falls",
			"center": Vector2(lip.x + 0.5, lip.y + 0.5), "radius": 6.0 + REACH})
	for g: Dictionary in Glades.glades(world_seed):
		var gc: Vector2i = g.center
		out.append({"id": "glade/" + str(g.key), "name_key": "landmark.glade", "center": Vector2(gc.x + 0.5, gc.y + 0.5),
			"radius": 8.0 + REACH})
	if TerrainGenerator.version >= 14:
		out.append({"id": "lightspire", "name_key": "biome.lightspire", "center": Lightspire.center(world_seed), "radius": Lightspire.RADIUS + 20.0})
	if StormIsles.exists():
		out.append({"id": "storm", "name_key": "biome.storm", "center": Vector2(StormIsles.isles(world_seed)[StormIsles.LANDING].at), "radius": 60.0, "above": StormIsles.LEVEL - 10.0})
	if Bellhaven.exists():
		out.append({"id": "bellhaven", "name_key": "biome.bellhaven", "center": Vector2(Bellhaven.middle(world_seed) + Bellhaven.CHAIN), "radius": 30.0})
	if Hoarfell.exists():
		out.append({"id": "hoarfell", "name_key": "biome.hoarfell", "center": Hoarfell.center(world_seed), "radius": Hoarfell.REACH + 15.0})
	if Sandhallow.exists():
		out.append({"id": "sandhallow", "name_key": "biome.sandhallow", "center": Sandhallow.center(world_seed), "radius": Sandhallow.REACH + 10.0})
	_mutex.lock()
	_cache[key] = out
	_mutex.unlock()
	return out


## The landmark with `id` in `list`, or {} if none.
static func by_id(list: Array, id: String) -> Dictionary:
	for l: Dictionary in list:
		if l.id == id:
			return l
	return {}


## S5-2: the landmarks of the wider world (Regions) within reach of `pos`, as all() gives them.
static func around(world_seed: int, pos: Vector3) -> Array:
	var out: Array = []
	for w in DeepWays.near(world_seed, Vector2(pos.x, pos.z), 40.0):
		out.append(_of_place(w))
	if pos.y < Underhaven.FROM:
		for h in DeepHolds.near(world_seed, Vector2(pos.x, pos.z), 40.0):
			out.append(_of_place(h))
		return out
	if TerrainGenerator.version >= 6:
		for p: Dictionary in Regions.places_near(world_seed, Vector2(pos.x, pos.z), 40.0):
			if p.built:
				out.append(_of_place(p))
		for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(pos.x, pos.z), 40.0):
			out.append(_of_place(h))
		var under := Catacombs.at(world_seed, pos)
		if not under.is_empty():
			out.append(_of_place(under))
		for g: Dictionary in Grottoes.near(world_seed, Vector2(pos.x, pos.z), 40.0):
			out.append(_of_place(g))
		for m: Dictionary in Mazes.near(world_seed, Vector2(pos.x, pos.z), 40.0):
			out.append(_of_place(m))
		var cave := Caves.at(world_seed, pos)
		if not cave.is_empty():
			out.append(_of_place(cave))
	return out


## The landmark with `id`: in `list` (all()), or a place of the wider world; {} if there is none.
static func find(world_seed: int, list: Array, id: String) -> Dictionary:
	var l := by_id(list, id)
	if not l.is_empty():
		return l
	return far(world_seed, id)


## The place of the wider world with `id` (Regions, or a city heart: Ruins) as a landmark, or {}.
static func far(world_seed: int, id: String) -> Dictionary:
	var p := Regions.by_id(world_seed, id)
	if p.is_empty():
		p = Ruins.heart_by_id(world_seed, id)
	if p.is_empty():
		p = Grottoes.by_id(world_seed, id)
	if p.is_empty():
		p = Catacombs.by_id(world_seed, id)
	if p.is_empty():
		p = Mazes.by_id(world_seed, id)
	if p.is_empty():
		p = Caves.by_id(world_seed, id)
	if p.is_empty():
		p = DeepWays.by_id(world_seed, id)
	if p.is_empty():
		p = DeepHolds.by_id(world_seed, id)
	return _of_place(p) if not p.is_empty() and p.built else {}


static func _of_place(p: Dictionary) -> Dictionary:
	var l := {"id": p.id, "name_key": p.name_key, "center": Vector2(p.center) + Vector2(0.5, 0.5), "radius": p.radius}
	if p.get("kind", "") == Regions.VILLAGE:
		l["village"] = [p.center, p.biome]
	if p.has("foot"):  # (S28-1: found from above and from below)
		l["radius"] = 13.0
		l["under"] = true
	if p.has("below"):
		l["below"] = p.below  # (a grotto: found from inside, not from the cliff over it)
	return l


## What to call landmark `l`: a village by its own name (S5-12).
static func name_of(world_seed: int, l: Dictionary) -> String:
	return VillagePeople.village_name(world_seed, l.village[0], l.village[1]) if l.has("village") else Strings.t(l.name_key)


## The ids of the landmarks in `list` that `pos` is within reach of and that are not in `found`
## (id -> true), in list order.
static func reached(list: Array, pos: Vector3, found: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var at := Vector2(pos.x, pos.z)
	for l: Dictionary in list:
		if pos.y < Underhaven.FROM and not l.has("under"):
			continue  # (what lies above somebody in Underhaven)
		if not found.has(l.id) and at.distance_to(l.center) <= float(l.radius) and pos.y < float(l.get("below", INF)) and pos.y > float(l.get("above", -INF)):
			out.append(l.id)
	return out
