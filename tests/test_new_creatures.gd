extends "res://tests/base_test.gd"
## S5-8: the creatures of the coast and Ruinwood: where they live, how each is won over, swimming, flying,
## and that none of them can be lost for good.

const NEW := {"tidewhisk": ["coast", "fetch"], "skerrel": ["coast", "patience"], "vinetail": ["ruinwood", "return"], "duskwing": ["ruinwood", "food"]}
const GUEST_ID := "0123456789abcdef0123456789abcdef"
const SEEDS := [12345, 1, 777]


func test_each_has_its_biome_and_its_own_way() -> void:
	var reg := ItemRegistry.load_file()
	for id: String in NEW:
		var s := PetSpecies.load_id(id)
		assert_eq(s.problems, [], id)
		assert_eq([s.home_biome, s.taming_method], NEW[id], id)
		for item: String in s.treats + ([s.gift] if s.gift != "" else []):
			assert_true(reg.has_item(item), item)
	var bad := PetSpecies.from_dict({"look": {"wings": "jet"}, "swims": "yes", "wild": {"high_ground": -4}})
	assert_eq([bad.wings, bad.swims, bad.high_ground], ["", false, 0])


func test_they_live_where_they_should() -> void:
	TerrainGenerator.use_version(6)
	var species := PetSpecies.load_all()
	var by := WildSpawner.by_biome(species)
	var seen := {}
	for s: int in SEEDS:
		for spot: Dictionary in WildSpawner.spots_near(s, Vector3.ZERO, 620.0, by):
			var kind: PetSpecies = species[spot.species]
			assert_eq(spot.biome, kind.home_biome, spot.species)
			assert_false(TerrainGenerator.is_wet(s, floori(spot.pos.x), floori(spot.pos.z)), "on dry land")
			if spot.biome == "coast" or spot.biome == "ruinwood":
				var feet := Vector3i((spot.pos as Vector3).floor())
				assert_false(BuildingController.is_solid(TerrainGenerator.block_at(s, feet.x, feet.y, feet.z)), "%s not inside rock at %s" % [spot.species, feet])
			if kind.high_ground > 0:
				assert_true(roundi(spot.pos.y - 1.05) >= TerrainGenerator.SEA_LEVEL + kind.high_ground, "a sea bird up high")
			assert_true(roundi(spot.pos.y - 1.05) <= TerrainGenerator.SEA_LEVEL + kind.low_ground, "a shore creature by the shore")
			seen[spot.species] = int(seen.get(spot.species, 0)) + 1
	print("creatures within 620 blocks, three seeds: ", seen)
	for id: String in NEW:
		assert_true(int(seen.get(id, 0)) >= 5, "%s: %d" % [id, int(seen.get(id, 0))])


func _world(id: String) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	c.inventories[2] = Inventory.new(reg)
	host.add_child(c)
	var guest := Node3D.new()
	host.add_child(guest)
	guest.global_position = Vector3(12, 29, 0)
	var s := PetSync.new()
	s.player_for = func(peer: int) -> Node3D: return guest if peer == 2 else null
	s.player_positions = func() -> Array: return [guest.global_position]
	host.add_child(s)
	var sent: Array = []
	s.transport = func(_peer: int, method: StringName, args: Array) -> void: sent.append([method, args])
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Bo", "id": GUEST_ID}
	s.setup(c, Vector3(0.5, 29, 0.5), null, 1)
	s.set_physics_process(false)
	var p: PetSync.Pet = s.spawn_pet(id, Vector3(10, 29, 0), "")
	p.wild = true
	p.wild_key = "w9_9_0"
	p.brain.wild_home = Vector3(10, 29, 0)
	return {"c": c, "guest": guest, "s": s, "p": p, "mm": mm, "sent": sent}


func _free(w: Dictionary) -> void:
	w.mm.players.erase(2)
	w.s.free()
	w.guest.free()
	w.c.free()


func test_the_shore_creature_brings_sea_glass_from_the_water() -> void:
	var w := _world("tidewhisk")
	var inv: Inventory = w.c.inventories[2]
	inv.add("stick", 1)
	for game in 3:
		assert_eq(w.s._win_over(w.p, 2, "stick"), "thrown")
		w.p.fetch_wet = game > 0  # the first lands on the beach
		w.p.brain.stop_fetch()
		w.s._on_fetch_done(w.p, true)
		assert_eq(inv.count("sea_glass"), game, "only from the water")
	assert_false(w.p.wild, "three good games: tamed")
	assert_eq(w.p.owner_id, GUEST_ID)
	_free(w)


func test_the_moth_is_won_with_flowers_and_the_vinetail_with_visits() -> void:
	var w := _world("duskwing")
	w.c.inventories[2].add("flowering_vines", 2)
	assert_eq(w.s._win_over(w.p, 2, "flowering_vines"), "claimed")
	assert_eq(w.c.inventories[2].count("flowering_vines"), 1)
	_free(w)
	w = _world("vinetail")
	var day := [1]
	w.s.day_now = func() -> int: return day[0]
	assert_eq(w.s._win_over(w.p, 2, ""), "visit")
	assert_eq(w.s._win_over(w.p, 2, ""), "visit", "twice on one day is one visit")
	day[0] = 2
	assert_eq(w.s._win_over(w.p, 2, ""), "visit")
	assert_true(w.p.wild)
	day[0] = 5
	assert_eq(w.s._win_over(w.p, 2, ""), "claimed")
	_free(w)


