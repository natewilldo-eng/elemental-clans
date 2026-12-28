extends "res://tests/base_test.gd"
## S6-10: the Christmas season: when it is, what can be made and put up, trees, presents, villages, and that nothing is
## lost when it is over.

const SEED := 12345
const A := 2
const B := 3
const EVE := {"year": 2026, "month": 12, "day": 24}
const EARLY := {"year": 2026, "month": 12, "day": 3}
const LAST := {"year": 2027, "month": 1, "day": 5}
const OVER := {"year": 2027, "month": 1, "day": 6}
const AT := Vector3i(8, 90, 8)


func _world(date: Dictionary, saved: Variant = null) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var w := {"c": c, "reg": reg, "date": date, "bodies": {}, "sent": [], "packs": {}}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(AT)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
		w.packs["id%d" % peer] = c.inventories[peer]
	var s := ChristmasSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.id_for = func(id: int) -> String: return "id%d" % id
	s.name_for = func(id: int) -> String: return {A: "Ellie", B: "Sam"}.get(id, "")
	s.pack_of = func(id: String) -> Inventory: return w.packs.get(id)
	s.today = func() -> Dictionary: return w.date
	host.add_child(s)
	s.set_process(false)
	s.setup(c, 1, saved)
	s.tick()
	w["s"] = s
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.s.free()
	w.c.free()


func _present(w: Dictionary, item: String, count: int, to: String = "") -> void:
	w.c.world_edit(AT, FestiveShapes.PRESENT_RED)
	w.c.inventories[A].add(item, count)
	assert_eq(w.s.handle_put(A, AT, 0), "")
	assert_eq(w.s.handle_label(A, AT, to, "Merry Christmas"), "")


func test_the_season_runs_from_december_to_the_fifth_of_january() -> void:
	for d: Array in [[11, 30, false], [12, 1, true], [12, 25, true], [12, 31, true], [1, 1, true], [1, 5, true], [1, 6, false], [7, 1, false]]:
		assert_eq(Christmas.is_season({"year": 2026, "month": d[0], "day": d[1]}), d[2], str(d))
	assert_false(Christmas.may_unwrap(EARLY))
	assert_true(Christmas.may_unwrap(EVE) and Christmas.may_unwrap(LAST))
	assert_false(Christmas.may_unwrap(OVER))


func test_snow_comes_now_and_then_and_melts_the_next_morning() -> void:
	var white := 0
	var falls := 0
	for day in range(1, 101):
		var snows := Weather.of_day(SEED, day).filter(func(w: Dictionary) -> bool: return w.kind == Weather.RAIN)
		var before := Weather.of_day(SEED, day - 1).any(func(w: Dictionary) -> bool: return w.kind == Weather.RAIN)
		falls += snows.size()
		for h in 48:
			var f := Christmas.lying(SEED, day, h * 0.5)
			assert_true(f >= 0.0 and f <= 1.0)
			white += int(f > 0.5)
		assert_eq(Christmas.lying(SEED, day, 0.0), 1.0 if before else 0.0, "through the night")
		if snows.is_empty():
			assert_eq(Christmas.lying(SEED, day, 12.0), 0.0, "melted")
		else:
			assert_eq(Christmas.lying(SEED, day, float(snows[0].until)), 1.0)
		assert_true(absf(Christmas.lying(SEED, day, 23.999) - Christmas.lying(SEED, day + 1, 0.0)) < 0.01, "no jump at midnight")
	assert_true(falls > 20 and falls < 55, str(falls))
	assert_true(white > 100 * 48 / 6 and white < 100 * 48 / 2, "now and then: %d" % white)


