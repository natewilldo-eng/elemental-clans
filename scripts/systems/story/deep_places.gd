class_name DeepPlaces
extends RefCounted
## S24-2: the four places in the sea round Bellhaven (docs/BELLHAVEN.md), one before each gate, and the four hammers of the city's great bell
## that they hold: where everything is, from the seed, and how each goes, from the clock all peers share. Pure functions; TideSync is the host
## doing it. The terrain asks too (Bellhaven.ground, built): so nothing here may read a `const` Array, nor name a class that belongs to the running game (TideSync has those parts).
##
##   The coral gardens (east):  five great shells that open and shut in beats; the pearl hums a tune, and they want ringing in its order.
##   The kelp forest (south):   dark, with currents. A lantern fish leads to the hammer, for whoever follows it gently.
##   The chimney (west):        the cold water sinks there, and only its bursts carry anybody up, from ledge to ledge.
##   The harbour (north):       a fleet that went down with the city. Its light can be lit again; what lives there comes to put it out.

const SHELLS := 0
const KELP := 1
const CHIMNEY := 2
const HARBOUR := 3
const COUNT := 4
## How far out their middles are, how far they are level, and how far that goes over into the bed round them.
const OUT := 70
const LEVEL := Bellhaven.FLOOR + 2
const FLAT := 13.0
const EDGE := 20.0
## Shells: how far from the pearl, how long a round of opening and shutting takes, how much of that they are open, and how much later the next is.
const RING := 8.0
const BEAT := 4.6
const OPEN := 2.5
const LATER := 1.25
const LENGTH := 5
const TOUCH := 3.6
## Kelp: the light leads on while somebody is this near; it is calm this near to it; and whoever darts about nearer than that startles it.
const LEADS := 11.0
const CALM := 7.0
const SCARES := 5.5
const HASTE := 4.6
const LEAD_SPEED := 2.5
const FLEES := 9.0
const FLEE_SECONDS := 1.6
## The currents: every so many seconds, that long, so strong.
const SURGE := 6.0
const SURGES := 2.3
const CURRENT := 8.5
## Chimney: ledges, how much higher each is, how far from the middle; the sinking water and how far it reaches; the bursts.
const LEDGES := 5
const HIGHER := 7
const LEDGE_OUT := 8.0
const TURN := 0.9
const SINKS := 6.6
const SINKS_OUT := 19.0
const VENT := 1.8
const BURST_EVERY := 5.0
const BURSTS := 2.2
const BURST := 12.0
const BURST_HIGH := 14.0


static func way(i: int) -> Vector2i:
	return Bellhaven.WAYS[i]


static func side(i: int) -> Vector2i:
	return Vector2i(-Bellhaven.WAYS[i].y, Bellhaven.WAYS[i].x)


## The middle of place `i`, and the same on its ground.
static func site(world_seed: int, i: int) -> Vector2i:
	return Bellhaven.middle(world_seed) + way(i) * OUT


static func spot(world_seed: int, i: int) -> Vector3:
	var c := site(world_seed, i)
	return Vector3(c.x + 0.5, LEVEL + 1.0, c.y + 0.5)


## Which place x, z is at (within `reach`), or -1.
static func at_site(world_seed: int, x: float, z: float, reach := EDGE) -> int:
	# (asked for every column of the sea bed: so quickly)
	var off := Vector2(x, z) - Bellhaven.center(world_seed)
	if absf(off.length() - OUT) >= reach:
		return -1
	var i := (0 if off.x > 0.0 else 2) if absf(off.x) > absf(off.y) else (1 if off.y > 0.0 else 3)
	return i if off.distance_to(Vector2(way(i)) * OUT) < reach else -1


## How far the ground at x, z is levelled for a place: 0 to 1.
static func levelled(world_seed: int, x: int, z: int) -> float:
	var i := at_site(world_seed, x, z)
	return 1.0 - smoothstep(FLAT, EDGE, Vector2(x, z).distance_to(Vector2(site(world_seed, i)))) if i >= 0 else 0.0


# --- The shells -----------------------------------------------------------------------------------

