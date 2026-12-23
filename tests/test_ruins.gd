extends "res://tests/base_test.gd"
## S5-4: Ruinwood (the draft of terrain version 6): the old street grid, the ruin pieces and how they
## stand, the city hearts, and the old city's blocks.

const SEEDS := [12345, 777, 4242]
const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SIDES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


func _in_draft(check: Callable) -> void:
	TerrainGenerator.use_draft()
	check.call()
	TerrainGenerator.use_version(TerrainGenerator.VERSION)


## The pieces around the first Ruinwood of seed `s`.
func _pieces(s: int) -> Array:
	var c := T.first_ruinwood_center(s) / Ruins.GRID
	var out: Array = []
	for gz in range(int(c.y) - 6, int(c.y) + 7):
		for gx in range(int(c.x) - 6, int(c.x) + 7):
			var p := Ruins.piece_on(s, gx, gz)
			if p != null:
				out.append(p)
	return out


## Every block of the ruins over the columns of `p` and one around it, as the world has them.
func _blocks_of(s: int, p: StructurePlacer.Placement) -> Dictionary:
	var out := {}
	for z in range(p.origin.z - 1, p.origin.z + p.structure.size.z + 1):
		for x in range(p.origin.x - 1, p.origin.x + p.structure.size.x + 1):
			var ruin: Dictionary = T.column_at(s, x, z).get("ruin", {})
			for y: int in ruin:
				out[Vector3i(x, y, z)] = ruin[y]
	return out


## Blocks of `blocks` that nothing holds up: not joined, stone to stone, to the ground.
func _floating(s: int, blocks: Dictionary) -> Array:
	var held := {}
	var open: Array[Vector3i] = []
	for b: Vector3i in blocks:
		if b.y <= T.height_at(s, b.x, b.z) + 1 and not BlockLibrary.is_vine(blocks[b]):
			held[b] = true
			open.append(b)
	while not open.is_empty():
		var at: Vector3i = open.pop_back()
		for d in SIDES:
			var n := at + d
			if blocks.has(n) and not held.has(n) and not BlockLibrary.is_vine(blocks[n]):
				held[n] = true
				open.append(n)
	return blocks.keys().filter(func(b: Vector3i) -> bool: return not held.has(b) and not BlockLibrary.is_vine(blocks[b]))


func test_every_piece_loads_fits_a_lot_and_holds_together() -> void:
	var names := {}
	for piece in Ruins.PIECES:
		names[piece] = true
	names["heart"] = true
	for f in DirAccess.get_files_at(Structure.DIR + "/" + Ruins.DIR):
		assert_true(names.has(f.get_basename()), "%s is used" % f)
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	for piece: String in names:
		var s := StructurePlacer.structure(Ruins.DIR + piece)
		assert_true(s != null, piece)
		if s == null:
			continue
		if piece != "heart":
			assert_true(maxi(s.size.x, s.size.z) <= Ruins.GRID - Ruins.STREET, "%s fits between the streets" % piece)
		var text := FileAccess.get_file_as_string("%s/%s%s.json" % [Structure.DIR, Ruins.DIR, piece]).to_lower()
		for w: String in forbidden:
			assert_false(text.contains(w), "%s uses '%s'" % [piece, w])
	var heart := StructurePlacer.structure(Ruins.HEART)
	var reg := ItemRegistry.load_file()
	for m: Dictionary in heart.markers_of("chest"):
		for item: String in m.loot:
			assert_true(reg.has_item(item), "chest loot %s" % item)
	for m: Dictionary in heart.markers_of("note"):
		for k: String in ["title", "text"]:
			assert_true(Strings.has(str(m[k])))
			for w: String in forbidden:
				assert_false(Strings.t(str(m[k])).to_lower().contains(w))


func test_a_mirrored_piece_faces_the_other_way() -> void:
	var s := StructurePlacer.structure(Ruins.DIR + "corner")
	var m := s.mirrored()
	assert_eq(m.blocks.size(), s.blocks.size())
	for p: Vector3i in s.blocks:
		assert_eq(m.block_at(Vector3i(s.size.x - 1 - p.x, p.y, p.z)), s.block_at(p))
	var stair := Structure.new()
	stair.size = Vector3i(2, 1, 1)
	stair.blocks[Vector3i(0, 0, 0)] = BlockLibrary.STONE_STAIRS
	stair.blocks[Vector3i(1, 0, 0)] = BlockLibrary.STONE_STAIRS + 2
	var other := stair.mirrored()
	assert_eq(other.block_at(Vector3i(1, 0, 0)), BlockLibrary.STONE_STAIRS + 1, "+x faces -x")
	assert_eq(other.block_at(Vector3i(0, 0, 0)), BlockLibrary.STONE_STAIRS + 2, "+z still faces +z")


