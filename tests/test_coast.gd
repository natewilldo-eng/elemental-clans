extends "res://tests/base_test.gd"
## S5-3: the Coastal Reaches (the draft of terrain version 6): the sea, beaches, rocky shores with tidal
## pools, cliffs with stacks, sea caves and their chests, and the coast's blocks.

const SEEDS := [12345, 777, 4242]
const SEA := TerrainGenerator.SEA_LEVEL
const T := preload("res://scripts/systems/building/terrain_generator.gd")


func _in_draft(check: Callable) -> void:
	TerrainGenerator.use_draft()
	check.call()
	TerrainGenerator.use_version(TerrainGenerator.VERSION)


## The columns along `reach` blocks either side of the first sea's shore, `turn` round it from spawn:
## [[x, z, column], ...].
func _shore(s: int, turn: float, reach: int) -> Array:
	var m := Coast.first_shore(s, turn)
	var out: Array = []
	for z in range(int(m.y) - reach, int(m.y) + reach):
		for x in range(int(m.x) - reach, int(m.x) + reach):
			out.append([x, z, T.column_at(s, x, z)])
	return out


func test_every_world_has_a_beach_a_rocky_shore_and_cliffs_by_its_first_sea() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			assert_true(Coast.first_shore(s, 0.0).length() < 400.0, "a walk from spawn")
			var beach := {}
			var high := 0
			for e: Array in _shore(s, -Coast.FIRST_ANGLE, 30):
				var col: Dictionary = e[2]
				beach[col.ground] = beach.get(col.ground, 0) + 1
				if col.get("surf", false):
					beach["surf"] = beach.get("surf", 0) + 1
					assert_eq(T.block_in_column(col, e[0], SEA, e[1]), T.SURF, "foam at the top of the water")
					assert_true(col.h < SEA)
				high = maxi(high, col.h)
			assert_true(beach.get(T.SAND, 0) > 500 and beach.get(T.SHELL_SAND, 0) > 10, "seed %d: sand (%s)" % [s, beach])
			assert_true(beach.get("surf", 0) > 20, "seed %d: a line of foam" % s)
			assert_true(high <= SEA + 14, "seed %d: a beach is low (%d)" % [s, high])
			var pools := 0
			for e: Array in _shore(s, 0.0, 26):
				if e[2].h < SEA and T.out_to_sea(s, e[0], e[1]) < -3.5 and e[2].ground in [T.SEA_STONE, T.SHELL_SAND]:
					pools += 1
					assert_eq(T.block_in_column(e[2], e[0], SEA, e[1]), T.WATER, "tidal pools hold water")
			assert_true(pools >= 5, "seed %d: tidal pools on the rocky shore (%d)" % [s, pools])
			var sheer := 0
			for e: Array in _shore(s, Coast.FIRST_ANGLE, 30):
				if e[2].h >= SEA + 9 and not e[2].has("cave"):
					for d: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
						if T.height_at(s, e[0] + d.x, e[1] + d.y) < SEA - 1:
							sheer += 1
							assert_eq(T.block_in_column(e[2], e[0], SEA + 4, e[1]), T.SEA_STONE, "cliffs are sea stone")
							break
			assert_true(sheer > 15, "seed %d: sheer cliffs (%d)" % [s, sheer]))


func test_the_sea_is_deep_open_water() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var c := T.first_sea_center(s)
			T.use_version(13)  # (Lightspire stands there since: test_lightspire.gd)
			for k in 8:
				var p := Vector2i(c + Vector2.from_angle(TAU * k / 8.0) * 100.0)
				var col := T.column_at(s, p.x, p.y)
				assert_true(col.h < SEA - 8 and col.h > 0, "deep (%d)" % col.h)
				assert_eq(T.block_in_column(col, p.x, SEA, p.y), T.WATER)
				assert_eq(T.block_in_column(col, p.x, int(col.h) + 1, p.y), T.WATER)
				assert_eq(T.block_in_column(col, p.x, SEA + 1, p.y), T.AIR)
				assert_true(T.block_in_column(col, p.x, col.h, p.y) in [T.SAND, T.SHELL_SAND, T.SEA_STONE])
			T.use_version(T.VERSION)
			var deep := 0
			for k in 24:  # a boat gets all round the island
				var p := Vector2i(c + Vector2.from_angle(TAU * k / 24.0) * 215.0)
				deep += 1 if T.height_at(s, p.x, p.y) < SEA - 2 else 0
			assert_true(deep >= 20, "seed %d: open water round Lightspire (%d of 24)" % [s, deep]))