func test_what_was_built_between_two_snows_has_a_roof_at_once() -> void:
	var land := FakeLand.new()
	var s := SnowCover.new()
	s.tool = land
	s.setup([] as Array[ShaderMaterial])
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.global_position = Vector3(0.5, 12.0, 0.5)
	s.camera = func() -> Camera3D: return cam
	var much := [1.0]
	s.lies = func() -> float: return much[0]
	s.on = true
	for i in 100:
		s._process(0.1)
	assert_eq([s.amount, s._tops[SnowCover.slot_of(Vector2i(1, 0))]], [1.0, 10.0])
	much[0] = 0.0
	for i in 100:
		s._process(0.1)
	assert_eq(s.amount, 0.0, "melted, though it is still the season")
	land.blocks = {Vector3i(1, 14, 0): BlockLibrary.PLANKS}
	s.changed(Vector3i(1, 14, 0))
	much[0] = 1.0
	s._process(0.1)
	assert_eq(s._tops[SnowCover.slot_of(Vector2i(1, 0))], 15.0, "nearest first")
	s.free()
	cam.free()


func test_every_block_has_a_shape_an_item_and_a_way() -> void:
	var reg := ItemRegistry.load_file()
	for id in range(FestiveShapes.TREE, FestiveShapes.LAST + 1):
		assert_false(FestiveShapes.parts(id).is_empty(), str(id))
		var item := reg.item_for_block(BlockLibrary.item_block(id))
		assert_true(item != "" and ItemIcons.image_for(item, reg) != null, "%d has an item and a picture" % id)
		for p: Array in FestiveShapes.parts(id):
			assert_true(p[1] in FestiveShapes.PALETTE or FestiveShapes.is_present(id), "%d: a colour of the palette" % id)
	for way in 4:  # what hangs lies against the wall it faces
		var d: Vector3i = BlockLibrary.DIRS[way]
		for start: int in [FestiveShapes.WREATH, FestiveShapes.GARLAND, FestiveShapes.STRING_LIGHTS, FestiveShapes.STOCKING]:
			for p: Array in FestiveShapes.parts(start + way):
				assert_true(((p[0] as AABB).get_center() - Vector3.ONE * 0.5).dot(Vector3(d)) > 0.3, "%d" % (start + way))
	var lights := BlockLightData.load_file(reg)
	assert_eq([lights.gives_light(FestiveShapes.TREE), lights.gives_light(FestiveShapes.TREE + 1), lights.gives_light(FestiveShapes.STRING_LIGHTS + 2)], [false, true, true])


func test_things_are_made_only_in_season() -> void:
	var reg := ItemRegistry.load_file()
	var crafter := Crafter.load_file(reg)
	assert_eq(crafter.validate(), [] as Array[String])
	var inv := Inventory.new(reg)
	inv.add("leaves", 8)
	inv.add("berries", 4)
	assert_eq(crafter.can_craft(inv, "wreath"), "out_of_season")
	assert_true(InventoryScreen.book_entries(crafter, inv, []).all(func(e: Dictionary) -> bool: return e.id != "wreath"), "not in the recipe book")
	crafter.season = Christmas.NAME
	assert_true(crafter.craft(inv, "wreath").ok)
	assert_false(BookletPanel.makeable(crafter).has("wreath"), "the booklet can be filled at any time of the year")


func test_they_are_put_up_only_in_season_and_where_they_hold() -> void:
	var w := _world(OVER)
	var c: BuildingController = w.c
	var inv: Inventory = c.inventories[A]
	for item: String in ["wreath", "christmas_tree"]:
		inv.add(item, 3)
	c.world_edit(AT + Vector3i(0, 0, -1), TerrainGenerator.STONE)
	c.world_edit(AT + Vector3i(0, -1, 0), TerrainGenerator.STONE)
	var eye := Vector3(AT) + Vector3(0.5, 0.6, 2.5)
	var wreath: int = w.reg.block_id("wreath")
	assert_eq(c.host_edit(A, AT, wreath, eye, inv).error, "out_of_season")
	w.date = EVE
	w.s.tick()
	assert_true(c.host_edit(A, AT, wreath, eye, inv).ok)
	assert_eq(c.block_at(AT), FestiveShapes.WREATH + 3)
	assert_eq(c.host_edit(A, AT + Vector3i(0, 1, 0), wreath, eye, inv).error, "needs_wall")
	assert_eq(c.host_edit(A, AT + Vector3i(3, 1, 0), FestiveShapes.TREE, eye, inv).error, "needs_ground")
	assert_eq(inv.count("wreath"), 2)
	_free(w)


