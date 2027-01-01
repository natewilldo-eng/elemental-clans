class_name SandTrials
extends RefCounted
## S27-2: the three places to solve in Sandhallow, each for one key to its spring: the avenue of the watchers, the filling hall and the skiff run. Where
## everything for them is and how it goes, from the seed and the clock of the storms. Pure functions. The host goes by them (DuneSync), DuneView draws them.

const WATCH := 0
const HALL := 1
const RUN := 2
const COUNT := 3
# The watchers: how tall, and how many ways each can face.
const WATCHERS := 6
const TALL := 4.6
const WAYS := 8
# The hall: how high the sand must have carried somebody; how far below and above a niche it may be for its bar; how long a bar holds the sand.
const TOP := 22.0
const BEFORE := 1.3
const AFTER := 2.3
const HOLDS := 2.5
const DRAINS := 3.5
const BARS := 3
## How near to a spout of sand somebody is swept along, and how hard.
const SPOUT := 1.25
const SWEEPS := 9.0
# The run: how near one must pass the middle of a gate, and how far behind the storm is when it starts.
const GATE := 5.5
const BEHIND := 26.0
const PARTS := 3

static var _gates: Array[float] = [3.32, 3.64, 4.28, 4.95, 5.62, 5.83]
static var _asides: Array[float] = [0.0, -4.0, 4.0, -4.0, 3.5, 0.0]


static func _way(world_seed: int) -> Vector3:
	var f := Sandhallow.face(world_seed)
	return Vector3(f.x, 0, f.y)


# --- The avenue of the watchers -----------------------------------------------------------------

## Whom watcher `i` belongs with: the one at the other end of the other side. Each pair bears one sign: 0 the sun, 1 the moon, 2 a star.
static func partner(i: int) -> int:
	return WATCHERS - 1 - i


static func sign_of(i: int) -> int:
	return i if i < 3 else WATCHERS - 1 - i


## Where a watcher looks that has been turned to `step`.
static func looks(world_seed: int, step: int) -> Vector3:
	return _way(world_seed).rotated(Vector3.UP, step * TAU / WAYS)


static var _goals: Dictionary = {}
static var _spots: Dictionary = {}


## The step at which watcher `i` looks at its partner.
static func goal(world_seed: int, i: int) -> int:
	if not _goals.has(Vector2i(world_seed, i)):  # (asked many times a frame, and only on the main thread)
		_goals[Vector2i(world_seed, i)] = _goal(world_seed, i)
	return _goals[Vector2i(world_seed, i)]


static func _goal(world_seed: int, i: int) -> int:
	var all := Sandhallow.watchers(world_seed)
	var to := all[partner(i)] - all[i]
	to.y = 0.0
	to = to.normalized()
	var best := 0
	for s in WAYS:
		if looks(world_seed, s).dot(to) > looks(world_seed, best).dot(to):
			best = s
	return best


## How they stood when the sand came: none as it should.
static func first(world_seed: int) -> Array[int]:
	var out: Array[int] = []
	for i in WATCHERS:
		out.append((goal(world_seed, i) + 2 + int(TerrainGenerator.roll(world_seed ^ 0x3a7c, i, 5) * 5.0)) % WAYS)
	return out


static func met(world_seed: int, faces: Array[int], i: int) -> bool:
	return faces[i] == goal(world_seed, i) and faces[partner(i)] == goal(world_seed, partner(i))


## Whether so little sand is left round watcher `i` that it can be turned. `block_at`: Callable(cell) -> int.
static func is_free(world_seed: int, i: int, block_at: Callable) -> bool:
	var at := Vector3i(Sandhallow.watchers(world_seed)[i].floor())
	var left := 0
	for x in range(-1, 2):
		for z in range(-1, 2):
			for y in range(0, 3):
				left += 1 if int(block_at.call(at + Vector3i(x, y, z))) != TerrainGenerator.AIR else 0
	return left <= 5


# --- The filling hall ---------------------------------------------------------------------------

