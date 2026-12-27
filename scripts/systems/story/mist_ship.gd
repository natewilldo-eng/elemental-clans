class_name MistShip
extends RefCounted
## S14-2: the Mist Captain before a lighthouse at night: the rules, one step at a time (ShipSync runs one on the host, ShipView draws it).
## His ship sails on the fog itself, level with the lamp room, to and fro and always nearer. Whoever stands in the lamp room can turn the
## great beam: where it rests on the ship, the fog the ship is made of burns away. His crew, hands of mist, climb the tower outside, come over
## the rail and close round the flame; he throws balls of fog at it too. Both can be swatted, and the beam burns the fog balls. When the ship
## is burned away, it is over; when the flame is out, he has the lamp. Nobody is hurt. Places are blocks in the world.
##
##   act: sail -> hide (he slips into the fog, and comes out elsewhere) -> sail ...; at last "wreck" (burned away) or "away"

const ACTS: Array[String] = ["sail", "hide", "wreck", "away"]
## What has come of it: still going on; the ship is gone; the lamp is out; morning came first.
const OVERS: Array[String] = ["", "driven", "gone", "dawn"]
## Where a hand of mist is: nowhere; coming over from the ship; climbing the tower; coming in over the rail; on the lamp.
enum {NONE, OVER, CLIMB, IN, ON}
const HANDS := 5
const SHOTS := 2
## How far off he begins, how near he comes, and how far the beam can push him back.
const FAR := 72.0
const CLOSE := 24.0
const BACK := 60.0
const COMES := 2.0
const PUSHED := 3.0
## Blocks a second, to and fro; how far to each side of `heading` he sails.
const SAILS := 7.0
const ARC := 1.05
const TURNS := 4.0
## The middle of the ship is this much lower than the lamp.
const LOWER := 1.5
## How near the beam's direction something must be to be in it; and how fast the lamp turns.
const IN_BEAM := 0.13
const BALL_IN_BEAM := 0.15
const BEAM_TURNS := 1.7
const IDLE_TURN := 0.4
## Seconds of light on it that burn the ship away: one player, and for each one more.
const BURN := 23.0
const BURN_MORE := 3.0
## With this much of him left he slips away.
const SLIPS: Array[float] = [0.66, 0.33]
const HIDE := 2.6
## The flame loses so much a second to each hand on it, and to the ship close by; a ball of fog takes so much at once.
const HAND_DRAIN := 0.03
const SHIP_DRAIN := 0.035
const BALL_DRAIN := 0.09
const MENDS := 0.004
const HAND_DIMS := 0.22
const HAND_EVERY := 3.6
const HAND_FLIES := 11.0
const HAND_CLIMBS := 3.2
const HAND_COMES := 2.3
const FOOT := 13.0
const RAIL := 7.0
const BALL_EVERY := 4.6
const BALL_FLIES := 13.0
const BALL_BURNS := 0.3
## They come from the side, not down the beam.
const BALL_SWINGS := 19.0
## A swing reaches this far.
const SWUNG := 4.4
## In the lamp room or on the gallery: this near the lamp.
const AT_LAMP := 6.9
const AT_LAMP_UP := 2.6
## The beam stays with whoever holds it until they have let go for so long.
const LETS_GO := 0.5
const LONGEST := 260.0
const WRECK := 9.0

var key := ""
## The middle of the flame.
var lamp := Vector3.ZERO
## The way out from the lamp to the middle of where he sails (an angle: x = sin, z = cos).
var heading := 0.0
var angle := 0.0
var dist := FAR
var act := "sail"
var act_t := 0.0
var over := ""
var gone := false
var hull := 1.0
var flame := 1.0
var beam := Vector3.FORWARD
## The peer who holds the beam, or 0.
var keeper := 0
var hands_at: Array[int] = []
var hands: Array[Vector3] = []
## Balls of fog in the air; INF.x: none.
var balls: Array[Vector3] = []
var lit := false
var hard := 1.0
var players := 1
var helped: Dictionary = {}

