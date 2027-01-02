extends "res://tests/base_test.gd"
## S27-1: Sandhallow: where the desert lies and how its buried city hangs together, the palm fan, the sandstorms, and what older worlds make of it.

const SEED := 12345
const SAND := TerrainGenerator.SAND


func _with(v: int, what: Callable) -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(v)
	what.call()
	TerrainGenerator.version = before


func _land(s: int) -> Callable:
	var columns := {}
	return func(cell: Vector3i) -> int:
		var at := Vector2i(cell.x, cell.z)
		if not columns.has(at):
			columns[at] = TerrainGenerator.column_at(s, at.x, at.y)
		return TerrainGenerator.block_in_column(columns[at], cell.x, cell.y, cell.z)


func test_the_desert_lies_in_the_open_sea_and_changes_nothing_else() -> void:
	_with(18, func() -> void:
		for s: int in [SEED, 7, 99, 424242, 2, 10]:
			var c := Sandhallow.center(s)
			assert_true(Sandhallow._open(s, c) > 30.0, "open sea all round, seed %d" % s)
			assert_true(c.distance_to(Hoarfell.center(s)) > Sandhallow.REACH + Hoarfell.REACH, "clear of Hoarfell")
			assert_true(c.distance_to(Bellhaven.center(s)) > Sandhallow.REACH + 130.0, "and of Bellhaven"))
	var c := Sandhallow.middle(SEED)
	var heights := []
	for v: int in [17, 18]:
		_with(v, func() -> void:
			for k in 60:
				var p := c + Vector2i((Vector2.from_angle(TAU * k / 60.0) * (Sandhallow.REACH + 3.0)).round())
				heights.append(TerrainGenerator.height_at(SEED, p.x, p.y)))
	assert_eq(heights.slice(0, 60), heights.slice(60), "just outside it all is as before")
	_with(17, func() -> void: assert_false(Sandhallow.on(SEED, c.x, c.y) or Sandhallow.near(SEED, Vector3(c.x, 0, c.y)), "older worlds have open sea there"))


func test_dunes_can_be_walked_up_and_the_camps_have_all_one_needs() -> void:
	_with(18, func() -> void:
		for s: int in [SEED, 7]:
			var look := _land(s)
			var c := Sandhallow.middle(s)
			var high := 0
			for x in range(-90, 91, 3):
				for z in range(-90, 91, 3):
					high = maxi(high, TerrainGenerator.height_at(s, c.x + x, c.y + z))
			assert_true(high >= 37 and high < 60, "dunes as high as houses: %d" % high)
			assert_eq(TerrainGenerator.biome_at(s, c.x + 60, c.y + 10), "sandhallow")
			for i in Sandhallow.CAMPS:
				var at := Vector3i(Sandhallow.camp_spot(s, i).floor())
				assert_eq([look.call(at), look.call(at + Vector3i.UP)], [0, 0], "room to stand, camp %d" % i)
				assert_true(BuildingController.is_solid(look.call(at + Vector3i.DOWN)), "on something")
				var there := {}
				for x in range(-8, 9):
					for z in range(-8, 9):
						for y in range(-1, 14):
							there[look.call(Vector3i(at.x - 2 + x, at.y + y, at.z + z))] = true
				for id: int in [TerrainGenerator.WATER, BlockLibrary.BED, BlockLibrary.BED_HEAD, BlockLibrary.HEARTH, TerrainGenerator.PALM_LOG, TerrainGenerator.PALM_LEAVES, TerrainGenerator.SUN_LAMP]:
					assert_true(there.has(id), "camp %d has block %d" % [i, id]))


