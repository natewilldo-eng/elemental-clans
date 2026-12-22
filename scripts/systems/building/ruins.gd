class_name Ruins
extends RefCounted
## S5-4 (terrain version 6): the old cities under Ruinwood. Pure functions of the seed.
##
## Streets run along a grid of GRID blocks, STREET wide, wherever Ruinwood grows; some stretches are lost.
## Between them, each lot may hold one ruin piece: a hand-made structure from data/structures/ruinwood,
## mirrored or turned, with moss and vines grown over it. Its floor is level with the highest ground under
## it, and where the ground falls away below it stands on a foundation, so no piece floats or is buried.
## Each patch of Ruinwood has a city heart: a plaza at a crossing near its middle, on ground levelled for
## it (TerrainGenerator). A heart: {id: "h<i>_<j>", center: Vector2i, name_key, radius, built: true}.
##
## Hearts are chosen from the biome weights and rivers alone, never from the ground: the ground asks
## for them.

const DIR := "ruinwood/"
const GRID := 16
const STREET := 3
## Pieces, the common ones more than once.
# (Not const: see AROUND.)
static var PIECES: Array[String] = ["corner", "corner", "long_wall", "long_wall", "house", "house", "arch", "stairs", "tower", "columns", "garden", "court"]
const PIECE_CHANCE := 0.75
## A piece's ground may vary by at most this much.
const MOST_ROUGH := 2
const HEART := "ruinwood/heart"
## The ground is level this far from a heart's middle (along x and z), then eases back to the land.
const HEART_FLAT := 11
const HEART_EASE := 20
## Two hearts nearer than this in one stretch of Ruinwood: the lesser gives way.
const HEART_GAP := 130.0
## Hearts are looked for in squares of this many crossings.
const CELL := 4

static var _lots: Dictionary = {}  # Vector4i(version, seed, gx, gz) -> {} or {placement, plan}
static var _found: Dictionary = {}  # Vector4i(version, seed, cx, cz) -> Array of hearts
static var _peaks: Dictionary = {}
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var AROUND: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func _cached(cache: Dictionary, key: Vector4i) -> Variant:
	_mutex.lock()
	var v: Variant = cache.get(key)
	_mutex.unlock()
	return v


static func _keep(cache: Dictionary, key: Vector4i, value: Variant) -> Variant:
	_mutex.lock()
	cache[key] = value
	_mutex.unlock()
	return value


# --- City hearts ------------------------------------------------------------------------------------

## The crossing (i, j) in the world: the middle of its streets.
static func crossing(i: int, j: int) -> Vector2i:
	return Vector2i(i * GRID + 1, j * GRID + 1)


## How good a place crossing (i, j) is for a heart: 0 outside Ruinwood, by water, or where
## the square would not fit.
static func _score(world_seed: int, i: int, j: int) -> float:
	var c := crossing(i, j)
	var w := TerrainGenerator.ruinwood_weight(world_seed, c.x, c.y)
	if w < 0.5:
		return 0.0
	for d: Vector2i in AROUND:
		if TerrainGenerator.ruinwood_weight(world_seed, c.x + d.x * HEART_FLAT, c.y + d.y * HEART_FLAT) <= 0.25:
			return 0.0  # the whole square stands in Ruinwood
	var n := TerrainGenerator._noises_for(world_seed)
	var river := absf(n.rivers.get_noise_2d(c.x, c.y) - TerrainGenerator._river_value(world_seed, n))
	var dry := smoothstep(TerrainGenerator.RIVER_BED * 2.0, TerrainGenerator.RIVER_VALLEY * 1.2, river)
	dry *= 1.0 - smoothstep(0.3, 0.45, n.lakes.get_noise_2d(c.x, c.y))
	var first := maxf(0.0, 1.0 - Vector2(c).distance_to(TerrainGenerator.first_ruinwood_center(world_seed)) / 80.0)
	dry *= 1.0 - 0.9 * smoothstep(-Coast.INLAND - 24.0, -Coast.INLAND, TerrainGenerator.out_to_sea(world_seed, c.x, c.y))  # better away from the shore
	return w * dry * (1.0 + 0.8 * maxf(0.0, n.ruinwood.get_noise_2d(c.x, c.y)) + first)


