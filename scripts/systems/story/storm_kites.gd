class_name StormKites
extends SkyBaron
## S23-4: the first half of the last fight on the Storm Isles: the Stormwright over the Eye on his storm kite, with iron kites round him. The
## rules, one step at a time (WrightSync runs them on the host, StormKitesView draws them). Flares are the Sky Baron's: from a plane, or from
## the ground. An iron kite hangs still and turns red, and then dives straight at where somebody is: be somewhere else. Each breaks after two
## flares. Only when all are gone can he himself be reached; a few hits, and he comes down on the Eye, where his machine stands (GaleWalker).
## Places are blocks from `center`: the middle of the Eye, on its ground.
##
##   act: come -> fight -> chase (he is alone) -> sink -> done; or away

const COME := 3.0
const IRONS := 3
const IRONS_MOST := 7
const IRON_HITS := 2
const IRON_SIZE := 2.6
const IRON_RING := 27.0
const IRON_HIGH := 19.0
const FLIES := 13.0
const WARNS := 1.15
const DIVES := 25.0
const REACHES := 2.3
const DIVE_EVERY := 2.6
const HIS_RING := 34.0
const HIS_HIGH := 27.0
const HIS_HITS := 3.0
const FALLS := 3.0
## Where he comes down.
const LANDS := Vector3(9, 1.5, 9)
const MODES: Array[String] = ["circle", "warn", "dive", "climb"]
const TOO_LONG := 330.0

## [{pos, dir, hp, mode, t, to (what it dives at), got (whom this dive has reached)}]
var irons: Array[Dictionary] = []
var _next_dive := 3.0
var _turn := 0


func gather(p_people: int, p_hard := 1.0) -> void:
	people = maxi(1, p_people)
	hard = p_hard
	kite = Vector3(0, 60, -70)
	for i in mini(IRONS + people - 1, IRONS_MOST):
		irons.append({"pos": _slot(i) + Vector3(0, 40, 0), "dir": Vector3.DOWN, "hp": IRON_HITS, "mode": "circle", "t": 0.0, "to": Vector3.ZERO, "got": {}})


func _slot(i: int) -> Vector3:
	var a := angle + TAU * i / maxi(irons.size(), 1)
	return Vector3(cos(a) * IRON_RING, IRON_HIGH + 3.0 * sin(time * 0.8 + i * 2.0), sin(a) * IRON_RING)


func leave(why: String) -> void:
	if over == "" and act != "sink":
		over = why
		irons.clear()
		_go("away")


## One step. `there`: {peer: {pos (from `center`), up (in a plane, in the air)}}. Returns whom an iron kite has reached just now.
func step(delta: float, there: Dictionary) -> Array[int]:
	var caught: Array[int] = []
	time += delta
	act_t += delta
	for peer: int in _reload.keys():
		_reload[peer] = float(_reload[peer]) - delta
	angle += 0.3 * hard * delta
	match act:
		"come":
			_glide(delta, 2.5)
			if act_t >= COME:
				_go("fight")
		"fight":
			_glide(delta, 1.0)
			_send_one(delta, there)
			if irons.is_empty():
				nerve = 1.0
				_go("chase")
			elif time > TOO_LONG:
				leave("left")
		"chase":
			_flee(delta)
			if nerve <= 0.0:
				_go("sink")
		"sink":  # (his kite is torn: down he comes)
			kite = kite.move_toward(LANDS, delta * maxf(kite.distance_to(LANDS) / maxf(FALLS - act_t, 0.1), 4.0))
			if act_t >= FALLS:
				over = "beaten"
				_go("done")
		"done":
			gone = act_t >= 0.5
		"away":
			kite += Vector3(0, 6, -20) * delta
			gone = act_t >= 6.0
	_fly_irons(delta, there, caught)
	_fly_flares(delta)
	return caught


func _glide(delta: float, quick: float) -> void:
	var a := -angle * 0.7
	kite = kite.move_toward(Vector3(cos(a) * HIS_RING, HIS_HIGH + 3.0 * sin(time * 0.6), sin(a) * HIS_RING), KITE_FLIES * quick * delta)


func _send_one(delta: float, there: Dictionary) -> void:
	_next_dive -= delta * hard * (1.0 + 0.25 * (people - 1))
	if _next_dive > 0.0 or there.is_empty():
		return
	_next_dive = DIVE_EVERY
	for k in irons.size():
		_turn = (_turn + 1) % irons.size()
		var one := irons[_turn]
		if one.mode == "circle":
			var peers := there.keys()
			one.mode = "warn"
			one.t = 0.0
			one.to = peers[int(time * 13.0) % peers.size()]
			return


