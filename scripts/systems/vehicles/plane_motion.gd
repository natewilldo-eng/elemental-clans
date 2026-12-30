class_name PlaneMotion
extends JeepMotion
## S20-4, HOST: how a plane goes: on the ground as a jeep does (but water carries it), and in the air by the simplest rules that feel like
## flying. It cannot stall or crash: with nothing pressed it flies on level, whatever stands in its way it lifts over, and with nobody at
## the stick it glides down by itself. It works on the blocks, as JeepMotion does.

const PATH := "res://data/plane.json"
const DEFAULTS := {"speed": 14.0, "road_speed": 16.0, "reverse_speed": 3.0, "accelerate": 7.0, "coast": 4.0, "brake": 16.0, "turn": 1.6, "wade": 1.0,
	"lift": 8.0, "fly": 22.0, "cruise": 15.0, "slow": 9.0, "air_accelerate": 7.0, "air_turn": 0.95, "climb": 8.0, "sink": 9.0, "glide": 4.0, "top": 210.0}
## How fast it goes up when there is something in its way, and how far ahead it feels for that.
const LIFT_OVER := 14.0
static var FEEL: Array[Vector3] = [Vector3(0, 0.7, -2.4), Vector3(0, 0.7, -5.0), Vector3(-2.6, 1.2, -1.0), Vector3(2.6, 1.2, -1.0), Vector3(0, 0.4, 0)]
const BANK := 0.6
## S23-5: how many times faster wind sails make it.
const SAILS := 1.25
## Off a ledge at least this high above the ground, and this fast, it flies.
const LEDGE := 1.4

var in_air := false
var boost := 1.0
## What the pilot asks for: -1 (down) to 1 (up). And whether there is one.
var climb := 0.0
var manned := false
## Callable(at: Vector3) -> float: as high as it may go there, or INF. Optional (the kites over Larkfield).
var ceiling: Callable
## Callable(at: Vector3) -> Vector3: how the wind drives it there, in blocks a second. Optional (the storm of the Storm Isles).
var wind: Callable
## Seconds for which it is not itself: slow, and swaying (a hawk has caught it).
var shaken := 0.0

var _turning := 0.0
var _rising := 0.0
var _time := 0.0


static func load_rules(registry: ItemRegistry = null) -> JeepRules:
	return JeepRules.from_dict(JsonUtil.read_file(PATH), registry, DEFAULTS)


## Water carries it.
func surface(x: float, z: float, y: float) -> Dictionary:
	var s := super(x, z, y)
	if s.depth > 0:
		return {"ok": true, "y": float(s.y) + float(s.depth), "depth": 0}
	return s


func at_rest() -> bool:
	return super() and not in_air


func place(at: Vector3, angle: float) -> void:
	super(at, angle)
	in_air = false
	_turning = 0.0
	_rising = 0.0
	climb = 0.0


func step(delta: float, throttle: float, steer: float, brake: bool, others: Array) -> void:
	_time += delta
	shaken = maxf(0.0, shaken - delta)
	if in_air:
		_fly(delta, clampf(throttle, -1.0, 1.0), clampf(steer, -1.0, 1.0))
		return
	super(delta, throttle, steer, brake, others)
	var stuck: bool = stopped_by == "blocked"
	if manned and climb > 0.0 and (speed >= rules.num("lift") or stuck):
		_take_off(stuck)
	elif speed >= rules.num("lift") and falling > 0.0 and pos.y > float(ground(pos, yaw).y) + LEDGE:
		_take_off(false)


## `straight_up`: something is in its way on the ground: it lifts off all the same, so that it is never stuck.
func _take_off(straight_up: bool) -> void:
	in_air = true
	falling = 0.0
	_slope = Vector2.ZERO
	_turning = 0.0
	_rising = LIFT_OVER if straight_up else rules.num("climb") * 0.5
	speed = maxf(speed, rules.num("lift"))


func _fly(delta: float, throttle: float, steer: float) -> void:
	stopped_by = ""
	depth = 0
	var goal := rules.num("fly") * boost if throttle > 0.0 else rules.num("slow") if throttle < 0.0 else rules.num("cruise") * boost
	var up := climb * rules.num("climb" if climb > 0.0 else "sink")
	if not manned:
		goal = rules.num("slow")
		up = -rules.num("glide")
		steer = 0.0
	elif throttle < 0.0 and climb == 0.0:
		up = -rules.num("glide") * 0.6
	if shaken > 0.0:
		goal = rules.num("slow")
		steer = clampf(steer * 0.3 + sin(_time * 7.0) * 0.8, -1.0, 1.0)
	speed = move_toward(speed, goal, rules.num("air_accelerate") * delta)
	_turning = move_toward(_turning, -steer, 2.6 * delta)
	yaw = wrapf(yaw + _turning * rules.num("air_turn") * delta, -PI, PI)
	var most := rules.num("top")
	if ceiling.is_valid():
		most = minf(most, float(ceiling.call(pos)))
	if pos.y > most:
		up = minf(up, -3.0)
	elif pos.y > most - 4.0:
		up = minf(up, most - pos.y)
	_rising = move_toward(_rising, up, 16.0 * delta)
	var f := forward_of(yaw)
	var r := right_of(yaw)
	var blocked := false
	var ahead := false
	for i in FEEL.size():
		var p := pos + r * FEEL[i].x + Vector3(0, FEEL[i].y, 0) - f * FEEL[i].z
		if _fill(Vector3i(p.floor())) != 0.0:
			ahead = true
			blocked = blocked or i != 1
	if ahead:
		_rising = LIFT_OVER
	if not blocked:
		pos += f * speed * delta
	else:
		speed = maxf(speed - 20.0 * delta, rules.num("slow"))
	var gale: Vector3 = wind.call(pos) if wind.is_valid() else Vector3.ZERO
	if gale != Vector3.ZERO:
		pos += gale * delta
		yaw = rotate_toward(yaw, atan2(-gale.x, -gale.z), minf(gale.length() * 0.09, 2.4) * delta)  # (it is turned round, too)
	var next := pos.y + _rising * delta
	if _rising <= 0.0:
		var s := surface(pos.x, pos.z, pos.y)
		if s.ok and next <= float(s.y) and pos.y >= float(s.y) - CLIMB:
			_land(float(s.y))
			return
	pos.y = next
	pitch = lerpf(pitch, clampf(atan2(_rising, maxf(speed, 6.0)) * 0.8, -0.6, 0.6), clampf(5.0 * delta, 0.0, 1.0))
	roll = _turning * BANK + (sin(_time * 9.0) * 0.25 if shaken > 0.0 else 0.0)


func _land(y: float) -> void:
	pos.y = y
	in_air = false
	falling = 0.0
	_rising = 0.0
	_turning = 0.0
	_slope = Vector2.ZERO
