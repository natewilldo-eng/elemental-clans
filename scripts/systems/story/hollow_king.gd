class_name HollowKing
extends RefCounted
## S14-3: the fight with the Hollow King in his hall (ThroneHalls): the rules, one step at a time (KingSync runs one on the host, KingView
## draws it). Four mirrors stand round the room, and light falls on them from a crystal in the vault. Whoever stands at one can throw its
## light where they look. Light cracks his armour, but he turns his shield to it: shine on him from two sides, or while his mace is stuck in
## the floor. He goes from mirror to mirror and strikes them blind; a blind mirror can be set up again. All four blind for a few seconds: the hall is
## dark, and he has won. His stone guards wake one by one; light turns them back into stone, and a swing knocks them down then.
## Places are blocks from the middle of the floor; the door is at -z, his throne at +z.
##
##   act: rise -> walk -> raise -> stuck -> walk ...; reel (two lights at once), stamp (a plate has burst: a ring to jump over); fall, flee, laugh, sit

const ACTS: Array[String] = ["rise", "walk", "raise", "stuck", "reel", "stamp", "fall", "flee", "laugh", "sit"]
## What has come of it: still going on; his armour is off; the hall is dark; nobody was left to fight.
const OVERS: Array[String] = ["", "driven", "dark", "left"]
const MIRRORS: Array[Vector3] = [Vector3(-6, 0, -5.5), Vector3(6, 0, -5.5), Vector3(-6, 0, 5.5), Vector3(6, 0, 5.5)]
## So high that whoever stands behind one sees under it.
const MIRROR_UP := 2.75
const THRONE := Vector3(0, 1.5, 9.7)
const DOOR := Vector3(0, 0, -13.5)
const HALF := 10.6
## Where the guards stand: on their plinths (ThroneHalls.PLINTHS). What each is doing.
const POSTS: Array[Vector3] = [Vector3(-9, 1, -4), Vector3(9, 1, -4), Vector3(-9, 1, 4), Vector3(9, 1, 4), Vector3(-6, 1, 10), Vector3(6, 1, 10)]
enum {POST, WALK, STONE, DOWN}
const GUARDS := 6
const RISE := 4.0
const RAISE := 1.0
const STUCK := 2.7
const REEL := 1.7
const STAMP := 2.1
const FALL := 2.6
const FLEE_FAST := 5.5
## Blocks a second; slower with a light on his shield. How near a mirror he strikes it, and how far round the blow is felt.
const WALKS := 3.3
const HELD := 0.55
const REACH := 2.0
const BLOW := 3.0
## He turns his shield so fast (radians a second), and it covers so much to each side.
const TURNS := 1.7
const COVERS := 1.15
## Seconds of light past the shield that break his armour: one player, and for each one more.
const BURN := 11.5
const BURN_MORE := 8.0
## What a second light past the shield adds to the first.
const SECOND := 0.5
## With so much of it left a plate bursts, and he stamps.
const PLATES: Array[float] = [0.66, 0.33]
## So long a light past his shield makes him reel, and not again for so long.
const SMARTS := 1.2
const STEADY := 4.0
const WAVE_FROM := 0.75
const WAVE_FAST := 9.0
const WAVE_FAR := 15.0
const JUMPED := 0.4
## A beam: how wide, how fast a mirror turns, how near one has to stand to it, how long it stays with whoever has let go.
const WIDE := 0.85
const BEAM_TURNS := 3.2
const HANDLE := 2.6
const LETS_GO := 0.4
const RIGHTS := 0.9
const GUARD_WALKS := 2.5
const GUARD_EVERY := 4.0
const GUARD_TOUCH := 1.15
const GUARD_WAITS := 1.6
const STONE_AFTER := 0.25
const STONE_FOR := 7.0
const DOWN_FOR := 10.0
const SWUNG := 3.4
## All four blind for so long, and he has won: time enough to set one up again.
const LAST_CHANCE := 3.0
## Alone, one has so much longer while his mace is stuck.
const ALONE := 0.7
const LONGEST := 300.0
const LEFT_ALONE := 5.0

