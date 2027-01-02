class_name Underhaven
extends RefCounted
## S28-1 (terrain version 19, docs/UNDERWORLD.md): the world under the world: everything below FROM. Pure functions of the seed, on any thread.
##
## Caverns as wide as valleys, each column a floor and a roof (hollow()), filled in one go; black lakes in the lowest of them; winding tunnels
## between, out of noise that is read every 4 blocks. So far all of it is one kind of country: a forest of giant glowing mushrooms, on
## dark loam and bare rock. The ways down to it, and what they make of the land they come out in, are DeepWays.
##
## Keep it cheap: never work out block by block what can be told for a whole column or a cube of 4.

## Below this height a column is no longer what TerrainGenerator makes of it.
const FROM := -64
## The highest a tunnel, and the highest a cavern goes.
const TUNNEL_TOP := -74
const ROOF := -92
## The black lakes stand this high (their uppermost block of water).
const LAKE := -205
## Nobody gets lower than this (WorldEditLog.min_y).
const BOTTOM := -320
## One giant mushroom at most in every square of this size.
const CELL := 14
const TUNNEL := 0.11
const KEPT := 400

static var _noises: Dictionary = {}  # seed -> Array[FastNoiseLite]: [mid, wide, rough, tunnel, tunnel, damp]
static var _squares: Dictionary = {}  # Vector3i(seed, x, z) -> the 256 columns of a square
static var _squares_old: Dictionary = {}
static var _mutex := Mutex.new()
## Of these only one in so many is a light to be thought of.
static var SPARSE: Dictionary = {TerrainGenerator.GILLS: 13, TerrainGenerator.RING_CRYSTAL: 61, TerrainGenerator.ROSE_CRYSTAL: 61, TerrainGenerator.EMBER_FLOW: 37}
static var _made_for := 0
static var CORNERS: Array[int] = [0, 1, 5, 6, 25, 26, 30, 31]


static func exists() -> bool:
	return TerrainGenerator.version >= 19


## True if `pos` is down there (not on the way there).
static func inside(pos: Vector3) -> bool:
	return exists() and pos.y < FROM


static func _noises_of(world_seed: int) -> Array:
	_mutex.lock()
	var all: Variant = _noises.get(world_seed)
	if all == null:
		all = []
		for one: Array in [[0.006, 11], [0.011, 23], [0.045, 37], [0.03, 51], [0.03, 77], [0.02, 91]]:
			var n := FastNoiseLite.new()
			n.seed = (world_seed ^ 0x5e1f) + int(one[1])
			n.frequency = one[0]
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.fractal_type = FastNoiseLite.FRACTAL_NONE
			all.append(n)
		_noises[world_seed] = all
	_mutex.unlock()
	return all


## The last block of the floor and the first of the roof at x, z, as the seed has it without any way down: rock all through if the
## roof is not above the floor.
static func raw(world_seed: int, x: int, z: int) -> Vector2i:
	return _raw(_noises_of(world_seed), x, z)


static func _raw(n: Array, x: int, z: int) -> Vector2i:
	var mid := -165.0 + 26.0 * (n[0] as FastNoiseLite).get_noise_2d(x, z)
	var gap := 84.0 * smoothstep(-0.25, 0.3, (n[1] as FastNoiseLite).get_noise_2d(x, z)) - 3.0
	var rough := n[2] as FastNoiseLite
	var fangs := maxf(0.0, rough.get_noise_2d(x * 2.3 + 900.0, z * 2.3) - 0.15) * 20.0
	return Vector2i(floori(mid - gap * 0.52 + rough.get_noise_2d(x, z) * 5.0), mini(ceili(mid + gap * 0.48 - fangs), ROOF))


## The same with the country there is at x, z (DeepLands), its crevasses and its rivers' beds. (raw() is the woods alone: what the ways down are found by.)
static func lie(world_seed: int, x: int, z: int) -> Vector2i:
	return _lie(raw(world_seed, x, z), DeepLands.in_square(world_seed, Regions.square_of(x, z)), x, z)


