extends "res://tests/base_test.gd"
## S13-4: the Snuffer out in the silent valley at night: the rules (NightRaid), and the host bringing him (RaidSync).

const DT := 0.1
const LAMP := Vector3(100.5, 40, 100.5)


## Flat land at y 40, with a wall `wall` blocks before the lamp (0: none) that has no way round for a while.
func _raid(people: Dictionary, wall := 0.0) -> NightRaid:
	var r := NightRaid.new()
	r.floor_at = func(at: Vector3, _reach: int) -> float:
		return NAN if wall > 0.0 and absf(Vector2(at.x - LAMP.x, at.z - LAMP.z).length() - wall) < 1.0 else 40.0
	assert_true(r.begin("story/lane", LAMP, people))
	return r


func _play(r: NightRaid, people: Dictionary, most: float, mover: Callable, flares := true) -> float:
	var t := 0.0
	var carry := {}
	for peer: int in people:
		carry[peer] = true
	while not r.gone and t < most:
		t += DT
		for peer: int in people:
			var to: Vector3 = mover.call(people[peer])
			people[peer] = (people[peer] as Vector3).move_toward(to, 5.0 * DT)
			if flares and r.act_t > 0.2:
				r.flare(peer, people[peer])
		r.step(DT, people, carry)
	return t


func test_nobody_there_and_the_lamp_goes_out() -> void:
	var r := _raid({1: LAMP + Vector3(30, 0, 0)})
	assert_true((r.pos - LAMP).length() > 30.0)
	assert_true(r.pos.x < LAMP.x, "from the other side")
	var t := _play(r, {}, 90.0, func(at: Vector3) -> Vector3: return at)
	assert_eq(r.over, "out")
	assert_true(r.gone and t > 12.0 and t < 40.0, str(t))


func test_players_drive_him_off() -> void:
	for n: int in [1, 2, 4]:
		for hard: float in [0.85, 1.0, 1.2]:
			var people := {}
			for i in n:
				people[i + 1] = LAMP + Vector3(20 + i, 0, 5)
			var r := _raid(people)
			r.hard = hard
			var t := _play(r, people, 200.0, func(_at: Vector3) -> Vector3: return LAMP + Vector3(1.5, 0, 0))
			print("[raid] %d players, hard %s: %.0f s, reached %d times" % [n, hard, t, r.hits.size()])
			assert_eq(r.over, "driven", "%d players, hard %s" % [n, hard])
			assert_eq(r.helped.size() > 0, true)
			assert_true(t > 15.0 and t < 110.0, str(t))


func test_a_light_held_by_the_lamp_is_not_enough() -> void:
	var people := {1: LAMP + Vector3(20, 0, 0)}
	var r := _raid(people)
	_play(r, people, 24.0, func(_at: Vector3) -> Vector3: return LAMP + Vector3(1, 0, 0), false)
	assert_eq(r.over, "", "but he does not get it at once either, as long as somebody stands there")
	assert_true(r.hits.any(func(h: Array) -> bool: return h[2] == "pole"))
	r.leave("dawn")
	_play(r, people, 10.0, func(at: Vector3) -> Vector3: return at, false)
	assert_true(r.gone and r.over == "dawn")


func test_shades_slip_off_to_the_lamp() -> void:
	var people := {1: LAMP + Vector3(1, 0, 0)}
	for fights: bool in [false, true]:
		var r := _raid(people)
		r.pos = LAMP + Vector3(-8, 0, 0)
		var swings := 0
		for k in 500:
			r.nerve = r.full
			r.step(DT, people, {1: true})
			for i in range(NightRaid.FIRST_SLIPPER, NightRaid.SHADES):
				if fights and r.shades[i].distance_to(people[1]) < 3.0:
					assert_true(r.swing(1, i, people[1]))
					swings += 1
		assert_eq([r.over, r.glow > 0.9], ["", true] if fights else ["out", false])
		assert_true(swings > 2 if fights else swings == 0)
		assert_false(r.swing(1, 99, LAMP) or r.swing(1, 4, LAMP + Vector3(50, 0, 0)))


func test_without_a_light_nobody_stops_him() -> void:
	var people := {1: LAMP}
	var r := _raid({1: LAMP})
	for i in 600:
		r.step(DT, people, {1: false})
		assert_false(r.flare(1, LAMP))
		if r.over != "":
			break
	assert_eq(r.over, "out")


func test_he_gets_past_what_stands_in_the_way() -> void:
	for wall: float in [12.0, 4.5]:
		var r := _raid({}, wall)
		_play(r, {}, 120.0, func(at: Vector3) -> Vector3: return at)
		assert_eq(r.over, "out", "a wall all round, %s off" % wall)


func test_the_state_travels_whole_or_not_at_all() -> void:
	var people := {1: LAMP}
	var r := _raid(people)
	r.step(DT, people, {1: true})
	var g := NightRaid.new()
	assert_true(g.take(bytes_to_var(var_to_bytes(r.state()))))
	assert_eq(g.state(), r.state())
	for bad: Variant in [null, 3, [], {}, r.state().slice(1) + [0]]:
		assert_false(g.take(bad))
	assert_eq(g.state(), r.state())


func test_every_word_of_it_exists() -> void:
	for k in ["told.dusk", "told.out", "told.driven", "told.dawn", "prize", "prize_first", "prize_full", "compass", "compass_far", "goal.title", "goal.lamp", "goal.nerve", "goal.glow", "hint.shade",
			"hint.flare", "hint.none", "hint.away", "hint.braced", "he.seen", "he.driven", "he.out", "he.dawn"]:
		assert_true(Strings.has("raid.%s" % k), k)
	assert_true(Strings.has("story.told.taken"))
	assert_true(Accessories.all().has(RaidSync.KEEPSAKE) and not Accessories.prizes().has(RaidSync.KEEPSAKE), "won from him, not with tasks")
	assert_eq([Difficulty.raid_days("peaceful"), Difficulty.raid_days("normal")], [0.0, 3.0])
	for item: String in RaidSync.DROPS:
		assert_true(ItemRegistry.load_file().has_item(item))