var act := "rise"
var act_t := 0.0
var over := ""
var gone := false
var pos := THRONE
## The way he faces (x = sin, z = cos), with his shield before him.
var face := PI
var armour := 1.0
var target := -1
## The mirrors: which can be used, who holds each (peer or 0), where each throws its light, how far each is set up again.
var bright: Array[bool] = [true, true, true, true]
var keepers: Array[int] = [0, 0, 0, 0]
var aims: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.FORWARD, Vector3.FORWARD]
var righted: Array[float] = [0.0, 0.0, 0.0, 0.0]
var guards: Array[Vector3] = []
var guards_at: Array[int] = []
## How far the ring has run over the floor (0: none), and how the light falls on him: 0 none, 1 on his shield, 2 past it.
var wave := 0.0
var lit := 0
var hard := 1.0
var players := 1
var helped: Dictionary = {}
## HOST. Whom something has just reached: [peer, which way (flat), "mace", "wave" or "guard"]. KingSync takes them.
var hits: Array = []

var _want: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.FORWARD, Vector3.FORWARD]
var _age: Array[float] = [9.0, 9.0, 9.0, 9.0]
var _guard_t: Array[float] = []
var _lit_for: Array[float] = []
var _guard_in := 3.0
var _smart := 0.0
var _steady := 0.0
var _burst := 0
var _faces := -1  # the mirror his shield is turned to
var _waved: Dictionary = {}
var _time := 0.0
var _alone := 0.0
var _dark_for := 0.0


func _init() -> void:
	for i in GUARDS:
		guards.append(POSTS[i])
		guards_at.append(POST)
		_guard_t.append(0.0)
		_lit_for.append(0.0)


func begin(count: int) -> void:
	players = clampi(count, 1, 6)


static func way(a: float) -> Vector3:
	return Vector3(sin(a), 0, cos(a))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func middle() -> Vector3:
	return pos + Vector3(0, 1.5, 0)


## `people`: {peer: where their feet are}.
func step(delta: float, people: Dictionary) -> void:
	if gone:
		return
	_time += delta
	act_t += delta
	if over == "":
		_alone = 0.0 if not people.is_empty() else _alone + delta
		if _alone > LEFT_ALONE or _time > LONGEST:
			leave("left")
	_turn_mirrors(delta, people)
	_shine(delta)
	match act:
		"rise":
			pos = THRONE.lerp(Vector3(0, 0, 6.0), smoothstep(0.45, 1.0, act_t / RISE))
			if act_t >= RISE:
				_begin("walk")
		"walk":
			_walk(delta, people)
		"raise":
			if act_t >= RAISE / hard:
				_strike(people)
		"stuck":
			if act_t >= STUCK / hard + (ALONE if players == 1 else 0.0):
				_begin("walk")
		"reel":
			if act_t >= REEL:
				_begin("walk")
		"stamp":
			if act_t >= STAMP:
				_begin("walk")
		"fall":
			if act_t >= FALL:
				_begin("flee")
		"flee":
			var to := Vector3(0, 0, -HALF) if pos.z > -HALF + 0.2 else DOOR
			pos = pos.move_toward(to, FLEE_FAST * delta)
			face = lerp_angle(face, atan2(to.x - pos.x, to.z - pos.z), 1.0 - exp(-delta * 9.0))
			gone = pos.distance_to(DOOR) < 0.1
		"laugh", "sit":
			gone = act_t >= (5.0 if act == "laugh" else 0.6)
	_run_wave(delta, people)
	if over == "":
		_move_guards(delta, people)
		if armour <= 0.0:
			leave("driven")
		_dark_for = 0.0 if bright.has(true) else _dark_for + delta
		if _dark_for >= LAST_CHANCE:
			leave("dark")


func _begin(what: String) -> void:
	act = what
	act_t = 0.0


func leave(why: String) -> void:
	if over != "":
		return
	over = why
	_begin("fall" if why == "driven" else "laugh" if why == "dark" else "sit")
	armour = maxf(armour, 0.0)
	wave = 0.0
	for i in 4:
		keepers[i] = 0
	for i in GUARDS:
		if guards_at[i] != POST:
			guards_at[i] = DOWN


# --- Light ----------------------------------------------------------------------------------------

static func mirror(i: int) -> Vector3:
	return MIRRORS[i] + Vector3(0, MIRROR_UP, 0)


