extends "res://tests/base_test.gd"
## S6-23: words and chests that only the Dawn Lens shows.

const PLACES := ["watchtower", "library", "shrine", "lighthouse", "ruinwood/heart"]


func _reg() -> ItemRegistry:
	return ItemRegistry.load_file()


func test_they_stand_in_free_places_against_a_wall() -> void:
	var reg := _reg()
	for id: String in PLACES:
		var s := StructurePlacer.structure(id)
		assert_true(s != null, id)
		var taken := {}
		var hidden := 0
		for m: Dictionary in s.markers:
			if not m.type in ["repair", "rebuild", "beam"]:
				assert_false(taken.has(m.pos), "%s: two things at %s" % [id, m.pos])
				taken[m.pos] = true
			if not m.get("hidden", false):
				continue
			hidden += 1
			var here := s.block_at(m.pos)
			assert_true(here <= TerrainGenerator.AIR, "%s %s is free" % [id, m.id])
			assert_true(BuildingController.is_solid(s.block_at(m.pos + Vector3i.DOWN)), "%s %s has a floor" % [id, m.id])
			if m.type == "inscription":
				assert_true(BuildingController.is_solid(s.block_at(m.pos + StructureSync._wall_dir(m))), id + " has a wall")
				assert_true(Strings.has(m.text) and Strings.has(m.title), m.text)
			for item: String in m.get("loot", {}):
				assert_true(reg.has_item(item), item)
		assert_eq(hidden, 1 if id == "watchtower" else 2, id)


func test_the_chest_is_there_only_in_the_light() -> void:
	var reg := _reg()
	var c := BuildingController.new()
	c.setup(0, reg, Inventory.new(reg))
	host.add_child(c)
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(0, c, 1)
	var p := StructurePlacer._placement("somewhere/shrine", StructurePlacer.structure("shrine"), Vector3i(4000, 90, 4000))
	s.add_placement(p)
	var key := "somewhere/shrine/dawn"
	var at: Vector3 = s.spots[key].center
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = at + Vector3(0, 0, 1.5)
	s.player_for = func(_peer: int) -> Node3D: return body
	assert_false((s._chests[key] as Node3D).visible)
	assert_eq(s.hidden_near(at, 5.0), "somewhere/shrine", "the lens grows warm")
	assert_eq(s.hidden_near(at + Vector3(50, 0, 0), 12.0), "")
	assert_eq(s.handle_open(1, key).error, "unknown", "nothing from a dark one")
	assert_true(s.reveal_near(at, 8.0).has(key))
	assert_true((s._chests[key] as Node3D).visible)
	var eye := at + Vector3(0, 1.2, 1.5)
	assert_eq(s.spot_in_view(eye, (at - eye).normalized()).get("key"), key)
	var r := s.handle_open(1, key)
	assert_true(r.ok, str(r.error))
	assert_eq((c.inventories[1] as Inventory).count("skystone"), 4)
	assert_eq(s.handle_open(1, key).error, "opened")
	s._mark_opened(key)
	s._process(StructureSync.REVEAL_SECONDS + 1.0)
	assert_false((s._chests[key] as Node3D).visible)
	assert_false(s.hidden_near(at, 1.0) != "", "had already")
	s.free()
	c.free()
	body.free()


func test_the_badges() -> void:
	var r := Booklet.empty()
	assert_false(Booklet.badges(r).has("morning_finder"))
	Booklet.add(r, "dawn", "shrine")
	assert_true(Booklet.badges(r).has("morning_finder"))
	for k: String in ["library", "lighthouse", "heart"]:
		Booklet.add(r, "dawn", k)
	assert_true(Booklet.badges(r).has("morning_keeper"))
