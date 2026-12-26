class_name Snuffer
extends RefCounted
## S13-2: the heart of "The Last Small Light" (docs/FIRST_REGION.md, 7): the fight with the Snuffer, the man who put the valley's lights out and
## means to keep them out. Four lamps stand round a great one. He walks from lamp to lamp and caps their flames with his iron pole. A light
## held by a lamp keeps him from it, until he loses patience and swings; a light raised against him (FLARE) throws him back. Once the four
## have burned together long enough he puts everything out at one blow; then every lamp that was mended answers, everyone lights the great
## lamp together, his pole breaks, and he runs.
## Pure rules, with no nodes: HeartSync runs one on the host, HeartView draws what it says. Places are measured from the great lamp, on the
## floor. He knocks people back and can cost half a heart (never the last ones, and none in Peaceful: HeartSync), and nothing is ever lost.
##
##   four -> gather -> black -> friend -> answers -> hands -> dawn -> rest

static var LAMPS: Array[Vector3] = [Vector3(5.4, 0, 5.4), Vector3(-5.4, 0, 5.4), Vector3(-5.4, 0, -5.4), Vector3(5.4, 0, -5.4)]
## Where he waits, where he strikes everything out from, and where the answers drive him.
const WAITS := Vector3(0, 0, -4.2)
const STRIKES := Vector3(0, 0, 4.3)
const BACK := Vector3(3.4, 0, -6.6)
## The way he runs: through his own door, into his den and away.
const DOOR := Vector3(0, 0, -11.5)
const GONE := Vector3(0, 0, -18.5)
const TABLE := Vector3(1.9, 0, -18.6)
## Things to use besides the lamps (0 to 3).
const GREAT := 4
const PAGE := 5
const FLARE := 6
## A light this near a lamp guards it; and a hand reaches this far.
const GUARD := 3.2
const HAND := 4.5
## Hands stay on the great lamp while their owner is this near.
const BY_GREAT := 5.5
## How near he comes to a lamp to cap it: the length of his pole.
const REACH := 2.25
## A light held against him lasts this long (seconds), comes back in this long, and gives this much to throw him back with.
const LIGHT_LASTS := 8.0
const LIGHT_BACK := 8.0
const FLARE_COSTS := 0.45
const FLARE_FAR := 5.5
const FLAME_BACK := 9.0
## Thrown back: this long, this fast; and afterwards he holds a hand before his eyes this long, and no light troubles him.
const REEL := 1.2
const REEL_FAST := 4.0
const BRACED := 3.5
## He draws back his pole this long before it lands, and it reaches this far.
const SWING := 0.75
const SWING_FAR := 3.9
const SWING_COSTS := 0.25
## From the second time he is thrown back on he comes straight at whoever is nearest: this fast, for this long at most, and swings at this distance.
const CHARGE_FAST := 7.0
const CHARGE := 1.7
const CHARGE_NEAR := 2.4
## As the four join he strikes the floor: a ring of dark runs out from him. It knocks back whoever does not jump over it, and puts out the
## lamps near him that nobody guards. How far they have joined then; how long it takes, when the ring sets off (0..1 of it), and how far it goes.
static var SLAMS_AT: Array[float] = [0.3, 0.6, 0.85]
const SLAM := 2.1
const SLAM_FALLS := 0.6
const WAVE_FAR := 10.0
const WAVE_LAMPS := 7.5
const JUMPED := 0.35
const WAVE_COSTS := 0.25
## His shades (they put out the small light somebody carries): once the four have joined so far, and again after so long.
const SHADES := 6
const SHADES_AT := 0.15
const SHADES_AGAIN := 9.0
const SHADE_FAST := 2.6
const SHADE_TOUCH := 1.0
const SHADE_COSTS := 0.28
const NO_SHADE := Vector3(0, -99, 0)
## How long each part takes. "answers" takes as long as there are answers, "hands" as long as it takes.
const GATHER := 5.0
const BLACK := 4.0
const FRIEND := 7.0
const DAWN := 13.0
## In the dawn: when his pole breaks, and when he runs.
const BREAKS := 1.8
const RUNS := 6.5
const ANSWER_ALL := 18.0
const ANSWER_LEAST := 1.0
const ANSWER_MOST := 1.8
## Once somebody's hand is on the great lamp the others are waited for at most this long.
const WAIT_FOR_ALL := 40.0
const ACTS: Array[String] = ["walk", "raise", "press", "swing", "reel", "charge", "slam", "broken", "run"]

