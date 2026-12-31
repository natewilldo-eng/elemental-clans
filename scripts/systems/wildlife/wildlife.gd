class_name Wildlife
extends RefCounted
## S5-9: creatures that are just life, not pets: butterflies over meadow flowers, crabs on the beach, fish
## in lakes and the sea, and small flocks of birds that fly from treetop to treetop. Pure functions of the
## seed and the shared clock, so every peer has the same ones in the same places and nothing is sent.
## WildlifeView draws them (and has them scatter from players). They never touch pets or players.
##
## The world is cut into cells for each kind; in_cell() gives who lives in one:
##   {kind, home: Vector3, phase: 0..1, size, tint: Color, roam: blocks,
##    a, b: Vector3 (birds: their two perches), lag: 0..1 (birds: how far behind the first of the flock)}

const BUTTERFLY := "butterfly"
const CRAB := "crab"
const FISH := "fish"
const BIRD := "bird"
# (Not const, so they may be read anywhere: see Ruins.AROUND.)
static var KINDS: Array[String] = [BUTTERFLY, CRAB, FISH, BIRD]
## Blocks along a cell's side, and how far from the camera each kind is shown.
static var CELL: Dictionary = {BUTTERFLY: 10, CRAB: 10, FISH: 12, BIRD: 80}
static var RADIUS: Dictionary = {BUTTERFLY: 32.0, CRAB: 34.0, FISH: 34.0, BIRD: 110.0}
## The hours each is about: it comes out over the first hour and goes in over the last. Fish always are.
static var HOURS: Dictionary = {BUTTERFLY: Vector2(7.0, 18.5), CRAB: Vector2(5.5, 21.0), BIRD: Vector2(5.5, 19.5)}
static var TINTS: Dictionary = {
	BUTTERFLY: [Color("#f2a33c"), Color("#f7e27a"), Color("#7fb4ee"), Color("#f4f1ea"), Color("#c98be0"), Color("#ee7f6b")],
	CRAB: [Color("#d9593d"), Color("#e08a4a"), Color("#b9604f")],
	FISH: [Color("#eef4f6"), Color("#f5a03c"), Color("#f2d94e"), Color("#f07f6a")],
	BIRD: [Color("#5f86b8"), Color("#a8714a"), Color("#c9544a"), Color("#6d6f74")]}

const BUTTERFLY_CHANCE := 0.75
const CRAB_CHANCE := 0.5
const FISH_CHANCE := 0.55
const FLOCK_CHANCE := 0.7
const FISH_DEPTH := 2
## A flock's round: perched, over to the other tree, perched, and back (seconds).
const ROUND := 96.0
const PERCHED := 0.36
const FLY_HIGH := 11.0


## Real seconds since midnight on the shared clock, for where(). (Only the host counts days, so they are left out.)
static func seconds(clock: DayClock) -> float:
	return clock.hour / 24.0 * clock.day_length_seconds


## How much of `kind` is about at `hour`: 0 (none) to 1.
static func out_at(kind: String, hour: float) -> float:
	if not HOURS.has(kind):
		return 1.0
	var h: Vector2 = HOURS[kind]
	return clampf(minf(hour - h.x, h.y - hour), 0.0, 1.0)


## Who of `kind` lives in cell `cell` of the world made from `world_seed`.
static func in_cell(world_seed: int, kind: String, cell: Vector2i) -> Array:
	match kind:
		BUTTERFLY:
			return _butterflies(world_seed, cell)
		CRAB:
			return _crabs(world_seed, cell)
		FISH:
			return _fish(world_seed, cell)
		BIRD:
			return _flock(world_seed, cell)
	return []


static func _roll(world_seed: int, cell: Vector2i, n: int) -> float:
	return TerrainGenerator.roll(world_seed ^ (0x3c6ef372 + n * 7919), cell.x, cell.y)


static func _spot(world_seed: int, kind: String, cell: Vector2i, n: int) -> Vector2i:
	var size: int = CELL[kind]
	return cell * size + Vector2i(int(_roll(world_seed, cell, n) * size), int(_roll(world_seed, cell, n + 1) * size))


static func _one(world_seed: int, kind: String, cell: Vector2i, n: int, home: Vector3, roam: float) -> Dictionary:
	var tints: Array = TINTS[kind]
	return {"kind": kind, "home": home, "phase": _roll(world_seed, cell, 100 + n), "size": 0.85 + 0.3 * _roll(world_seed, cell, 130 + n),
		"tint": tints[int(_roll(world_seed, cell, 160 + n) * tints.size())], "roam": roam}


static func _butterflies(world_seed: int, cell: Vector2i) -> Array:
	var out: Array = []
	if _roll(world_seed, cell, 0) >= BUTTERFLY_CHANCE:
		return out
	for i in 5:
		var c := _spot(world_seed, BUTTERFLY, cell, 1 + i * 2)
		var col := TerrainGenerator.column_at(world_seed, c.x, c.y)
		if TerrainGenerator.block_in_column(col, c.x, int(col.h) + 1, c.y) != TerrainGenerator.FLOWER:
			continue
		if TerrainGenerator.biome_at(world_seed, c.x, c.y) != "meadow":
			continue
		out.append(_one(world_seed, BUTTERFLY, cell, i, Vector3(c.x + 0.5, int(col.h) + 2.1, c.y + 0.5), 1.1))
		if out.size() == 2:
			break
	return out


