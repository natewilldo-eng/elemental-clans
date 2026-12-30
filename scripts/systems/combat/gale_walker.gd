class_name GaleWalker
extends RefCounted
## S23-4: the Stormwright on the Eye of the Storm Isles, in the walking machine he built: the second half of the last fight up there. The rules
## of what it does, one step at a time, for CrystalFight (which it is one of the `foes` of). Three stages; each ends when a part of it gives
## way, and the next begins harder. It is the machine that breaks: he himself is never hurt, and runs. All of it is shown beforehand:
##
##   charge:  a line on the ground, then it comes along it. If it reaches nobody it reels: wide open.
##   jump:    a ring on the ground, then it stamps down there.
##   gale:    its great fan turns: everybody near is blown away, unless they hold a shield (or are far off).
##   rod:     it holds its rod up for the lightning. Lightning that strikes beside it (it strikes where players stand: StormSync) goes
##            through the machine, and it reels for long. Else it lets go what it has gathered, all round it.
##
## Its plates turn nearly every blow while it stands firm; it is open while it rests or reels. Once in each stage it calls the storm's creatures.

const KIND := "stormwright"
const STAGES := 3
const PLATES := 0.15
## The fan: how long it winds up, and how far it blows.
const WINDS_UP := 1.2
const BLOWS := 15.0
## The rod: held up for so long; lightning this near goes into it; and what it lets go reaches this far.
const HELD_UP := 6.0
const DRAWS := 5.0
const PULSE := 11.0
const CALLS_AT := 0.55


static func num(key: String) -> float:
	return CrystalFight.num(KIND, key)


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act in ["rest", "reel"]


## What CrystalFight does not do for it: stalk, jump, gale, rod.
static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> void:
	if people.is_empty():
		f.hp = minf(f.hp + f.full * NightGlass.MENDS * delta, f.full)
	match f.act:
		"stalk":
			_stalk(fight, f, delta, people)
		"jump":
			NightGlass._jump(fight, f, people, looks)
		"gale":
			if f.act_t >= WINDS_UP / NightGlass.pace(fight, f):
				fight.events.append(["blow", f.id, f.pos])
				fight.blast(f, f.pos, BLOWS, num("gale_hurts"), people, looks, "gale")
				fight._do(f, "rest")
		"rod":
			if f.act_t >= HELD_UP:
				fight.events.append(["pulse", f.id, f.pos])
				fight.blast(f, f.pos, PULSE, num("pulse_hurts"), people, looks)
				_wait(fight, f)


## Lightning has struck at `at`. True if it went through the machine.
static func struck(fight: CrystalFight, f: CrystalFight.Foe, at: Vector3) -> bool:
	if f.kind != KIND or f.act != "rod" or CrystalFight._flat(f.pos - at).length() > DRAWS:
		return false
	fight.events.append(["spill", f.id, CrystalFight.middle(f)])
	fight._do(f, "reel")
	fight.hurt(f, num("lightning") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1)), 0)
	return true


static func _wait(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "stalk")
	f.wait = fight.rng.randf_range(0.6, 1.4) / NightGlass.pace(fight, f)


static func _stalk(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary) -> void:
	f.prey = NightGlass._nearest(f, people)
	if f.prey == 0:
		return
	if not f.called and f.hp < f.full * CALLS_AT:
		f.called = true
		fight.events.append(["call", f.id, f.pos])
		for i in 1 + f.stage + mini(fight.crowd - 1, 3):
			fight.rise_by(CrystalFight.SQUALL if i % 3 == 1 else CrystalFight.BOLTLING, f.pos, 3.0, 7.0)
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
	if way.length() > 0.3 and not fight._walk(f, way.normalized() * minf(num("speed") * NightGlass.pace(fight, f) * delta, way.length())):
		f.spin = -f.spin


## What next? Never the same twice running, if there is anything else.
static func _choose(fight: CrystalFight, f: CrystalFight.Foe, prey: Vector3, far: float) -> void:
	var can: Array[String] = []
	var there := fight.stands(prey)
	if not is_nan(there):
		can.append("jump")
		if far < num("go_fast") * num("go_seconds") - 2.0 and absf(there - f.pos.y) < 3.0:
			can.append("aim")
	if far < BLOWS - 2.0:
		can.append("gale")
	if f.stage >= 1 or can.is_empty():
		can.append("rod")
	if can.size() > 1:
		can.erase(f.last)
	NightGlass.begin(fight, f, can[fight.rng.randi() % can.size()], Vector3(prey.x, there, prey.z) if not is_nan(there) else prey)


## Who comes in stage `k` (from 0) with him, for so many players.
static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = [KIND]
	for i in [0, mini(people - 1, 3), mini(people - 1, 2)][clampi(k, 0, 2)]:
		out.append(CrystalFight.BOLTLING)
	if k == 2 and people > 2:
		out.append(CrystalFight.SQUALL)
	return out