func _turn_mirrors(delta: float, people: Dictionary) -> void:
	for i in 4:
		_age[i] += delta
		if keepers[i] != 0 and (_age[i] > LETS_GO or not people.has(keepers[i])):
			keepers[i] = 0
		if keepers[i] == 0:
			righted[i] = maxf(righted[i] - delta * 0.3, 0.0)
		elif not bright[i]:
			righted[i] += delta / RIGHTS
			if righted[i] >= 1.0:
				bright[i] = true
				righted[i] = 0.0
				helped[keepers[i]] = true
		else:
			var off := aims[i].angle_to(_want[i])
			if off > 0.001:
				var axis := aims[i].cross(_want[i])
				aims[i] = _want[i] if off <= BEAM_TURNS * delta else aims[i].rotated(axis.normalized() if axis.length() > 0.0001 else Vector3.UP, BEAM_TURNS * delta).normalized()


func throws(i: int) -> bool:
	return bright[i] and keepers[i] != 0 and over == ""


## How far along the light of mirror `i` the thing at `at` is, or INF if it is not in it.
func _along(i: int, at: Vector3) -> float:
	var to := at - mirror(i)
	var on := to.dot(aims[i])
	return on if on > 0.3 and (to - aims[i] * on).length() < WIDE else INF


## What stops the light of mirror `i`: -1 nothing, 0 the king, 1 + g guard g; and how far off.
func stops(i: int) -> Array:
	var best := [-1, 26.0]
	if act != "flee":
		for up: float in [0.8, 1.6, 2.3]:  # (he is a tall man)
			var on := _along(i, pos + Vector3(0, up, 0))
			if on < float(best[1]):
				best = [0, on]
	for g in GUARDS:
		if guards_at[g] == WALK:
			var on := _along(i, guards[g] + Vector3(0, 1.1, 0))
			if on < float(best[1]):
				best = [1 + g, on]
	return best


func _shine(delta: float) -> void:
	lit = 0
	var past := 0
	var on_him: Array[int] = []
	var on_guard := {}
	for i in 4:
		if not throws(i):
			continue
		var s := stops(i)
		if int(s[0]) == 0 and act not in ["rise", "fall"]:
			on_him.append(i)
		elif int(s[0]) > 0:
			on_guard[int(s[0]) - 1] = keepers[i]
	for g in GUARDS:
		_lit_for[g] = _lit_for[g] + delta if on_guard.has(g) else 0.0
		if _lit_for[g] >= STONE_AFTER and guards_at[g] == WALK:
			guards_at[g] = STONE
			_guard_t[g] = 0.0
			helped[on_guard[g]] = true
	if not _faces in on_him:
		_faces = on_him[0] if not on_him.is_empty() else -1
	for i in on_him:
		helped[keepers[i]] = true
		var to := _flat(mirror(i) - pos)
		if act in ["stuck", "reel"] or absf(angle_difference(face, atan2(to.x, to.z))) > COVERS:
			past += 1
	lit = 2 if past > 0 else 1 if not on_him.is_empty() else 0
	if act == "stamp":
		past = 0  # (he has drawn his plates together)
	if past > 0:
		armour -= delta * (1.0 + (SECOND if past > 1 else 0.0)) / (BURN + BURN_MORE * (players - 1))
	# A light he cannot turn from makes him reel, unless he does already.
	_steady -= delta
	_smart = _smart + delta if past > 0 and act in ["walk", "raise"] else maxf(_smart - delta * 0.5, 0.0)
	if _burst < PLATES.size() and armour < PLATES[_burst] and act != "stamp" and over == "":
		_burst += 1
		_begin("stamp")
		_waved.clear()
		_smart = 0.0
	elif _smart >= SMARTS and _steady <= 0.0:
		_smart = 0.0
		_steady = STEADY + REEL
		_begin("reel")
	if _faces >= 0 and act in ["walk", "raise"]:
		_turn_to(mirror(_faces), delta)


func _turn_to(at: Vector3, delta: float) -> void:
	var to := _flat(at - pos)
	if to.length() > 0.05:
		face = rotate_toward(face, atan2(to.x, to.z), TURNS * hard * delta)


# --- What he does ---------------------------------------------------------------------------------

func _walk(delta: float, people: Dictionary) -> void:
	if target < 0 or not bright[target] or _faces >= 0 and _faces != target and act_t < 0.2:
		target = _next(people)
	if target < 0:
		return
	var to := _flat(MIRRORS[target] - pos)
	if to.length() <= REACH:
		_begin("raise")
		return
	var fast := (WALKS + 0.25 * (players - 1)) * hard * (HELD if lit == 1 else 1.0)
	pos += to.normalized() * minf(fast * delta, to.length())
	pos.y = 0.0
	if _faces < 0:
		_turn_to(MIRRORS[target], delta)