func test_every_world_has_a_sea_cave_to_walk_into() -> void:
	_in_draft(func() -> void:
		for s in SEEDS + range(1, 13):
			var cave := Coast.first_cave(s)
			assert_false(cave.is_empty(), "seed %d has a sea cave" % s)
			if cave.is_empty():
				continue
			assert_true((cave.mouth as Vector2).length() < 500.0)
			# Swim to the mouth, climb onto the ledge, walk to the chest: follow air, over ground, in steps
			# of one block, from the open sea to the back.
			var back: Vector2i = cave.back
			var from: Vector2 = cave.mouth - (cave.dir as Vector2) * 9.0
			var reached := _reach(s, Vector3i(roundi(from.x), SEA, roundi(from.y)), Vector3i(back.x, SEA + 1, back.y), 40)
			assert_true(reached, "seed %d: the way in is open" % s)
			assert_true(T.height_at(s, back.x, back.y) > SEA + 5, "with rock overhead")
			assert_eq(T.block_at(s, back.x, SEA + 1, back.y), T.AIR, "room for the chest")
			assert_true(T.block_at(s, back.x, SEA, back.y) == T.SEA_STONE, "on a dry floor"))


## True if a swimmer or walker (two blocks tall) can get from `a` to `b`, no further than `far` from a.
func _reach(s: int, a: Vector3i, b: Vector3i, far: int) -> bool:
	var cols := {}
	var at := func(p: Vector3i) -> int:
		var k := Vector2i(p.x, p.z)
		if not cols.has(k):
			cols[k] = T.column_at(s, p.x, p.z)
		return T.block_in_column(cols[k], p.x, p.y, p.z)
	var fits := func(p: Vector3i) -> bool:
		if not BlockLibrary.walk_through(at.call(p)) or not BlockLibrary.walk_through(at.call(p + Vector3i.UP)):
			return false
		return BlockLibrary.is_water(at.call(p)) or not BlockLibrary.walk_through(at.call(p + Vector3i.DOWN))
	var seen := {a: true}
	var todo: Array[Vector3i] = [a]
	while not todo.is_empty():
		var p: Vector3i = todo.pop_back()
		if p == b:
			return true
		for d in BlockLibrary.DIRS:
			for up: int in [0, 1, -1]:
				var q := p + d + Vector3i(0, up, 0)
				if not seen.has(q) and q.y >= SEA and q.y <= SEA + 2 and absi(q.x - a.x) + absi(q.z - a.z) < far * 2 and fits.call(q):
					seen[q] = true
					todo.append(q)
	return false


func test_caves_lie_inside_their_squares_and_are_the_same_every_time() -> void:
	_in_draft(func() -> void:
		var many := 0
		for s: int in SEEDS:
			var list := Coast.caves_near(s, Vector2.ZERO, 1500.0)
			many += list.size()
			Coast._caves.clear()
			Coast._first.clear()
			assert_eq(str(Coast.caves_near(s, Vector2.ZERO, 1500.0)), str(list), "the same again")
			for cave: Dictionary in list:
				var m := cave.back as Vector2i
				assert_true(Coast.cave_cut(s, m.x, m.y) != Coast.NO_CUT, "%s is really there" % cave.id)
				assert_true(Regions.is_place_key(cave.id + "/sea_cave/chest"))
		assert_true(many >= 6, "more of them along further shores (%d)" % many))


