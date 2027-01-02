class_name LampTrials
extends RefCounted
## S28-4: how the great lamps of Underhaven's lampholds (DeepHolds) are lit again: where everything for it stands and the numbers. Pure functions of the seed.
##
##   crystal: a spark jumps about between six crystals round the hall. Strike the one it sits in before it jumps on, CATCHES times.
##   ember:   three wheels round the hall let fire up into the lamp. Each turns back by itself: all three have to be open at once.
##   sea:     a flame burns in a bowl some way off. Carry it to the lamp. Water puts it out, and so does time; near a light it burns up again.

const KINDS: Array[String] = ["crystal", "sea", "ember"]
const POSTS := 6
const WHEELS := 3
const ROUND := 12.5
const CATCHES := 6
## How long the spark sits still, at first and at last.
const SITS_FIRST := 5.5
const SITS_LAST := 3.4
const OPEN_FOR := 15.0
const BURNS_FOR := 45.0
const REACH := 4.0

static var _known: Dictionary = {}
static var _mutex := Mutex.new()


static func sits(caught: int) -> float:
	return lerpf(SITS_FIRST, SITS_LAST, clampf(caught / float(CATCHES - 1), 0.0, 1.0))


## Where the things of `hold` stand (the ground under them): six crystals, three wheels, or one bowl of fire.
static func spots(world_seed: int, hold: Dictionary) -> Array[Vector3]:
	var key := "%d %s %d %d" % [world_seed, hold.id, hold.center.x, hold.center.y]
	_mutex.lock()
	var known: Variant = _known.get(key)
	_mutex.unlock()
	if known == null:
		known = _bowl(world_seed, hold) if hold.kind == "sea" else _ring(world_seed, hold, POSTS if hold.kind == "crystal" else WHEELS)
		_mutex.lock()
		_known[key] = known
		_mutex.unlock()
	return known


static func _stands(world_seed: int, x: int, z: int) -> Variant:
	var h := Underhaven.hollow(world_seed, x, z)
	if h.x < Underhaven.LAKE + 1 or h.y < h.x + 5:
		return null
	for up in [0, 1, 2]:
		var id := Underhaven.block_at(world_seed, x, h.x + up, z)
		if up == 0 and (not BuildingController.is_solid(id) or id in [TerrainGenerator.EMBER_FLOW, TerrainGenerator.CRACKED_CRUST]) or up > 0 and not BlockLibrary.walk_through(id):
			return null
	return Vector3(x + 0.5, h.x + 1.0, z + 0.5)


static func _ring(world_seed: int, hold: Dictionary, n: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in n:
		var best: Variant = null
		for far: float in [ROUND, ROUND - 1.5, ROUND + 1.5, 6.5]:
			for off: float in [0.0, 0.15, -0.15, 0.3, -0.3]:
				var p := Vector2.from_angle(TAU * i / n + PI / n + off) * far
				if best == null:
					best = _stands(world_seed, int(hold.center.x) + roundi(p.x), int(hold.center.y) + roundi(p.y))
		out.append(best if best != null else Vector3(hold.center.x + 0.5 + 6.0 * cos(TAU * i / n), hold.floor + 1.0, hold.center.y + 0.5 + 6.0 * sin(TAU * i / n)))
	return out


## The bowl of fire: some way off, over water if there is any.
static func _bowl(world_seed: int, hold: Dictionary) -> Array[Vector3]:
	var c := Vector2(hold.center)
	var best := Vector3(c.x + 0.5, hold.floor + 1.0, c.y + 6.5)
	var most := -1.0
	for ring in 5:
		for i in 20:
			var p := c + Vector2.from_angle(TAU * (i + 0.5 * (ring % 2)) / 20.0) * (40.0 + 7.0 * ring)
			var at: Variant = _stands(world_seed, roundi(p.x), roundi(p.y))
			if at == null or absf((at as Vector3).y - int(hold.floor)) > 14.0:
				continue
			var wet := 0
			for k in range(1, 8):
				var m := c.lerp(p, k / 8.0)
				wet += 1 if Underhaven.hollow(world_seed, roundi(m.x), roundi(m.y)).x < Underhaven.LAKE else 0
			var good := minf(wet, 4.0) - ring * 0.3
			if good > most:
				most = good
				best = at
	return [best]
