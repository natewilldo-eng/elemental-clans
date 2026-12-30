extends "res://tests/base_test.gd"
## Wild creatures (S3-6): placed from the seed by biome, shy, wander near home, fade out far from
## players, and become saved pets once tamed.

const SEED := 12345
const GUEST_ID := "0123456789abcdef0123456789abcdef"
const HOME := Vector3(0.5, 29, 0.5)


func _biomes(meadow: Array = ["cat"], grove: Array = ["moss_thing"]) -> Dictionary:
	return {"meadow": meadow, "grove": grove}


func test_same_seed_same_creatures_in_the_same_places() -> void:
	var a := WildSpawner.spots_near(SEED, Vector3.ZERO, 200.0, _biomes())
	var b := WildSpawner.spots_near(SEED, Vector3.ZERO, 200.0, _biomes())
	assert_eq(a, b, "deterministic")
	assert_true(a != WildSpawner.spots_near(777, Vector3.ZERO, 200.0, _biomes()), "another seed, other places")
	var keys := {}
	for s: Dictionary in a:
		assert_false(keys.has(s.key), "unique keys")
		keys[s.key] = true
		assert_true(WildSpawner.is_valid_key(s.key))
		assert_true(PetSync.is_valid_pet_id(s.key), "a wild key is a pet ID")
		assert_true(Vector2(s.pos.x, s.pos.z).length() >= WildSpawner.SPAWN_CLEAR, "not in the spawn clearing")
		assert_near(s.pos.y, TerrainGenerator.height_at(SEED, floori(s.pos.x), floori(s.pos.z)) + 1.05, 0.001, "on the ground")


func test_remembered_regions_give_the_same_creatures() -> void:
	var species := WildSpawner.by_biome(PetSpecies.load_all())
	var known := {}
	for at in [Vector3.ZERO, Vector3(60, 0, -40), Vector3(300, 0, 300), Vector3.ZERO]:
		assert_eq(WildSpawner.spots_near(SEED, at, 80.0, species, known), WildSpawner.spots_near(SEED, at, 80.0, species))
	assert_true(known.size() > 0)


func test_creatures_only_live_in_their_own_biome() -> void:
	var meadow := 0
	var grove := 0
	for s: Dictionary in WildSpawner.spots_near(SEED, Vector3.ZERO, 260.0, _biomes()):
		var in_grove := TerrainGenerator.is_grove(SEED, floori(s.pos.x), floori(s.pos.z))
		assert_eq(s.biome, "grove" if in_grove else "meadow")
		assert_eq(s.species, "moss_thing" if in_grove else "cat")
		if in_grove:
			grove += 1
		else:
			meadow += 1
	assert_true(meadow > 0 and grove > 0, "both biomes have creatures (%d, %d)" % [meadow, grove])
	# A biome with no species gets no creatures.
	for s: Dictionary in WildSpawner.spots_near(SEED, Vector3.ZERO, 260.0, {"meadow": ["cat"]}):
		assert_eq(s.biome, "meadow")


func test_enough_creatures_for_every_player_to_tame_five() -> void:
	# Eight players (the most a world takes) times the five that come along, all within a walk of the spawn.
	var species := WildSpawner.by_biome(PetSpecies.load_all())
	for world_seed in [SEED, 777, 1, 2, 3]:
		var n := WildSpawner.spots_near(world_seed, Vector3.ZERO, 160.0, species).size()
		assert_true(n >= MultiplayerManager.MAX_CLIENTS * PetSync.MAX_ACTIVE, "seed %d: %d creatures near the spawn" % [world_seed, n])


func test_wild_brain_is_shy_wanders_near_home_and_goes_home() -> void:
	var b := PetBrain.new()
	var home := Vector3(50, 30, 50)
	b.wild_home = home
	# A player walks right up: it backs away.
	var o := b.decide(home, [home + Vector3(1, 0, 0)], 0.1)
	assert_eq(o.pose, "walk")
	assert_true((o.target as Vector3).x < home.x, "away from the player")
	# Nobody about: it heads home, then rests there.
	o = b.decide(home + Vector3(5, 0, 0), [], 0.1)
	assert_eq(o.target, home)
	o = b.decide(home, [], 0.1)
	assert_eq(o.target, null)
	# A player some way off: it wanders, never far from home, and is never lost.
	var pos := home
	for i in 2000:
		o = b.decide(pos, [home + Vector3(15, 0, 0)], 0.1)
		if o.target is Vector3:
			var step := ((o.target as Vector3) - pos)
			step.y = 0.0
			pos += step.limit_length(float(o.speed) * 0.1)
		assert_true(Vector2(pos.x - home.x, pos.z - home.z).length() <= PetBrain.WILD_ROAM + 0.5, "stays near home")
	assert_eq(b.state_name(), "following", "a wild creature is never lost")
	assert_true(pos.distance_to(home) > 0.1, "it did wander")