var _aim := Vector3.FORWARD
var _aim_age := 99.0
var _way := 1.0
var _turn_in := TURNS
var _lit_for := 0.0
var _hand_in := 5.0
var _ball_in := 9.0
var _warm: Array[float] = []
## Where each ball of fog was thrown, how far on it is (0 to 1), and how far to which side it swings.
var _thrown: Array[Vector3] = []
var _on: Array[float] = []
var _swings: Array[Vector3] = []
var _balls_made := 0
var _slipped := 0
var _time := 0.0
var _made := 0

const NOWHERE := Vector3(0, -10000, 0)


func _init() -> void:
	for i in HANDS:
		hands_at.append(NONE)
		hands.append(NOWHERE)
	for i in SHOTS:
		balls.append(NOWHERE)
		_warm.append(0.0)
		_thrown.append(NOWHERE)
		_on.append(0.0)
		_swings.append(Vector3.ZERO)


func begin(p_key: String, p_lamp: Vector3, p_heading: float, count: int) -> void:
	key = p_key
	lamp = p_lamp
	heading = p_heading
	angle = p_heading + 0.5
	players = clampi(count, 1, 6)
	beam = Vector3(sin(heading + PI * 0.7), 0, cos(heading + PI * 0.7))


## The middle of his ship.
func ship() -> Vector3:
	return lamp + Vector3(sin(angle) * dist, -LOWER, cos(angle) * dist)


## How bright the flame burns, seeing what lies on it.
func power() -> float:
	return clampf(1.0 - HAND_DIMS * hands_at.count(ON), 0.15, 1.0) if over != "gone" else 0.0


func step(delta: float) -> void:
	if gone:
		return
	_time += delta
	if _time > LONGEST:
		leave("dawn")
	_turn_beam(delta)
	lit = false
	act_t += delta
	match act:
		"sail":
			_sail(delta)
		"hide":
			if act_t >= HIDE:
				_come_out()
		"wreck", "away":
			dist += delta * (9.0 if act == "away" else 0.0)
			if act_t >= WRECK:
				gone = true
	if over == "":
		_move_hands(delta)
		_move_balls(delta)
	if over == "":
		var on := hands_at.count(ON)
		if on == 0 and dist > CLOSE + 4.0:
			flame = minf(flame + MENDS * delta, 1.0)
		flame -= on * HAND_DRAIN * hard * delta
		if flame <= 0.0:
			leave("gone")


func leave(why: String) -> void:
	if over != "":
		return
	over = why
	act = "wreck" if why == "driven" else "away"
	act_t = 0.0
	keeper = 0
	for i in HANDS:
		hands_at[i] = NONE
	for i in SHOTS:
		balls[i] = NOWHERE
	hull = maxf(hull, 0.0)
	flame = 0.0 if why == "gone" else flame


func _turn_beam(delta: float) -> void:
	_aim_age += delta
	if _aim_age > LETS_GO:
		keeper = 0
	if keeper == 0:
		beam = beam.rotated(Vector3.UP, IDLE_TURN * delta)
		beam = Vector3(beam.x, move_toward(beam.y, -0.05, delta * 0.2), beam.z).normalized()
		return
	var off := beam.angle_to(_aim)
	if off > 0.0005:
		var axis := beam.cross(_aim)
		beam = _aim if off <= BEAM_TURNS * delta else beam.rotated(axis.normalized() if axis.length() > 0.0001 else Vector3.UP, BEAM_TURNS * delta).normalized()


func in_beam(at: Vector3, wide: float) -> bool:
	return keeper != 0 and beam.angle_to(at - lamp) < wide


