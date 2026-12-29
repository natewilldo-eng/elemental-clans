class_name SkyBaron
extends RefCounted
## S20-5: Cassius Vane, the Sky Baron, over Larkfield (docs/AIRFIELD.md): the rules, one step at a time (BaronSync runs one on the host,
## BaronView draws it). His airship circles the field on four engines. Whoever is there fires flares, from a plane or from the ground: an engine
## with its shutters open takes a hit, and burns out after some. He lets clockwork hawks go: they chase planes, which they only shake, and go
## for the lamps along the strip. His searchlight follows one plane; in it nobody can fire. When all four engines are out his ship sinks, he
## flees on a kite, and has to be hit a few times more. When every lamp is out he has the sky again. Nobody is hurt.
## Places are blocks from `center`: the middle of the strip, at its height.
##
##   act: come -> fight -> sink -> chase -> done; or away

const ACTS: Array[String] = ["come", "fight", "sink", "chase", "done", "away"]
## What has come of it: still going on; beaten; every lamp is out; nobody was left to stop him.
const OVERS: Array[String] = ["", "beaten", "dark", "left"]
const COMES := 7.0
const FAR := 190.0
const RING := 58.0
const HIGH := 33.0
## How fast he goes round (radians a second).
const ROUND := 0.12
const SINK := 8.0
const DONE := 14.0

## Where the engines are, from the middle of the ship (x: right, z: back), and how near a flare must come.
static var ENGINES: Array[Vector3] = [Vector3(-8.5, -2.5, -9), Vector3(8.5, -2.5, -9), Vector3(-8.5, -2.5, 8), Vector3(8.5, -2.5, 8)]
const ENGINE_SIZE := 3.6
## Shutters: open for so long out of every PERIOD; less for every engine that is out.
const PERIOD := 9.0
const OPEN := 6.0
const OPEN_LESS := 0.9
## Hits that burn an engine out: one player, and for each one more.
const HITS := 6.0
const HITS_MORE := 2.0

const FLARE_FLIES := 52.0
const FLARE_LASTS := 2.3
const FLARE_EVERY := 0.4
const FLARES := 30
## A flare bends towards what is this near its way (cosine), so fast.
const BENDS_FOR := 0.955
const BENDS := 3.2

const HAWKS := 6
const HAWK_FLIES := 16.5
const HAWK_TURNS := 1.7
const HAWK_EVERY := 7.5
const HAWK_SIZE := 2.4
const HAWK_CATCHES := 2.8
const HAWK_TIRES := 22.0
## So long at a lamp puts it out.
const PECKS := 4.0
const SHAKES := 2.0

const LIGHT_FOLLOWS := 12.5
const LIGHT_ON := 6.0
const LIGHT_OFF := 4.0
const LIGHT_WIDE := 4.5
const DAZZLES := 0.8

const KITE_FLIES := 15.0
const KITE_HITS := 3.0
const KITE_HITS_MORE := 1.0
const KITE_SIZE := 3.0
const LONGEST := 480.0

var hard := 1.0
var people := 1
var act := "come"
var act_t := 0.0
var time := 0.0
var over := ""
var gone := false
## Every lamp along the strip: where (from `center`), and whether it burns.
var lamps: Array[Vector3] = []
var lit: Array[bool] = []
var angle := 0.0
var far := FAR
var height := HIGH + 10.0
## How whole each engine is: 1 to 0.
var engines: Array[float] = [1.0, 1.0, 1.0, 1.0]
## [{pos, dir, t (seconds left), by}]
var flares: Array[Dictionary] = []
## [{pos, dir, at (peer it is after; 0: a lamp), lamp, t, peck}]
var hawks: Array[Dictionary] = []
## Where the searchlight falls, and whether it is on.
var spot := Vector3.ZERO
var light := false
## Him on his kite, and how much more he can take (1 to 0).
var kite := Vector3.ZERO
var nerve := 1.0
## Who has hit something.
var helped: Dictionary = {}
## Counted up, for whoever draws and sounds it: [hits on engines, hits on shutters, hawks down, planes caught, lamps out].
var counts: Array[int] = [0, 0, 0, 0, 0]
## Where the last flare hit something.
var hit_at := Vector3.ZERO

var _reload: Dictionary = {}
var _dazzled: Dictionary = {}
var _next_hawk := 6.0
var _hawk_no := 0
var _light_t := 0.0
var _after := 0


func begin(p_lamps: Array[Vector3], p_people: int, p_hard := 1.0) -> void:
	lamps = p_lamps
	lit.clear()
	for l in lamps:
		lit.append(true)
	people = maxi(1, p_people)
	hard = p_hard