func test_every_house_can_be_reached_on_foot_from_the_fountain() -> void:
	_with(18, func() -> void:
		for s: int in [SEED, 7, 99]:
			var look := _land(s)
			var c := Sandhallow.middle(s)
			var start := Vector3i(c.x + 3, Sandhallow.STREET + 1, c.y)
			var open := [start]
			var seen := {start: true}
			while not open.is_empty():
				var at: Vector3i = open.pop_back()
				for way: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
					for up: int in [0, 1, -1]:
						var to := at + way + Vector3i(0, up, 0)
						if seen.has(to) or absi(to.x - c.x) > 46 or absi(to.z - c.y) > 46 or to.y > Sandhallow.STREET + 8:
							continue
						if not BlockLibrary.walk_through(look.call(to)) or not BlockLibrary.walk_through(look.call(to + Vector3i.UP)) or not BuildingController.is_solid(look.call(to + Vector3i.DOWN)):
							continue
						seen[to] = true
						open.append(to)
			var hs := Sandhallow.houses(s)
			for g: Vector2i in hs:
				var inside := false
				for cell: Vector3i in seen:
					inside = inside or Vector2i(cell.x, cell.z).distance_to(hs[g].at) < 2.5
				assert_true(inside, "house %s, seed %d" % [g, s])
			assert_true(Sandhallow.chests(s).size() >= 6)
			for chest: Vector3i in Sandhallow.chests(s):
				assert_eq(look.call(chest), 0, "room for a chest")
				assert_true([Vector3i(1, 0, 0), Vector3i(0, 0, -1)].any(func(d: Vector3i) -> bool: return seen.has(chest + d)), "one gets to it")
			for lamp: Vector3i in Sandhallow.lamps(s):
				assert_eq(look.call(lamp), TerrainGenerator.SUN_LAMP))


func test_towers_look_out_of_the_sand_and_most_lamps_shine_up_through_it() -> void:
	_with(18, func() -> void:
		var look := _land(SEED)
		var hs := Sandhallow.houses(SEED)
		var towers := 0
		for g: Vector2i in hs:
			if hs[g].tower:
				towers += 1
				assert_true(Sandhallow.STREET + int(hs[g].high) > TerrainGenerator.height_at(SEED, hs[g].at.x, hs[g].at.y) + 2)
				for y in range(Sandhallow.STREET + 1, Sandhallow.STREET + int(hs[g].high) + 1):
					assert_true(BlockLibrary.is_ladder(look.call(Vector3i(hs[g].at.x + int(hs[g].half) - 1, y, hs[g].at.y - int(hs[g].half) + 1))), "a ladder all the way up")
		assert_true(towers >= 2, "%d towers" % towers)
		var shine := 0
		for lamp: Vector3i in Sandhallow.lamps(SEED):
			var at: Variant = SandView.surface(lamp, look)
			if at != null:
				shine += 1
				assert_eq(look.call(Vector3i((at as Vector3).floor())), 0)
		assert_true(shine >= 8, "%d lamps show" % shine))


func test_the_fan_blows_loose_ground_away_from_the_top() -> void:
	var blocks := {}
	for x in range(-4, 5):
		for y in range(0, 4):
			for z in range(-4, 5):
				blocks[Vector3i(x, y, z)] = SAND if x < 2 else TerrainGenerator.SAND_BRICKS
	blocks[Vector3i(0, 4, 0)] = TerrainGenerator.DRY_BUSH
	var look := func(c: Vector3i) -> int: return blocks.get(c, 0)
	var all := PalmFan.changes(Vector3i(0, 3, 0), look)
	assert_eq(all[0], [Vector3i(0, 4, 0), 0], "what grew on it goes first")
	assert_eq(all.size(), PalmFan.PUFF + 1)
	for change: Array in all.slice(1):
		assert_eq([look.call(change[0]), change[0].y, change[1]], [SAND, 3, 0], "only sand, from the top")
	var puffs := 0
	while puffs < 60:
		var next := PalmFan.changes(Vector3i(0, 1, 0), look)
		if next.is_empty():
			break
		for change: Array in next:
			blocks.erase(change[0])
		puffs += 1
	assert_true(puffs < 20 and puffs > 3, "a hole after %d puffs" % puffs)
	assert_eq(look.call(Vector3i(0, 1, 0)), 0)
	assert_eq(look.call(Vector3i(2, 3, 0)), TerrainGenerator.SAND_BRICKS, "what is built stays")


func test_the_host_blows_within_reach_only() -> void:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	var b := BuildingController.new()
	host.add_child(b)
	b.setup(SEED, reg, inv)
	inv.add(PalmFan.ITEM, 1)
	b.edit_log.terrain_getter = func(c: Vector3i) -> int: return SAND if c.y < 30 else 0
	assert_eq([reg.tool_kind(PalmFan.ITEM), reg.dig_kind(PalmFan.ITEM)], ["air", PalmFan.KIND])
	assert_true(b.workable(SAND, PalmFan.ITEM) and not b.workable(TerrainGenerator.SANDSTONE, PalmFan.ITEM))
	assert_false(b.host_work(1, Vector3i(0, 29, 0), Vector3(0, 31, 20), inv, 0).ok, "too far")
	assert_true(b.host_work(1, Vector3i(0, 29, 0), Vector3(0, 31, 7), inv, 0).ok)
	assert_eq(b.block_at(Vector3i(0, 29, 0)), 0)
	assert_eq(inv.count("sand"), 0, "it is gone with the wind")


