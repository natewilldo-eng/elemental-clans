class_name BellChase
extends RefCounted
## S14-1: the Bell Thief in a village at night: the rules, one step at a time (ThiefSync runs one on the host, ThiefView draws it). Four
## bells hang at the four homes round the square. He looks out from a roof, leaps down to one, unhooks it, dashes along to the next home and
## is up on its roof again. Whoever gets near enough lays hold of him: a bell falls out of his sack, and one of his magpies dives for it, unless
## somebody picks it up first. Caught often enough he gives up; with all four in his sack he runs for the open country, and can still be
## caught there. Nobody is hurt: a magpie only gives a push. Places are blocks in the world.
##
##   act: perch -> leap -> take -> dash -> leap -> perch ...; "caught"; "flee" (he has them all); at last "run"

const ACTS: Array[String] = ["perch", "leap", "take", "dash", "caught", "flee", "run"]
## What has come of it: still going on; he has given up; he is away with the bells; morning came first.
const OVERS: Array[String] = ["", "driven", "gone", "dawn"]
const BELLS := 4
## Where a bell is: at its home, in his sack, on the ground, carried by a magpie.
enum {HUNG, SACK, LOOSE, CARRIED}
const BIRDS := 3
## Caught this often he has had enough: one player, and for each one more.
const NERVE := 5
const NERVE_MORE := 1
const PERCH := 1.7
const TAKE := 1.2
const CAUGHT := 0.9
## Blocks a second. (A player runs 8.)
const DASH := 6.3
const FLEE := 6.7
const RUN := 9.0
const RUN_FOR := 3.5
const LEAP := 12.5
## From this near a player can lay hold of him, on the same level.
const GRAB := 2.9
const GRAB_UP := 2.4
## On a roof he is off as soon as somebody is this near (after a moment: a quick one gets him).
const WARY := 4.5
const WARY_FOR := 0.45
## This far from the village, with the bells, he is gone.
const AWAY := 62.0
## A bell on the ground: how near one picks it up, and how long the magpies leave it.
const PICK_UP := 1.7
const LEFT_ALONE := 1.4
const BIRD_FAST := 5.2
const BIRD_CARRY := 4.0
const CIRCLES := 9.0
## A swing reaches a magpie this far off; then it keeps away for so long.
const SWUNG := 4.6
const BIRD_OFF := 4.0
## One swoops at somebody every so often.
const SWOOPS := 6.0
const PECK := 1.0
## He does not stay for ever.
const LONGEST := 300.0
const STEP := 1.2

## Callable(at: Vector3, how far up or down to look: int) -> float: the height of the ground to stand on there, or NAN.
var floor_at: Callable
## The village, its middle on the ground; at each home the ridge of its roof (where he stands), and the ground before its bell.
var id := ""
var middle := Vector3.ZERO
var roofs: Array[Vector3] = []
var spots: Array[Vector3] = []
var pos := Vector3.ZERO
var act := "perch"
var act_t := 0.0
## The home he is at or on his way to (0 to 3).
var target := 0
var nerve := NERVE
var full := NERVE
var over := ""
var gone := false
## Each bell: where it is (HUNG...), and the place, if it is on the ground.
var bells: Array[int] = [HUNG, HUNG, HUNG, HUNG]
var fallen: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var birds: Array[Vector3] = []
## The bell each magpie carries, or -1.
var beaks: Array[int] = [-1, -1, -1]
var hard := 1.0
## Peers who have caught him, saved a bell or driven off a magpie.
var helped: Dictionary = {}
## [[peer, direction], ...]: whom a magpie has pushed; emptied by whoever reads it.
var hits: Array = []
## Who picked up which bell just now: [[peer, bell], ...]; the same.
var saved: Array = []

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _long := 1.0
var _then := "perch"
var _lain: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _off: Array[float] = [0.0, 0.0, 0.0]
var _swoop: Array[int] = [0, 0, 0]
var _swoop_in := SWOOPS
var _near_for := 0.0
var _way := Vector3.FORWARD
var _time := 0.0
var _drops := 0


