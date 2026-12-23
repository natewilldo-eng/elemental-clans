extends "res://tests/base_test.gd"
## S5-10: the colours of the coast and Ruinwood, the light shafts, and what each place sounds like.

const SEED := 12345


func test_the_coast_is_bright_and_blue_and_ruinwood_green_gold_and_hazy() -> void:
	var clock := DayClock.load_default()
	var meadow := DayNight.look_at(clock, 12.0, 0.0, 0.0)
	var coast := DayNight.look_at(clock, 12.0, 0.0, 0.0, 1.0, 0.0)
	var ruin := DayNight.look_at(clock, 12.0, 0.0, 0.0, 0.0, 1.0)
	assert_true(coast.fog_density < meadow.fog_density and ruin.fog_density > meadow.fog_density * 2.0)
	assert_true(coast.fog_color.b > coast.fog_color.r and ruin.fog_color.b < ruin.fog_color.g, "blue; green-gold")
	assert_true(coast.sky_top.b > coast.sky_top.r + 0.4)
	assert_eq(DayNight.look_at(clock, 12.0, 0.0, 0.0, 0.0, 0.0), meadow)
	for h: float in [0.0, 22.0]:  # nights stay dark
		assert_true(DayNight.look_at(clock, h, 0.0, 0.0, 1.0, 0.0).fog_color.get_luminance() < 0.25)
	var dusk := clock.sample(18.2)  # the sunset keeps its colour
	assert_true(DayNight.look_at(clock, 18.2, 0.0, 0.0, 1.0, 0.0).sky_horizon.r > dusk.sky_horizon.r * 0.85)


func test_bad_palettes_fall_back() -> void:
	var c := DayClock.from_settings({"coast": {"fog_color": 5, "mix": 9.0}, "ruinwood": "green"})
	assert_eq(c.coast.fog_color, Color(DayClock.COAST_DEFAULTS.fog_color))
	assert_eq(c.coast.mix, 1.0)
	assert_eq(c.ruinwood.sky, Color(DayClock.RUINWOOD_DEFAULTS.sky))


func test_shafts_only_at_golden_hour() -> void:
	for e: Array in [[2.0, 0.0], [7.5, 1.0], [12.0, 0.0], [17.2, 1.0], [20.0, 0.0]]:
		assert_near(LightShafts.golden(e[0]), e[1], 0.01, "at %s" % e[0])
	for h: float in [6.5, 8.0, 16.0, 18.0]:
		var way := LightShafts.way(h)
		assert_near(way.length(), 1.0, 0.001)
		assert_true(way.y <= -LightShafts.FLATTEST + 0.001)
		assert_true(way.x * DayClock.sun_direction(h).x < 0.0, "away from the sun")


func _shafts(center: Vector2, reach: int) -> Array:
	var out: Array = []
	var mid := Vector2i((center / TerrainGenerator.TREE_CELL).floor())
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			out.append_array(LightShafts.in_cell(SEED, mid + Vector2i(dx, dz)))
	return out


func test_shafts_stand_in_woods_and_the_grove() -> void:
	TerrainGenerator.use_version(6)
	var grove := _shafts(TerrainGenerator.first_grove_center(SEED), 5)
	var ruin := _shafts(TerrainGenerator.first_ruinwood_center(SEED), 5)
	print("shafts: grove ", grove.size(), " ruinwood ", ruin.size())
	assert_true(grove.size() > 10 and ruin.size() > 10, "%d, %d" % [grove.size(), ruin.size()])
	assert_true(_shafts(Vector2.ZERO, 1).is_empty(), "none in the clearing at spawn")
	for s: Dictionary in grove + ruin:
		assert_true(BuildingController.is_solid(TerrainGenerator.block_at(SEED, s.trunk.x, s.trunk.y, s.trunk.z)), "by a tree that stands")


func test_felled_trees_lose_theirs_and_low_has_none() -> void:
	TerrainGenerator.use_version(6)
	var v := LightShafts.new()
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, true)
	v.setup(SEED, dn)
	var c := TerrainGenerator.first_grove_center(SEED)
	var at := Vector3(c.x, 34, c.y)
	v.place(at)
	while not v._queue.is_empty():
		var cell: Vector2i = v._queue.pop_back()
		v._known[cell] = LightShafts.in_cell(SEED, cell)
	assert_true(v.place(at) > 5)
	v.block_at = func(_c: Vector3i) -> int: return TerrainGenerator.AIR
	assert_eq(v.place(at), 0, "all felled")
	GraphicsQuality.apply(GraphicsQuality.LOW, {"shafts": v})
	assert_eq(v.per_tree, 0)
	GraphicsQuality.apply(GraphicsQuality.HIGH, {"shafts": v})
	assert_eq(v.per_tree, 2)
	v.free()
	dn.free()


func test_each_place_has_its_sounds() -> void:
	TerrainGenerator.use_version(6)
	var shore := Coast.first_shore(SEED, 0.0)
	var on := func(p: Vector2, h: float, rain: float) -> Dictionary:
		var y := maxi(TerrainGenerator.height_at(SEED, floori(p.x), floori(p.y)), TerrainGenerator.SEA_LEVEL) + 1.0
		return PlaceSounds.levels_at(SEED, Vector3(p.x, y, p.y), h, rain)
	var sea: Dictionary = on.call(shore, 12.0, 0.0)
	var meadow: Dictionary = on.call(Vector2.ZERO, 7.0, 0.0)
	var ruin: Dictionary = on.call(TerrainGenerator.first_ruinwood_center(SEED), 12.0, 0.0)
	assert_true(sea.waves > 0.6 and meadow.waves == 0.0 and ruin.waves == 0.0, str(sea))
	assert_true(meadow.birds > 0.8 and sea.birds < 0.3, "a dawn chorus in the meadow")
	assert_true(ruin.leaves > 0.7 and meadow.leaves == 0.0)
	assert_eq((on.call(Vector2.ZERO, 23.0, 0.0) as Dictionary).birds, 0.0, "asleep")
	assert_true((on.call(Vector2.ZERO, 7.0, 1.0) as Dictionary).birds < 0.2, "hushed by rain")
	var deep := PlaceSounds.levels_at(SEED, Vector3(0, 8, 0), 7.0, 0.0)
	assert_eq([deep.waves, deep.birds, deep.leaves], [0.0, 0.0, 0.0], "silence underground")


func test_the_sounds_loop_and_are_not_harsh() -> void:
	var made := {}
	PlaceSounds.make_all(made)
	for s: String in [PlaceSounds.WAVES, PlaceSounds.BIRDS, PlaceSounds.LEAVES]:
		var wav: AudioStreamWAV = made[s]
		assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, s)
		var data := wav.data
		var top := 0
		var sum := 0.0
		var clipped := 0
		for i in range(0, data.size(), 2):
			var v := absi(data.decode_s16(i))
			top = maxi(top, v)
			sum += float(v) * v
			clipped += 1 if v > 32700 else 0
		print(s, " peak ", top / 32767.0, " rms ", sqrt(sum / (data.size() / 2)) / 32767.0)
		assert_true(top > 3000, "%s can be heard" % s)
		assert_eq(clipped, 0, "%s does not clip" % s)
		var seam := absi(data.decode_s16(0) - data.decode_s16(data.size() - 2))
		assert_true(seam < 9000, "%s: no click at the seam (%d)" % [s, seam])
