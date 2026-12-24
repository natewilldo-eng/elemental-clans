extends "res://tests/base_test.gd"
## S4-15: the dark mist. Where it may gather (night only, away from spawn and light), what it costs
## (slower walking, hearts slowly; nothing in a Peaceful world) and the banks you see.

const SEED := 12345
const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"


## A point in a thick bank, far out.
func _bank(m: DarkMist) -> Vector3:
	for a in 144:
		for r: float in [180.0, 220.0, 260.0, 300.0, 340.0]:
			var c := Vector2(cos(a * TAU / 144.0), sin(a * TAU / 144.0)) * r
			if m.bank_at(c.x, c.y) > 0.95:
				return Vector3(c.x, 40, c.y)
	return Vector3.INF


func test_only_at_night() -> void:
	assert_eq(DarkMist.night_amount(12.0), 0.0)
	assert_eq(DarkMist.night_amount(DarkMist.GONE + 0.01), 0.0, "gone after dawn")
	assert_eq(DarkMist.night_amount(DarkMist.GATHER_FROM - 0.01), 0.0)
	assert_eq(DarkMist.night_amount(23.0), 1.0)
	assert_eq(DarkMist.night_amount(2.0), 1.0)
	var dusk := DarkMist.night_amount((DarkMist.GATHER_FROM + DarkMist.GATHER_FULL) * 0.5)
	assert_true(dusk > 0.0 and dusk < 1.0, "gathers slowly at dusk")
	var dawn := DarkMist.night_amount((DarkMist.THIN_FROM + DarkMist.GONE) * 0.5)
	assert_true(dawn > 0.0 and dawn < 1.0, "thins at dawn")
	var m := DarkMist.new(SEED)
	var at := _bank(m)
	assert_true(at != Vector3.INF, "this world has banks far out")
	assert_eq(m.density(at, 12.0), 0.0, "none by day")
	assert_true(m.density(at, 23.0) > 0.9)


func test_never_near_spawn_and_more_further_out() -> void:
	var m := DarkMist.new(SEED)
	for x in range(-80, 81, 4):
		for z in range(-80, 81, 4):
			if Vector2(x, z).length() <= DarkMist.SAFE_RADIUS:
				assert_eq(m.bank_at(x, z), 0.0, "none by the spawn meadow")
	var near := 0
	var far := 0
	for i in 2000:
		var a := i * 0.6180339 * TAU
		if m.bank_at(cos(a) * 130.0, sin(a) * 130.0) > DarkMist.IN_MIST:
			near += 1
		if m.bank_at(cos(a) * 450.0, sin(a) * 450.0) > DarkMist.IN_MIST:
			far += 1
	assert_true(far > near * 2, "more of it far out (%d far, %d near)" % [far, near])
	assert_true(far < 1400, "but never everywhere (%d of 2000)" % far)
	assert_eq(DarkMist.new(SEED).bank_at(300, 20), m.bank_at(300, 20), "the same on every peer")
	assert_true(DarkMist.new(SEED + 1).noise.seed != m.noise.seed, "each world its own")


func test_light_keeps_it_back() -> void:
	var m := DarkMist.new(SEED)
	var at := _bank(m)
	var lights := LightChooser.new()
	var ranges := {BlockLibrary.LANTERN: 6.0}
	var lamp := Vector3i(floori(at.x) + 2, 40, floori(at.z))
	lights.put(lamp, BlockLibrary.LANTERN)
	assert_eq(m.density(at, 23.0, lights, ranges), 0.0, "inside a lantern's reach")
	var edge := Vector3(lamp) + Vector3(0.5, 0.5, 0.5) + Vector3(6.0 + DarkMist.CLEAR_EDGE * 0.5, 0, 0)
	var e := DarkMist.light_clear(edge, lights, ranges)
	assert_true(e > 0.3 and e < 0.7, "it comes back past the edge")
	assert_eq(DarkMist.light_clear(edge + Vector3(10, 0, 0), lights, ranges), 1.0)
	lights.remove(lamp)
	assert_true(m.density(at, 23.0, lights, ranges) > 0.9, "the lantern taken away: back it comes")


