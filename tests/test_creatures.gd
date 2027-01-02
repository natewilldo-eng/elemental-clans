extends "res://tests/base_test.gd"
## S3-8: the meadow hopper, the moss puff and the wild dog: their data, looks, movement, where they
## live, packs, the night glow, lanterns, and the dog that trots ahead.

const SEED := 12345


func test_the_new_species_are_set_up_their_own_way() -> void:
	var all := PetSpecies.load_all()
	for id in ["cat", "hopper", "mosspuff", "wild_dog"]:
		assert_true(all.has(id), id)
		assert_eq((all[id] as PetSpecies).problems, [], id)
		assert_true(Strings.has(all[id].name_key) and Strings.has(all[id].default_name_key), id)
		assert_true((all[id] as PetSpecies).coats.size() >= 4, id + " has several coats")
	var hop: PetSpecies = all.hopper
	assert_eq([hop.home_biome, hop.taming_method, hop.treats, hop.gait, hop.ears, hop.build], ["meadow", "food", ["clover"], "hop", "long", "compact"])
	assert_true(hop.walk_speed > all.cat.walk_speed, "quick")
	var moss: PetSpecies = all.mosspuff
	assert_eq([moss.home_biome, moss.taming_method, moss.gait, moss.build, moss.ears], ["grove", "patience", "waddle", "round", "round"])
	assert_true(moss.glows and moss.drawn_to_light)
	var dog: PetSpecies = all.wild_dog
	assert_eq([dog.home_biome, dog.taming_method, dog.follow_style, dog.pack, dog.build], ["meadow", "fetch", "ahead", 3, "sturdy"])
	assert_false(all.cat.glows)
	assert_eq(all.cat.build, "slim", "the cat is unchanged")


func test_each_lives_only_in_its_own_biome_and_dogs_in_packs() -> void:
	var biomes := WildSpawner.by_biome(PetSpecies.load_all())
	var counts := {}
	var dogs_by_spot := {}
	for s: Dictionary in WildSpawner.spots_near(SEED, Vector3.ZERO, 400.0, biomes):
		if s.biome == WildSpawner.CAVE or s.biome == WildSpawner.UNDER:
			continue  # (under any of them: test_glimmole.gd, test_underhaven_home.gd)
		counts[s.species] = counts.get(s.species, 0) + 1
		var in_grove := TerrainGenerator.is_grove(SEED, floori(s.pos.x), floori(s.pos.z))
		assert_eq(s.species == "mosspuff", in_grove, "%s at %s" % [s.species, s.pos])
		assert_true(WildSpawner.is_valid_key(s.key))
		if s.species == "wild_dog":
			var parts: PackedStringArray = (s.key as String).substr(1).split("_")
			var slot := int(parts[2])
			var leader_slot := slot if slot < WildSpawner.SLOTS else (slot - WildSpawner.SLOTS) / WildSpawner.PACK_MAX
			var pack_key := "%s_%s_%d" % [parts[0], parts[1], leader_slot]
			if not dogs_by_spot.has(pack_key):
				dogs_by_spot[pack_key] = []
			dogs_by_spot[pack_key].append(s.pos)
	for id in ["cat", "hopper", "wild_dog", "mosspuff"]:
		assert_true(counts.get(id, 0) > 0, "%s lives here (%s)" % [id, counts])
	var packs := 0
	for k: String in dogs_by_spot:
		var members: Array = dogs_by_spot[k]
		if members.size() > 1:
			packs += 1
		for m: Vector3 in members:
			assert_true(Vector2(m.x - members[0].x, m.z - members[0].z).length() < 6.0, "a pack stays together")
	assert_true(packs > 0, "dogs roam in packs")
	# Old keys still work, and weights pick some kinds more often.
	assert_true(WildSpawner.is_valid_key("w1_2_0") and WildSpawner.is_valid_key("w1_2_%d" % WildSpawner.pack_slot(2, 3)))
	assert_false(WildSpawner.is_valid_key("w1_2_%d" % (WildSpawner.SLOTS * (WildSpawner.PACK_MAX + 1) + WildSpawner.CAVE_SLOTS + WildSpawner.STORM_SLOTS + WildSpawner.BELL_SLOTS + WildSpawner.HOAR_SLOTS + WildSpawner.SAND_SLOTS + WildSpawner.UNDER_SLOTS)))
	var picks := {"a": 0, "b": 0}
	for i in 100:
		picks[WildSpawner._pick([{"id": "a", "weight": 3.0, "pack": 1}, "b"], i / 100.0).id] += 1
	assert_eq(picks, {"a": 75, "b": 25})


