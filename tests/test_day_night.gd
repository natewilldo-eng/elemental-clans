extends "res://tests/base_test.gd"

## S2-2: one shared day/night cycle. The host owns the time; clients (late joiners too) follow it.


func _clock() -> DayClock:
	return DayClock.load_default()


# --- The clock --------------------------------------------------------------------------------

func test_settings_load_from_data() -> void:
	var c := _clock()
	assert_true(c.day_length_seconds >= 60.0, "a day lasts at least a minute")
	assert_true(c.keys.size() >= 6, "data/day_night.json keys all parsed")
	for i in range(1, c.keys.size()):
		assert_true(float(c.keys[i].hour) > float(c.keys[i - 1].hour), "keys sorted by hour")


func test_bad_settings_fall_back_to_defaults() -> void:
	var c := DayClock.from_settings({"day_length_seconds": -5, "keys": [{"hour": "noon"}], "start_hour": "x"})
	assert_eq(c.day_length_seconds, DayClock.DEFAULTS.day_length_seconds)
	assert_eq(c.keys.size(), 2)
	assert_eq(c.hour, DayClock.DEFAULTS.start_hour)
	assert_eq(DayClock.from_settings(null).keys.size(), 2, "a missing file still gives a day")


func test_one_day_length_is_24_hours_and_wraps() -> void:
	var c := _clock()
	c.night_speed = 1.0  # (shorter nights are tested below)
	c.hour = 10.0
	c.advance(c.day_length_seconds)
	assert_near(c.hour, 10.0, 0.001)
	c.hour = 23.9
	c.advance(c.day_length_seconds / 24.0 * 0.2)
	assert_near(c.hour, 0.1, 0.001)


func test_sample_hits_keys_and_blends_between_them() -> void:
	var c := _clock()
	var k: Dictionary = c.keys[3]
	var at := c.sample(float(k.hour))
	assert_near(at.sun_energy, k.sun_energy)
	assert_true((at.sky_top as Color).is_equal_approx(k.sky_top))
	var a: Dictionary = c.keys[4]
	var b: Dictionary = c.keys[5]
	var mid := c.sample((float(a.hour) + float(b.hour)) / 2.0)
	assert_true(mid.ambient >= minf(a.ambient, b.ambient) - 0.0001 and mid.ambient <= maxf(a.ambient, b.ambient) + 0.0001)


func test_sample_wraps_past_midnight() -> void:
	var c := _clock()
	var last: Dictionary = c.keys[c.keys.size() - 1]
	var first: Dictionary = c.keys[0]
	var h := (float(last.hour) + 24.0 + float(first.hour)) / 2.0  # between the last key and the first
	var s := c.sample(h)
	assert_true(s.stars >= minf(last.stars, first.stars) - 0.0001 and s.stars <= maxf(last.stars, first.stars) + 0.0001)
	assert_near(c.sample(24.0).stars, c.sample(0.0).stars)


func test_sun_rises_sets_and_night_has_stars() -> void:
	assert_true(DayClock.sun_direction(12.0).y > 0.9, "high at noon")
	assert_true(DayClock.sun_direction(0.0).y < -0.9, "below the ground at midnight")
	assert_near(DayClock.sun_direction(6.0).y, 0.0, 0.001)
	assert_true(DayClock.sun_direction(6.0).x > 0.0 and DayClock.sun_direction(18.0).x < 0.0, "east to west")
	var c := _clock()
	assert_eq(c.sample(12.0).stars, 0.0)
	assert_true(c.sample(0.0).stars > 0.9)
	assert_eq(c.sample(0.0).sun_energy, 0.0)
	assert_true(c.sample(12.0).sun_energy > c.sample(18.2).sun_energy, "golden hour is softer than noon")
	assert_true((c.sample(18.0).sky_horizon as Color).r > (c.sample(12.0).sky_horizon as Color).r, "warm horizon at sunset")


func test_hours_format_as_clock_times() -> void:
	assert_eq(DayNight.format_hour(18.5), "18:30")
	assert_eq(DayNight.format_hour(0.0), "00:00")
	assert_eq(DayNight.format_hour(23.999), "00:00")
	assert_eq(DayNight.format_hour(-1.0), "23:00")


# --- Drawing ----------------------------------------------------------------------------------

func _world_lights() -> Array:
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var root := Node3D.new()
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	host.add_child(root)
	return [env, sun, root]


func test_noon_and_midnight_look_different() -> void:
	var parts := _world_lights()
	var env: Environment = parts[0]
	var sun: DirectionalLight3D = parts[1]
	var dn := DayNight.new()
	dn.setup(_clock(), env, sun, true)
	dn.test_transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	parts[2].add_child(dn)
	dn.clock.hour = 12.0
	dn.apply()
	assert_true(sun.visible and sun.light_energy > 1.0)
	assert_true(sun.basis.z.y > 0.9, "the sun shines down from above")
	var sky: ProceduralSkyMaterial = env.sky.sky_material
	assert_near(sky.sky_cover_modulate.a, 0.0)
	assert_true(sky.sky_cover != null, "stars are drawn from a generated texture")
	var noon_fog := env.fog_light_color
	dn.clock.hour = 0.0
	dn.apply()
	assert_false(sun.visible, "no sun at night")
	assert_true(sky.sky_cover_modulate.a > 0.9, "stars at night")
	assert_true(env.fog_light_color.get_luminance() < noon_fog.get_luminance())
	assert_true(env.ambient_light_energy < 0.5)
	parts[2].free()


# --- Sync -------------------------------------------------------------------------------------

func _pair() -> Array:
	var sent: Array = []
	var server := DayNight.new()
	server.setup(_clock(), null, null, true)
	server.test_transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var client := DayNight.new()
	client.setup(_clock(), null, null, false)
	return [server, client, sent]


