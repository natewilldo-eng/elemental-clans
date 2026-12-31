class_name Rimewarden
extends RefCounted
## S25-3: the Rimewarden, the last keeper of Hoarfell's beacon, who blew it out so that the sea would freeze and nobody would come any more. The rules of
## the fight on the top, one step at a time, for CrystalFight (she and her giant are `foes` of it). All of it is shown before it happens.
##
## Three stages, each a wave of CombatSync (RIME):
##   0  the breaking summit: slabs of ice hang in the air round the beacon (`fight.slabs`), and she leaps from one to the next. One gets up there on the
##      hook. She throws lances along a line, and cracks the slab somebody stands on or hangs from: it falls, and comes back after a while.
##   1  the avalanche: she comes down and fights, and every now and then leaps onto the beacon and brings the snow down: it sweeps everybody off the
##      top who is on the ground and not behind the beacon. Hang from a slab. Afterwards she is spent: wide open.
##   2  the giant of ice: blows hardly scratch it. Hooks in its arms pull it over, the more the faster; but it tears itself free and flings away whoever
##      hangs on too long. When it lies there, strike.
##
## Everybody lands softly up there (RimeSync): the punishment is the climb. The snow and the giant's breath push each peer's own player (push).

const KIND := "rimewarden"
const GIANT := "hoargiant"
const WAVES := 3
## What gets through when she is not spent, and through the giant's ice.
const WARDS := 0.5
const ICE := 0.1
const CALLS_AT := 0.5
const SEES := 60.0

const SLABS := 9
const SLAB := Vector3(6.0, 1.4, 6.0)
## A slab that is struck: how long until it falls, and until it is back.
const CRACKS := 1.7
const GONE := 7.0
const WHOLE_NOW := 0
const CRACKING := 1
const FALLEN := 2

const HOP := 0.95
const HOP_HIGH := 4.0
## A lance: how long she follows whom she aims at, when it flies, how far, how near is struck.
const LANCE_LOCK := 0.75
const LANCE_FLIES := 1.2
const LANCE_LONG := 44.0
const LANCE_WIDE := 1.3
const NOVA := 1.0
const NOVA_WIDE := 5.0
## The avalanche: when it comes over the edge, how fast, how deep and how high it is, and how long all of it takes.
const SURGE := 7.8
const SURGE_AT := 2.4
const SURGE_FAST := 12.0
const SURGE_FROM := -31.0
const SURGE_DEEP := 10.0
const SURGE_HIGH := 3.6
const SURGE_PUSH := 14.0
## Behind the beacon: so far, and so wide to each side.
const LEE := 9.0
const LEE_WIDE := 2.6
## Attacks between two avalanches, and on one slab before she leaps to the next.
const TURNS := 3
const STAYS := 2
## How whole she is in each stage, to her hp.
static var TOUGHER: Array[float] = [1.0, 1.8, 1.0]

## The giant.
const SLAM := 1.35
const SLAM_WIDE := 5.2
const SWEEP := 1.5
const SWEEP_WIDE := 9.5
const BREATH := 4.0
const BREATH_AT := 1.1
const BREATH_LONG := 16.0
const BREATH_WIDE := 0.55
const BREATH_PUSH := 6.0
const HURLS := 0.9
## A hook this near to one of its hands holds in it; how long it stands that, and how long somebody alone needs to pull it over.
const GRIPS := 2.6
const TEARS := 2.7
const TOPPLES := 4.6


static func num(kind: String, key: String) -> float:
	return CrystalFight.num(kind, key)


static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = [GIANT if k >= 2 else KIND]
	var more := clampi(people, 1, 6) - 1
	if k == 1:
		for i in mini(more, 2):
			out.append(FrostFoes.DRIFTLING)
	return out


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act in ["rest", "reel"]


# --- The slabs ----------------------------------------------------------------------------------------

