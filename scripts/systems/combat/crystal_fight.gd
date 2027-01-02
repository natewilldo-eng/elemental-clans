class_name CrystalFight
extends RefCounted
## S22-2: the crystal creatures of Lightspire and fighting them: the rules, one step at a time (CombatSync runs them on the host, CombatView
## draws what comes of it). They are dark crystal and nothing else: they shatter. Every one shows what it is about to do ("aim") and then
## does it in a straight line, so that whoever watches can step aside, hold up a shield, or strike first.
##
##   shardling: small and quick, in packs. Circles, draws itself together, leaps.
##   lancer:    tall, armoured in front. Lowers its lance, and charges; whoever steps aside has its back.
##   warden:    (S22-5) broad, behind a wall of crystal that stops everything from in front, until it has struck. A friend has its back.
##   nightglass: the thing in the great spire (NightGlass).
##   boltling:  (S23-3, the Storm Isles) a spark on legs of light: far leaps, at whoever stands highest. A shield in time throws it back.
##   stormwright: (S23-4) the man who built the storm, in his walking machine (GaleWalker).
##   squall:    (S23-3) a small whirlwind that throws people up in the air. Blows go through it while it whirls; it can be struck when it slows.
##   lureling:  (S24-2, the sea round Bellhaven) a fish with a lamp before its jaws: swims at the height of its prey, and snaps.
##   clawback:  (S24-2) a crab on the sea bed, whose shell turns every blow but from behind, or after it has missed. It throws people up.
##
##   salvor, clamp, keg: (S24-3) the Salvor in his iron crab, his grapnels, his powder kegs (Salvor).
##
##   driftling, shearwing: (S25-2) what lives in the ice of Hoarfell (FrostFoes).
##
##   rimewarden, hoargiant: (S25-3) the last keeper of its beacon, and her giant of ice (Rimewarden).
##
##   duskhopper, shardback, cinderling: (S28-2) what hunts in Underhaven (DeepFoes).
##   delver, shimmerhound, shimmer: (S27-2) what lives in the sand of Sandhallow (SandFoes).
##
##   act: rise -> stalk -> aim -> go -> rest or reel (open to any blow) -> stalk ...; "sink": nobody is left to go after
##
## Never after pets, villagers or anybody dazed. Places are blocks in the world, a foe's `pos` is the ground it stands on.

const SHARDLING := "shardling"
const LANCER := "lancer"
const WARDEN := "warden"
const BOLTLING := "boltling"
const SQUALL := "squall"
const LURELING := "lureling"
const CLAWBACK := "clawback"
const KINDS: Array[String] = [SHARDLING, LANCER, WARDEN, NightGlass.KIND, BOLTLING, SQUALL, GaleWalker.KIND, LURELING, CLAWBACK, Salvor.KIND, Salvor.CLAMP, Salvor.KEG, FrostFoes.DRIFTLING, FrostFoes.SHEARWING, Rimewarden.KIND, Rimewarden.GIANT, SandFoes.DELVER, SandFoes.HOUND, SandFoes.SHIMMER, Borer.KIND, Borer.LAMP, Borer.POWDER, DeepFoes.HOPPER, DeepFoes.SHARDBACK, DeepFoes.CINDER, Lampeater.KIND, Lampeater.SUN]
const ACTS: Array[String] = ["rise", "stalk", "aim", "go", "rest", "reel", "sink", "jump", "rain", "drink", "gale", "rod", "whirl", "hook", "swallow", "toss", "lurk", "cut", "hop", "lance", "nova", "surge", "slam", "sweep", "breath", "hurl", "tunnel", "melt", "reach", "throw", "gather", "flash"]
const RISE := 1.1
const SINK := 1.2
## They go after whoever is this near, and give up after so long without anybody.
const SIGHT := 30.0
const LOSE := 6.0
## One that can't get near for this long goes into the ground and comes up closer.
const LOST := 5.0
## So many may be aiming at one player at a time: the others circle and wait.
const AT_ONCE := 2
## While it aims a lancer follows its prey for this part of the time; then its way is set.
const LOCKED := 0.72
## A blow at a lancer's front is worth this much.
const GLANCES := 0.25
## From in front of it: this much (cosine) of straight ahead.
const FRONT := 0.35
## A warden's wall reaches further round.
const WALL := 0.05
## The great spire is fought for in this many waves: its wardens, and the three stages of the Nightglass.
const GREAT_WAVES := 1 + NightGlass.STAGES
## A shield covers this much before its bearer (cosine), a swing reaches this much.
const COVERS := 0.25
const SWEEP := 0.45
const PARRY_HURTS := 2.0
## One that reels feels a blow this much more.
const OPEN := 1.5
const STEP := 1.3
## (S24-3: the iron crab climbs over what comes to its knees.)
const STEP_CRAB := 3.1
const MOST := 14
const ARROW_LIFE := 5.0