func begin(p_id: String, p_middle: Vector3, p_roofs: Array[Vector3], p_spots: Array[Vector3], people: Dictionary) -> void:
	id = p_id
	middle = p_middle
	roofs = p_roofs
	spots = p_spots
	full = NERVE + NERVE_MORE * clampi(people.size() - 1, 0, 4)
	nerve = full
	target = _farthest_roof(people)
	pos = roofs[target]
	for i in BIRDS:
		birds.append(_circle(i))


## Time goes on. `people`: peer -> where they stand.
func step(delta: float, people: Dictionary) -> void:
	if gone:
		return
	_time += delta
	if _time > LONGEST and over == "":
		leave("dawn")
	match act:
		"perch":
			act_t += delta * hard / PERCH
			_near_for = _near_for + delta if _nearest(people, pos) < WARY else 0.0
			if _near_for > WARY_FOR:
				target = _farthest_roof(people)
				_leap(roofs[target], "perch")
			elif act_t >= 1.0:
				_next(people)
		"leap":
			act_t += delta / _long
			var t := minf(act_t, 1.0)
			pos = _from.lerp(_to, t) + Vector3(0, sin(t * PI) * (1.6 + _from.distance_to(_to) * 0.13), 0)
			if act_t >= 1.0:
				pos = _to
				_do(_then)
		"take":
			act_t += delta * hard / TAKE
			if act_t >= 1.0:
				if bells[target] == HUNG:
					bells[target] = SACK
				_dash_on(people)
		"dash":
			act_t += delta
			if _go(spots[target], DASH * hard, delta, "dash") or act_t > 5.0:
				_leap(roofs[target], "perch")
		"caught":
			act_t += delta / CAUGHT
			if act_t >= 1.0:
				if nerve <= 0:
					_end("driven")
				else:
					target = _farthest_roof(people)
					_leap(roofs[target], "perch")
		"flee":
			act_t += delta
			if _go(pos + _way * 12.0, FLEE * hard, delta, "flee") or _flat(pos - middle) > AWAY or act_t > 20.0:
				_end("gone")
		"run":
			act_t += delta / RUN_FOR
			_go(pos + _way * 12.0, RUN, delta, "run")
			if act_t >= 1.0:
				gone = true
	_fly(delta, people)
	_pick_up(delta, people)


func leave(why: String) -> void:
	if over == "":
		_end(why)


func _end(why: String) -> void:
	over = why
	if why != "gone":  # (what he has with him, he leaves behind)
		bells.fill(HUNG)
	beaks.fill(-1)
	_swoop.fill(0)
	_way = _out(pos)
	_do("run")


func _do(what: String) -> void:
	act = what
	act_t = 0.0
	_near_for = 0.0


func _leap(to: Vector3, then: String) -> void:
	_from = pos
	_to = to
	_then = then
	_long = clampf(pos.distance_to(to) / LEAP, 0.5, 3.0)
	_do("leap")


## The next bell he goes for: one that hangs, where nobody stands; or, if he has them all, off with them.
func _next(people: Dictionary) -> void:
	var best := -1
	var most := -INF
	for i in BELLS:
		if bells[i] == HUNG:
			var free := minf(_nearest(people, spots[i]), 20.0) - pos.distance_to(spots[i]) * 0.35
			if free > most:
				most = free
				best = i
	if best >= 0:
		target = best
		_leap(spots[best], "take")
	elif bells.all(func(b: int) -> bool: return b == SACK):
		_way = _out(pos)
		for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:  # (away from everybody, over ground he can land on)
			var d := _way.rotated(Vector3.UP, turn)
			var down := middle + d * 24.0
			var y: float = floor_at.call(down, 12)
			if not is_nan(y) and _nearest(people, down) > 6.0 or turn == -2.0:
				_way = d
				_leap(Vector3(down.x, y if not is_nan(y) else middle.y, down.z), "flee")
				return
	else:
		act_t = 0.0  # (his magpies are still after the rest)


## With the bell in his sack: along the square to the next home, on the side where fewer are waiting.
func _dash_on(people: Dictionary) -> void:
	var a := (target + 1) % BELLS
	var b := (target + BELLS - 1) % BELLS
	target = a if _nearest(people, spots[a]) > _nearest(people, spots[b]) else b
	_do("dash")


func _farthest_roof(people: Dictionary) -> int:
	var best := 0
	for i in roofs.size():
		if _nearest(people, roofs[i]) > _nearest(people, roofs[best]):
			best = i
	return best