static func shells(world_seed: int) -> Array[Vector3]:
	var c := spot(world_seed, SHELLS)
	var out: Array[Vector3] = []
	for i in 5:
		var d := Vector2.from_angle(TAU * i / 5.0 + 0.3) * RING
		out.append(Vector3(c.x + d.x, c.y, c.z + d.y))
	return out


## How far shell `i` stands open, 0 to 1.
static func shell_open(i: int, seconds: float) -> float:
	var t := fposmod(seconds + i * LATER, BEAT)
	return smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(OPEN - 0.12, OPEN, t))


## Can it be rung? (`slack`: a guest's word is a moment old when the host hears it.)
static func rings(i: int, seconds: float, slack := 0.0) -> bool:
	return range(-1, 2).any(func(k: int) -> bool: return shell_open(i, seconds + k * slack) > 0.35)


# --- The kelp -------------------------------------------------------------------------------------

## (As StormWinds does it; but the terrain loads this file, and that one would bring half the game along.)
static func _length(points: PackedVector3Array) -> float:
	var out := 0.0
	for i in points.size() - 1:
		out += points[i].distance_to(points[i + 1])
	return out


static func _along(points: PackedVector3Array, at: float) -> Vector3:
	for i in points.size() - 1:
		var d := points[i].distance_to(points[i + 1])
		if at <= d:
			return points[i].lerp(points[i + 1], at / maxf(d, 0.001))
		at -= d
	return points[points.size() - 1]


## The way the light leads, from before the south gate to the hammer.
static func path(world_seed: int) -> PackedVector3Array:
	var c := Bellhaven.middle(world_seed)
	var out := PackedVector3Array()
	for k in 8:
		var a := 41.0 + 29.0 * k / 7.0
		var b := 0.0 if k in [0, 7] else (17.0 if k % 2 == 1 else -17.0) * (0.75 + 0.25 * TerrainGenerator.roll(world_seed ^ 0x6e1, k, 1))
		var p := Vector2(c) + Vector2(way(KELP)) * a + Vector2(side(KELP)) * b
		out.append(Vector3(p.x + 0.5, LEVEL + 3.5 + 3.0 * TerrainGenerator.roll(world_seed ^ 0x6e2, k, 2) + 2.0 * float(k > 0 and k < 7), p.y + 0.5))
	return out


static func path_long(world_seed: int) -> float:
	return _length(path(world_seed))


static func guide_at(world_seed: int, led: float) -> Vector3:
	return _along(path(world_seed), led)


## The current at `at`: it sweeps across the forest, now one way and now the other. Not near the light at `guide`, nor at the hammer.
static func current(world_seed: int, seconds: float, at: Vector3, guide: Vector3) -> Vector3:
	var off := Vector2(at.x, at.z) - Vector2(Bellhaven.middle(world_seed))
	var a := off.dot(Vector2(way(KELP)))
	var b := off.dot(Vector2(side(KELP)))
	if a < 43.0 or a > OUT + 14.0 or absf(b) > 30.0 or at.y > LEVEL + 26.0 or at.distance_to(guide) < CALM or at.distance_to(spot(world_seed, KELP)) < 7.0:
		return Vector3.ZERO
	var band := floori(a / 8.0)
	var t := fposmod(seconds + band * 1.7, SURGE)
	var g := smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(SURGES - 0.4, SURGES, t))
	var d := Vector2(side(KELP)) * (1.0 if band % 2 == 0 else -1.0) - Vector2(way(KELP)) * 0.45
	return Vector3(d.x, 0, d.y) * g * CURRENT


# --- The chimney ----------------------------------------------------------------------------------

## The ledges from the lowest up, where somebody stands on each; the last is the top of the rock.
static func ledges(world_seed: int) -> Array[Vector3]:
	var c := spot(world_seed, CHIMNEY)
	var out: Array[Vector3] = []
	for i in LEDGES:
		var d := (Vector2.from_angle(ledge_turn(i)) * LEDGE_OUT).round()
		out.append(Vector3(c.x + d.x, c.y + HIGHER * i, c.z + d.y))
	out.append(Vector3(c.x, c.y + HIGHER * LEDGES, c.z))
	return out


static func ledge_turn(i: int) -> float:
	return TURN * i


