class_name Lampeater
extends RefCounted
## S28-4: Corvin Glede, whom they call the Lampeater, in the hall of the six stones (DeepHolds.great): the rules of the fight, one step at a time, for
## CrystalFight (he and his false sun are `foes` of it). He takes light for himself; light that is given away again is what beats him. All of it is shown before it
## happens.
##
## On each of the six standing stones burns a lamp (CrystalFight.lamps). Whoever stands by a dark one can light it (relight).
##
## Three stages, each a wave of CombatSync (GLEDE):
##   0  the hook: he goes from lamp to lamp and drinks them empty, with his back turned to everybody: then he can be struck. Each lamp he empties mends him. He sweeps
##      his long hook round at whoever is near, and throws it at whoever is not, and pulls them in. A lamp lit right beside him dazzles him.
##   1  the false sun: he rolls it at people like a bowl. It bounces off the rim and off dark stones, and leaves embers behind. Where it runs into a stone whose lamp
##      burns, it is stuck there and lies open, and the lamp is out.
##   2  the dark: every lamp is out, and the false sun hangs over the middle. It gathers light and bursts out: whoever stands behind a stone is safe. When enough lamps
##      burn again at the same time, the sun falls, and he lies open.

const KIND := "lampeater"
const SUN := "false_sun"
const KINDS: Array[String] = [KIND, SUN]
const WAVES := 3
## What gets through while he is not open.
const GUARDS := 0.3
## How whole he is in each stage, to his hp.
static var TOUGHER: Array[float] = [1.0, 0.9, 1.1]

## How near one has to be to light a lamp, how long one stays dark at least, and how near he is dazzled by one.
const RELIGHT := 4.4
const DARK_FOR := 1.5
const DAZZLES := 8.5
## How far out anything of his goes.
const OUT := 20.0

## The hook: how wide he sweeps, how far he throws it, how near one must be to its line.
const SWEEPS := 6.6
const THROWS := 21.0
const LINE := 1.35
## How long he drinks at a lamp, and how much it mends him.
const DRINKS := 3.4
const MENDS := 0.07

## The false sun: how big, how often it bounces, how often it drops an ember, how long until that bursts.
const BALL := 1.9
const BOUNCES := 4
const EMBER_EVERY := 0.36
const EMBER_FOR := 1.9
const RAMS := 2.9

## The dark: where the sun hangs, how long it gathers, how long the burst lasts, how long he lies there.
const HANGS := 9.0
const GATHERS := 2.7
const FLASH := 0.5
const DOWN := 7.5


static func num(kind: String, key: String) -> float:
	return CrystalFight.num(kind, key)


static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = [SUN if k == 1 else KIND]
	for i in mini(clampi(people, 1, 6) - 1, 2) if k == 1 else 0:
		out.append(DeepFoes.HOPPER)
	return out


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act in ["reel", "drink"]


## How many lamps must burn at the same time in the last stage.
static func needed(people: int) -> int:
	return clampi(2 + people, 3, 5)


# --- Lamps ----------------------------------------------------------------------------------------

static func set_lamps(fight: CrystalFight, lit: bool) -> void:
	fight.lamps.clear()
	fight.lamp_t.clear()
	for i in fight.lamp_at.size():
		fight.lamps.append(lit)
		fight.lamp_t.append(99.0)


static func burning(fight: CrystalFight) -> int:
	return fight.lamps.count(true)


static func put_out(fight: CrystalFight, i: int) -> void:
	if i >= 0 and i < fight.lamps.size() and fight.lamps[i]:
		fight.lamps[i] = false
		fight.lamp_t[i] = 0.0
		fight.events.append(["eaten", 0, fight.lamp_at[i] + Vector3(0, DeepHolds.STONE_TALL + 0.6, 0)])


