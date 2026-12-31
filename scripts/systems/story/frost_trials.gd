class_name FrostTrials
extends RefCounted
## S25-2: what there is to do on the way up Hoarfell (docs/HOARFELL.md): where everything for it is and how the wind goes. Pure functions of the seed,
## of the land and of the clock everybody shares. FrostSync does it. Nothing of it is a block, so the land stays as it is.
##
##   THAW     the first step: four bundles of old climbing gear frozen in ice. A flame from the camp's fire, carried through the wind, melts them free.
##   BELLS    the first crevasses: five bells of ice to ring in one go, on the hook, while the ice it holds in cracks. Rock and rings hold.
##   WINCHES  the third step: three winches to turn between two gusts. The gusts sweep off whoever has no rock before them.
##
## Each gives a piece of the cold beacon on the top: its wick, its lens, its mirror.

const THAW := 0
const BELLS := 1
const WINCHES := 2
const COUNT := 3
const BUNDLES := 4
const BELL_COUNT := 5
const WINCH_COUNT := 3

## A carried flame: how long it burns in still air, and how much faster while one runs, and in a gust (unless one turns one's back to it or stands in the lee).
const FLAME := 40.0
const RUNS := 2.0
const BLOWN := 5.0
const SHIELDS := 0.45
## This near a bundle a flame melts it, in so many seconds; and this near another flame one's own catches fire again.
const MELTS := 3.0
const MELT_SECONDS := 5.0
const LIGHTS := 2.6

## The bells: how near one rings them, and how long there is for all five.
const RINGS := 2.1
## How long ice holds the hook, and when it begins to crack.
const HOLDS := 3.4
const CRACKS_AT := 1.3

## The gusts: every BEAT seconds one of BLOWS seconds, and a warning before it.
const BEAT := 10.0
const BLOWS := 3.0
const WARNS := 1.4
const GUST := 7.0
## The winches: who stands this near turns one, in so many seconds; more hands do it faster. It runs back in a gust, and slowly by itself.
const TURNS := 2.1
const TURN_SECONDS := 9.0
const SLIPS := 0.05
const RUNS_BACK := 0.02
## Behind a boulder: so far, and so wide.
const LEE := 5.0
const BOULDER := 1.35

# (Not const: see Ruins.AROUND.)
static var BUNDLE_TURNS: Array[float] = [0.48, -0.5, 1.02, -1.05]
static var WINCH_TURNS: Array[float] = [1.25, 2.5, 4.25]
static var _known: Dictionary = {}  # seed -> {bundles, bells, winches, boulders}


# --- Where ----------------------------------------------------------------------------------------------

## Where everything is. (Only ever asked on the main thread. Not a copy.)
static func places(world_seed: int) -> Dictionary:
	if _known.has(world_seed):
		return _known[world_seed]
	var bundles: Array[Vector3] = []
	for a in BUNDLE_TURNS:
		bundles.append(_clear(world_seed, 0, a, 65.0, 3.0))
	var winches: Array[Vector3] = []
	var boulders: Array[Vector3] = []
	for a in WINCH_TURNS:
		var w := _clear(world_seed, 2, a, 33.5, 3.2)
		winches.append(w)
		var out := _out(world_seed, w)
		for s: float in [-1.0, 1.0]:
			boulders.append(_beside(world_seed, w, out, Vector3(-out.z, 0, out.x) * s))
	_known[world_seed] = {"bundles": bundles, "bells": _bells(world_seed), "winches": winches, "boulders": boulders}
	return _known[world_seed]


## A place for a boulder a few steps to the side of winch `w`, where nothing else stands.
static func _beside(world_seed: int, w: Vector3, out: Vector3, side: Vector3) -> Vector3:
	var best := w + side * 5.2
	var least := INF
	for far: float in [5.2, 4.6, 5.8, 4.0, 6.4]:
		for back: float in [1.4, 0.6, 2.2, -0.2, 3.0]:
			var b := w - out * back + side * far
			b.y = _ground(world_seed, b)
			var c := Vector2i(floori(b.x), floori(b.z))
			var cost := absf(far - 5.2) + absf(back - 1.4) + absf(b.y - w.y) * 1.5
			for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				cost += (20.0 if d == Vector2i.ZERO else 2.0) if Hoarfell.built(world_seed).has(c + d) else 0.0
			if cost < least:
				least = cost
				best = b
	return best


