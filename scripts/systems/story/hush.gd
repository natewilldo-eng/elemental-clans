class_name Hush
extends RefCounted
## S13-1: the heart of "The Last Small Light", roughly (docs/FIRST_REGION.md, 7): four lamps round a great one, and the Hush, which leans
## over one lamp at a time and puts it out unless somebody stands by it with a light. Once the four have burned together for long
## enough it breathes in, and everything goes dark; then the lamps that were mended answer, and everyone lights the great lamp.
## Pure rules, with no nodes: HeartSync runs one on the host, HeartView draws what it says. Places are measured from the great lamp, on
## the floor. Nobody is ever hurt, and nothing is ever lost but a little time.
##
##   four -> gather -> black -> friend -> answers -> hands -> dawn -> rest

static var LAMPS: Array[Vector3] = [Vector3(5.4, 0, 5.4), Vector3(-5.4, 0, 5.4), Vector3(-5.4, 0, -5.4), Vector3(5.4, 0, -5.4)]
const HAUNT := Vector3(0, 0, -3.6)
## Where the Hush lies down at last: the quiet room.
const BED := Vector3(0, 0, -17.5)
const DOOR := Vector3(0, 0, -11.5)
## Things to use besides the lamps (0 to 3).
const GREAT := 4
const NIGHT_LIGHT := 5
## A light this near a lamp guards it; and a hand reaches this far.
const GUARD := 3.2
const HAND := 4.5
## Hands stay on the great lamp while their owner is this near.
const BY_GREAT := 5.5
## How near the Hush comes to a lamp to lean over it.
const LEANS := 1.5
## A light held against it lasts this long (seconds), and comes back in this long.
const LIGHT_LASTS := 8.0
const LIGHT_BACK := 5.0
const FLAME_BACK := 9.0
## How long each part takes. "answers" takes as long as there are answers, "hands" as long as it takes.
const GATHER := 4.5
const BLACK := 4.0
const FRIEND := 5.0
const DAWN := 13.0
const ANSWER_ALL := 18.0
const ANSWER_LEAST := 1.0
const ANSWER_MOST := 1.8
## Once somebody's hand is on the great lamp the others are waited for at most this long.
const WAIT_FOR_ALL := 40.0

var phase := "four"
## Seconds in this phase.
var since := 0.0
var flames: Array[float] = [0.0, 0.0, 0.0, 0.0]
var pos := HAUNT
## Which lamp it goes for, or -1; and whether it leans over it now.
var target := -1
var leaning := false
## How far the four have joined, 0..1.
var joined := 0.0
## Everybody's own light: peer -> 0..1.
var lights: Dictionary = {}
var hands: Array[int] = []
var night_light := false
## How many answer in the dark.
var answers := 3
## A creature that has come along stays by this lamp (-1: none has). Only while one player is alone.
var friend_at := -1
var has_friend := false
## 1 as it is meant; less is gentler.
var hard := 1.0

var _patience := 0.0
var _last := -1


## `n` players: how fast it drifts, how long a lamp it leans over lasts, how long it leans while somebody holds a light to it,
## and how long the four must burn together.
static func speed(n: int) -> float:
	return 1.7 + 0.35 * (clampi(n, 1, 4) - 1)


static func lean_seconds(n: int) -> float:
	return 8.0 - 1.0 * (clampi(n, 1, 4) - 1)


static func patience(n: int) -> float:
	return 4.0 + 3.0 * (clampi(n, 1, 4) - 1)


static func join_seconds(n: int) -> float:
	return 20.0 + 4.0 * (clampi(n, 1, 4) - 1)


func answer_gap() -> float:
	return clampf(ANSWER_ALL / maxi(answers, 1), ANSWER_LEAST, ANSWER_MOST)


## How many have answered by now.
func answered() -> int:
	if phase == "answers":
		return clampi(int(since / answer_gap()) + 1, 0, answers)
	return answers if phase in ["hands", "dawn", "rest"] else 0


## The spot beside lamp `i` where it leans, towards the middle.
static func beside(i: int) -> Vector3:
	return LAMPS[i] - LAMPS[i].normalized() * LEANS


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
			_haunt(delta, people)
		"gather":
			leaning = false
			pos = pos.move_toward(HAUNT, delta * 4.0)
			_after(GATHER, "black")
		"black":
			_after(BLACK, "friend")
		"friend":
			_after(FRIEND, "answers")
		"answers":
			_after(answer_gap() * answers + 1.5, "hands")
		"hands":
			if hands.is_empty():
				since = 0.0
			elif hands.size() >= people.size() or since > WAIT_FOR_ALL:
				_go("dawn")
		"dawn":
			var to := DOOR if pos.z > DOOR.z + 0.1 else BED
			if since > 4.0:
				pos = pos.move_toward(to, delta * 2.1)
			if since > DAWN and pos.is_equal_approx(BED):
				_go("rest")


