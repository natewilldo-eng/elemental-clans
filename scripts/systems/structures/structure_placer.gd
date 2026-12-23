class_name StructurePlacer
extends RefCounted
## Where a world's structures stand. Deterministic: the same seed always gives the same places, on
## every PC, so every player sees the ruin in the same spot and none of it is stored as edits.
## TerrainGenerator asks this class about every column.
##
## A world has the watchtower, on the first fairly flat site found on rings
## around the spawn meadow, close enough to see from spawn. Its site is flattened to one ground level
## (TerrainGenerator does that), and no generated tree grows within TREE_MARGIN blocks of it.
## Terrain version 5 adds the nook behind each waterfall and three landmarks (S4-11): the ruined
## library at the meadow's edge with the grove, the old stone bridge over a river (an overlay: it
## stands over the water, turned to cross it) and the overlook shrine on a Highland ledge.
##
## Changing placement or a structure's data changes generated worlds: treat it as a terrain change
## (TerrainGenerator, VERSIONS): bump TerrainGenerator.VERSION and keep older versions placing exactly
## as before. Placements are cached per seed and terrain version.

const WATCHTOWER := "watchtower"
## The nook behind a waterfall (terrain version 5, TerrainGenerator.waterfalls).
const FALLS_NOOK := "falls_nook"
## S4-11 landmarks (terrain version 5): a ruined library where the meadow meets the grove, an old stone
## bridge over a river (fallen in the middle, for players to finish) and a shrine on a Highland ledge.
const LIBRARY := "library"
const BRIDGE_RUIN := "bridge_ruin"
## The same bridge, longer: tried only where no river near spawn is narrow enough for the first.
const BRIDGE_RUIN_LONG := "bridge_ruin_long"
const SHRINE := "shrine"
## S5-11 (terrain version 7): the lighthouse ruin. One stands by the first sea; Regions has the others.
const LIGHTHOUSE := "lighthouse"
## Its lowest layers are a footing set this deep, and its ground may vary by at most this much.
const LIGHTHOUSE_FOOTING := 3
const LIGHTHOUSE_ROUGH := 2
## How far from spawn the library may stand (tried nearest first, LANDMARK_ANGLES directions each).
static var LIBRARY_RINGS: Array[int] = [100, 115, 130, 145, 160]
const LANDMARK_ANGLES := 24
## How far from spawn the bridge may stand, and the step between the rings tried.
const BRIDGE_NEAREST := 90
const BRIDGE_FARTHEST := 400
const BRIDGE_STEP := 4
## Landmarks' middles stand at least this far apart.
const LANDMARK_GAP := 50.0
## The shrine's ledge: at least this far above the ground SHRINE_VIEW_REACH blocks away, and its top
## below the snow (a climb, not a mountaineering trip).
const SHRINE_DROP := 8
const SHRINE_VIEW_REACH := 12
const SHRINE_BELOW_SNOW := 4
## How uneven the shrine's ground may be: its floor is cut in halfway between the highest and lowest.
const SHRINE_ROUGHNESS := 8
## Distances from the world origin tried, nearest first.
static var RINGS: Array[int] = [34, 40, 46, 52]
## The ground across a site may vary by at most this much before it is flattened.
const MAX_ROUGHNESS := 2
const TREE_MARGIN := 3


## One structure in one world.
class Placement:
	extends RefCounted
	var id: String
	var structure: Structure
	## World position of the structure's local (0, 0, 0): its floor layer, one block above the
	## flattened ground.
	var origin: Vector3i

	## True if column x, z is inside the structure's site, grown by `margin` blocks.
	func covers(x: int, z: int, margin: int = 0) -> bool:
		return x >= origin.x - margin and x < origin.x + structure.size.x + margin \
			and z >= origin.z - margin and z < origin.z + structure.size.z + margin

	## World position of a local position (a marker's pos, say).
	func to_world(local: Vector3i) -> Vector3i:
		return origin + local

	## The middle of the site at floor level, in world space.
	func center() -> Vector3:
		return Vector3(origin) + Vector3(structure.size.x, 0, structure.size.z) * 0.5


