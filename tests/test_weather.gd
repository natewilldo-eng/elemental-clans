extends "res://tests/base_test.gd"
## S5-10: the weather: when it comes (the same for everyone), what it does to the sky, where rain lands.

const SEED := 12345


func test_most_days_are_clear_and_weather_is_short() -> void:
	var rain := 0
	var fog := 0
	for day in range(1, 1001):
		for w: Dictionary in Weather.of_day(SEED, day):
			assert_true(w.from >= 4.0 and w.until < 24.0, "within the day")
			assert_true(w.until - w.from >= 2.4 and w.until - w.from <= 4.6, "a few hours")
			if w.kind == Weather.RAIN:
				rain += 1
			else:
				fog += 1
		for h in 24:  # never both at once
			assert_true(Weather.amount(SEED, Weather.RAIN, day, h) == 0.0 or Weather.amount(SEED, Weather.FOG, day, h) == 0.0)
	assert_true(rain > 300 and rain < 450, "%d rainy days in 1000" % rain)
	assert_true(fog > 230 and fog < 370, "%d foggy days in 1000" % fog)
	assert_true(Weather.of_day(SEED, 0).is_empty(), "the first day is clear")


func test_the_same_everywhere_but_not_in_other_worlds() -> void:
	var a: Array = range(1, 40).map(func(d: int) -> Array: return Weather.of_day(SEED, d))
	assert_eq(a, range(1, 40).map(func(d: int) -> Array: return Weather.of_day(SEED, d)))
	assert_true(a != range(1, 40).map(func(d: int) -> Array: return Weather.of_day(77, d)))


func test_it_comes_on_and_clears_gently() -> void:
	var w := Weather.next(SEED, Weather.RAIN, 1, 0.0)
	assert_true(not w.is_empty())
	assert_eq(Weather.amount(SEED, Weather.RAIN, w.day, float(w.from) - 0.01), 0.0)
	assert_near(Weather.amount(SEED, Weather.RAIN, w.day, float(w.from) + Weather.RAMP / 2.0), 0.5, 0.01)
	assert_eq(Weather.amount(SEED, Weather.RAIN, w.day, (float(w.from) + float(w.until)) / 2.0), 1.0)
	assert_eq(Weather.amount(SEED, Weather.RAIN, w.day, float(w.until) + 0.01), 0.0)
	assert_true(Weather.next(SEED, Weather.RAIN, w.day, float(w.until) + 0.1).day > w.day, "then the one after")


func test_a_guest_has_the_hosts_weather() -> void:
	var w := Weather.next(SEED, Weather.RAIN, 1, 0.0)
	var server := DayNight.new()
	server.setup(DayClock.load_default(), null, null, true)
	server.world_seed = SEED
	server.clock.day = w.day
	server.clock.hour = float(w.from) + 1.0
	var sent: Array = []
	server.test_transport = func(_peer: int, _method: StringName, args: Array) -> void: sent.append(args)
	var guest := DayNight.new()
	guest.setup(DayClock.load_default(), null, null, false)
	guest.world_seed = SEED
	server.handle_request(5)
	guest.callv("receive_hour", sent[-1])
	assert_eq(guest.clock.day, w.day)
	assert_eq([guest.weather_amount(Weather.RAIN), server.weather_amount(Weather.RAIN)], [1.0, 1.0])
	server.set_weather(Weather.FOG)
	guest.callv("receive_hour", sent[-1])
	assert_eq([guest.weather_amount(Weather.RAIN), guest.weather_amount(Weather.FOG)], [0.0, 1.0], "set by the host")
	server.set_weather("")
	guest.callv("receive_hour", sent[-1])
	assert_eq(guest.weather_amount(Weather.RAIN), 1.0, "as it comes again")
	guest.receive_hour(12.0, "x", "hail")  # nonsense changes nothing
	assert_eq([guest.clock.day, guest.weather_set], [w.day, ""])
	server.free()
	guest.free()


func test_the_look_of_rain_and_fog() -> void:
	var clock := DayClock.load_default()
	for h: float in [0.0, 7.0, 12.0, 18.0]:
		var look := clock.sample(h)
		assert_eq(Weather.with_rain(look, 0.0), look)
		assert_eq(Weather.with_fog(look, 0.0), look)
		var wet := Weather.with_rain(look, 1.0)
		assert_true(wet.fog_density >= look.fog_density and wet.sun_energy <= look.sun_energy and wet.clouds > 0.6)
		assert_true(wet.ambient >= look.ambient * 0.85, "never gloomy")
		assert_true(Weather.with_fog(look, 1.0).fog_density >= 0.03)


