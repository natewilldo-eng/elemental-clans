class_name Borer
extends RefCounted
## S27-3: Madam Gilt and her digging machine, the Borer, in the Sink of Sandhallow: the rules of the fight, one step at a time, for CrystalFight (the machine,
## its lamps and her powder kegs are `foes` of it). All of it is shown before it happens.
##
## Three stages, each a wave of CombatSync (GILT):
##   0  the chase: the machine races round the rim of the bowl and drops kegs behind it. Three lamps are all that can be broken. Now and then it swings round
##      and charges straight through the bowl at somebody, to the other side.
##   1  from below: it dives, and hunts by ear: whoever runs is heard, whoever stands still is not. Where it has heard somebody it bursts up and throws them into the
##      air. If one of the old columns stands there, the column falls on it, and it lies open. When it hears nobody it shakes stones down on everybody.
##   2  the great hole: it turns on its back in the middle and opens its jaws, and the sand of the whole bowl slides down into them. She throws kegs: knock one into
##      the jaws, or blow the sand from its gears with a fan, and it chokes. Now and then it draws in with all its might: hold on with the hook.
##
## Everybody lands softly there (GiltSync). The pull of the sand each peer works out for its own player (pull).

const KIND := "borer"
const LAMP := "borer_lamp"
const POWDER := "powder"
const KINDS: Array[String] = [KIND, LAMP, POWDER]
const WAVES := 3
const LAMPS := 3
## What gets through while it is not open.
const PLATES := 0.35
## How whole it is in each stage, to its hp. (In the first only the lamps count.)
static var TOUGHER: Array[float] = [1.0, 0.8, 1.0]

## The chase: how wide it goes round, how far from everybody it slows down for them, kegs and charges: how often.
const ROUND := 21.0
const WAITS := 30.0
const DROPS_EVERY := 2.3
const CHARGE_EVERY := 8.5
const CHARGE_WIDE := 2.9
## Where its lamps are on it: right, up, ahead.
static var _lamp_at: Array[Vector3] = [Vector3(-1.9, 2.5, 1.1), Vector3(1.9, 2.5, 1.1), Vector3(0, 3.5, -1.7)]

## Kegs: how many at a time, how near somebody they begin to hiss, how long, how far they reach, how long one lies, how fast one goes that was struck.
const KEGS_MOST := 6
const NEAR := 2.4
const HISS := 0.75
const BANG := 3.9
const FUSE := 6.5
const BATTED := 15.0
const FALLS := 16.0

## From below: how loud one must be to be heard (blocks a second), how wide it throws, how near a column must be, how long it bears hearing nobody.
const LOUD := 1.6
const BURSTS := 4.3
const TOPPLES := 3.9
const DEAF := 4.5
## The longer it is after somebody, the faster it digs: by so much a second, and at most so many times as fast.
const GAINS := 0.09
const FASTEST := 1.6
## The columns: how far out they stand, how many, how big their feet are, how high they are, and how long until the sand gives a fallen one up again.
const COLUMNS := 7
const COLUMNS_OUT := 11.5
const FOOT := Vector3(3.4, 1.0, 3.4)
const TALL := 8.0
const GONE := 38.0

## The great hole: how far it draws, where the jaws are, how long each thing takes.
const DRAWS := 19.0
const JAWS := 2.7
const SWALLOW := 8.0
const THROWS_EVERY := 2.5
const GASP := 1.1
const SURGE := 4.2
const HURLS := 1.1
## A keg this near to the jaws chokes it; and so many puffs of the fan, which wear off by so many a second, this near.
const CHOKES := 4.2
const PUFFS := 9.0
const PUFFS_WEAR := 0.8
const PUFF_NEAR := 8.5


static func num(kind: String, key: String) -> float:
	return CrystalFight.num(kind, key)


static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = [KIND]
	if k == 1:
		for i in mini(clampi(people, 1, 6) - 1, 2):
			out.append(SandFoes.DELVER)
	return out


static func is_open(f: CrystalFight.Foe) -> bool:
	return f.act == "reel"


static func is_under(f: CrystalFight.Foe) -> bool:
	return f.kind == KIND and f.stage == 1 and f.act in ["tunnel", "aim"]


# --- Where --------------------------------------------------------------------------------------