## The middle of its floor.
static func hall(world_seed: int) -> Vector3:
	var m := Sandhallow.middle(world_seed) + Sandhallow.HALL * Sandhallow.PITCH
	return Vector3(m.x + 0.5, Sandhallow.STREET + 1.0, m.y + 0.5)


static func in_hall(world_seed: int, at: Vector3) -> bool:
	var off := at - hall(world_seed)
	return maxf(absf(off.x), absf(off.z)) < Sandhallow.HALL_HALF - 0.3 and off.y > -1.0 and off.y < Sandhallow.HALL_HIGH


## In it, or in one of its niches.
static func in_niche(world_seed: int, at: Vector3) -> bool:
	for i in BARS:
		if Sandhallow.niche(world_seed, i).distance_to(at + Vector3(0, 0.5, 0)) < 2.4:
			return true
	return false


static func bar(world_seed: int, i: int) -> Vector3:
	var way := Sandhallow.niche_way(i)
	return Sandhallow.niche(world_seed, i) + Vector3(way.x * 0.2, 1.3, way.y * 0.2)


static func niche_high(i: int) -> float:
	return float(Sandhallow._niches[i])


static func can_pull(i: int, level: float) -> bool:
	return i < BARS and level > niche_high(i) - BEFORE and level < niche_high(i) + AFTER


## The sand stands too high for the next bar.
static func too_late(i: int, level: float) -> bool:
	return i < BARS and level >= niche_high(i) + AFTER


## How fast it rises (blocks a second) after so many bars.
static func rises(bars: int, hard: float) -> float:
	return (0.62 + 0.13 * bars) * hard


## Where the two spouts of sand come down now, from the middle of the hall. They go round, one against the other.
static func spouts(seconds: float, bars: int) -> Array[Vector3]:
	var a := seconds * (0.55 + 0.16 * bars)
	return [Vector3(cos(a), 0, sin(a)) * 3.6, Vector3(cos(-a * 0.8 + 2.0), 0, sin(-a * 0.8 + 2.0)) * (2.0 + 1.4 * sin(seconds * 0.37))]


# --- The skiff run ------------------------------------------------------------------------------

static func gates() -> int:
	return _gates.size()


static func gate(world_seed: int, i: int) -> Vector3:
	return Sandhallow.run_at(world_seed, _gates[i], _asides[i])


## Which way the run goes there (along the ground).
static func along(world_seed: int, turn: float) -> Vector3:
	var d := Vector2(Sandhallow.face(world_seed)).rotated(turn + PI / 2.0)
	return Vector3(d.x, 0, d.y)


static func gate_turn(i: int) -> float:
	return _gates[i]


## Where the skiff stands before the start, and which way it faces there.
static func stand(world_seed: int) -> Vector3:
	return Sandhallow.run_at(world_seed, Sandhallow.RUN_FROM - 0.15)


static func stand_yaw(world_seed: int) -> float:
	var d := along(world_seed, Sandhallow.RUN_FROM - 0.15)
	return atan2(-d.x, -d.z)


static func wreck(world_seed: int) -> Vector3:
	return Sandhallow.run_at(world_seed, Sandhallow.RUN_FROM - 0.17, -6.5)


## How far along the run (blocks from its start) somebody at `at` is.
static func along_run(world_seed: int, at: Vector3) -> float:
	var off := Vector2(at.x, at.z) - Sandhallow.center(world_seed)
	var turn := fposmod(Vector2(Sandhallow.face(world_seed)).angle_to(off), TAU)
	return (turn - Sandhallow.RUN_FROM) * Sandhallow.RUN


static func run_long() -> float:
	return (Sandhallow.RUN_TO - Sandhallow.RUN_FROM) * Sandhallow.RUN


## Down in one of the canyons.
static func fallen(at: Vector3) -> bool:
	return at.y < Sandhallow.GAP_FLOOR + 2.2


