extends "res://tests/base_test.gd"
## S5-5 (the draft of terrain version 6): ground cover, ponds, logs, boulders, hanging gardens and
## floating rock: that each turns up in every world, how often, and what it keeps clear of.

const SEEDS := [12345, 777, 4242]
const T := preload("res://scripts/systems/building/terrain_generator.gd")


func _in_draft(check: Callable) -> void:
	TerrainGenerator.use_draft()
	check.call()
	TerrainGenerator.use_version(TerrainGenerator.VERSION)


## Everything `find` gives for the squares within `r` squares of the origin.
func _all(s: int, find: Callable, r: int) -> Array:
	var out: Array = []
	for z in range(-r, r):
		for x in range(-r, r):
			var one: Dictionary = find.call(s, Vector2i(x, z))
			if not one.is_empty():
				out.append(one)
	return out


func _is_vine_or_air(id: int) -> bool:
	return id == T.AIR or BlockLibrary.is_vine(id)


func test_ponds_lie_level_in_the_meadow() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var ponds := _all(s, Wilds.pond_in, 8)
			assert_true(ponds.size() >= 3 and ponds.size() <= 60, "seed %d: %d ponds" % [s, ponds.size()])
			for p: Dictionary in ponds:
				var c: Vector2i = p.center
				assert_true(Vector2(c).length() > Wilds.SPAWN_CLEAR, "seed %d: a pond by spawn" % s)
				assert_eq(T.block_at(s, c.x, p.water, c.y), T.WATER, "seed %d: water in the pond at %s" % [s, c])
				assert_true(T.block_at(s, c.x, int(p.water) + 1, c.y) in [T.AIR, T.WATER_LILY], "open above, or a lily")
				for z in range(c.y - 9, c.y + 10):
					for x in range(c.x - 9, c.x + 10):
						if Wilds.pond_at(s, x, z).is_empty():
							continue
						for d in Wilds.SIDES:  # nothing for it to run out through
							if Wilds.pond_at(s, x + d.x, z + d.y).is_empty() and T.height_at(s, x + d.x, z + d.y) < int(p.water):
								assert_true(false, "seed %d: the pond at %s leaks at %d, %d" % [s, c, x, z]))


func test_logs_lie_on_the_ground() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var logs := _all(s, Wilds.log_in, 15)
			assert_true(logs.size() >= 20 and logs.size() <= 250, "seed %d: %d logs" % [s, logs.size()])
			for l: Dictionary in logs:
				var at: Vector3i = l.at
				assert_true(Vector2(at.x, at.z).length() > Wilds.SPAWN_CLEAR)
				for i in int(l.length):
					var c := at + (Vector3i(i, 0, 0) if l.way == 0 else Vector3i(0, 0, i))
					assert_eq(T.block_at(s, c.x, c.y, c.z), T.FALLEN_LOG + int(l.way), "seed %d: the log at %s" % [s, at])
					assert_false(BlockLibrary.walk_through(T.block_at(s, c.x, c.y - 1, c.z)), "on the ground")
					assert_true(Wilds.occupied(s, c.x, c.z)))


func test_boulders_stand_clear_of_landmarks() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var rocks := _all(s, Wilds.boulder_in, 8)
			assert_true(rocks.size() >= 20 and rocks.size() <= 115, "seed %d: %d boulders" % [s, rocks.size()])
			for b: Dictionary in rocks:
				var c: Vector2i = b.center
				assert_eq(T.block_at(s, c.x, T.height_at(s, c.x, c.y) + 1, c.y), T.STONE, "seed %d: the boulder at %s" % [s, c])
				assert_true(Vector2(c).length() > Wilds.SPAWN_CLEAR and not StructurePlacer.near(s, c.x, c.y, 2)
					and PathPlanner.at(s, c.x, c.y).is_empty() and not Ruins.occupied(s, c.x, c.y)))