class Foe:
	var id := 0
	var kind := SHARDLING
	var pos := Vector3.ZERO
	## The way it looks, along the ground.
	var face := Vector3.FORWARD
	var act := "rise"
	var act_t := 0.0
	var hp := 1.0
	var full := 1.0
	var prey := 0
	var wait := 1.0
	var spin := 1.0
	var alone := 0.0
	## How long it has not got near its prey; and it goes down only to come up again closer.
	var lost := 0.0
	var again := false
	var reached: Dictionary = {}  # whom this leap has reached already
	# (the Nightglass alone)
	var stage := 0
	var last := ""
	var from := Vector3.ZERO
	var mark := Vector3.ZERO
	var count := 0.0
	var poured := 0.0
	var called := false
	# (the Rimewarden and her giant alone)
	var turns := 0
	var slab := -1
	var drawn := 0.0
	var grip := 0.0


## What a player's hands are doing.
class Hands:
	var guard := false
	var guard_t := 0.0
	## What the shield can still take: 1..0. `broken`: it gave way and has to gather light first.
	var power := 1.0
	var broken := false
	## Seconds for which nothing reaches them (a quick step), and until the next one, the next swing, the next arrow.
	var safe := 0.0
	var step_wait := 0.0
	var swing_wait := 0.0
	var bow_wait := 0.0


class Arrow:
	var id := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var damage := 1.0
	var by := 0
	var t := 0.0


## Callable(at: Vector3, how far up or down to look: int) -> float: the height of the ground to stand on there, or NAN.
var floor_at: Callable
## S27-2. Callable(at: Vector3) -> bool: is there loose sand under the ground at `at`? (Delvers swim nowhere else.) Optional.
var sandy: Callable
## Callable(at: Vector3) -> bool: may they go there? (Not where a spire burns.) Optional.
var allowed: Callable
## Callable(from, to) -> Variant: where something solid is in between (Vector3), or null.
var wall: Callable
## Callable(from, to, by) -> bool: an arrow has struck something else that counts (a gloomwisp). Optional.
var other: Callable
var foes: Dictionary = {}    # id -> Foe
var hands: Dictionary = {}   # peer -> Hands
var arrows: Dictionary = {}  # id -> Arrow
## How tough they are (their hp), how fast, and how hard they hit: the world's difficulty.
var tough := 1.0
var fast := 1.0
var hard := 1.0
## How many players it is fought by (the Nightglass is as strong as that asks), and whether they stay though nobody is near.
var crowd := 1
var stay := false
## S25-2: peer -> where their hook holds, for those who hang on a rope.
var ropes: Dictionary = {}
## S25-3, on the top of Hoarfell: peer -> where their hook is, for everybody who has it out; the slabs of ice ({at, how, t}: Rimewarden); the top of the beacon.
var hooks: Dictionary = {}
var slabs: Array[Dictionary] = []
var peak := Vector3.ZERO
## S27-3, in the Sink of Sandhallow (Borer; `peak` is its middle): the columns ({at, down, t}) and where they belong; how loud everybody is, and where they were.
var pillars: Array[Dictionary] = []
var column_at: Array[Vector3] = []
var noise: Dictionary = {}
var heard: Dictionary = {}
## S28-4, in the hall of the six stones (Lampeater; `peak` is its middle): which lamps burn, for how long that has been so, and where their stones stand.
var lamps: Array[bool] = []
var lamp_t: Array[float] = []
var lamp_at: Array[Vector3] = []
## What is coming down: [where, seconds left].
var falling: Array = []
## S28-2: what glows and will burst (DeepFoes): [where, seconds left].
var embers: Array = []
## Blows that landed: [peer, way (Vector3), kind, half hearts].
var hits: Array = []
## What has happened, for whoever draws it: [what, id, where]. rise, aim, go, struck, glance, parry, block, broken, shatter, gone, arrow (it stuck there), missed
var events: Array = []
## [kind, where, by whom] for each that was shattered.
var fallen: Array = []

var _next := 1
var rng := RandomNumberGenerator.new()


static func num(kind: String, key: String) -> float:
	return float((LightWeapons.data().get("foes", {}) as Dictionary).get(kind, {}).get(key, 0.0))