func test_a_storm_comes_over_the_land_and_goes() -> void:
	_with(18, func() -> void:
		var c := Sandhallow.center(SEED)
		var mid := Vector3(c.x, 30, c.y)
		for n in 3:
			var start := Sandstorm.EVERY * n
			var way := Sandstorm.way(SEED, n)
			var felt := 0.0
			var first := -1.0
			for t in int(Sandstorm.EVERY):
				var a := Sandstorm.amount(SEED, mid, start + t)
				felt += 1.0 if a > 0.5 else 0.0
				if a > 0.1 and first < 0.0:
					first = t
			assert_true(felt > 20.0 and felt < 45.0, "it lasts %d s" % felt)
			assert_near(first + start, start + Sandstorm.until(SEED, mid, start), 2.0, "the wall comes when it is said to")
			assert_true(Sandstorm.until(SEED, mid, start) > 20.0, "time to find a wall")
			assert_eq(Sandstorm.amount(SEED, mid + Vector3(400, 0, 0), start + 40.0), 0.0, "only there")
			var blows := Sandstorm.push(SEED, mid, start + first + 15.0)
			assert_true(blows.normalized().dot(way) > 0.99 and blows.length() < 6.0)
			var wall := func(cell: Vector3i) -> bool: return Vector3(cell).distance_to(mid - way * 2.0) < 1.6
			assert_true(Sandstorm.sheltered(mid, way, wall) and not Sandstorm.sheltered(mid + way.cross(Vector3.UP) * 9.0, way, wall), "in the lee of it")
			assert_true(Sandstorm.sheltered(mid, way, func(cell: Vector3i) -> bool: return cell.y == 36), "under a roof"))


func test_a_storm_covers_what_was_dug_but_nothing_built() -> void:
	var was := func(cell: Vector3i) -> int: return SAND if cell.y < 30 else 0
	var edits := {Vector3i(0, 29, 0): 0, Vector3i(0, 28, 0): 0, Vector3i(40, 29, 0): 0, Vector3i(42, 29, 1): BlockLibrary.PLANKS, Vector3i(0, 31, 0): SAND}
	assert_eq(Sandstorm.covers(edits, was), [Vector3i(0, 28, 0), Vector3i(0, 29, 0)] as Array[Vector3i], "from below, and not beside what somebody built")


func test_the_host_covers_and_lays_bare_a_little_at_a_time() -> void:
	_with(18, func() -> void:
		var look := _land(SEED)
		var b := BuildingController.new()
		host.add_child(b)
		b.setup(SEED, ItemRegistry.load_file(), null)
		b.edit_log.terrain_getter = look
		var c := Sandhallow.middle(SEED)
		var dug: Array[Vector3i] = []
		var at := Vector3i(c.x + 62, 0, c.y + 20)
		at.y = TerrainGenerator.height_at(SEED, at.x, at.z)
		while look.call(at) != SAND:
			at.x += 1
			at.y = TerrainGenerator.height_at(SEED, at.x, at.z)
		for k in 3:
			dug.append(at - Vector3i(0, k, 0))
			assert_true(b.world_edit(dug[k], 0).ok)
		var sync := SandSync.new()
		host.add_child(sync)
		sync.set_process(false)
		sync.set_physics_process(false)
		sync.in_background = false
		var body := Node3D.new()
		host.add_child(body)
		body.global_position = Vector3(c.x, 40, c.y)
		sync.bodies = func() -> Dictionary: return {1: body}
		sync.setup(b, SEED, 1)
		sync.set_process(false)
		sync.set_physics_process(false)
		sync.work()
		assert_eq(b.block_at(dug[0]), 0, "no storm, no change")
		sync.clock = Sandstorm.EVERY * 4 + 35.0
		var before := b.edit_log.seq
		sync.work()
		assert_true(b.edit_log.seq - before <= SandSync.EACH, "a few at a time")
		for i in 200:
			sync.work()
		assert_eq(dug.map(func(cell: Vector3i) -> int: return b.block_at(cell)), [SAND, SAND, SAND], "covered again")
		var bare := Sandstorm.bares(SEED, 4)
		assert_true(bare.size() > 20 and bare.size() < 500, "%d blocks" % bare.size())
		assert_true(bare.count(bare[0]) == 1 and b.block_at(bare[0]) == 0 and b.block_at(bare.back()) == 0, "a roof laid bare")
		sync.clock = Sandstorm.EVERY * 5 + 35.0
		for i in 400:
			sync.work()
		var next := Sandstorm.bares(SEED, 5)
		for cell in bare:
			if not next.has(cell):
				assert_eq(b.block_at(cell), SAND, "and covered by the next one")
				break
		body.global_position = Vector3(0, 40, 0)
		sync.clock = Sandstorm.EVERY * 6 + 35.0
		before = b.edit_log.seq
		for i in 20:
			sync.work()
		assert_eq(b.edit_log.seq, before, "nothing while nobody is there"))