func _body(species_id: String) -> PetBody:
	var b := PetBody.new()
	b.setup(false, null, PetSpecies.load_id(species_id), 1)
	host.add_child(b)
	return b


func test_bodies_are_built_from_their_species() -> void:
	var cat := _body("cat")
	var hop := _body("hopper")
	var moss := _body("mosspuff")
	var dog := _body("wild_dog")
	var h := func(b: PetBody) -> float: return ((b.get_child(0) as CollisionShape3D).shape as BoxShape3D).size.y
	assert_near(h.call(cat), 0.42, 0.001, "the cat's collision is unchanged")
	assert_true(h.call(dog) > h.call(cat) and h.call(hop) < h.call(cat), "a dog stands taller, a hopper lower")
	assert_eq(hop._visual.ears.size(), 2)
	assert_true(hop._visual.ears[0].mesh.get_aabb().size.y > cat._visual.ears[0].mesh.get_aabb().size.y * 1.5, "long ears")
	assert_eq(dog.coat, 1)
	var painted: PackedColorArray = dog._visual.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(painted[0].is_equal_approx(dog.species.coat(1).fur) or absf(painted[0].r - dog.species.coat(1).fur.r) < 0.01, "drawn in its coat")
	for b in [cat, hop, moss, dog]:
		b.free()


func test_a_hopper_bounds_and_a_moss_puff_waddles() -> void:
	var hop := _body("hopper")
	hop.pose = "walk"
	hop._speed = 3.0
	var highest := 0.0
	for i in 40:
		hop._animate(0.05)
		highest = maxf(highest, hop._visual.position.y)
	assert_true(highest > 0.08, "it bounds along")
	var moss := _body("mosspuff")
	moss.pose = "walk"
	moss._speed = 2.0
	var roll := 0.0
	for i in 40:
		moss._animate(0.05)
		roll = maxf(roll, absf(moss._visual.rotation.z))
	assert_true(roll > 0.05, "it rolls side to side")
	var cat := _body("cat")
	cat.pose = "walk"
	cat._speed = 3.0
	for i in 40:
		cat._animate(0.05)
		assert_eq(cat._visual.position.y, 0.0, "the cat trots as before")
	for b in [hop, moss, cat]:
		b.free()


func test_moss_puffs_glow_softly_at_night() -> void:
	assert_eq(PetBody.night_from_hour(12.0), 0.0)
	assert_eq(PetBody.night_from_hour(23.0), 1.0)
	assert_eq(PetBody.night_from_hour(2.0), 1.0)
	assert_near(PetBody.night_from_hour(19.0), 0.5, 0.001)
	assert_near(PetBody.night_from_hour(6.0), 0.5, 0.001)
	var moss := _body("mosspuff")
	var cat := _body("cat")
	var was := PetBody.night
	PetBody.night = 1.0
	moss._animate(0.05)
	cat._animate(0.05)
	assert_true(moss._visual.glow.emission_energy_multiplier > 0.2, "glows at night")
	assert_eq(cat._visual.glow.emission_energy_multiplier, 0.0, "cats don't")
	PetBody.night = 0.0
	moss._animate(0.05)
	assert_eq(moss._visual.glow.emission_energy_multiplier, 0.0, "not by day")
	PetBody.night = was
	moss.free()
	cat.free()