func test_it_slows_you() -> void:
	assert_eq(DarkMist.speed_scale(0.0), 1.0)
	assert_eq(DarkMist.speed_scale(DarkMist.IN_MIST - 0.01), 1.0)
	assert_true(DarkMist.speed_scale(DarkMist.IN_MIST) < 1.0)
	assert_near(DarkMist.speed_scale(1.0), DarkMist.SLOWEST)


func _watch(peaceful: bool, body: Node3D) -> MistWatch:
	var h := HealthSync.new()
	h.setup(1, peaceful)
	h.players_info = func() -> Dictionary: return {4: {"name": "Bo", "id": ALICE}}
	h.transport = func(_peer: int, _m: StringName, _a: Array) -> void: pass
	h.join(4)
	var w := MistWatch.new()
	w.mist = DarkMist.new(SEED)
	w.health = h
	w.hour = func() -> float: return 23.0
	w.bodies = func() -> Dictionary: return {4: body}
	return w


func test_standing_in_it_wears_hearts_down_slowly() -> void:
	var body := Node3D.new()
	host.add_child(body)
	var w := _watch(false, body)
	body.global_position = _bank(w.mist)
	var lost := 0
	for i in int(DarkMist.HURT_SECONDS * 3.0 / 0.5):
		lost += w.check(0.5).size()
	assert_eq(lost, 3, "half a heart every HURT_SECONDS")
	assert_eq(w.health.hearts[4], Hearts.MAX - 3)
	body.global_position = Vector3(0, 40, 0)
	for i in 40:
		lost += w.check(0.5).size()
	assert_eq(lost, 3, "nothing outside it")
	w.hour = func() -> float: return 12.0
	body.global_position = _bank(w.mist)
	for i in 40:
		lost += w.check(0.5).size()
	assert_eq(lost, 3, "nothing by day")
	w.health.free()
	w.free()
	body.free()


func test_peaceful_mist_is_only_to_look_at() -> void:
	var body := Node3D.new()
	host.add_child(body)
	var w := _watch(true, body)
	body.global_position = _bank(w.mist)
	for i in 100:
		assert_eq(w.check(0.5), [])
	assert_eq(w.health.hearts[4], Hearts.MAX)
	w.health.free()
	w.free()
	body.free()


func test_the_fog_closes_in() -> void:
	var look := {"fog_color": Color(0.1, 0.1, 0.2), "fog_density": 0.01, "ambient": 0.4}
	assert_eq(DayNight.with_dark_mist(look, 0.0), look)
	var inside := DayNight.with_dark_mist(look, 1.0)
	assert_true(float(inside.fog_density) > 0.05, "thick")
	assert_true(float(inside.ambient) < 0.4, "dimmer")
	assert_true((inside.fog_color as Color).get_luminance() < (look.fog_color as Color).get_luminance(), "darker")


func test_the_banks_you_see() -> void:
	var m := DarkMist.new(SEED)
	TerrainGenerator.use_version(5)
	var banks := MistBanks.new()
	banks.setup(SEED, m, null, null)
	host.add_child(banks)
	var at := _bank(m)
	assert_true(banks.place(at, 23.0) > 20, "banks around you at night")
	assert_true(banks.place(at, 23.0) <= MistBanks.MAX_BANKS)
	assert_eq(banks.place(at, 12.0), 0, "none by day")
	assert_eq(banks.place(Vector3(0, 40, 0), 23.0), 0, "none at the spawn")
	banks.free()


func test_a_warm_player_minds_it_half_as_much() -> void:
	var body := Node3D.new()
	host.add_child(body)
	var w := _watch(false, body)
	w.warm = func(peer: int) -> bool: return peer == 4
	body.global_position = _bank(w.mist)
	var lost := 0
	for i in int(DarkMist.HURT_SECONDS * 4.0 / 0.5):
		lost += w.check(0.5).size()
	assert_eq(lost, 2, "S6-28: half a heart every HURT_SECONDS without")
	w.health.free()
	w.free()
	body.free()
