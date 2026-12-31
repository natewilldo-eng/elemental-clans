class_name SubMotion
extends BoatMotion
## S24-4, HOST: how the submarine goes: as a rowboat does (BoatMotion, on the blocks themselves), but through the water and not on it. With
## nothing pressed it hangs where it is. It comes up until its glass is out of the water and no further, slides along whatever it meets,
## and never breaks. Without water round it, it sinks to the ground and waits.

const AHEAD := 9.0
const ASTERN := 3.5
const PICK_UP := 5.0
const SLOWS := 3.0
const TURNS := 1.25
const RISE := 4.5
const RISE_PICK_UP := 7.0
const KEEP_OFF_SUBS := 5.4
## How far above its middle there must still be water: that is where it floats.
const FLOATS := 0.3
## Its hull, felt at these places: across, up, along.
static var ACROSS: Array[float] = [-0.95, 0.0, 0.95]
static var UP: Array[float] = [-0.95, 0.0, 0.85]
static var ALONG: Array[float] = [-2.1, -1.1, 0.0, 1.1, 2.1]

## What the driver asks for: -1 (down) to 1 (up); and how fast it goes up now.
var climb := 0.0
var rising := 0.0


## Nothing solid where its hull would be.
func fits(at: Vector3, angle: float) -> bool:
	var f := JeepMotion.forward_of(angle)
	var r := JeepMotion.right_of(angle)
	for along in ALONG:
		for across in ACROSS:
			var p := at + f * along + r * across * (0.7 if absf(along) > 2.0 else 1.0)
			for up in UP:
				if _kind(Vector3i((p + Vector3(0, up, 0)).floor())) == SOLID:
					return false
	return true


func in_water(at: Vector3) -> bool:
	var cell := Vector3i((at + Vector3(0, FLOATS, 0)).floor())
	var kind := _kind(cell)
	return kind == WATER or kind == OPEN and _kind(cell + Vector3i.UP) == WATER  # (a plant that grows in it)


## Where it floats when it is launched at `at`: just under the surface there, or NONE.
func floats(at: Vector3, angle: float) -> float:
	var level := surface(at.x, at.z, at.y)
	if level == NONE:
		return NONE
	var y := level - FLOATS - 0.01
	return y if fits(Vector3(at.x, y, at.z), angle) else NONE


func at_rest() -> bool:
	return speed == 0.0 and rising == 0.0 and not _moved


func place(at: Vector3, angle: float) -> void:
	super(at, angle)
	rising = 0.0
	climb = 0.0


func step(delta: float, throttle: float, steer: float, boats: Array = [], people: Array = []) -> void:
	var was := pos
	var faced := yaw
	stopped_by = ""
	afloat = in_water(pos)
	if not afloat:
		speed = 0.0
		rising = 0.0
		_sink(delta)
		_moved = pos != was
		return
	throttle = clampf(throttle, -1.0, 1.0)
	var goal := throttle * (AHEAD if throttle > 0.0 else ASTERN)
	speed = move_toward(speed, goal, (PICK_UP if absf(goal) > absf(speed) or goal * speed < 0.0 else SLOWS) * delta)
	rising = move_toward(rising, clampf(climb, -1.0, 1.0) * RISE, RISE_PICK_UP * delta)
	var turned := wrapf(yaw - clampf(steer, -1.0, 1.0) * TURNS * (0.6 + 0.4 * minf(absf(speed) / 4.0, 1.0)) * delta, -PI, PI)
	var go := JeepMotion.forward_of(turned) * speed * delta
	if speed != 0.0 and (_too_near(pos + go, boats, KEEP_OFF_SUBS) or _too_near(pos + go, people, KEEP_OFF_PEOPLE + 0.7)):
		speed = 0.0
		go = Vector3.ZERO
		stopped_by = "someone"
	var up := Vector3(0, rising * delta, 0)
	if up.y > 0.0 and not in_water(pos + up):  # at the surface
		up.y = 0.0
		rising = 0.0
	var free := fits(pos, yaw)  # (if not, any way out is a good one)
	var done := false
	for way: Array in [[go + up, turned], [go, turned], [go + up, yaw], [go, yaw], [up, turned], [Vector3(go.x, 0, 0), yaw], [Vector3(0, 0, go.z), yaw], [up, yaw]]:
		var to: Vector3 = pos + way[0]
		if in_water(to) and (not free or fits(to, way[1])):
			var full: bool = way[0] == go + up or way[0] == go
			pos = to
			yaw = way[1]
			if not full:
				speed = move_toward(speed, 0.0, 14.0 * delta)
				stopped_by = "shore" if absf(speed) < 0.5 and goal != 0.0 else ""
			if up.y != 0.0 and (way[0] as Vector3).y == 0.0:
				rising = 0.0
			done = true
			break
	if not done:
		speed = 0.0
		rising = 0.0
		stopped_by = "shore"
	_moved = pos != was or yaw != faced


## No water: down to the ground, or up out of what was put on top of it.
func _sink(delta: float) -> void:
	if _kind(Vector3i(pos.floor())) == SOLID:
		pos.y = floorf(pos.y) + 1.0
	elif _kind(Vector3i((pos + Vector3(0, -1.0 - 7.0 * delta, 0)).floor())) != SOLID:
		pos.y -= 7.0 * delta


## Where someone getting out stands: a jetty, a shore or a dry street beside it, else in the water next to it.
func way_out() -> Vector3:
	var land := JeepMotion.new(null, block_at)
	var r := JeepMotion.right_of(yaw)
	for far: float in [1.8, 2.5, 3.2, 4.0]:
		for i in 16:
			var turn := (i + 1) / 2 * (1 if i % 2 == 0 else -1) * TAU / 16.0
			var at := pos + r.rotated(Vector3.UP, turn) * far
			for from: float in [0.8, -0.6]:
				var s := land.surface(at.x, at.z, pos.y + from)
				if s.ok and s.depth == 0 and absf(float(s.y) - pos.y) <= 1.8 and _kind(Vector3i(floori(at.x), floori(float(s.y) + 1.1), floori(at.z))) == OPEN:
					return Vector3(at.x, float(s.y) + 0.05, at.z)
	for far: float in [2.0, 2.8, 3.6]:
		for i in 16:
			var at := pos + r.rotated(Vector3.UP, i * TAU / 16.0) * far + Vector3(0, -0.8, 0)
			if range(3).all(func(k: int) -> bool: return _kind(Vector3i((at + Vector3(0, 0.1 + k * 0.8, 0)).floor())) != SOLID):
				return at
	return pos + Vector3(0, 1.3, 0)