func test_banks_drift_and_keep_to_the_low_ground() -> void:
	var thick := 0
	for i in 400:
		var x := (i % 20) * 23.0
		var z := (i / 20) * 23.0
		var here := Weather.bank_at(SEED, x, z, Vector2.ZERO)
		thick += 1 if here > 0.5 else 0
		assert_near(Weather.bank_at(SEED, x + 30.0, z + 12.0, Vector2(30, 12)), here, 0.001, "carried by the wind")
	assert_true(thick > 60 and thick < 260, "banks, with clear air between: %d of 400" % thick)
	assert_eq([Weather.low(30.0), Weather.low(80.0)], [1.0, 0.0])


func test_slots_wrap_round_without_clashing() -> void:
	for corner: Vector2i in [Vector2i.ZERO, Vector2i(-13, 1007)]:
		var used := {}
		for dz in WeatherView.SIDE:
			for dx in WeatherView.SIDE:
				used[WeatherView.slot_of(corner + Vector2i(dx, dz))] = true
		assert_eq(used.size(), WeatherView.SIDE * WeatherView.SIDE)


func _view() -> WeatherView:
	var v := WeatherView.new()
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, true)
	v.setup(SEED, dn)
	host.add_child(v)
	v.add_child(dn)
	v.set_process(false)
	return v


func test_rain_stops_at_roofs_and_water() -> void:
	TerrainGenerator.use_version(6)
	var v := _view()
	var ground := float(TerrainGenerator.height_at(SEED, 3, 3)) + 1.0
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 1, 4)
	shape.shape = box
	roof.add_child(shape)
	host.add_child(roof)
	roof.global_position = Vector3(3.5, ground + 5.5, 3.5)
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	assert_near(v.lands_at(Vector2i(3, 3), ground + 1.6, ground - 1.0), ground + 6.0, 0.01, "on the roof")
	assert_near(v.lands_at(Vector2i(9, 3), ground + 1.6, TerrainGenerator.height_at(SEED, 9, 3)), float(TerrainGenerator.height_at(SEED, 9, 3)) + 1.0, 0.01, "beside it on the ground")
	v.look_up(Vector3(3.5, ground + 1.6, 3.5), 9999, 0)
	assert_true(v.sheltered(Vector3(3.5, ground + 1.6, 3.5)), "under the roof")
	assert_true(not v.sheltered(Vector3(9.5, ground + 5.6, 3.5)), "out in it")
	v.ignore = func() -> Array: return [roof.get_rid()]
	assert_near(v.lands_at(Vector2i(3, 3), ground + 1.6, ground - 1.0), ground, 0.01, "falls through players")
	v.block_at = func(c: Vector3i) -> int: return TerrainGenerator.WATER if c.y < ground + 2 else TerrainGenerator.AIR
	assert_near(v.lands_at(Vector2i(3, 3), ground + 1.6, ground - 1.0), ground + 1.9, 0.01, "on the water")
	roof.free()
	v.free()


func test_no_rain_in_a_cave() -> void:
	TerrainGenerator.use_version(6)
	var v := _view()
	var ground := float(TerrainGenerator.height_at(SEED, 0, 0)) + 1.0
	var at := Vector3(0.5, ground - 25.0, 0.5)
	v.look_up(at, 9999, 0)
	var s := WeatherView.slot_of(Vector2i.ZERO)
	assert_true(v._tops[s] < v._floors[s], "none shown: it lands far overhead")
	assert_true(v.sheltered(at))
	v.free()


func test_quality_sets_how_many_drops_and_the_sound_loops() -> void:
	var v := _view()
	GraphicsQuality.apply(GraphicsQuality.LOW, {"weather": v})
	assert_eq(v.drops, 1)
	GraphicsQuality.apply(GraphicsQuality.HIGH, {"weather": v})
	assert_eq(v.drops, WeatherView.MOST_DROPS)
	var wav := WeatherView.make_stream()
	assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_true(wav.data.size() > 100000)
	v.free()


func test_fog_puffs_lie_on_the_ground_a_few_measured_at_a_time() -> void:
	TerrainGenerator.use_version(6)
	var v := _view()
	v.fog = 1.0
	assert_eq(v.place_puffs(Vector3(0, 30, 0), Vector2.ZERO), 0, "none measured yet")
	assert_true(v._waiting.size() > 20, "%d asked for" % v._waiting.size())
	while not v._waiting.is_empty():
		v._measure(v._waiting.pop_back())
	assert_true(v.place_puffs(Vector3(0, 30, 0), Vector2.ZERO) > 20)
	v.fog = 0.0
	assert_eq(v.place_puffs(Vector3(0, 30, 0), Vector2.ZERO), 0)
	v.free()