## The middle of his ship, and which way it goes.
func ship() -> Vector3:
	return Vector3(cos(angle) * far, height, sin(angle) * far)


func ship_yaw() -> float:
	var on := Vector3(-sin(angle), 0, cos(angle))
	return atan2(-on.x, -on.z)


func engine(i: int) -> Vector3:
	return ship() + Basis(Vector3.UP, ship_yaw()) * ENGINES[i]


func engines_out() -> int:
	return engines.count(0.0)


## Its shutters are open: now a flare does something.
func is_open(i: int) -> bool:
	return act == "fight" and engines[i] > 0.0 and fposmod(time + i * PERIOD * 0.25, PERIOD) < OPEN - OPEN_LESS * engines_out()


func is_dazzled(peer: int) -> bool:
	return float(_dazzled.get(peer, 0.0)) > 0.0


func lamps_lit() -> int:
	return lit.count(true)


func _go(what: String) -> void:
	act = what
	act_t = 0.0


func leave(why: String) -> void:
	if over == "" and act != "sink" and act != "chase":
		over = why
		hawks.clear()
		light = false
		_go("away")


## A flare from `from` (from `center`) towards `dir`. False if it cannot be now.
func fire(peer: int, from: Vector3, dir: Vector3) -> bool:
	if over != "" or act not in ["come", "fight", "chase"] or not from.is_finite() or not dir.is_finite() or dir.length() < 0.5 \
			or float(_reload.get(peer, 0.0)) > 0.0 or is_dazzled(peer) or flares.size() >= FLARES:
		return false
	_reload[peer] = FLARE_EVERY
	flares.append({"pos": from, "dir": dir.normalized(), "t": FLARE_LASTS, "by": peer})
	return true


## One step. `there`: {peer: {pos: Vector3 (from `center`), up: bool (in a plane, in the air)}}. What it gives back: the peers whose
## planes a hawk has caught just now.
func step(delta: float, there: Dictionary) -> Array[int]:
	var caught: Array[int] = []
	time += delta
	act_t += delta
	for peer: int in _reload.keys():
		_reload[peer] = float(_reload[peer]) - delta
	for peer: int in _dazzled.keys():
		_dazzled[peer] = float(_dazzled[peer]) - delta
	match act:
		"come":
			var k := clampf(act_t / COMES, 0.0, 1.0)
			far = lerpf(FAR, RING, 1.0 - (1.0 - k) * (1.0 - k))
			height = lerpf(HIGH + 10.0, HIGH, k)
			angle += ROUND * 0.5 * delta
			if k >= 1.0:
				_go("fight")
		"fight":
			angle += ROUND * delta * hard
			_shine(delta, there)
			_let_go(delta)
			if engines_out() >= 4:
				light = false
				hawks.clear()
				_go("sink")
			elif lamps_lit() == 0:
				leave("dark")
			elif time > LONGEST:
				leave("left")
		"sink":
			height = lerpf(HIGH, 7.0, smoothstep(0.0, 1.0, act_t / SINK))
			angle += ROUND * 0.4 * delta * (1.0 - act_t / SINK)
			if act_t >= SINK:
				kite = ship() + Vector3(0, 6, 0)
				nerve = 1.0
				_go("chase")
		"chase":
			_flee(delta)
			if nerve <= 0.0:
				over = "beaten"
				_go("done")
		"done":
			kite.y = maxf(1.0, kite.y - 6.0 * delta)
			gone = act_t >= DONE
		"away":
			far += 26.0 * delta
			height += 4.0 * delta
			gone = act_t >= 8.0
	_fly_hawks(delta, there, caught)
	_fly_flares(delta)
	return caught


# --- His light ----------------------------------------------------------------------------------------

func _shine(delta: float, there: Dictionary) -> void:
	_light_t += delta
	var up := there.keys().filter(func(p: int) -> bool: return there[p].up)
	if light:
		if not up.has(_after) or _light_t > LIGHT_ON:
			light = false
			_light_t = 0.0
			return
		spot = spot.move_toward(there[_after].pos, LIGHT_FOLLOWS * hard * delta)
		var from := ship() + Vector3(0, -5, 0)
		var way := (spot - from).normalized()
		for peer: int in up:
			var to: Vector3 = there[peer].pos - from
			var on := to.dot(way)
			if on > 0.0 and (to - way * on).length() < LIGHT_WIDE:
				_dazzled[peer] = DAZZLES
	elif _light_t > LIGHT_OFF and not up.is_empty():
		_after = up[int(time * 7.0) % up.size()]
		spot = (there[_after].pos as Vector3) + Vector3(0, -14, 0)  # (it begins under them, and comes up)
		light = true
		_light_t = 0.0