static func _lie(h: Vector2i, land: Dictionary, x: int, z: int) -> Vector2i:
	if land.is_empty():
		return h
	var w := DeepLands.weight(land, x, z)
	if w > 0.0:
		h = DeepLands.room(land, w, x, z, h)
	if h.x > LAKE + 2 and h.y > h.x + 5:
		if DeepLands.burns(land, w, x, z):
			h.x -= DeepLands.RIVER
		else:
			h.x -= mini(DeepLands.drop(land, x, z), h.x - LAKE - 2)
	return h


## Nothing of all that has been worked out any more (DeepLands.kept is another).
static func forget() -> void:
	_mutex.lock()
	_squares = {}
	_squares_old = {}
	_mutex.unlock()


## The same as it is, with the room there is at the foot of each way down.
static func hollow(world_seed: int, x: int, z: int) -> Vector2i:
	var h := lie(world_seed, x, z)
	var hold := DeepHolds.by_square(world_seed, x & ~15, z & ~15)
	if not hold.is_empty():
		h = DeepHolds.room(hold, x, z, h)
	var way := DeepWays.over(world_seed, x, z)
	return h if way.is_empty() else DeepWays.room(way, x, z, h)


# --- The mushrooms --------------------------------------------------------------------------------

## The giant mushroom of square cx, cz (of CELL): {at, low: the ground it stands on, tall, wide, kind, cap: its block}, or {}.
static func shroom(world_seed: int, cx: int, cz: int) -> Dictionary:
	var salt := world_seed ^ 0x51a7
	var r := TerrainGenerator.roll(salt, cx, cz)
	if r > 0.8:
		return {}
	var at := Vector2i(cx * CELL + 3 + int(TerrainGenerator.roll(salt ^ 1, cx, cz) * 8.0), cz * CELL + 3 + int(TerrainGenerator.roll(salt ^ 2, cx, cz) * 8.0))
	if DeepHolds.clears(world_seed, at):
		return {}
	var h := hollow(world_seed, at.x, at.y)
	var big := TerrainGenerator.roll(salt ^ 3, cx, cz)
	var tall := mini(4 + int(pow(big, 1.7) * 29.0), h.y - h.x - 8)
	if tall < 4 or h.x <= LAKE:
		return {}
	var land := DeepLands.in_square(world_seed, Regions.square_of(at.x, at.y))
	if not land.is_empty() and (DeepLands.weight(land, at.x, at.y) > (0.9 if land.kind == "sea" else 0.3) or DeepLands.drop(land, at.x, at.y) > 0 or not DeepLands.hole_in(land, at.x - 8, at.y - 8).is_empty()):
		return {}
	var kind := int(TerrainGenerator.roll(salt ^ 4, cx, cz) * 3.0)
	var wide := (1.9 if kind == 1 else 2.4) + tall * (0.2 if kind == 1 else 0.27)
	var way := DeepWays.over(world_seed, at.x, at.y)
	if not way.is_empty() and Vector2(at).distance_to(Vector2(way.center)) < wide + DeepWays.CLEAR:
		return {}
	# (one colour to a part of the forest, with a few strangers in it)
	var hue := (_noises_of(world_seed)[1] as FastNoiseLite).get_noise_2d(at.x * 0.7 + 500.0, at.y * 0.7) + (TerrainGenerator.roll(salt ^ 5, cx, cz) - 0.5) * 0.3
	return {"at": at, "low": h.x, "tall": tall, "wide": wide, "kind": kind,
		"cap": TerrainGenerator.CAP_VIOLET if hue < -0.16 else TerrainGenerator.CAP_AMBER if hue > 0.2 else TerrainGenerator.CAP_BLUE}


## How much higher than its rim the cap of `s` is, `d` blocks from its middle.
static func _bow(s: Dictionary, d: float) -> int:
	var t := clampf(d / float(s.wide), 0.0, 1.0)
	match int(s.kind):
		1:
			return floori(float(s.wide) * 1.15 * (1.0 - t * t))  # a bell
		2:
			return 1 if t > 0.7 or t < 0.25 else 0  # a dish
	return floori(float(s.wide) * 0.55 * sqrt(1.0 - t * t))  # a dome


