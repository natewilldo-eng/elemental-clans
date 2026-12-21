extends "res://tests/base_test.gd"
## S4-7: the Highlands (terrain version 5). Mountains well above the meadow, a first peak every world
## has and that can be walked to from spawn, bare rock and cliffs, snow on the peaks, the rare
## skystone, wind-bent pines, wind high up, and the cragling that lives there.

const SEEDS := [12345, 777, 1, 42, -5]
const MEADOW := TerrainGenerator.BASE_HEIGHT


func test_no_highlands_near_spawn_or_in_older_worlds() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		for x in range(-120, 121, 6):
			for z in range(-120, 121, 6):
				if Vector2(x, z).length() <= TerrainGenerator.HIGHLANDS_CLEAR:
					assert_eq(TerrainGenerator.highland_weight(s, x, z), 0.0, "seed %d: none at %d,%d" % [s, x, z])
	TerrainGenerator.use_version(4)
	var c := TerrainGenerator.first_highlands_center(12345)
	assert_eq(TerrainGenerator.highland_weight(12345, int(c.x), int(c.y)), 0.0, "v4 has no Highlands")
	assert_eq(TerrainGenerator.biome_at(12345, int(c.x), int(c.y)) == "highlands", false)
	TerrainGenerator.use_version(5)


func test_every_world_has_a_peak_at_least_60_above_the_meadow() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var c := TerrainGenerator.first_highlands_center(s)
		assert_true(c.length() < 260.0, "seed %d: a short journey from spawn" % s)
		assert_eq(TerrainGenerator.biome_at(s, int(c.x), int(c.y)), "highlands")
		var best := 0
		for dx in range(-10, 11):
			for dz in range(-10, 11):
				best = maxi(best, TerrainGenerator.height_at(s, int(c.x) + dx, int(c.y) + dz))
		assert_true(best >= MEADOW + 60, "seed %d: peak %d" % [s, best])
		assert_true(best <= 200, "seed %d: not absurdly high" % s)


func test_the_peak_can_be_walked_to_from_spawn() -> void:
	# Walking climbs at most one block per step; water is crossed by swimming (and climbing out onto
	# a bank one block above it). Trees can be walked around, so only the ground counts.
	TerrainGenerator.use_version(5)
	for s: int in [12345, 1]:
		var c := TerrainGenerator.first_highlands_center(s)
		var lo := Vector2i(mini(0, int(c.x)) - 40, mini(0, int(c.y)) - 40)
		var hi := Vector2i(maxi(0, int(c.x)) + 40, maxi(0, int(c.y)) + 40)
		var w := hi.x - lo.x + 1
		var heights := PackedInt32Array()
		heights.resize(w * (hi.y - lo.y + 1))
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				heights[(z - lo.y) * w + (x - lo.x)] = maxi(TerrainGenerator.height_at(s, x, z), TerrainGenerator.SEA_LEVEL)
		var seen := PackedByteArray()
		seen.resize(heights.size())
		var queue: Array[int] = [(0 - lo.y) * w + (0 - lo.x)]
		seen[queue[0]] = 1
		var highest := 0
		var i := 0
		while i < queue.size():
			var at := queue[i]
			i += 1
			highest = maxi(highest, heights[at])
			var ax := at % w
			var az := at / w
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var bx := ax + d.x
				var bz := az + d.y
				if bx < 0 or bz < 0 or bx >= w or bz > hi.y - lo.y:
					continue
				var b := bz * w + bx
				if seen[b] == 0 and heights[b] - heights[at] <= 1:
					seen[b] = 1
					queue.append(b)
		assert_true(highest >= MEADOW + 60, "seed %d: walked up to %d (the peak is reachable on foot)" % [s, highest])


func test_rock_snow_and_skystone_up_high() -> void:
	TerrainGenerator.use_version(5)
	var s := 12345
	var c := TerrainGenerator.first_highlands_center(s)
	var snow := 0
	var rock := 0
	var sky := 0
	var grass_up_top := 0
	for dx in range(-60, 61):
		for dz in range(-60, 61):
			var x := int(c.x) + dx
			var z := int(c.y) + dz
			var col := TerrainGenerator.column_at(s, x, z)
			if col.site != null or not col.has("rock"):
				continue
			var h: int = col.h
			var top := TerrainGenerator.block_in_column(col, x, h, z)
			if top == TerrainGenerator.SNOW:
				snow += 1
				assert_true(h >= TerrainGenerator.SNOW_LINE - 2, "snow only on the heights (%d)" % h)
			elif top == TerrainGenerator.STONE:
				rock += 1
			elif top == TerrainGenerator.GRASS and h >= TerrainGenerator.TREELINE + 5:
				grass_up_top += 1
			var span: Vector2i = col.sky
			for y in range(span.x, span.y + 1):
				if TerrainGenerator.block_in_column(col, x, y, z) == TerrainGenerator.SKYSTONE:
					sky += 1
	assert_true(snow > 50, "snow on the peak (%d)" % snow)
	assert_true(rock > 200, "bare rock and cliffs (%d)" % rock)
	assert_eq(grass_up_top, 0, "no grass far above the treeline")
	assert_true(sky > 0 and sky < 2000, "some skystone, rare (%d)" % sky)