# --- The hawks ----------------------------------------------------------------------------------------

func _let_go(delta: float) -> void:
	_next_hawk -= delta * hard * (1.0 + 0.2 * (people - 1)) * (1.0 + 0.12 * engines_out())
	if _next_hawk > 0.0 or hawks.size() >= mini(HAWKS, 2 + people):
		return
	_next_hawk = HAWK_EVERY
	_hawk_no += 1
	hawks.append({"pos": ship() + Vector3(0, -6, 0), "dir": Vector3(0, -1, 0), "at": 0, "lamp": -1, "t": 0.0, "peck": 0.0, "for_lamp": _hawk_no % 3 == 0})


func _nearest_lamp(pos: Vector3) -> int:
	var best := -1
	for i in lamps.size():
		if lit[i] and (best < 0 or pos.distance_to(lamps[i]) < pos.distance_to(lamps[best])):
			best = i
	return best


func _fly_hawks(delta: float, there: Dictionary, caught: Array[int]) -> void:
	for h: Dictionary in hawks.duplicate():
		h.t += delta
		var to: Variant = null
		var goes_for_lamp: bool = h.for_lamp or h.t > HAWK_TIRES
		if not goes_for_lamp:
			if not there.has(h.at) or not there[h.at].up:
				h.at = 0
				var least := INF
				for peer: int in there:
					var d: float = (there[peer].pos as Vector3).distance_to(h.pos)
					if there[peer].up and d < least:
						least = d
						h.at = peer
			if h.at != 0:
				to = there[h.at].pos
		if to == null:  # (nobody in the air, or tired of them)
			if h.lamp < 0 or not lit[h.lamp]:
				h.lamp = _nearest_lamp(h.pos)
				h.peck = 0.0
			if h.lamp >= 0:
				to = lamps[h.lamp] + Vector3(0, 0.9, 0)
		else:
			h.lamp = -1
		if to == null:
			hawks.erase(h)
			continue
		var gap: Vector3 = to - h.pos
		if h.lamp >= 0 and gap.length() < 0.8:
			h.peck += delta * hard
			h.dir = (h.dir as Vector3).slerp(Vector3.FORWARD, 0.05) if absf((h.dir as Vector3).dot(Vector3.FORWARD)) < 0.99 else h.dir
			if h.peck >= PECKS:
				lit[h.lamp] = false
				counts[4] += 1
				hawks.erase(h)  # (its spring has run down)
			continue
		if h.at != 0 and h.lamp < 0 and gap.length() < HAWK_CATCHES:
			caught.append(h.at)
			counts[3] += 1
			hit_at = h.pos
			hawks.erase(h)
			continue
		var speed := HAWK_FLIES * hard
		if h.lamp >= 0:
			speed = minf(speed, 3.0 + gap.length() * 1.5)
		h.dir = _turned(h.dir, gap.normalized(), (HAWK_TURNS if h.lamp < 0 else 6.0) * delta)
		h.pos += h.dir * minf(speed * delta, gap.length() if h.lamp >= 0 else INF)


static func _turned(dir: Vector3, to: Vector3, by: float) -> Vector3:
	var a := dir.angle_to(to)
	if a < 0.001 or a <= by:
		return to
	var axis := dir.cross(to)
	if axis.length() < 0.001:
		axis = dir.cross(Vector3.UP) if absf(dir.y) < 0.9 else Vector3.RIGHT
	return dir.rotated(axis.normalized(), by).normalized()


# --- The flares ---------------------------------------------------------------------------------------

## What a flare can hit now: [[where, how near, what]] (what: 0 to 3 an engine; 10: him; 100 and up: a hawk).
func _marks() -> Array:
	var out: Array = []
	if act == "fight":
		for i in 4:
			if engines[i] > 0.0:
				out.append([engine(i), ENGINE_SIZE, i])
	elif act == "chase":
		out.append([kite, KITE_SIZE, 10])
	for i in hawks.size():
		out.append([hawks[i].pos, HAWK_SIZE, 100 + i])
	return out


func _fly_flares(delta: float) -> void:
	for f: Dictionary in flares.duplicate():
		f.t -= delta
		if f.t <= 0.0:
			flares.erase(f)
			continue
		var marks := _marks()
		# It bends a little towards what it is nearly aimed at.
		var best := BENDS_FOR
		var to := Vector3.ZERO
		for m: Array in marks:
			var way: Vector3 = (m[0] - f.pos).normalized()
			if way.dot(f.dir) > best:
				best = way.dot(f.dir)
				to = way
		if to != Vector3.ZERO:
			f.dir = _turned(f.dir, to, BENDS * delta)
		var from: Vector3 = f.pos
		f.pos += f.dir * FLARE_FLIES * delta
		for m: Array in marks:
			if Geometry3D.get_closest_point_to_segment(m[0], from, f.pos).distance_to(m[0]) <= m[1]:
				_hit(int(m[2]), f)
				flares.erase(f)
				break


