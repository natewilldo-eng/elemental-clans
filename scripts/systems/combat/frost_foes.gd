class_name FrostFoes
extends RefCounted
## S25-2: what lives in the ice of Hoarfell, one step at a time, for CrystalFight:
##
##   driftling: a heap of snow like any other ("lurk"), until somebody has walked past it: then it springs at their back. Whoever strikes it first
##              has it at its weakest. When it has bitten it dives into the snow and lies in wait again, somewhere near.
##   shearwing: a bird of ice splinters. It goes for the rope of whoever hangs on a hook ("snip"): strike it, shoot it, or let go and throw anew
##              before it is through. On the ground it swoops.

const DRIFTLING := "driftling"
const SHEARWING := "shearwing"
const KINDS: Array[String] = [DRIFTLING, SHEARWING]
## A driftling springs at whoever is this near and looks away, or this near in any case.
const BEHIND := 6.0
const NEAR := 2.0
## Lying in wait it is struck this much harder, and it gives up after so long without anybody.
const ASLEEP := 2.5
const PATIENCE := 45.0
const LEAVES := 45.0
## A shearwing: how high it circles, and how long it needs for a rope.
const HIGH := 5.5
const SNIPS := 1.7
const SEES := 34.0


static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	return _drift(fight, f, delta, people, looks) if f.kind == DRIFTLING else _shear(fight, f, delta, people)


static func _drift(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.act:
		"rise":
			if f.act_t < CrystalFight.RISE:
				return true
			f.count = 0.0
			f.alone = 0.0
			fight._do(f, "lurk")
			return true
		"lurk":
			f.count += delta
			var nearest := INF
			for peer: int in people:
				var to := f.pos - (people[peer] as Vector3)
				var far := to.length()
				nearest = minf(nearest, far)
				if f.act != "lurk" or absf(to.y) > 3.0:
					continue
				var flat := CrystalFight._flat(to)
				var away := CrystalFight._flat(looks.get(peer, Vector3.FORWARD)).normalized().dot(flat.normalized()) < 0.1
				if far < NEAR or far < BEHIND and away:
					f.prey = peer
					f.face = -flat.normalized() if flat.length() > 0.1 else f.face
					fight.events.append(["spring", f.id, f.pos])
					fight._do(f, "aim")
			if f.act == "lurk" and (nearest > LEAVES or f.count > PATIENCE and nearest > 14.0):
				f.again = false
				fight.sink(f)
			return true
		"rest":
			if f.act_t >= CrystalFight.num(DRIFTLING, "rest") and not f.reached.is_empty():  # (it has bitten: into the snow, and out again elsewhere)
				f.reached.clear()
				f.again = people.has(f.prey)
				fight.sink(f)
				return true
	return false


static func _shear(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> bool:
	match f.act:
		"cut":
			var hook: Variant = fight.ropes.get(f.prey)
			if hook == null or (hook as Vector3).distance_to(f.mark) > 0.6:
				fight._wait(f)  # (they have let go in time)
			elif f.act_t >= SNIPS / fight.fast:
				fight.events.append(["snip", f.prey, f.mark])
				fight.ropes.erase(f.prey)
				fight._do(f, "rest")
			return true
		"stalk":
			var rope := _rope(fight, f)
			if rope != 0:
				f.prey = rope
				f.alone = 0.0
				var hook: Vector3 = fight.ropes[rope]
				var hands: Vector3 = people.get(rope, hook - Vector3(0, 3, 0)) + Vector3(0, 1.3, 0)
				var to := hook.move_toward(hands, 1.6) + CrystalFight._flat(hands - hook).normalized() * 0.4 - Vector3(0, CrystalFight.num(SHEARWING, "tall"), 0)
				_fly(f, to, CrystalFight.num(SHEARWING, "go_fast") * 0.55 * fight.fast * delta)
				if f.pos.distance_to(to) < 0.7:
					f.mark = hook
					fight._do(f, "cut")
					fight.events.append(["cutting", f.id, f.pos])
				return true
			f.prey = fight._nearest(f, people)
			if f.prey == 0:
				f.alone += delta
				if f.alone > CrystalFight.LOSE and not fight.stay:
					fight.sink(f)
				return true
			f.alone = 0.0
			f.wait -= delta
			var prey: Vector3 = people[f.prey]
			f.count += delta * f.spin * 0.7 * fight.fast
			var ring := CrystalFight.num(SHEARWING, "ring")
			_fly(f, prey + Vector3(cos(f.count) * ring, HIGH, sin(f.count) * ring), CrystalFight.num(SHEARWING, "speed") * fight.fast * delta)
			if f.wait <= 0.0 and f.pos.distance_to(prey) < ring + HIGH + 2.0:
				fight._do(f, "aim")
			return true
		"rest", "reel":
			f.pos.y = move_toward(f.pos.y, _floor(fight, f.pos), delta * 5.0)  # (it flutters low, and can be struck)
	return false


static func _floor(fight: CrystalFight, at: Vector3) -> float:
	var y: float = fight.floor_at.call(at, 6) if fight.floor_at.is_valid() else at.y
	return at.y if is_nan(y) else y


## Through the air, straight to `to`: it slips past everything.
static func _fly(f: CrystalFight.Foe, to: Vector3, by: float) -> void:
	var way := to - f.pos
	f.pos = f.pos.move_toward(to, by)
	if CrystalFight._flat(way).length() > 0.1:
		f.face = CrystalFight._flat(way).normalized()


## Whose rope it goes for, or 0.
static func _rope(fight: CrystalFight, f: CrystalFight.Foe) -> int:
	var best := 0
	var least := SEES
	for peer: int in fight.ropes:
		var d := (fight.ropes[peer] as Vector3).distance_to(f.pos)
		if d < least:
			least = d
			best = peer
	return best
