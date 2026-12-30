class_name NightGlass
extends RefCounted
## S22-5: the Nightglass, the thing in the great spire that drinks its light: a great knot of dark crystal round one eye. The rules of what
## it does, one step at a time, for CrystalFight (which it is one of the `foes` of). It is fought in three stages; each ends when its
## shell cracks (its hp is gone) and it draws back, and the next begins harder. Everything it does is shown before it happens:
##
##   charge:  a line on the ground, then it comes along it. If it reaches nobody it reels: wide open.
##   jump:    a ring on the ground, then it comes down there: be out of the ring. It lies open for a moment after.
##   rain:    (from the second stage, and always at those it cannot get at) a small ring under everybody, again and again: keep moving.
##   drink:   (in the last) it stands still and drinks light. Hurt it enough and it chokes and reels; else it heals, and light bursts from it.
##
## Its shell turns nearly every blow while it is up; it is open while it rests, reels or drinks. Once in each stage it calls shardlings.

const KIND := "nightglass"
const STAGES := 3
## What its shell lets through.
const SHELL := 0.15
const SIGHT := 70.0
const JUMP := 1.45
## For this part of a jump it draws itself together, and then it flies this high.
const CROUCH := 0.45
const HIGH := 7.0
const RING := 4.4
const RAIN := 3.0
const DROP_EVERY := 0.6
const FALL := 1.05
const DROP_RING := 1.8
const DRINK := 5.0
const PULSE := 12.0
## A drink heals this much of it; with nobody there it heals this much a second.
const HEALS := 0.15
const MENDS := 0.01
const CALLS_AT := 0.5
## How whole its shell is in each stage, to its hp.
static var TOUGHER: Array[float] = [0.85, 1.0, 1.4]


static func num(key: String) -> float:
	return CrystalFight.num(KIND, key)


## It comes up for stage `k` (from 0).
static func enter(f: CrystalFight.Foe, k: int) -> void:
	f.stage = clampi(k, 0, STAGES - 1)
	f.full *= TOUGHER[f.stage]
	f.hp = f.full


## How much quicker everything goes in this stage.
static func pace(fight: CrystalFight, f: CrystalFight.Foe) -> float:
	return fight.fast * (1.0 + 0.1 * f.stage)


## How much it takes to make it choke while it drinks.
static func choke(fight: CrystalFight) -> float:
	return num("choke") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1))


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act in ["rest", "reel", "drink"]


## What CrystalFight does not do for it: stalk, jump, rain, drink.
static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> void:
	if people.is_empty():
		f.hp = minf(f.hp + f.full * MENDS * delta, f.full)
	match f.act:
		"stalk":
			_stalk(fight, f, delta, people)
		"jump":
			_jump(fight, f, people, looks)
		"rain":
			f.count += delta
			if f.count >= DROP_EVERY / pace(fight, f):
				f.count = 0.0
				for peer: int in people:
					fight.drop(people[peer])
			if f.act_t >= RAIN:
				fight._do(f, "rest")  # (that took a lot of glass: it lies open)
		"drink":
			if f.poured >= choke(fight):
				fight.events.append(["spill", f.id, CrystalFight.middle(f)])
				fight._do(f, "reel")
			elif f.act_t >= DRINK:
				f.hp = minf(f.hp + f.full * HEALS, f.full)
				fight.events.append(["pulse", f.id, f.pos])
				fight.blast(f, f.pos, PULSE, CrystalFight.num(KIND, "pulse_hurts"), people, looks)
				_wait(fight, f)


static func _wait(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "stalk")
	f.wait = fight.rng.randf_range(0.7, 1.6) / pace(fight, f)


static func _stalk(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> void:
	f.prey = _nearest(f, people)
	if f.prey == 0:
		return
	if not f.called and f.hp < f.full * CALLS_AT:
		f.called = true
		fight.events.append(["call", f.id, f.pos])
		for i in 2 + f.stage + mini(fight.crowd - 1, 3):
			fight.rise_by(CrystalFight.SHARDLING, f.pos, 3.0, 6.0)
	var prey: Vector3 = people[f.prey]
	var away := CrystalFight._flat(f.pos - prey)
	var far := away.length()
	if far > 0.05:
		f.face = -away / far
	f.wait -= delta
	if f.wait <= 0.0:
		_choose(fight, f, prey, far)
		return
	var to := prey + (away / far if far > 0.05 else Vector3.RIGHT).rotated(Vector3.UP, f.spin * 0.4) * num("ring")
	var way := CrystalFight._flat(to - f.pos)
	if way.length() > 0.3 and not fight._walk(f, way.normalized() * minf(num("speed") * pace(fight, f) * delta, way.length())):
		f.spin = -f.spin


static func _nearest(f: CrystalFight.Foe, people: Dictionary) -> int:
	var best := 0
	var least := SIGHT
	for peer: int in people:
		var d := (people[peer] as Vector3).distance_to(f.pos)
		if peer == f.prey and people.size() > 1 and f.last != "":
			d += 5.0  # (it turns from one to the other)
		if d < least:
			least = d
			best = peer
	return best


## What next? Never the same twice running, if there is anything else.
static func _choose(fight: CrystalFight, f: CrystalFight.Foe, prey: Vector3, far: float) -> void:
	var can: Array[String] = []
	var there := fight.stands(prey)
	if not is_nan(there):
		can.append("jump")
		if far < num("go_fast") * num("go_seconds") - 2.0 and absf(there - f.pos.y) < 3.0:
			can.append("aim")
	if f.stage >= 1 or can.is_empty():
		can.append("rain")
	if f.stage >= 2 and f.hp < f.full * 0.85:
		can.append("drink")
	if can.size() > 1:
		can.erase(f.last)
	begin(fight, f, can[fight.rng.randi() % can.size()], Vector3(prey.x, there, prey.z) if not is_nan(there) else prey)


## It begins to do `what`; a jump goes to `at`.
static func begin(fight: CrystalFight, f: CrystalFight.Foe, what: String, at: Vector3) -> void:
	f.last = what
	f.count = 0.0
	f.poured = 0.0
	f.from = f.pos
	f.mark = at
	fight._do(f, what)
	if what != "aim":
		fight.events.append([what, f.id, at if what == "jump" else f.pos])


static func _jump(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var u := f.act_t * pace(fight, f) / JUMP
	var v := clampf((u - CROUCH) / (1.0 - CROUCH), 0.0, 1.0)
	f.pos = f.from.lerp(f.mark, v) + Vector3.UP * sin(PI * v) * HIGH
	if u < 1.0:
		return
	f.pos = f.mark
	fight.events.append(["land", f.id, f.pos])
	fight.blast(f, f.pos, RING, num("jump_hurts"), people, looks)
	fight._do(f, "rest")