## Puts what mushroom `s` has in column x, z into `parts` (y -> block).
static func _grow(s: Dictionary, x: int, z: int, parts: Dictionary) -> void:
	var d := Vector2(Vector2i(x, z) - (s.at as Vector2i)).length()
	var rim: int = int(s.low) + int(s.tall)
	if d <= float(s.wide):
		var high := rim + _bow(s, d)
		var next := rim + (_bow(s, d + 1.0) if d + 1.0 <= float(s.wide) else 0)
		for y in range(mini(next, high), high + 1):
			parts[y] = s.cap
		if d < float(s.wide) - 0.8:
			parts[mini(next, high) - 1] = TerrainGenerator.GILLS
	if d < (0.8 if int(s.tall) < 9 else 1.2 if int(s.tall) < 18 else 1.9 if int(s.tall) < 26 else 2.4):
		for y in range(int(s.low) + 1, rim + maxi(_bow(s, d) - 1, 0)):
			parts[y] = TerrainGenerator.SHROOM_STEM


## S28-5: the giant mushroom that grows from a young one planted in `foot`, `tall` blocks up to its rim: {cell: block}. Which shape it gets depends on the spot.
static func shroom_cells(foot: Vector3i, tall: int, cap: int) -> Dictionary:
	var shape := int(TerrainGenerator.roll(foot.x, foot.z, foot.y) * 2.99)
	var wide := (1.9 if shape == 1 else 2.4) + tall * (0.2 if shape == 1 else 0.27)
	var s := {"at": Vector2i(foot.x, foot.z), "low": foot.y - 1, "tall": tall, "wide": wide, "kind": shape, "cap": cap}
	var out := {}
	var r := ceili(wide)
	for x in range(foot.x - r, foot.x + r + 1):
		for z in range(foot.z - r, foot.z + r + 1):
			var parts := {}
			_grow(s, x, z, parts)
			for y: int in parts:
				out[Vector3i(x, y, z)] = parts[y]
	return out


# --- Columns --------------------------------------------------------------------------------------