func _after(seconds: float, next: String) -> void:
	if since >= seconds:
		_go(next)


func _go(next: String) -> void:
	phase = next
	since = 0.0
	target = -1
	leaning = false
	if next in ["black", "friend", "answers"]:
		flames.fill(0.0)
	elif next == "dawn":
		flames.fill(1.0)
	for peer: int in lights:
		lights[peer] = 0.0 if next == "black" else 1.0 if next == "dawn" else lights[peer]


func _haunt(delta: float, people: Dictionary) -> void:
	var n := people.size()
	if n == 0:
		return
	if target >= 0 and (flames[target] <= 0.0 or _patience <= 0.0):
		_last = target
		target = -1
	if target < 0:
		target = _choose(people)
		_patience = patience(n) / hard
	var to := beside(target) if target >= 0 else HAUNT
	pos = _round_the_middle(pos, to, speed(n) * hard * delta)
	leaning = target >= 0 and pos.distance_to(to) < 0.6
	var guards: Array[int] = []
	if leaning:
		guards = guarding(target, people)
	for i in 4:
		if flames[i] > 0.0 and not (leaning and i == target):
			flames[i] = minf(flames[i] + delta / FLAME_BACK, 1.0)
	for peer: int in lights:
		if not guards.has(peer):
			lights[peer] = minf(float(lights[peer]) + delta / LIGHT_BACK, 1.0)
	if leaning:
		if guards.is_empty() and target != _friend_lamp(n):
			flames[target] = maxf(flames[target] - delta * hard / lean_seconds(n), 0.0)
		else:
			_patience -= delta
			for peer in guards:
				lights[peer] = maxf(float(lights[peer]) - delta * hard / (LIGHT_LASTS * guards.size()), 0.0)
	joined = clampf(joined + (delta if all_burn() else -delta * 0.5) / join_seconds(n), 0.0, 1.0)
	if joined >= 1.0:
		_go("gather")


func all_burn() -> bool:
	return flames.all(func(f: float) -> bool: return f > 0.0)


## Who holds a light by lamp `i` that still burns.
func guarding(i: int, people: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for peer: int in people:
		if i >= 0 and float(lights.get(peer, 0.0)) > 0.0 and _flat((people[peer] as Vector3) - LAMPS[i]) < GUARD:
			out.append(peer)
	return out


func _friend_lamp(n: int) -> int:
	return friend_at if n == 1 and has_friend else -1


## The next lamp it goes for: one that burns, not the last one again, best one that nobody guards, then the nearest.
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


## It goes round the great lamp, not through it.
static func _round_the_middle(from: Vector3, to: Vector3, far: float) -> Vector3:
	var there := from.move_toward(to, far)
	var r := Vector2(there.x, there.z)
	if r.length() < 3.4 and from.distance_to(to) > 0.7:
		var turn := signf(from.x * to.z - from.z * to.x)
		var round_it := Vector2(from.x, from.z).normalized().rotated((turn if turn != 0.0 else 1.0) * far / 3.4) * maxf(3.4, Vector2(from.x, from.z).length())
		return Vector3(round_it.x, 0, round_it.y)
	return there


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
	if what == NIGHT_LIGHT:
		if phase != "rest" or night_light or _flat(at - BED) > 7.0:
			return false
		night_light = true
		return true
	return false


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [phase, since, PackedFloat32Array(flames), pos, target, leaning, joined, lights.duplicate(), PackedInt32Array(hands), night_light, answers, friend_at]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 12:
		return false
	var a: Array = d
	if not (a[0] is String and a[1] is float and a[2] is PackedFloat32Array and (a[2] as PackedFloat32Array).size() == 4 and a[3] is Vector3 and (a[3] as Vector3).is_finite()
			and a[4] is int and a[5] is bool and a[6] is float and a[7] is Dictionary and a[8] is PackedInt32Array and a[9] is bool and a[10] is int and a[11] is int):
		return false
	phase = a[0]
	since = a[1]
	flames.assign(Array(a[2]))
	pos = a[3]
	target = clampi(a[4], -1, 3)
	leaning = a[5] and target >= 0
	joined = clampf(a[6], 0.0, 1.0)
	lights = {}
	for peer: Variant in a[7]:
		if peer is int and a[7][peer] is float:
			lights[peer] = a[7][peer]
	hands.assign(Array(a[8]))
	night_light = a[9]
	answers = clampi(a[10], 1, 40)
	friend_at = clampi(a[11], -1, 3)
	return true