var phase := "four"
## Seconds in this phase.
var since := 0.0
var flames: Array[float] = [0.0, 0.0, 0.0, 0.0]
var pos := WAITS
## Which lamp he goes for, or -1; what he does (ACTS) and for how long (0..1 of it, for "raise" and "swing").
var target := -1
var act := "walk"
var act_t := 0.0
## How far the four have joined, 0..1.
var joined := 0.0
## Everybody's own light: peer -> 0..1.
var lights: Dictionary = {}
var hands: Array[int] = []
## The page on his table has been read.
var page := false
## Where his shades are (NO_SHADE: none).
var shades: Array[Vector3] = [NO_SHADE, NO_SHADE, NO_SHADE, NO_SHADE, NO_SHADE, NO_SHADE]
## How many answer in the dark.
var answers := 3
## A creature that has come along stays by this lamp (-1: none has). Only while one player is alone.
var friend_at := -1
var has_friend := false
## 1 as it is meant; less is gentler.
var hard := 1.0
## HOST. Whom his pole or a shade has just reached: [peer, which way (flat), "pole", "wave" or "shade"]. HeartSync takes them.
var hits: Array = []

var _patience := 0.0
var _last := -1
var _braced := 0.0
var _away := Vector3.ZERO
var _shades_in := 0.0
var _prey := 0
var _reeled := 0
var _slams := 0


## `n` players: how fast he walks, how long he needs to cap a lamp, how long he bears a light held against him, and how long
## the four must burn together.
static func speed(n: int) -> float:
	return 3.3 + 0.35 * (clampi(n, 1, 4) - 1)


static func raise_seconds(n: int) -> float:
	return 2.3 - 0.2 * (clampi(n, 1, 4) - 1)


static func patience(n: int) -> float:
	return 2.0 + 0.6 * (clampi(n, 1, 4) - 1)


static func join_seconds(n: int) -> float:
	return 26.0 + 4.0 * (clampi(n, 1, 4) - 1)


func answer_gap() -> float:
	return clampf(ANSWER_ALL / maxi(answers, 1), ANSWER_LEAST, ANSWER_MOST)


## How many have answered by now.
func answered() -> int:
	if phase == "answers":
		return clampi(int(since / answer_gap()) + 1, 0, answers)
	return answers if phase in ["hands", "dawn", "rest"] else 0


## The spot beside lamp `i` where he stands to cap it, towards the middle.
static func beside(i: int) -> Vector3:
	return LAMPS[i] - LAMPS[i].normalized() * REACH


## Time goes on. `people`: peer -> where they stand.
func step(delta: float, people: Dictionary) -> void:
	since += delta
	for peer: int in lights.keys():
		if not people.has(peer):
			lights.erase(peer)
	for peer: int in people:
		if not lights.has(peer):
			lights[peer] = 1.0
	hands.assign(hands.filter(func(p: int) -> bool: return people.has(p) and _flat(people[p]) < BY_GREAT))
	match phase:
		"four":
			_fight(delta, people)
		"gather":
			pos = _round_the_middle(pos, STRIKES, delta * 4.0)
			_after(GATHER, "black")
		"black":
			_after(BLACK, "friend")
		"friend":
			_after(FRIEND, "answers")
		"answers":
			if answered() * 2 > answers:
				pos = _round_the_middle(pos, BACK, delta * 2.4)
			_after(answer_gap() * answers + 1.5, "hands")
		"hands":
			pos = _round_the_middle(pos, BACK, delta * 2.4)
			if hands.is_empty():
				since = 0.0
			elif hands.size() >= people.size() or since > WAIT_FOR_ALL:
				_go("dawn")
		"dawn":
			act = "walk" if since < BREAKS else "broken" if since < RUNS else "run"
			if act == "run":
				pos = pos.move_toward(DOOR if pos.z > DOOR.z + 0.1 else GONE, delta * 4.4)
			if since > DAWN and pos.is_equal_approx(GONE):
				_go("rest")


