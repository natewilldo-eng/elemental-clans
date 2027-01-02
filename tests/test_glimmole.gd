extends "res://tests/base_test.gd"
## S8-8: the glimmole, the creature of the caves: where it lives, how it looks, and that it can always be found again.

const SEEDS := [12345, 777]


func test_it_lives_in_every_cave_and_nowhere_else() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var by := WildSpawner.by_biome(PetSpecies.load_all())
	for s: int in SEEDS:
		var caves := Caves.near(s, Vector2.ZERO, 900.0)
		assert_true(caves.size() >= 2, "caves in seed %d: %d" % [s, caves.size()])
		for c: Dictionary in caves.slice(0, 4):
			var rx := floori(float(c.center.x) / WildSpawner.REGION)
			var rz := floori(float(c.center.y) / WildSpawner.REGION)
			var spots := WildSpawner.spots_in_region(s, rx, rz, by).filter(func(o: Dictionary) -> bool: return o.species == "glimmole")
			assert_true(spots.size() >= 2 and spots.size() <= WildSpawner.CAVE_SLOTS, "%s: %d" % [c.id, spots.size()])
			assert_eq(spots, WildSpawner.spots_in_region(s, rx, rz, by).filter(func(o: Dictionary) -> bool: return o.species == "glimmole"))
			for o: Dictionary in spots:
				var feet := Vector3i((o.pos as Vector3).floor())
				assert_false(BuildingController.is_solid(TerrainGenerator.block_at(s, feet.x, feet.y, feet.z)), "not in the rock")
				assert_true(BuildingController.is_solid(TerrainGenerator.block_at(s, feet.x, feet.y - 1, feet.z)), "on the floor")
				assert_eq(Caves.at(s, o.pos).get("id"), c.id)
				assert_true(WildSpawner.is_valid_key(o.key) and WildSpawner.has_spot(s, o.key, "glimmole", by))
				assert_false(WildSpawner.has_spot(s, o.key, "cat", by))
			# Somebody built there: the cave is not in this world, nor are they.
			Caves.close([c.id])
			assert_true(WildSpawner.spots_in_region(s, rx, rz, by).all(func(o: Dictionary) -> bool: return o.species != "glimmole"))
			Caves.close([])
		var plain := WildSpawner.spots_near(s, Vector3.ZERO, 300.0, by).filter(func(o: Dictionary) -> bool: return o.species == "glimmole")
		for o: Dictionary in plain:
			assert_false(Caves.at(s, o.pos).is_empty())
	assert_false(WildSpawner.is_valid_key("w1_1_%d" % (WildSpawner.SLOTS + WildSpawner.SLOTS * WildSpawner.PACK_MAX + WildSpawner.CAVE_SLOTS + WildSpawner.STORM_SLOTS + WildSpawner.BELL_SLOTS + WildSpawner.HOAR_SLOTS + WildSpawner.SAND_SLOTS + WildSpawner.UNDER_SLOTS)))


func test_the_others_live_where_they_did() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var by := WildSpawner.by_biome(PetSpecies.load_all())
	var before := by.duplicate()
	before.erase("cave")
	var now := WildSpawner.spots_near(12345, Vector3(560, 0, -200), 200.0, by).filter(func(o: Dictionary) -> bool: return o.species != "glimmole")
	assert_eq(now, WildSpawner.spots_near(12345, Vector3(560, 0, -200), 200.0, before))


func test_its_look() -> void:
	var s := PetSpecies.load_id("glimmole")
	assert_eq(s.problems, [])
	assert_true(s.has_crystals and s.glows)
	assert_false(PetSpecies.load_id("mosspuff").has_crystals)
	var reg := ItemRegistry.load_file()
	for item: String in s.treats + PetCare.data().finds.cave:
		assert_true(reg.has_item(item), item)
	var body := PetBody.new()
	body.species = s
	host.add_child(body)
	body.free()
	for key: String in ["pet.species.glimmole", "pet.default_name.glimmole", "pet.treat.glimmole", "booklet.hint.glimmole"]:
		assert_true(Strings.t(key) != key)
