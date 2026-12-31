class_name Salvor
extends RefCounted
## S24-3: the Salvor, who wants the seventh lamp of Bellhaven for its glass, and takes no notice of the city under it. The rules of the fight,
## one step at a time, for CrystalFight (his crab, his grapnels and his kegs are `foes` of it). All of it is shown before it happens.
##
##   clamp:  a grapnel in the glass of the dome, on a chain to his ship. It glows, then heaves: whoever is near is flung off. After that it
##           hangs loose for a moment, and blows count. When all are off, he comes down himself.
##   keg:    a powder keg that drifts after somebody and goes off. A blade knocks it away the way one looks; an arrow sets it off where it is.
##           One that goes off beside the crab breaks it open.
##   salvor: the iron crab, in three stages. It is the machine that breaks: he himself is never hurt, and runs.
##     charge:   a line on the ground, then it comes along it. If it reaches nobody (or runs into a wreck) it reels: wide open.
##     jump:     a ring on the ground, then it stamps down there. Swimming up is a way out too.
##     hook:     a claw on a chain, at whoever it aims at, however high they swim. A miss leaves it open.
##     toss:     kegs.
##     whirl:    it turns on the spot and makes a whirlpool: everybody near is dragged round and in, and at the end thrown out somewhere.
##               Whoever swims off at once gets away; there is air in the middle. It is dizzy afterwards.
##     swallow:  (from the second stage) its furnace opens and draws everybody in. Blows into it count in full: enough of them, or a keg, choke it.
##
## The pull of the whirlpool and the furnace every peer works out for its own player (pull), from what CombatSync tells.

const KIND := "salvor"
const CLAMP := "clamp"
const KEG := "keg"
const STAGES := 3
## The grapnels come first.
const WAVES := 1 + STAGES
const PLATES := 0.15
const CALLS_AT := 0.55
## A heave reaches this far.
const HEAVES := 5.0
## Kegs: when one goes off by itself, this near to somebody it begins to, how long that takes, how far it reaches; and one that was knocked away.
const FUSE := 9.0
const NEAR := 1.9
const HISS := 0.6
const BANG := 4.4
const BATTED := 19.0
const KEGS_MOST := 4
const KEG_OPENS := 5.2
## The hook: how long it follows whom it aims at, when it flies, how far, and how near is caught.
const HOOK_LOCK := 0.95
const HOOK_FLIES := 1.45
const HOOK_LONG := 27.0
const HOOK_WIDE := 1.6
const TOSS := 0.8
## The whirlpool.
const WHIRL := 5.6
const WHIRL_WIDE := 20.0
const WHIRL_HIGH := 24.0
const WHIRL_ROUND := 11.0
const WHIRL_IN := 5.6
const WHIRL_AIR := 9.0
## When it begins to throw everybody out, how fast, and how fast up.
const WHIRL_THROWS := 4.8
const WHIRL_OUT := 17.0
const WHIRL_UP := 10.0
## The furnace.
const SWALLOW := 5.4
const SWALLOW_WIDE := 15.0
const SWALLOW_IN := 5.0
const PULSE := 8.0


static func num(key: String) -> float:
	return CrystalFight.num(KIND, key)


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act in ["rest", "reel"]


## Who comes in wave `k` (from 0) for so many players: his grapnels, and then he himself, three times.
static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(people, 1, 6) - 1
	if k == 0:
		for i in 3 + mini(more, 2):
			out.append(CLAMP)
		for i in 1 + mini(more, 3):
			out.append(CrystalFight.LURELING)
		return out
	out.append(KIND)
	for i in [0, 0, mini(more, 2), mini(more, 3)][clampi(k, 0, 3)]:
		out.append(CrystalFight.LURELING)
	return out


## Where grapnel `i` holds on: on the outside of the dome, on the side of the harbour.
static func clamp_at(world_seed: int, i: int) -> Vector3:
	var aside: float = [0.0, 0.62, -0.62, 1.2, -1.2][i % 5]
	var turn := Vector2(DeepPlaces.way(DeepPlaces.HARBOUR)).angle() + aside
	var up: float = [0.95, 0.62, 0.62, 0.9, 0.9][i % 5]
	var c := Bellhaven.center(world_seed) + Vector2(0.5, 0.5)
	var out := Vector2.from_angle(turn) * cos(up) * (Bellhaven.DOME + 0.5)
	return Vector3(c.x + out.x, Bellhaven.FLOOR + 0.5 + sin(up) * (Bellhaven.DOME + 0.5) * Bellhaven.TALL, c.y + out.y)


