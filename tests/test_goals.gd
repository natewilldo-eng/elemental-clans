extends "res://tests/base_test.gd"
## S11-1: what is left to do where one stands, the big moments one after another, and being told that the pack is full.

const LIGHT := 9999


func _lib() -> Dictionary:
	return {"kind": "library", "marker": {"open_walls": 1}, "missing": ["walls", "light"], "counts": {"floor": 0, "walls": 3, "roof": 0, "lights": 0, "lights_needed": 1},
		"origin": Vector3i(0, 10, 0), "size": Vector3i(5, 4, 5), "done": false}


func test_repair_counts_say_how_many_blocks_each_part_wants() -> void:
	var blocks := {}
	for x in 5:
		for z in 5:
			for y in 5:
				if y == 0 or y == 4 or x in [0, 4] or z in [0, 4]:
					blocks[Vector3i(x, y, z)] = TerrainGenerator.STONE
	for gone: Vector3i in [Vector3i(2, 0, 2), Vector3i(0, 1, 2), Vector3i(0, 2, 2), Vector3i(0, 3, 2), Vector3i(1, 4, 1)]:
		blocks.erase(gone)
	var counts := {}
	var look := func(c: Vector3i) -> int: return int(blocks.get(c, TerrainGenerator.AIR))
	var none := func(_id: int) -> bool: return false
	var missing := RepairCheck.missing(Vector3i.ZERO, Vector3i(5, 4, 5), {"open_walls": 2, "lights": 2}, look, none, {}, counts)
	assert_eq(missing, ["floor", "walls", "roof", "light"] as Array[String])
	assert_eq(counts, {"floor": 1, "walls": 1, "roof": 1, "lights": 0, "lights_needed": 2})


func test_a_line_for_each_part_ticked_when_it_is_done() -> void:
	var lines := PlaceGoals.repair_lines(_lib())
	assert_eq(lines.map(func(l: Dictionary) -> bool: return l.done), [true, false, true, false])
	assert_true((lines[1].text as String).contains("3"), lines[1].text)
	assert_true((lines[3].text as String).contains("0 of 1"), lines[3].text)


func test_goals_show_only_at_the_place_and_only_while_unfinished() -> void:
	var s := StructureSync.new()
	s.repairs["library/repair"] = _lib()
	assert_eq(PlaceGoals.at(Vector3(2, 11, 2), s, null).lines.size(), 4)
	assert_eq(PlaceGoals.at(Vector3(40, 11, 2), s, null), {}, "not from afar")
	s.repairs["library/repair"].done = true
	assert_eq(PlaceGoals.at(Vector3(2, 11, 2), s, null), {})
	for i in 3:
		s.lamps["city/halls/lamp%d" % i] = {"cell": Vector3i(i * 8, 0, 0), "lit": false, "small": true, "marker": {}}
	assert_eq(PlaceGoals.at(Vector3(1, 1, 1), s, null), {}, "the first lamp is theirs to find")
	s.lamps["city/halls/lamp0"].lit = true
	assert_true(str(PlaceGoals.at(Vector3(1, 1, 1), s, null).lines[0].text).contains("1 of 3"))
	assert_eq(PlaceGoals.at(Vector3(1, 20, 1), s, null), {}, "not up in the streets")
	s.free()


func test_every_place_to_mend_has_a_title() -> void:
	for kind: String in ["library", "watchtower", "heart", "bridge", "light", "lamps"]:
		assert_true(Strings.has("goal.title." + kind), kind)


func test_the_card_comes_and_goes() -> void:
	var card := GoalCard.new()
	host.add_child(card)
	assert_false(card.is_showing())
	card.show_goals({"title": "T", "lines": PlaceGoals.repair_lines(_lib())})
	assert_true(card.is_showing())
	assert_true(card.words()[0].begins_with(GoalCard.TICK) and card.words()[1].begins_with(GoalCard.DOT))
	card.show_goals({})
	assert_false(card.is_showing())
	card.queue_free()


func test_big_moments_wait_their_turn_and_for_windows() -> void:
	var b := BannerCard.new()
	host.add_child(b)
	b.set_process(false)
	b.announce("one")
	b.announce("two")
	b.announce("two")
	b.step(0.1, true)
	assert_eq(b.showing(), "", "a window is open")
	b.step(0.1, false)
	assert_eq(b.showing(), "one")
	b.step(3.0, true)
	assert_eq(b.showing(), "one", "it does not run out behind a window")
	b.step(BannerCard.SECONDS + 0.1, false)
	b.step(0.1, false)
	assert_eq(b.showing(), "two")
	b.step(BannerCard.SECONDS + 0.1, false)
	b.step(0.1, false)
	assert_eq(b.showing(), "", "said once")
	b.queue_free()


func test_a_full_pack_is_noticed_before_the_block_is_lost() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.registry = reg
	var inv := Inventory.new(reg)
	assert_eq(c.no_room_for(TerrainGenerator.STONE, inv), "")
	for i in inv.slot_count():
		inv.add("bed", reg.max_stack("bed"))
	var gives := reg.drop_of(reg.item_for_block(TerrainGenerator.STONE))
	assert_eq(c.no_room_for(TerrainGenerator.STONE, inv), gives)
	assert_eq(c.no_room_for(TerrainGenerator.AIR, inv), "")
	inv.take_from(0, reg.max_stack("bed"))
	inv.add(gives, 1)
	assert_eq(c.no_room_for(TerrainGenerator.STONE, inv), "", "it goes on the pile there is")
	assert_true(Strings.has("dig.pack_full") and Strings.has("refused.no_space"))
	c.free()
