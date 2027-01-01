extends "res://tests/base_test.gd"
## S22-2: the crystal creatures and the weapons of light: the rules (CrystalFight, LightWeapons).

const DT := 0.05
const SHARDLING := CrystalFight.SHARDLING
const LANCER := CrystalFight.LANCER


func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 5
	f.floor_at = func(_at: Vector3, _r: int) -> float: return 0.0
	return f


## One of them up and about, `far` ahead (-Z) of somebody at the origin.
func _one(f: CrystalFight, kind: String, far: float) -> CrystalFight.Foe:
	var foe: CrystalFight.Foe = f.foes[f.rise(kind, Vector3(0, 0, -far))]
	foe.act = "stalk"
	foe.face = Vector3.BACK
	foe.prey = 1
	return foe


func _run(f: CrystalFight, seconds: float, until: Callable = Callable(), people: Dictionary = {1: Vector3.ZERO}) -> float:
	var t := 0.0
	while t < seconds:
		f.step(DT, people, {1: Vector3.FORWARD, 2: Vector3.FORWARD})
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _heard(f: CrystalFight, what: String) -> bool:
	return f.events.any(func(e: Array) -> bool: return e[0] == what)


func test_each_shows_what_is_coming_before_it_strikes() -> void:
	for kind: String in CrystalFight.KINDS:
		if kind in [GaleWalker.KIND, Salvor.KIND, Salvor.CLAMP, Salvor.KEG, Rimewarden.KIND, Rimewarden.GIANT, SandFoes.SHIMMER, Borer.KIND, Borer.LAMP, Borer.POWDER]:
			continue  # (they warn of each thing in their own way: test_wright.gd, test_salvor.gd; and a false hound never strikes: test_sand_trials.gd)
		var f := _fight()
		f.rise(kind, Vector3(0, 0, -9) if kind != FrostFoes.DRIFTLING else Vector3(0, 0, 5))  # (that one waits behind one's back: S25-2)
		_run(f, 25.0, func() -> bool: return _heard(f, "aim"))
		assert_true(_heard(f, "aim"), kind)
		assert_eq(f.hits.size(), 0, "nothing without a warning")
		var t := _run(f, 10.0, func() -> bool: return not f.hits.is_empty())
		assert_eq(f.hits.size(), 1, "%s: whoever stands still is struck" % kind)
		assert_true(t >= CrystalFight.num(kind, "aim") - DT, kind)
		assert_eq([f.hits[0][0], f.hits[0][2], f.hits[0][3]], [1, kind, int(CrystalFight.num(kind, "hurts"))])


func test_a_quick_step_and_a_lancer_that_misses_is_open() -> void:
	var f := _fight()
	var foe := _one(f, LANCER, 7.0)
	foe.act = "aim"
	foe.act_t = 2.0
	assert_true(f.sidestep(1))
	assert_false(f.sidestep(1), "not again at once")
	f.hands[1].safe = 5.0
	_run(f, 3.0, func() -> bool: return foe.act == "reel")
	assert_eq([foe.act, f.hits.size()], ["reel", 0])
	var hp := foe.hp
	f.swing(1, foe.pos + foe.face * 2.0 + Vector3(0, 1.6, 0), -foe.face, false)
	assert_near(foe.hp, hp - 3.0, 0.01, "then its front is open too")


func test_a_lancer_is_armoured_in_front() -> void:
	var f := _fight()
	var foe := _one(f, LANCER, 3.0)
	f.swing(1, Vector3(0, 1.6, 0), Vector3.FORWARD, false)
	assert_near(foe.hp, foe.full - 0.5, 0.01)
	assert_true(_heard(f, "glance"))
	f.swing(2, Vector3(0, 1.6, -6), Vector3.BACK, false)
	assert_near(foe.hp, foe.full - 2.5, 0.01, "from behind it counts in full")
	assert_eq(f.swing(2, Vector3(0, 1.6, -6), Vector3.BACK, false), -1, "one swing at a time")


func test_the_shield() -> void:
	var f := _fight()
	var foe := _one(f, SHARDLING, 3.0)
	f.guard(1, true)
	f.hands[1].guard_t = 1.0
	foe.act = "go"
	_run(f, 1.0, func() -> bool: return foe.act == "rest")
	assert_eq([f.hits.size(), _heard(f, "block")], [0, true])
	assert_true(f.hands[1].power < 0.75)
	# put up just in time it throws the blow back
	foe.pos = Vector3(0, 0, -1.6)
	foe.face = Vector3.BACK
	foe.act = "go"
	foe.act_t = 0.0
	foe.reached.clear()
	f.guard(1, false)
	f.guard(1, true)
	_run(f, 0.2, func() -> bool: return foe.act == "reel")
	assert_eq([foe.act, foe.hp], ["reel", foe.full - CrystalFight.PARRY_HURTS])
	# not from behind
	foe.pos = Vector3(0, 0, 1.6)
	foe.face = Vector3.FORWARD
	foe.act = "go"
	foe.act_t = 0.0
	foe.reached.clear()
	_run(f, 0.4)
	assert_eq(f.hits.size(), 1)


func test_a_shield_gives_way_and_comes_back() -> void:
	var f := _fight()
	var h := f.hands_of(1)
	f.guard(1, true)
	h.guard_t = 1.0
	h.power = 0.1
	var foe := _one(f, SHARDLING, 1.5)
	foe.act = "go"
	_run(f, 0.3, func() -> bool: return h.broken)
	assert_true(h.broken and not h.guard and _heard(f, "broken"))
	assert_false(f.guard(1, true))
	f.foes.clear()
	_run(f, 3.0)
	assert_true(f.guard(1, true))