## One that is fought in stages, by everybody together.
static func is_great(kind: String) -> bool:
	return kind == NightGlass.KIND or kind == GaleWalker.KIND or kind == Salvor.KIND or kind == Rimewarden.KIND or kind == Rimewarden.GIANT or kind == Borer.KIND or kind in Lampeater.KINDS


func hands_of(peer: int) -> Hands:
	if not hands.has(peer):
		hands[peer] = Hands.new()
	return hands[peer]


## One comes up out of the ground at `at`. Returns its id, or 0: there are enough.
func rise(kind: String, at: Vector3) -> int:
	if foes.size() >= MOST or not KINDS.has(kind):
		return 0
	var f := Foe.new()
	f.id = _next
	_next += 1
	f.kind = kind
	f.pos = at
	f.full = num(kind, "hp") * tough * (1.0 + 0.6 * (crowd - 1) if is_great(kind) else 1.0)
	f.hp = f.full
	f.spin = 1.0 if f.id % 2 == 0 else -1.0
	f.wait = rng.randf_range(0.3, 1.6)
	foes[f.id] = f
	if not kind in [FrostFoes.DRIFTLING, SandFoes.DELVER, Borer.LAMP, Borer.POWDER]:  # (those do not want to be noticed)
		events.append(["rise", f.id, at])
	return f.id


## One comes up somewhere between `near` and `far` from `at`, if there is room.
func rise_by(kind: String, at: Vector3, near: float, far: float) -> int:
	for k in 10:
		var p := at + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(near, far)
		var y := stands(p)
		if not is_nan(y):
			return rise(kind, Vector3(p.x, y, p.z))
	return 0


## The ground one of them could stand on at `at`, or NAN.
func stands(at: Vector3) -> float:
	if allowed.is_valid() and not bool(allowed.call(at)):
		return NAN
	return floor_at.call(at, 3) if floor_at.is_valid() else at.y


## Something begins to come down on `at`.
func drop(at: Vector3) -> void:
	var y: float = floor_at.call(at, 6) if floor_at.is_valid() else at.y
	var p := at if is_nan(y) else Vector3(at.x, y, at.z)
	falling.append([p, NightGlass.FALL])
	events.append(["mark", 0, p])


func _fall(delta: float, people: Dictionary, looks: Dictionary) -> void:
	for d: Array in falling.duplicate():
		d[1] -= delta
		if d[1] <= 0.0:
			falling.erase(d)
			events.append(["burst", 0, d[0]])
			blast(null, d[0], NightGlass.DROP_RING, num("rain", "hurts"), people, looks)


## Everybody within `reach` of `at` is struck (by `kind`: its push, unless `f` did it by itself), unless they stepped quickly or hold a shield towards it.
func blast(f: Foe, at: Vector3, reach: float, points: float, people: Dictionary, looks: Dictionary, kind := "rain") -> void:
	for peer: int in people:
		var off := _flat((people[peer] as Vector3) - at)
		if off.length() > reach or absf((people[peer] as Vector3).y - at.y) > 3.0:
			continue
		var h := hands_of(peer)
		if h.safe > 0.0:
			continue
		var look := _flat(looks.get(peer, Vector3.FORWARD))
		if h.guard and not h.broken and (f == null or off.length() < 0.8 or look.normalized().dot(-off.normalized()) > COVERS):
			_shield_takes(h, 0.8 if f == null else 1.8)
			events.append(["broken" if h.broken else "block", f.id if f != null else 0, people[peer]])
			continue
		hits.append([peer, off.normalized() if off.length() > 0.1 else Vector3.FORWARD, f.kind if f != null and kind == "rain" else kind, maxi(roundi(points * hard), 1)])


func _shield_takes(h: Hands, times: float) -> void:
	h.power -= LightWeapons.num("shield", "cost") * times
	if h.power <= 0.0:
		h.power = 0.0
		h.broken = true
		h.guard = false


## The middle of `f`, where it is struck.
static func middle(f: Foe) -> Vector3:
	if f.kind == Borer.LAMP:
		return f.pos
	if f.kind == Rimewarden.GIANT and f.act == "reel":  # (it lies there)
		return f.pos + f.face * 1.5 + Vector3(0, 1.4, 0)
	return f.pos + Vector3(0, num(f.kind, "tall"), 0)


