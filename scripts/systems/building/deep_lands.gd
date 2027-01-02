class_name DeepLands
extends RefCounted
## S28-2 (terrain version 20, docs/UNDERWORLD.md): the countries of Underhaven besides its woods of mushrooms. Pure functions of the seed, on any thread.
##
## Every square of Regions (256 blocks) is woods, or has one of these in its middle, which fades into the woods before the square's edge, and round the foot of a way down:
##  - "crystal": halls of crystal, blue and rose, that lean from floor and roof.
##  - "sea":     a still black sea with islands, under a roof full of threads of light.
##  - "ember":   red rock and ash, with rivers of fire (EMBER_FLOW) to bridge.
## In the squares lie, too: crevasses (a floor that drops away, deepest in the middle: one walks out at either end), hidden holes (a round of CRACKED_CRUST over a
## chamber, with a passage that leads up again), and veins of moonsilver, and of sunstone where it is hot.
##
## Version 20 changes what version 19 had down there. So an older world keeps the woods in each square where anybody had changed anything below
## Underhaven.FROM: those are in `kept`, saved with the world and told to guests.

const KINDS: Array[String] = ["woods", "crystal", "sea", "ember"]
## From the middle of its square: a country is whole up to here, and gone from there on.
const WHOLE := 88.0
const GONE := 116.0
## So near to the middle of a way down there is none of it, and from there on all.
const WAY_NEAR := 48.0
const WAY_FAR := 66.0
const WORD := "w!"

const CRYSTAL_CELL := 12
## A river of fire lies this much lower than its banks.
const RIVER_WIDE := 0.11
const RIVER := 2
const DEPTH := 17
const HOLE := 2.6
const CHAMBER := 5.4
const VEIN_CELL := 9
const VEINS := 0.24  # of the cubes have one; where it is hot most of them are sunstone

## "x_z" of each square that stays as version 19 made it -> true. Replaced whole, never changed.
static var kept: Dictionary = {}
static var _known: Dictionary = {}  # Vector3i(seed, x, z) -> land
static var _noises: Dictionary = {}
static var _mutex := Mutex.new()


static func exists() -> bool:
	return TerrainGenerator.version >= 20


static func keep(words: Variant) -> void:
	var out := {}
	if words is Array:
		for w: Variant in words:
			if w is String and (w as String).length() <= 24 and out.size() < 4096:
				var s := (w as String).trim_prefix(WORD)
				if s.count("_") == 1 and s.get_slice("_", 0).is_valid_int() and s.get_slice("_", 1).is_valid_int():
					out[s] = true
	kept = out
	Underhaven.forget()
	DeepHolds.forget()


## What a guest is told (among the host's other closed places).
static func words() -> Array:
	return kept.keys().map(func(k: String) -> String: return WORD + k)


static func told(all: Variant) -> Array:
	return (all as Array).filter(func(w: Variant) -> bool: return w is String and (w as String).begins_with(WORD)) if all is Array else []


## The squares that must stay as they were, where `edits` (Vector3i) have been made.
static func kept_by(edits: Array) -> Array[String]:
	var out: Array[String] = []
	for c: Vector3i in edits:
		if c.y < Underhaven.FROM:
			var q := Regions.square_of(c.x, c.z)
			var id := "%d_%d" % [q.x, q.y]
			if not id in out:
				out.append(id)
	return out


static func _noise(world_seed: int) -> FastNoiseLite:
	_mutex.lock()
	var n: FastNoiseLite = _noises.get(world_seed)
	if n == null:
		n = FastNoiseLite.new()
		n.seed = world_seed ^ 0x20de
		n.frequency = 0.014
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		_noises[world_seed] = n
	_mutex.unlock()
	return n