static var _placements: Dictionary = {}  # terrain version -> {seed -> Array[Placement]}
static var _structures: Dictionary = {}  # id -> Structure
## Voxel Tools worker threads ask from several threads at once (see TerrainGenerator).
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var BRIDGES: Array[String] = [BRIDGE_RUIN, BRIDGE_RUIN_LONG]
static var THIRDS: Array[int] = [0, 1, 2]
static var BOTH_WAYS: Array[int] = [-1, 1]


## Every structure near spawn in the world made from `world_seed` (before version 6: every one there is).
## Those further out belong to Regions; at_column() and near() know about both.
static func placements(world_seed: int) -> Array:
	_mutex.lock()
	var by_seed: Dictionary = _placements.get_or_add(TerrainGenerator.version, {})
	var cached: Variant = by_seed.get(world_seed)
	if cached == null:
		cached = _place_all(world_seed)
		by_seed[world_seed] = cached
	_mutex.unlock()
	return cached


## The structure whose site holds column x, z, or null.
static func at_column(world_seed: int, x: int, z: int) -> Placement:
	for p: Placement in placements(world_seed):
		if p.covers(x, z):
			return p
	for p: Placement in Regions.structures_at(world_seed, x, z):  # v6: far from spawn
		if p.covers(x, z):
			return p
	return null


## True if column x, z is within `margin` blocks of a structure's site.
static func near(world_seed: int, x: int, z: int, margin: int) -> bool:
	for p: Placement in placements(world_seed):
		if p.covers(x, z, margin):
			return true
	for p: Placement in Regions.structures_at(world_seed, x, z):
		if p.covers(x, z, margin):
			return true
	return false


## The structure `id` (loaded once). Null if its data is unusable.
static func structure(id: String) -> Structure:
	_mutex.lock()
	var s: Variant = _structures.get(id)
	if s == null:
		s = Structure.load_id(id, ItemRegistry.load_file())
		_structures[id] = s
	_mutex.unlock()
	return s


static func _place_all(world_seed: int) -> Array:
	var out: Array = []
	var tower := structure(WATCHTOWER)  # (re-entrant lock: Godot's Mutex allows it)
	if tower == null:
		return out
	var p := Placement.new()
	p.id = WATCHTOWER
	p.structure = tower
	p.origin = _find_site(world_seed, tower.size)
	out.append(p)
	var nook := structure(FALLS_NOOK)
	if nook != null:
		for f: Dictionary in TerrainGenerator.waterfalls(world_seed):  # (none before version 5)
			var n := Placement.new()
			n.id = FALLS_NOOK
			n.structure = nook
			n.origin = TerrainGenerator.nook_origin(f)
			out.append(n)
	if TerrainGenerator.version >= 5:
		_add_landmarks(world_seed, out)
	return out


## The first site on RINGS (8 directions each, starting from a direction the seed picks) whose ground
## varies by at most MAX_ROUGHNESS; otherwise the smoothest one tried. Returns the structure origin.
static func _find_site(world_seed: int, size: Vector3i) -> Vector3i:
	var dirs: Array[Vector2i] = [Vector2i(10, 0), Vector2i(7, 7), Vector2i(0, 10), Vector2i(-7, 7),
		Vector2i(-10, 0), Vector2i(-7, -7), Vector2i(0, -10), Vector2i(7, -7)]
	var start := floori(TerrainGenerator.roll(world_seed, 4242, 17) * 8.0) % 8
	var best := Vector3i.ZERO
	var best_rough := 1 << 30
	for r in RINGS:
		for k in range(8):
			var d := dirs[(start + k) % 8]
			# Integer maths only: the same site on every PC.
			var cx := floori(d.x * r / 10.0)
			var cz := floori(d.y * r / 10.0)
			var ox := cx - floori(size.x / 2.0)
			var oz := cz - floori(size.z / 2.0)
			var lo := 1 << 30
			var hi := -(1 << 30)
			for z in range(oz, oz + size.z):
				for x in range(ox, ox + size.x):
					var h := TerrainGenerator.height_before_paths(world_seed, x, z)  # (paths are worked out from the sites)
					lo = mini(lo, h)
					hi = maxi(hi, h)
			var site := Vector3i(ox, hi + 1, oz)
			if hi - lo <= MAX_ROUGHNESS:
				return site
			if hi - lo < best_rough:
				best_rough = hi - lo
				best = site
	return best


