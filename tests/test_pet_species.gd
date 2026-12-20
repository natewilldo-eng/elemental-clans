extends "res://tests/base_test.gd"
## PetSpecies: every file in data/pets loads cleanly, bad data falls back safely, and a cat built from
## data is the same Biscuit as before Spike 3.


func test_every_species_file_loads_without_problems() -> void:
	var all := PetSpecies.load_all()
	assert_true(all.has("cat"), "the cat exists")
	var reg := ItemRegistry.load_file()
	for id: String in all:
		var s: PetSpecies = all[id]
		assert_eq(s.problems, [] as Array[String], "%s has no problems" % id)
		assert_true(Strings.has(s.name_key) and Strings.has(s.default_name_key), "%s has names" % id)
		assert_true(s.run_speed >= s.walk_speed, "%s runs at least as fast as it walks" % id)
		assert_true(not s.treats.is_empty() or s.taming_method != "food", "%s, tamed by food, has a treat" % id)
		for item in s.treats:
			assert_true(reg.has_item(item), "%s's treat %s is a real item" % [id, item])


func test_the_cat_is_biscuit_as_before() -> void:
	var cat := PetSpecies.load_id("cat")
	assert_eq(cat.walk_speed, PetBrain.WALK_SPEED)
	assert_eq(cat.run_speed, PetBrain.RUN_SPEED)
	assert_eq(cat.jump_velocity, 7.0)
	assert_eq(cat.size, 1.0)
	assert_eq(cat.treats, ["catnip"] as Array[String])
	assert_eq([cat.ears, cat.tail, cat.home_biome, cat.taming_method], ["pointed", "long", "meadow", "food"])
	assert_eq(Strings.t(cat.default_name_key), "Biscuit")
	# The old hard-coded colours, to within one step of a #rrggbb value.
	var old := {"fur": Color(0.86, 0.5, 0.22), "chest": Color(0.96, 0.88, 0.74), "eyes": Color(0.15, 0.12, 0.1),
		"nose": Color(0.9, 0.55, 0.55)}
	for part: String in old:
		var c: Color = cat.get(part)
		assert_true(c.is_equal_approx(old[part]) or absf(c.r - old[part].r) + absf(c.g - old[part].g) + absf(c.b - old[part].b) < 0.02,
			"%s colour unchanged" % part)


func test_bad_data_falls_back_to_a_cat_and_says_why() -> void:
	var s := PetSpecies.from_dict({"format_version": 1, "id": "odd", "name_key": "no.such.key", "size": 99,
		"speeds": {"walk": 6, "run": 2}, "look": {"fur": "orange", "ears": "square"}, "taming": {"method": "magic"}}, "odd")
	assert_eq(s.id, "odd")
	assert_eq(s.name_key, "pet.species.cat", "unknown string key")
	assert_eq(s.size, 1.0, "size out of range")
	assert_eq(s.walk_speed, 6.0)
	assert_eq(s.run_speed, PetBrain.RUN_SPEED, "running slower than walking is refused")
	assert_eq(s.fur, PetSpecies.new().fur, "not a colour")
	assert_eq(s.ears, "pointed")
	assert_eq(s.taming_method, "food")
	assert_true(s.problems.size() >= 7, "every problem listed (%s)" % [s.problems])
	assert_eq(PetSpecies.from_dict(null, "x").id, "x", "not even an object")
	assert_true(PetSpecies.from_dict({"format_version": 1, "id": "dog"}, "cat").problems.has("id dog does not match its file name cat"))


func test_a_body_takes_its_species_shape_and_size() -> void:
	var s := PetSpecies.load_id("cat")
	s.size = 1.5
	s.ears = "floppy"
	s.tail = "bushy"
	var body := PetBody.new()
	body.setup(false, null, s)
	host.add_child(body)
	assert_eq(body.species, s)
	assert_eq(body._visual.scale, Vector3.ONE * 1.5)
	var shape: CollisionShape3D = body.get_child(0)
	assert_eq((shape.shape as BoxShape3D).size, Vector3(0.36, 0.42, 0.36) * 1.5)
	body.free()
	var plain := PetBody.new()
	plain.setup(false, null)
	host.add_child(plain)
	assert_eq(plain.species.id, "cat", "a body with no species is a cat")
	plain.free()


func test_the_brain_and_the_prompt_use_the_species() -> void:
	var b := PetBrain.new()
	b.walk_speed = 3.0
	b.run_speed = 4.0
	var near := b.decide(Vector3.ZERO, [Vector3(6, 0, 0)], 0.1)
	assert_eq(near.speed, 3.0)
	var far := b.decide(Vector3.ZERO, [Vector3(20, 0, 0)], 0.1)
	assert_eq(far.speed, 4.0)
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Rex", "", "stick", ["stick"]),
		Strings.t("ui.interact.treat_pet", {"name": "Rex", "player": "", "item": "stick"}))
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Rex", "", "catnip", ["stick"]),
		Strings.t("ui.interact.stay_pet", {"name": "Rex", "player": ""}), "not this species' treat")