static func _crabs(world_seed: int, cell: Vector2i) -> Array:
	var out: Array = []
	if _roll(world_seed, cell, 20) >= CRAB_CHANCE:
		return out
	var mid := cell * int(CELL[CRAB])
	if TerrainGenerator.biome_at(world_seed, mid.x, mid.y) != "coast":
		return out
	for i in 3:
		var c := _spot(world_seed, CRAB, cell, 21 + i * 2)
		var col := TerrainGenerator.column_at(world_seed, c.x, c.y)
		var h: int = col.h
		var on := TerrainGenerator.block_in_column(col, c.x, h, c.y)
		if h < TerrainGenerator.SEA_LEVEL or h > TerrainGenerator.SEA_LEVEL + 4 or not (on == TerrainGenerator.SAND or on == TerrainGenerator.SHELL_SAND):
			continue
		if TerrainGenerator.block_in_column(col, c.x, h + 1, c.y) != TerrainGenerator.AIR:
			continue
		out.append(_one(world_seed, CRAB, cell, i, Vector3(c.x + 0.5, h + 1.0, c.y + 0.5), 0.32))
	return out


## The highest water block in column x, z if at least `depth` deep, else null.
static func water_top(world_seed: int, x: int, z: int, depth: int) -> Variant:
	var col := TerrainGenerator.column_at(world_seed, x, z)
	if not col.get("water", false):
		return null
	var level := int(col.get("level", TerrainGenerator.SEA_LEVEL))
	return level if level - int(col.h) >= depth and TerrainGenerator.block_in_column(col, x, level - 1, z) == TerrainGenerator.WATER else null


static func _fish(world_seed: int, cell: Vector2i) -> Array:
	var out: Array = []
	if _roll(world_seed, cell, 40) >= FISH_CHANCE:
		return out
	var c := _spot(world_seed, FISH, cell, 41)
	var top: Variant = water_top(world_seed, c.x, c.y, FISH_DEPTH)
	if top == null or Bellhaven.near(world_seed, Vector3(c.x, 0, c.y)):  # (DeepView has the shoals round Bellhaven)
		return out
	# A shoal, circling where there is water all round.
	for r: int in [2, 1]:
		var fits := true
		for dx: int in [-r, 0, r]:
			for dz: int in [-r, 0, r]:
				var there: Variant = water_top(world_seed, c.x + dx, c.y + dz, FISH_DEPTH)
				fits = fits and there != null and int(there) == int(top)
		if fits:
			for i in 3 + int(_roll(world_seed, cell, 43) * 3.0):
				var f := _one(world_seed, FISH, cell, i, Vector3(c.x + 0.5, int(top) - 0.45 - 0.5 * _roll(world_seed, cell, 50 + i), c.y + 0.5), r * 0.85)
				f.tint = TINTS[FISH][int(_roll(world_seed, cell, 44) * 4.0)]  # one shoal, one kind
				f.phase = _roll(world_seed, cell, 45) + i * 0.055
				out.append(f)
			break
	return out


static func _flock(world_seed: int, cell: Vector2i) -> Array:
	var out: Array = []
	if _roll(world_seed, cell, 60) >= FLOCK_CHANCE:
		return out
	var perches := _perches(world_seed, cell)
	if perches.size() < 2:
		return out
	var from: Vector3 = perches[0]
	var to: Vector3 = perches[1]
	for i in 3 + int(_roll(world_seed, cell, 61) * 4.0):
		var a: Variant = _beside(world_seed, from, i)
		var b: Variant = _beside(world_seed, to, i)
		if a == null or b == null:
			continue
		var bird := _one(world_seed, BIRD, cell, i, a, 0.0)
		bird.tint = TINTS[BIRD][int(_roll(world_seed, cell, 62) * 4.0)]
		bird.phase = _roll(world_seed, cell, 63)
		bird.merge({"a": a, "b": b, "lag": i * 0.006})
		out.append(bird)
	return out


## Two places far apart in the cell to perch: a roof if a structure stands there, else treetops.
static func _perches(world_seed: int, cell: Vector2i) -> Array:
	var size: int = CELL[BIRD]
	var out: Array = []
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		var c := p.center()
		if not p.structure.embedded and Vector2i(floori(c.x / size), floori(c.z / size)) == cell and out.is_empty():
			var roof: Variant = _top_at(world_seed, floori(c.x), floori(c.z), p.origin.y + p.structure.size.y)
			if roof != null:
				out.append(roof)
	var trees := size / TerrainGenerator.TREE_CELL
	for i in 14:
		if out.size() == 2:
			break
		var tx := cell.x * trees + int(_roll(world_seed, cell, 64 + i * 2) * trees)
		var tz := cell.y * trees + int(_roll(world_seed, cell, 65 + i * 2) * trees)
		var t := TerrainGenerator.tree_in_cell(world_seed, tx, tz)
		if t.is_empty():
			continue
		var top := TerrainGenerator.tree_top(t) if t.has("kind") else int(t.base) + int(t.height)
		var at: Variant = _top_at(world_seed, int(t.x), int(t.z), top + 1)
		if at != null and (out.is_empty() or (out[0] as Vector3).distance_to(at) > 20.0):
			out.append(at)
	return out


