class_name SilentValley
extends RefCounted
## S10-1: the valley of "The Last Small Light" (docs/FIRST_REGION.md): the land round one old city, where grey mist lies by
## day too and nothing makes a sound, until its small lamps are lit again. Pure functions: which city it is (one that nobody
## has found or built near), where its lamps, Orsa's cottage and the ribbons stand, and how grey it is anywhere.
##
##   SilentValley.choose(seed, changed, found)  -> the id of the city ("" if there is none)
##   SilentValley.plan(seed, city id)           -> {} or {id, center: Vector2, doorstep, lane: Placement, posts: Array[Vector3i], face}
##
## The land's shape never changes: the host adds the cottage and the lamps as world edits (StorySync), once.
## Both can take a second or more: ask on a worker thread.

const PATH := "res://data/story/valley.json"
const DOORSTEP := "story/doorstep"
const LANE := "story/lane"
## How far the silence reaches from the city's middle, and how softly it ends (blocks).
const RADIUS := 190.0
const EDGE := 14.0
## How far from a lamp that has been lit again the colour comes back.
const HEAL := 22.0
const HEAL_EDGE := 5.0
## How far from the start such a city lies, at least and at most, and from anything anybody built or any village.
const NEAREST := 340.0
const FARTHEST := 1300.0
const CLEAR := 230.0
const VILLAGE_CLEAR := 225.0
## The cottage stands this far from the city's middle; the ground under it may vary by this much.
static var COTTAGE_RINGS: Array[int] = [128, 118, 138, 108]
static var COTTAGE_TURNS: Array[int] = [0, 12, -12, 24, -24, 36, -36, 50, -50, 65, -65]
const ROUGH := 2
## The lane's first lamp: this far from the doorstep's, to one side of the gate.
static var LANE_RINGS: Array[int] = [44, 40, 48]
static var LANE_TURNS: Array[int] = [65, -65, 50, -50, 80, -80, 35, -35, 95, -95]
const POST_STEP := 12.0
## A post may stand this far to the side of the straight way.
static var ASIDE: Array[int] = [0, 3, -3, 6, -6, 9, -9]

## S11-4: the lamps beyond the lane, in the order they are given their places: first choice the way they stand round the valley
## (degrees from the way home), then how far from the city's middle; and no nearer to each other than this.
static var SITES: Array[String] = ["story/well", "story/hut", "story/bridge", "story/pillar", "story/bower"]
static var SITE_TURNS: Array[int] = [75, -75, 125, -125, 180, 50, -50, 100, -100, 150, -150, 62, -62, 88, -88, 112, -112, 138, -138, 165, -165]
static var SITE_RINGS: Array[int] = [128, 112, 144, 98, 156, 120, 136, 105, 150, 164]
const SITES_APART := 46.0
## How much further the colour reaches round every lamp for each other one that burns.
const HEAL_MORE := 4.0

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("SilentValley: cannot read %s" % PATH)
	return _data


## The city whose land falls silent: the nearest that nobody has found (`found`: ids of landmarks -> anything) or changed a
## block near (`changed`: Array of Vector3i), with halls under it and room for all there is to be. `stop.now` true: give up.
static func choose(world_seed: int, changed: Array, found: Dictionary, stop: Dictionary = {}) -> String:
	var cities: Array = Ruins.hearts_near(world_seed, Vector2.ZERO, FARTHEST)
	cities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.center as Vector2i).length_squared() < (b.center as Vector2i).length_squared())
	for h: Dictionary in cities:
		if stop.get("now", false):
			return ""
		var c := Vector2(h.center as Vector2i)
		if c.length() < NEAREST or found.has(h.id) or not _is_free(world_seed, c, changed):
			continue
		if Catacombs.near(world_seed, c, 1.0).is_empty() or plan(world_seed, h.id).is_empty():
			continue
		return h.id
	return ""