func _after(seconds: float, next: String) -> void:
	if since >= seconds:
		_go(next)


func _go(next: String) -> void:
	phase = next
	since = 0.0
	target = -1
	_do("walk")
	shades.fill(NO_SHADE)
	if next in ["black", "friend", "answers"]:
		flames.fill(0.0)
	elif next == "dawn":
		flames.fill(1.0)
	for peer: int in lights:
		lights[peer] = 0.0 if next == "black" else 1.0 if next == "dawn" else lights[peer]


func _do(what: String) -> void:
	act = what
	act_t = 0.0


func _fight(delta: float, people: Dictionary) -> void:
	var n := people.size()
	if n == 0:
		return
	_braced = maxf(_braced - delta, 0.0)
	var guards := guarding(target, people)
	match act:
		"reel":
			act_t += delta / REEL
			pos = _inside(pos + _away * REEL_FAST * delta)
			if act_t >= 1.0:
				_braced = BRACED
				_reeled += 1
				_prey = _nearest(people)
				_do("charge" if _reeled > 1 else "walk")
		"charge":
			act_t += delta / CHARGE
			if not people.has(_prey):
				_prey = _nearest(people)
			var there: Vector3 = people[_prey]
			pos = _inside(_round_the_middle(pos, Vector3(there.x, 0, there.z), CHARGE_FAST * hard * delta))
			if act_t >= 1.0 or _flat(there - pos) < CHARGE_NEAR:
				_do("swing")
		"slam":
			var was := wave(act_t)
			act_t += delta * hard / SLAM
			_wave_runs(was, wave(act_t), people)
			if act_t >= 1.0:
				_leave()
		"swing":
			act_t += delta * hard / SWING
			if act_t >= 1.0:
				_strike(people)
				_leave()
		"raise", "press":
			_at_the_lamp(delta, n, guards)
		_:
			_walk(delta, people)
	for i in 4:
		if flames[i] > 0.0 and not (act == "raise" and i == target):
			flames[i] = minf(flames[i] + delta / FLAME_BACK, 1.0)
	for peer: int in lights:
		if act == "press" and guards.has(peer):
			lights[peer] = maxf(float(lights[peer]) - delta * hard / (LIGHT_LASTS * guards.size()), 0.0)
		else:
			lights[peer] = minf(float(lights[peer]) + delta / LIGHT_BACK, 1.0)
	_send_shades(delta, people)
	joined = clampf(joined + (delta if all_burn() else -delta * 0.4) / join_seconds(n), 0.0, 1.0)
	if joined >= 1.0:
		_go("gather")


func _walk(delta: float, people: Dictionary) -> void:
	var n := people.size()
	if _slams < SLAMS_AT.size() and joined >= SLAMS_AT[_slams] and _flat(pos) < 9.5:
		_slams += 1
		_do("slam")
		return
	if target >= 0 and flames[target] <= 0.0:
		_leave()
	if target < 0:
		target = _choose(people)
		_patience = patience(n) / hard
	var to := beside(target) if target >= 0 else WAITS
	pos = _round_the_middle(pos, to, speed(n) * hard * (1.0 + 0.5 * joined) * delta)  # (he hurries, as they join)
	if target >= 0 and pos.distance_to(to) < 0.3:
		_do("raise")


## He stands by a lamp: nobody is there, and the flame goes under his cap; or somebody holds a light against him.
func _at_the_lamp(delta: float, n: int, guards: Array[int]) -> void:
	if guards.is_empty() and target != _friend_lamp(n):
		if act == "press":
			_do("raise")
		act_t += delta * hard / raise_seconds(n)
		if act_t >= 1.0:
			flames[target] = 0.0
			_leave()
		return
	if act == "raise":
		_do("press")
	act_t += delta
	_patience -= delta
	if _patience <= 0.0:
		if guards.is_empty():
			_leave()  # (he does not touch a creature)
		else:
			_do("swing")


