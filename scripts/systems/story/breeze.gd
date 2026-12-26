class_name Breeze
extends RefCounted
## S12-1: the breeze that knows the way: when it blows, and where it goes. In the silent valley it leads to the next dark lamp:
## by itself for a player who has not come nearer for a while, and at once for one who stands still a moment. S12-6: elsewhere it only comes by
## itself, near a place the player has heard of (CompassSync.my_rumors) or, much later, near the next post of a trail. Each peer has its
## own, for the player there: nothing is sent or saved. Rules and pure functions only; BreezeView draws it.

const STRAY := "stray"
const CALLED := "called"

## Seconds without coming nearer until it comes by itself; twice as long each time nobody follows it, up to the most.
const STRAY_AFTER := 60.0
const STRAY_MOST := 240.0
## Coming nearer means by at least so many blocks.
const NEARER := 8.0
## Seconds of standing still that call it, and how far one must have walked before standing still calls it again.
const STILL := 4.0
const STILL_SPEED := 0.4
const WALKED := 1.5
## Not by itself this near to the goal: the player is there.
const THERE := 14.0
## Seconds between two breezes at least.
const REST := 9.0

## How far it leads the way, how far apart the points of its way are, and how high over the ground it goes.
const LEADS := 36.0
const STEP := 1.5
const OVER := 1.5
## It goes round what is higher than this, if there is a way round this far to a side; else over it.
const HOP := 3
const LIFT := 16
## How many points to each side its way is softened over.
const SOFT := 3
static var SIDES := PackedFloat32Array([0.0, 1.5, -1.5, 3.0, -3.0, 4.5, -4.5])

## How long it waits, how much longer at most when nobody follows, and whether standing still calls it.
var wait := STRAY_AFTER
var longest := STRAY_MOST
var calls := true

var _best := INF
var _goal: Variant = null
var _lost := 0.0
var _ignored := 0
var _still := 0.0
var _last: Variant = null
var _called_at: Variant = null
var _rest := 0.0


## `at`: the player; `goal`: where the next lamp is, or null (then it never blows); `idle`: their hands are free. Returns "" or why it
## blows now: STRAY or CALLED.
func tick(delta: float, at: Vector3, goal: Variant, idle: bool) -> String:
	_rest = maxf(_rest - delta, 0.0)
	var speed := INF if _last == null or delta <= 0.0 else Vector2(at.x - _last.x, at.z - _last.z).length() / delta
	_last = at
	_still = _still + delta if speed < STILL_SPEED and idle else 0.0
	if not goal is Vector3:
		_goal = null
		_lost = 0.0
		return ""
	var far := at.distance_to(goal)
	if _goal != goal:  # (which lamp is nearest changes on the way: that alone is no progress)
		_goal = goal
		_best = far
	if far <= _best - NEARER or far < THERE:
		_best = minf(_best, far)
		_lost = 0.0
		_ignored = 0
	else:
		_lost += delta
	if _rest > 0.0:
		return ""
	if calls and _still >= STILL and (_called_at == null or at.distance_to(_called_at) >= WALKED):
		_called_at = at
		_begin()
		return CALLED
	if _lost >= minf(wait * pow(2.0, _ignored), longest):
		_ignored = mini(_ignored + 1, 16)
		_begin()
		return STRAY
	return ""


func _begin() -> void:
	_rest = REST
	_lost = 0.0
	_still = 0.0


## The next point of the way from `from` (on the ground) to `goal`: over the land, round what stands in the way. `block_at`: Callable(cell)
## -> block id.
static func next_point(from: Vector3, goal: Vector3, block_at: Callable) -> Vector3:
	var flat := Vector3(goal.x - from.x, 0, goal.z - from.z)
	if flat.length() <= STEP:
		return goal - Vector3(0, OVER, 0)  # (the breeze goes to the lamp itself, not to the roof over it)
	var ahead := flat.normalized() * STEP
	var side := Vector3(-ahead.z, 0, ahead.x) / STEP
	var best := Vector3.INF
	for s in SIDES:
		var p := from + ahead + side * s
		p.y = ground(p, block_at)
		if p.y - from.y <= HOP:
			return p
		if p.y < best.y:
			best = p
	return best


## How high the ground (or the water) is at `p`, looked for from p.y up out of what is solid, or down.
static func ground(p: Vector3, block_at: Callable) -> float:
	var cell := Vector3i(p.floor())
	if _is_firm(block_at.call(cell)):
		for i in LIFT:
			cell.y += 1
			if not _is_firm(block_at.call(cell)):
				break
		return float(cell.y)
	for i in LIFT:
		if _is_firm(block_at.call(cell + Vector3i.DOWN)):
			break
		cell.y -= 1
	return float(cell.y)


static func _is_firm(id: int) -> bool:
	return BuildingController.is_solid(id) or BlockLibrary.is_water(id)


## Where on `way` (points on the ground, STEP apart) the breeze is after `far` blocks, OVER the ground; before the way begins it comes from
## behind.
static func along(way: PackedVector3Array, far: float) -> Vector3:
	var up := Vector3(0, OVER, 0)
	if way.is_empty():
		return up
	if way.size() == 1:
		return way[0] + up
	if far <= 0.0:
		return way[0] + up + (way[1] - way[0]).normalized() * Vector3(1, 0, 1) * far
	return _smooth(way, clampf(far / STEP, 0.0, way.size() - 1.0)) + up


static func _smooth(way: PackedVector3Array, t: float) -> Vector3:
	var sum := Vector3.ZERO
	var all := 0.0
	var wide := minf(1.0, minf(t, way.size() - 1.0 - t) / SOFT)  # (narrower towards the ends, so that it begins and ends where the way does)
	for k in range(-SOFT, SOFT + 1):  # a soft average of the points near by, so that it bends and never turns sharply
		var w := 1.0 - absf(k) / (SOFT + 1.0)
		sum += _at(way, t + k * wide) * w
		all += w
	var p := sum / all
	p.y = maxf(p.y, _at(way, t).y - 0.5)
	return p


static func _at(way: PackedVector3Array, t: float) -> Vector3:
	var u := clampf(t, 0.0, way.size() - 1.0)
	var i := mini(int(u), way.size() - 2)
	return way[i].lerp(way[i + 1], u - i)


## How many leaves, and how much of their colour is back (0..1), when `lit` of `all` lamps burn.
static func strength(lit: int, all: int) -> Vector2:
	var u := clampf(float(lit) / maxi(all, 1), 0.0, 1.0)
	return Vector2(roundf(lerpf(20.0, 38.0, u)), u)