static func _is_free(world_seed: int, c: Vector2, changed: Array) -> bool:
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if Vector2(p.center().x, p.center().z).distance_to(c) < RADIUS + 20.0:
			return false
	for place: Dictionary in Regions.places_near(world_seed, c, VILLAGE_CLEAR):
		if place.kind == Regions.VILLAGE:
			return false
	for cell: Vector3i in changed:
		if Vector2(cell.x, cell.z).distance_to(c) < CLEAR:
			return false
	return true


## Where everything stands round the city called `id`, or {} if it has no room (ids come from saves and the network).
static func plan(world_seed: int, id: String) -> Dictionary:
	var h := Ruins.heart_by_id(world_seed, id)
	if h.is_empty():
		return {}
	var c := Vector2(h.center as Vector2i)
	var home := (-c).normalized()
	for ring in COTTAGE_RINGS:
		for turn in COTTAGE_TURNS:
			var out := home.rotated(deg_to_rad(turn))
			var out_x := absf(out.x) > absf(out.y)
			var face := Vector2i(int(signf(out.x)), 0) if out_x else Vector2i(0, int(signf(out.y)))
			var cottage := facing(StructurePlacer.structure("story/cottage"), face)
			var doorstep := _stand(world_seed, cottage, c + out * ring, DOORSTEP)
			if doorstep == null:
				continue
			var gate := Vector2(lamp_of(doorstep).x, lamp_of(doorstep).z)
			var posts := _posts(world_seed, c, gate + Vector2(face) * 7.0, out)
			if posts.is_empty():
				continue
			for far in LANE_RINGS:
				for aside in LANE_TURNS:
					var lane := _stand(world_seed, StructurePlacer.structure("story/lamp"), gate + Vector2(face).rotated(deg_to_rad(aside)) * far, LANE)
					if lane != null and absi(lane.origin.y - doorstep.origin.y) <= 6:
						return {"id": id, "center": c, "doorstep": doorstep, "lane": lane, "posts": posts, "face": face}
	return {}


## S11-4: where the other lamps stand in the valley of `p` (plan()): id -> Placement, as many as find room. Slow, as plan() is.
static func sites(world_seed: int, p: Dictionary, stop: Dictionary = {}) -> Dictionary:
	var out := {}
	if p.is_empty():
		return out
	var c: Vector2 = p.center
	var home := (-c).normalized()
	var taken: Array[Vector2] = []
	for near: StructurePlacer.Placement in [p.doorstep, p.lane]:
		taken.append(Vector2(lamp_of(near).x, lamp_of(near).z))
	for post: Vector3i in p.posts:
		taken.append(Vector2(post.x, post.z))
	for i in SITES.size():
		var s := StructurePlacer.structure(SITES[i])
		for k in SITE_RINGS.size() * SITE_TURNS.size():
			if stop.get("now", false) or out.has(SITES[i]):
				break
			var turn := SITE_TURNS[(k % SITE_TURNS.size() + i) % SITE_TURNS.size()]
			var at := c + home.rotated(deg_to_rad(turn)) * SITE_RINGS[floori(k / float(SITE_TURNS.size()))]
			if taken.any(func(t: Vector2) -> bool: return t.distance_to(at) < SITES_APART):
				continue
			var stands := _stand(world_seed, s, at, SITES[i])
			if stands != null:
				out[SITES[i]] = stands
				taken.append(at)
	return out


## How far the colour reaches round each lamp when `lamps` of them burn.
static func heal(lamps: int) -> float:
	return HEAL + HEAL_MORE * maxi(0, lamps - 1)


## S11-4: how many blocks the task of site `p` still wants cleared or filled. `block_at`: Callable(Vector3i) -> int.
static func task_left(p: StructurePlacer.Placement, block_at: Callable) -> int:
	var left := 0
	for m in p.structure.markers_of("task"):
		for c: Array in m.get("clear", []):
			left += 0 if BlockLibrary.walk_through(int(block_at.call(p.to_world(Vector3i(int(c[0]), int(c[1]), int(c[2])))))) else 1
		for c: Array in m.get("fill", []):
			left += 1 if BlockLibrary.walk_through(int(block_at.call(p.to_world(Vector3i(int(c[0]), int(c[1]), int(c[2])))))) else 0
	return left


