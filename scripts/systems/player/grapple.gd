class_name Grapple
extends RefCounted
## S25-1: the grappling hook: what it bites into, how far it flies, how somebody swings on its rope, and where they climb over an edge. Rules only
## (pure but for `block_at`); PlayerController does it for the player here, and the others are told where the hook is (PlayerController.hook).

const ITEM := "grapple_hook"
const REACH := 30.0
## The rope is a little longer, for whoever walks about with it.
const LONGEST := 36.0
const FLY := 55.0
const PULL := 8.5
const LET_OUT := 7.0
const SHORTEST := 0.9
## How hard somebody swings (m/s per second), how much of the swing stays each second, and the fastest.
const SWING := 9.0
const STAYS := 0.82
const FASTEST := 17.0
## Where the hands are, over the feet.
const HANDS := 1.3
## An iron ring this near to where the hook would land catches it.
const RING_NEAR := 1.6
## Pulled this near, one climbs over an edge that is at most so many blocks over the hook.
const EDGE_NEAR := 2.7
const EDGE_UP := 2


## Whether the hook bites into block `id`: anything whole and hard, but not glass ice.
static func holds(id: int) -> bool:
	return id != TerrainGenerator.GLASS_ICE and stops(id)


## Whether it hits block `id` at all.
static func stops(id: int) -> bool:
	return id != TerrainGenerator.AIR and not BlockLibrary.is_water(id) and not BlockLibrary.walk_through(id)


## What a hook thrown from `eye` along `way` hits: {cell, point (on its face), normal, holds}; {} for nothing in reach.
static func aim(block_at: Callable, eye: Vector3, way: Vector3) -> Dictionary:
	way = way.normalized()
	if not way.is_finite() or way == Vector3.ZERO:
		return {}
	var cell := Vector3i(eye.floor())
	var step := Vector3i(way.sign())
	var next := Vector3.ZERO  # how far to the next border along each axis, and between two
	var gap := Vector3.ZERO
	for i in 3:
		gap[i] = absf(1.0 / way[i]) if way[i] != 0.0 else INF
		next[i] = INF if way[i] == 0.0 else ((cell[i] + (1 if step[i] > 0 else 0)) - eye[i]) / way[i]
	var far := 0.0
	while far <= REACH:
		var i := next.min_axis_index()
		far = next[i]
		cell[i] += step[i]
		next[i] += gap[i]
		if far > REACH:
			break
		var id := int(block_at.call(cell))
		if not stops(id):
			continue
		var normal := Vector3.ZERO
		normal[i] = -step[i]
		var out := {"cell": cell, "point": eye + way * far, "normal": normal, "holds": holds(id)}
		return _ring(block_at, out)
	return {}


## An iron ring close by takes the hook.
static func _ring(block_at: Callable, hit: Dictionary) -> Dictionary:
	var best := RING_NEAR
	var from: Vector3 = hit.point
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				var c: Vector3i = hit.cell + Vector3i(dx, dy, dz)
				if int(block_at.call(c)) != TerrainGenerator.ICE_RING:
					continue
				var face := Vector3(c) + Vector3.ONE * 0.5 + (hit.normal as Vector3) * 0.5
				if from.distance_to(face) < best and not stops(int(block_at.call(c + Vector3i(hit.normal)))):
					best = from.distance_to(face)
					hit = {"cell": c, "point": face, "normal": hit.normal, "holds": true}
	return hit


## One step of hanging: hands at `hands` moving at `velocity`, on a rope from `tip` that is `length` long. `lean`: where they push (across, at most 1),
## `pull`: -1 let rope out, 1 pull in. Returns [velocity, length].
static func swing(hands: Vector3, velocity: Vector3, tip: Vector3, length: float, lean: Vector3, pull: float, delta: float) -> Array:
	var to := tip - hands
	var far := maxf(to.length(), 0.001)
	velocity += lean * SWING * delta
	velocity *= pow(STAYS, delta)
	if pull > 0.0:
		length = maxf(minf(length, far) - PULL * delta, SHORTEST)
	elif pull < 0.0:
		length = minf(length + LET_OUT * delta, LONGEST)
	var next := hands + velocity * delta
	var out := next - tip
	if out.length() > length:  # the rope is tight: onto its circle
		next = tip + out.normalized() * length
		velocity = (next - hands) / delta
	return [velocity.limit_length(FASTEST), length]


## Where somebody who has pulled themselves up to the hook in `hit` stands when they climb over the edge, or null: hands at `hands`.
static func ledge(block_at: Callable, hit: Dictionary, hands: Vector3) -> Variant:
	if hit.is_empty() or (hit.normal as Vector3).y < -0.5 or hands.distance_to(hit.point) > EDGE_NEAR:
		return null
	for up in EDGE_UP + 1:
		var c: Vector3i = hit.cell + Vector3i(0, up, 0)
		if not stops(int(block_at.call(c))):
			return null
		if not stops(int(block_at.call(c + Vector3i(0, 1, 0)))) and not stops(int(block_at.call(c + Vector3i(0, 2, 0)))):
			return Vector3(c) + Vector3(0.5, 1.02, 0.5)
	return null