func _sail(delta: float) -> void:
	_turn_in -= delta * hard
	var out := angle - heading
	if absf(out) > ARC and signf(out) == signf(_way) or _turn_in <= 0.0:
		_way = -signf(out) if absf(out) > ARC else -_way
		_turn_in = TURNS + sin(_time * 7.3) * 2.0
	angle += _way * SAILS * hard * delta / maxf(dist, 10.0)
	lit = in_beam(ship(), IN_BEAM)
	if lit:
		_lit_for += delta
		helped[keeper] = true
		hull -= delta * power() / (BURN + BURN_MORE * (players - 1))
		dist = minf(dist + PUSHED * delta, maxf(BACK, dist))
		if _lit_for > 2.4 and _turn_in > 0.5:  # (it smarts: he goes about)
			_lit_for = 0.0
			_turn_in = 0.0
	else:
		_lit_for = maxf(_lit_for - delta, 0.0)
		dist = maxf(dist - COMES * hard * delta, CLOSE)
		if dist <= CLOSE + 0.5:
			flame -= SHIP_DRAIN * hard * delta
	if hull <= 0.0:
		leave("driven")
	elif _slipped < SLIPS.size() and hull < SLIPS[_slipped]:
		_slipped += 1
		act = "hide"
		act_t = 0.0


## Out of the fog again, on the other side; and everything at once.
func _come_out() -> void:
	act = "sail"
	act_t = 0.0
	angle = heading - signf(angle - heading if angle != heading else 1.0) * ARC * 0.8
	dist = clampf(dist + 6.0, 38.0, BACK)
	_turn_in = TURNS
	_hand_in = 0.0
	_ball_in = 1.0


func _move_hands(delta: float) -> void:
	_hand_in -= delta * hard
	var most := mini(2 * players, HANDS)  # (alone, one has the beam to see to as well)
	if _hand_in <= 0.0 and act == "sail":
		var free := hands_at.find(NONE)
		if free >= 0 and HANDS - hands_at.count(NONE) < most:
			hands_at[free] = OVER
			hands[free] = ship() + Vector3(0, -2, 0)
			_made += 1
		_hand_in = HAND_EVERY - (1.5 if players > 2 else 0.0)
	for i in HANDS:
		var at := hands[i]
		var side := _side(i)
		match hands_at[i]:
			OVER:
				var foot := lamp + side * RAIL + Vector3(0, -FOOT, 0)
				hands[i] = at.move_toward(foot, HAND_FLIES * hard * delta)
				if hands[i].distance_to(foot) < 0.1:
					hands_at[i] = CLIMB
			CLIMB:
				hands[i] = lamp + side * RAIL + Vector3(0, at.y - lamp.y + HAND_CLIMBS * hard * delta, 0)
				if hands[i].y >= lamp.y + 0.4:
					hands_at[i] = IN
			IN:
				hands[i] = at.move_toward(lamp + side * 1.0, HAND_COMES * hard * delta)
				if hands[i].distance_to(lamp + side * 1.0) < 0.05:
					hands_at[i] = ON


## The side of the tower hand `i` climbs: another one each time.
func _side(i: int) -> Vector3:
	var a := heading + i * 2.4 + 0.6
	return Vector3(sin(a), 0, cos(a))


func _move_balls(delta: float) -> void:
	_ball_in -= delta
	if _ball_in <= 0.0 and act == "sail":
		_ball_in = BALL_EVERY
		var free := balls.find(NOWHERE)
		if free >= 0:
			balls[free] = ship() + Vector3(0, 3, 0)
			_warm[free] = 0.0
			_thrown[free] = balls[free]
			_on[free] = 0.0
			_balls_made += 1
			_swings[free] = Vector3(cos(angle), 0.25, -sin(angle)) * (BALL_SWINGS if _balls_made % 2 == 1 else -BALL_SWINGS)
			_swings[free].y = absf(_swings[free].y)
	for i in SHOTS:
		if balls[i] == NOWHERE:
			continue
		_on[i] = minf(_on[i] + BALL_FLIES * hard * delta / maxf(_thrown[i].distance_to(lamp), 1.0), 1.0)
		balls[i] = _thrown[i].lerp(lamp, _on[i]) + _swings[i] * sin(_on[i] * PI)
		if in_beam(balls[i], BALL_IN_BEAM):
			_warm[i] += delta * power()
			if _warm[i] >= BALL_BURNS:
				balls[i] = NOWHERE
				helped[keeper] = true
				continue
		if balls[i].distance_to(lamp) < 0.6:
			balls[i] = NOWHERE
			flame -= BALL_DRAIN