## The 256 columns of the square whose corner is x, z (multiples of 16), row by row: each [floor, roof, the block of its floor, {y -> block}].
static func columns(world_seed: int, x: int, z: int) -> Array:
	var key := Vector3i(world_seed, x, z)
	_mutex.lock()
	if _made_for != TerrainGenerator.version:
		_made_for = TerrainGenerator.version
		_squares = {}
		_squares_old = {}
	var known: Variant = _squares.get(key)
	if known == null and _squares_old.has(key):
		known = _squares_old[key]
		_squares[key] = known
	_mutex.unlock()
	if known != null:
		return known
	var n := _noises_of(world_seed)
	var damp := n[5] as FastNoiseLite
	var shrooms: Array[Dictionary] = []
	for cx in range(floori((x - 12.0) / CELL), floori((x + 28.0) / CELL) + 1):
		for cz in range(floori((z - 12.0) / CELL), floori((z + 28.0) / CELL) + 1):
			var s := shroom(world_seed, cx, cz)
			if not s.is_empty():
				shrooms.append(s)
	var near_way := DeepWays.by_square(world_seed, x, z)
	var land := DeepLands.in_square(world_seed, Regions.square_of(x, z))
	var of_kind: String = land.get("kind", "woods")
	var hole := DeepLands.hole_in(land, x, z)
	var hold := DeepHolds.by_square(world_seed, x, z)
	var lie_at := func(px: int, pz: int) -> Vector2i: return _lie(_raw(n, px, pz), land, px, pz)
	var top: Variant = DeepLands.holds(hole, lie_at) if not hole.is_empty() else null
	var spikes: Array[Dictionary] = []
	if of_kind in ["crystal", "ember"]:
		for cx in range(floori((x - 14.0) / DeepLands.CRYSTAL_CELL), floori((x + 30.0) / DeepLands.CRYSTAL_CELL) + 1):
			for cz in range(floori((z - 14.0) / DeepLands.CRYSTAL_CELL), floori((z + 30.0) / DeepLands.CRYSTAL_CELL) + 1):
				var c := DeepLands.crystal(world_seed, land, cx, cz, lie_at)
				if not c.is_empty():
					spikes.append(c)
	var ores := DeepLands.veins(world_seed, x, z) if not land.is_empty() else {}
	var out: Array = []
	out.resize(256)
	for lz in 16:
		for lx in 16:
			var px := x + lx
			var pz := z + lz
			var h := _lie(_raw(n, px, pz), land, px, pz)
			if not hold.is_empty():
				h = DeepHolds.room(hold, px, pz, h)
			var w := DeepLands.weight(land, px, pz) if of_kind != "woods" else 0.0
			var way := near_way if not near_way.is_empty() and DeepWays.is_near(near_way, Vector2(px, pz)) else {}
			if not way.is_empty():
				h = DeepWays.room(way, px, pz, h)
			var parts := {}
			var ground := TerrainGenerator.DEEP_STONE
			if h.y > h.x + 1:
				var wet := damp.get_noise_2d(px, pz)
				var r := TerrainGenerator.roll(world_seed ^ 0x77d, px, pz)
				if h.x > LAKE and wet + r * 0.25 > -0.2:
					ground = TerrainGenerator.DARK_LOAM
					if wet > 0.34 and r < 0.55:
						ground = TerrainGenerator.PALE_CRUST
				var fire := w > 0.75 and of_kind == "ember" and DeepLands.burns(land, w, px, pz)
				if w > 0.3 + r * 0.3:  # its own ground
					match of_kind:
						"crystal":
							ground = TerrainGenerator.PALE_CRUST if wet > 0.3 and r < 0.4 else TerrainGenerator.DEEP_STONE
						"ember":
							ground = TerrainGenerator.EMBER_FLOW if fire else TerrainGenerator.ASH if wet + r * 0.3 > 0.1 else TerrainGenerator.EMBER_ROCK
				for s in shrooms:
					var d := Vector2(Vector2i(px, pz) - (s.at as Vector2i)).length()
					if d < float(s.wide) * 0.7 and r < 0.6 - d * 0.07 and h.x > LAKE:
						ground = TerrainGenerator.PALE_CRUST
					_grow(s, px, pz, parts)
				for c in spikes:
					DeepLands.grow_crystal(c, px, pz, h, parts)
				if ground in [TerrainGenerator.DARK_LOAM, TerrainGenerator.PALE_CRUST] and h.y > h.x + 3 and not parts.has(h.x + 1):
					var luck := TerrainGenerator.roll(world_seed ^ 0x3b1, px, pz)
					if luck < (0.07 if ground == TerrainGenerator.PALE_CRUST else 0.02):
						parts[h.x + 1] = TerrainGenerator.GLOWCAP if luck < 0.008 else TerrainGenerator.THREADCAP
				if TerrainGenerator.roll(world_seed ^ 0x9c4, px, pz) < (0.012 if w < 0.4 or of_kind == "woods" else 0.045 if of_kind == "sea" else 0.0):  # threads of light that hang from the roof
					for y in range(h.y - 1 - int(r * 5.0), h.y):
						if y > h.x + 6 and not parts.has(y):
							parts[y] = TerrainGenerator.LIGHT_THREAD
			var tiled := DeepHolds.build(world_seed, hold, px, pz, parts) if not hold.is_empty() else -1
			if tiled >= 0:
				ground = tiled
			if top != null:
				DeepLands.dig(hole, top[0], top[1], px, pz, h, parts)
			if not land.is_empty():
				var hot := of_kind == "ember" and w > 0.5
				var here: Dictionary = ores.get(lz * 16 + lx, {})
				for y: int in here:
					if (y < h.x and y > h.x - 16 or y >= maxi(h.y, h.x + 1) and y < h.y + 7) and not parts.has(y):
						parts[y] = here[y] if hot else TerrainGenerator.MOONSILVER_ORE
			if not way.is_empty():
				DeepWays.stand(way, px, pz, h, parts)
			out[lz * 16 + lx] = [h.x, h.y, ground, parts]
	_mutex.lock()
	if _squares.size() >= KEPT:
		_squares_old = _squares
		_squares = {}
	_squares[key] = out
	_mutex.unlock()
	return out