func _host(at: Vector3) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	host.add_child(c)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = at
	var s := PetSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	s.player_positions = func() -> Array: return [body.global_position]
	host.add_child(s)
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest", "id": GUEST_ID}
	s.world_seed = SEED
	s.setup(c, HOME, null, 1)
	return {"c": c, "s": s, "body": body, "mm": mm, "sent": sent}


func _free(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.s.free()
	h.body.free()
	h.c.free()


func test_host_makes_creatures_near_players_and_fades_them_far_away() -> void:
	var h := _host(Vector3(0, 30, 0))
	var s: PetSync = h.s
	var r: Array = s.update_wild([Vector3.ZERO])
	assert_true(r[0] > 0, "creatures appear near the player")
	assert_eq(s.wild_count(), r[0])
	assert_eq(s.pet_count(), 1, "Biscuit")
	assert_true(h.sent.any(func(m: Array) -> bool: return m[1] == &"pet_state" and m[2][6] == true), "guests see wild ones")
	assert_eq(s.update_wild([Vector3.ZERO]), [0, 0], "nothing new the second time")
	var far := Vector3(5000, 30, 5000)
	var old: Array = s.pets.values().filter(func(p: PetSync.Pet) -> bool: return p.wild).map(func(p: PetSync.Pet) -> WeakRef: return weakref(p))
	r = s.update_wild([far])
	assert_true(r[1] > 0, "the old ones faded out")
	assert_true(old.size() > 0 and old.all(func(p: WeakRef) -> bool: return p.get_ref() == null or (p.get_ref() as PetSync.Pet).body.is_queued_for_deletion()))
	assert_true(old.all(func(p: WeakRef) -> bool: return p.get_ref() == null or (p.get_ref() as PetSync.Pet).brain.event.get_connections().is_empty()), "nothing keeps them (S6-25)")
	for p: PetSync.Pet in s.pets.values():
		if p.wild:
			assert_true(Vector2(p.brain.wild_home.x - far.x, p.brain.wild_home.z - far.z).length() <= PetSync.WILD_NEAR + 1.0)
	assert_true(h.sent.any(func(m: Array) -> bool: return m[1] == &"pet_removed"), "guests are told")
	assert_true(s.wild_count() <= PetSync.MAX_WILD)
	_free(h)


func test_wild_creatures_are_shy_until_tamed_then_a_saved_pet() -> void:
	var h := _host(Vector3(0, 30, 0))
	var s: PetSync = h.s
	s.update_wild([Vector3.ZERO])
	var w: PetSync.Pet = null
	for p: PetSync.Pet in s.pets.values():
		if p.wild and p.species.id == "cat":
			w = p
			break
	assert_true(w != null)
	assert_eq(w.pet_name, Strings.t(w.species.name_key), "named after its species")
	h.body.global_position = w.body.global_position + Vector3(1, -0.5, 0)
	assert_eq(s.handle_interact(2, "", w.id), "shy")
	assert_false(w.sitting)
	assert_true(s.to_save().all(func(d: Dictionary) -> bool: return d.id != w.id), "wild ones are not saved")
	h.c.inventories[2] = Inventory.new(h.c.registry)
	h.c.inventories[2].add("catnip", 1)
	assert_eq(s.handle_interact(2, "catnip", w.id), "claimed")
	assert_false(w.wild, "tamed")
	assert_eq(w.brain.wild_home, null)
	assert_true(s.tamed_keys.has(w.id))
	var saved: Array = s.to_save().filter(func(d: Dictionary) -> bool: return d.id == w.id)
	assert_eq(saved.size(), 1, "saved from now on")
	assert_eq(saved[0].wild_key, w.id)
	# Far away it is not faded out, and its spot never fills again.
	var r: Array = s.update_wild([Vector3(5000, 30, 5000)])
	assert_true(s.pets.has(w.id), "a tamed pet is never removed")
	var env := WorldSaver.make_envelope(h.c.edit_log, null, {}, s.to_save())
	var key := w.id
	_free(h)
	var back := WorldSaver.pets_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(env))).envelope, 0.0)
	var h2 := _host(Vector3(0, 30, 0))
	h2.s.free()
	var s2 := PetSync.new()
	host.add_child(s2)
	s2.world_seed = SEED
	s2.setup(h2.c, HOME, null, 1, back)
	h2.s = s2
	assert_true(s2.pets.has(key) and not s2.pet(key).wild, "comes back as a pet")
	assert_true(s2.tamed_keys.has(key))
	s2.update_wild([Vector3.ZERO])
	assert_false(s2.pet(key).wild, "its spot does not make a second wild one")
	_free(h2)