## Time goes on. `people`: peer -> where they stand, for those who can be gone after; `looks`: peer -> which way they look.
func step(delta: float, people: Dictionary, looks: Dictionary) -> void:
	for peer: int in hands:
		_rest_hands(hands[peer], delta)
	var aiming := {}
	for f: Foe in foes.values():
		if f.act in ["aim", "go"]:
			aiming[f.prey] = int(aiming.get(f.prey, 0)) + 1
	for f: Foe in foes.values():
		f.act_t += delta
		if f.kind == NightGlass.KIND and f.act in ["stalk", "jump", "rain", "drink"]:
			NightGlass.step(self, f, delta, people, looks)
			continue
		if f.kind == GaleWalker.KIND and f.act in ["stalk", "jump", "gale", "rod"]:
			GaleWalker.step(self, f, delta, people, looks)
			continue
		if f.kind in [Salvor.KIND, Salvor.CLAMP, Salvor.KEG] and Salvor.step(self, f, delta, people, looks):
			continue
		if f.kind in FrostFoes.KINDS and FrostFoes.step(self, f, delta, people, looks):
			continue
		if f.kind in Lampeater.KINDS and Lampeater.step(self, f, delta, people, looks):
			continue
		if f.kind in Borer.KINDS and Borer.step(self, f, delta, people, looks):
			continue
		if f.kind in SandFoes.KINDS and SandFoes.step(self, f, delta, people, looks):
			continue
		if f.kind in [Rimewarden.KIND, Rimewarden.GIANT] and Rimewarden.step(self, f, delta, people, looks):
			continue
		match f.act:
			"rise":
				if f.act_t >= RISE:
					_do(f, "stalk")
			"stalk":
				_stalk(f, delta, people, aiming)
			"aim":
				if people.has(f.prey):
					_dive_after(f, (people[f.prey] as Vector3).y, delta)
				_aim(f, people)
			"go":
				_go(f, delta, people, looks)
			"rest":
				if f.act_t >= num(f.kind, "rest"):
					_wait(f)
			"reel":
				if f.act_t >= num(f.kind, "open"):
					_wait(f)
			"sink":
				if f.act_t >= SINK and f.again and people.has(f.prey):
					_come_closer(f, people[f.prey])
				elif f.act_t >= SINK:
					foes.erase(f.id)
					events.append(["gone", f.id, f.pos])
	_fall(delta, people, looks)
	DeepFoes.step(self, delta, people, looks)
	_fly(delta)


func _rest_hands(h: Hands, delta: float) -> void:
	h.safe = maxf(h.safe - delta, 0.0)
	h.step_wait = maxf(h.step_wait - delta, 0.0)
	h.swing_wait = maxf(h.swing_wait - delta, 0.0)
	h.bow_wait = maxf(h.bow_wait - delta, 0.0)
	h.guard_t += delta
	h.power = minf(h.power + LightWeapons.num("shield", "back") * delta * (0.35 if h.guard else 1.0), 1.0)
	if h.broken and h.power >= LightWeapons.num("shield", "again"):
		h.broken = false


func _do(f: Foe, what: String) -> void:
	f.act = what
	f.act_t = 0.0
	if what in ["aim", "go"]:
		events.append([what, f.id, f.pos])


func _wait(f: Foe) -> void:
	_do(f, "stalk")
	f.wait = rng.randf_range(1.1, 2.5) / fast


## It has nobody left, or its spire burns: back into the ground.
func sink(f: Foe) -> void:
	if f.act != "sink":
		_do(f, "sink")


func _come_closer(f: Foe, prey: Vector3) -> void:
	f.again = false
	for k in 12:
		var at := prey + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * num(f.kind, "ring") * rng.randf_range(0.8, 1.2)
		var y: float = floor_at.call(at, 3) if floor_at.is_valid() and not f.kind in [LURELING, FrostFoes.SHEARWING] else prey.y
		if not is_nan(y) and (not allowed.is_valid() or bool(allowed.call(at))):
			f.pos = Vector3(at.x, y, at.z)
			break
	_do(f, "rise")
	if f.kind != FrostFoes.DRIFTLING:
		events.append(["rise", f.id, f.pos])


func _nearest(f: Foe, people: Dictionary) -> int:
	var best := 0
	var least := SIGHT
	for peer: int in people:
		var d := (people[peer] as Vector3).distance_to(f.pos) - (3.0 if peer == f.prey else 0.0)  # (it does not change its mind at once)
		if f.kind == BOLTLING:
			d -= clampf((people[peer] as Vector3).y - f.pos.y, 0.0, 6.0) * 2.0
		if d < least:
			least = d
			best = peer
	return best