static func _in_column(col: Array, y: int) -> int:
	var part: Variant = (col[3] as Dictionary).get(y)
	if part != null:
		return part
	if y > int(col[0]) and y < int(col[1]):
		return TerrainGenerator.WATER if y <= LAKE else TerrainGenerator.AIR
	return int(col[2]) if y == int(col[0]) and int(col[1]) > y + 1 else TerrainGenerator.DEEP_STONE


## The block at x, y, z, for y below FROM.
static func block_at(world_seed: int, x: int, y: int, z: int) -> int:
	var cx := floori(x / 16.0) * 16
	var cz := floori(z / 16.0) * 16
	var col: Array = columns(world_seed, cx, cz)[(z - cz) * 16 + x - cx]
	var id := _in_column(col, y)
	return TerrainGenerator.AIR if _may_bore(DeepWays.by_square(world_seed, cx, cz), col, x, y, z) and _is_bored(world_seed, x, y, z) else id


# --- Tunnels --------------------------------------------------------------------------------------

## Whether a tunnel may go through the block at x, y, z of column `col`: through rock, never through a lake's bed, a mushroom or a way down.
static func _may_bore(way: Dictionary, col: Array, x: int, y: int, z: int) -> bool:
	if y > TUNNEL_TOP or int(col[2]) == TerrainGenerator.EMBER_FLOW or y > int(col[0]) and y < int(col[1]) or (col[3] as Dictionary).has(y) or y < BOTTOM + 16:
		return false
	if int(col[2]) in [TerrainGenerator.DEEP_BRICKS, TerrainGenerator.CARVED_DEEP] and y > int(col[0]) - 3:  # (S28-3: a hall's floor)
		return false
	return not (int(col[0]) <= LAKE + 1 and y <= int(col[0]) and y > int(col[0]) - 5) and not (not way.is_empty() and DeepWays.keeps_whole(way, x, z))


static func _is_bored(world_seed: int, x: int, y: int, z: int) -> bool:
	var n := _noises_of(world_seed)
	return absf(_between(n[3], x, y, z)) < TUNNEL and absf(_between(n[4], x, y, z)) < TUNNEL


static func _between(n: FastNoiseLite, x: int, y: int, z: int) -> float:
	var g := Vector3i(floori(x / 4.0) * 4, floori(y / 4.0) * 4, floori(z / 4.0) * 4)
	var t := Vector3(x - g.x, y - g.y, z - g.z) / 4.0
	var v: Array[float] = []
	for i in 8:  # (bit 0: z, bit 1: y, bit 2: x)
		v.append(n.get_noise_3d(g.x + (i >> 2) * 4, (g.y + (i >> 1 & 1) * 4) * 1.5, g.z + (i & 1) * 4))
	return lerpf(lerpf(lerpf(v[0], v[4], t.x), lerpf(v[1], v[5], t.x), t.z), lerpf(lerpf(v[2], v[6], t.x), lerpf(v[3], v[7], t.x), t.z), t.y)