## How hard the vent on ledge `i` blows, 0 to 1.
static func burst(i: int, seconds: float) -> float:
	var t := fposmod(seconds - i * 1.9, BURST_EVERY)
	return smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(BURSTS - 0.3, BURSTS, t))


## Seconds until the vent on ledge `i` blows again (0: it does).
static func burst_in(i: int, seconds: float) -> float:
	var t := fposmod(seconds - i * 1.9, BURST_EVERY)
	return 0.0 if t < BURSTS else BURST_EVERY - t


## The vent whose column `at` is in, or -1.
static func in_vent(world_seed: int, at: Vector3) -> int:
	var all := ledges(world_seed)
	for i in LEDGES:
		if Vector2(at.x - all[i].x, at.z - all[i].z).length() < VENT and at.y > all[i].y - 0.6 and at.y < all[i].y + BURST_HIGH:
			return i
	return -1


## How the water goes at the chimney: down, up in a burst, and away from its top.
static func rush(world_seed: int, seconds: float, at: Vector3) -> Vector3:
	var c := spot(world_seed, CHIMNEY)
	var off := Vector2(at.x - c.x, at.z - c.z)
	if off.length() > SINKS_OUT or at.y < c.y - 1.0:
		return Vector3.ZERO
	var i := in_vent(world_seed, at)
	if i >= 0:
		var g := burst(i, seconds)
		if g > 0.05:
			return Vector3(0, BURST * g, 0)
		if at.y < ledges(world_seed)[i].y + 2.5:
			return Vector3.ZERO  # (one can wait there for the next)
	var top := c.y + HIGHER * LEDGES
	if at.y > top + 7.0:  # (nobody comes down on it from above)
		var d := off.normalized() if off.length() > 0.3 else Vector2.RIGHT
		return Vector3(d.x * 9.0, 0, d.y * 9.0)
	return Vector3(0, -SINKS * (1.0 - smoothstep(SINKS_OUT - 4.0, SINKS_OUT, off.length())), 0)


# --- Things to lay hands on -----------------------------------------------------------------------

## The light of the harbour, the crank on the chimney, and the great bell on the square: where one stands to use them.
static func thing(world_seed: int, what: String) -> Variant:
	if what.begins_with("shell_") and what.length() == 7 and what.right(1).is_valid_int() and what.right(1).to_int() < 5:
		return shells(world_seed)[what.right(1).to_int()]
	match what:
		"pearl":
			return spot(world_seed, SHELLS)
		"crank":
			return ledges(world_seed)[LEDGES]
		"harbour":
			return spot(world_seed, HARBOUR)
		"great":
			return great_bell(world_seed)
	return null


## Under the great bell of the city, across the square from the diving bell.
static func great_bell(world_seed: int) -> Vector3:
	var c := Bellhaven.middle(world_seed)
	return Vector3(c.x + 0.5, Bellhaven.FLOOR + 1.0, c.y - 10.5)