# --- One step -----------------------------------------------------------------------------------------

## What CrystalFight does not do for them. True: it is done with for this step.
static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.kind:
		CLAMP:
			return _clamp(fight, f, delta, people, looks)
		KEG:
			_keg(fight, f, delta, people, looks)
			return true
	if people.is_empty() or f.act == "stalk" and f.prey == 0:
		f.hp = minf(f.hp + f.full * NightGlass.MENDS * delta, f.full)
	match f.act:
		"stalk":
			_stalk(fight, f, delta, people)
		"jump":
			NightGlass._jump(fight, f, people, looks)
		"hook":
			_hook(fight, f, people, looks)
		"toss":
			if f.act_t >= TOSS / NightGlass.pace(fight, f):
				for i in 1 + mini(f.stage, 1) + int(fight.crowd > 2):
					keg_by(fight, f.pos + Vector3(0, 3.6, 0), 2.6)
				_wait(fight, f)
		"whirl":
			_whirl(fight, f, people)
		"swallow":
			if f.poured >= choke(fight):
				fight.events.append(["spill", f.id, CrystalFight.middle(f)])
				fight._do(f, "reel")
			elif f.act_t >= SWALLOW:
				fight.events.append(["pulse", f.id, f.pos])
				shock(fight, f, CrystalFight.middle(f), PULSE, num("pulse_hurts"), people, looks, KIND)
				_wait(fight, f)
		_:
			return false
	return true


static func choke(fight: CrystalFight) -> float:
	return num("choke") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1))


static func _wait(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "stalk")
	f.wait = fight.rng.randf_range(0.6, 1.4) / NightGlass.pace(fight, f)


## Everybody within `reach` of `at`, up and down too, is struck and flung away from it.
static func shock(fight: CrystalFight, f: CrystalFight.Foe, at: Vector3, reach: float, points: float, people: Dictionary, looks: Dictionary, kind: String) -> void:
	for peer: int in people:
		var off := (people[peer] as Vector3) + Vector3(0, 0.9, 0) - at
		var h := fight.hands_of(peer)
		if off.length() > reach or h.safe > 0.0:
			continue
		var way := off.normalized() if off.length() > 0.1 else Vector3.UP
		if _holds(fight, peer, -way, looks):
			fight._shield_takes(h, 1.4)
			fight.events.append(["broken" if h.broken else "block", f.id if f != null else 0, people[peer]])
			continue
		fight.hits.append([peer, way, kind, maxi(roundi(points * fight.hard), 1)])


## Does `peer` hold a shield towards `way`?
static func _holds(fight: CrystalFight, peer: int, way: Vector3, looks: Dictionary) -> bool:
	var h := fight.hands_of(peer)
	var look := CrystalFight._flat(looks.get(peer, Vector3.FORWARD)).normalized()
	var flat := CrystalFight._flat(way)
	return h.guard and not h.broken and (flat.length() < 0.3 or look.dot(flat.normalized()) > CrystalFight.COVERS)


## May somebody at `at` be gone after? (Not in the city.)
static func _out_there(fight: CrystalFight, at: Vector3) -> bool:
	return not fight.allowed.is_valid() or bool(fight.allowed.call(at))


static func _prey(fight: CrystalFight, at: Vector3, people: Dictionary, sight: float) -> int:
	var best := 0
	var least := sight
	for peer: int in people:
		var d := (people[peer] as Vector3).distance_to(at)
		if d < least and _out_there(fight, people[peer]):
			least = d
			best = peer
	return best


# --- Grapnels -----------------------------------------------------------------------------------------