func test_the_ground_is_never_bare_for_long() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var seen := {}
			for z in range(20, 116):
				for x in range(-116, -20):
					var col := T.column_at(s, x, z)
					if col.get("flower", false):
						var plant: int = col.get("plant", T.FLOWER)
						seen[plant] = int(seen.get(plant, 0)) + 1
						var under := T.block_in_column(col, x, int(col.h), z)
						if not BlockLibrary.can_grow(plant, under):
							assert_true(false, "seed %d: plant %d cannot grow on %d at %d, %d" % [s, plant, under, x, z])
			assert_true(int(seen.get(T.TALL_GRASS, 0)) > 300 and int(seen.get(T.TALL_GRASS, 0)) < 5000, "seed %d: tall grass %s" % [s, seen])
			assert_true(int(seen.get(T.BUSH, 0)) >= 6 and int(seen.get(T.RIPE_BERRY_BUSH, 0)) >= 3, "seed %d: bushes %s" % [s, seen]))


func test_reeds_stand_beside_water() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var found := 0
			for p: Dictionary in _all(s, Wilds.pond_in, 6):
				var c: Vector2i = p.center
				for z in range(c.y - 9, c.y + 10):
					for x in range(c.x - 9, c.x + 10):
						var col := T.column_at(s, x, z)
						if not col.get("flower", false) or int(col.get("plant", T.FLOWER)) != T.REEDS:
							continue
						found += 1
						var wet := false
						for d in Wilds.SIDES:
							wet = wet or T.has_water(s, x + d.x, z + d.y)
						assert_true(wet, "seed %d: reeds away from water at %d, %d" % [s, x, z])
			assert_true(found >= 5, "seed %d: %d reeds" % [s, found]))


func test_vines_hang_against_cliffs() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			for middle: Vector2 in [T.first_highlands_center(s), Coast.first_shore(s, Coast.FIRST_ANGLE)]:
				var found := 0
				var flowers := 0
				for z in range(int(middle.y) - 40, int(middle.y) + 40):
					for x in range(int(middle.x) - 40, int(middle.x) + 40):
						var h := T.height_at(s, x, z)
						var hung: Dictionary = Wilds.over(s, x, z, h)
						for y: int in hung:
							var id: int = hung[y]
							if not BlockLibrary.is_vine(id):
								continue
							found += 1
							flowers += 1 if id >= T.FLOWERING_VINES else 0
							var d := Wilds.SIDES[BlockLibrary.way_of(id)]
							if y <= h or T.height_at(s, x + d.x, z + d.y) < y:
								assert_true(false, "seed %d: a vine on nothing at %d, %d, %d" % [s, x, y, z])
				assert_true(found >= 20 and flowers >= 3, "seed %d at %s: %d vines, %d in flower" % [s, middle, found, flowers]))


func test_floating_rock_is_rare_and_near_the_highlands() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var one := SkyIslands.first(s)
			assert_false(one.is_empty(), "seed %d: an island by the first Highlands" % s)
			assert_true(Vector2(one.center).distance_to(T.first_highlands_center(s)) < 80.0)
			assert_false((one.tree as Dictionary).is_empty(), "the first has its tree")
			var all := _all(s, SkyIslands.in_cell, 10)
			assert_true(all.size() >= 3 and all.size() <= 40, "seed %d: %d islands in 3200 x 3200" % [s, all.size()]))