## Bird `i`'s own place around `at`, on whatever is highest there (within 3 blocks of it), or null.
static func _beside(world_seed: int, at: Vector3, i: int) -> Variant:
	if i == 0:
		return at
	var c := Vector2i(floori(at.x), floori(at.z)) + Vector2i([1, -1, 0, 0, 1, -1][(i - 1) % 6], [0, 0, 1, -1, 1, -1][(i - 1) % 6])
	return _top_at(world_seed, c.x, c.y, floori(at.y) + 1, 4)


## Standing on the highest solid block of column x, z, looking down from `from`, or null.
static func _top_at(world_seed: int, x: int, z: int, from: int, deep := 14) -> Variant:
	var col := TerrainGenerator.column_at(world_seed, x, z)
	for y in range(from, from - deep, -1):
		if BuildingController.is_solid(TerrainGenerator.block_in_column(col, x, y, z)):
			return Vector3(x + 0.5, y + 1.0, z + 0.5) if y < from else null
	return null


## Where creature `c` is at `t` (seconds()): {at: Vector3, yaw, moving: 0..1}. Undisturbed, that is.
static func where(c: Dictionary, t: float) -> Dictionary:
	var p: float = c.phase * TAU
	var home: Vector3 = c.home
	var roam: float = c.roam
	match String(c.kind):
		BUTTERFLY:
			var at := home + Vector3(sin(t * 0.43 + p) + 0.4 * sin(t * 1.3 + p * 2.0), 0.0, cos(t * 0.37 + p * 1.7) + 0.4 * cos(t * 1.1 + p)) * roam * 0.7
			at.y += 0.3 * sin(t * 0.9 + p) + 0.08 * sin(t * 6.0 + p)
			return {"at": at, "yaw": t * 0.4 + p + sin(t * 0.7 + p), "moving": 1.0}
		CRAB:
			# A few sideways steps, a wait, and back.
			var u := fposmod(t / 7.0 + c.phase, 1.0)
			var s := smoothstep(0.35, 0.5, u) - smoothstep(0.85, 1.0, u)
			var along := Vector3(cos(p), 0, sin(p))
			return {"at": home + along * (s - 0.5) * 2.0 * roam, "yaw": -p, "moving": 1.0 if (u > 0.35 and u < 0.5) or u > 0.85 else 0.0}
		FISH:
			# Round and round, now quick, now slow.
			var a := t * 0.35 + 0.9 * sin(t * 0.31 + p * 0.2) + p
			var r := roam * (0.75 + 0.25 * sin(t * 0.23 + p))
			return {"at": home + Vector3(cos(a) * r, 0.08 * sin(t * 0.8 + p), sin(a) * r), "yaw": -a + PI, "moving": 0.6}
	var u := fposmod(t / ROUND + c.phase - float(c.lag), 1.0)
	var half := fposmod(u, 0.5) * 2.0
	var from: Vector3 = c.a if u < 0.5 else c.b
	var to: Vector3 = c.b if u < 0.5 else c.a
	var face := atan2(-(to.x - from.x), -(to.z - from.z))
	if half < PERCHED * 2.0:
		return {"at": from, "yaw": face + 1.2 * sin(floorf(t / 4.0 + c.lag * 900.0) * 2.4), "moving": 0.0}
	var way := (half - PERCHED * 2.0) / (1.0 - PERCHED * 2.0)
	var s := smoothstep(0.0, 1.0, way)
	var aside: Vector3 = Vector3(to.z - from.z, 0, from.x - to.x).normalized() * sin(PI * s) * (6.0 + c.lag * 120.0)
	return {"at": from.lerp(to, s) + Vector3(0, sin(PI * s) * (FLY_HIGH + 0.6 * absf(to.y - from.y)), 0) + aside, "yaw": face - 0.5 * cos(PI * s), "moving": 1.0}


## Whether what creature `c` lives on is still there now it is at `at` (`block_at`: Callable(cell) -> block):
## players may have picked the flower, drained the pond, dug up the sand or felled the tree.
static func still_there(c: Dictionary, at: Vector3, block_at: Callable) -> bool:
	var cell := Vector3i(at.floor())
	match String(c.kind):
		BUTTERFLY:
			return int(block_at.call(Vector3i((c.home as Vector3).floor()) + Vector3i.DOWN)) == TerrainGenerator.FLOWER
		FISH:
			return BlockLibrary.is_water(int(block_at.call(cell)))
	return BuildingController.is_solid(int(block_at.call(Vector3i((at + Vector3(0, 0.1, 0)).floor()) + Vector3i.DOWN))) \
		and not BuildingController.is_solid(int(block_at.call(Vector3i((at + Vector3(0, 0.1, 0)).floor()))))