## The mirror he goes for: the one whose light is on him; else one somebody stands at; else the nearest.
func _next(people: Dictionary) -> int:
	if _faces >= 0 and bright[_faces]:
		return _faces
	var best := -1
	var least := INF
	for i in 4:
		if not bright[i]:
			continue
		var far := _flat(MIRRORS[i] - pos).length()
		if people.values().any(func(p: Vector3) -> bool: return _flat(p - MIRRORS[i]).length() < HANDLE):
			far -= 5.0
		if far < least:
			least = far
			best = i
	return best


func _strike(people: Dictionary) -> void:
	_begin("stuck")
	if target >= 0:
		bright[target] = false
		righted[target] = 0.0
		keepers[target] = 0
		for peer: int in people:
			if _flat((people[peer] as Vector3) - MIRRORS[target]).length() < BLOW:
				_hit(peer, people[peer], "mace")
	target = -1


func _hit(peer: int, at: Vector3, what: String, from := Vector3.INF) -> void:
	var out := _flat(at - (from if from.is_finite() else pos))
	hits.append([peer, out.normalized() if out.length() > 0.05 else way(face), what])


func _run_wave(delta: float, people: Dictionary) -> void:
	if act != "stamp" and wave <= 0.0:
		return
	if act == "stamp" and act_t >= WAVE_FROM and wave <= 0.0 and _waved.is_empty():
		wave = 0.5
		_waved[0] = true
	elif wave > 0.0:
		var was := wave
		wave += WAVE_FAST * hard * delta
		for peer: int in people:
			var at: Vector3 = people[peer]
			var far := _flat(at - pos).length()
			if far >= was - 0.3 and far <= wave and at.y < JUMPED and not _waved.has(peer):
				_waved[peer] = true
				_hit(peer, at, "wave")
		if wave > WAVE_FAR:
			wave = 0.0


# --- His guards -----------------------------------------------------------------------------------

## How many may be awake at once.
func most() -> int:
	return mini(players + _burst, GUARDS)


func _move_guards(delta: float, people: Dictionary) -> void:
	_guard_in -= delta * hard
	if _guard_in <= 0.0 and act != "rise":
		_guard_in = GUARD_EVERY
		if GUARDS - guards_at.count(POST) - guards_at.count(DOWN) < most():
			var best := -1
			var least := INF
			for g in GUARDS:  # (the one nearest to anybody)
				for p: Vector3 in people.values():
					if guards_at[g] == POST and POSTS[g].distance_to(p) < least:
						least = POSTS[g].distance_to(p)
						best = g
			if best >= 0:
				guards_at[best] = WALK
				_guard_t[best] = 0.0
	for g in GUARDS:
		_guard_t[g] += delta
		match guards_at[g]:
			WALK:
				if _guard_t[g] < 0.0:
					continue
				var to := Vector3.INF
				var whom := 0
				for peer: int in people:
					if _flat((people[peer] as Vector3) - guards[g]).length() < _flat(to - guards[g]).length():
						to = people[peer]
						whom = peer
				if whom == 0:
					continue
				var on := _flat(to - guards[g])
				guards[g] += on.normalized() * minf(GUARD_WALKS * hard * delta, on.length())
				guards[g].y = move_toward(guards[g].y, 0.0, delta * 3.0)
				if on.length() < GUARD_TOUCH and absf(to.y - guards[g].y) < 1.6:
					_hit(whom, to, "guard", guards[g])
					_guard_t[g] = -GUARD_WAITS
			STONE:
				if _guard_t[g] >= STONE_FOR:
					guards_at[g] = WALK
					_guard_t[g] = 0.0
			DOWN:
				if _guard_t[g] >= DOWN_FOR:
					guards_at[g] = POST
					guards[g] = POSTS[g]


# --- What players do ------------------------------------------------------------------------------

## The mirror somebody at `at` has their hand on, or -1.
static func mirror_at(at: Vector3) -> int:
	for i in 4:
		if _flat(at - MIRRORS[i]).length() < HANDLE and absf(at.y) < 1.8:
			return i
	return -1