static func _ground(world_seed: int, p: Vector3) -> float:
	return TerrainGenerator.height_at(world_seed, floori(p.x), floori(p.z)) + 1.0


## Away from the middle of the mountain, along the ground.
static func _out(world_seed: int, at: Vector3) -> Vector3:
	var c := Hoarfell.center(world_seed)
	return Vector3(at.x - c.x, 0, at.z - c.y).normalized()


## Open, level ground on `step`, as near as can be to the angle `turn` and `far` from the middle.
static func _clear(world_seed: int, step: int, turn: float, far: float, room: float) -> Vector3:
	var c := Hoarfell.center(world_seed)
	var built := Hoarfell.built(world_seed)
	var best := Vector3.ZERO
	var least := INF
	for i in range(-10, 11):
		for k in range(-3, 4):
			var p := c + Vector2.from_angle(turn + Hoarfell._front(world_seed) + i * 0.03) * (far + k)
			var cost := absf(i) * 0.6 + absf(k)
			var m := Vector2i(p.floor())
			var h := TerrainGenerator.height_at(world_seed, m.x, m.y)
			for dx in range(-ceili(room), ceili(room) + 1):
				for dz in range(-ceili(room), ceili(room) + 1):
					if Vector2(dx, dz).length() > room:
						continue
					var a := Hoarfell.at(world_seed, m.x + dx, m.y + dz)
					if a.is_empty() or a.step != step or a.crack or a.needle or built.has(m + Vector2i(dx, dz)):
						cost += 4.0
					elif int(a.h) > h:  # (not down in a hollow)
						cost += 1.5
					elif int(a.h) < h - 1:
						cost += 1.0
			if cost < least:
				least = cost
				best = Vector3(m.x + 0.5, h + 1.0, m.y + 0.5)
	return best


## Two bells in each of two crevasses, one on either side of the needle in it, and one over the second needle.
static func _bells(world_seed: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c := Hoarfell.center(world_seed)
	var level := Hoarfell.LEVELS[1]
	for n in 2:
		var way := Vector2.from_angle(float(Hoarfell.CRACKS[1][n]) + Hoarfell._front(world_seed))
		for far: float in [43.8, 52.2]:
			var best := c + way * far
			var least := INF
			for side in range(-4, 5):
				var p := c + way * far + way.orthogonal() * side
				var h := float(TerrainGenerator.height_at(world_seed, floori(p.x), floori(p.y))) + absf(side) * 0.3
				if h < least:
					least = h
					best = p
			out.append(Vector3(best.x, level - 4.0, best.y))
		if n == 1:
			var top := c + way * 48.0
			out.append(Vector3(top.x, level + 13.2, top.y))
	return out


static func bundles(world_seed: int) -> Array[Vector3]:
	return places(world_seed).bundles


static func bells(world_seed: int) -> Array[Vector3]:
	return places(world_seed).bells


static func winches(world_seed: int) -> Array[Vector3]:
	return places(world_seed).winches


static func boulders(world_seed: int) -> Array[Vector3]:
	return places(world_seed).boulders


## Where one stands to set the pieces into the beacon.
static func beacon(world_seed: int) -> Vector3:
	var c := Hoarfell.middle(world_seed)
	return Vector3(c.x + 0.5, Hoarfell.TOP + 3.0, c.y + 0.5)


## The middle of trial `i`, for the card and for thanks.
static func spot(world_seed: int, i: int) -> Vector3:
	match i:
		THAW:
			return Hoarfell.camp_spot(world_seed, 0)
		BELLS:
			var b := bells(world_seed)
			return (b[0] + b[3]) * 0.5
	return Vector3(Hoarfell.center(world_seed).x, Hoarfell.LEVELS[2], Hoarfell.center(world_seed).y)


## Which trial somebody at `at` stands in the middle of, or -1.
static func at_trial(world_seed: int, at: Vector3) -> int:
	if not Hoarfell.near(world_seed, at):
		return -1
	if at.y > Hoarfell.LEVELS[2] - 3.0 and at.y < Hoarfell.LEVELS[3] - 1.0:
		return WINCHES
	if at.y > Hoarfell.LEVELS[1] - Hoarfell.DEPTHS[1] - 3.0 and bells(world_seed).any(func(b: Vector3) -> bool: return Vector2(b.x - at.x, b.z - at.z).length() < 17.0):
		return BELLS
	return THAW if at.y > TerrainGenerator.SEA_LEVEL and at.y < Hoarfell.LEVELS[0] + 12.0 else -1


## Where a right click on `what` counts: "fire", "beacon"; or null.
static func thing(world_seed: int, what: String) -> Variant:
	if what == "fire":
		return Vector3(Hoarfell.fires(world_seed)[0]) + Vector3(0.5, 0, 0.5)
	return beacon(world_seed) if what == "beacon" else null


# --- The wind ---------------------------------------------------------------------------------------------

## How hard it blows now, 0 to 1.
static func gust(seconds: float) -> float:
	var t := fposmod(seconds, BEAT)
	return smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(BLOWS - 0.4, BLOWS, t))


