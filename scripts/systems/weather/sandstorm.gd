class_name Sandstorm
extends RefCounted
## S27-1: the sandstorms of Sandhallow, from the seed and the clock all peers share: when one comes, which way its wall goes, how hard it blows where
## somebody stands, and what it covers and lays bare. Pure functions. SandSync goes by them.

## From one to the next (seconds), how fast the wall goes, how deep the storm behind it is, and from how far beyond the land it is seen to come.
const EVERY := 330.0
const SPEED := 10.0
const DEPTH := 330.0
const AHEAD := 170.0
## How hard it pushes, and how near a wall has to be to stand in its lee.
const PUSH := 5.2
const LEE := 4
const ROOF := 9
## Half as wide as what it lays bare over a roof.
const BARES := 2

## There are none any more (the spring runs: a later step).
static var calm := false


static func lasts() -> float:
	return (AHEAD + Sandhallow.REACH * 2.0 + DEPTH) / SPEED


## Which storm it is at `seconds` (or the last one).
static func number(seconds: float) -> int:
	return floori(seconds / EVERY)


static func way(world_seed: int, n: int) -> Vector3:
	var a := TerrainGenerator.roll(world_seed ^ 0x5707, n, 17) * TAU
	return Vector3(cos(a), 0, sin(a))


## How far the wall has come at `seconds`, along its way from the middle of the land; INF when there is no storm.
static func front(seconds: float) -> float:
	var t := fposmod(seconds, EVERY)
	return INF if calm or t > lasts() else t * SPEED - AHEAD - Sandhallow.REACH


## 0 to 1: how much of the storm is at `at`.
static func amount(world_seed: int, at: Vector3, seconds: float) -> float:
	var f := front(seconds)
	if f == INF:
		return 0.0
	var c := Sandhallow.center(world_seed)
	var off := Vector3(at.x - c.x, 0, at.z - c.y)
	var behind := f - off.dot(way(world_seed, number(seconds)))
	var out := 1.0 - smoothstep(Sandhallow.REACH - 12.0, Sandhallow.REACH + 30.0, off.length())
	return smoothstep(0.0, 14.0, behind) * (1.0 - smoothstep(DEPTH - 60.0, DEPTH, behind)) * out


## How long until the wall is at `at`, in seconds; negative once it has passed; INF when none is on its way.
static func until(world_seed: int, at: Vector3, seconds: float) -> float:
	var f := front(seconds)
	if f == INF:
		return INF
	var c := Sandhallow.center(world_seed)
	return (Vector3(at.x - c.x, 0, at.z - c.y).dot(way(world_seed, number(seconds))) - f) / SPEED


## Whether somebody at `at` (feet) stands in the lee of something, or under a roof. `solid`: Callable(cell) -> bool.
static func sheltered(at: Vector3, blows: Vector3, solid: Callable) -> bool:
	var feet := Vector3i((at + Vector3(0, 0.3, 0)).floor())
	for y in range(2, ROOF):
		if solid.call(feet + Vector3i(0, y, 0)):
			return true
	for k in range(1, LEE + 1):
		var p := at + Vector3(0, 1.1, 0) - blows * k
		if solid.call(Vector3i(p.floor())):
			return true
	return false


## How the wind pushes at `at`, if nothing is before it: in gusts.
static func push(world_seed: int, at: Vector3, seconds: float) -> Vector3:
	var a := amount(world_seed, at, seconds)
	if a <= 0.02:
		return Vector3.ZERO
	var gusts := 0.62 + 0.38 * sin(seconds * 1.9) * sin(seconds * 0.73 + 1.0)
	return way(world_seed, number(seconds)) * a * gusts * PUSH


## The sand that storm `n` blows off one of the buried roofs: [cells], the highest first. The next one covers it again.
static func bares(world_seed: int, n: int) -> Array[Vector3i]:
	var low: Array = []
	var hs := Sandhallow.houses(world_seed)
	for g: Vector2i in hs:
		if not hs[g].tower and g != Sandhallow.HALL and absi(g.x) + absi(g.y) >= 2:
			low.append(hs[g])
	var out: Array[Vector3i] = []
	if low.is_empty():
		return out
	var h: Dictionary = low[int(TerrainGenerator.roll(world_seed ^ 0xba4e, n, 3) * low.size()) % low.size()]
	var roof := Sandhallow.STREET + int(h.high)
	for dx in range(-9, 10):
		for dz in range(-9, 10):
			var at: Vector2i = h.at + Vector2i(dx, dz)
			var far := maxi(absi(dx), absi(dz)) - BARES
			for y in range(TerrainGenerator.height_at(world_seed, at.x, at.y), roof, -1):
				if y - roof > far and TerrainGenerator.block_at(world_seed, at.x, y, at.y) == TerrainGenerator.SAND:
					out.append(Vector3i(at.x, y, at.y))
	out.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y > b.y)
	return out


## What a storm covers again: of the places in `edits` (cell -> block) that were sand once and are empty now, those that have nothing built near them, the
## lowest first. `keep`: places it leaves alone (S27-2: the watchers that look at one another). `was`: Callable(cell) -> int: what the land itself has there.
static func covers(edits: Dictionary, was: Callable, keep: Array[Vector3] = []) -> Array[Vector3i]:
	var built := {}
	for cell: Vector3i in edits:
		if int(edits[cell]) != TerrainGenerator.AIR and int(edits[cell]) != TerrainGenerator.SAND:
			built[cell / 4] = true
	var out: Array[Vector3i] = []
	for cell: Vector3i in edits:
		if int(edits[cell]) != TerrainGenerator.AIR or int(was.call(cell)) != TerrainGenerator.SAND:
			continue
		var near := keep.any(func(k: Vector3) -> bool: return Vector3(cell).distance_to(k) < 5.5)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					near = near or built.has(cell / 4 + Vector3i(dx, dy, dz))
		if not near:
			out.append(cell)
	out.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
	return out