# --- S4-11 landmarks -----------------------------------------------------------------------------
# Worked out only from the ground before paths (TerrainGenerator.height_before_paths) and noise: the
# paths are planned from these places, so nothing here may ask about paths, glades or wet ground.

static func _add_landmarks(world_seed: int, out: Array) -> void:
	var library := structure(LIBRARY)
	if library != null:
		var at: Variant = _library_site(world_seed, library.size, out)
		if at != null:
			out.append(_placement(LIBRARY, library, at))
	for id: String in BRIDGES:
		var bridge := structure(id)
		var b := _bridge_site(world_seed, bridge, out) if bridge != null else {}
		if not b.is_empty():
			out.append(_placement(BRIDGE_RUIN, b.structure, b.origin))  # (the same landmark either way)
			break
	var shrine := structure(SHRINE)
	if shrine != null:
		var at: Variant = _shrine_site(world_seed, shrine.size, out)
		if at != null:
			out.append(_placement(SHRINE, shrine, at))
	var light := first_lighthouse(world_seed)
	var tower := structure(LIGHTHOUSE) if light != Vector3i.ZERO else null
	if tower != null:
		out.append(_placement(LIGHTHOUSE, tower, lighthouse_origin(Vector2i(light.x, light.z), light.y)))


## Level with what floor a lighthouse would stand with its middle at `c` (the highest ground under it), or
## -1 if the ground there is too uneven or low, or a cave runs under it.
static func lighthouse_floor(world_seed: int, c: Vector2i) -> int:
	var lo := 1 << 30
	var hi := -(1 << 30)
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			if dx * dx + dz * dz > 38:
				continue
			var h := Coast._solid(world_seed, c.x + dx, c.y + dz)  # (the finished ground asks for places like this one)
			lo = mini(lo, h)
			hi = maxi(hi, h)
			if hi - lo > LIGHTHOUSE_ROUGH or lo <= TerrainGenerator.SEA_LEVEL + 1:
				return -1
	for cave: Dictionary in Coast.caves_near(world_seed, Vector2(c), 44.0):
		if minf(Vector2(c).distance_to(cave.mouth), Vector2(c).distance_to(Vector2(cave.back))) < 16.0:
			return -1
	return hi if Grottoes.near(world_seed, Vector2(c), 24.0).is_empty() else -1


static func lighthouse_origin(c: Vector2i, floor_y: int) -> Vector3i:
	return Vector3i(c.x - 6, floor_y - LIGHTHOUSE_FOOTING + 1, c.y - 6)


static var _lighthouses: Dictionary = {}  # Vector2i(version, seed) -> Vector3i