## The crossings in square (cx, cz) that score higher than all eight around them: [[i, j, score], ...].
static func _peaks_in(world_seed: int, cx: int, cz: int) -> Array:
	var key := Vector4i(TerrainGenerator.version, world_seed, cx, cz)
	var known: Variant = _cached(_peaks, key)
	if known != null:
		return known
	var s := PackedFloat32Array()
	var any := false
	for j in range(-1, CELL + 1):
		for i in range(-1, CELL + 1):
			var v := _score(world_seed, cx * CELL + i, cz * CELL + j)
			any = any or v > 0.0
			s.append(v)
	var out: Array = []
	if any:
		var w := CELL + 2
		for j in range(1, CELL + 1):
			for i in range(1, CELL + 1):
				var v := s[j * w + i]
				var best := v > 0.0
				for at: int in [-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1]:
					var o := s[j * w + i + at]
					if o > v or (o == v and at < 0):
						best = false
				if best:
					out.append([cx * CELL + i - 1, cz * CELL + j - 1, v])
	return _keep(_peaks, key, out)


## The hearts whose crossing is in square (cx, cz).
static func _hearts_in(world_seed: int, cx: int, cz: int) -> Array:
	var key := Vector4i(TerrainGenerator.version, world_seed, cx, cz)
	var known: Variant = _cached(_found, key)
	if known != null:
		return known
	var out: Array = []
	for p: Array in _peaks_in(world_seed, cx, cz):
		var c := crossing(p[0], p[1])
		var stands := true
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				for q: Array in _peaks_in(world_seed, cx + dx, cz + dz):
					var o := crossing(q[0], q[1])
					var greater: bool = q[2] > p[2] or (q[2] == p[2] and (o.x < c.x or (o.x == c.x and o.y < c.y)))
					if greater and Vector2(o).distance_to(c) < HEART_GAP and _joined(world_seed, c, o):
						stands = false
		if stands:
			out.append({"id": "h%d_%d" % [p[0], p[1]], "center": c, "name_key": "landmark.city_heart", "radius": 10.0 + Landmarks.REACH, "built": true})
	return _keep(_found, key, out)


## True if the straight way from `a` to `b` stays in Ruinwood.
static func _joined(world_seed: int, a: Vector2i, b: Vector2i) -> bool:
	var steps := maxi(1, int(Vector2(a).distance_to(b) / 12.0))
	for i in range(1, steps):
		var p := Vector2(a).lerp(b, float(i) / steps)
		if TerrainGenerator.ruinwood_weight(world_seed, roundi(p.x), roundi(p.y)) <= 0.5:
			return false
	return true


## Every city heart whose middle is within `reach` blocks of `pos` (x, z). None before version 6.
static func hearts_near(world_seed: int, pos: Vector2, reach: float) -> Array:
	var out: Array = []
	if TerrainGenerator.version < 6:
		return out
	var span := float(GRID * CELL)
	for cz in range(floori((pos.y - reach - 1.0) / span), floori((pos.y + reach) / span) + 1):
		for cx in range(floori((pos.x - reach - 1.0) / span), floori((pos.x + reach) / span) + 1):
			for h: Dictionary in _hearts_in(world_seed, cx, cz):
				if pos.distance_to(h.center) <= reach:
					out.append(h)
	return out


## The heart called `id`, or {} (ids come from saves and the network: anything goes).
static func heart_by_id(world_seed: int, id: String) -> Dictionary:
	if TerrainGenerator.version < 6 or not id.begins_with("h") or id.length() > 24:
		return {}
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	for h: Dictionary in _hearts_in(world_seed, floori(parts[0].to_int() / float(CELL)), floori(parts[1].to_int() / float(CELL))):
		if h.id == id:
			return h
	return {}


## The heart whose levelled ground reaches column x, z, or {}.
static func heart_at(world_seed: int, x: int, z: int) -> Dictionary:
	for h: Dictionary in hearts_near(world_seed, Vector2(x, z), HEART_EASE * 1.5):
		var d := Vector2i(x, z) - (h.center as Vector2i)
		if maxi(absi(d.x), absi(d.y)) < HEART_EASE:
			return h
	return {}


## The level ground of heart `h`.
static func heart_level(world_seed: int, h: Dictionary) -> int:
	var c: Vector2i = h.center
	return maxi(TerrainGenerator._ground_before_falls(world_seed, c.x, c.y, false), TerrainGenerator.SEA_LEVEL + 3)


## Ground `h` at x, z, levelled where a heart stands.
static func levelled(world_seed: int, x: int, z: int, h: int) -> int:
	var heart := heart_at(world_seed, x, z)
	if heart.is_empty():
		return h
	var d := Vector2i(x, z) - (heart.center as Vector2i)
	var out := maxi(absi(d.x), absi(d.y))
	if h < TerrainGenerator.SEA_LEVEL and out > HEART_FLAT:
		return h  # water beside the square stays water
	return roundi(lerpf(heart_level(world_seed, heart), h, smoothstep(HEART_FLAT, HEART_EASE, out)))


