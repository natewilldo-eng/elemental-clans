extends "res://tests/base_test.gd"
## S6-24: storms, rainbows and falling stars.

const SEED := 12345


func _day_with(what: Callable) -> int:
	for d in range(1, 400):
		if what.call(d):
			return d
	return -1


func test_how_often() -> void:
	var storms := 0
	var bows := 0
	var stars := 0
	for d in range(1, 1001):
		storms += int(WeatherEvents.is_storm(SEED, d))
		stars += int(WeatherEvents.is_star_night(SEED, d))
		var w := WeatherEvents.shower(SEED, d)
		if WeatherEvents.is_storm(SEED, d):
			assert_false(w.is_empty(), "a storm is a shower")
		if not w.is_empty():
			bows += int(WeatherEvents.rainbow(SEED, d, float(w.until) + 0.3) > 0.9)
			assert_eq(WeatherEvents.rainbow(SEED, d, float(w.from) + 0.5), 0.0, "not while it pours")
			assert_eq(WeatherEvents.rainbow(SEED, d, float(w.until) + 2.0), 0.0, "gone again")
		else:
			assert_eq(WeatherEvents.rainbow(SEED, d, 14.0), 0.0)
	assert_true(storms > 100 and storms < 210, "%d storms" % storms)
	assert_true(bows > 80, "%d rainbows" % bows)
	assert_true(stars > 130 and stars < 280, "%d star nights" % stars)
	assert_false(WeatherEvents.is_star_night(SEED, 0))
	assert_false(WeatherEvents.is_storm(SEED, 0))


func test_every_strike_is_seen_once() -> void:
	var count := 0
	for slot in 110:
		count += int(not WeatherEvents.strike(SEED, 3, slot).is_empty() and WeatherEvents.strike(SEED, 3, slot).hour <= 24.0)
	var seen := 0
	var h := 0.0
	while h < 24.0:
		var to := minf(h + 0.0137, 24.0)
		seen += int(not WeatherEvents.strike_between(SEED, 3, h, to).is_empty())
		h = to
	assert_eq(seen, count)
	assert_true(count > 40)


func test_the_star_lies_until_noon() -> void:
	var d := _day_with(func(day: int) -> bool: return WeatherEvents.is_star_night(SEED, day) and not WeatherEvents.is_star_night(SEED, day - 1))
	var at := WeatherEvents.lands(SEED, d)
	assert_true(at > WeatherEvents.STARS_FROM and at < WeatherEvents.STARS_UNTIL)
	assert_eq(WeatherEvents.star_now(SEED, d, at - 0.01), -1)
	assert_eq(WeatherEvents.star_now(SEED, d, at + 0.01), d)
	assert_eq(WeatherEvents.star_now(SEED, d + 1, 8.0), d)
	if not WeatherEvents.is_star_night(SEED, d + 1):
		assert_eq(WeatherEvents.star_now(SEED, d + 1, 13.0), -1)


func test_it_lands_on_dry_open_ground() -> void:
	var block := func(c: Vector3i) -> int: return TerrainGenerator.block_at(SEED, c.x, c.y, c.z)
	var nights := 0
	for d in range(1, 60):
		if not WeatherEvents.is_star_night(SEED, d):
			continue
		nights += 1
		var c := WeatherEvents.star_cell(SEED, d, block)
		assert_eq(c, WeatherEvents.star_cell(SEED, d, block))
		var r := Vector2(c.x, c.z).length()
		assert_true(r > WeatherEvents.STAR_NEAR - 2 and r < WeatherEvents.STAR_FAR + 2)
		assert_true(BuildingController.is_solid(block.call(c + Vector3i.DOWN)) and not BuildingController.is_solid(block.call(c)), str(c))
		assert_true(c.y > TerrainGenerator.SEA_LEVEL)
	assert_true(nights > 3)


func test_everyone_takes_from_it_once() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, c, 1)
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, true)
	var v := WeatherEventsView.new()
	v.world_seed = SEED
	v.day_night = dn
	v.structures = s
	v.building = c
	host.add_child(v)
	v.set_process(false)
	var d := _day_with(func(day: int) -> bool: return WeatherEvents.is_star_night(SEED, day) and not WeatherEvents.is_star_night(SEED, day + 1))
	dn.clock.day = d
	dn.clock.hour = 23.5
	v._process(0.1)
	var key := WeatherEventsView.KEY % d
	assert_true(s.spots.has(key))
	assert_eq(InteractPrompt.prompt_text(s.spots[key], false), Strings.t("ui.interact.fallen_star"))
	for item: String in WeatherEventsView.LOOT:
		assert_true(reg.has_item(item), item)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = s.spots[key].center
	s.player_for = func(_peer: int) -> Node3D: return body
	assert_true(s.handle_open(1, key).ok)
	assert_eq(s.handle_open(1, key).error, "opened")
	s.load_opened([key])
	v._process(0.1)
	assert_false(v._star.visible, "taken: its light goes out for this player")
	dn.clock.day = d + 1
	dn.clock.hour = 13.0
	v._process(0.1)
	assert_false(s.spots.has(key))
	assert_eq(v._star, null)
	v.free()
	dn.free()
	s.free()
	c.free()
	body.free()


class Hit:
	var position: Vector3i
	var distance: float


func test_grass_hides_nothing() -> void:
	var land := {}
	var block := func(c: Vector3i) -> int: return land.get(c, 0)
	var cast := func(from: Vector3, way: Vector3, reach: float) -> Variant:
		var t := 0.0
		while t <= reach:
			var c := Vector3i((from + way * t).floor())
			if land.has(c):
				var h := Hit.new()
				h.position = c
				h.distance = t
				return h
			t += 0.01
		return null
	var see := func() -> bool: return not InteractPrompt.hidden_by_blocks(Vector3(0.5, 1.6, 0.5), Vector3(3.5, 0.4, 0.5), cast, block)
	assert_true(see.call())
	land[Vector3i(2, 0, 0)] = TerrainGenerator.TALL_GRASS
	land[Vector3i(3, 0, 0)] = TerrainGenerator.TALL_GRASS
	assert_true(see.call(), "through the grass, and standing in it")
	land[Vector3i(2, 0, 0)] = TerrainGenerator.STONE
	assert_false(see.call())


func test_a_storm_set_by_the_host_and_comfort_view() -> void:
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, false)
	dn.receive_hour(12.0, 3, Weather.STORM)
	assert_eq([dn.weather_amount(Weather.STORM), dn.weather_amount(Weather.RAIN), dn.weather_amount(Weather.FOG)], [1.0, 1.0, 0.0])
	var v := WeatherEventsView.new()
	v.day_night = dn
	v.strike(1.0)
	assert_true(v.flash > 0.0)
	v.flash = 0.0
	v.comfort = true
	v.strike(1.0)
	assert_eq(v.flash, 0.0)
	assert_eq(["n", "e", "s", "w", "ne"], [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3(1, 0, -1)].map(WeatherEventsView.direction))
	v.free()
	dn.free()
