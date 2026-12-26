class_name NightRaid
extends RefCounted
## S13-4: the Snuffer out in the silent valley at night, on his way to a lamp that burns: the rules, one step at a time (RaidSync runs one on
## the host, RaidView draws it). He walks over the land with his pole; whoever comes in time stands by the lamp with a light, throws him back
## (Snuffer's own numbers, where they are the same), gets out of the way when he charges, and has driven him off once his nerve is gone. If
## nobody does, he caps the lamp and goes. Places are blocks in the world; `floor_at` says where one can stand.
##
##   act: walk -> raise / press -> swing ..., reel -> charge -> swing, and at last "run" (driven off, dawn, or he has what he came for)

## How far from the lamp he comes out of the dark.
const FROM_NEAR := 34.0
const FROM_FAR := 46.0
## Thrown back this often he has had enough: one player, and for each one more.
const NERVE := 4
const NERVE_MORE := 1
const WALKS := 3.0
const RUNS := 7.5
const RUN_FOR := 4.0
## Where he can't get on for this long (seconds) he goes through the mist and comes out nearer.
const STUCK := 2.5
const THROUGH_MIST := 7.0
## From this far off the pole reaches a lamp that he can't get closer to.
const LONG_REACH := 7.0
const SHADES := 6
## The last of them are not after people: they slip off to the lamp and dim it (three touches put it out). One every so many seconds, from this far.
const FIRST_SLIPPER := 4
const SLIPS := 7.0
const SLIPS_FROM := 13.0
const SLIP_FAST := 2.3
const DIMS := 0.34
## A swing reaches a shade this far off.
const SWUNG := 4.2
## A light comes back in this long (seconds). Holding it by the lamp costs nothing out here: whoever only stands there can still throw him back.
const LIGHT_BACK := 5.0
## Nearer to the lamp than this he steps back first.
const TOO_NEAR := 1.4
const RAISE := 4.0
## A step up or down he takes in his stride.
const STEP := 1.2
const ACTS: Array[String] = ["walk", "raise", "press", "swing", "reel", "charge", "run"]
## What has come of it: still going on; driven off; the lamp is out; morning came first.
const OVERS: Array[String] = ["", "driven", "out", "dawn"]

## Callable(at: Vector3, how far up or down to look: int) -> float: the height of the ground to stand on there, or NAN.
var floor_at: Callable
## Which lamp (a StorySync id) and where its flame is.
var id := ""
var lamp := Vector3.ZERO
var pos := Vector3.ZERO
var act := "walk"
var act_t := 0.0
var nerve := NERVE
var full := NERVE
var over := ""
## He is gone: nothing more to see.
var gone := false
## Everybody's own light, 0..1 (peer -> _), for those who carry one.
var lights: Dictionary = {}
var shades: Array[Vector3] = []
## How bright the lamp still is: 1..0.
var glow := 1.0
## Peers who have thrown him back or held him off.
var helped: Dictionary = {}
var hard := 1.0
## As Snuffer.hits.
var hits: Array = []

var _patience := 0.0
var _braced := 0.0
var _away := Vector3.ZERO
var _prey := 0
var _side := 1.0
var _best := INF
var _stuck := 0.0
var _called := false
var _slip_in := 3.0
var _slipped := 0


func _init() -> void:
	shades.resize(SHADES)
	shades.fill(Snuffer.NO_SHADE)


## He sets out for lamp `p_id` at `p_lamp`, from the side where nobody is. False: there is no way for him to come.
func begin(p_id: String, p_lamp: Vector3, people: Dictionary) -> bool:
	id = p_id
	lamp = p_lamp
	full = NERVE + NERVE_MORE * clampi(people.size() - 1, 0, 4)
	nerve = full
	var best := -INF
	for i in 24:
		var a := TAU * i / 16.0
		var far := FROM_NEAR if i % 2 == 0 else FROM_FAR
		var at := lamp + Vector3(cos(a), 0, sin(a)) * far
		var y: float = floor_at.call(at, 14)
		if is_nan(y):
			continue
		var nearest := 90.0
		for p: Vector3 in people.values():
			nearest = minf(nearest, _flat(p - at))
		if nearest > best:
			best = nearest
			pos = Vector3(at.x, y, at.z)
	return best > 16.0