func test_streets_run_on_the_grid_and_only_in_ruinwood() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var c := Vector2i(T.first_ruinwood_center(s))
			var paved := 0
			var street := 0
			for z in range(c.y - 60, c.y + 60):
				for x in range(c.x - 60, c.x + 60):
					var w := T.ruinwood_weight(s, x, z)
					var b := Ruins.paving(s, x, z, w)
					if w > 0.7 and Ruins.on_street(x, z):
						street += 1
						paved += 1 if b != T.AIR else 0
					if b != T.AIR:
						assert_true(w >= 0.5 and Ruins.on_street(x, z))
			assert_true(street > 1000 and paved > street * 0.4 and paved < street * 0.95, "seed %d: worn streets (%d of %d)" % [s, paved, street])
			assert_eq(Ruins.paving(s, 0, 0, T.ruinwood_weight(s, 0, 0)), T.AIR))


func test_no_ruin_floats_or_is_buried() -> void:
	_in_draft(func() -> void:
		var kinds := {}
		for s: int in SEEDS:
			var pieces := _pieces(s)
			assert_true(pieces.size() >= 15, "seed %d: ruins on the lots (%d)" % [s, pieces.size()])
			for h: Dictionary in Ruins.hearts_near(s, T.first_ruinwood_center(s), 150.0):
				pieces.append(Ruins.heart_placement(s, h))
			for p: StructurePlacer.Placement in pieces:
				kinds[p.structure.id] = true
				var blocks := _blocks_of(s, p)
				var loose := _floating(s, blocks)
				assert_true(loose.is_empty(), "seed %d: %s at %s floats: %s" % [s, p.structure.id, p.origin, loose.slice(0, 4)])
				for b: Vector3i in blocks:
					if BlockLibrary.is_vine(blocks[b]):
						var wall := b + BlockLibrary.DIRS[BlockLibrary.way_of(blocks[b])]
						assert_true(blocks.has(wall) and not BlockLibrary.is_vine(blocks[wall]), "vines hang on a wall")
				for z in range(p.origin.z, p.origin.z + p.structure.size.z):
					for x in range(p.origin.x, p.origin.x + p.structure.size.x):
						var col := T.column_at(s, x, z)
						if int(col.h) > p.origin.y:
							assert_true(false, "seed %d: %s at %s is cut into by the ground" % [s, p.structure.id, p.origin])
						# The world has the piece's own blocks, moss aside.
						for ly in p.structure.size.y:
							var want := p.structure.block_at(Vector3i(x, p.origin.y + ly, z) - p.origin)
							if want == T.AIR or Catacombs.column(s, x, z).has(p.origin.y + ly):
								continue  # (S5-36: the stairwell in the square)
							var got := T.block_in_column(col, x, p.origin.y + ly, z)
							if got != want and not (want == T.CITY_STONE and got == T.MOSSY_CITY_STONE):
								assert_true(false, "seed %d: %s lost a block at %d, %d, %d" % [s, p.structure.id, x, p.origin.y + ly, z])
		assert_true(kinds.size() >= 9, "many kinds of ruin (%s)" % [kinds.keys()]))


func test_no_tree_grows_through_a_ruin() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var c := T.first_ruinwood_center(s) / T.TREE_CELL
			var trees := 0
			for cz in range(int(c.y) - 12, int(c.y) + 12):
				for cx in range(int(c.x) - 12, int(c.x) + 12):
					var t := T.tree_in_cell(s, cx, cz)
					if not t.is_empty() and T.ruinwood_weight(s, t.x, t.z) > 0.5:
						trees += 1
						assert_false(T.column_at(s, t.x, t.z).get("ruin", {}).has(int(t.base)), "seed %d: a trunk at %d, %d has room" % [s, t.x, t.z])
			assert_true(trees > 15, "seed %d: a wood among the ruins (%d)" % [s, trees]))


func test_every_patch_of_ruinwood_has_a_city_heart() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var left := {}
			var reach := 55
			for j in range(-reach, reach + 1):
				for i in range(-reach, reach + 1):
					var at := Ruins.crossing(i, j)
					if T.ruinwood_weight(s, at.x, at.y) >= 0.5:
						left[Vector2i(i, j)] = true
			var hearts := {}
			for h: Dictionary in Ruins.hearts_near(s, Vector2.ZERO, reach * Ruins.GRID * 1.5):
				hearts[(h.center as Vector2i - Vector2i.ONE) / Ruins.GRID] = true
			var patches := 0
			while not left.is_empty():
				var open: Array[Vector2i] = [left.keys()[0]]
				left.erase(open[0])
				var size := 0
				var found := false
				var dry := false  # (one that is a sliver, or all lake or river bank, has no room)
				var edge := false
				while not open.is_empty():
					var at: Vector2i = open.pop_back()
					size += 1
					found = found or hearts.has(at)
					dry = dry or Ruins._score(s, at.x, at.y) > 0.0
					edge = edge or maxi(absi(at.x), absi(at.y)) >= reach
					for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
						if left.has(at + d):
							left.erase(at + d)
							open.append(at + d)
				if edge or not dry:
					continue  # runs on past where we looked
				patches += 1
				assert_true(found, "seed %d: a patch of %d crossings has a heart" % [s, size])
			assert_true(patches >= 3, "seed %d: %d patches" % [s, patches])
			assert_false(Ruins.hearts_near(s, T.first_ruinwood_center(s), 100.0).is_empty(), "the first Ruinwood has one"))