func _stalk(f: Foe, delta: float, people: Dictionary, aiming: Dictionary) -> void:
	f.prey = _nearest(f, people)
	if f.prey == 0:
		f.alone += delta
		if f.alone > LOSE and not stay:
			f.again = false
			sink(f)
		return
	f.alone = 0.0
	var prey: Vector3 = people[f.prey]
	_dive_after(f, prey.y, delta)
	var away := _flat(f.pos - prey)
	var far := away.length()
	var ring := num(f.kind, "ring")
	if far > 0.05:
		f.face = -away / far
	f.wait -= delta
	if f.wait <= 0.0 and far < ring + 2.5 and far > 1.0 and absf(prey.y - f.pos.y) < 4.0 and int(aiming.get(f.prey, 0)) < AT_ONCE:
		aiming[f.prey] = int(aiming.get(f.prey, 0)) + 1
		_do(f, "aim")
		return
	f.lost = f.lost + delta if far > ring + 2.5 or absf(prey.y - f.pos.y) >= 4.0 else 0.0
	if f.lost > LOST:
		f.lost = 0.0
		f.again = true
		sink(f)
		return
	# round its prey, at its own distance
	var to := prey + (away / far if far > 0.05 else Vector3.RIGHT).rotated(Vector3.UP, f.spin * 0.45) * ring
	var way := _flat(to - f.pos)
	for g: Foe in foes.values():  # (and not into one another)
		if g != f and g.act != "sink":
			var off := _flat(f.pos - g.pos)
			if off.length() < 2.0:
				way += (off if off.length() > 0.05 else Vector3(0.1 * f.spin, 0, 0.1)) * 1.5
	if way.length() > 0.3 and not _walk(f, way.normalized() * minf(num(f.kind, "speed") * fast * delta, way.length())):
		f.spin = -f.spin


func _aim(f: Foe, people: Dictionary) -> void:
	if not people.has(f.prey):
		_wait(f)
		return
	var long := num(f.kind, "aim") / fast
	var way := _flat((people[f.prey] as Vector3) - f.pos)
	if way.length() > 0.05 and (f.kind in [SHARDLING, SQUALL] or f.act_t < long * LOCKED):
		f.face = way.normalized()
	if f.act_t >= long:
		f.reached.clear()
		_do(f, "go")


func _go(f: Foe, delta: float, people: Dictionary, looks: Dictionary) -> void:
	var was := f.pos
	var free := _walk(f, f.face * num(f.kind, "go_fast") * fast * delta)
	for peer: int in people:
		if f.reached.has(peer):
			continue
		var at: Vector3 = people[peer]
		var near := Geometry3D.get_closest_point_to_segment(at, was, f.pos)
		if _flat(near - at).length() <= num(f.kind, "reach") and absf(near.y - at.y) < maxf(num(f.kind, "high"), 2.2):
			f.reached[peer] = true
			_reach(f, peer, at, looks.get(peer, Vector3.FORWARD))
			if f.act != "go":
				return
	if not free or f.act_t >= num(f.kind, "go_seconds"):
		_do(f, "reel" if (f.kind in [LANCER, LURELING, CLAWBACK, FrostFoes.DRIFTLING, FrostFoes.SHEARWING, SandFoes.HOUND, DeepFoes.SHARDBACK] or is_great(f.kind)) and f.reached.is_empty() else "rest")  # (one that missed stands there open)


## `f` has got to `peer`, who stands at `at` and looks along `look`.
func _reach(f: Foe, peer: int, at: Vector3, look: Vector3) -> void:
	var h := hands_of(peer)
	if f.kind == SandFoes.SHIMMER:  # (it was never there)
		SandFoes.melt(self, f)
		return
	if h.safe > 0.0:
		f.reached.erase(peer)  # (stepped aside: that counts as a miss)
		return
	var from := _flat(f.pos - at)
	var before := from.length() < 0.2 or _flat(look).normalized().dot(from.normalized()) > COVERS or _flat(look).normalized().dot(-f.face) > 0.6
	if h.guard and not h.broken and before:
		if h.guard_t <= LightWeapons.num("shield", "parry"):
			events.append(["parry", f.id, f.pos])
			_do(f, "reel")
			_walk(f, -f.face * 1.2)
			hurt(f, PARRY_HURTS, peer)
			return
		_shield_takes(h, 1.0 if f.kind in [SHARDLING, LURELING, FrostFoes.DRIFTLING, FrostFoes.SHEARWING, SandFoes.HOUND, DeepFoes.HOPPER, DeepFoes.CINDER] else 1.6 if f.kind == LANCER else 2.2)
		events.append(["broken" if h.broken else "block", f.id, f.pos])
		_do(f, "rest")
		return
	hits.append([peer, f.face, f.kind, maxi(roundi(num(f.kind, "hurts") * hard), 1)])