## Time goes on. `people`: peer -> where they stand; `carry`: peer -> they have a light with them.
func step(delta: float, people: Dictionary, carry: Dictionary) -> void:
	if gone:
		return
	for peer: int in lights.keys():
		if not people.has(peer) or not carry.get(peer, false):
			lights.erase(peer)
	for peer: int in people:
		if carry.get(peer, false) and not lights.has(peer):
			lights[peer] = 1.0
	_braced = maxf(_braced - delta, 0.0)
	var guards := guarding(people) if act in ["walk", "raise", "press"] else ([] as Array[int])
	match act:
		"walk":
			var to := lamp - pos
			if _flat(to) < TOO_NEAR and _stuck < STUCK:
				_stuck += delta
				_slide(_way(-to) * WALKS * delta)
			elif _flat(to) <= Snuffer.REACH or _go(lamp, WALKS * hard, delta):
				_do("raise")
				_patience = Snuffer.patience(people.size()) / hard
		"raise", "press":
			_at_the_lamp(delta, guards)
		"swing":
			act_t += delta * hard / Snuffer.SWING
			if act_t >= 1.0:
				_strike(people)
				_do("walk")
		"reel":
			act_t += delta / Snuffer.REEL
			_slide(_away * Snuffer.REEL_FAST * delta)
			if act_t >= 1.0:
				_braced = Snuffer.BRACED
				_prey = _nearest(people)
				if nerve <= 0:
					_end("driven")
				else:
					_do("charge" if (full - nerve) % 2 == 0 and _prey != 0 else "walk")
		"charge":
			act_t += delta / Snuffer.CHARGE
			if people.has(_prey):
				_go(people[_prey], Snuffer.CHARGE_FAST * hard, delta)
			if act_t >= 1.0 or not people.has(_prey) or _flat((people[_prey] as Vector3) - pos) < Snuffer.CHARGE_NEAR:
				_do("swing")
		"run":
			act_t += delta / RUN_FOR
			_go(pos + _away * 20.0, RUNS if over == "driven" else WALKS, delta)
			if act_t >= 1.0:
				gone = true
	for peer: int in lights:
		if act == "press" and guards.has(peer):
			helped[peer] = true
		lights[peer] = minf(float(lights[peer]) + delta / LIGHT_BACK, 1.0)
	_send_shades(delta, people)


## Morning has come, or whoever was there has gone: he leaves.
func leave(why: String) -> void:
	if over == "":
		_end(why)


func _end(why: String) -> void:
	over = why
	shades.fill(Snuffer.NO_SHADE)
	if why != "driven" or _away == Vector3.ZERO:
		_away = _way(pos - lamp)
	_do("run")


func _do(what: String) -> void:
	act = what
	act_t = 0.0
	_best = INF
	_stuck = 0.0


func _at_the_lamp(delta: float, guards: Array[int]) -> void:
	if guards.is_empty():
		if act == "press":
			_do("raise")
		act_t += delta * hard / RAISE
		if act_t >= 1.0:
			_end("out")
		return
	if act == "raise":
		_do("press")
	act_t += delta
	_patience -= delta
	if _patience <= 0.0:
		_do("swing")


func _strike(people: Dictionary) -> void:
	for peer: int in people:
		var to := (people[peer] as Vector3) - pos
		if _flat(to) < Snuffer.SWING_FAR and absf(to.y) < 4.5:
			if lights.has(peer):
				lights[peer] = maxf(float(lights[peer]) - Snuffer.SWING_COSTS, 0.0)
			hits.append([peer, _way(to), "pole"])


## Half his nerve is gone: he calls his shades, once.
func _send_shades(delta: float, people: Dictionary) -> void:
	if not _called and nerve * 2 <= full and act == "walk" and not people.is_empty():
		_called = true
		for i in mini(people.size() + 1, FIRST_SLIPPER):
			var a := TAU * (i + 0.5) / FIRST_SLIPPER
			shades[i] = pos + Vector3(sin(a), 0, cos(a)) * 7.0
	_slip(delta)
	for i in FIRST_SLIPPER:
		if shades[i] == Snuffer.NO_SHADE:
			continue
		var near := _nearest(people, shades[i])
		if near == 0:
			shades[i] = Snuffer.NO_SHADE
			continue
		shades[i] = shades[i].move_toward(people[near], Snuffer.SHADE_FAST * hard * delta)
		if (shades[i] as Vector3).distance_to(people[near]) < Snuffer.SHADE_TOUCH:
			if lights.has(near):
				lights[near] = maxf(float(lights[near]) - Snuffer.SHADE_COSTS, 0.0)
			hits.append([near, _way((people[near] as Vector3) - shades[i]), "shade"])
			shades[i] = Snuffer.NO_SHADE


## Some slip off to the lamp, once he is near it.
func _slip(delta: float) -> void:
	if over != "" or _flat(pos - lamp) > SLIPS_FROM * 1.5:
		return
	_slip_in -= delta
	var free := range(FIRST_SLIPPER, SHADES).filter(func(k: int) -> bool: return shades[k] == Snuffer.NO_SHADE)
	if _slip_in <= 0.0 and not free.is_empty():
		_slip_in = SLIPS / hard
		_slipped += 1
		var a := _slipped * 2.4
		shades[free[0]] = lamp + Vector3(sin(a), 0, cos(a)) * SLIPS_FROM
	for i in range(FIRST_SLIPPER, SHADES):
		if shades[i] == Snuffer.NO_SHADE:
			continue
		shades[i] = shades[i].move_toward(lamp, SLIP_FAST * hard * delta)
		if shades[i].distance_to(lamp) < 0.6:
			shades[i] = Snuffer.NO_SHADE
			glow = maxf(glow - DIMS, 0.0)
			if glow <= 0.0:
				_end("out")
				return