static func _clamp(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.act:
		"stalk":
			f.wait -= delta
			if f.wait <= 0.0:
				fight._do(f, "aim")
		"aim":
			if f.act_t >= CrystalFight.num(CLAMP, "aim") / fight.fast:
				fight.events.append(["heave", f.id, f.pos])
				shock(fight, f, f.pos, HEAVES, CrystalFight.num(CLAMP, "hurts"), people, looks, CLAMP)
				fight._do(f, "rest")
				var who := _prey(fight, f.pos, people, 26.0)
				if who != 0 and fight.rng.randf() < 0.6:  # (and something comes down from the ship)
					keg_by(fight, (people[who] as Vector3) + Vector3(0, 9.0, 0), 3.0)
		_:
			return false
	return true


# --- Kegs ---------------------------------------------------------------------------------------------

## A keg at about `at`, if there are not enough. Its id, or 0.
static func keg_by(fight: CrystalFight, at: Vector3, about: float) -> int:
	if fight.foes.values().filter(func(f: CrystalFight.Foe) -> bool: return f.kind == KEG).size() >= KEGS_MOST:
		return 0
	var p := at + Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU) * about * fight.rng.randf_range(0.4, 1.0)
	var id := fight.rise(KEG, p)
	if id > 0:
		fight._do(fight.foes[id], "stalk")
	return id


static func _keg(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> void:
	f.alone += delta
	if f.act == "sink":
		if f.act_t >= CrystalFight.SINK:
			fight.foes.erase(f.id)
			fight.events.append(["gone", f.id, f.pos])
		return
	if f.act == "aim":
		if f.act_t >= HISS / fight.fast:
			_bang(fight, f, people, looks)
		return
	if f.stage == 1:  # it has been knocked away
		var to := f.pos + f.from * delta
		f.from = f.from.move_toward(Vector3.ZERO, 11.0 * delta)
		var hits := fight.foes.values().any(func(g: CrystalFight.Foe) -> bool:
			return g.kind != KEG and g.act != "sink" and CrystalFight.middle(g).distance_to(to) < CrystalFight.num(g.kind, "wide") + 1.1)
		if hits or f.from.length() < 3.0 or fight.wall.is_valid() and fight.wall.call(f.pos + Vector3(0, 0.5, 0), to + Vector3(0, 0.5, 0)) != null:
			_bang(fight, f, people, looks)
			return
		f.pos = to
		return
	f.prey = _prey(fight, f.pos, people, 40.0)
	var goes := Vector3(0, -1.2, 0) * delta
	if f.prey != 0:
		var off := (people[f.prey] as Vector3) + Vector3(0, 0.7, 0) - f.pos
		if off.length() < NEAR:
			fight._do(f, "aim")
			return
		goes = off.normalized() * minf(CrystalFight.num(KEG, "speed") * fight.fast * delta, off.length())
	if f.alone > FUSE or fight.wall.is_valid() and fight.wall.call(f.pos + Vector3(0, 0.5, 0), f.pos + Vector3(0, 0.5, 0) + goes) != null:
		fight._do(f, "aim")
		return
	f.pos += goes


## A blade has struck it: away with it, the way one looks.
static func bat(fight: CrystalFight, f: CrystalFight.Foe, forward: Vector3) -> void:
	if f.act == "sink":
		return
	f.stage = 1
	f.from = forward.normalized() * BATTED
	fight._do(f, "stalk")
	fight.events.append(["batted", f.id, f.pos])


## An arrow has struck it: it goes off at once.
static func light_it(f: CrystalFight.Foe) -> void:
	if f.act != "sink":
		f.act = "aim"
		f.act_t = HISS * 9.0


static func _bang(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	fight.foes.erase(f.id)
	var at := f.pos + Vector3(0, 0.4, 0)
	fight.events.append(["keg", f.id, at])
	shock(fight, f, at, BANG, CrystalFight.num(KEG, "hurts"), people, looks, KEG)
	for g: CrystalFight.Foe in fight.foes.values():
		if g.act in ["rise", "sink"]:
			continue
		var far := CrystalFight.middle(g).distance_to(at)
		if g.kind == KEG and far < BANG:
			light_it(g)  # (one sets off the next)
		elif g.kind == KIND and far < KEG_OPENS and g.act != "reel":
			fight.events.append(["spill", g.id, CrystalFight.middle(g)])
			fight._do(g, "reel")
			fight.hurt(g, CrystalFight.num(KEG, "breaks") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1)), 0)
		elif g.kind != KEG and g.kind != KIND and far < BANG:
			fight.hurt(g, CrystalFight.num(KEG, "breaks") * fight.tough, 0)


# --- The crab -----------------------------------------------------------------------------------------

