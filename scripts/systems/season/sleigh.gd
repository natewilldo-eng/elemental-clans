class_name Sleigh
extends RefCounted
## S7-0: the broken sleigh of the Christmas season: what mending it takes, where it comes down and where its reindeer have
## strayed to, how one walks after whoever leads it, and when it flies. Pure functions; SleighSync is the host doing it.

const PATH := "res://data/sleigh.json"
## How far from the players it comes down (blocks), and how far from it the reindeer have strayed.
const NEAREST := 40
const FURTHEST := 130
const STRAYED := Vector2(38, 85)
## Where the reindeer stand in front of it (forward is -z), from its middle.
const HARNESS := [Vector3(-0.6, 0, -2.9), Vector3(0.6, 0, -2.9), Vector3(0, 0, -4.6)]
## How far behind its leader the first one walks, and each one after it.
const BEHIND := 2.4
const APART := 1.7
const FASTEST := 11.0
## Further behind than this it takes a short cut (its leader drove off, or was brought to somebody).
const LOST_SIGHT := 40.0
## A step in the trail is noted every so many blocks.
const CRUMB := 0.7
## The hours between which it flies over, on every night of the season.
const FLIES := Vector2(21.0, 21.7)

static var _data: Dictionary = {}
static var _species: PetSpecies


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Sleigh: cannot read %s" % PATH)
	return _data


## The numbers for mending it, as for a jeep.
static func rules(registry: ItemRegistry) -> JeepRules:
	return JeepRules.from_dict({"parts": data().get("parts")}, registry)


static func species() -> PetSpecies:
	if _species == null:
		_species = PetSpecies.from_dict(data().get("look"), "reindeer")
	return _species


static func names() -> Array:
	return data().get("reindeer", [])


## Where something can stand at `x`, `z`, near height `y`: the height of its feet, or null. `block_at`: Callable(Vector3i) -> int.
static func stand(block_at: Callable, x: int, z: int, y: int) -> Variant:
	for up: int in [0, 1, -1, 2, -2, 3, -3]:
		var c := Vector3i(x, y + up, z)
		if BuildingController.is_solid(block_at.call(c + Vector3i.DOWN)) and _open(block_at.call(c)) and _open(block_at.call(c + Vector3i.UP)):
			return c.y
	return null


static func _open(id: int) -> bool:
	return BlockLibrary.walk_through(id) and not BlockLibrary.is_water(id)


## Where it comes down near `around` (x, z): {pos: Vector3 (the ground under its middle), yaw}, or {} if there is no room.
## `block_at` as above; only where nobody has built or dug.
static func place(world_seed: int, year: int, around: Vector2, block_at: Callable) -> Dictionary:
	var first := TerrainGenerator.roll(world_seed ^ 0x51e169, year, 0) * TAU
	var second: Dictionary = {}
	for r in range(NEAREST, FURTHEST, 6):
		for i in 16:
			var a := first + TAU * i / 16.0
			var x := floori(around.x + cos(a) * r)
			var z := floori(around.y + sin(a) * r)
			var y := TerrainGenerator.height_at(world_seed, x, z) + 1
			if y <= TerrainGenerator.SEA_LEVEL + 1 or not _level(world_seed, x, z, y - 1):
				continue
			for turn in 4:
				var yaw := PI / 2.0 * turn
				var step := _fits(world_seed, Vector3i(x, y, z), yaw, block_at)
				if step == 0:
					return {"pos": Vector3(x + 0.5, y, z + 0.5), "yaw": yaw}
				if step == 1 and second.is_empty():
					second = {"pos": Vector3(x + 0.5, y, z + 0.5), "yaw": yaw}
	return second


static func _level(world_seed: int, x: int, z: int, height: int) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if TerrainGenerator.height_at(world_seed, x + dx, z + dz) != height:
				return false
	return true


## Open sky, wild ground as it was made, and a place for each reindeer in front: how many steps up or down those are at
## most (0: all level), or -1 if it does not fit.
static func _fits(world_seed: int, at: Vector3i, yaw: float, block_at: Callable) -> int:
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for dy in range(-1, 6):
				var c := at + Vector3i(dx, dy, dz)
				var id: int = block_at.call(c)
				if id != TerrainGenerator.block_at(world_seed, c.x, c.y, c.z):
					return -1
				if absi(dx) <= 1 and absi(dz) <= 1 and dy == -1 and not id in BlockLibrary.SOIL:
					return -1
				if dy >= 1 and not _open(id):
					return -1
	var most := 0
	for h: Vector3 in HARNESS:
		var p := Vector3(at) + Vector3(0.5, 0, 0.5) + h.rotated(Vector3.UP, yaw)
		var y: Variant = stand(block_at, floori(p.x), floori(p.z), at.y)
		if not y is int or absi(int(y) - at.y) > 1:
			return -1
		most = maxi(most, absi(int(y) - at.y))
	return most