## `s` (made with its open side to +z) turned so that it faces `way`.
static func facing(s: Structure, way: Vector2i) -> Structure:
	if way == Vector2i(1, 0):
		return s.turned()
	if way == Vector2i(-1, 0):
		return s.turned().mirrored()
	if way == Vector2i(0, -1):
		return s.turned().mirrored().turned()
	return s


## `s` with its middle at `at`, level with the ground, or null where that is wet, steep, or taken.
static func _stand(world_seed: int, s: Structure, at: Vector2, id: String) -> StructurePlacer.Placement:
	var o := Vector2i(floori(at.x - s.size.x * 0.5), floori(at.y - s.size.z * 0.5))
	var lo := 1 << 30
	var hi := -(1 << 30)
	for z in range(o.y - 1, o.y + s.size.z + 1):
		for x in range(o.x - 1, o.x + s.size.x + 1):
			var g := TerrainGenerator.height_at(world_seed, x, z)
			lo = mini(lo, g)
			hi = maxi(hi, g)
			if hi - lo > ROUGH or g <= TerrainGenerator.SEA_LEVEL or TerrainGenerator.is_wet(world_seed, x, z):
				return null
	var mid := Vector2(o) + Vector2(s.size.x, s.size.z) * 0.5
	if not Mazes.near(world_seed, mid, 40.0).is_empty() or not Caves.near(world_seed, mid, 45.0).is_empty() or not DeepWays.near(world_seed, mid, 45.0).is_empty():
		return null
	for place: Dictionary in Regions.places_near(world_seed, mid, 60.0):
		return null
	if TerrainGenerator.biome_at(world_seed, floori(mid.x), floori(mid.y)) in ["ruinwood", "coast"]:
		return null
	return StructurePlacer._placement(id, s, Vector3i(o.x, roundi((lo + hi) * 0.5), o.y))


## The ribboned posts from just outside the silence to the gate: the cell each stands in, the furthest from the gate first.
static func _posts(world_seed: int, center: Vector2, gate: Vector2, out: Vector2) -> Array[Vector3i]:
	var found: Array[Vector3i] = []
	var at := gate + out * 6.0
	var side := out.orthogonal()
	while true:
		var cell: Variant = null
		for aside in ASIDE:
			var p := at + side * aside
			var x := floori(p.x)
			var z := floori(p.y)
			var g := TerrainGenerator.height_at(world_seed, x, z)
			if g > TerrainGenerator.SEA_LEVEL and not TerrainGenerator.is_wet(world_seed, x, z):
				cell = Vector3i(x, g + 1, z)
				break
		if cell == null:
			return []
		found.push_front(cell)
		if at.distance_to(center) > RADIUS + 4.0:
			return found
		at += out * POST_STEP
	return found


## The cell the lamp of `p` stands in.
static func lamp_of(p: StructurePlacer.Placement) -> Vector3i:
	return p.to_world(p.structure.markers_of("lamp")[0].pos)


## 1 inside the silence, 0 outside, softly between.
static func inside(at: Vector2, center: Vector2) -> float:
	return 1.0 - smoothstep(RADIUS - EDGE, RADIUS, at.distance_to(center))


## How grey it is at `at`: as inside(), but not round the lamps that burn again (`healed`: Array of Vector3: x, z and how
## far the colour has come back).
static func grey_at(at: Vector2, center: Vector2, healed: Array) -> float:
	var g := inside(at, center)
	for h: Vector3 in healed:
		if g <= 0.0:
			break
		g *= smoothstep(h.z - HEAL_EDGE, h.z, at.distance_to(Vector2(h.x, h.y))) if h.z > 0.0 else 1.0
	return g