## Heart `h`'s structure where it stands: its chest and note are built from this.
static func heart_placement(world_seed: int, h: Dictionary) -> StructurePlacer.Placement:
	var s := StructurePlacer.structure(HEART)
	var c: Vector2i = h.center
	return StructurePlacer._placement("%s/heart" % h.id, s, Vector3i(c.x - s.size.x / 2, heart_level(world_seed, h), c.y - s.size.z / 2))


# --- Streets ----------------------------------------------------------------------------------------

static func on_street(x: int, z: int) -> bool:
	return posmod(x, GRID) < STREET or posmod(z, GRID) < STREET


## The paving left at column x, z (Ruinwood weight `w`), or AIR.
static func paving(world_seed: int, x: int, z: int, w: float) -> int:
	if w < 0.5 or not on_street(x, z):
		return TerrainGenerator.AIR
	var salt := world_seed ^ 0x57ee7000
	var gx := floori(float(x) / GRID)
	var gz := floori(float(z) / GRID)
	var along_x := posmod(z, GRID) < STREET
	var along_z := posmod(x, GRID) < STREET
	var there := (along_x and TerrainGenerator.roll(salt, gx, gz) > 0.15) or (along_z and TerrainGenerator.roll(salt ^ 1, gx, gz) > 0.15)
	if not there:
		return TerrainGenerator.AIR
	var grown: float = TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 0.7, z * 0.7)
	var cover := 0.86 * smoothstep(0.45, 0.7, w) * (1.0 - 0.6 * smoothstep(0.1, 0.4, grown))
	if TerrainGenerator.roll(salt ^ 2, x, z) > cover:
		return TerrainGenerator.AIR
	var r := TerrainGenerator.roll(salt ^ 3, x, z)
	if r < 0.45:
		return TerrainGenerator.CITY_STONE
	return TerrainGenerator.MOSSY_CITY_STONE if r < 0.85 else TerrainGenerator.ROAD


# --- Ruin pieces ------------------------------------------------------------------------------------

## The piece on lot (gx, gz), as a placement (its floor layer level with the ground), or null.
static func piece_on(world_seed: int, gx: int, gz: int) -> StructurePlacer.Placement:
	if TerrainGenerator.version < 6:
		return null
	var key := Vector4i(TerrainGenerator.version, world_seed, gx, gz)
	var known: Variant = _cached(_lots, key)
	if known == null:
		known = _keep(_lots, key, {"piece": _choose(world_seed, gx, gz)})
	return known.piece


static func _choose(world_seed: int, gx: int, gz: int) -> StructurePlacer.Placement:
	var salt := world_seed ^ 0x4c0751e
	var inside := GRID - STREET
	var o := Vector2i(gx * GRID + STREET, gz * GRID + STREET)
	var mid := o + Vector2i(inside / 2, inside / 2)
	if TerrainGenerator.roll(salt, gx, gz) >= PIECE_CHANCE or TerrainGenerator.ruinwood_weight(world_seed, mid.x, mid.y) < 0.55:
		return null
	for t in 4:
		var roll := func(k: int) -> float: return TerrainGenerator.roll(salt ^ ((t + 1) * 101 + k), gx, gz)
		var s := variant(PIECES[int(roll.call(0) * PIECES.size())], int(roll.call(1) * 4.0))
		if s == null:
			return null
		var at := o + Vector2i(int(roll.call(2) * (inside - s.size.x + 1)), int(roll.call(3) * (inside - s.size.z + 1)))
		var floor_y := _floor_for(world_seed, at, Vector2i(s.size.x, s.size.z))
		if floor_y >= 0:
			return StructurePlacer._placement("ruin%d_%d" % [gx, gz], s, Vector3i(at.x, floor_y, at.y))
	return null


## The floor level for a piece over the columns from `o`, or -1 if it cannot stand there.
static func _floor_for(world_seed: int, o: Vector2i, size: Vector2i) -> int:
	var mid := o + size / 2
	if StructurePlacer.near(world_seed, mid.x, mid.y, 9) or not TerrainGenerator.falls_at(world_seed, mid.x, mid.y).is_empty():
		return -1
	for h: Dictionary in hearts_near(world_seed, Vector2(mid), 40.0):
		var c: Vector2i = h.center
		if o.x <= c.x + HEART_FLAT and o.x + size.x > c.x - HEART_FLAT and o.y <= c.y + HEART_FLAT and o.y + size.y > c.y - HEART_FLAT:
			return -1
	var lo := 1 << 30
	var hi := -(1 << 30)
	for z in range(o.y, o.y + size.y):
		for x in range(o.x, o.x + size.x):
			var h := TerrainGenerator.height_at(world_seed, x, z)
			lo = mini(lo, h)
			hi = maxi(hi, h)
			if hi - lo > MOST_ROUGH or lo <= TerrainGenerator.SEA_LEVEL + 1:
				return -1
	for corner: Vector2i in [o, o + Vector2i(size.x - 1, 0), o + Vector2i(0, size.y - 1), o + size - Vector2i.ONE, mid]:
		if TerrainGenerator.ruinwood_weight(world_seed, corner.x, corner.y) < 0.45 or not PathPlanner.at(world_seed, corner.x, corner.y).is_empty():
			return -1
	return hi