func test_a_tree_is_trimmed_and_gives_everything_back() -> void:
	var w := _world(EVE)
	var c: BuildingController = w.c
	var inv: Inventory = c.inventories[A]
	c.world_edit(AT, FestiveShapes.TREE)
	assert_false(w.s.handle_trim(A, AT, "baubles"), "has none")
	for item: String in Christmas.TRIMMINGS:
		inv.add(item, 2)
		assert_true(w.s.handle_trim(A, AT, item), item)
		assert_false(w.s.handle_trim(A, AT, item), "once is enough")
	assert_eq(c.block_at(AT), FestiveShapes.TREE + 7)
	assert_false(w.s.handle_trim(A, AT, "stone"))
	assert_true(c.host_edit(A, AT, TerrainGenerator.AIR, null, inv).ok)
	assert_eq([inv.count("christmas_tree"), inv.count("baubles"), inv.count("tree_star"), inv.count("string_lights")], [1, 2, 2, 2])
	_free(w)


func test_a_present_for_somebody() -> void:
	var w := _world(EARLY)
	_present(w, "clover", 5, "Sam")
	assert_eq(w.c.inventories[A].count("clover"), 0)
	assert_eq(w.s.tags[AT], "For Sam\nfrom Ellie")
	assert_false(w.c.host_edit(B, AT, TerrainGenerator.AIR, null, w.c.inventories[B]).ok, "nobody breaks it")
	assert_eq(w.s.handle_put(B, AT, 0), "someone_elses")
	assert_eq(w.s.handle_back(B, AT), "someone_elses")
	assert_eq(w.s.handle_label(B, AT, "", "mine"), "someone_elses")
	assert_eq(w.s.handle_look(B, AT), "not_yet")
	assert_eq(w.s.handle_look(A, AT), "", "who wrapped it may look")
	w.date = EVE
	w.c.inventories[B].add("stone", 99999)  # a full pack
	assert_eq(w.s.handle_look(B, AT), "no_space")
	assert_eq(w.s.presents.size(), 1)
	w.c.inventories[B].remove("stone", 64)
	w.bodies[B].global_position += Vector3(30, 0, 0)
	assert_eq(w.s.handle_look(B, AT), "too_far")
	w.bodies[B].global_position = Vector3(AT)
	assert_eq(w.s.handle_look(B, AT), "")
	assert_eq(w.c.inventories[B].count("clover"), 5)
	assert_eq([w.c.block_at(AT), w.s.presents.size(), w.s.tags.size()], [TerrainGenerator.AIR, 0, 0])
	assert_eq(w.s.handle_look(B, AT), "gone", "not twice")
	_present(w, "clover", 2, "Ellie")
	assert_eq(w.s.presents[AT].to, "", "not to oneself: then to whoever finds it")
	_present(w, "clover", 2, "Sam")
	w.s.presents[AT].to = "id9"
	assert_eq(w.s.handle_look(B, AT), "not_yours")
	assert_eq(w.s.handle_back(A, AT), "")
	assert_eq(w.c.inventories[A].count("clover"), 4)
	for bad: Variant in [null, "x", 3, Vector3(1, 2, 3)]:
		assert_eq([w.s.handle_look(A, bad), w.s.handle_put(A, bad, 0), w.s.handle_put(A, AT, bad if not bad is int else null), w.s.handle_label(A, bad, "", ""), w.s.handle_back(A, bad)],
			["malformed", "malformed", "malformed", "malformed", "malformed"])
	assert_eq(w.s.handle_put(A, AT, -4), "nothing_held")
	_free(w)