## What there is in square `q`: {kind, middle: Vector2, way: the way down in it or {}, cracks: [{at, turn, half, wide}], holes: [{at, turn}], noise},
## or {} where it stays as version 19 made it. Holes and crevasses have no heights here: those are asked of Underhaven.
static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	if not exists() or kept.has("%d_%d" % [q.x, q.y]):
		return {}
	var key := Vector3i(world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _known.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var salt := world_seed ^ 0x1a2d
	var r := TerrainGenerator.roll(salt, q.x, q.y)
	var corner := Vector2(q * Regions.QUARTER)
	var land := {"kind": KINDS[1] if r < 0.25 else KINDS[2] if r < 0.48 else KINDS[3] if r < 0.72 else KINDS[0],
		"middle": corner + Vector2.ONE * Regions.QUARTER * 0.5, "way": DeepWays.in_square(world_seed, q), "noise": _noise(world_seed), "cracks": [], "holes": []}
	var taken: Array[Vector2] = []
	if not (land.way as Dictionary).is_empty():
		taken.append(Vector2(land.way.center))
	for i in 7:
		var at := (corner + Vector2(30.0 + 196.0 * TerrainGenerator.roll(salt ^ (i * 31 + 1), q.x, q.y), 30.0 + 196.0 * TerrainGenerator.roll(salt ^ (i * 31 + 2), q.x, q.y))).round()
		if i % 2 == 1 and (land.holes as Array).any(func(o: Dictionary) -> bool: return (o.at as Vector2).distance_to(at) < 72.0):
			continue  # (their passages are long)
		var clear := 66.0 if taken.size() > 0 and at.distance_to(taken[0]) < 66.0 and not (land.way as Dictionary).is_empty() else 46.0
		if taken.any(func(t: Vector2) -> bool: return t.distance_to(at) < clear):
			continue
		taken.append(at)
		var turn := TAU * TerrainGenerator.roll(salt ^ (i * 31 + 3), q.x, q.y)
		if i % 2 == 0:
			land.cracks.append({"at": at, "turn": turn, "half": 17.0 + 8.0 * TerrainGenerator.roll(salt ^ (i * 31 + 4), q.x, q.y), "wide": 1.6 + 1.5 * TerrainGenerator.roll(salt ^ (i * 31 + 5), q.x, q.y)})
		else:
			land.holes.append({"at": at, "turn": snappedf(turn, PI / 2.0), "id": "h%d_%d_%d" % [q.x, q.y, i]})
	_mutex.lock()
	_known[key] = land
	_mutex.unlock()
	return land


## How much of its own country `land` is at x, z: 0 in the woods round it, 1 in its middle.
static func weight(land: Dictionary, x: int, z: int) -> float:
	if land.is_empty() or land.kind == "woods":
		return 0.0
	var at := Vector2(x, z)
	var d := at.distance_to(land.middle) + 12.0 * (land.noise as FastNoiseLite).get_noise_2d(x * 1.7 + 300.0, z * 1.7)
	var w := 1.0 - smoothstep(WHOLE, GONE, d)
	if w > 0.0 and not (land.way as Dictionary).is_empty() and not DeepWays.closed.has(land.way.id):
		w *= smoothstep(WAY_NEAR, WAY_FAR, at.distance_to(Vector2(land.way.center)))
	return w


## The country at x, z: one of KINDS.
static func kind_at(world_seed: int, x: int, z: int) -> String:
	var land := in_square(world_seed, Regions.square_of(x, z))
	return land.kind if weight(land, x, z) > 0.5 else KINDS[0]


## Floor and roof `h` of the woods, as they are where `land` weighs `w`.
static func room(land: Dictionary, w: float, x: int, z: int, h: Vector2i) -> Vector2i:
	var out := Vector2(h)
	var n := land.noise as FastNoiseLite
	match land.kind as String:
		"crystal":
			var mid := (out.x + out.y) * 0.5
			var half := maxf((out.y - out.x) * 0.5, 23.0)
			out = out.lerp(Vector2(mid - half, mid + half), w)
		"sea":
			var isle := clampf((n.get_noise_2d(x * 1.25, z * 1.25) + 0.2) / 1.0, 0.0, 1.0)  # (slowly up out of the water: one has to get ashore)
			out = out.lerp(Vector2(lerpf(-218.0, -195.0, isle), -148.0 + 14.0 * n.get_noise_2d(x * 0.9 + 70.0, z * 0.9)), w)
		"ember":  # (its rivers run in valleys, nearly level)
			var bank := smoothstep(RIVER_WIDE, 0.42, absf(_river(n, x, z)))
			out = out.lerp(Vector2(lerpf(-196.0, -188.0 + (out.x + 180.0) * 0.5 + 5.0 * n.get_noise_2d(x * 3.1 + 40.0, z * 3.1), bank), maxf(out.y, -142.0)), w)
	return Vector2i(floori(out.x), mini(ceili(out.y), Underhaven.ROOF))


static func _river(n: FastNoiseLite, x: int, z: int) -> float:
	return n.get_noise_2d(x * 1.15 - 900.0, z * 1.15)


## Whether fire runs at x, z.
static func burns(land: Dictionary, w: float, x: int, z: int) -> bool:
	return land.kind == "ember" and w > 0.75 and absf(_river(land.noise, x, z)) < RIVER_WIDE


## How far down the floor drops in a crevasse at x, z (0: none there).
static func drop(land: Dictionary, x: int, z: int) -> int:
	for c: Dictionary in land.get("cracks", []):
		var at: Vector2 = Vector2(x, z) - (c.at as Vector2)
		if absf(at.x) > 27.0 or absf(at.y) > 27.0:
			continue
		at = at.rotated(-float(c.turn))
		var along := float(c.half) - absf(at.x)
		if along > 0.0 and absf(at.y + 1.3 * sin(at.x * 0.33)) < float(c.wide) * minf(1.0, 0.55 + along / 10.0) + 0.5:
			return mini(ceili(along), DEPTH)
	return 0


## The hidden hole whose chamber or passage may touch the 16 x 16 columns from x, z on, or {}.
static func hole_in(land: Dictionary, x: int, z: int) -> Dictionary:
	for o: Dictionary in land.get("holes", []):
		if Rect2(x - 23, z - 23, 62, 62).has_point(o.at):
			return o
	return {}


## Whether hole `o` can be: its ground is dry, level enough and has room over it, and a stair leads out: [how high its ground is, which way the stair goes], or null. `floor_at`: Callable(x, z) -> Vector2i, floor and roof without holes.
static func holds(o: Dictionary, floor_at: Callable) -> Variant:
	var c := Vector2i(o.at)
	var h: Vector2i = floor_at.call(c.x, c.y)
	if h.y < h.x + 8 or h.x <= Underhaven.LAKE + 3:
		return null
	for d: Vector2i in [Vector2i(6, 0), Vector2i(-6, 0), Vector2i(0, 6), Vector2i(0, -6), Vector2i(4, 4), Vector2i(-4, 4), Vector2i(4, -4), Vector2i(-4, -4)]:
		var g: Vector2i = floor_at.call(c.x + d.x, c.y + d.y)
		if absi(g.x - h.x) > 6 or g.y < g.x + 5:
			return null
	for i in 4:  # (its stair has to come out into the open)
		var turn := snappedf(float(o.turn), PI / 2.0) + i * PI / 2.0
		var out := true
		for far: int in [17, 21]:
			var p := c + Vector2i((Vector2.RIGHT.rotated(turn) * far).round())
			var g: Vector2i = floor_at.call(p.x, p.y)
			out = out and g.x <= h.x + far - 18 and g.x > Underhaven.LAKE and g.y >= h.x + 9
		if out:
			return [h.x, turn]
	return null


const CHAMBER_DEEP := 13


## Puts what hole `o`, whose middle has its floor at `top`, has in column x, z (floor and roof `h`) into `parts`.
static func dig(o: Dictionary, top: int, turn: float, x: int, z: int, h: Vector2i, parts: Dictionary) -> void:
	var off := Vector2(x, z) - (o.at as Vector2)
	var d := off.length()
	var bed := top - CHAMBER_DEEP
	if d < CHAMBER:  # the chamber, with a pool under the hole
		for y in range(bed + 1, bed + 2 + floori(4.0 * sqrt(1.0 - d / CHAMBER * 0.9))):
			parts[y] = TerrainGenerator.AIR
		if d < 3.2:
			for y in range(bed - 2, bed + 1):
				parts[y] = TerrainGenerator.WATER
		else:
			parts[bed] = TerrainGenerator.PALE_CRUST
			if d > 4.2 and posmod(x * 5 + z * 3, 7) == 0:
				parts[bed + 1] = TerrainGenerator.THREADCAP
	if d < HOLE:  # the shaft, and the crust over it
		for y in range(bed + 2, h.x):
			parts[y] = TerrainGenerator.AIR
		parts[h.x] = TerrainGenerator.CRACKED_CRUST
		for y in range(h.x + 1, h.x + 4):
			if y < h.y:
				parts[y] = TerrainGenerator.AIR
	# the way out: a stair, as steep as one can walk, from the chamber's side up to the open
	var on := off.rotated(-turn)
	if on.x > 3.4 and absf(on.y) < 1.6:
		var step := bed + maxi(0, roundi(on.x) - 5)
		if step < h.x + 1:
			parts[step] = TerrainGenerator.DEEP_STONE
			for y in range(step + 1, step + 5):
				if y < h.y:
					parts[y] = TerrainGenerator.AIR


## The great crystal of square cx, cz (of CRYSTAL_CELL): {at, low, tall (below 0: it hangs), wide, lean, block}, or {}.
static func crystal(world_seed: int, land: Dictionary, cx: int, cz: int, room_at: Callable) -> Dictionary:
	var salt := world_seed ^ 0xc275
	if TerrainGenerator.roll(salt, cx, cz) > 0.72:
		return {}
	var at := Vector2i(cx, cz) * CRYSTAL_CELL + Vector2i(2 + int(TerrainGenerator.roll(salt ^ 1, cx, cz) * 8.0), 2 + int(TerrainGenerator.roll(salt ^ 2, cx, cz) * 8.0))
	if weight(land, at.x, at.y) < 0.6:
		return {}
	var h: Vector2i = room_at.call(at.x, at.y)
	if h.x <= Underhaven.LAKE or h.y < h.x + 12 or drop(land, at.x, at.y) > 0:
		return {}
	var big := TerrainGenerator.roll(salt ^ 3, cx, cz)
	var hangs := TerrainGenerator.roll(salt ^ 4, cx, cz) < 0.4
	var tall := mini(4 + int(big * big * 22.0), h.y - h.x - 7)
	if land.kind == "ember":  # (pillars of rock, that stand and hang)
		if burns(land, 1.0, at.x, at.y):
			return {}
		tall = mini(3 + int(big * big * big * 30.0), h.y - h.x - 5)
		return {"at": Vector2(at), "low": h.y if hangs else h.x, "tall": tall, "up": -1 if hangs else 1, "wide": 1.6 + tall * 0.11, "lean": Vector2.ZERO, "block": TerrainGenerator.EMBER_ROCK}
	var lean := Vector2.from_angle(TAU * TerrainGenerator.roll(salt ^ 5, cx, cz)) * (0.12 + 0.28 * TerrainGenerator.roll(salt ^ 6, cx, cz))
	return {"at": Vector2(at), "low": h.y if hangs else h.x, "tall": tall, "up": -1 if hangs else 1, "wide": 1.1 + tall * 0.085, "lean": lean,
		"block": TerrainGenerator.ROSE_CRYSTAL if (land.noise as FastNoiseLite).get_noise_2d(at.x * 1.4, at.y * 1.4 + 800.0) > 0.12 else TerrainGenerator.RING_CRYSTAL}


static func grow_crystal(c: Dictionary, x: int, z: int, h: Vector2i, parts: Dictionary) -> void:
	var off := Vector2(x, z) - (c.at as Vector2)
	var tall := int(c.tall)
	var wide := float(c.wide)
	if off.length() > wide + tall * 0.42 + 1.0:
		return
	var lean: Vector2 = c.lean
	for i in range(-2, tall + 1):
		var thick := wide * (1.0 - maxf(0.0, (i - tall * 0.6) / (tall * 0.4 + 0.5)))
		var from := off - lean * i
		if maxf(absf(from.x + from.y * 0.5), absf(from.y)) <= thick:  # (six-sided, near enough)
			var y := int(c.low) + i * int(c.up)
			if y > h.x - 3 and y < h.y + 3:
				parts[y] = c.block


## The ore in the 16 x 16 columns from x0, z0 on, wherever there is rock for it: z * 16 + x -> {y: what it is where it is cool}. One vein to a cube of
## VEIN_CELL at most, a few blocks each.
static func veins(world_seed: int, x0: int, z0: int) -> Dictionary:
	var out := {}
	for cx in range(floori(float(x0 - 2) / VEIN_CELL), floori(float(x0 + 17) / VEIN_CELL) + 1):
		for cz in range(floori(float(z0 - 2) / VEIN_CELL), floori(float(z0 + 17) / VEIN_CELL) + 1):
			for cy in range(floori(float(Underhaven.LAKE - 32) / VEIN_CELL), floori(float(Underhaven.TUNNEL_TOP) / VEIN_CELL)):
				var salt := world_seed ^ 0x3e11 ^ (cy * 7919)
				var r := TerrainGenerator.roll(salt, cx, cz)
				if r > VEINS:
					continue
				var spot := Vector3(cx, cy, cz) * VEIN_CELL + Vector3(3.0 + 3.0 * TerrainGenerator.roll(salt ^ 1, cx, cz), 3.0 + 3.0 * TerrainGenerator.roll(salt ^ 2, cx, cz), 3.0 + 3.0 * TerrainGenerator.roll(salt ^ 3, cx, cz))
				var ore := TerrainGenerator.SUNSTONE_ORE if r < VEINS * 0.65 else TerrainGenerator.MOONSILVER_ORE
				for x in range(maxi(x0, floori(spot.x) - 1), mini(x0 + 16, floori(spot.x) + 3)):
					for z in range(maxi(z0, floori(spot.z) - 1), mini(z0 + 16, floori(spot.z) + 3)):
						for y in range(floori(spot.y) - 1, floori(spot.y) + 3):
							if spot.distance_to(Vector3(x, y, z)) < 1.9 - 0.6 * TerrainGenerator.roll(salt ^ (y * 613), x, z):
								var i := (z - z0) * 16 + x - x0
								if not out.has(i):
									out[i] = {}
								out[i][y] = ore
	return out