## `f` takes `points`. Gone at none.
func hurt(f: Foe, points: float, by: int) -> void:
	f.hp -= points
	if f.act in ["drink", "swallow"]:
		f.poured += points
	if f.hp <= 0.01 and foes.has(f.id):
		foes.erase(f.id)
		events.append(["crack" if is_great(f.kind) and f.stage < NightGlass.STAGES - 1 else "shatter", f.id, middle(f)])
		fallen.append([f.kind, f.pos, by])
		DeepFoes.gone(self, f.kind, f.pos)
		if f.kind == Borer.KIND or f.kind in Lampeater.KINDS:  # (without it, what came with it flees)
			for g: Foe in foes.values():
				if g.kind != Borer.LAMP:
					sink(g)


## A blow from `from` lands on `f`. What it is worth: little on a lancer's front, unless it reels.
func _blow(f: Foe, points: float, from: Vector3, by: int, strong: bool) -> void:
	if f.kind == Salvor.KEG:
		Salvor.light_it(f)
		return
	if f.kind == Borer.POWDER:
		Borer.light_it(f)
		return
	if f.kind == SandFoes.SHIMMER:
		SandFoes.melt(self, f)
		return
	var before := _flat(from - f.pos).normalized().dot(f.face)
	var through := 1.0
	match f.kind:
		Salvor.KIND:
			through = 1.0 if Salvor.is_open(f) or f.act == "swallow" and before > 0.2 else Salvor.PLATES
		Salvor.CLAMP:
			through = 1.0 if f.act == "rest" else GLANCES
		LANCER:
			through = GLANCES if f.act != "reel" and before > FRONT else 1.0
		WARDEN:
			through = 0.0 if not f.act in ["reel", "rest"] and before > WALL else 1.0
		DeepFoes.SHARDBACK:
			through = GLANCES if not f.act in ["reel", "rest"] and before > 0.0 else 1.0
		CLAWBACK:
			through = GLANCES if not f.act in ["reel", "rest"] and before > -0.3 else 1.0
		SQUALL:
			through = 1.0 if f.act in ["aim", "rest", "reel"] else GLANCES
		NightGlass.KIND:
			through = 1.0 if NightGlass.is_open(f) else NightGlass.SHELL
		GaleWalker.KIND:
			through = 1.0 if GaleWalker.is_open(f) else GaleWalker.PLATES
		Rimewarden.KIND:
			through = 1.0 if Rimewarden.is_open(f) else Rimewarden.WARDS
		Borer.KIND:
			through = 1.0 if Borer.is_open(f) else Borer.PLATES if f.stage > 0 else 0.0
		Lampeater.KIND, Lampeater.SUN:
			through = 1.0 if Lampeater.is_open(f) else Lampeater.GUARDS
		Rimewarden.GIANT:
			through = 1.0 if Rimewarden.is_open(f) else Rimewarden.ICE
	var glances := through < 1.0
	events.append(["glance" if glances else "struck", f.id, middle(f)])
	hurt(f, points * (through if glances else OPEN if f.act == "reel" else FrostFoes.ASLEEP if f.act == "lurk" else 1.0), by)
	if foes.has(f.id) and not glances and not f.kind in [Salvor.CLAMP, Borer.LAMP] and (f.kind == SHARDLING or not is_great(f.kind) and strong and f.act == "aim"):
		_walk(f, _flat(f.pos - from).normalized() * (1.4 if strong else 0.7))
		if f.act in ["aim", "go", "stalk"]:
			_do(f, "rest")
	elif foes.has(f.id) and f.act in ["lurk", "cut"]:  # (out of the snow, off the rope)
		_do(f, "reel" if f.act == "lurk" else "rest")


# --- What players do --------------------------------------------------------------------------------