static var _variants: Dictionary = {}  # Vector2i-like "name" -> Array of four Structures


## Piece `piece` as made (0), mirrored (1), turned (2) or both (3).
static func variant(piece: String, way: int) -> Structure:
	_mutex.lock()
	var four: Variant = _variants.get(piece)
	if four == null:
		var s := StructurePlacer.structure(DIR + piece)
		four = [s, s.mirrored(), s.turned(), s.mirrored().turned()] if s != null else [null, null, null, null]
		_variants[piece] = four
	_mutex.unlock()
	return four[clampi(way, 0, 3)]


## The ruin standing over column x, z, whose ground is at `h`: {y -> block}, foundation, moss and vines
## included; {} if there is none.
static func over(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := {}
	var hearts := hearts_near(world_seed, Vector2(x, z), 18.0)
	if not hearts.is_empty():
		_add(world_seed, heart_placement(world_seed, hearts[0]), x, z, h, out)
	if not on_street(x, z):
		var p := piece_on(world_seed, floori(float(x) / GRID), floori(float(z) / GRID))
		if p != null:
			_add(world_seed, p, x, z, h, out)
	return out


static func _add(world_seed: int, p: StructurePlacer.Placement, x: int, z: int, h: int, out: Dictionary) -> void:
	if not p.covers(x, z, 1):
		return
	var s := p.structure
	var lx := x - p.origin.x
	var lz := z - p.origin.z
	for ly in s.size.y:
		var b := s.block_at(Vector3i(lx, ly, lz))
		if b != TerrainGenerator.AIR:
			out[p.origin.y + ly] = _aged(world_seed, b, x, p.origin.y + ly, z)
	if out.has(p.origin.y):
		for y in range(h + 1, p.origin.y):
			out[y] = _aged(world_seed, TerrainGenerator.CITY_STONE, x, y, z)
	# Vines hang down the walls beside open cells.
	for i in 4:
		var d := BlockLibrary.DIRS[i]
		if TerrainGenerator.roll(world_seed ^ (0x71e5 + i), x, z) > 0.3:
			continue
		var top := -1
		for ly in range(s.size.y - 1, 0, -1):
			if _wall(s.block_at(Vector3i(lx + d.x, ly, lz + d.z))):
				top = ly
				break
		if top < 2:
			continue
		var length := 1 + int(TerrainGenerator.roll(world_seed ^ (0x71f5 + i), x, z) * 5.0)
		for ly in range(top, maxi(0, top - length), -1):
			var y := p.origin.y + ly
			if y > h and not out.has(y) and _wall(s.block_at(Vector3i(lx + d.x, ly, lz + d.z))):
				out[y] = TerrainGenerator.VINES + i


static func _wall(b: int) -> bool:
	return b == TerrainGenerator.CITY_STONE or b == TerrainGenerator.CARVED_STONE


## City stone, mossy where the years have got to it (more so low down, in patches).
static func _aged(world_seed: int, b: int, x: int, y: int, z: int) -> int:
	if b != TerrainGenerator.CITY_STONE:
		return b
	var patch: float = TerrainGenerator._noises_for(world_seed).flowers.get_noise_3d(x * 3.0, y * 3.0, z * 3.0)
	return TerrainGenerator.MOSSY_CITY_STONE if patch + TerrainGenerator.roll(world_seed ^ (y * 977), x, z) * 0.5 > 0.2 else b


## True where a ruin or a heart's plaza stands on column x, z: no trunk, creature or stone goes there.
static func occupied(world_seed: int, x: int, z: int) -> bool:
	if TerrainGenerator.ruinwood_weight(world_seed, x, z) < 0.2:
		return false
	for h: Dictionary in hearts_near(world_seed, Vector2(x, z), 18.0):
		var d := Vector2i(x, z) - (h.center as Vector2i)
		if maxi(absi(d.x), absi(d.y)) <= HEART_FLAT:
			return true
	var p := piece_on(world_seed, floori(float(x) / GRID), floori(float(z) / GRID))
	if p == null or not p.covers(x, z):
		return false
	for ly in p.structure.size.y:
		if p.structure.block_at(Vector3i(x - p.origin.x, ly, z - p.origin.z)) != TerrainGenerator.AIR:
			return true
	return false