func test_a_released_pet_lives_in_the_wild_again_and_remembers_its_name() -> void:
	var h := _host(Vector3(0, 30, 0))
	var s: PetSync = h.s
	s.update_wild([Vector3.ZERO])
	var p: PetSync.Pet = s.pets.values().filter(func(q: PetSync.Pet) -> bool: return q.wild)[0]
	var key := p.id
	var species := p.species.id
	var coat := p.coat
	assert_eq(s._tame(p, 2), "claimed")
	assert_eq(s.handle_command(2, key, "rename", "Juniper"), "renamed")
	assert_eq(s.handle_command(1, key, "release"), "not_yours")
	p.brain.machine.state = PetStateMachine.State.INJURED
	assert_eq(s.handle_command(2, key, "release"), "away", "not while it is hurt")
	p.brain.machine.state = PetStateMachine.State.FOLLOWING
	assert_eq(s.handle_command(2, key, "release"), "released")
	assert_eq(s.owned_count(2), 0, "room for another")
	assert_false(s.pets.has(key))
	assert_true(h.sent.any(func(m: Array) -> bool: return m[1] == &"pet_removed" and m[2] == [key]), "guests are told")
	assert_eq(s.handle_command(2, key, "release"), "no_pet", "only once")
	# Saved, and back at its spot for whoever comes by.
	var saved: Variant = JSON.parse_string(JSON.stringify(s.freed))
	s.load_freed(saved)
	s.update_wild([Vector3.ZERO])
	var again: PetSync.Pet = s.pets.get(key)
	assert_true(again != null and again.wild, "it lives there again")
	assert_eq([again.species.id, again.coat], [species, coat], "the same creature")
	assert_eq(again.owner_name, "")
	assert_eq(s._tame(again, 2), "claimed")
	assert_eq(again.pet_name, "Juniper", "it remembers its name")
	assert_eq(s.freed, {})
	s.load_freed({key: 5, "bad": "Pip", 3: "Pip"})
	assert_eq(s.freed, {}, "nonsense is skipped")
	s.load_freed("x")
	_free(h)


func test_biscuit_released_waits_in_the_meadow_for_a_new_friend() -> void:
	var h := _host(Vector3(200, 30, 0))
	var s: PetSync = h.s
	var cat := s.first
	assert_eq(s._tame(cat, 2), "claimed")
	cat.body.global_position = Vector3(200, 30, 2)
	assert_eq(s.handle_command(2, cat.id, "release"), "released_meadow")
	assert_true(s.pets.has(cat.id) and not cat.is_owned() and not cat.wild, "still a pet, nobody's")
	assert_true(cat.body.global_position.distance_to(HOME) < 8.0, "in the meadow")
	assert_true(cat.brain.sitting)
	assert_eq(s.to_save().size(), 1, "saved")
	assert_eq(s.owned_count(2), 0)
	assert_eq(s._tame(cat, 2), "claimed", "and can be befriended again")
	_free(h)


func test_releasing_is_asked_twice() -> void:
	var h := _host(Vector3(0, 30, 0))
	var s: PetSync = h.s
	s._tame(s.first, 2)
	var panel := PetsPanel.new()
	panel.setup(s)
	host.add_child(panel)
	panel.open_release(s.first.id)
	assert_true(panel._release_box.visible)
	assert_true(s.first.is_owned(), "nothing happens before a yes")
	var buttons := panel._release_box.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), 2)
	(buttons[0] as Button).pressed.emit()
	assert_false(panel._release_box.visible)
	assert_true(s.first.is_owned(), "kept")
	panel.free()
	_free(h)


func test_format_6_saves_migrate() -> void:
	var env := {"format_version": 6, "saved_unix": 0, "world": {}, "pets": [{"id": "p1", "species": "cat", "name": ""}]}
	var r := WorldSave.migrate(env)
	assert_true(r.ok)
	assert_eq(r.envelope.format_version, WorldSave.FORMAT_VERSION)
	assert_eq(r.envelope.pets[0].wild_key, "")


func test_clients_add_and_remove_wild_creatures() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var s := PetSync.new()
	host.add_child(s)
	s.setup(c, HOME, null, 0)
	s.pet_state("w1_2_0", "cat", "Cat", "following", false, "", true)
	assert_true(s.pet("w1_2_0").wild)
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Cat", "", "", ["catnip"], true),
		Strings.t("ui.interact.wild_pet", {"name": "Cat", "player": ""}))
	s.pet_removed("w1_2_0")
	assert_false(s.pets.has("w1_2_0"))
	s.pet_state("w1_2_99", "cat", "Cat", "following", false, "", true)
	assert_false(s.pets.has("w1_2_99"), "not a real spot key")
	s.free()
	c.free()


func test_wild_creatures_worked_out_aside_are_the_same_ones() -> void:
	var one := _host(Vector3(0, 30, 0))
	var at_once: PetSync = one.s
	at_once.update_wild([Vector3.ZERO])
	var two := _host(Vector3(0, 30, 0))
	var aside: PetSync = two.s
	aside.look_aside = true
	assert_eq(aside.update_wild([Vector3.ZERO]), [0, 0], "not known yet")
	var calls := 0
	while aside.wild_count() < at_once.wild_count() and calls < 2000:
		assert_true(aside.update_wild([Vector3.ZERO])[0] <= 1, "one at a time")
		calls += 1
		OS.delay_msec(1)
	var a := at_once.pets.keys()
	var b := aside.pets.keys()
	a.sort()
	b.sort()
	assert_eq(b, a, "the same creatures")
	assert_eq(aside.update_wild([Vector3.ZERO]), [0, 0], "and no more")
	_free(one)
	_free(two)