func test_moss_puffs_gather_by_lanterns_after_dark() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var s := PetSync.new()
	host.add_child(s)
	s.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	s.world_seed = SEED
	s.setup(c, Vector3(0.5, 29, 0.5), null, 1)
	var home := Vector3(300.5, 30, 300.5)
	var puff := s._add_wild({"key": "w6_6_0", "pos": home, "species": "mosspuff", "coat_roll": 0})
	s._on_edit({"x": 308, "y": 30, "z": 300, "id": BlockLibrary.LANTERN})
	s._on_edit({"x": 340, "y": 30, "z": 300, "id": BlockLibrary.LANTERN})  # too far
	var was := PetBody.night
	PetBody.night = 1.0
	s.update_wild([home])
	assert_eq(puff.brain.lure, Vector3(308.5, 30, 300.5), "the nearest lantern in reach")
	var pos := home
	for i in 1500:
		var o := puff.brain.decide(pos, [home + Vector3(20, 0, 0)], 0.1)
		if o.target is Vector3:
			var step: Vector3 = o.target - pos
			step.y = 0.0
			pos += step.limit_length(float(o.speed) * 0.1)
	assert_true(Vector2(pos.x - 308.5, pos.z - 300.5).length() <= PetBrain.WILD_ROAM + 0.5, "it wandered over to the light")
	PetBody.night = 0.0
	s.update_wild([home])
	assert_eq(puff.brain.lure, null, "by day it stays home")
	PetBody.night = 1.0
	s._on_edit({"x": 308, "y": 30, "z": 300, "id": TerrainGenerator.AIR})
	s.update_wild([home])
	assert_eq(puff.brain.lure, null, "the lantern was taken away")
	PetBody.night = was
	s.free()
	c.free()


func test_a_tamed_dog_trots_ahead_and_checks_back() -> void:
	var b := PetBrain.new()
	b.follow_style = "ahead"
	var me := Vector3.ZERO
	var dog := Vector3(-2, 0, 0)
	var ahead_seen := false
	var back_seen := false
	for i in 300:  # 15 seconds walking along +x
		me += Vector3(5.0 * 0.05, 0, 0)
		var o := b.decide(dog, [me], 0.05, me)
		if o.target is Vector3:
			if (o.target as Vector3).x > me.x + 2.0:
				ahead_seen = true
			elif i * 0.05 > PetBrain.CHECK_BACK_EVERY and (o.target as Vector3).is_equal_approx(me):
				back_seen = true
			var step: Vector3 = o.target - dog
			dog += step.limit_length(float(o.speed) * 0.05)
	assert_true(ahead_seen, "goes on ahead")
	assert_true(back_seen, "comes back to check")
	assert_eq(b.state_name(), "following")
	var still := PetBrain.new()
	still.follow_style = "ahead"
	var o2 := still.decide(Vector3(6, 0, 0), [Vector3.ZERO], 0.05, Vector3.ZERO)
	assert_eq(o2.target, Vector3.ZERO, "a player standing still: it comes to them")


func test_clover_comes_from_grass_and_messages_fit_the_species() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.bonus_drop("grass_block").get("item"), "clover")
	assert_true(reg.has_item("clover"))
	assert_true(ItemIcons.icon_for("clover", reg) != null)
	assert_eq(PetSync.event_text("claimed", "Pip", "Ana", "hopper"), Strings.t("pet.claimed", {"name": "Pip", "player": "Ana"}))
	assert_eq(PetSync.event_text("claimed", "Biscuit", "Ana", "cat"), Strings.t("pet.claimed.cat", {"name": "Biscuit", "player": "Ana"}))
	assert_false(Strings.t("pet.claimed.cat").is_empty())
	assert_false("catnip" in Strings.t("pet.claimed"), "only cats roll in catnip")
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Pip", "", "clover", ["clover"], true, "food"),
		Strings.t("ui.interact.treat_pet", {"name": "Pip", "player": "", "item": "clover"}))