func test_a_city_heart_is_level_open_and_holds_water() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var checked := 0
			for h: Dictionary in Ruins.hearts_near(s, Vector2.ZERO, 900.0):
				checked += 1
				var c: Vector2i = h.center
				var level := Ruins.heart_level(s, h)
				for dz in range(-10, 11):
					for dx in range(-10, 11):
						if T.height_at(s, c.x + dx, c.y + dz) != level:
							assert_true(false, "seed %d: %s is not level at %d, %d" % [s, h.id, dx, dz])
				assert_eq(T.block_at(s, c.x + 1, level + 1, c.y + 1), T.WATER, "seed %d: %s: the fountain has water" % [s, h.id])
				var p := Ruins.heart_placement(s, h)
				for m: Dictionary in p.structure.markers:
					if m.type == "repair":
						continue  # (nothing stands there: it only says where the middle of the square is)
					var at: Vector3i = p.origin + (m.pos as Vector3i)
					assert_eq(T.block_at(s, at.x, at.y, at.z), T.AIR, "seed %d: %s: room for the %s" % [s, h.id, m.type])
					assert_true(BlockLibrary.walk_through(T.block_at(s, at.x, at.y - 1, at.z)) == false, "on the ground")
				assert_eq(Ruins.heart_by_id(s, h.id), h, "found again by its id")
				assert_true(Regions.is_place_key(h.id + "/heart/chest"))
			assert_true(checked >= 5, "seed %d: %d hearts" % [s, checked])
		for id: String in ["", "h", "h1", "ha_b", "h1_2_3", "q1_2", "h99999999999999999999999_1"]:
			assert_eq(Ruins.heart_by_id(12345, id), {}, id))


func test_the_same_seed_gives_the_same_city() -> void:
	_in_draft(func() -> void:
		var describe := func() -> String:
			return str(_pieces(777).map(func(p: StructurePlacer.Placement) -> Array: return [p.id, p.structure.id, p.origin])) \
				+ str(Ruins.hearts_near(777, Vector2.ZERO, 900.0))
		var first: String = describe.call()
		for cache: Dictionary in [Ruins._lots, Ruins._found, Ruins._peaks]:
			cache.clear()
		assert_eq(describe.call(), first))


func test_a_city_heart_wakes_and_shows_on_the_compass() -> void:
	_in_draft(func() -> void:
		var h: Dictionary = Ruins.hearts_near(12345, T.first_ruinwood_center(12345), 100.0)[0]
		var c: Vector2i = h.center
		var sync := StructureSync.new()
		sync.setup(12345, null, 1)
		var far := FarPlaces.new()
		far.world_seed = 12345
		far.structures = sync
		far.hour = func() -> float: return 12.0
		far.wake_near(Vector3(c.x + 30, 40, c.y))
		assert_true(sync.spots.has(h.id + "/heart/chest"), "its chest stands")
		far.free()
		sync.free()
		var near := Landmarks.around(12345, Vector3(c.x, 40, c.y))
		assert_true(near.any(func(l: Dictionary) -> bool: return l.id == h.id), "found by walking in")
		assert_true(Strings.has(Landmarks.find(12345, [], h.id).name_key)))


func test_the_old_citys_blocks_are_items_with_models() -> void:
	var reg := ItemRegistry.load_file()
	var ids := BlockLibrary.block_ids()
	for item: String in ["city_stone", "mossy_city_stone", "carved_stone", "vines"]:
		assert_true(reg.block_id(item) in ids, item)
		assert_true(ItemIcons.image_for(item, reg) != null, "%s has a picture" % item)
	for i in 4:
		assert_eq(BlockLibrary.item_block(T.VINES + i), T.VINES, "vines on any side are one item")
		assert_true(BlockLibrary.is_vine(T.VINES + i) and BlockLibrary.walk_through(T.VINES + i))
	assert_false(BlockLibrary.is_vine(T.CARVED_STONE))


func test_older_worlds_have_no_ruinwood() -> void:
	T.use_version(5)
	assert_eq(Ruins.hearts_near(12345, Vector2.ZERO, 900.0), [])
	T.use_version(T.VERSION)
	assert_eq(Ruins.piece_on(12345, 20, 5), null)


## Terrain is made on several threads. A const list read by them at once could give the wrong entry (a
## ruin went missing until the game was restarted), so those lists are not const.
func test_lists_read_by_many_threads_give_the_right_entries() -> void:
	var wrong := [0, 0, 0, 0]
	var threads: Array[Thread] = []
	for n in 4:
		var t := Thread.new()
		t.start(func() -> void:
			for i in 40000:
				if Ruins.PIECES[i % 12].is_empty() or BlockLibrary.DIRS[i % 2].x != 1 - 2 * (i % 2):
					wrong[n] += 1
				var sum := 0
				for d: Vector2i in Wilds.SIDES:
					sum += d.x * 3 + d.y * 5 + 1
				if sum != 4:
					wrong[n] += 1)
		threads.append(t)
	for t in threads:
		t.wait_to_finish()
	assert_eq(wrong, [0, 0, 0, 0])