func test_late_joiner_gets_the_hosts_time() -> void:
	var p := _pair()
	var server: DayNight = p[0]
	var client: DayNight = p[1]
	var sent: Array = p[2]
	server.clock.hour = 17.25
	client.clock.hour = 8.0
	client.receive_hour(server.handle_request(42))
	assert_near(client.clock.hour, 17.25)
	assert_eq(sent, [[42, &"sync_hour", [17.25, 0, ""]]])
	assert_true(server.listeners.has(42))
	server.free()
	client.free()


func test_host_time_change_reaches_every_listener() -> void:
	var p := _pair()
	var server: DayNight = p[0]
	var sent: Array = p[2]
	server.handle_request(2)
	server.handle_request(3)
	sent.clear()
	server.set_hour(42.0)  # wraps
	assert_near(server.clock.hour, 18.0)
	assert_eq(sent.size(), 2)
	for s: Array in sent:
		assert_eq(s[1], &"sync_hour")
		assert_near(s[2][0], 18.0)
	server.free()
	p[1].free()


func test_clients_ignore_bad_hours_and_keep_running() -> void:
	var p := _pair()
	var client: DayNight = p[1]
	client.clock.hour = 9.0
	client.receive_hour("noon")
	assert_near(client.clock.hour, 9.0)
	client.receive_hour(30)
	assert_near(client.clock.hour, 6.0)
	p[0].free()
	client.free()


func test_periodic_sync_only_goes_to_peers_that_asked() -> void:
	var p := _pair()
	var server: DayNight = p[0]
	var sent: Array = p[2]
	server._process(server.clock.sync_seconds + 1.0)
	assert_eq(sent.size(), 0, "nobody asked yet")
	server.handle_request(7)
	sent.clear()
	server._process(server.clock.sync_seconds + 1.0)
	assert_eq(sent.size(), 1)
	assert_eq(sent[0][0], 7)
	server.free()
	p[1].free()


func test_grove_look_is_green_and_misty_but_nights_stay_dark() -> void:
	var clock := DayClock.load_default()
	assert_eq(clock.grove.keys().size(), 5, "grove look loaded from data")
	var noon := clock.sample(12.0)
	assert_eq(DayNight.with_grove(noon, clock.grove, 0.0), noon, "outside the grove: unchanged")
	var inside := DayNight.with_grove(noon, clock.grove, 1.0)
	var fog: Color = inside.fog_color
	assert_true(fog.g > fog.r and fog.g > fog.b, "green air in the grove")
	assert_true(float(inside.fog_density) > float(noon.fog_density), "misty")
	var night := clock.sample(0.0)
	var dark: Color = DayNight.with_grove(night, clock.grove, 1.0).fog_color
	assert_true(dark.get_luminance() < 0.15, "grove nights stay dark (%s)" % dark)
	var half := DayNight.with_grove(noon, clock.grove, 0.5)
	assert_true(float(half.fog_density) > float(noon.fog_density) and float(half.fog_density) < float(inside.fog_density), "fades in")


func test_bad_grove_settings_fall_back_to_defaults() -> void:
	var clock := DayClock.from_settings({"grove": {"fog_color": 5, "mix": -1, "fade_seconds": "x"}})
	assert_eq(clock.grove.fog_color, Color(DayClock.GROVE_DEFAULTS.fog_color))
	assert_eq(clock.grove.mix, DayClock.GROVE_DEFAULTS.mix)
	assert_eq(clock.grove.fade_seconds, DayClock.GROVE_DEFAULTS.fade_seconds)
	assert_eq(DayClock.from_settings(null).grove.keys().size(), 5)


func test_grove_look_follows_the_player_slowly() -> void:
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, true)
	var w := [0.0]  # an Array: lambdas capture plain locals by value
	dn.grove_weight = func() -> float: return w[0]
	w[0] = 1.0
	dn._follow_grove(0.3)  # checks where the player is
	assert_true(dn.grove_amount > 0.0 and dn.grove_amount < 0.2, "fades in, not at once (%f)" % dn.grove_amount)
	for i in 40:
		dn._follow_grove(0.25)
	assert_eq(dn.grove_amount, 1.0)
	w[0] = 0.0
	for i in 40:
		dn._follow_grove(0.25)
	assert_eq(dn.grove_amount, 0.0, "and fades out again")
	dn.free()


func test_nights_are_about_a_third_as_long_as_days() -> void:
	var c := DayClock.load_default()
	assert_true(c.night_speed > 1.0, "set in data/day_night.json")
	var ratio := c.night_seconds() / c.day_seconds()
	assert_true(ratio > 0.28 and ratio < 0.4, "night / day = %.2f" % ratio)
	assert_true(c.is_night(23.0) and c.is_night(2.0) and not c.is_night(12.0) and not c.is_night(c.dawn_hour))
	# Run the clock through a whole night in small steps: it takes night_seconds of real time.
	c.hour = c.dusk_hour
	var t := 0.0
	while c.is_night(c.hour):
		c.advance(0.5)
		t += 0.5
	assert_near(t, c.night_seconds(), 1.0)
	assert_eq(c.day, 1, "midnight was passed once")
	# Sleep time starts a little before dark and ends at dawn.
	assert_true(c.is_sleep_time(18.6) and c.is_sleep_time(3.0))
	assert_false(c.is_sleep_time(12.0) or c.is_sleep_time(c.dawn_hour))
	var bad := DayClock.from_settings({"night_speed": -2, "dusk_hour": "x"})
	assert_eq(bad.night_speed, 1.0, "bad data falls back")
	assert_eq(bad.dusk_hour, 19.0)