## Somebody at `at` lights lamp `i`. False: it burns, it has only just gone out, or it is too far.
static func relight(fight: CrystalFight, i: int, at: Vector3) -> bool:
	if i < 0 or i >= fight.lamps.size() or fight.lamps[i] or fight.lamp_t[i] < DARK_FOR or CrystalFight._flat(fight.lamp_at[i] - at).length() > RELIGHT + 0.6 or absf(at.y - fight.lamp_at[i].y) > 6.0:
		return false
	fight.lamps[i] = true
	fight.lamp_t[i] = 0.0
	fight.events.append(["lit", 0, fight.lamp_at[i] + Vector3(0, DeepHolds.STONE_TALL + 0.6, 0)])
	for f: CrystalFight.Foe in fight.foes.values():
		if f.kind == KIND and f.stage == 0 and f.act in ["stalk", "aim", "reach", "drink"] and CrystalFight._flat(f.pos - fight.lamp_at[i]).length() < DAZZLES:
			fight._do(f, "reel")
			fight.events.append(["dazzled", f.id, CrystalFight.middle(f)])
	return true


# --- One step -------------------------------------------------------------------------------------

## He comes for stage `k`.
static func enter(fight: CrystalFight, f: CrystalFight.Foe, k: int) -> void:
	f.stage = clampi(k, 0, WAVES - 1)
	f.full *= TOUGHER[f.stage]
	f.hp = f.full
	f.wait = 1.6
	f.last = ""
	f.slab = -1
	set_lamps(fight, f.stage < 2)


static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	if f.act == "sink":
		return false
	for i in fight.lamp_t.size():
		fight.lamp_t[i] += delta
	if f.act == "rise":
		if f.act_t >= CrystalFight.RISE:
			fight._do(f, "stalk")
		return true
	if people.is_empty():
		f.hp = minf(f.hp + f.full * NightGlass.MENDS * delta, f.full)
	if f.act in ["aim", "reach", "go", "throw"] and f.kind == KIND:
		_hook(fight, f, people, looks)
		return true
	match f.stage:
		0:
			return _hunt(fight, f, delta, people)
		1:
			return _roll(fight, f, delta, people, looks)
	return _dark(fight, f, delta, people)


static func _turn(f: CrystalFight.Foe, to: Vector3, delta: float, quick := 5.0) -> void:
	var way := CrystalFight._flat(to - f.pos)
	if way.length() < 0.1:
		return
	way = way.normalized()
	f.face = f.face.slerp(way, clampf(delta * quick, 0.0, 1.0)).normalized() if f.face.dot(way) > -0.95 else way


static func _rest(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "stalk")
	f.last = ""
	f.wait = fight.rng.randf_range(0.5, 1.3) / fight.fast


# --- The hook -------------------------------------------------------------------------------------

## Somebody is near enough to be swept at, or has to be pulled in first.
static func _strike_at(fight: CrystalFight, f: CrystalFight.Foe, prey: Vector3) -> void:
	var near := CrystalFight._flat(prey - f.pos).length() < SWEEPS - 0.6
	fight._do(f, "aim" if near else "reach")
	if not near:
		fight.events.append(["reaches", f.id, f.pos])