## How far the ring has run when "slam" is at `t`: 0..WAVE_FAR.
static func wave(t: float) -> float:
	return clampf((t - SLAM_FALLS) / (1.0 - SLAM_FALLS), 0.0, 1.0) * WAVE_FAR


## The ring runs from `from` to `to` (how far from him).
func _wave_runs(from: float, to: float, people: Dictionary) -> void:
	for peer: int in people:
		var way := (people[peer] as Vector3) - pos
		if _flat(way) >= from and _flat(way) < to and way.y < JUMPED:
			lights[peer] = maxf(float(lights.get(peer, 1.0)) - WAVE_COSTS, 0.0)
			hits.append([peer, _way(way), "wave"])
	for i in 4:
		var far := _flat(LAMPS[i] - pos)
		if far >= from and far < to and far < WAVE_LAMPS and guarding(i, people).is_empty() and i != _friend_lamp(people.size()):
			flames[i] = 0.0


func _nearest(people: Dictionary) -> int:
	var near := 0
	for peer: int in people:
		if near == 0 or _flat((people[peer] as Vector3) - pos) < _flat((people[near] as Vector3) - pos):
			near = peer
	return near


func _leave() -> void:
	if target >= 0:
		_last = target
	target = -1
	_do("walk")


## His pole comes round.
func _strike(people: Dictionary) -> void:
	for peer: int in people:
		var to := (people[peer] as Vector3) - pos
		if _flat(to) < SWING_FAR:
			lights[peer] = maxf(float(lights.get(peer, 1.0)) - SWING_COSTS, 0.0)
			hits.append([peer, _way(to), "pole"])


func _send_shades(delta: float, people: Dictionary) -> void:
	_shades_in -= delta
	var none := shades.all(func(s: Vector3) -> bool: return s == NO_SHADE)
	if none and joined >= SHADES_AT and _shades_in <= 0.0:
		_shades_in = SHADES_AGAIN / hard
		for i in mini(people.size() + 2, SHADES):
			var a := TAU * (i + 0.5) / SHADES
			shades[i] = Vector3(sin(a), 0, cos(a)) * 9.6
	for i in SHADES:
		if shades[i] == NO_SHADE:
			continue
		var near := -1
		for peer: int in people:
			if near < 0 or _flat((people[peer] as Vector3) - shades[i]) < _flat((people[near] as Vector3) - shades[i]):
				near = peer
		var at: Vector3 = people[near]
		shades[i] = shades[i].move_toward(Vector3(at.x, 0, at.z), SHADE_FAST * hard * delta)
		if _flat(at - shades[i]) < SHADE_TOUCH:
			lights[near] = maxf(float(lights.get(near, 1.0)) - SHADE_COSTS, 0.0)
			hits.append([near, _way(at - shades[i]), "shade"])
			shades[i] = NO_SHADE


func all_burn() -> bool:
	return flames.all(func(f: float) -> bool: return f > 0.0)