# --- What players do ------------------------------------------------------------------------------

## Whether somebody whose feet are at `at` is in the lamp room or on the gallery.
func is_up(at: Vector3) -> bool:
	return Vector2(at.x - lamp.x, at.z - lamp.z).length() < AT_LAMP and absf(at.y + 1.5 - lamp.y) < AT_LAMP_UP


## `peer`, standing at `at`, turns the beam towards `dir`. One at a time holds it.
func steer(peer: int, at: Vector3, dir: Vector3) -> bool:
	if over != "" or not is_up(at) or not dir.is_finite() or dir.length() < 0.01 or keeper != 0 and keeper != peer:
		return false
	keeper = peer
	_aim = dir.normalized()
	_aim_age = 0.0
	return true


## What a swing of somebody at `at` looking along `look` would hit: 0 to HANDS - 1 a hand, HANDS and up a ball of fog, -1 nothing.
func aimed_at(at: Vector3, look: Vector3) -> int:
	var eye := at + Vector3(0, 1.6, 0)
	var best := -1
	var most := 0.45
	for i in HANDS + SHOTS:
		if i < HANDS and hands_at[i] < CLIMB or i >= HANDS and balls[i - HANDS] == NOWHERE:
			continue
		var to := (hands[i] if i < HANDS else balls[i - HANDS]) - eye
		if to.length() > SWUNG:
			continue
		var straight := to.normalized().dot(look) if to.length() > 0.8 else 1.0
		if straight > most:
			most = straight
			best = i
	return best


## `peer`, standing at `at`, swings at `i` (as aimed_at counts).
func swat(peer: int, i: int, at: Vector3) -> bool:
	if over != "" or i < 0 or i >= HANDS + SHOTS:
		return false
	var there := hands[i] if i < HANDS else balls[i - HANDS]
	if i < HANDS and hands_at[i] < CLIMB or there == NOWHERE or there.distance_to(at + Vector3(0, 1.6, 0)) > SWUNG + 0.8:
		return false
	helped[peer] = true
	if i < HANDS:
		hands_at[i] = NONE
		hands[i] = NOWHERE
	else:
		balls[i - HANDS] = NOWHERE
	return true


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [key, lamp, heading, angle, dist, act, act_t, over, gone, hull, flame, beam, keeper, PackedInt32Array(hands_at), PackedVector3Array(hands), PackedVector3Array(balls), lit]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 17:
		return false
	var a: Array = d
	if not (a[0] is String and a[1] is Vector3 and a[5] is String and ACTS.has(a[5]) and a[7] is String and OVERS.has(a[7]) and a[8] is bool
			and a[11] is Vector3 and a[12] is int and a[13] is PackedInt32Array and a[13].size() == HANDS and a[14] is PackedVector3Array and a[14].size() == HANDS
			and a[15] is PackedVector3Array and a[15].size() == SHOTS and a[16] is bool):
		return false
	for k: int in [2, 3, 4, 6, 9, 10]:
		if not a[k] is float or not is_finite(a[k]):
			return false
	for v: Vector3 in [a[1], a[11]] + Array(a[14]) + Array(a[15]):
		if not v.is_finite():
			return false
	for h: int in a[13]:
		if h < NONE or h > ON:
			return false
	if (a[11] as Vector3).length() < 0.01:
		return false
	key = a[0]
	lamp = a[1]
	heading = a[2]
	angle = a[3]
	dist = clampf(a[4], 5.0, 400.0)
	act = a[5]
	act_t = a[6]
	over = a[7]
	gone = a[8]
	hull = clampf(a[9], 0.0, 1.0)
	flame = clampf(a[10], 0.0, 1.0)
	beam = a[11]
	keeper = a[12]
	hands_at.assign(Array(a[13]))
	hands.assign(Array(a[14]))
	balls.assign(Array(a[15]))
	lit = a[16]
	return true