func test_no_trees_stand_on_the_shore_or_in_the_sea() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var m := Coast.first_shore(s, 0.0) / T.TREE_CELL
			var trees := 0
			for cz in range(int(m.y) - 14, int(m.y) + 14):
				for cx in range(int(m.x) - 14, int(m.x) + 14):
					var t := T.tree_in_cell(s, cx, cz)
					if not t.is_empty() and T.highland_weight(s, t.x, t.z) < 0.25:  # (pines stand on mountain rock)
						trees += 1
						assert_true(T.block_at(s, t.x, int(t.base) - 1, t.z) in BlockLibrary.SOIL, "seed %d: a tree at %d, %d stands on soil" % [s, t.x, t.z])
			assert_true(trees > 0, "but there are some behind it"))


func test_driftwood_lies_whole_on_the_sand() -> void:
	_in_draft(func() -> void:
		var logs := 0
		var glass := 0
		var grass := 0
		for s: int in SEEDS:
			for e: Array in _shore(s, -Coast.FIRST_ANGLE, 50):
				var plant: int = e[2].plant
				glass += 1 if plant == T.SEA_GLASS else 0
				grass += 1 if plant == T.BEACH_GRASS else 0
				if BlockLibrary.run_start(plant) != T.DRIFTWOOD:
					continue
				logs += 1
				var step := Vector2i(1, 0) if BlockLibrary.way_of(plant) == 0 else Vector2i(0, 1)
				var beside := [T.block_at(s, e[0] + step.x, int(e[2].h) + 1, e[1] + step.y), T.block_at(s, e[0] - step.x, int(e[2].h) + 1, e[1] - step.y)]
				assert_true(plant in beside, "no log is one block on its own")
		assert_true(logs > 6 and grass > 100 and glass > 0, "driftwood %d, beach grass %d, sea glass %d" % [logs, grass, glass]))


func test_a_cave_chest_is_built_as_a_player_comes_near() -> void:
	_in_draft(func() -> void:
		var cave := Coast.first_cave(12345)
		var sync := StructureSync.new()
		sync.setup(12345, null, 1)
		var far := FarPlaces.new()
		far.world_seed = 12345
		far.structures = sync
		far.hour = func() -> float: return 12.0
		far.wake_near(Vector3(cave.back.x + 30, 30, cave.back.y))
		var key := "sfirst/sea_cave/chest"
		assert_true(sync.spots.has(key), "its chest stands")
		assert_eq(sync.spots[key].center, Vector3(cave.back.x + 0.5, SEA + 1.25, cave.back.y + 0.5))
		assert_true(sync.spots[key].marker.loot.has("sea_glass"))
		far.free()
		sync.free())


func test_the_coasts_blocks_are_items_with_models() -> void:
	var reg := ItemRegistry.load_file()
	var ids := BlockLibrary.block_ids()
	for item: String in ["sea_stone", "shell_sand", "beach_grass", "driftwood", "sea_glass"]:
		assert_true(reg.block_id(item) in ids, item)
		assert_true(ItemIcons.image_for(item, reg) != null, "%s has a picture" % item)
	assert_eq(BlockLibrary.item_block(T.DRIFTWOOD + 1), T.DRIFTWOOD, "driftwood either way is one item")
	assert_eq(BlockLibrary.placed(T.DRIFTWOOD, Vector3i(1, 0, 0)), T.DRIFTWOOD)
	assert_eq(BlockLibrary.placed(T.DRIFTWOOD, Vector3i(0, 0, -1)), T.DRIFTWOOD + 1)
	assert_true(BlockLibrary.is_water(T.SURF) and BlockLibrary.walk_through(T.SURF), "surf is water to swim in")
	assert_eq(WaterFlow.level_of(T.SURF, Vector3i.ZERO, {}), 0, "and runs into holes dug beside it")
	assert_eq(reg.item_for_block(T.SURF), "", "but is nothing to carry")
	assert_true(BlockLibrary.can_grow(T.BEACH_GRASS, T.SAND), "beach grass grows on sand")
	assert_false(BlockLibrary.can_grow(T.FLOWER, T.SAND), "flowers do not")


func test_older_worlds_have_no_coast() -> void:
	T.use_version(5)
	for x in range(-600, 600, 37):
		assert_false(T.block_at(12345, x, SEA, 350) in [T.SURF, T.SEA_STONE])
	assert_eq(Coast.caves_near(12345, Vector2.ZERO, 900.0), [])
	T.use_version(T.VERSION)