func test_when_it_is_over_everything_goes_and_nothing_is_lost() -> void:
	var w := _world(LAST)
	_present(w, "clover", 5, "Sam")
	w.c.world_edit(AT + Vector3i(2, 0, 0), FestiveShapes.TREE + 5)
	w.c.world_edit(AT + Vector3i(3, 0, 0), BlockLibrary.LANTERN)
	var saved: Variant = JSON.parse_string(JSON.stringify(w.s.to_save()))
	w.c.inventories[A].add("stone", 99999)
	w.date = OVER
	w.s.tick()
	assert_false(w.s.on)
	assert_eq([w.c.block_at(AT), w.c.block_at(AT + Vector3i(2, 0, 0)), w.c.block_at(AT + Vector3i(3, 0, 0))],
		[TerrainGenerator.AIR, TerrainGenerator.AIR, BlockLibrary.LANTERN], "only what is festive goes")
	assert_eq(w.c.inventories[A].count("clover"), 0, "no room yet")
	var waiting: Variant = JSON.parse_string(JSON.stringify(w.s.to_save()))
	w.c.inventories[A].remove("stone", 64)
	w.s.tick()
	assert_eq(w.c.inventories[A].count("clover"), 5, "back with who wrapped it, once there is room")
	assert_eq(w.s.owed.size(), 0)
	_free(w)
	w = _world(OVER, saved)  # the world was closed on the 5th and opened later
	assert_eq([w.c.inventories[A].count("clover"), w.s.presents.size()], [5, 0])
	_free(w)
	w = _world(OVER, waiting)
	assert_eq(w.c.inventories[A].count("clover"), 5, "what is owed is saved too")
	w.s.load_saved({"presents": [3, {"pos": [1]}, {"pos": [1, 2, 3], "items": 4}], "owed": {"a": 3}, "dressed": {"v": [[1, 2]]}, "people": [1]})
	assert_eq([w.s.presents.size(), w.s.dressed.v], [0, []])
	_free(w)


func test_a_village_is_dressed_once_and_undressed_again() -> void:
	var w := _world(EVE)
	var p: Dictionary = Villages.near(SEED, Vector2.ZERO, 2600.0)[0]
	var o := Vector3i(p.center.x, p.floor, p.center.y)
	var v := VillageSync.new()
	v.awake["here"] = {"origin": o}
	w.s.villages = v
	w.s.tick()
	assert_eq(w.c.block_at(o + ChristmasSync.TREE_AT), FestiveShapes.TREE + 7)
	assert_eq(w.c.block_at(o + ChristmasSync.STABLE_AT + Vector3i(1, 3, 0)), FestiveShapes.STAR)
	w.c.world_edit(o + ChristmasSync.SNOWMAN_AT, TerrainGenerator.AIR)
	w.c.world_edit(o + ChristmasSync.STABLE_AT, BlockLibrary.LANTERN)
	w.s.tick()
	assert_eq(w.c.block_at(o + ChristmasSync.SNOWMAN_AT), TerrainGenerator.AIR, "taken away, it stays away")
	w.date = OVER
	w.s.tick()
	for at: Vector3i in ChristmasSync.village_things():
		var want := TerrainGenerator.block_at(SEED, o.x + at.x, o.y + at.y, o.z + at.z) if at != ChristmasSync.STABLE_AT else BlockLibrary.LANTERN
		assert_eq(w.c.block_at(o + at), want, "as it was at %s" % at)
	v.free()
	_free(w)