func test_the_warm_wind_leads_to_the_first_well_and_back() -> void:
	_with(18, func() -> void:
		var l := Sandhallow.lanes(SEED)
		var ends: Vector3 = l[0].points[l[0].points.size() - 1]
		assert_true(ends.distance_to(Sandhallow.camp_spot(SEED, 0)) < 5.0)
		assert_true((l[1].points[l[1].points.size() - 1] as Vector3).distance_to(Hoarfell.camp_spot(SEED, 0)) < 5.0, "and back")
		assert_false(StormWinds._begins(l[1], ends), "not straight off again")
		for other: Dictionary in Hoarfell.lanes(SEED):
			assert_false(StormWinds._begins(l[0], other.points[other.points.size() - 1]), "nor by somebody who just came from Bellhaven")
			assert_true((other.points[0] as Vector3).distance_to(l[0].points[0]) > StormWinds.TAKES * 1.5, "apart from the others")
		assert_false(StormWinds._begins(l[0], l[1].points[l[1].points.size() - 1]), "nor there")
		var winds := StormWinds.new()
		winds.world_seed = SEED
		var was := Hoarfell.calm
		Hoarfell.calm = false
		assert_eq(winds.cold_lane(l[0].points[0]), {}, "not before the beacon burns")
		Hoarfell.calm = true
		assert_eq(winds.cold_lane(l[0].points[0]), l[0])
		Hoarfell.calm = was
		winds.free())


func test_older_worlds_get_the_desert_unless_somebody_built_there() -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(18)
	var c := Sandhallow.middle(SEED)
	for built: bool in [false, true]:
		var log := WorldEditLog.new(SEED)
		log.terrain_getter = func(_pos: Vector3i) -> int: return 0
		assert_true(log.request_edit(1, Vector3i(c.x + 20, 23, c.y) if built else Vector3i(3, 40, 3), TerrainGenerator.STONE).ok)
		var env := WorldSave.build_envelope(log)
		env["terrain_version"] = 17
		env["boats"] = [{"pos": [c.x + 5.0, 22.6, c.y + 5.0]}]
		assert_true(WorldSave.use_terrain_of({"envelope": env, "log": log}))
		assert_eq(TerrainGenerator.version, 17 if built else TerrainGenerator.VERSION)
		var at: Array = env.boats[0].pos
		assert_eq(Vector2(at[0], at[2]).distance_to(Vector2(c)) >= Sandhallow.REACH, not built, "a boat is moved out of its way")
	TerrainGenerator.version = before


func test_what_it_takes_to_play_there_is_known() -> void:
	var reg := ItemRegistry.load_file()
	_with(18, func() -> void:
		for p in Sandhallow.hidden(SEED):
			assert_true(p.id.begins_with(StructureSync.STORY_KEYS), "kept in the save")
			for item: String in p.structure.markers[0].loot:
				assert_true(reg.has_item(item), item)
		assert_true(Sandhallow.pools(SEED).size() >= 3, "pools that are not there"))
	for id in range(302, 311):
		assert_true(BlockLibrary.COLORS.has(id) and reg.item_for_block(id) != "", str(id))
	for what: String in ["first", "coming", "in_it", "over", "mirage", "wind"]:
		assert_true(Strings.has("ui.sand.%s" % what), what)