func test_floating_rock_touches_nothing() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			for one: Dictionary in SkyIslands.near(s, T.first_highlands_center(s), 900.0):
				var c: Vector2i = one.center
				assert_true(Vector2(c).length() >= SkyIslands.SPAWN_CLEAR, "seed %d: %s is over spawn" % [s, one.id])
				var rock := 0
				for z in range(c.y - SkyIslands.REACH - 1, c.y + SkyIslands.REACH + 2):
					for x in range(c.x - SkyIslands.REACH - 1, c.x + SkyIslands.REACH + 2):
						var part := SkyIslands.column(s, one, x, z)
						if part.is_empty():
							continue
						assert_false(StructurePlacer.near(s, x, z, 1), "seed %d: %s covers a landmark" % [s, one.id])
						assert_true(absi(x - c.x) <= SkyIslands.REACH and absi(z - c.y) <= SkyIslands.REACH, "inside its reach")
						var solid := part.keys().filter(func(y: int) -> bool: return not BlockLibrary.walk_through(part[y]))
						if solid.is_empty():
							continue
						rock += 1
						var low: int = solid.min()
						if low - T.height_at(s, x, z) < SkyIslands.CLEARANCE - 2:
							assert_true(false, "seed %d: %s is only %d over the ground" % [s, one.id, low - T.height_at(s, x, z)])
						assert_eq(T.block_at(s, x, low, z), part[low], "the world has it")
				assert_true(rock > 40, "seed %d: %s has %d columns" % [s, one.id, rock]))


func test_a_spring_spills_off_some_islands() -> void:
	_in_draft(func() -> void:
		var checked := 0
		for s: int in SEEDS:
			for one: Dictionary in SkyIslands.near(s, T.first_highlands_center(s), 1500.0):
				if (one.fall as Dictionary).is_empty():
					continue
				checked += 1
				var edge: Vector2i = one.fall.edge
				var foot: Vector2i = edge + (one.fall.dir as Vector2i)
				assert_eq(T.block_at(s, edge.x, one.top, edge.y), T.WATER, "seed %d: %s: the spring" % [s, one.id])
				for y in range(int(one.fall.bottom), int(one.top) + 1):
					if T.block_at(s, foot.x, y, foot.y) != T.WATERFALL:
						assert_true(false, "seed %d: %s: a gap in the falling water at %d" % [s, one.id, y])
				assert_false(_is_vine_or_air(T.block_at(s, foot.x, int(one.fall.bottom) - 1, foot.y)), "it lands on something")
				for d in Wilds.SIDES:  # held in by the grass around it
					if edge + d != foot:
						assert_false(BlockLibrary.walk_through(T.block_at(s, edge.x + d.x, one.top, edge.y + d.y)) \
							and T.block_at(s, edge.x + d.x, one.top, edge.y + d.y) != T.WATER, "seed %d: %s: it leaks" % [s, one.id])
		assert_true(checked >= 2, "%d springs" % checked))


func test_the_same_seed_gives_the_same_wilds() -> void:
	_in_draft(func() -> void:
		var describe := func() -> String:
			return str([_all(777, Wilds.pond_in, 4), _all(777, Wilds.log_in, 6), _all(777, Wilds.boulder_in, 4), SkyIslands.first(777), _all(777, SkyIslands.in_cell, 4)])
		var first: String = describe.call()
		for cache: Dictionary in [Wilds._ponds, Wilds._logs, Wilds._boulders, SkyIslands._cells, SkyIslands._firsts]:
			cache.clear()
		assert_eq(describe.call(), first))


func test_the_new_blocks_are_items_with_models() -> void:
	var reg := ItemRegistry.load_file()
	var ids := BlockLibrary.block_ids()
	for item: String in ["tall_grass", "reeds", "bush", "fallen_log", "flowering_vines"]:
		assert_true(reg.block_id(item) in ids, item)
		assert_true(ItemIcons.image_for(item, reg) != null, "%s has a picture" % item)
	assert_eq(BlockLibrary.item_block(T.FALLEN_LOG + 1), T.FALLEN_LOG, "a log lying either way is one item")
	for i in 4:
		assert_true(BlockLibrary.is_vine(T.FLOWERING_VINES + i) and BlockLibrary.walk_through(T.FLOWERING_VINES + i))


func test_older_worlds_have_none_of_it() -> void:
	T.use_version(5)
	assert_eq(Wilds.pond_at(12345, 60, 60), {})
	assert_false(Wilds.occupied(12345, 60, 60))
	assert_eq(SkyIslands.near(12345, Vector2.ZERO, 900.0), [])
	T.use_version(T.VERSION)