## Where there are streams of bubbles besides those of the sea bed.
static func air(world_seed: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var along := path(world_seed)
	for p: Vector3 in [spot(world_seed, SHELLS) + Vector3(-4, 0, 1), along[1], along[3], along[5], spot(world_seed, KELP) + Vector3(5, 0, 5),
			spot(world_seed, HARBOUR) + Vector3(6, 0, 4), spot(world_seed, HARBOUR) + Vector3(-6, 0, -3)]:
		var x := floori(p.x)
		var z := floori(p.z)
		out.append(Vector3(x + 0.5, TerrainGenerator.height_at(world_seed, x, z) + 1.0, z + 0.5))
	return out


## The bed to stand on in the sea at `at`, up to `reach` higher or lower, or NAN. `solid`: Callable(cell) -> bool.
static func bed(at: Vector3, reach: int, solid: Callable) -> float:
	var c := Vector3i(at.floor())
	for k in reach * 2 + 1:
		@warning_ignore("integer_division")
		var cell := c + Vector3i(0, (k + 1) / 2 * (1 if k % 2 == 1 else -1), 0)
		if solid.call(cell + Vector3i.DOWN) and not solid.call(cell) and not solid.call(cell + Vector3i.UP):
			return float(cell.y)
	return NAN


# --- What stands there ----------------------------------------------------------------------------

static func build(world_seed: int, cells: Dictionary) -> void:
	for i in COUNT:  # nothing else grows on their ground
		var c := site(world_seed, i)
		for dx in range(-15, 16):
			for dz in range(-15, 16):
				if Vector2(dx, dz).length() < 15.0:
					cells.erase(c + Vector2i(dx, dz))
	_gardens(world_seed, cells)
	_shrine(world_seed, cells)
	_rock(world_seed, cells)
	_harbour(world_seed, cells)
	# the frame of the great bell
	var b := Vector3i(great_bell(world_seed).floor())
	for x in range(-3, 4):
		for h in range(0, 7):
			if h == 6 or absi(x) == 3:
				Bellhaven._put(cells, b.x + x, b.y + h, b.z, TerrainGenerator.BRASS if h == 6 else TerrainGenerator.CARVED_STONE)


static func _gardens(world_seed: int, cells: Dictionary) -> void:
	var c := site(world_seed, SHELLS)
	for dx in range(-11, 12):
		for dz in range(-11, 12):
			var d := Vector2(dx, dz).length()
			if d < 2.6 or d > 9.8 and d < 11.0:
				Bellhaven._put(cells, c.x + dx, LEVEL, c.y + dz, TerrainGenerator.PEARL_BRICKS)
	Bellhaven._put(cells, c.x, LEVEL + 1, c.y, TerrainGenerator.CARVED_STONE)
	for k in 22:  # a hedge of coral all round, open towards the city
		var a := TAU * k / 22.0
		if absf(angle_difference(a, Vector2(-way(SHELLS)).angle())) < 0.45:
			continue
		var p := c + Vector2i((Vector2.from_angle(a) * (13.0 + TerrainGenerator.roll(world_seed ^ 0x91, k, 1) * 1.5)).round())
		var high := 2 + int(TerrainGenerator.roll(world_seed ^ 0x92, k, 2) * 5.0)
		var block: int = Bellhaven.CORALS[k % 3]
		for h in range(1, high + 1):
			Bellhaven._put(cells, p.x, LEVEL + h, p.y, block)
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				if Vector2(dx, dz).length() < 1.3 + 0.9 * float(k % 2):
					Bellhaven._put(cells, p.x + dx, LEVEL + high, p.y + dz, block)


static func _shrine(world_seed: int, cells: Dictionary) -> void:
	var c := site(world_seed, KELP)
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			if Vector2(dx, dz).length() < 5.6:
				Bellhaven._put(cells, c.x + dx, LEVEL, c.y + dz, TerrainGenerator.PEARL_BRICKS if TerrainGenerator.roll(world_seed ^ 0x93, dx, dz) < 0.85 else TerrainGenerator.SAND)
	for k in 6:
		var p := c + Vector2i((Vector2.from_angle(TAU * (k + 0.5) / 6.0) * 5.0).round())
		for h in range(1, 6 if k != 2 else 3):
			Bellhaven._put(cells, p.x, LEVEL + h, p.y, TerrainGenerator.CARVED_STONE)
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var d := Vector2(dx, dz).length()
			if d > 4.0 and d < 5.7 and TerrainGenerator.roll(world_seed ^ 0x94, dx, dz) < 0.8:
				Bellhaven._put(cells, c.x + dx, LEVEL + 6, c.y + dz, TerrainGenerator.BRASS)


static func _rock(world_seed: int, cells: Dictionary) -> void:
	var c := site(world_seed, CHIMNEY)
	var top := LEVEL + HIGHER * LEDGES
	for dx in range(-13, 14):
		for dz in range(-13, 14):
			var d := Vector2(dx, dz).length()
			for y in range(LEVEL + 1, top + 1):
				var wide := 4.2 + 1.1 * sin(y * 0.55) * (1.0 - smoothstep(top - 6.0, top - 2.0, y)) + TerrainGenerator.roll(world_seed ^ 0x95, dx * 31 + dz, y) * 0.7
				if d < wide or y >= top - 1 and d < 5.4:
					Bellhaven._put(cells, c.x + dx, y, c.y + dz, TerrainGenerator.SEA_STONE)
	for i in LEDGES:
		var mid := (Vector2.from_angle(ledge_turn(i)) * LEDGE_OUT).round()
		var y := LEVEL + HIGHER * i
		for dx in range(-13, 14):
			for dz in range(-13, 14):
				var p := Vector2(dx, dz)
				var near := p.distance_to(mid)
				if near > 3.6 and Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, mid).distance_to(p) > 2.4:
					continue
				for h in ([0, -1] if near < 2.6 else [0]):
					if i > 0:
						Bellhaven._put(cells, c.x + dx, y + h, c.y + dz, TerrainGenerator.SEA_STONE)
				if near <= 3.6 and near > 2.6:
					Bellhaven._put(cells, c.x + dx, y, c.y + dz, TerrainGenerator.CORAL_GOLD if (dx + dz) % 2 == 0 else TerrainGenerator.SEA_STONE)
				elif near < 1.3:
					Bellhaven._put(cells, c.x + dx, y, c.y + dz, TerrainGenerator.BRASS)