func test_what_is_put_up_keeps_out_of_everyones_way() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var things := ChristmasSync.village_things()
	for i in (Favors.data().stages as Array).size():
		for at: Vector3i in Favors.decorations(i):
			assert_false(things.has(at), "a village's own thanks stand at %s" % at)
	var mid := Vector3(Villages.MID, 0, Villages.MID)
	for v: Dictionary in Villages.near(SEED, Vector2.ZERO, 2600.0):
		var s: Structure = (v.structures[0] as StructurePlacer.Placement).structure
		for at: Vector3i in things:
			assert_true(s.block_at(at + Vector3i(mid)) in [TerrainGenerator.AIR, TerrainGenerator.FLOWER], "room at %s in %s" % [at, v.biome])
		for m in s.markers_of("npc_spot"):
			for leg: Dictionary in NpcRoute.from_marker(m).legs:
				var path: Array[Vector3] = leg.path
				for i in range(1, path.size()):
					for k in ceili(path[i].distance_to(path[i - 1])) + 1:
						var cell := Vector3i((path[i - 1].move_toward(path[i], k) - mid).round())
						assert_false(cell.y > 0 and (things.has(cell) or things.has(cell + Vector3i.UP)), "%s in the way of %s" % [cell, m.id])


func test_what_people_say_is_kind_and_short() -> void:
	var lines: Array = Christmas.data().people
	assert_true(lines.size() >= 8)
	for line: String in lines:
		assert_true(line.length() <= 120 and not PetNames.is_unkind(line), line)


func test_a_guest_takes_only_sense_from_the_host() -> void:
	var s := ChristmasSync.new()
	s.is_host = false
	var seen: Array = []
	s.changed.connect(func(on: bool) -> void: seen.append(on))
	s.christmas_now("yes", {}, false)
	s.christmas_now(true, {AT: "For you", "x": "y", Vector3i.ZERO: 4}, true)
	s.christmas_now(true, {}, true)
	assert_eq(seen, [true])
	s.told.connect(func(t: String) -> void: seen.append(t))
	s.christmas_told("nonsense", {})
	s.christmas_told("gone", {})
	assert_eq(seen.size(), 2)
	s.free()


class FakeLand:
	var blocks: Dictionary = {}
	var loaded := true
	func get_voxel(cell: Vector3i) -> int:
		return blocks.get(cell, TerrainGenerator.STONE if cell.y < 10 else TerrainGenerator.AIR)
	func is_area_editable(_box: AABB) -> bool:
		return loaded


func test_a_village_is_dressed_a_little_at_a_time() -> void:
	var w := _world(EVE)
	var p: Dictionary = Villages.near(SEED, Vector2.ZERO, 2600.0)[0]
	var o := Vector3i(p.center.x, p.floor, p.center.y)
	var v := VillageSync.new()
	v.awake["here"] = {"origin": o}
	w.s.villages = v
	w.s.tick(true)
	assert_eq(w.s.dressed.here, [], "nothing in the frame it begins")
	var frames := 0
	while w.s.dressed.here.is_empty() and frames < 2000:
		w.s._dress_on(1)
		frames += 1
	assert_true(frames > 10, "looked at one by one (%d)" % frames)
	var last: Array = w.s._dressing[0].cells[-1]
	w.c.world_edit(last[0], BlockLibrary.LANTERN)  # somebody builds there meanwhile
	w.s.tick(true)
	assert_eq(w.s._dressing.size(), 1, "begun once only")
	assert_eq((w.s.to_save().dressed.here as Array).size(), w.s.dressed.here.size())
	assert_eq(w.s._dressing.size(), 0, "a save has all of it")
	assert_eq(w.c.block_at(last[0]), BlockLibrary.LANTERN, "nothing is put over what they built")
	assert_eq(w.s.dressed.here.size(), ChristmasSync.village_things().size() - 1)
	w.date = OVER
	w.s.tick(true)
	assert_eq(w.c.block_at(last[0]), BlockLibrary.LANTERN)
	assert_eq(w.c.block_at(o + ChristmasSync.TREE_AT), TerrainGenerator.block_at(SEED, o.x + ChristmasSync.TREE_AT.x, o.y + ChristmasSync.TREE_AT.y, o.z + ChristmasSync.TREE_AT.z))
	v.free()
	_free(w)