## Where the lighthouse by the first sea has its middle (x, z) and its floor (y); ZERO before version 7 or if
## no headland there would hold one. On the high ground between the rocky shore and the cliffs if it can be.
static func first_lighthouse(world_seed: int) -> Vector3i:
	if TerrainGenerator.version < 7:
		return Vector3i.ZERO
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()
	var known: Variant = _lighthouses.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var made := Vector3i.ZERO
	var sea := TerrainGenerator.first_sea_center(world_seed)
	for i in 400:
		var turn := 0.24 + 0.02 * float((i / 4 + 1) / 2) * (1.0 if (i / 4) % 2 == 0 else -1.0)
		var on := Coast.first_shore(world_seed, turn)
		# (first_shore is only about where the shore is: walk to the waterline, then back onto the land.)
		var inland := (on - sea).normalized()
		for k in 6:
			on += inland * clampf(TerrainGenerator.out_to_sea(world_seed, roundi(on.x), roundi(on.y)), -12.0, 12.0)
		var c := Vector2i((on + inland * (10.0 + 4.0 * (i % 4))).round())
		var s := TerrainGenerator.out_to_sea(world_seed, c.x, c.y)
		if s > -8.0 or s < -30.0:
			continue
		var y := lighthouse_floor(world_seed, c)
		if y < 0 or i < 300 and y < TerrainGenerator.SEA_LEVEL + 7:
			continue
		made = Vector3i(c.x, y, c.y)
		break
	_mutex.lock()
	_lighthouses[key] = made
	_mutex.unlock()
	return made


static func _placement(id: String, s: Structure, origin: Vector3i) -> Placement:
	var p := Placement.new()
	p.id = id
	p.structure = s
	p.origin = origin
	return p


## True if a landmark's middle at `c` would stand within LANDMARK_GAP of a structure already placed.
static func _crowded(taken: Array, c: Vector2) -> bool:
	for p: Placement in taken:
		if Vector2(p.center().x, p.center().z).distance_to(c) < LANDMARK_GAP:
			return true
	return false


## [lowest, highest] ground over the box from `o` of `size` columns, grown by `margin`.
static func _ground_range(world_seed: int, o: Vector2i, size: Vector2i, margin: int = 0) -> Vector2i:
	var r := Vector2i(1 << 30, -(1 << 30))
	for z in range(o.y - margin, o.y + size.y + margin):
		for x in range(o.x - margin, o.x + size.x + margin):
			var h := TerrainGenerator.height_before_paths(world_seed, x, z)
			r = Vector2i(mini(r.x, h), maxi(r.y, h))
	return r


## The library: on LIBRARY_RINGS around spawn, on fairly level dry ground out of the Highlands and away
## from the first lake, as near the meadow's edge with the grove as can be found. Its origin, or null.
## Each spot is judged from a few samples first; only the best are then checked column by column.
static func _library_site(world_seed: int, size: Vector3i, taken: Array) -> Variant:
	var start := TerrainGenerator.roll(world_seed, 5150, 3) * TAU
	var lake := TerrainGenerator.first_lake_center(world_seed)
	var foot := Vector2i(size.x, size.z)
	var ranked: Array = []  # [score, origin column]
	for r in LIBRARY_RINGS:
		for k in LANDMARK_ANGLES:
			var a := start + TAU * k / LANDMARK_ANGLES
			var c := Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
			if _crowded(taken, Vector2(c)) or Vector2(c).distance_to(lake) < TerrainGenerator.FIRST_LAKE_RADIUS + 20.0:
				continue
			if TerrainGenerator.highland_weight(world_seed, c.x, c.y) > 0.1:
				continue
			var o := c - foot / 2
			var g := _sampled_range(world_seed, o - Vector2i(3, 3), foot + Vector2i(6, 6))
			if g.x <= TerrainGenerator.SEA_LEVEL + 1 or g.y - g.x > 4:
				continue
			ranked.append([(g.y - g.x) * 0.3 + absf(TerrainGenerator.grove_weight(world_seed, c.x, c.y) - 0.35) * 3.0 + r / 300.0, o])
	ranked.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for entry: Array in ranked:
		var o: Vector2i = entry[1]
		var g := _ground_range(world_seed, o, foot, 3)
		if g.x > TerrainGenerator.SEA_LEVEL + 1 and g.y - g.x <= 4:
			return Vector3i(o.x, _ground_range(world_seed, o, foot).y + 1, o.y)
	return null


