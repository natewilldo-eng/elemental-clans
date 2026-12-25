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


# --- S8-7: riding in it, and its last flight ----------------------------------------------------------

## How long a ride takes, and how long it takes to get up to speed (seconds).
const RIDE_SECONDS := 84.0
const RIDE_START := 9.0
## First it goes straight up, and at the end straight down, for so long: there are trees about.
const RIDE_LIFT := 3.5
## This far above the highest ground on its way it flies.
const RIDE_ABOVE := 30.0
const RIDE_ROUNDS := [120.0, 100.0, 140.0, 80.0]


## The round it flies from `pos` (facing `yaw`) and back again, clear of hills and floating islands. The same on every peer.
static func route(world_seed: int, pos: Vector3, yaw: float) -> Dictionary:
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var right := ahead.cross(Vector3.UP)
	var best: Dictionary = {}
	for radius: float in RIDE_ROUNDS:
		for side: float in [1.0, -1.0]:
			var r := {"pos": pos, "yaw": yaw, "side": side, "radius": radius, "center": pos + right * side * radius, "top": pos.y + RIDE_ABOVE}
			var free := true
			for i in 72:
				var p := _round(r, TAU * i / 72.0)
				var x := floori(p.x)
				var z := floori(p.z)
				r.top = maxf(r.top, maxf(TerrainGenerator.height_at(world_seed, x, z), TerrainGenerator.SEA_LEVEL) + RIDE_ABOVE)
				free = free and SkyIslands.at(world_seed, x, z).is_empty()
			if free:
				return r
			if best.is_empty():
				best = r
	return best


static func _round(r: Dictionary, turned: float) -> Vector3:
	var center: Vector3 = r.center
	return center + ((r.pos as Vector3) - center).rotated(Vector3.UP, -float(r.side) * turned)


## How far round it is (0..TAU) `t` seconds after it left: slowly at first and at the end.
static func _turned(t: float) -> float:
	t = clampf(t - RIDE_LIFT, 0.0, RIDE_SECONDS - 2.0 * RIDE_LIFT)
	var long := RIDE_SECONDS - 2.0 * RIDE_LIFT
	var all := long - RIDE_START
	var gone := t - RIDE_START / 2.0
	if t < RIDE_START:
		gone = t * t / (2.0 * RIDE_START)
	elif t > all:
		gone = all - pow(long - t, 2.0) / (2.0 * RIDE_START)
	return TAU * clampf(gone / all, 0.0, 1.0)


static func _ride_height(r: Dictionary, t: float) -> float:
	return lerpf((r.pos as Vector3).y, r.top, smoothstep(0.0, 14.0, t) * (1.0 - smoothstep(RIDE_SECONDS - 15.0, RIDE_SECONDS - 0.3, t)))


## Which way it faces `t` seconds after it left.
static func heading(r: Dictionary, t: float) -> float:
	return float(r.yaw) - float(r.side) * _turned(t)


## Where it is `t` seconds after it left: nose up as it climbs, leaning into its turn.
static func on_route(r: Dictionary, t: float) -> Transform3D:
	var p := _round(r, _turned(t))
	p.y = _ride_height(r, t)
	var on := smoothstep(0.0, RIDE_START, t) * (1.0 - smoothstep(RIDE_SECONDS - RIDE_START, RIDE_SECONDS - 0.5, t))
	var climbs := _ride_height(r, minf(t + 0.25, RIDE_SECONDS)) - _ride_height(r, maxf(t - 0.25, 0.0))
	climbs *= smoothstep(0.0, 2.0, t) * (1.0 - smoothstep(RIDE_SECONDS - 2.5, RIDE_SECONDS - 0.2, t))  # (level on the ground)
	p.y += sin(t * 1.3) * 0.35 * on
	return Transform3D(Basis(Vector3.UP, heading(r, t)) * Basis(Vector3.RIGHT, clampf(climbs * 0.12, -0.3, 0.3)) * Basis(Vector3.BACK, -float(r.side) * 0.1 * on), p)


## Its flight on the last night of the season: twice round over whoever stands at `anchor`, and away.
static func farewell(anchor: Vector3, day: int, share: float) -> Dictionary:
	var a := day * 2.4 + minf(share, 0.75) / 0.75 * TAU * 2.0
	var yaw := PI - a
	var p := anchor + Vector3(cos(a) * 34.0, 22.0 + sin(share * 30.0) * 0.6, sin(a) * 34.0)
	if share > 0.75:
		var gone := (share - 0.75) / 0.25
		p += Vector3.FORWARD.rotated(Vector3.UP, yaw) * gone * 200.0 + Vector3(0, gone * gone * 90.0, 0)
	return {"pos": p, "yaw": wrapf(yaw, -PI, PI)}