## `peer` swings the blade from `eye` along `forward`. Returns how many it struck, or -1: too soon.
func swing(peer: int, eye: Vector3, forward: Vector3, strong: bool) -> int:
	var h := hands_of(peer)
	if h.swing_wait > 0.0:
		return -1
	h.swing_wait = LightWeapons.num("blade", "strong_wait" if strong else "wait")
	h.guard = false
	var reach := LightWeapons.num("blade", "strong_reach" if strong else "reach")
	var near: Array[Foe] = []
	for f: Foe in foes.values():
		var to := middle(f) - eye
		if f.act in ["rise", "sink", "melt"] or SandFoes.is_under(f) or to.length() - num(f.kind, "wide") > reach:
			continue
		if to.length() < 1.2 or to.normalized().dot(forward.normalized()) > SWEEP:
			near.append(f)
	near.sort_custom(func(a: Foe, b: Foe) -> bool: return middle(a).distance_squared_to(eye) < middle(b).distance_squared_to(eye))
	if not strong and near.size() > 2:
		near.resize(2)
	for f: Foe in near:
		if f.kind == Salvor.KEG:
			Salvor.bat(self, f, forward)
			continue
		if f.kind == Borer.POWDER:
			Borer.bat(self, f, forward)
			continue
		_blow(f, LightWeapons.num("blade", "strong" if strong else "quick"), eye, peer, strong)
	return near.size()


## S23-4: the strong swing of a wind blade throws a gust: whatever stands before `eye` is blown back and has to begin again. How many it reached.
func gust(eye: Vector3, forward: Vector3) -> int:
	var n := 0
	for f: Foe in foes.values():
		var to := _flat(middle(f) - eye)
		if f.act in ["rise", "sink", "melt"] or SandFoes.is_under(f) or to.length() > LightWeapons.num("wind", "reach") or to.length() > 1.0 and to.normalized().dot(_flat(forward).normalized()) < 0.35:
			continue
		n += 1
		if f.kind == Salvor.KEG:
			Salvor.bat(self, f, forward)
			continue
		if f.kind == Borer.POWDER:
			Borer.bat(self, f, forward)
			continue
		if is_great(f.kind) or f.kind in [Salvor.CLAMP, Borer.LAMP]:
			continue  # (too heavy)
		for k in 4:
			_walk(f, to.normalized() * LightWeapons.num("wind", "push") / 4.0)
		if f.act in ["stalk", "aim", "go"]:
			_do(f, "rest")
	return n


## `peer` holds up the shield, or lets it sink.
func guard(peer: int, up: bool) -> bool:
	var h := hands_of(peer)
	if up and h.broken:
		return false
	if up and not h.guard:
		h.guard_t = 0.0
	h.guard = up
	return true


## `peer` steps quickly aside.
func sidestep(peer: int) -> bool:
	var h := hands_of(peer)
	if h.step_wait > 0.0:
		return false
	h.step_wait = LightWeapons.num("step", "wait")
	h.safe = LightWeapons.num("step", "safe")
	return true


## `peer` looses an arrow from `eye` along `forward`, the bow drawn `power` (0..1). Returns the arrow, or null: too soon.
func loose(peer: int, eye: Vector3, forward: Vector3, power: float) -> Arrow:
	var h := hands_of(peer)
	if h.bow_wait > 0.0:
		return null
	h.bow_wait = LightWeapons.num("bow", "wait")
	h.guard = false
	var a := Arrow.new()
	a.id = _next
	_next += 1
	a.pos = eye
	a.vel = forward.normalized() * LightWeapons.arrow_speed(power)
	a.damage = LightWeapons.arrow_damage(power)
	a.by = peer
	arrows[a.id] = a
	return a


func _fly(delta: float) -> void:
	for a: Arrow in arrows.values():
		a.t += delta
		var from := a.pos
		a.vel = LightWeapons.fall(a.vel, delta)
		var to := from + a.vel * delta
		var stop: Variant = wall.call(from, to) if wall.is_valid() else null
		if stop is Vector3:
			to = stop
		var struck: Foe = null
		var least := INF
		for f: Foe in foes.values():
			if f.act in ["rise", "sink", "melt"] or SandFoes.is_under(f):
				continue
			var m := middle(f)
			var near := Geometry3D.get_closest_point_to_segment(m, from, to)
			var off := near - m
			if Vector2(off.x, off.z).length() <= num(f.kind, "wide") and absf(off.y) <= num(f.kind, "tall") + 0.15 and near.distance_to(from) < least:
				least = near.distance_to(from)
				struck = f
		a.pos = to
		if struck != null:
			arrows.erase(a.id)
			events.append(["missed", a.id, middle(struck)])  # (it is gone; what it struck is said by the blow)
			_blow(struck, a.damage, from, a.by, false)
		elif other.is_valid() and bool(other.call(from, to, a.by)):
			arrows.erase(a.id)
			events.append(["missed", a.id, to])
		elif stop is Vector3:
			arrows.erase(a.id)
			events.append(["arrow", a.id, to])
		elif a.t > ARROW_LIFE:
			arrows.erase(a.id)
			events.append(["missed", a.id, to])