func test_snow_finds_the_ground_and_the_roofs() -> void:
	var land := FakeLand.new()
	var s := SnowCover.new()
	s.tool = land
	s.setup([] as Array[ShaderMaterial])
	land.blocks = {Vector3i(1, 14, 0): BlockLibrary.PLANKS, Vector3i(2, 14, 0): TerrainGenerator.LEAVES, Vector3i(3, 10, 0): FestiveShapes.SNOWMAN,
		Vector3i(4, 10, 0): BlockLibrary.FENCE, Vector3i(5, 14, 0): BlockLibrary.PLANK_SLAB, Vector3i(6, 9, 0): TerrainGenerator.WATER}
	assert_eq([0, 1, 2, 3, 4, 5, 6].map(func(x: int) -> float: return s.top_at(Vector2i(x, 0), 12)), [10.0, 15.0, 10.0, 10.0, 10.0, 14.5, 11.25])
	land.loaded = false
	assert_eq(s.top_at(Vector2i.ZERO, 12), SnowCover.UNKNOWN)
	land.loaded = true
	for i in 400:
		s.look(Vector3(0.5, 12.0, 0.5))
	assert_eq([s._waiting.size(), s._tops[SnowCover.slot_of(Vector2i(1, 0))]], [0, 15.0])
	for i in 60:
		s.look(Vector3(3.5, 12.0, -1.5))  # a few steps
	assert_eq([s._waiting.size(), s._tops.count(10.0)], [0, SnowCover.SIDE * SnowCover.SIDE - 3])
	s.free()


func test_land_that_loads_late_is_looked_at_soon() -> void:
	var land := FakeLand.new()
	var s := SnowCover.new()
	s.tool = land
	s.setup([] as Array[ShaderMaterial])
	land.loaded = false
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.global_position = Vector3(0.5, 12.0, 0.5)
	s.camera = func() -> Camera3D: return cam
	s.on = true
	for i in 100:
		s._process(0.1)
	assert_eq(s._tops.count(10.0), 0)
	land.loaded = true
	for i in 200:
		s._process(0.1)
	assert_eq([s._waiting.size(), s._not_there.size(), s._tops.count(10.0)], [0, 0, SnowCover.SIDE * SnowCover.SIDE])
	s.free()
	cam.free()


func test_snow_lies_only_under_the_open_sky() -> void:
	assert_eq(SnowCover.slot_of(Vector2i(-1, 0)), SnowCover.SIDE - 1)
	assert_eq(SnowCover.slot_of(Vector2i(64, 65)), 64)
	assert_true(BlockLibrary.is_leaves(TerrainGenerator.PINE_NEEDLES))
	assert_false(BlockLibrary.is_leaves(TerrainGenerator.GRASS))


func test_it_snows_all_winter_and_all_year_if_the_host_likes() -> void:
	for d: Array in [[12, 1, true], [1, 20, true], [2, 28, true], [3, 1, false], [7, 4, false], [11, 30, false]]:
		assert_eq(Christmas.is_winter({"month": d[0], "day": d[1]}), d[2], str(d))
	var w := _world({"year": 2026, "month": 12, "day": 24})
	var s: ChristmasSync = w.s
	var seen: Array = []
	s.snow_changed.connect(func(on: bool) -> void: seen.append(on))
	s.today = func() -> Dictionary: return {"year": 2027, "month": 2, "day": 3}
	s.tick()
	assert_eq([s.on, s.snows], [false, true], "no decorations any more, but snow")
	s.today = func() -> Dictionary: return {"year": 2027, "month": 4, "day": 3}
	s.tick()
	assert_false(s.snows)
	s.set_snow_always(true)
	assert_true(s.snows)
	assert_true(s.to_save().snow_always)
	assert_eq(seen.slice(-2), [false, true])
	s.set_snow_always(false)
	assert_false(s.snows)
	_free(w)