func test_the_sea_bird_is_won_by_patience() -> void:
	var w := _world("skerrel")
	for t in 40:
		w.s.handle_calm(2, float(t))
	assert_false(w.p.wild, "stood still long enough")
	_free(w)


func test_a_swimmer_follows_through_water_others_make_for_the_shore() -> void:
	for swims: bool in [true, false]:
		var b := PetBrain.new()
		b.swims = swims
		b.in_water = true
		b.shore = Vector3(-20, 0, 0)
		var o := b.decide(Vector3.ZERO, [Vector3(10, 0, 0)], 0.1, Vector3(10, 0, 0))
		assert_eq(o.target, Vector3(10, 0, 0) if swims else Vector3(-20, 0, 0))
		# Recovery: it never paddles for ever.
		var hopped := false
		for i in 600:
			hopped = hopped or b.decide(Vector3.ZERO, [Vector3(10, 0, 0)], 0.1, Vector3(10, 0, 0)).teleport is Vector3
		assert_true(hopped, "hops out in the end")


func test_a_stick_in_the_water_is_only_fetched_from_the_water() -> void:
	var b := PetBrain.new()
	b.swims = true
	b.wild_home = Vector3.ZERO
	b.start_fetch(Vector3(3, -4, 0), true)
	var me := Vector3(-3, 0, 0)
	assert_eq(b.decide(Vector3(3, 0, 0), [me], 0.1, me).target, Vector3(3, -4, 0), "over it, on a ledge: not yet")
	b.in_water = true
	assert_eq(b.decide(Vector3(3, -4, 0), [me], 0.1, me).target, me, "got it: back to the thrower")
	var done := [""]
	b.event.connect(func(kind: String) -> void: done[0] = kind)
	var at := Vector3(3, -4, 0)  # it cannot get up the bank
	for i in 100:
		var o := b.decide(at, [me], 0.1, me)
		at = o.place if o.get("place") is Vector3 else at
	assert_eq(done[0], "fetched", "finds another way round")


func test_none_is_ever_lost_for_good() -> void:
	for id: String in NEW:
		var s := PetSpecies.load_id(id)
		var b := PetBrain.new()
		b.swims = s.swims
		b.home = Vector3(1, 2, 3)
		var far := [Vector3(500, 0, 0)]
		for i in 100:
			b.decide(Vector3.ZERO, far, 0.1, far[0])
		assert_eq(b.state_name(), "lost", id)
		var back: Variant = null
		for i in 1200:
			var o := b.decide(Vector3.ZERO, far, 0.1, far[0])
			back = o.teleport if o.teleport is Vector3 and back == null else back
		assert_eq(back, Vector3(1, 2, 3), "%s comes home" % id)


func test_wings_beat_in_the_air_and_fold_at_rest() -> void:
	var bird := PetAnimator.new()
	bird.setup(PetSpecies.load_id("skerrel"), 0)
	host.add_child(bird)
	assert_eq([bird.wings.size(), bird.legs[0].visible, bird.legs[2].visible], [2, false, true])
	assert_eq(PetAnimator.choose("walk", 2.0, bird.species, false).move, "waddle")
	for i in 40:
		bird.animate(0.05, "idle", 0.0, false, null)
	assert_near(bird.position.y, 0.0, 0.01, "stands")
	for i in 60:
		bird.animate(0.05, "walk", 9.0, false, null)
	assert_true(bird.position.y > 0.4, "flies")
	for i in 60:
		bird.animate(0.05, "sit", 0.0, false, null)
	assert_near(bird.position.y, 0.0, 0.01, "lands")
	bird.free()
	var moth := PetAnimator.new()
	moth.setup(PetSpecies.load_id("duskwing"), 0)
	host.add_child(moth)
	assert_eq(moth.wings.size(), 4)
	for i in 60:
		moth.animate(0.05, "idle", 0.0, false, null)
	assert_true(moth.position.y > 0.3, "hovers even when still")
	moth.free()


func test_wings_let_it_down_gently() -> void:
	for id: String in ["skerrel", "cat"]:
		var b := PetBody.new()
		b.setup(true, null, PetSpecies.load_id(id))
		host.add_child(b)
		b.global_position = Vector3(0, 900, 0)
		for i in 120:
			b.move_step({"pose": "idle", "target": null, "speed": 0.0, "teleport": null}, 1.0 / 60.0)
		if id == "cat":
			assert_true(b.velocity.y < -20.0)
		else:
			assert_near(b.velocity.y, -PetBody.DRIFT_SPEED, 0.01)
			assert_near(b._air_top, b.global_position.y, 0.6, "no fall to be hurt by")
		b.free()