## 0 to 1 while the next one draws near.
static func warns(seconds: float) -> float:
	return clampf(1.0 - (BEAT - fposmod(seconds, BEAT)) / WARNS, 0.0, 1.0)


## Which way it blows at `at`: away from the mountain, and round it.
static func wind_way(world_seed: int, at: Vector3) -> Vector3:
	return _out(world_seed, at).rotated(Vector3.UP, 0.6)


## Whether the wind can reach somebody at `at` at all: on the first step while it blows on their flames, and on the third with the cliff over it, but not in
## the camps.
static func is_windy(world_seed: int, at: Vector3) -> bool:
	if not Hoarfell.near(world_seed, at) or at.y < Hoarfell.LEVELS[2] - 2.0 or at.y > Hoarfell.TOP - 0.5:
		return false
	return Vector2(at.x, at.z).distance_to(Vector2(Hoarfell.camp_at(world_seed, 2))) > Hoarfell.CAMP + 1.5


## Whether something is between somebody at `at` and the wind. `solid`: Callable(cell) -> bool.
static func in_lee(world_seed: int, at: Vector3, solid: Callable) -> bool:
	var way := wind_way(world_seed, at)
	for b in boulders(world_seed):
		var off := Vector3(at.x - b.x, 0, at.z - b.z)
		var on := off.dot(way)
		if absf(at.y - b.y) < 2.5 and on > 0.0 and on < LEE and (off - way * on).length() < BOULDER:
			return true
	for k in range(1, 7):
		if solid.is_valid() and bool(solid.call(Vector3i((at - way * (k * 0.5) + Vector3(0, 1.1, 0)).floor()))):
			return true
	return false


# --- The rules --------------------------------------------------------------------------------------------------

## What is left (0..1) of a flame after `delta`. `blows`: how hard the wind gets at it (0..1).
static func burn(left: float, delta: float, running: bool, blows: float) -> float:
	return maxf(left - delta / FLAME * (RUNS if running else 1.0) * lerpf(1.0, BLOWN, clampf(blows, 0.0, 1.0)), 0.0)


## Whether `cell` (of `block`) will not hold a hook for long: old ice in the first crevasses, as long as the bells there want ringing.
static func cracks(world_seed: int, cell: Vector3i, block: int) -> bool:
	return block in [TerrainGenerator.BLUE_ICE, TerrainGenerator.SNOW, TerrainGenerator.SOFT_SNOW] and at_trial(world_seed, Vector3(cell)) == BELLS


## How far a winch is (0..1) after `delta` with so many hands at it.
static func wind_up(far: float, delta: float, hands: int, blows: float) -> float:
	if far >= 1.0:
		return 1.0
	if blows > 0.3:
		return maxf(far - SLIPS * delta, 0.0)
	return clampf(far + (delta / TURN_SECONDS * minf(hands, 2.5) if hands > 0 else -RUNS_BACK * delta), 0.0, 1.0)


## Who comes up near somebody on `step`, for so many players. `hanging`: somebody hangs on a rope.
static func pack(step: int, players: int, hanging: bool, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(players, 1, 4) - 1
	if hanging or step == 2 or step == 1 and rng.randf() < 0.5:
		for i in 1 + int(step == 2) + int(more > 1):
			out.append(FrostFoes.SHEARWING)
	if not hanging:
		for i in 1 + rng.randi_range(0, 1) + more:
			out.append(FrostFoes.DRIFTLING)
	return out