## The way out of the village from `at`.
func _out(at: Vector3) -> Vector3:
	var d := Vector3(at.x - middle.x, 0, at.z - middle.z)
	return d.normalized() if d.length() > 0.5 else Vector3.FORWARD


## Runs towards `to`, and leaps over what is in the way. True: he is there.
func _go(to: Vector3, fast: float, delta: float, then: String) -> bool:
	var left := Vector3(to.x - pos.x, 0, to.z - pos.z)
	if left.length() < 0.4:
		return true
	var d := left.normalized()
	var on := minf(fast * delta, left.length())
	var y: float = floor_at.call(pos + d * (on + 0.3), 1)
	if not is_nan(y) and absf(y - pos.y) <= STEP:
		var here: float = floor_at.call(pos + d * on, 1)
		pos = Vector3(pos.x + d.x * on, here if not is_nan(here) else y, pos.z + d.z * on)
		return false
	for far: float in [2.5, 4.0, 6.0, 9.0, 13.0]:
		if far > left.length() + 0.5:
			break
		var at := pos + d * far
		y = floor_at.call(at, 9)
		if not is_nan(y):
			_leap(Vector3(at.x, y, at.z), then)
			return false
	_way = _way.rotated(Vector3.UP, 0.9)  # (no way on there)
	return then == "dash"


# --- What players do ------------------------------------------------------------------------------

## Whether somebody at `at` could lay hold of him now.
func can_grab(at: Vector3) -> bool:
	return over == "" and act in ["perch", "take", "dash", "flee"] and _flat(pos - at) < GRAB and absf(pos.y - at.y) < GRAB_UP


## `peer`, standing at `at`, lays hold of him.
func grab(peer: int, at: Vector3) -> bool:
	if not can_grab(at):
		return false
	helped[peer] = true
	nerve = maxi(nerve - (2 if act == "flee" else 1), 0)
	var all := act == "flee"
	if act == "take" and bells[target] == HUNG:  # (it was half off its hook)
		bells[target] = SACK
		_drop(target, pos)
		_do("caught")
		return true
	for i in BELLS:
		if bells[i] == SACK:
			_drop(i, pos)
			if not all:
				break
	_do("caught")
	return true


## `peer`, standing at `at`, swings at magpie `i`.
func swat(peer: int, i: int, at: Vector3) -> bool:
	if over != "" or i < 0 or i >= BIRDS or _off[i] > 0.0 or birds[i].distance_to(at + Vector3(0, 1.4, 0)) > SWUNG:
		return false
	helped[peer] = true
	if beaks[i] >= 0:
		_drop(beaks[i], birds[i])
		beaks[i] = -1
	_off[i] = BIRD_OFF
	_swoop[i] = 0
	return true


## Bell `i` falls at `at`, and rolls a little.
func _drop(i: int, at: Vector3) -> void:
	bells[i] = LOOSE
	_lain[i] = 0.0
	_drops += 1
	for far: float in [2.6, 1.4, 0.0]:
		var a := _drops * 2.4
		var to := at + Vector3(sin(a), 0, cos(a)) * far
		var y: float = floor_at.call(to, 14)
		if not is_nan(y):
			fallen[i] = Vector3(to.x, y, to.z)
			return
	fallen[i] = spots[i]


func _pick_up(delta: float, people: Dictionary) -> void:
	for i in BELLS:
		if bells[i] != LOOSE:
			continue
		_lain[i] += delta
		for peer: int in people:
			var to := (people[peer] as Vector3) - fallen[i]
			if _lain[i] > 0.25 and _flat(to) < PICK_UP and absf(to.y) < 2.5:
				bells[i] = HUNG
				helped[peer] = true
				saved.append([peer, i])
				break


# --- The magpies ----------------------------------------------------------------------------------

func _circle(i: int) -> Vector3:
	var a := _time * 0.8 + TAU * i / BIRDS
	return middle + Vector3(sin(a) * 9.0, CIRCLES + sin(_time * 1.3 + i) * 0.8, cos(a) * 9.0)