## Where reindeer number `i` has strayed to from a sleigh at `from`: the ground under it.
static func strayed(world_seed: int, year: int, i: int, from: Vector3, block_at: Callable) -> Vector3:
	var a := (TerrainGenerator.roll(world_seed ^ 0xdee4, year, 0) + i / 3.0 + TerrainGenerator.roll(world_seed ^ 0xdee4, year, i + 1) * 0.16) * TAU
	var far := lerpf(STRAYED.x, STRAYED.y, TerrainGenerator.roll(world_seed ^ 0xdee4, year, i + 10))
	for nearer in 20:  # (the sea or a tree may be there: nearer, turning a little)
		var x := floori(from.x + cos(a + nearer * 0.12) * far)
		var z := floori(from.z + sin(a + nearer * 0.12) * far)
		var h := TerrainGenerator.height_at(world_seed, x, z)
		var y: Variant = stand(block_at, x, z, h + 1) if h >= TerrainGenerator.SEA_LEVEL else null
		if y is int:
			return Vector3(x + 0.5, int(y), z + 0.5)
		far = maxf(far - 2.5, 10.0)
	return from + Vector3(0, 0, 3)


## Notes where its leader (feet at `at`) is in `trail`, if they stand on something. `block_at` as above.
static func note_step(trail: Array, at: Vector3, block_at: Callable) -> void:
	if not trail.is_empty() and (trail[-1] as Vector3).distance_to(at) < CRUMB:
		return
	var y: Variant = null
	for down in 3:  # (standing, or in a jump)
		var c := Vector3i(floori(at.x), floori(at.y + 0.1) - down, floori(at.z))
		if BuildingController.is_solid(block_at.call(c + Vector3i.DOWN)) and _open(block_at.call(c)):
			y = c.y
			break
	if y is int:
		trail.append(Vector3(at.x, minf(maxf(at.y, float(y)), float(y) + 0.5), at.z))


## A reindeer at `pos` walks along `trail` until it is `gap` blocks from its end, for `delta` seconds: {pos, speed}.
## Steps it has taken leave the trail.
static func follow(pos: Vector3, trail: Array, gap: float, delta: float) -> Dictionary:
	var length := 0.0
	var from := pos
	for p: Vector3 in trail:
		length += _flat(from, p)
		from = p
	if length <= gap:
		return {"pos": pos, "speed": 0.0}
	if length > LOST_SIGHT:
		var there: Vector3 = trail[-1]
		trail.clear()
		return {"pos": there, "speed": 0.0}
	var speed := clampf((length - gap) * 2.5, 1.0, FASTEST)
	var left := minf(speed * delta, length - gap)
	while left > 0.0 and not trail.is_empty():
		var to: Vector3 = trail[0]
		var way := _flat(pos, to)
		if way <= left:
			pos = to
			left -= way
			trail.pop_front()
		else:
			var y := move_toward(pos.y, to.y, delta * 9.0)
			pos = pos.lerp(to, left / way)
			pos.y = y
			left = 0.0
	return {"pos": pos, "speed": speed}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## The way from `from` to `to` in words: "north-east".
static func way(from: Vector3, to: Vector3) -> String:
	var i := posmod(roundi(atan2(to.x - from.x, from.z - to.z) / (PI / 4.0)), 8)
	return Strings.t("trail.way.%d" % i)


## How far it is across the sky (0..1) at `hour`, or -1 while it is not flying.
static func flight(hour: float) -> float:
	return (hour - FLIES.x) / (FLIES.y - FLIES.x) if hour >= FLIES.x and hour < FLIES.y else -1.0


## Where it is on its way over someone at `anchor`, on day `day`: {pos, yaw}.
static func in_the_sky(anchor: Vector3, day: int, share: float) -> Dictionary:
	var yaw := fposmod(day * 2.4, TAU)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	return {"pos": anchor + ahead * lerpf(-130.0, 130.0, share) + ahead.cross(Vector3.UP) * 14.0 + Vector3(0, 30.0 + sin(share * PI) * 9.0 + sin(share * 40.0) * 0.5, 0), "yaw": yaw}