# --- Getting about ----------------------------------------------------------------------------------

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## `f` goes `by` along the ground, or as near to that as it can. False: something is in the way.
func _walk(f: Foe, by: Vector3) -> bool:
	if f.kind == LURELING or f.kind == FrostFoes.SHEARWING:
		return _swim(f, by)
	for turn: float in [0.0, 0.7, -0.7, 1.4]:
		if turn != 0.0 and f.act == "go":
			break
		var to := f.pos + by.rotated(Vector3.UP, turn * f.spin)
		var y: float = floor_at.call(to, 3) if floor_at.is_valid() else f.pos.y
		if is_nan(y) or y - f.pos.y > (STEP_CRAB if f.kind == Salvor.KIND else STEP) or f.act != "go" and f.pos.y - y > 3.0 or allowed.is_valid() and not bool(allowed.call(to)):
			continue
		f.pos = Vector3(to.x, y, to.z)
		return true
	return false


## `f` swims `by`, or not at all: false.
func _swim(f: Foe, by: Vector3) -> bool:
	for turn: float in [0.0, 0.8, -0.8]:
		if turn != 0.0 and f.act == "go":
			break
		var to := f.pos + by.rotated(Vector3.UP, turn * f.spin)
		if allowed.is_valid() and not bool(allowed.call(to)) or wall.is_valid() and wall.call(f.pos + Vector3(0, 0.6, 0), to + Vector3(0, 0.6, 0) + by.normalized() * 0.5) != null:
			continue
		f.pos = to
		return true
	return false


## It keeps to the height of whoever it is after.
func _dive_after(f: Foe, y: float, delta: float) -> void:
	if f.kind in [LURELING, FrostFoes.SHEARWING] and absf(y - f.pos.y) > 0.15:
		_swim(f, Vector3(0, clampf(y - f.pos.y, -(4.5 if f.kind == LURELING else 7.0) * delta, 4.5 * delta), 0))


# --- For the others ---------------------------------------------------------------------------------

## Where they all are, small enough to send often: [[id, kind, act, how far in it, where, which way, how whole (0..100)], ...]
func state(near: Vector3 = Vector3.INF, reach: float = 0.0) -> Array:
	var out := []
	for f: Foe in foes.values():
		if reach > 0.0 and f.pos.distance_to(near) > reach:
			continue
		out.append([f.id, KINDS.find(f.kind), ACTS.find(f.act), snappedf(f.act_t, 0.01), f.pos, snappedf(atan2(f.face.x, f.face.z), 0.01), ceili(100.0 * f.hp / f.full)])
	return out


## What state() says, checked: id -> {kind, act, t, pos, yaw, whole}; or null.
static func read_state(d: Variant) -> Variant:
	if not d is Array or (d as Array).size() > MOST:
		return null
	var out := {}
	for e: Variant in d:
		if not e is Array or (e as Array).size() != 7 or not (e[0] is int and e[1] is int and e[2] is int and e[3] is float and e[4] is Vector3 and e[5] is float and e[6] is int):
			return null
		if e[1] < 0 or e[1] >= KINDS.size() or e[2] < 0 or e[2] >= ACTS.size() or not is_finite(e[3]) or not (e[4] as Vector3).is_finite() or not is_finite(e[5]):
			return null
		out[e[0]] = {"kind": KINDS[e[1]], "act": ACTS[e[2]], "t": maxf(e[3], 0.0), "pos": e[4], "yaw": e[5], "whole": clampi(e[6], 0, 100) / 100.0}
	return out


## Who comes in wave `k` of the great spire: its wardens first, then the Nightglass, and from the second stage on not alone.
static func great_wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(people, 1, 6) - 1
	if k > 0:
		out.append(NightGlass.KIND)
	for i in [1 + mini(more, 3), 0, 0, 1 + more / 3][clampi(k, 0, 3)]:
		out.append(WARDEN)
	@warning_ignore("integer_division")
	for i in [0, 0, (more + 1) / 2, 0][clampi(k, 0, 3)]:  # (nobody has to look two ways alone)
		out.append(LANCER)
	for i in [3 + more, 0, 0 if more > 0 else 2, 0][clampi(k, 0, 3)]:
		out.append(SHARDLING)
	return out


## Who comes in wave `k` (from 0) of a spire that `people` players are waking: kinds.
static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(people, 1, 6) - 1
	for i in mini(2 + k + more, 9):
		out.append(SHARDLING)
	@warning_ignore("integer_division")
	for i in mini((k + 1) / 2 + more * k / 4, 4):  # none, one, one, two
		out.append(LANCER)
	return out