## [lowest, highest] ground at nine points over the box from `o` of `size` columns (its corners, the
## middles of its sides and its middle): a quick first look.
static func _sampled_range(world_seed: int, o: Vector2i, size: Vector2i) -> Vector2i:
	var r := Vector2i(1 << 30, -(1 << 30))
	for fz: int in THIRDS:
		for fx: int in THIRDS:
			var x := o.x + (size.x - 1) * fx / 2
			var z := o.y + (size.y - 1) * fz / 2
			var h := TerrainGenerator.height_before_paths(world_seed, x, z)
			r = Vector2i(mini(r.x, h), maxi(r.y, h))
	return r


## The bridge ruin: the first river crossing found on rings around spawn where the river runs close to
## straight along x or z, is narrow enough for the bridge, and has low banks both ends. Returns
## {structure (turned to cross the river), origin}, or {} if no river is suitable.
static func _bridge_site(world_seed: int, bridge: Structure, taken: Array) -> Dictionary:
	var start := TerrainGenerator.roll(world_seed, 6160, 5) * TAU
	var lake := TerrainGenerator.first_lake_center(world_seed)
	var turned: Structure = null
	var r := BRIDGE_NEAREST
	while r <= BRIDGE_FARTHEST:
		var n := maxi(LANDMARK_ANGLES, r / 3)  # (about three blocks apart round the ring)
		for k in n:
			var a := start + TAU * k / n
			var c := Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
			if TerrainGenerator.height_before_paths(world_seed, c.x, c.y) >= TerrainGenerator.SEA_LEVEL:
				continue
			if Vector2(c).distance_to(lake) < TerrainGenerator.FIRST_LAKE_RADIUS + 15.0 or _crowded(taken, Vector2(c)) \
					or TerrainGenerator.highland_weight(world_seed, c.x, c.y) > 0.2 \
					or TerrainGenerator.coast_weight(world_seed, c.x, c.y) > 0.0 \
					or TerrainGenerator.ruinwood_weight(world_seed, c.x, c.y) > 0.0:
				continue
			var across := PathPlanner.river_normal(world_seed, Vector2(c))
			if maxf(absf(across.x), absf(across.y)) < 0.85:
				continue  # the river runs slantwise here
			var along_x := absf(across.x) >= absf(across.y)  # the river runs along z: cross along x
			var step := Vector2i(1, 0) if along_x else Vector2i(0, 1)
			var m: Variant = _river_middle(world_seed, c, step, bridge.size.x / 2)
			if m == null:
				continue  # too wide here
			c = m
			var half := bridge.size.x / 2
			var o := Vector2i(c.x - half, c.y - bridge.size.z / 2) if along_x else Vector2i(c.x - bridge.size.z / 2, c.y - half)
			if not _bridge_fits(world_seed, o, bridge.size, along_x):
				continue
			if not along_x and turned == null:
				turned = bridge.turned()
			return {"structure": bridge if along_x else turned,
				"origin": Vector3i(o.x, TerrainGenerator.SEA_LEVEL - 4, o.y)}
		r += BRIDGE_STEP
	return {}


## True if a bridge of `size` (running along x before turning) fits from column `o`: low banks under
## both ends, water under the whole of its fallen middle, and no hill in between.
static func _bridge_fits(world_seed: int, o: Vector2i, size: Vector3i, along_x: bool) -> bool:
	var sea := TerrainGenerator.SEA_LEVEL
	var middle := size.x / 2
	for w in size.z:
		for l in size.x:
			var p := o + (Vector2i(l, w) if along_x else Vector2i(w, l))
			var h := TerrainGenerator.height_before_paths(world_seed, p.x, p.y)
			if l <= 1 or l >= size.x - 2:
				if h > sea + 5 or (h < sea and (l == 0 or l == size.x - 1)):
					return false  # the ends stand on dry bank, not so high it buries the deck
			elif absi(l - middle) <= 1:
				if h >= sea:
					return false
			elif h > sea + 5:
				return false
	return true