## Who holds a light by lamp `i`.
func guarding(i: int, people: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for peer: int in people:
		if i >= 0 and float(lights.get(peer, 0.0)) > 0.0 and _flat((people[peer] as Vector3) - LAMPS[i]) < GUARD:
			out.append(peer)
	return out


func _friend_lamp(n: int) -> int:
	return friend_at if n == 1 and has_friend else -1


## The next lamp he goes for: one that burns, not the last one again, best one that nobody guards, then the nearest.
func _choose(people: Dictionary) -> int:
	var best := -1
	var least := INF
	for i in 4:
		if flames[i] <= 0.0:
			continue
		var cost := pos.distance_to(beside(i)) + (30.0 if i == _last else 0.0) + 8.0 * guarding(i, people).size() + (20.0 if i == _friend_lamp(people.size()) else 0.0)
		if cost < least:
			least = cost
			best = i
	return best


## He goes round the great lamp, not through it.
static func _round_the_middle(from: Vector3, to: Vector3, far: float) -> Vector3:
	var there := from.move_toward(to, far)
	var r := Vector2(there.x, there.z)
	if r.length() < 3.4 and from.distance_to(to) > 0.7:
		var turn := signf(from.x * to.z - from.z * to.x)
		var round_it := Vector2(from.x, from.z).normalized().rotated((turn if turn != 0.0 else 1.0) * far / 3.4) * maxf(3.4, Vector2(from.x, from.z).length())
		return Vector3(round_it.x, 0, round_it.y)
	return there


## Neither in the great lamp nor in the wall.
static func _inside(at: Vector3) -> Vector3:
	return _way(at) * clampf(_flat(at), 3.4, 9.4)


static func _way(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0, v.z)
	return flat.normalized() if flat.length() > 0.01 else Vector3(0, 0, 1)


## `peer`, standing at `at`, uses `what`. False if that does nothing now.
func use(peer: int, what: int, at: Vector3) -> bool:
	if what >= 0 and what < 4:
		if phase != "four" or flames[what] >= 1.0 or _flat(at - LAMPS[what]) > HAND:
			return false
		flames[what] = 1.0
		if friend_at < 0 and has_friend:
			friend_at = what
		return true
	if what == GREAT:
		if phase != "hands" or hands.has(peer) or _flat(at) > HAND:
			return false
		if hands.is_empty():
			since = 0.0
		hands.append(peer)
		return true
	if what == PAGE:
		if phase != "rest" or page or _flat(at - TABLE) > HAND:
			return false
		page = true
		return true
	return what == FLARE and _flare(peer, at)


## Somebody raises their light: he is thrown back if he is near and does not shield his eyes, and shades are burned away.
func _flare(peer: int, at: Vector3) -> bool:
	if phase != "four" or float(lights.get(peer, 0.0)) < FLARE_COSTS:
		return false
	var did := false
	if can_throw_back(at):
		_away = _way(pos - at)
		if target >= 0:
			_last = target
		target = -1
		_do("reel")
		did = true
	for i in SHADES:
		if shades[i] != NO_SHADE and _flat(shades[i] - at) < FLARE_FAR:
			shades[i] = NO_SHADE
			did = true
	if did:
		lights[peer] = float(lights[peer]) - FLARE_COSTS
	return did


func can_throw_back(at: Vector3) -> bool:
	return phase == "four" and act != "reel" and not (act == "slam" and act_t >= SLAM_FALLS) and _braced <= 0.0 and _flat(pos - at) < FLARE_FAR


## He holds a hand before his eyes: no light throws him back now.
func braced() -> bool:
	return _braced > 0.0


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [phase, since, PackedFloat32Array(flames), pos, target, act, act_t, joined, lights.duplicate(), PackedInt32Array(hands), page, answers, friend_at,
		PackedVector3Array(shades), _braced]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 15:
		return false
	var a: Array = d
	if not (a[0] is String and a[1] is float and a[2] is PackedFloat32Array and (a[2] as PackedFloat32Array).size() == 4 and a[3] is Vector3 and (a[3] as Vector3).is_finite()
			and a[4] is int and a[5] is String and ACTS.has(a[5]) and a[6] is float and a[7] is float and a[8] is Dictionary and a[9] is PackedInt32Array and a[10] is bool
			and a[11] is int and a[12] is int and a[13] is PackedVector3Array and (a[13] as PackedVector3Array).size() == SHADES and a[14] is float):
		return false
	phase = a[0]
	since = a[1]
	flames.assign(Array(a[2]))
	pos = a[3]
	target = clampi(a[4], -1, 3)
	act = a[5]
	act_t = a[6]
	joined = clampf(a[7], 0.0, 1.0)
	lights = {}
	for peer: Variant in a[8]:
		if peer is int and a[8][peer] is float:
			lights[peer] = a[8][peer]
	hands.assign(Array(a[9]))
	page = a[10]
	answers = clampi(a[11], 1, 40)
	friend_at = clampi(a[12], -1, 3)
	shades.assign(Array(a[13]))
	_braced = a[14]
	return true