static func _harbour(world_seed: int, cells: Dictionary) -> void:
	var c := site(world_seed, HARBOUR)
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var d := Vector2(dx, dz).length()
			if d < 8.0 and TerrainGenerator.roll(world_seed ^ 0x96, dx, dz) < 1.15 - d * 0.07:
				Bellhaven._put(cells, c.x + dx, LEVEL, c.y + dz, TerrainGenerator.CITY_STONE)
	for h in range(1, 7):
		Bellhaven._put(cells, c.x, LEVEL + h, c.y, TerrainGenerator.CARVED_STONE)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			Bellhaven._put(cells, c.x + dx, LEVEL + 1, c.y + dz, TerrainGenerator.CITY_STONE)
			Bellhaven._put(cells, c.x + dx, LEVEL + 6, c.y + dz, TerrainGenerator.BRASS)
			Bellhaven._put(cells, c.x + dx, LEVEL + 10, c.y + dz, TerrainGenerator.BRASS)
			if absi(dx) + absi(dz) == 2:
				for h in [7, 8, 9]:
					Bellhaven._put(cells, c.x + dx, LEVEL + h, c.y + dz, TerrainGenerator.BRASS)
	for k in 3:  # the fleet
		var a := Vector2(way(HARBOUR)).angle() + (k - 1) * 1.35
		_hull(world_seed, cells, c + Vector2i((Vector2.from_angle(a) * 16.0).round()), a + PI * 0.5 + 0.3 * (k - 1), k)


## A ship that went down: its hull, broken open, and what is left of a mast.
static func _hull(world_seed: int, cells: Dictionary, at: Vector2i, turn: float, k: int) -> void:
	var ahead := Vector2.from_angle(turn)
	var beside := ahead.orthogonal()
	for dx in range(-11, 12):
		for dz in range(-11, 12):
			var p := Vector2(dx, dz)
			var u := p.dot(ahead)
			var v := absf(p.dot(beside))
			if absf(u) > 9.5:
				continue
			var y := TerrainGenerator.height_at(world_seed, at.x + dx, at.y + dz)
			for h in range(0, 7):
				var wide := (1.6 + 0.55 * h) * (1.0 - pow(absf(u) / 10.0, 2.6))
				var there := v < wide and (v > wide - 1.15 or h == 0)
				var broken := TerrainGenerator.roll(world_seed ^ (0x97 + k), floori((at.x + dx) / 2.0) * 7 + h, floori((at.y + dz) / 2.0))
				if there and h - (2.0 if absf(u) > 6.5 else 0.0) < 5.0 and broken > 0.12 + 0.09 * h * float(absf(u) < 5.0):
					Bellhaven._put(cells, at.x + dx, y + h, at.y + dz, TerrainGenerator.PINE_LOG if roundi(u) % 4 == 0 else BlockLibrary.PLANKS)
	var m := TerrainGenerator.height_at(world_seed, at.x, at.y)
	for h in range(1, 6 + 3 * k):
		Bellhaven._put(cells, at.x, m + h, at.y, TerrainGenerator.PINE_LOG)