func test_wind_bent_pines_below_the_treeline() -> void:
	TerrainGenerator.use_version(5)
	for s: int in [12345, 777]:
		var c := TerrainGenerator.first_highlands_center(s)
		var lean := TerrainGenerator.wind_lean(s)
		var found := 0
		for cx in range(floori((c.x - 100) / 8.0), floori((c.x + 100) / 8.0)):
			for cz in range(floori((c.y - 100) / 8.0), floori((c.y + 100) / 8.0)):
				var t := TerrainGenerator.tree_in_cell(s, cx, cz)
				if t.is_empty() or t.kind != "bent":
					continue
				found += 1
				assert_true(int(t.base) - 1 < TerrainGenerator.TREELINE, "below the treeline")
				assert_eq(Vector2i(int(t.lean_x), int(t.lean_z)), lean, "all lean with the wind")
				# A straight trunk with its crown centred on it (S4-9: a stepped trunk looked like a mistake);
				# only the top tuft leans downwind. The crown stays in its square.
				var top := int(t.base) + int(t.height) - 1
				assert_eq(TerrainGenerator.tree_block(t, int(t.x), int(t.base), int(t.z)), TerrainGenerator.PINE_LOG)
				for y in range(int(t.base), top + 1):
					assert_eq(TerrainGenerator.tree_block(t, int(t.x), y, int(t.z)), TerrainGenerator.PINE_LOG, "a straight trunk")
					assert_eq(TerrainGenerator.tree_block(t, int(t.x) + lean.x, y, int(t.z) + lean.y) == TerrainGenerator.PINE_LOG, false)
				assert_eq(TerrainGenerator.tree_block(t, int(t.x), top + 1, int(t.z)), TerrainGenerator.PINE_NEEDLES, "needles over the trunk")
				for x in range(int(t.x) - 4, int(t.x) + 5):
					for z in range(int(t.z) - 4, int(t.z) + 5):
						for y in range(int(t.base), top + 3):
							if TerrainGenerator.tree_block(t, x, y, z) != TerrainGenerator.AIR:
								assert_eq(Vector2i(floori(x / 8.0), floori(z / 8.0)), Vector2i(cx, cz), "inside its square")
		assert_true(found > 10, "seed %d: wind-bent pines (%d)" % [s, found])


func test_no_ancient_grove_in_the_mountains() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var c := TerrainGenerator.first_highlands_center(s)
		assert_true(TerrainGenerator.grove_weight(s, int(c.x), int(c.y)) < 0.01, "seed %d" % s)


func test_craglings_live_in_the_highlands() -> void:
	TerrainGenerator.use_version(5)
	var species := PetSpecies.load_all()
	assert_true(species.has("cragling"))
	var cr: PetSpecies = species.cragling
	assert_eq(cr.problems, [])
	assert_eq(cr.home_biome, "highlands")
	assert_eq(cr.ears, "horns")
	assert_true(cr.mane)
	assert_true(cr.jump_velocity > 9.0, "a cliff-hopper")
	var by := WildSpawner.by_biome(species)
	var c := TerrainGenerator.first_highlands_center(12345)
	var craglings := 0
	for spot: Dictionary in WildSpawner.spots_near(12345, Vector3(c.x, 60, c.y), 120.0, by):
		if spot.species == "cragling":
			craglings += 1
			assert_eq(spot.biome, "highlands")
		else:
			assert_true(spot.biome != "highlands", "only craglings up there")
	assert_true(craglings >= 3, "craglings in the first Highlands (%d)" % craglings)
	# A cragling's body builds (horns, mane) without trouble.
	var body := PetBody.new()
	body.species = cr
	host.add_child(body)
	assert_true(body.get_child_count() > 0)
	body.free()


func test_wind_is_heard_only_high_up() -> void:
	assert_eq(WindSound.level_for_height(MEADOW + 1.0), 0.0, "not in the meadow")
	assert_true(WindSound.level_for_height(70.0) > 0.2)
	assert_eq(WindSound.level_for_height(110.0), 1.0, "loudest on the peaks")
	var w := WindSound.make_stream()
	assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_true(w.data.size() > 100000)