func _hit(what: int, f: Dictionary) -> void:
	hit_at = f.pos
	if what >= 100:
		helped[f.by] = true
		counts[2] += 1
		hawks.remove_at(what - 100)
	elif what == 10:
		helped[f.by] = true
		counts[0] += 1
		nerve = maxf(0.0, nerve - 1.0 / (KITE_HITS + KITE_HITS_MORE * (people - 1)))
		if nerve < 0.001:
			nerve = 0.0
	elif is_open(what):
		helped[f.by] = true
		counts[0] += 1
		engines[what] -= 1.0 / (HITS + HITS_MORE * (people - 1))
		if engines[what] < 0.001:
			engines[what] = 0.0
	else:
		counts[1] += 1


## He goes round the field on his kite, up and down, and tires.
func _flee(delta: float) -> void:
	var a := atan2(kite.z, kite.x) + 0.5
	var r := 44.0 + sin(act_t * 0.7) * 16.0
	var to := Vector3(cos(a) * r, 20.0 + sin(act_t * 1.1) * 9.0, sin(a) * r)
	kite = kite.move_toward(to, KITE_FLIES * hard * clampf(1.25 - act_t / 80.0, 0.35, 1.0) * delta)


# --- Sending ------------------------------------------------------------------------------------------

func state() -> Array:
	var h: Array = []
	for one: Dictionary in hawks:
		h.append_array([one.pos, one.dir])
	var f: Array = []
	for one: Dictionary in flares:
		f.append_array([one.pos, one.dir])
	var burning := 0
	for i in lit.size():
		if lit[i]:
			burning |= 1 << i
	return [ACTS.find(act), act_t, time, OVERS.find(over), gone, angle, far, height, engines.duplicate(), h, f, spot, light, kite, nerve, counts.duplicate(), burning, hit_at, hard, people, _dazzled.keys().filter(is_dazzled)]


## Takes state() from the host. False (and nothing changes) if it is not one.
func take(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 21:
		return false
	var a: Array = d
	const KINDS := [TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_ARRAY, TYPE_ARRAY, TYPE_ARRAY, TYPE_VECTOR3, TYPE_BOOL, TYPE_VECTOR3, TYPE_FLOAT,
		TYPE_ARRAY, TYPE_INT, TYPE_VECTOR3, TYPE_FLOAT, TYPE_INT, TYPE_ARRAY]
	for i in a.size():
		if typeof(a[i]) != KINDS[i] or (a[i] is float and not is_finite(a[i])) or (a[i] is Vector3 and not (a[i] as Vector3).is_finite()):
			return false
	if a[0] < 0 or a[0] >= ACTS.size() or a[3] < 0 or a[3] >= OVERS.size() or a[8].size() != 4 or a[15].size() != 5 or a[9].size() % 2 != 0 or a[10].size() % 2 != 0 \
			or a[9].size() > HAWKS * 2 or a[10].size() > FLARES * 2 or a[19] < 1 \
			or not a[8].all(func(v: Variant) -> bool: return v is float and is_finite(v)) or not (a[15] + a[20]).all(func(v: Variant) -> bool: return v is int) \
			or not (a[9] + a[10]).all(func(v: Variant) -> bool: return v is Vector3 and (v as Vector3).is_finite()):
		return false
	act = ACTS[a[0]]
	act_t = a[1]
	time = a[2]
	over = OVERS[a[3]]
	gone = a[4]
	angle = a[5]
	far = a[6]
	height = a[7]
	engines.assign(a[8])
	hawks.clear()
	for i in range(0, a[9].size(), 2):
		hawks.append({"pos": a[9][i], "dir": a[9][i + 1]})
	flares.clear()
	for i in range(0, a[10].size(), 2):
		flares.append({"pos": a[10][i], "dir": a[10][i + 1]})
	spot = a[11]
	light = a[12]
	kite = a[13]
	nerve = a[14]
	counts.assign(a[15])
	for i in lit.size():
		lit[i] = (int(a[16]) >> i) & 1 == 1
	hit_at = a[17]
	hard = a[18]
	people = a[19]
	_dazzled.clear()
	for peer: int in a[20]:
		_dazzled[peer] = 1.0
	return true