static func _bore(out: VoxelBuffer, world_seed: int, origin: Vector3i, cols: Array) -> void:
	var n := _noises_of(world_seed)
	var one := n[3] as FastNoiseLite
	var two := n[4] as FastNoiseLite
	var way := DeepWays.by_square(world_seed, origin.x, origin.z)
	var d := PackedFloat32Array()
	var e := PackedFloat32Array()
	d.resize(125)
	e.resize(125)
	for i in 5:
		for j in 5:
			for k in 5:
				var p := Vector3(origin.x + i * 4, (origin.y + j * 4) * 1.5, origin.z + k * 4)
				d[i * 25 + j * 5 + k] = one.get_noise_3dv(p)
				e[i * 25 + j * 5 + k] = two.get_noise_3dv(p)
	for i in 4:
		for j in 4:
			for k in 4:
				# (most cubes of 4 can be told from their corners alone)
				var o := i * 25 + j * 5 + k
				var lo := Vector2(INF, INF)
				var hi := Vector2(-INF, -INF)
				for c in CORNERS:
					var v := Vector2(d[o + c], e[o + c])
					lo = lo.min(v)
					hi = hi.max(v)
				if lo.x > TUNNEL or hi.x < -TUNNEL or lo.y > TUNNEL or hi.y < -TUNNEL:
					continue
				for x in 4:
					for z in 4:
						var col: Array = cols[(k * 4 + z) * 16 + i * 4 + x]
						var tx := x / 4.0
						var tz := z / 4.0
						var d0 := lerpf(lerpf(d[o], d[o + 25], tx), lerpf(d[o + 1], d[o + 26], tx), tz)
						var d1 := lerpf(lerpf(d[o + 5], d[o + 30], tx), lerpf(d[o + 6], d[o + 31], tx), tz)
						var e0 := lerpf(lerpf(e[o], e[o + 25], tx), lerpf(e[o + 1], e[o + 26], tx), tz)
						var e1 := lerpf(lerpf(e[o + 5], e[o + 30], tx), lerpf(e[o + 6], e[o + 31], tx), tz)
						for y in 4:
							if absf(lerpf(d0, d1, y / 4.0)) < TUNNEL and absf(lerpf(e0, e1, y / 4.0)) < TUNNEL \
									and _may_bore(way, col, origin.x + i * 4 + x, origin.y + j * 4 + y, origin.z + k * 4 + z):
								out.set_voxel(TerrainGenerator.AIR, i * 4 + x, j * 4 + y, k * 4 + z, VoxelBuffer.CHANNEL_TYPE)


# --- Whole chunks ---------------------------------------------------------------------------------

## Fills `out`, the 16 x 16 x 16 blocks from `origin` on, all of them below FROM. Blocks in `report` are noted in `found` ([cell, id]), of a
## mushroom's gills only some: each is a light that has to be thought of.
static func fill(out: VoxelBuffer, world_seed: int, origin: Vector3i, report: Dictionary, found: Array) -> void:
	var channel := VoxelBuffer.CHANNEL_TYPE
	out.fill(TerrainGenerator.DEEP_STONE, channel)
	if origin.y > ROOF and origin.y > TUNNEL_TOP and DeepWays.by_square(world_seed, origin.x, origin.z).is_empty():
		return
	var cols := columns(world_seed, origin.x, origin.z)
	for lz in 16:
		for lx in 16:
			var col: Array = cols[lz * 16 + lx]
			var low: int = col[0]
			var high: int = col[1]
			if high > low + 1:
				if low >= origin.y and low < origin.y + 16 and int(col[2]) != TerrainGenerator.DEEP_STONE:
					out.set_voxel(col[2], lx, low - origin.y, lz, channel)
				var a := clampi(low + 1 - origin.y, 0, 16)
				var b := clampi(high - origin.y, 0, 16)
				if b > a:
					out.fill_area(TerrainGenerator.AIR, Vector3i(lx, a, lz), Vector3i(lx + 1, b, lz + 1), channel)
					var w := clampi(LAKE + 1 - origin.y, 0, b)
					if w > a:
						out.fill_area(TerrainGenerator.WATER, Vector3i(lx, a, lz), Vector3i(lx + 1, w, lz + 1), channel)
			var parts: Dictionary = col[3]
			for y: int in parts:
				if y >= origin.y and y < origin.y + 16:
					var id: int = parts[y]
					out.set_voxel(id, lx, y - origin.y, lz, channel)
					if report.has(id) and (not id in SPARSE or posmod((origin.x + lx) * 3 + (origin.z + lz) * 5 + y * 7, SPARSE[id]) == 0):
						found.append([Vector3i(origin.x + lx, y, origin.z + lz), id])
	if origin.y <= TUNNEL_TOP and origin.y > BOTTOM:
		_bore(out, world_seed, origin, cols)