func _fly_irons(delta: float, there: Dictionary, caught: Array[int]) -> void:
	for i in irons.size():
		var one := irons[i]
		one.t += delta
		match one.mode:
			"circle", "climb":
				var to := _slot(i)
				var gap: Vector3 = to - one.pos
				one.pos = (one.pos as Vector3).move_toward(to, FLIES * (1.6 if act == "come" else 1.0) * hard * delta)
				if gap.length() > 0.5:
					one.dir = _turned(one.dir, gap.normalized(), 3.0 * delta)
				elif one.mode == "climb":
					one.mode = "circle"
			"warn":  # (still in the air, and its nose follows them until the last moment)
				if one.to is int and there.has(one.to):
					if one.t < WARNS * 0.75:
						one.dir = ((there[one.to].pos as Vector3) + Vector3(0, 1, 0) - one.pos).normalized()
				elif one.t < WARNS * 0.75:
					one.mode = "climb"
				if one.t >= WARNS / hard:
					one.mode = "dive"
					one.t = 0.0
					one.got = {}
			"dive":
				var from: Vector3 = one.pos
				one.pos = from + one.dir * DIVES * hard * delta
				for peer: int in there:
					var at: Vector3 = there[peer].pos + (Vector3.ZERO if there[peer].up else Vector3(0, 1, 0))
					if not (one.got as Dictionary).has(peer) and Geometry3D.get_closest_point_to_segment(at, from, one.pos).distance_to(at) < REACHES:
						one.got[peer] = true
						caught.append(peer)
						counts[3] += 1
				if one.t > 2.2 or (one.pos as Vector3).y < 0.8 and one.dir.y < 0.0:
					one.mode = "climb"


# --- The flares (SkyBaron flies them) -----------------------------------------------------------------

func _marks() -> Array:
	var out: Array = []
	if act in ["fight", "chase"]:
		out.append([kite, KITE_SIZE, 10])
	for i in irons.size():
		out.append([irons[i].pos, IRON_SIZE, 100 + i])
	return out


func _hit(what: int, f: Dictionary) -> void:
	hit_at = f.pos
	helped[f.by] = true
	if what >= 100:
		var one := irons[what - 100]
		one.hp -= 1
		counts[0] += 1
		if one.hp <= 0:
			counts[2] += 1
			irons.remove_at(what - 100)
		elif one.mode != "climb":
			one.mode = "climb"  # (thrown off its way)
	elif act == "chase":
		counts[0] += 1
		nerve = maxf(0.0, nerve - 1.0 / (HIS_HITS + KITE_HITS_MORE * (people - 1)))
		if nerve < 0.001:
			nerve = 0.0
	else:
		counts[1] += 1  # (his iron kites are in the way)


## He goes round over the Eye, up and down, and tires.
func _flee(delta: float) -> void:
	var a := atan2(kite.z, kite.x) + 0.5
	var r := 30.0 + sin(act_t * 0.7) * 10.0
	kite = kite.move_toward(Vector3(cos(a) * r, 18.0 + sin(act_t * 1.1) * 7.0, sin(a) * r), KITE_FLIES * hard * clampf(1.25 - act_t / 80.0, 0.35, 1.0) * delta)


# --- Sending ------------------------------------------------------------------------------------------

func state() -> Array:
	var k: Array = []
	for one: Dictionary in irons:
		k.append_array([one.pos, one.dir, MODES.find(one.mode), snappedf(one.t, 0.01), one.hp])
	var f: Array = []
	for one: Dictionary in flares:
		f.append_array([one.pos, one.dir])
	return [ACTS.find(act), act_t, time, OVERS.find(over), gone, kite, nerve, k, f, counts.duplicate(), hit_at, people]


## Takes state() from the host. False (and nothing changes) if it is not one.
func take(d: Variant) -> bool:
	const KINDS := [TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_VECTOR3, TYPE_FLOAT, TYPE_ARRAY, TYPE_ARRAY, TYPE_ARRAY, TYPE_VECTOR3, TYPE_INT]
	if not d is Array or (d as Array).size() != KINDS.size():
		return false
	var a: Array = d
	for i in a.size():
		if typeof(a[i]) != KINDS[i] or (a[i] is float and not is_finite(a[i])) or (a[i] is Vector3 and not (a[i] as Vector3).is_finite()):
			return false
	if a[0] < 0 or a[0] >= ACTS.size() or a[3] < 0 or a[3] >= OVERS.size() or a[7].size() % 5 != 0 or a[7].size() > IRONS_MOST * 5 or a[8].size() % 2 != 0 or a[8].size() > FLARES * 2 \
			or a[9].size() != 5 or not a[9].all(func(v: Variant) -> bool: return v is int) or not a[8].all(func(v: Variant) -> bool: return v is Vector3 and (v as Vector3).is_finite()):
		return false
	for i in range(0, a[7].size(), 5):
		var k: Array = a[7].slice(i, i + 5)
		if not (k[0] is Vector3 and k[1] is Vector3 and k[2] is int and k[3] is float and k[4] is int) or not (k[0] as Vector3).is_finite() or not (k[1] as Vector3).is_finite() \
				or k[2] < 0 or k[2] >= MODES.size() or not is_finite(k[3]):
			return false
	act = ACTS[a[0]]
	act_t = a[1]
	time = a[2]
	over = OVERS[a[3]]
	gone = a[4]
	kite = a[5]
	nerve = a[6]
	irons.clear()
	for i in range(0, a[7].size(), 5):
		irons.append({"pos": a[7][i], "dir": a[7][i + 1], "mode": MODES[a[7][i + 2]], "t": a[7][i + 3], "hp": a[7][i + 4]})
	flares.clear()
	for i in range(0, a[8].size(), 2):
		flares.append({"pos": a[8][i], "dir": a[8][i + 1]})
	counts.assign(a[9])
	hit_at = a[10]
	people = a[11]
	return true