## `peer`, standing at `at`, swings at shade `i`.
func swing(peer: int, i: int, at: Vector3) -> bool:
	if i < 0 or i >= SHADES or shades[i] == Snuffer.NO_SHADE or shades[i].distance_to(at) > SWUNG:
		return false
	shades[i] = Snuffer.NO_SHADE
	helped[peer] = true
	return true


## `peer`, standing at `at`, raises their light.
func flare(peer: int, at: Vector3) -> bool:
	if over != "" or float(lights.get(peer, 0.0)) < Snuffer.FLARE_COSTS:
		return false
	var did := false
	if can_throw_back(at):
		_away = _way(pos - at)
		nerve -= 1
		helped[peer] = true
		_do("reel")
		did = true
	for i in SHADES:
		if shades[i] != Snuffer.NO_SHADE and shades[i].distance_to(at) < Snuffer.FLARE_FAR:
			shades[i] = Snuffer.NO_SHADE
			did = true
	if did:
		lights[peer] = float(lights[peer]) - Snuffer.FLARE_COSTS
	return did


func can_throw_back(at: Vector3) -> bool:
	return over == "" and not act in ["reel", "run"] and _braced <= 0.0 and (pos - at).length() < Snuffer.FLARE_FAR


func braced() -> bool:
	return _braced > 0.0


func guarding(people: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for peer: int in people:
		if float(lights.get(peer, 0.0)) > 0.0 and _flat((people[peer] as Vector3) - lamp) < Snuffer.GUARD:
			out.append(peer)
	return out


## Goes towards `to` over the land, round what stands in the way. True: he gets no nearer to the lamp, but his pole reaches it.
func _go(to: Vector3, fast: float, delta: float) -> bool:
	var way := _way(to - pos)
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var d := way.rotated(Vector3.UP, turn * _side)
		if _can_step(d, minf(fast * delta, _flat(to - pos)) if turn == 0.0 else fast * delta):
			if turn < 0.0:
				_side = -_side
			break
	var far := _flat(to - pos)
	if far < _best - 0.5:
		_best = far
		_stuck = 0.0
	else:
		_stuck += delta
	if _stuck < STUCK or act != "walk":
		return false
	if far < LONG_REACH:
		return true
	_stuck = 0.0
	_best = INF
	for on: float in [THROUGH_MIST, THROUGH_MIST * 1.6, THROUGH_MIST * 2.4]:
		var at := pos + way * minf(on, far - 1.5)
		var y: float = floor_at.call(at, 14)
		if not is_nan(y):
			pos = Vector3(at.x, y, at.z)
			return false
	return far < LONG_REACH * 2.0


func _can_step(d: Vector3, far: float) -> bool:
	var ahead := pos + d * (far + 0.35)
	var y: float = floor_at.call(ahead, 1)
	if is_nan(y) or absf(y - pos.y) > STEP:
		return false
	var at := pos + d * far
	var here: float = floor_at.call(at, 1)
	pos = Vector3(at.x, here if not is_nan(here) else y, at.z)
	return true


func _slide(by: Vector3) -> void:
	_can_step(by.normalized(), by.length())


func _nearest(people: Dictionary, from := Vector3.INF) -> int:
	var at := from if from.is_finite() else pos
	var near := 0
	for peer: int in people:
		if near == 0 or _flat((people[peer] as Vector3) - at) < _flat((people[near] as Vector3) - at):
			near = peer
	return near


static func _way(v: Vector3) -> Vector3:
	return Snuffer._way(v)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [id, lamp, pos, act, act_t, nerve, full, over, gone, lights.duplicate(), PackedVector3Array(shades), _braced, glow]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 13:
		return false
	var a: Array = d
	if not (a[0] is String and a[1] is Vector3 and (a[1] as Vector3).is_finite() and a[2] is Vector3 and (a[2] as Vector3).is_finite() and a[3] is String and ACTS.has(a[3])
			and a[4] is float and a[5] is int and a[6] is int and a[7] is String and OVERS.has(a[7]) and a[8] is bool and a[9] is Dictionary
			and a[10] is PackedVector3Array and (a[10] as PackedVector3Array).size() == SHADES and a[11] is float and a[12] is float):
		return false
	id = a[0]
	lamp = a[1]
	pos = a[2]
	act = a[3]
	act_t = a[4]
	full = clampi(a[6], 1, 20)
	nerve = clampi(a[5], 0, full)
	over = a[7]
	gone = a[8]
	lights = {}
	for peer: Variant in a[9]:
		if peer is int and a[9][peer] is float:
			lights[peer] = a[9][peer]
	shades.assign(Array(a[10]))
	_braced = a[11]
	glow = clampf(a[12], 0.0, 1.0)
	return true