func _fly(delta: float, people: Dictionary) -> void:
	_swoop_in -= delta * hard
	for i in BIRDS:
		_off[i] = maxf(_off[i] - delta, 0.0)
		if over != "":
			birds[i] += (_way * 6.0 + Vector3(0, 3.0, 0)) * delta
			continue
		if beaks[i] >= 0:  # to him with it
			birds[i] = birds[i].move_toward(pos + Vector3(0, 1.6, 0), BIRD_CARRY * hard * delta)
			if birds[i].distance_to(pos + Vector3(0, 1.6, 0)) < 0.7:
				bells[beaks[i]] = SACK
				beaks[i] = -1
			continue
		if _off[i] > 0.0:
			birds[i] = birds[i].move_toward(_circle(i) + Vector3(0, 3, 0), 9.0 * delta)
			continue
		var bell := _bell_for(i)
		if bell >= 0:
			_swoop[i] = 0
			birds[i] = birds[i].move_toward(fallen[bell] + Vector3(0, 0.3, 0), BIRD_FAST * hard * delta)
			if birds[i].distance_to(fallen[bell]) < 0.6:
				bells[bell] = CARRIED
				beaks[i] = bell
			continue
		if _swoop[i] == 0 and _swoop_in <= 0.0 and not people.is_empty():
			_swoop_in = SWOOPS
			_swoop[i] = people.keys()[_drops % people.size()] if people.size() > 1 else people.keys()[0]
		if people.has(_swoop[i]):
			var at: Vector3 = (people[_swoop[i]] as Vector3) + Vector3(0, 1.3, 0)
			birds[i] = birds[i].move_toward(at, BIRD_FAST * 1.3 * hard * delta)
			if birds[i].distance_to(at) < PECK:
				hits.append([_swoop[i], Snuffer._way(at - pos if birds[i].distance_to(at) < 0.1 else at - birds[i])])
				_swoop[i] = 0
				_off[i] = BIRD_OFF * 0.5
			continue
		_swoop[i] = 0
		birds[i] = birds[i].move_toward(_circle(i), 6.0 * delta)


## The bell on the ground that magpie `i` goes for: one that no other is nearer to.
func _bell_for(i: int) -> int:
	for bell in BELLS:
		if bells[bell] != LOOSE or _lain[bell] < LEFT_ALONE:
			continue
		var mine := true
		for k in BIRDS:
			if k != i and beaks[k] < 0 and _off[k] <= 0.0 and birds[k].distance_to(fallen[bell]) < birds[i].distance_to(fallen[bell]):
				mine = false
		if mine:
			return bell
	return -1


# --- Little helpers -------------------------------------------------------------------------------

func in_sack() -> int:
	return bells.count(SACK)


func _nearest(people: Dictionary, at: Vector3) -> float:
	var near := 99.0
	for p: Vector3 in people.values():
		near = minf(near, p.distance_to(at))
	return near


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [id, middle, pos, act, act_t, target, nerve, full, over, gone, PackedInt32Array(bells), PackedVector3Array(fallen), PackedVector3Array(birds), PackedInt32Array(beaks), _to]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 15:
		return false
	var a: Array = d
	if not (a[0] is String and a[1] is Vector3 and a[2] is Vector3 and a[3] is String and ACTS.has(a[3]) and a[4] is float and a[5] is int
			and a[5] >= 0 and a[5] < BELLS and a[6] is int and a[7] is int and a[8] is String and OVERS.has(a[8]) and a[9] is bool
			and a[10] is PackedInt32Array and a[10].size() == BELLS and a[11] is PackedVector3Array and a[11].size() == BELLS
			and a[12] is PackedVector3Array and a[12].size() == BIRDS and a[13] is PackedInt32Array and a[13].size() == BIRDS and a[14] is Vector3):
		return false
	for v: Vector3 in [a[1], a[2], a[14]] + Array(a[11]) + Array(a[12]):
		if not v.is_finite():
			return false
	for b: int in a[10]:
		if b < HUNG or b > CARRIED:
			return false
	id = a[0]
	middle = a[1]
	pos = a[2]
	act = a[3]
	act_t = a[4]
	target = a[5]
	full = clampi(a[7], 1, 20)
	nerve = clampi(a[6], 0, full)
	over = a[8]
	gone = a[9]
	bells.assign(Array(a[10]))
	fallen.assign(Array(a[11]))
	birds.assign(Array(a[12]))
	beaks.assign(Array(a[13]))
	_to = a[14]
	return true