## `peer`, standing at `at`, turns the mirror there towards `dir`, or sets it up again. One at a time holds it.
func steer(peer: int, at: Vector3, dir: Vector3) -> bool:
	var i := mirror_at(at)
	if over != "" or i < 0 or not dir.is_finite() or dir.length() < 0.01 or keepers[i] != 0 and keepers[i] != peer:
		return false
	for k in 4:
		if k != i and keepers[k] == peer:
			keepers[k] = 0
	if keepers[i] == 0 and bright[i]:
		aims[i] = dir.normalized()  # (it is quickly turned by whoever takes hold of it)
	keepers[i] = peer
	_want[i] = dir.normalized()
	_age[i] = 0.0
	return true


## The guard a swing of somebody at `at` looking along `look` would hit, or -1.
func aimed_at(at: Vector3, look: Vector3) -> int:
	var eye := at + Vector3(0, 1.6, 0)
	var best := -1
	var straight := 0.5
	for g in GUARDS:
		if not guards_at[g] in [WALK, STONE]:
			continue
		var to := guards[g] + Vector3(0, 1.2, 0) - eye
		if to.length() > SWUNG:
			continue
		var on := to.normalized().dot(look) if to.length() > 0.8 else 1.0
		if on > straight:
			straight = on
			best = g
	return best


## `peer`, standing at `at`, swings at guard `g`: one of stone falls to pieces, one that walks is pushed back.
func swat(peer: int, g: int, at: Vector3) -> bool:
	if over != "" or g < 0 or g >= GUARDS or not guards_at[g] in [WALK, STONE] or guards[g].distance_to(at) > SWUNG + 0.8:
		return false
	helped[peer] = true
	if guards_at[g] == STONE:
		guards_at[g] = DOWN
		_guard_t[g] = 0.0
	else:
		guards[g] += _flat(guards[g] - at).normalized() * 2.2
		guards[g] = Vector3(clampf(guards[g].x, -HALF, HALF), guards[g].y, clampf(guards[g].z, -HALF, HALF))
		_guard_t[g] = -0.9
	return true


# --- For the network ------------------------------------------------------------------------------

func state() -> Array:
	return [act, act_t, over, gone, pos, face, armour, target, PackedInt32Array(bright.map(func(b: bool) -> int: return int(b))), PackedInt32Array(keepers),
		PackedVector3Array(aims), PackedFloat32Array(righted), PackedVector3Array(guards), PackedInt32Array(guards_at), wave, lit]


## Takes state()'s data. False (and nothing changes) if it is malformed.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 16:
		return false
	var a: Array = d
	if not (a[0] is String and ACTS.has(a[0]) and a[2] is String and OVERS.has(a[2]) and a[3] is bool and a[4] is Vector3 and a[7] is int and a[7] >= -1 and a[7] < 4
			and a[8] is PackedInt32Array and a[8].size() == 4 and a[9] is PackedInt32Array and a[9].size() == 4 and a[10] is PackedVector3Array and a[10].size() == 4
			and a[11] is PackedFloat32Array and a[11].size() == 4 and a[12] is PackedVector3Array and a[12].size() == GUARDS
			and a[13] is PackedInt32Array and a[13].size() == GUARDS and a[15] is int):
		return false
	for k: int in [1, 5, 6, 14]:
		if not a[k] is float or not is_finite(a[k]):
			return false
	for v: Vector3 in [a[4]] + Array(a[10]) + Array(a[12]):
		if not v.is_finite():
			return false
	for v: Vector3 in a[10]:
		if v.length() < 0.01:
			return false
	for f: float in a[11]:
		if not is_finite(f):
			return false
	for g: int in a[13]:
		if g < POST or g > DOWN:
			return false
	act = a[0]
	act_t = a[1]
	over = a[2]
	gone = a[3]
	pos = a[4]
	face = a[5]
	armour = clampf(a[6], 0.0, 1.0)
	target = a[7]
	bright.assign(Array(a[8]).map(func(b: int) -> bool: return b != 0))
	keepers.assign(Array(a[9]))
	aims.assign(Array(a[10]))
	righted.assign(Array(a[11]))
	guards.assign(Array(a[12]))
	guards_at.assign(Array(a[13]))
	wave = a[14]
	lit = a[15]
	return true