## The middle of the river's water through `c` along `step` (from where the water starts to where it
## ends), or null if it is wider than the bridge can span (2 * most - 3, `most` being half its length).
static func _river_middle(world_seed: int, c: Vector2i, step: Vector2i, most: int) -> Variant:
	var ends: Array[int] = []
	for dir: int in BOTH_WAYS:
		var k := 0
		while TerrainGenerator.height_before_paths(world_seed, c.x + step.x * (k + dir), c.y + step.y * (k + dir)) < TerrainGenerator.SEA_LEVEL:
			k += dir
			if absi(k) > 2 * most - 3:
				return null
		ends.append(k)
	if ends[1] - ends[0] + 1 > 2 * most - 3:
		return null  # (the bridge's two blocks of bank each end, and a block to spare)
	return c + step * floori((ends[0] + ends[1]) / 2.0)


## The shrine: the best ledge in the first Highlands: even enough to cut a floor into, below the snow, with
## the ground falling away at least SHRINE_DROP somewhere SHRINE_VIEW_REACH out, and away from the
## waterfalls. The higher and the bigger the view, the better. Its origin, or null.
## Each spot is judged from a few samples first; only the best are then checked column by column.
static func _shrine_site(world_seed: int, size: Vector3i, taken: Array) -> Variant:
	var center := TerrainGenerator.first_highlands_center(world_seed)
	var reach := int(TerrainGenerator.FIRST_HIGHLANDS_RADIUS)
	var falls: Array = TerrainGenerator.waterfalls(world_seed)
	var foot := Vector2i(size.x, size.z)
	var ranked: Array = []  # [score, origin column]
	for dz in range(-reach, reach + 1, 6):
		for dx in range(-reach, reach + 1, 6):
			if Vector2(dx, dz).length() > reach:
				continue
			var c := Vector2i(roundi(center.x) + dx, roundi(center.y) + dz)
			if TerrainGenerator.highland_weight(world_seed, c.x, c.y) < 0.45 or _crowded(taken, Vector2(c)):
				continue
			var near_falls := false
			for f: Dictionary in falls:
				if Vector2(f.lip as Vector2i).distance_to(Vector2(c)) < 30.0:
					near_falls = true
			if near_falls:
				continue
			var o := c - foot / 2
			var score: Variant = _ledge_score(world_seed, c, _sampled_range(world_seed, o, foot))
			if score != null:
				ranked.append([score, o])
	ranked.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	for entry: Array in ranked:
		var o: Vector2i = entry[1]
		var g := _ground_range(world_seed, o, foot)
		if _ledge_score(world_seed, o + foot / 2, g) != null:
			return Vector3i(o.x, (g.x + g.y) / 2 + 1, o.y)
	return null


## How good a shrine ledge with ground range `g` (lowest, highest) around `c` is, or null if it is too
## uneven, too high or has no view. Its floor is cut in halfway between the lowest and highest ground.
static func _ledge_score(world_seed: int, c: Vector2i, g: Vector2i) -> Variant:
	var floor_y := (g.x + g.y) / 2  # a ledge: cut into the slope above, built up below
	if g.y - g.x > SHRINE_ROUGHNESS or floor_y > TerrainGenerator.SNOW_LINE - SHRINE_BELOW_SNOW:
		return null
	var low := floor_y
	for k in 8:
		var a := TAU * k / 8.0
		var v := c + Vector2i(roundi(cos(a) * SHRINE_VIEW_REACH), roundi(sin(a) * SHRINE_VIEW_REACH))
		low = mini(low, TerrainGenerator.height_before_paths(world_seed, v.x, v.y))
	if floor_y - low < SHRINE_DROP:
		return null
	return floor_y + (floor_y - low) * 0.5 - (g.y - g.x)