## Where the three parts of the skiff lie: its mast on the roof of a tower, its sail in a house of the buried city, its runner where there seems to be water.
static func part(world_seed: int, i: int) -> Vector3:
	if not _spots.has(Vector2i(world_seed, i)):
		_spots[Vector2i(world_seed, i)] = _part(world_seed, i)
	return _spots[Vector2i(world_seed, i)]


static func _part(world_seed: int, i: int) -> Vector3:
	var hs := Sandhallow.houses(world_seed)
	if i == 2:
		var all := Sandhallow.pools(world_seed)
		var p := all[all.size() / 2]
		return Vector3(p.x, TerrainGenerator.height_at(world_seed, floori(p.x), floori(p.z)) + 1.0, p.z)
	for g: Vector2i in hs:
		var h: Dictionary = hs[g]
		if i == 0 and h.tower:
			return Vector3(h.at.x - 0.5, Sandhallow.STREET + int(h.high) + 1.0, h.at.y + 0.5)
		if i == 1 and not h.tower and g != Sandhallow.HALL and absi(g.x) + absi(g.y) == 3:
			return Vector3(h.at.x - int(h.half) + 1.5, Sandhallow.STREET + 1.0, h.at.y - int(h.half) + 1.5)
	return Vector3.INF


# --- All of them --------------------------------------------------------------------------------

## The stone lid of the spring, where the keys go.
static func lid(world_seed: int) -> Vector3:
	var m := Sandhallow.middle(world_seed)
	return Vector3(m.x + 0.5, Sandhallow.STREET + 3.0, m.y + 0.5)


## Where trial `i` is, for its thanks and for who hears of it.
static func spot(world_seed: int, i: int) -> Vector3:
	match i:
		WATCH:
			return Sandhallow.watchers(world_seed)[1].lerp(Sandhallow.watchers(world_seed)[4], 0.5)
		HALL:
			return hall(world_seed)
	return gate(world_seed, gates() - 1)


## Which trial somebody at `at` is at, or -1.
static func at_trial(world_seed: int, at: Vector3) -> int:
	var h := hall(world_seed)
	if maxf(absf(at.x - h.x), absf(at.z - h.z)) < Sandhallow.HALL_HALF + 3.5:
		return HALL
	var off := Vector2(at.x, at.z) - Sandhallow.center(world_seed)
	var way := Vector2(Sandhallow.face(world_seed))
	var on := off.dot(way)
	if on > 36.0 and on < 78.0 and absf(off.dot(way.orthogonal())) < 20.0:
		return WATCH
	if Sandhallow.on_run(world_seed, Vector2i(Vector2(at.x, at.z).floor()), 5.0) or at.distance_to(wreck(world_seed)) < 18.0:
		return RUN
	return -1


## What can be used (right click), or null: "watcher0".."5", "sand" (the dial in the hall), "bar0".."2", "part0".."2", "wreck", "lid".
static func thing(world_seed: int, what: String) -> Variant:
	if what == "sand":
		return hall(world_seed) + Vector3(0, 1.0, 0)
	if what == "wreck":
		return wreck(world_seed) + Vector3(0, 0.8, 0)
	if what == "lid":
		return lid(world_seed)
	if what.length() < 2:
		return null
	var n := what.right(1).to_int()
	match what.left(-1):
		"watcher":
			return Sandhallow.watchers(world_seed)[n] + Vector3(0, 2.4, 0) if n < WATCHERS else null
		"bar":
			return bar(world_seed, n) if n < BARS else null
		"part":
			return part(world_seed, n) + Vector3(0, 0.5, 0) if n < PARTS else null
	return null


## Who comes near so many players out there.
static func pack(players: int, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(players, 1, 4) - 1
	if rng.randf() < 0.5:
		for i in 1 + int(rng.randf() < 0.4) + more:
			out.append(SandFoes.DELVER)
	else:
		out.append(SandFoes.HOUND)
		for i in SandFoes.FALSE_ONES:
			out.append(SandFoes.SHIMMER)
		if more > 1:
			out.append(SandFoes.DELVER)
	return out