## The ground in the middle of the Sink.
static func middle(world_seed: int) -> Vector3:
	var c := Sandhallow.sink(world_seed)
	return Vector3(c.x + 0.5, Sandhallow.SINK_LOW + 1.0, c.y + 0.5)


## Where the foot of each column stands: the middle of its top.
static func columns(world_seed: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c := middle(world_seed)
	for i in COLUMNS:
		var p := Vector2(c.x, c.z) + Vector2.from_angle(TAU * i / COLUMNS + 0.3) * (COLUMNS_OUT + 1.2 * (i % 2))
		out.append(Vector3(p.x, roundi(Sandhallow._sand(world_seed, floori(p.x), floori(p.y))) + 1.0 + FOOT.y, p.y))
	return out


static func lamp_spot(f: CrystalFight.Foe, i: int) -> Vector3:
	var o: Vector3 = _lamp_at[clampi(i, 0, LAMPS - 1)]
	return f.pos + f.face.cross(Vector3.UP) * o.x + Vector3(0, o.y, 0) + f.face * o.z


# --- One step -----------------------------------------------------------------------------------

## It comes for stage `k`.
static func enter(fight: CrystalFight, f: CrystalFight.Foe, k: int) -> void:
	f.stage = clampi(k, 0, WAVES - 1)
	f.full *= TOUGHER[f.stage]
	f.hp = f.full
	f.wait = 2.0
	f.drawn = CHARGE_EVERY
	f.mark = f.pos
	fight.pillars.clear()
	if f.stage > 0:
		for i in COLUMNS:
			fight.pillars.append({"at": fight.column_at[i] if i < fight.column_at.size() else Vector3.INF, "down": false, "t": 0.0})
	if f.stage == 0:
		f.count = atan2(f.pos.z - fight.peak.z, f.pos.x - fight.peak.x)
		for i in LAMPS:
			var id := fight.rise(LAMP, f.pos)
			if id > 0:
				var l: CrystalFight.Foe = fight.foes[id]
				l.slab = i
				l.full *= 1.0 + 0.5 * (fight.crowd - 1)
				l.hp = l.full


static func step(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	match f.kind:
		POWDER:
			_powder(fight, f, delta, people, looks)
			return true
		LAMP:
			return _lamp(fight, f)
	if people.is_empty() and f.stage > 0:
		f.hp = minf(f.hp + f.full * NightGlass.MENDS * delta, f.full)
	match f.stage:
		0:
			return _chase(fight, f, delta, people, looks)
		1:
			return _below(fight, f, delta, people, looks)
	return _hole(fight, f, delta, people, looks)


static func _machine(fight: CrystalFight) -> CrystalFight.Foe:
	for g: CrystalFight.Foe in fight.foes.values():
		if g.kind == KIND and g.act != "sink":
			return g
	return null


static func _lamp(fight: CrystalFight, f: CrystalFight.Foe) -> bool:
	if f.act == "sink":
		return false
	var m := _machine(fight)
	if m == null:
		fight.sink(f)
		return true
	f.pos = lamp_spot(m, f.slab)
	f.face = m.face
	if f.act != "stalk":
		f.act = "stalk"
	return true


static func _nearest(at: Vector3, people: Dictionary, but := 0) -> int:
	var best := 0
	var least := INF
	for peer: int in people:
		var d := CrystalFight._flat((people[peer] as Vector3) - at).length() + (7.0 if peer == but and people.size() > 1 else 0.0)
		if d < least:
			least = d
			best = peer
	return best


static func _ground(fight: CrystalFight, at: Vector3, delta: float, was: float) -> float:
	var y: float = fight.floor_at.call(Vector3(at.x, was, at.z), 5) if fight.floor_at.is_valid() else was
	return was if is_nan(y) else lerpf(was, y, 1.0 - exp(-delta * 9.0))


# --- The chase ---------------------------------------------------------------------------------

static func _chase(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	var lamps := 0
	for g: CrystalFight.Foe in fight.foes.values():
		lamps += int(g.kind == LAMP and g.act != "sink")
	if lamps == 0 and not f.act in ["rise", "sink"]:  # (blind: it dives)
		fight.hurt(f, INF, 0)
		return true
	match f.act:
		"rise":
			if f.act_t >= CrystalFight.RISE:
				fight._do(f, "stalk")
		"stalk":
			var near := _nearest(f.pos, people)
			var far := (people[near] as Vector3).distance_to(f.pos) if near != 0 else INF
			var fast := num(KIND, "speed") * fight.fast * (1.0 + 0.1 * (LAMPS - lamps)) * (0.3 if far > WAITS else 1.0)
			f.count += f.spin * fast * delta / ROUND
			var wide := ROUND + 2.0 * sin(f.count * 3.0)
			var to := fight.peak + Vector3(cos(f.count) * wide, 0, sin(f.count) * wide)
			var way := CrystalFight._flat(to - f.pos)
			if way.length() > 0.01:
				f.face = f.face.slerp(way.normalized(), clampf(delta * 5.0, 0.0, 1.0)).normalized() if f.face.dot(way.normalized()) > -0.95 else way.normalized()
			f.pos += way.limit_length(maxf(fast * 1.5 * delta, 0.01))
			f.pos.y = _ground(fight, f.pos, delta, f.pos.y)
			_rams(fight, f, people, looks)
			f.wait -= delta
			if f.wait <= 0.0 and far < WAITS:
				f.wait = DROPS_EVERY / fight.fast * fight.rng.randf_range(0.7, 1.3)
				drop_keg(fight, f.pos - f.face * 3.6 + Vector3(0, 0.6, 0), -f.face * 2.0 + Vector3(0, 2.0, 0))
			f.drawn -= delta
			if f.drawn <= 0.0 and near != 0 and far < WAITS:
				f.prey = _nearest(f.pos, people, f.prey)
				f.reached.clear()
				fight._do(f, "aim")
		"aim":
			if people.has(f.prey) and f.act_t < num(KIND, "aim") / fight.fast * CrystalFight.LOCKED:
				var way := CrystalFight._flat((people[f.prey] as Vector3) - f.pos)
				if way.length() > 0.1:
					f.face = way.normalized()
			if f.act_t >= num(KIND, "aim") / fight.fast:
				f.reached.clear()
				fight._do(f, "go")
		"go":
			f.pos += f.face * num(KIND, "go_fast") * fight.fast * delta
			f.pos.y = _ground(fight, f.pos, delta, f.pos.y)
			_rams(fight, f, people, looks)
			var off := CrystalFight._flat(f.pos - fight.peak)
			if off.length() > ROUND and off.dot(f.face) > 0.0 or f.act_t > num(KIND, "go_seconds"):
				f.count = atan2(off.z, off.x)
				f.spin = 1.0 if fight.rng.randf() < 0.5 else -1.0
				fight._do(f, "rest")
		"rest":
			if f.act_t >= num(KIND, "rest"):
				f.drawn = CHARGE_EVERY / fight.fast * fight.rng.randf_range(0.7, 1.3)
				f.reached.clear()
				fight._do(f, "stalk")
		_:
			return false
	return true


## Whoever is in its way.
static func _rams(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	for peer: int in people:
		var off := (people[peer] as Vector3) - f.pos
		if CrystalFight._flat(off).length() > CHARGE_WIDE:
			if CrystalFight._flat(off).length() > CHARGE_WIDE * 2.0:
				f.reached.erase(peer)
			continue
		var h := fight.hands_of(peer)
		if f.reached.has(peer) or absf(off.y) > 3.2 or h.safe > 0.0:
			continue
		f.reached[peer] = true
		var way := (f.face + CrystalFight._flat(off).normalized() * 0.7).normalized()
		if Salvor._holds(fight, peer, -off, looks):
			fight._shield_takes(h, 2.0)
			fight.events.append(["broken" if h.broken else "block", f.id, people[peer]])
			fight.hits.append([peer, way, "shoved", 0])
			continue
		fight.hits.append([peer, way, KIND, maxi(roundi(num(KIND, "hurts") * fight.hard), 1)])


# --- Kegs --------------------------------------------------------------------------------------

## A keg that flies off from `at`. Its id, or 0: there are enough.
static func drop_keg(fight: CrystalFight, at: Vector3, goes: Vector3) -> int:
	if fight.foes.values().filter(func(g: CrystalFight.Foe) -> bool: return g.kind == POWDER).size() >= KEGS_MOST:
		return 0
	var id := fight.rise(POWDER, at)
	if id > 0:
		var f: CrystalFight.Foe = fight.foes[id]
		f.act = "stalk"
		f.from = goes
	return id


static func bat(fight: CrystalFight, f: CrystalFight.Foe, forward: Vector3) -> void:
	if f.act == "sink":
		return
	f.turns = 1
	f.from = (CrystalFight._flat(forward).normalized() + Vector3(0, 0.32, 0)) * BATTED
	f.act = "stalk"
	f.act_t = 0.0
	fight.events.append(["batted", f.id, f.pos])


static func light_it(f: CrystalFight.Foe) -> void:
	if f.act != "sink":
		f.act = "aim"
		f.act_t = HISS * 9.0


static func _powder(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> void:
	f.alone += delta
	var m := _machine(fight)
	match f.act:
		"sink":
			if f.act_t >= CrystalFight.SINK:
				fight.foes.erase(f.id)
				fight.events.append(["gone", f.id, f.pos])
			return
		"aim":
			if f.act_t >= HISS / fight.fast:
				_bang(fight, f, people, looks)
			return
	if m == null:
		fight.sink(f)
		return
	if f.from != Vector3.ZERO:  # it flies, and then rolls a little
		f.from.y -= FALLS * delta
		var to := f.pos + f.from * delta
		var y: float = fight.floor_at.call(to, 3) if fight.floor_at.is_valid() else 0.0
		if f.turns == 1 and CrystalFight._flat(to - m.pos).length() < num(KIND, "wide") + 1.0 and absf(to.y - m.pos.y) < 5.0 and not is_under(m):
			f.pos = to
			_bang(fight, f, people, looks)
			return
		if not is_nan(y) and to.y <= y + 0.1:
			to.y = y
			f.from = CrystalFight._flat(f.from).move_toward(Vector3.ZERO, 12.0 * delta)
			if f.from.length() < 1.5:
				f.from = Vector3.ZERO
		elif to.y < fight.peak.y - 6.0:
			f.from = Vector3.ZERO
		f.pos = to
		return
	if f.alone > FUSE or f.turns == 1 or people.values().any(func(at: Vector3) -> bool: return at.distance_to(f.pos) < NEAR):
		fight._do(f, "aim")


static func _bang(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary, looks: Dictionary) -> void:
	var at := f.pos + Vector3(0, 0.5, 0)
	fight.foes.erase(f.id)
	fight.events.append(["keg", f.id, at])
	Salvor.shock(fight, null, at, BANG, num(POWDER, "hurts"), people, looks, POWDER)
	for g: CrystalFight.Foe in fight.foes.values():
		if g.act in ["sink", "rise"]:
			continue
		var far := CrystalFight.middle(g).distance_to(at)
		if g.kind == POWDER and far < BANG:
			light_it(g)
		elif g.kind == KIND and g.stage == 2 and CrystalFight._flat(g.pos - at).length() < CHOKES:
			choke(fight, g, 0.0)
			fight.hurt(g, num(POWDER, "breaks") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1)), 0)
		elif g.kind == LAMP and far < BANG + 1.0:
			fight.events.append(["struck", g.id, CrystalFight.middle(g)])
			fight.hurt(g, num(POWDER, "breaks") * 0.6 * fight.tough, 0)


# --- From below --------------------------------------------------------------------------------

## How loud everybody is, from how they move.
static func listen(fight: CrystalFight, delta: float, people: Dictionary) -> void:
	for peer: int in fight.noise.keys():
		if not people.has(peer):
			fight.noise.erase(peer)
			fight.heard.erase(peer)
	for peer: int in people:
		var was: Vector3 = fight.heard.get(peer, people[peer])
		var fast := ((people[peer] as Vector3) - was).length() / maxf(delta, 0.001)
		var now := float(fight.noise.get(peer, 0.0))
		fight.noise[peer] = lerpf(now, minf(fast, 12.0), 1.0 - exp(-delta * (6.0 if fast > now else 3.0)))
		fight.heard[peer] = people[peer]


static func _loudest(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> int:
	var best := 0
	var most := LOUD
	for peer: int in people:
		var far := CrystalFight._flat((people[peer] as Vector3) - f.pos).length()
		var loud := float(fight.noise.get(peer, 0.0))
		if loud > LOUD and far < 34.0 and loud + (1.5 if peer == f.prey else 0.0) - far * 0.06 > most - far * 0.06:
			most = loud + (1.5 if peer == f.prey else 0.0)
			best = peer
	return best


static func _below(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, _looks: Dictionary) -> bool:
	listen(fight, delta, people)
	_tend(fight, delta)
	match f.act:
		"rise", "stalk":
			f.wait = 1.2
			f.poured = 0.0
			f.drawn = 0.0
			fight._do(f, "tunnel")
		"tunnel":
			f.prey = _loudest(fight, f, people)
			f.wait -= delta
			f.drawn += delta
			if f.prey != 0:
				f.mark = people[f.prey]
				f.poured = 0.0
			else:
				f.poured += delta
			var way := CrystalFight._flat(f.mark - f.pos)
			if way.length() > 0.2:
				f.face = way.normalized()
				_dig(fight, f, f.face * minf(num(KIND, "digs") * fight.fast * minf(1.0 + GAINS * f.drawn, FASTEST) * delta, way.length()), delta)
			if f.wait <= 0.0 and way.length() < 1.4 and f.prey != 0:
				fight._do(f, "aim")
			elif f.poured > DEAF and not people.is_empty():
				f.poured = 0.0
				fight.events.append(["shakes", f.id, f.pos])
				for peer: int in people:
					fight.drop(people[peer])
			elif way.length() < 1.0 and f.prey == 0:  # (it noses about)
				f.mark = fight.peak + Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU) * fight.rng.randf_range(2.0, 12.0)
		"aim":
			if f.act_t >= num(KIND, "burst") / fight.fast:
				fight._do(f, "go")
				fight.events.append(["bursts", f.id, f.pos])
				fight.blast(null, f.pos, BURSTS, num("thrown", "hurts"), people, {}, "thrown")
				var i := column_by(fight, f.pos, TOPPLES)
				f.called = i >= 0
				if i >= 0:
					fight.pillars[i].down = true
					fight.pillars[i].t = GONE
					fight.events.append(["topples", f.id, fight.pillars[i].at])
		"go":
			if f.act_t >= 0.6:
				if f.called:
					f.called = false
					fight.hurt(f, num(KIND, "column") * fight.tough * (1.0 + 0.6 * (fight.crowd - 1)), 0)
					if fight.foes.has(f.id):
						fight._do(f, "reel")
				else:
					fight._do(f, "rest")
		_:
			return false
	return true


static func _dig(fight: CrystalFight, f: CrystalFight.Foe, by: Vector3, delta: float) -> void:
	var to := f.pos + by
	if CrystalFight._flat(to - fight.peak).length() < Sandhallow.SINK_CLEAR:
		f.pos = Vector3(to.x, _ground(fight, to, delta, f.pos.y), to.z)


static func _tend(fight: CrystalFight, delta: float) -> void:
	var whole := 0
	for p: Dictionary in fight.pillars:
		whole += int(not p.down)
	for p: Dictionary in fight.pillars:
		if p.down:
			p.t -= delta * (3.0 if whole < 2 else 1.0)
			if p.t <= 0.0:
				p.down = false


## The column whose foot is within `reach` of `at`, or -1.
static func column_by(fight: CrystalFight, at: Vector3, reach: float) -> int:
	var best := -1
	var least := reach
	for i in fight.pillars.size():
		var d := CrystalFight._flat((fight.pillars[i].at as Vector3) - at).length()
		if not fight.pillars[i].down and d < least:
			least = d
			best = i
	return best


# --- The great hole ----------------------------------------------------------------------------

static func _hole(fight: CrystalFight, f: CrystalFight.Foe, delta: float, people: Dictionary, looks: Dictionary) -> bool:
	f.pos = f.pos.move_toward(fight.peak, 12.0 * delta)
	f.grip = maxf(f.grip - PUFFS_WEAR * delta, 0.0)
	f.alone += delta
	if f.act in ["swallow", "surge", "stalk"]:
		_bites(fight, f, people)
	match f.act:
		"stalk":
			f.wait -= delta
			if f.wait <= 0.0 and not people.is_empty():
				if f.last == "swallow":  # (between two times with kegs: mostly the other of the two, not always)
					f.called = not f.called if fight.rng.randf() < 0.7 else f.called
					f.last = "surge" if f.called else "hurl"
				else:
					f.last = "swallow"
				f.drawn = 0.8
				f.grip = 0.0
				fight._do(f, f.last)
				fight.events.append(["sucks" if f.last == "swallow" else "gasps" if f.last == "surge" else "shakes", f.id, f.pos])
				if f.last == "hurl":
					for peer: int in people:
						fight.drop(people[peer])
		"swallow":
			f.drawn -= delta
			if f.drawn <= 0.0 and not people.is_empty():
				f.drawn = THROWS_EVERY / fight.fast
				f.prey = people.keys()[fight.rng.randi() % people.size()]
				_throw(fight, f, people[f.prey])
			if f.act_t >= SWALLOW:
				_pause(fight, f)
		"surge":
			if f.act_t >= SURGE:
				_pause(fight, f)
		"hurl":
			if f.act_t >= HURLS:
				_pause(fight, f)
		_:
			return false
	return true


static func _pause(fight: CrystalFight, f: CrystalFight.Foe) -> void:
	fight._do(f, "stalk")
	f.wait = fight.rng.randf_range(0.5, 1.2) / fight.fast


## A keg in a high arc, to about where somebody is.
static func _throw(fight: CrystalFight, f: CrystalFight.Foe, at: Vector3) -> void:
	var from := f.pos + Vector3(0, 5.0, 0)
	var to := at + Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU) * 2.9
	const UP := 9.0
	var down := maxf(from.y - to.y, -2.0)
	var t := (UP + sqrt(maxf(UP * UP + 2.0 * FALLS * down, 1.0))) / FALLS
	if drop_keg(fight, from, CrystalFight._flat(to - from) / t + Vector3(0, UP, 0)) > 0:
		fight.events.append(["toss", f.id, from])


static func _bites(fight: CrystalFight, f: CrystalFight.Foe, people: Dictionary) -> void:
	for peer: int in people:
		var off := (people[peer] as Vector3) - f.pos
		if CrystalFight._flat(off).length() > JAWS or absf(off.y) > 3.5 or float(f.reached.get(peer, -9.0)) > f.alone - 1.2:
			continue
		f.reached[peer] = f.alone
		fight.events.append(["bites", f.id, people[peer]])
		var way := CrystalFight._flat(off).normalized() if CrystalFight._flat(off).length() > 0.1 else Vector3.FORWARD.rotated(Vector3.UP, fight.rng.randf() * TAU)
		fight.hits.append([peer, way, "maw", maxi(roundi(num("maw", "hurts") * fight.hard), 1)])


## Something is stuck in its jaws: it lies open, `less` seconds shorter than it might.
static func choke(fight: CrystalFight, f: CrystalFight.Foe, less: float) -> void:
	if f.act == "reel" or f.act == "sink":
		return
	f.grip = 0.0
	fight._do(f, "reel")
	f.act_t = less
	fight.events.append(["chokes", f.id, f.pos + Vector3(0, 2.0, 0)])


## A puff of a fan at `at`. True: it blew on its gears.
static func puff(fight: CrystalFight, at: Vector3) -> bool:
	var f := _machine(fight)
	if f == null or f.stage != 2 or not f.act in ["swallow", "surge", "stalk"] or CrystalFight._flat(f.pos - at).length() > PUFF_NEAR:
		return false
	f.grip += 1.0
	fight.events.append(["gears", f.id, f.pos + Vector3(0, 1.5, 0)])
	if f.grip >= PUFFS:
		choke(fight, f, 2.0)
	return true


# --- What every peer works out for itself ------------------------------------------------------

## How the sliding sand draws somebody at `at`, in act `act` for `t` seconds, towards `to`, the ground in the middle.
static func pull(to: Vector3, act: String, t: float, at: Vector3) -> Vector3:
	var off := CrystalFight._flat(to - at)
	var far := off.length()
	if not act in ["swallow", "surge"] or far > DRAWS or far < 0.4 or at.y > to.y + 9.0 or act == "surge" and t < GASP:
		return Vector3.ZERO
	var way := off / far
	if act == "surge":
		return way * 7.4 + way.cross(Vector3.UP) * 1.5
	return way * lerpf(4.0, 2.2, far / DRAWS) + way.cross(Vector3.UP) * 1.3


## Where a hook thrown from `eye` along `way` meets the column whose foot is at `top`: how far, or INF.
static func meets(top: Vector3, eye: Vector3, way: Vector3) -> float:
	var hit: Variant = AABB(top + Vector3(-0.75, -0.2, -0.75), Vector3(1.5, TALL, 1.5)).intersects_ray(eye, way)
	return eye.distance_to(hit) if hit is Vector3 else INF