static func _hook(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var long := num(KIND, f.act if f.act != "go" else "aim") / fight.fast
	match f.act:
		"aim", "reach":
			if people.has(f.prey) and f.act_t < long * CrystalFight.LOCKED:
				var way := CrystalFight._flat((people[f.prey] as Vector3) - f.pos)
				if way.length() > 0.1:
					f.face = way.normalized()
			if f.act_t < long:
				return
			f.reached.clear()
			if f.act == "aim":
				fight._do(f, "go")
				_sweep(fight, f, people, looks)
			else:
				fight._do(f, "throw")
				_throw(fight, f, people, looks)
		"go", "throw":
			if f.act_t >= 0.55:
				if f.stage == 2:
					_rest(fight, f)
				else:
					fight._do(f, "rest" if not f.reached.is_empty() else "reel")
					f.act_t = 0.0 if f.act == "rest" else num(KIND, "open") * 0.45  # (it missed: he stumbles, not for long)


static func _shielded(fight: CrystalFight, f: CrystalFight.Foe, peer: int, at: Vector3, looks: Dictionary, costs: float) -> bool:
	if not Salvor._holds(fight, peer, f.pos - at, looks):
		return false
	var h := fight.hands_of(peer)
	fight._shield_takes(h, costs)
	fight.events.append(["broken" if h.broken else "block", f.id, at])
	return true


static func _sweep(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	for peer: int in people:
		var off := (people[peer] as Vector3) - f.pos
		var far := CrystalFight._flat(off)
		if far.length() > SWEEPS or absf(off.y) > 2.6 or far.length() > 1.5 and far.normalized().dot(f.face) < -0.15 or fight.hands_of(peer).safe > 0.0:
			continue
		f.reached[peer] = true
		if not _shielded(fight, f, peer, people[peer], looks, 2.0):
			fight.hits.append([peer, (f.face.cross(Vector3.UP) + f.face * 0.5).normalized(), KIND, maxi(roundi(num(KIND, "hurts") * fight.hard), 1)])


## How far the hook flies: a stone stops it.
static func hook_flies(fight: CrystalFight, f: CrystalFight.Foe) -> float:
	var from := f.pos + Vector3(0, 1.2, 0)
	var hit: Variant = fight.wall.call(from, from + f.face * THROWS) if fight.wall.is_valid() else null
	return from.distance_to(hit) if hit is Vector3 else THROWS


static func _throw(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var far := hook_flies(fight, f)
	fight.events.append(["hooks", f.id, f.pos + Vector3(0, 1.2, 0) + f.face * far])
	for peer: int in people:
		var off := (people[peer] as Vector3) - f.pos
		var along := CrystalFight._flat(off).dot(f.face)
		if along < 0.0 or along > far or absf(off.y) > 2.4 or (CrystalFight._flat(off) - f.face * along).length() > LINE or fight.hands_of(peer).safe > 0.0:
			continue
		f.reached[peer] = true
		if not _shielded(fight, f, peer, people[peer], looks, 1.6):
			fight.hits.append([peer, -f.face, "hook", maxi(roundi(num("hook", "hurts") * fight.hard), 1)])


static func _hunt(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> bool:
	match f.act:
		"stalk":
			f.wait -= delta
			if f.last == "":
				var lit: Array[int] = []
				for i in fight.lamps.size():
					if fight.lamps[i]:
						lit.append(i)
				if not lit.is_empty() and (people.is_empty() or fight.rng.randf() < 0.55):
					lit.sort_custom(func(a: int, b: int) -> bool: return fight.lamp_at[a].distance_squared_to(f.pos) < fight.lamp_at[b].distance_squared_to(f.pos))
					f.slab = lit[fight.rng.randi() % mini(lit.size(), 3)]
					f.last = "eat"
				elif not people.is_empty():
					f.last = "hook"
				f.lost = 0.0
			var to := f.pos
			if f.last == "eat":
				if f.slab < 0 or not fight.lamps[f.slab]:
					f.last = ""
					return true
				var foot := fight.lamp_at[f.slab]
				to = foot + CrystalFight._flat(fight.peak - foot).normalized() * 2.5
			elif f.last == "hook":
				f.prey = Borer._nearest(f.pos, people)
				if f.prey == 0:
					f.last = ""
					return true
				to = people[f.prey]
			var way := CrystalFight._flat(to - f.pos)
			_turn(f, to, delta)
			f.lost += delta
			if f.last == "eat" and way.length() < 0.5:
				_turn(f, fight.lamp_at[f.slab], 1.0)
				f.poured = 0.0
				fight._do(f, "drink")
				fight.events.append(["sips", f.id, fight.lamp_at[f.slab] + Vector3(0, DeepHolds.STONE_TALL + 0.6, 0)])
				return true
			if f.last == "hook" and f.wait <= 0.0 and (way.length() < SWEEPS - 1.5 or f.lost > 1.6 and way.length() < THROWS - 2.0):
				_strike_at(fight, f, to)
				return true
			var fast := num(KIND, "speed") * fight.fast * (1.0 + 0.07 * (fight.lamps.size() - burning(fight)))
			if way.length() > (0.3 if f.last == "eat" else 2.5):
				_go(fight, f, way.normalized() * minf(fast * delta, way.length()), delta)
		"drink":
			if f.poured >= num(KIND, "spills") * fight.tough * (1.0 + 0.5 * (fight.crowd - 1)):
				fight._do(f, "reel")
				fight.events.append(["spills", f.id, CrystalFight.middle(f)])
			elif f.act_t >= DRINKS / fight.fast:
				put_out(fight, f.slab)
				f.hp = minf(f.hp + f.full * MENDS, f.full)
				for peer: int in people:
					fight.drop(people[peer])
				_rest(fight, f)
		"rest":
			if f.act_t >= num(KIND, "rest"):
				_rest(fight, f)
		"reel":
			if f.act_t >= num(KIND, "open"):
				_rest(fight, f)
		_:
			return false
	return true


## Round the stones, not through them.
static func _go(fight: CrystalFight, f: CrystalFight.Foe, by: Vector3, delta: float) -> void:
	var to := f.pos + by
	for at in fight.lamp_at:
		var off := CrystalFight._flat(to - at)
		if off.length() < 2.3:
			var side := off.normalized() if off.length() > 0.05 else Vector3.RIGHT
			to += side * (2.3 - off.length()) + side.cross(Vector3.UP) * by.length() * (1.0 if side.cross(Vector3.UP).dot(by) >= 0.0 else -1.0)
	var out := CrystalFight._flat(to - fight.peak)
	if out.length() > OUT:
		to = fight.peak + out.normalized() * OUT
	f.pos = Vector3(to.x, Borer._ground(fight, to, delta, f.pos.y), to.z)


# --- The false sun --------------------------------------------------------------------------------

static func _roll(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.act:
		"stalk":
			f.wait -= delta
			f.count += f.spin * delta * 0.35
			_turn(f, fight.peak + Vector3(cos(f.count), 0, sin(f.count)) * 7.5, delta, 3.0)
			_go(fight, f, f.face * num(SUN, "speed") * fight.fast * delta, delta)
			_rams(fight, f, people, looks)
			if f.wait <= 0.0 and not people.is_empty():
				f.prey = Borer._nearest(f.pos, people, f.prey)
				f.reached.clear()
				fight._do(f, "aim")
		"aim":
			if people.has(f.prey) and f.act_t < num(SUN, "aim") / fight.fast * CrystalFight.LOCKED:
				_turn(f, people[f.prey], delta, 14.0)
			if f.act_t >= num(SUN, "aim") / fight.fast:
				f.reached.clear()
				f.turns = BOUNCES
				f.slab = _stone_by(fight, f.pos, 3.2)
				f.drawn = 0.3
				fight._do(f, "go")
		"go":
			f.pos += f.face * num(SUN, "go_fast") * fight.fast * delta
			f.pos.y = Borer._ground(fight, f.pos, delta, f.pos.y)
			_rams(fight, f, people, looks)
			f.drawn -= delta
			if f.drawn <= 0.0:
				f.drawn = EMBER_EVERY
				fight.embers.append([f.pos - f.face * 1.5, EMBER_FOR])
				fight.events.append(["smoulder", 0, f.pos - f.face * 1.5])
			var i := _stone_by(fight, f.pos, BALL + 1.3)
			if i >= 0 and i != f.slab:
				f.slab = i
				if fight.lamps[i]:
					put_out(fight, i)
					fight.events.append(["jams", f.id, f.pos])
					fight.hurt(f, num(SUN, "jam") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1)), 0)
					if fight.foes.has(f.id):
						fight._do(f, "reel")
					return true
				_bounce(fight, f, CrystalFight._flat(f.pos - fight.lamp_at[i]).normalized(), people)
			var off := CrystalFight._flat(f.pos - fight.peak)
			if off.length() > OUT and off.dot(f.face) > 0.0:
				f.slab = -1
				_bounce(fight, f, -off.normalized(), people)
			if f.turns < 0 or f.act_t > num(SUN, "go_seconds"):
				fight._do(f, "rest")
		"rest":
			if f.act_t >= num(SUN, "rest"):
				fight._do(f, "stalk")
				f.wait = fight.rng.randf_range(0.5, 1.2) / fight.fast
		"reel":
			if f.act_t >= num(SUN, "open"):
				fight._do(f, "stalk")
				f.wait = 1.0
		_:
			return false
	return true


static func _stone_by(fight: CrystalFight, at: Vector3, reach: float) -> int:
	for i in fight.lamp_at.size():
		if CrystalFight._flat(fight.lamp_at[i] - at).length() < reach:
			return i
	return -1


## Off a wall that looks along `side`, and a little towards somebody.
static func _bounce(fight: CrystalFight, f: CrystalFight.Foe, side: Vector3, people: Dictionary) -> void:
	f.turns -= 1
	f.reached.clear()
	var way := f.face.bounce(side) if f.face.dot(side) < 0.0 else f.face
	var near := Borer._nearest(f.pos, people)
	if near != 0:
		var to := CrystalFight._flat((people[near] as Vector3) - f.pos).normalized()
		if to.dot(side) > 0.1:
			way = way.lerp(to, 0.45)
	f.face = CrystalFight._flat(way).normalized() if CrystalFight._flat(way).length() > 0.05 else side
	fight.events.append(["bounces", f.id, f.pos])


static func _rams(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	for peer: int in people:
		var off := (people[peer] as Vector3) - f.pos
		var far := CrystalFight._flat(off)
		if far.length() > RAMS or absf(off.y) > 3.2 or f.reached.has(peer) or fight.hands_of(peer).safe > 0.0:
			continue
		f.reached[peer] = true
		var way := (f.face + far.normalized() * 0.8).normalized()
		if _shielded(fight, f, peer, people[peer], looks, 2.2):
			fight.hits.append([peer, way, "shoved", 0])
		else:
			fight.hits.append([peer, way, SUN, maxi(roundi(num(SUN, "hurts") * fight.hard * (1.0 if f.act == "go" else 0.5)), 1)])


# --- The dark -------------------------------------------------------------------------------------

static func sun_at(peak: Vector3) -> Vector3:
	return peak + Vector3(0, HANGS, 0)


## Is somebody at `at` behind a stone while the sun bursts?
static func sheltered(fight: CrystalFight, at: Vector3) -> bool:
	return fight.wall.is_valid() and fight.wall.call(sun_at(fight.peak), at + Vector3(0, 0.9, 0)) != null


static func _dark(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> bool:
	f.pos = f.pos.move_toward(fight.peak, 7.0 * delta)
	if f.act != "reel" and burning(fight) >= needed(fight.crowd):
		fight._do(f, "reel")
		fight.events.append(["falls", f.id, sun_at(fight.peak)])
		return true
	match f.act:
		"stalk":
			f.wait -= delta
			var near := Borer._nearest(f.pos, people)
			if near != 0:
				_turn(f, people[near], delta)
			if f.wait > 0.0 or near == 0:
				return true
			if f.last != "gather" and fight.rng.randf() < 0.65 or f.drawn > 1.0:
				f.last = "gather"
				f.drawn = 0.0
				fight._do(f, "gather")
				fight.events.append(["gathers", f.id, sun_at(fight.peak)])
				return true
			f.drawn += 1.0  # (never for long without it)
			f.last = "hook"
			if fight.rng.randf() < 0.35:
				for peer: int in people:
					fight.drop(people[peer])
				f.wait = 0.9
				return true
			f.prey = people.keys()[fight.rng.randi() % people.size()]
			_strike_at(fight, f, people[f.prey])
		"gather":
			if f.act_t >= GATHERS / fight.fast:
				fight._do(f, "flash")
				fight.events.append(["flashes", f.id, sun_at(fight.peak)])
				for peer: int in people:
					var off := (people[peer] as Vector3) - fight.peak
					if CrystalFight._flat(off).length() > OUT + 9.0 or sheltered(fight, people[peer]):
						continue
					fight.hits.append([peer, CrystalFight._flat(off).normalized() if CrystalFight._flat(off).length() > 0.3 else Vector3.FORWARD, "sunburst", maxi(roundi(num("sunburst", "hurts") * fight.hard), 1)])
				var lit: Array[int] = []
				for i in fight.lamps.size():
					if fight.lamps[i]:
						lit.append(i)
				if lit.size() > 1:  # (the first one holds)
					put_out(fight, lit[fight.rng.randi() % lit.size()])
		"flash":
			if f.act_t >= FLASH:
				fight._do(f, "stalk")
				f.wait = fight.rng.randf_range(1.0, 2.0) / fight.fast
		"reel":
			if f.act_t >= DOWN:
				for i in fight.lamps.size():
					put_out(fight, i)
				fight.events.append(["darkens", f.id, sun_at(fight.peak)])
				fight._do(f, "stalk")
				f.last = ""
				f.wait = 1.4
		_:
			return false
	return true