func test_quick_and_strong_swings() -> void:
	var f := _fight()
	for i in 4:
		var foe := _one(f, SHARDLING, 2.0)
		foe.pos.x = i * 0.6 - 0.9
	_one(f, SHARDLING, -2.5)  # (behind)
	_one(f, SHARDLING, 7.0)  # (too far)
	assert_eq(f.swing(1, Vector3(0, 1.6, 0), Vector3.FORWARD, false), 2)
	_run(f, 0.4, Callable(), {})
	assert_eq(f.swing(1, Vector3(0, 1.6, 0), Vector3(0, -0.2, -1), true), 4, "a strong one sweeps through all of them")
	assert_eq(f.fallen.size(), 4)
	assert_eq(f.foes.size(), 2)


func test_arrows() -> void:
	assert_eq([LightWeapons.drawn(0.0), LightWeapons.drawn(9.0)], [0.0, 1.0])
	assert_true(LightWeapons.arrow_speed(1.0) > LightWeapons.arrow_speed(0.3) and LightWeapons.arrow_damage(1.0) > LightWeapons.arrow_damage(0.3))
	var f := _fight()
	f.wall = func(_a: Vector3, b: Vector3) -> Variant: return Vector3(b.x, 0.0, b.z) if b.y < 0.0 else null
	var foe := _one(f, SHARDLING, 16.0)
	foe.wait = 99.0
	foe.act = "rest"
	var a := f.loose(1, Vector3(0, 1.6, 0), Vector3.FORWARD, 1.0)
	assert_true(a != null and f.loose(1, Vector3.ZERO, Vector3.FORWARD, 1.0) == null)
	_run(f, 0.6)
	assert_near(foe.hp, foe.full - LightWeapons.arrow_damage(1.0), 0.01, "fully drawn it flies nearly straight")
	assert_true(f.arrows.is_empty())
	f.foes.clear()
	f.events.clear()
	f.loose(1, Vector3(0, 1.6, 0), Vector3.FORWARD, 0.1)
	_run(f, 3.0)
	assert_true(_heard(f, "arrow"), "it sticks where it lands")


func test_they_wait_their_turn_and_give_up() -> void:
	var f := _fight()
	for i in 8:
		var foe := _one(f, SHARDLING, 5.0)
		foe.pos = Vector3(5, 0, 0).rotated(Vector3.UP, i * 0.8)
	var most := 0
	for k in 400:
		f.step(DT, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
		most = maxi(most, f.foes.values().filter(func(e: CrystalFight.Foe) -> bool: return e.act in ["aim", "go"]).size())
	assert_eq(most, CrystalFight.AT_ONCE)
	_run(f, 12.0, Callable(), {})
	assert_true(f.foes.is_empty(), "nobody is there: they sink back")
	for i in 30:
		f.rise(SHARDLING, Vector3(i, 0, 0))
	assert_eq(f.foes.size(), CrystalFight.MOST)


func test_they_keep_out_of_the_light_and_off_walls() -> void:
	var f := _fight()
	f.allowed = func(at: Vector3) -> bool: return at.z < -3.0
	f.floor_at = func(at: Vector3, _r: int) -> float: return 5.0 if at.x > 6.0 else 0.0
	for i in 4:
		_one(f, CrystalFight.KINDS[i % 2], 6.0).pos.x = i
	for k in 500:
		f.step(DT, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
		for foe: CrystalFight.Foe in f.foes.values():
			assert_true(foe.pos.z < -3.0 and foe.pos.y == 0.0)
	assert_eq(f.hits.size(), 0)


func test_one_that_cannot_get_near_comes_up_closer() -> void:
	var f := _fight()
	f.floor_at = func(at: Vector3, _r: int) -> float: return 9.0 if absf(at.z + 14.0) < 1.0 else 0.0  # (a wall across the land)
	var foe := _one(f, LANCER, 20.0)
	foe.hp = 5.0
	_run(f, 12.0, func() -> bool: return foe.pos.z > -13.0)
	assert_true(foe.pos.z > -13.0 and f.foes.has(foe.id) and foe.hp == 5.0, str(foe.pos))
	_run(f, 12.0, func() -> bool: return not f.hits.is_empty())
	assert_eq(f.hits.size(), 1)


func test_armour_and_waves() -> void:
	var kept := 0.0
	var all := 0
	for i in 4:
		var got := LightWeapons.through_armor(1, kept)
		all += int(got[0])
		kept = got[1]
	assert_eq(all, 2)
	assert_eq(LightWeapons.through_armor(3, 0.0)[0], 1)
	assert_eq(CrystalFight.wave(0, 1), [SHARDLING, SHARDLING] as Array[String])
	assert_true(CrystalFight.wave(1, 1).has(LANCER))
	for k in 4:
		for people in range(1, 7):
			var n := CrystalFight.wave(k, people).size()
			assert_true(n <= CrystalFight.MOST and n >= CrystalFight.wave(k, 1).size())


func test_what_guests_are_told_is_read_with_care() -> void:
	var f := _fight()
	_one(f, LANCER, 4.0)
	var got: Dictionary = CrystalFight.read_state(bytes_to_var(var_to_bytes(f.state())))
	assert_eq([got.size(), got.values()[0].kind, got.values()[0].whole], [1, LANCER, 1.0])
	for bad: Variant in [null, 3, [1], [[1, 0, 0, 0.0, Vector3.ZERO, 0.0]], [[1, 99, 0, 0.0, Vector3.ZERO, 0.0, 5]], [[1, 0, 0, NAN, Vector3.ZERO, 0.0, 5]]]:
		assert_true(CrystalFight.read_state(bad) == null, str(bad))