static func _stalk(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> void:
	var outside := {}
	for peer: int in people:
		if _out_there(fight, people[peer]):
			outside[peer] = people[peer]
	f.prey = NightGlass._nearest(f, outside)
	if f.prey == 0:
		return
	if not f.called and f.hp < f.full * CALLS_AT:
		f.called = true
		fight.events.append(["call", f.id, f.pos])
		for i in 1 + f.stage + mini(fight.crowd - 1, 2):
			fight.rise_by(CrystalFight.CLAWBACK if i % 3 == 1 else CrystalFight.LURELING, f.pos, 4.0, 8.0)
	var prey: Vector3 = people[f.prey]
	var away := CrystalFight._flat(f.pos - prey)
	var far := away.length()
	if far > 0.05:
		f.face = -away / far
	f.wait -= delta
	if f.wait <= 0.0:
		_choose(fight, f, prey, far)
		return
	var to := prey + (away / far if far > 0.05 else Vector3.RIGHT).rotated(Vector3.UP, f.spin * 0.45) * num("ring")
	var way := CrystalFight._flat(to - f.pos)
	if way.length() > 0.3 and not fight._walk(f, way.normalized() * minf(num("speed") * NightGlass.pace(fight, f) * delta, way.length())):
		f.spin = -f.spin


## What it could do now to somebody at `prey`, `far` away.
static func choices(fight: CrystalFight, f: CrystalFight.Foe, prey: Vector3, far: float) -> Array[String]:
	var can: Array[String] = []
	var there := fight.stands(prey)
	if not is_nan(there) and prey.y - there < 2.0:
		if far < 22.0:
			can.append("jump")
		if far < num("go_fast") * num("go_seconds") - 2.0 and absf(there - f.pos.y) < 3.0:
			can.append("aim")
	if prey.distance_to(f.pos) < HOOK_LONG - 3.0:
		can.append("hook")
	can.append("toss")
	if far < WHIRL_WIDE - 5.0:
		can.append("whirl")
	if f.stage >= 1 and prey.distance_to(f.pos) < SWALLOW_WIDE - 2.0:
		can.append("swallow")
	return can


## What next? Never the same twice running, if there is anything else.
static func _choose(fight: CrystalFight, f: CrystalFight.Foe, prey: Vector3, far: float) -> void:
	var can := choices(fight, f, prey, far)
	if can.size() > 1:
		can.erase(f.last)
	begin(fight, f, can[fight.rng.randi() % can.size()], prey)


static func begin(fight: CrystalFight, f: CrystalFight.Foe, what: String, prey: Vector3) -> void:
	var there := fight.stands(prey)
	NightGlass.begin(fight, f, what, Vector3(prey.x, there, prey.z) if what == "jump" and not is_nan(there) else prey)


static func _hook(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var t := f.act_t * NightGlass.pace(fight, f)
	if t < HOOK_LOCK:
		if people.has(f.prey):
			f.mark = people[f.prey]
			var way := CrystalFight._flat(f.mark - f.pos)
			if way.length() > 0.1:
				f.face = way.normalized()
		if t >= f.count:  # (now and then those who watch are told where it aims)
			f.count = t + 0.12
			fight.events.append(["reach", f.id, f.mark + Vector3(0, 0.9, 0)])
		return
	if f.count < 90.0:
		f.count = 99.0
		fight.events.append(["reach", f.id, f.mark + Vector3(0, 0.9, 0)])
	if t < HOOK_FLIES:
		return
	var from := CrystalFight.middle(f)
	var to := from + (f.mark + Vector3(0, 0.9, 0) - from).normalized() * HOOK_LONG
	var stop: Variant = fight.wall.call(from, to) if fight.wall.is_valid() else null
	if stop is Vector3:
		to = stop
	var caught := 0
	var least := INF
	for peer: int in people:
		var at := (people[peer] as Vector3) + Vector3(0, 0.9, 0)
		var near := Geometry3D.get_closest_point_to_segment(at, from, to)
		if near.distance_to(at) < HOOK_WIDE and near.distance_to(from) < least and fight.hands_of(peer).safe <= 0.0:
			least = near.distance_to(from)
			caught = peer
	if caught == 0:
		fight.events.append(["hook_miss", f.id, to])
		fight._do(f, "reel")
		return
	var here := (people[caught] as Vector3) + Vector3(0, 0.9, 0)
	var home := (from - here).normalized()
	fight.events.append(["hooked", f.id, here])
	if _holds(fight, caught, home, looks):
		var h := fight.hands_of(caught)
		fight._shield_takes(h, 1.6)
		fight.events.append(["broken" if h.broken else "block", f.id, people[caught]])
	else:
		fight.hits.append([caught, home, "hook", maxi(roundi(num("hook_hurts") * fight.hard), 1)])
	fight._do(f, "rest")


static func _whirl(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	if f.stage >= 1 and f.count == 0.0 and f.act_t > 2.0:
		f.count = 1.0
		for i in f.stage:
			keg_by(fight, f.pos + Vector3(0, 7.0, 0), 8.0)
	if f.act_t >= WHIRL:
		fight._do(f, "reel")
		return
	if f.act_t < WHIRL_THROWS or f.poured > 0.0:
		return
	f.poured = 1.0
	fight.events.append(["throw", f.id, f.pos])
	for peer: int in people:
		if in_whirl(f.pos, people[peer], WHIRL_WIDE - 6.0) and fight.hands_of(peer).safe <= 0.0:  # (anywhere: nobody knows)
			fight.hits.append([peer, Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU), "whirl", maxi(roundi(num("whirl_hurts") * fight.hard), 1)])


# --- What every peer works out for itself -------------------------------------------------------------

static func in_whirl(middle: Vector3, at: Vector3, wide := WHIRL_WIDE) -> bool:
	return Vector2(at.x - middle.x, at.z - middle.z).length() < wide and at.y > middle.y - 3.0 and at.y < middle.y + WHIRL_HIGH


## How the water goes at `at` in a whirlpool round `middle` that began `t` seconds ago; `spin`: which way round, 1 or -1.
static func swirl(middle: Vector3, t: float, at: Vector3, spin: float) -> Vector3:
	if not in_whirl(middle, at):
		return Vector3.ZERO
	var off := CrystalFight._flat(at - middle)
	var d := off.length()
	var g := smoothstep(0.3, 1.6, t) * (1.0 - smoothstep(WHIRL - 0.1, WHIRL + 0.2, t)) * (1.0 - smoothstep(WHIRL_WIDE - 7.0, WHIRL_WIDE, d))
	var out := off / d if d > 0.2 else Vector3.RIGHT
	var side := out.cross(Vector3.UP) * spin
	if t > WHIRL_THROWS:
		return (out * WHIRL_OUT + side * 5.0 + Vector3(0, WHIRL_UP, 0)) * g
	return (side * WHIRL_ROUND * clampf(d / 4.0, 0.3, 1.0) - out * (WHIRL_IN if d > 4.5 else -2.0) + Vector3(0, 2.4 if at.y < middle.y + 9.0 else -1.0, 0)) * g


## The same for its open furnace, whose mouth is at `mouth`.
static func draught(mouth: Vector3, t: float, at: Vector3) -> Vector3:
	var off := mouth - at
	var d := off.length()
	if d > SWALLOW_WIDE or d < 1.8:
		return Vector3.ZERO
	return off / d * SWALLOW_IN * smoothstep(0.5, 1.2, t) * (1.0 - smoothstep(SWALLOW - 0.2, SWALLOW, t)) * (1.0 - smoothstep(SWALLOW_WIDE - 4.0, SWALLOW_WIDE, d))


## Where its mouth is, for one that stands at `pos` and looks along `yaw`.
static func mouth(pos: Vector3, yaw: float) -> Vector3:
	return pos + Vector3(sin(yaw) * 2.3, 1.5, cos(yaw) * 2.3)


## What all of them in `shown` (CombatSync.shown) do to the water at `at`.
static func pull(shown: Dictionary, at: Vector3) -> Vector3:
	for id: int in shown:
		var s: Dictionary = shown[id]
		if s.kind == KIND and s.act == "whirl":
			return swirl(s.pos, s.t, at, 1.0 if id % 2 == 0 else -1.0)
		if s.kind == KIND and s.act == "swallow":
			return draught(mouth(s.pos, s.yaw), s.t, at)
	return Vector3.ZERO


## Is there air at `head`, in the middle of a whirlpool?
static func has_air(shown: Dictionary, head: Vector3) -> bool:
	return shown.values().any(func(s: Dictionary) -> bool: return s.kind == KIND and s.act == "whirl" and in_whirl(s.pos, head, WHIRL_AIR))