## The middle of the top of each slab: up in a spiral round the beacon, but not over the camp.
static func slab_spots(world_seed: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c := Hoarfell.middle(world_seed)
	var from: float = Hoarfell.CAMPS[3] + Hoarfell._front(world_seed) + 0.85
	for i in SLABS:
		var p := Vector2.from_angle(from + i * 0.62) * (12.0 + 4.0 * (i % 2))
		out.append(Vector3(c.x + 0.5 + p.x, Hoarfell.TOP + 5.5 + i * 1.9, c.y + 0.5 + p.y))
	return out


static func raise_slabs(fight: CrystalFight, world_seed: int) -> void:
	fight.slabs.clear()
	for at in slab_spots(world_seed):
		fight.slabs.append({"at": at, "how": WHOLE_NOW, "t": 0.0})


static func tend(fight: CrystalFight, delta: float) -> void:
	for s: Dictionary in fight.slabs:
		if s.how == WHOLE_NOW:
			continue
		s.t -= delta
		if s.t <= 0.0:
			s.how = FALLEN if s.how == CRACKING else WHOLE_NOW
			s.t = GONE if s.how == FALLEN else 0.0


## The whole slab somebody at `at` stands on, or hangs from (their hook: `hook`), or -1.
static func slab_of(fight: CrystalFight, at: Vector3, hook: Variant) -> int:
	for i in fight.slabs.size():
		var s: Dictionary = fight.slabs[i]
		if s.how == WHOLE_NOW and (on_slab(s.at, at, 1.2) or hook is Vector3 and in_slab(s.at, hook, 0.5)):
			return i
	return -1


static func on_slab(top: Vector3, at: Vector3, high := 1.0) -> bool:
	return absf(at.x - top.x) < SLAB.x / 2.0 + 0.4 and absf(at.z - top.z) < SLAB.z / 2.0 + 0.4 and at.y > top.y - 0.4 and at.y < top.y + high


static func in_slab(top: Vector3, p: Vector3, more := 0.05) -> bool:
	return AABB(top - Vector3(SLAB.x / 2.0, SLAB.y, SLAB.z / 2.0), SLAB).grow(more).has_point(p)


static func crack(fight: CrystalFight, i: int) -> void:
	if i >= 0 and i < fight.slabs.size() and fight.slabs[i].how == WHOLE_NOW:
		fight.slabs[i].how = CRACKING
		fight.slabs[i].t = CRACKS / fight.fast


# --- One step -------------------------------------------------------------------------------------------

## They come up for stage `k` (from 0) round `middle`, the ground at the beacon.
static func enter(fight: CrystalFight, f: CrystalFight.Foe, k: int) -> void:
	f.stage = clampi(k, 0, WAVES - 1)
	f.turns = 1 if k == 1 else 0  # (the first avalanche is not long in coming)
	f.full *= TOUGHER[f.stage]
	f.hp = f.full
	if k == 0 and not fight.slabs.is_empty():
		f.slab = fight.slabs.size() / 2
		f.pos = fight.slabs[f.slab].at


## What CrystalFight does not do for them. True: it is done with for this step.
static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	if people.is_empty():
		f.hp = minf(f.hp + f.full * NightGlass.MENDS * delta, f.full)
	if f.kind == GIANT:
		return _giant(fight, f, delta, people, looks)
	if f.stage == 0 and f.slab >= 0 and f.act in ["stalk", "rest", "lance", "nova"] and (f.slab >= fight.slabs.size() or fight.slabs[f.slab].how == FALLEN):
		_hop_to_slab(fight, f, people)  # (it is gone from under her)
		return true
	match f.act:
		"stalk":
			_stalk(fight, f, delta, people)
		"hop":
			_hop(fight, f, people, looks)
		"lance":
			_lance(fight, f, people, looks)
		"nova":
			if f.act_t >= NOVA / fight.fast:
				fight.events.append(["heave", f.id, f.pos + Vector3(0, 0.3, 0)])
				Salvor.shock(fight, f, f.pos + Vector3(0, 1.0, 0), NOVA_WIDE, num(KIND, "nova_hurts"), people, looks, "nova")
				fight._do(f, "rest")
		"surge":
			_surge(fight, f, people)
		_:
			return false
	return true


static func _nearest(f: CrystalFight.Foe, people: Dictionary) -> int:
	var best := 0
	var least := SEES
	for peer: int in people:
		var d := (people[peer] as Vector3).distance_to(f.pos)
		if peer == f.prey and people.size() > 1:
			d += 6.0  # (she turns from one to the other)
		if d < least:
			least = d
			best = peer
	return best


static func _look_at(f: CrystalFight.Foe, at: Vector3) -> void:
	var way := CrystalFight._flat(at - f.pos)
	if way.length() > 0.1:
		f.face = way.normalized()


static func _wait(fight: CrystalFight, f: CrystalFight.Foe, least: float, most: float) -> void:
	fight._do(f, "stalk")
	f.wait = fight.rng.randf_range(least, most) / fight.fast


static func _stalk(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> void:
	var prey := _nearest(f, people) if f.prey == 0 or not people.has(f.prey) or f.act_t < 0.1 else f.prey
	f.prey = prey
	if prey == 0:
		return
	var at: Vector3 = people[prey]
	_look_at(f, at)
	f.wait -= delta
	if f.stage == 1:
		if not f.called and f.hp < f.full * CALLS_AT:
			f.called = true
			fight.events.append(["call", f.id, f.pos])
			for i in 1 + mini(fight.crowd - 1, 2):
				fight.rise(FrostFoes.SHEARWING, f.pos + Vector3(0, FrostFoes.HIGH + i, 0))
		var away := CrystalFight._flat(f.pos - at)
		var ring := num(KIND, "ring")
		var to := at + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT).rotated(Vector3.UP, f.spin * 0.5) * ring
		var way := CrystalFight._flat(to - f.pos)
		if way.length() > 0.4 and not fight._walk(f, way.normalized() * minf(num(KIND, "speed") * fight.fast * delta, way.length())):
			f.spin = -f.spin
	elif f.count - f.hp > f.full * 0.16:  # (struck enough on this slab)
		_hop_to_slab(fight, f, people)
		return
	if f.wait <= 0.0:
		_choose(fight, f, people)


static func _choose(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	var at: Vector3 = people[f.prey]
	f.turns += 1
	if f.turns > (TURNS if f.stage == 1 else STAYS):
		f.turns = 0
		if f.stage == 1:
			_hop_to(fight, f, fight.peak, "surge")
		else:
			_hop_to_slab(fight, f, people)
		return
	var can: Array[String] = ["lance", "lance"]
	if at.distance_to(f.pos) < NOVA_WIDE + 0.5:
		can = ["nova", "nova", "lance"]
	elif f.stage == 1 and absf(at.y - f.pos.y) < 2.0 and at.distance_to(f.pos) < num(KIND, "go_fast") * num(KIND, "go_seconds") - 1.0:
		can.append_array(["aim", "aim"])
	var under := -1
	for peer: int in people:
		var i := slab_of(fight, people[peer], fight.hooks.get(peer))
		if i >= 0 and i != f.slab:
			under = i
	if under >= 0:
		can.append_array(["crack", "crack"])
	if can.any(func(c: String) -> bool: return c != f.last):
		can = can.filter(func(c: String) -> bool: return c != f.last)
	var what: String = can[fight.rng.randi() % can.size()]
	f.last = what
	match what:
		"crack":
			crack(fight, under)
			fight.events.append(["cracks", f.id, fight.slabs[under].at])
			_wait(fight, f, 0.9, 1.6)
		"aim":
			fight._do(f, "aim")
		_:
			begin(fight, f, what)
	if what == "lance" and f.stage == 0:  # (and whoever is still down there does not stand about)
		for peer: int in people:
			if not is_nan(fight.stands(people[peer])):
				fight.drop(people[peer])


static func begin(fight: CrystalFight, f: CrystalFight.Foe, what: String) -> void:
	f.last = what
	f.count = f.hp if f.stage == 0 else 0.0
	f.reached.clear()
	f.drawn = 0.0
	fight._do(f, what)
	fight.events.append([what, f.id, f.pos])


static func _hop_to_slab(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	var best := -1
	var most := -INF
	for i in fight.slabs.size():
		if i == f.slab or fight.slabs[i].how != WHOLE_NOW:
			continue
		var at: Vector3 = fight.slabs[i].at
		var far := at.distance_to(f.pos)
		if far > 26.0:
			continue
		var worth := fight.rng.randf() * 8.0
		for p: Vector3 in people.values():
			worth += minf(p.distance_to(at), 14.0) / people.size()
		if worth > most:
			most = worth
			best = i
	if best < 0:
		best = maxi(f.slab, 0)
		fight.slabs[best].how = WHOLE_NOW
	f.slab = best
	_hop_to(fight, f, fight.slabs[best].at, "hop")


static func _hop_to(fight: CrystalFight, f: CrystalFight.Foe, at: Vector3, then: String) -> void:
	f.from = f.pos
	f.mark = at
	f.last = then
	_look_at(f, at)
	fight._do(f, "hop")
	fight.events.append(["leap", f.id, f.pos])


static func _hop(fight: CrystalFight, f: CrystalFight.Foe, _people: Dictionary, _looks: Dictionary) -> void:
	var v := clampf(f.act_t * fight.fast / HOP, 0.0, 1.0)
	f.pos = f.from.lerp(f.mark, v) + Vector3.UP * sin(PI * v) * HOP_HIGH
	if v < 1.0:
		return
	f.pos = f.mark
	f.count = f.hp
	fight.events.append(["alights", f.id, f.pos])
	match f.last:
		"surge":
			begin(fight, f, "surge")
			f.face = Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU)
		"spent":
			fight._do(f, "reel")
		_:
			fight._do(f, "rest")
			f.wait = 0.6


static func _lance(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var t := f.act_t * fight.fast
	if t < LANCE_LOCK:
		if people.has(f.prey):
			f.mark = people[f.prey]
			_look_at(f, f.mark)
		if t >= f.drawn:
			f.drawn = t + 0.12
			fight.events.append(["points", f.id, f.mark + Vector3(0, 0.9, 0)])
		return
	if f.drawn < 90.0:
		f.drawn = 99.0
		fight.events.append(["points", f.id, f.mark + Vector3(0, 0.9, 0)])
	if t < LANCE_FLIES:
		return
	var from := f.pos + Vector3(0, 1.5, 0)
	var to := from + (f.mark + Vector3(0, 0.9, 0) - from).normalized() * LANCE_LONG
	var stop: Variant = fight.wall.call(from, to) if fight.wall.is_valid() else null
	if stop is Vector3:
		to = stop
	fight.events.append(["lanced", f.id, to])
	for peer: int in people:
		var at := (people[peer] as Vector3) + Vector3(0, 0.9, 0)
		if Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) > LANCE_WIDE or fight.hands_of(peer).safe > 0.0:
			continue
		if Salvor._holds(fight, peer, from - at, looks):
			var h := fight.hands_of(peer)
			fight._shield_takes(h, 1.3)
			fight.events.append(["broken" if h.broken else "block", f.id, people[peer]])
			continue
		fight.hits.append([peer, (at - from).normalized(), "lance", maxi(roundi(num(KIND, "lance_hurts") * fight.hard), 1)])
	fight._do(f, "rest")


static func _surge(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	var middle := fight.peak - Vector3(0, fight.peak.y - Hoarfell.TOP, 0)
	for peer: int in people:
		if not f.reached.has(peer) and surge(middle, f.face, f.act_t, people[peer]) != Vector3.ZERO:
			f.reached[peer] = true
			fight.hits.append([peer, f.face, "snow", maxi(roundi(num(KIND, "snow_hurts") * fight.hard), 1)])
	if f.act_t < SURGE:
		return
	var to := middle
	for k in 16:  # (down to somebody, or near the middle)
		var by: Vector3 = people.values()[fight.rng.randi() % people.size()] if not people.is_empty() and k < 8 else middle
		var p := by + Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU) * fight.rng.randf_range(4.5, 9.0)
		var y := fight.stands(Vector3(p.x, Hoarfell.TOP + 1.0, p.z))
		if not is_nan(y):
			to = Vector3(p.x, y, p.z)
			break
	_hop_to(fight, f, to, "spent")


# --- The giant ---------------------------------------------------------------------------------------------

static func _giant(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	if f.act in ["stalk", "slam", "breath", "hurl"]:
		_ropes(fight, f, delta, people)
		if f.act == "reel":
			return true
	match f.act:
		"stalk":
			f.prey = _nearest(f, people)
			if f.prey == 0:
				return true
			var at: Vector3 = people[f.prey]
			_look_at(f, at)
			if not f.called and f.hp < f.full * CALLS_AT:
				f.called = true
				fight.events.append(["call", f.id, f.pos])
				for i in 1 + mini(fight.crowd - 1, 2):
					fight.rise(FrostFoes.SHEARWING, f.pos + Vector3(0, 9.0 + i, 0))
			f.wait -= delta
			var far := CrystalFight._flat(at - f.pos).length()
			if far > num(GIANT, "ring") and not fight._walk(f, f.face.rotated(Vector3.UP, f.spin * 0.25) * num(GIANT, "speed") * fight.fast * delta):
				f.spin = -f.spin
			if f.wait <= 0.0:
				_giant_chooses(fight, f, people, far)
		"slam":
			if f.act_t >= SLAM / fight.fast:
				fight.events.append(["land", f.id, f.mark])
				fight.blast(f, f.mark, SLAM_WIDE, num(GIANT, "slam_hurts"), people, looks)
				_wait(fight, f, 0.7, 1.3)
		"sweep":
			if f.act_t >= SWEEP / fight.fast and f.drawn == 0.0:
				f.drawn = 1.0
				fight.events.append(["swept", f.id, f.pos])
				_fling(fight, f, people)
				fight.blast(f, f.pos, SWEEP_WIDE, num(GIANT, "sweep_hurts"), people, looks)
			if f.act_t >= SWEEP / fight.fast + 0.7:
				_wait(fight, f, 0.7, 1.4)
		"breath":
			if f.act_t >= BREATH_AT and f.act_t >= f.drawn:
				f.drawn = f.act_t + 0.95
				for peer: int in people:
					var way := f.pos + Vector3(0, 5.0, 0) - (people[peer] as Vector3)
					if breath(f.pos, f.face, f.act_t, people[peer]) == Vector3.ZERO or Salvor._holds(fight, peer, way, looks):
						continue
					if fight.wall.is_valid() and fight.wall.call(f.pos + Vector3(0, 5.0, 0), (people[peer] as Vector3) + Vector3(0, 1.2, 0)) != null:
						continue
					fight.hits.append([peer, f.face, "breath", 1])
			if f.act_t >= BREATH:
				_wait(fight, f, 0.6, 1.2)
		"hurl":
			if f.act_t >= HURLS / fight.fast:
				for peer: int in people:
					var i := slab_of(fight, people[peer], fight.hooks.get(peer))
					if i >= 0:
						crack(fight, i)
						fight.events.append(["cracks", f.id, fight.slabs[i].at])
					else:
						fight.drop(people[peer])
				_wait(fight, f, 0.7, 1.3)
		_:
			return false
	return true


static func _giant_chooses(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, far: float) -> void:
	var at: Vector3 = people[f.prey]
	var ground := fight.stands(at)
	var can: Array[String] = ["hurl"]
	if not is_nan(ground) and far < 20.0:
		can.append("slam")
	if far < SWEEP_WIDE:
		can.append("sweep")
	if far < BREATH_LONG - 2.0:
		can.append("breath")
	if can.size() > 1:
		can.erase(f.last)
	var what: String = can[fight.rng.randi() % can.size()]
	begin(fight, f, what)
	f.mark = Vector3(at.x, ground if not is_nan(ground) else at.y, at.z)
	if what == "slam":
		fight.events.append(["slams", f.id, f.mark])


## Who pulls at which of its hands; how it goes over, or tears free.
static func _ropes(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> void:
	var at := [0, 0]
	for peer: int in people:
		var side := held_by(f, fight.hooks.get(peer))
		if side >= 0:
			at[side] += 1
	var n: int = at[0] + at[1]
	if n == 0:
		f.grip = maxf(f.grip - delta * 2.0, 0.0)
		f.poured = maxf(f.poured - delta * 0.15, 0.0)
		return
	f.grip += delta
	f.poured += delta * (n + (0.5 if at[0] > 0 and at[1] > 0 else 0.0))
	if f.poured >= topples(fight):
		f.poured = 0.0
		f.grip = 0.0
		fight.events.append(["topple", f.id, f.pos])
		fight._do(f, "reel")
	elif f.grip >= TEARS / fight.fast:
		_fling(fight, f, people)


static func topples(fight: CrystalFight) -> float:
	return TOPPLES * (1.0 + 0.45 * (fight.crowd - 1))


static func _fling(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	f.grip = 0.0
	for peer: int in people:
		if held_by(f, fight.hooks.get(peer)) >= 0:
			fight.hooks.erase(peer)
			fight.events.append(["fling", peer, people[peer]])
			fight.hits.append([peer, Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU), "fling", maxi(roundi(num(GIANT, "fling_hurts") * fight.hard), 1)])


## Which of its hands the hook at `hook` holds in (0 left, 1 right), or -1.
static func held_by(f: CrystalFight.Foe, hook: Variant) -> int:
	if hook is Vector3:
		for side in 2:
			if hand(f.pos, atan2(f.face.x, f.face.z), f.act, f.act_t, side).distance_to(hook) < GRIPS:
				return side
	return -1


# --- What every peer works out for itself ---------------------------------------------------------------

## Where hand `side` (0 left, 1 right) of a giant is that stands at `pos`, looks along `yaw` and does `act` for `t` seconds. Hooks hold there.
static func hand(pos: Vector3, yaw: float, act: String, t: float, side: int) -> Vector3:
	var s := -1.0 if side == 0 else 1.0
	var at := Vector3(s * 3.7, 4.6 + 0.25 * sin(t * 1.7 + side), 1.4)
	match act:
		"slam":
			var up := smoothstep(0.0, 0.8, t)
			var down := smoothstep(SLAM - 0.18, SLAM, t)
			at = at.lerp(Vector3(s * 1.6, 9.2, 0.6), up).lerp(Vector3(s * 1.3, 1.2, 4.2), down)
		"sweep":
			var out := Vector3(s * 5.6, 2.0, 0.5)
			at = at.lerp(out, smoothstep(0.0, 0.9, t)).rotated(Vector3.UP, TAU * smoothstep(SWEEP - 0.15, SWEEP + 0.55, t))
		"breath":
			at = at.lerp(Vector3(s * 4.4, 3.0, -0.8), smoothstep(0.0, 0.8, t))
		"hurl":
			at = at.lerp(Vector3(s * 2.0, 9.0, -0.5), smoothstep(0.0, 0.6, t))
		"reel":
			at = at.lerp(Vector3(s * 3.4, 0.7, 4.6), smoothstep(0.0, 0.6, t))
	return pos + at.rotated(Vector3.UP, yaw)


## How the avalanche that began `t` seconds ago goes along `way` over the top round `middle` pushes somebody at `at`.
static func surge(middle: Vector3, way: Vector3, t: float, at: Vector3) -> Vector3:
	var off := at - middle
	if off.y > SURGE_HIGH or off.y < -4.0 or CrystalFight._flat(off).length() > 34.0:
		return Vector3.ZERO
	var along := CrystalFight._flat(off).dot(way)
	var front := front_of(t)
	if along > front or along < front - SURGE_DEEP:
		return Vector3.ZERO
	var aside := (CrystalFight._flat(off) - way * along).length()
	return Vector3.ZERO if along > 0.5 and along < LEE and aside < LEE_WIDE else way * SURGE_PUSH


## How far along its way the front of it is.
static func front_of(t: float) -> float:
	return SURGE_FROM + (t - SURGE_AT) * SURGE_FAST


## The same for the giant's breath.
static func breath(pos: Vector3, face: Vector3, t: float, at: Vector3) -> Vector3:
	var off := CrystalFight._flat(at - pos)
	if t < BREATH_AT or t > BREATH or off.length() > BREATH_LONG or off.length() < 0.5 or at.y > pos.y + 6.0 or at.y < pos.y - 3.0 or off.normalized().angle_to(face) > BREATH_WIDE:
		return Vector3.ZERO
	return face * BREATH_PUSH


## What all of them in `shown` (CombatSync.shown) do to somebody at `at`.
static func push(shown: Dictionary, middle: Vector3, at: Vector3) -> Vector3:
	for s: Dictionary in shown.values():
		var face := Vector3(sin(s.yaw), 0, cos(s.yaw))
		if s.kind == KIND and s.act == "surge":
			return surge(middle, face, s.t, at)
		if s.kind == GIANT and s.act == "breath":
			return breath(s.pos, face, s.t, at)
	return Vector3.ZERO


## Where a hook thrown from `eye` along `way` meets a slab whose top is at `top`: how far, or INF.
static func meets(top: Vector3, eye: Vector3, way: Vector3) -> float:
	var hit: Variant = AABB(top - Vector3(SLAB.x / 2.0, SLAB.y, SLAB.z / 2.0), SLAB).intersects_ray(eye, way)
	return eye.distance_to(hit) if hit is Vector3 else INF
