class_name SandFoes
extends RefCounted
## S27-2: what lives in the sand of Sandhallow, one step at a time, for CrystalFight:
##
##   delver:       swims under loose sand ("tunnel"): one sees a ridge that comes nearer, and nothing reaches it there. Under somebody's feet it gathers
##                 itself ("aim") and bursts out, and throws up whoever stands there. Then it lies open. It cannot get where there is no sand: on stone one
##                 is safe. Blow the sand off it with a fan, and it lies there helpless.
##   shimmerhound: hunts as five, but four are only hot air (shimmers): they hurt nobody, and come again when they are struck. The real one is the one that
##                 has a shadow. Once it is gone the others are too.

const DELVER := "delver"
const HOUND := "shimmerhound"
const SHIMMER := "shimmer"
const KINDS: Array[String] = [DELVER, HOUND, SHIMMER]
const FALSE_ONES := 4
## A delver: how near under somebody it must be to burst out, how wide it throws, and how long it waits for somebody on stone.
const UNDER := 0.9
const BURSTS := 2.3
const PATIENCE := 16.0
const SEES := 34.0
## Blown bare it lies there this much longer than after a burst.
const BARE := 2.0
## So near to a puff of the fan it is blown free, and so far others are blown back.
const PUFF := 3.2
const PUSHED := 2.6
## A shimmer that has been struck is back after so long.
const AGAIN := 5.0


static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	return _delve(fight, f, delta, people, looks) if f.kind == DELVER else _hunt(fight, f, delta, people)


## Nothing can strike it: it is under the sand.
static func is_under(f: CrystalFight.Foe) -> bool:
	return f.kind == DELVER and f.act in ["tunnel", "aim"] or Borer.is_under(f)


static func _delve(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.act:
		"rise":
			if f.act_t >= 0.3:
				fight._do(f, "tunnel")
		"tunnel":
			f.prey = 0
			var least := SEES
			for peer: int in people:
				var d := CrystalFight._flat((people[peer] as Vector3) - f.pos).length()
				if d < least:
					least = d
					f.prey = peer
			f.count += delta
			if f.prey == 0 or f.count > PATIENCE:
				f.again = false
				fight.sink(f)
				return true
			var to := CrystalFight._flat((people[f.prey] as Vector3) - f.pos)
			f.wait -= delta
			if to.length() < UNDER and absf((people[f.prey] as Vector3).y - f.pos.y) < 2.2 and f.wait <= 0.0:
				fight._do(f, "aim")
				return true
			if to.length() > 0.1:
				f.face = f.face.slerp(to.normalized(), clampf(delta * 5.0, 0.0, 1.0)).normalized() if f.face.dot(to) > -0.95 * to.length() else to.normalized()
				# (never straight: it winds through the sand)
				var way := to.normalized().rotated(Vector3.UP, sin(f.count * 2.6 + f.id) * 0.55 * clampf(to.length() / 6.0, 0.0, 1.0))
				if not _swim(fight, f, way * minf(CrystalFight.num(DELVER, "speed") * fight.fast * delta, to.length())):
					_swim(fight, f, way.rotated(Vector3.UP, 1.3 * f.spin) * CrystalFight.num(DELVER, "speed") * 0.7 * delta)
		"aim":
			if f.act_t >= CrystalFight.num(DELVER, "aim") / fight.fast:
				fight._do(f, "go")
				fight.events.append(["erupt", f.id, f.pos])
				fight.blast(null, f.pos, BURSTS, CrystalFight.num(DELVER, "hurts"), people, looks, DELVER)
		"go":
			if f.act_t >= CrystalFight.num(DELVER, "go_seconds"):
				f.drawn = 0.0
				fight._do(f, "reel")
		"reel":
			if f.act_t >= CrystalFight.num(DELVER, "open") + f.drawn:
				f.count = 0.0
				f.wait = fight.rng.randf_range(1.5, 3.0) / fight.fast
				fight._do(f, "tunnel")
				_swim(fight, f, f.face.rotated(Vector3.UP, 2.0 * f.spin) * 0.5)
		_:
			return false
	return true


## Through the sand, or not: false.
static func _swim(fight: CrystalFight, f: CrystalFight.Foe, by: Vector3) -> bool:
	var to := f.pos + by
	var y: float = fight.floor_at.call(to, 3) if fight.floor_at.is_valid() else f.pos.y
	if is_nan(y) or absf(y - f.pos.y) > 2.2 or fight.sandy.is_valid() and not bool(fight.sandy.call(Vector3(to.x, y, to.z))) or fight.allowed.is_valid() and not bool(fight.allowed.call(to)):
		return false
	f.pos = Vector3(to.x, y, to.z)
	return true


static func _hunt(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> bool:
	if f.kind == SHIMMER:
		var real := fight.foes.values().any(func(g: CrystalFight.Foe) -> bool: return g.kind == HOUND and g.act != "sink")
		if not real:
			if f.act != "sink":
				f.again = false
				fight.sink(f)
		elif f.act == "melt":
			if f.act_t >= AGAIN and not people.is_empty():
				f.hp = f.full
				f.again = people.has(f.prey)
				if f.again:
					fight._come_closer(f, people[f.prey])
				else:
					fight._do(f, "rise")
			return true
	return false


## A shimmer is struck, or has run through somebody: there is nothing there.
static func melt(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "melt")
	fight.events.append(["melt", f.id, CrystalFight.middle(f)])


## A puff of a palm fan at `at`, blown from `from`. How many it reached.
static func puff(fight: CrystalFight, at: Vector3, from: Vector3) -> int:
	var n := int(Borer.puff(fight, at))
	for f: CrystalFight.Foe in fight.foes.values():
		if f.kind in Borer.KINDS:
			continue
		if CrystalFight.middle(f).distance_to(at) > PUFF + (1.0 if f.kind == DELVER else 0.0) or f.act in ["rise", "sink", "melt"] or CrystalFight.is_great(f.kind):
			continue
		n += 1
		if f.kind == DELVER:
			if is_under(f):
				f.drawn = BARE
				fight.events.append(["bared", f.id, f.pos])
				fight._do(f, "reel")
			continue
		var way := CrystalFight._flat(f.pos - from).normalized()
		for k in 3:
			fight._walk(f, way * PUSHED / 3.0)
		if f.act in ["stalk", "aim", "go"]:
			fight._do(f, "rest")
	return n
