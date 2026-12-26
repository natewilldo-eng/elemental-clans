extends "res://tests/base_test.gd"
## S6-5: caring for pets: needs, the bond, food, brush, ball, bowls, what they wear, saving, and that every state of
## need has a way back.

const SEED := 12345
const ID_A := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const ID_B := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const HOME := Vector3(0.5, 29, 0.5)
const A := 2
const B := 3


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var bodies := {}
	for peer in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(40.5, TerrainGenerator.height_at(SEED, 40, 40) + 1.1, 40.5)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var s := PetSync.new()
	s.player_for = func(id: int) -> Node3D: return bodies.get(id)
	s.player_positions = func() -> Array: return bodies.values().map(func(b: Node3D) -> Vector3: return b.global_position)
	host.add_child(s)
	var sent: Array = []
	s.transport = func(_peer: int, _method: StringName, _args: Array) -> void: pass
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[A] = {"name": "Ana", "id": ID_A}
	mm.players[B] = {"name": "Ben", "id": ID_B}
	s.setup(c, HOME, null, 1)
	s.set_physics_process(false)
	var care := PetCareSync.new()
	care.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(care)
	care.setup(s, c, 1)
	care.set_process(false)
	return {"c": c, "s": s, "care": care, "bodies": bodies, "mm": mm, "sent": sent}


func _free(w: Dictionary) -> void:
	w.mm.players.erase(A)
	w.mm.players.erase(B)
	w.care.free()
	w.s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


## Ana's cat, beside her.
func _cat(w: Dictionary) -> PetSync.Pet:
	var p: PetSync.Pet = w.s._add_wild({"key": "w900_0_0", "pos": w.bodies[A].global_position + Vector3(1.0, 0, 0), "species": "cat", "coat_roll": 1})
	w.s._tame(p, A)
	w.care._tell_changes()
	return p


func _kinds(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"care_event").map(func(m: Array) -> String: return m[2][1])


# --- What some of them can do (S11-5) ---

func _friend(w: Dictionary, species: String) -> PetSync.Pet:
	var p: PetSync.Pet = w.s._add_wild({"key": "w900_0_0", "pos": w.bodies[A].global_position + Vector3(1.0, 0, 0), "species": species, "coat_roll": 1})
	w.s._tame(p, A)
	w.care._tell_changes()
	return p


func test_a_dog_growls_and_follows_a_scent() -> void:
	var w := _world()
	var p := _friend(w, "wild_dog")
	var at := p.body.global_position
	var dark: Array = [at + Vector3(0, 0, -60)]
	w.care.dark_things = func() -> Array: return dark
	w.care.step(1.0)
	assert_false(_kinds(w, A).has("growl"), "too far off")
	dark[0] = at + Vector3(0, 0, -15)
	w.care.step(1.0)
	w.care.step(1.0)
	assert_eq(_kinds(w, A).count("growl"), 1, "once, not over and over")
	assert_eq(_kinds(w, B).count("growl"), 0)
	w.care.hidden_things = func(_peer: int) -> Array: return [{"key": "x", "at": at + Vector3(30, 0, 0)}]
	for i in 8:
		w.care.step(1.0)
	assert_eq(_kinds(w, A).count("scent"), 1)
	assert_true(p.brain.errand is Vector3 and (p.brain.errand as Vector3).x > at.x + 5.0, "off it goes")
	p.brain.errand = null
	w.care.step(1.0)
	assert_true(w.care._scents.is_empty(), "and that is that")
	_free(w)


func test_a_duskwing_carries_a_flame() -> void:
	var w := _world()
	var p := _friend(w, "duskwing")
	var inv: Inventory = w.c.inventories[A]
	inv.add("torch", 3)
	assert_eq(w.care.action_for(p, "torch"), "flame")
	assert_eq(w.care.handle_care(A, p.id, "flame", "torch"), "flame_none")
	var lamp := Vector3i(p.body.global_position.floor()) + Vector3i(10, 9, 0)
	var dark: Array = [lamp]
	w.care.dark_lamps = func() -> Array: return dark
	assert_eq(w.care.handle_care(A, p.id, "flame", "torch"), "flame")
	assert_eq([inv.count("torch"), w.care.handle_care(A, p.id, "flame", "torch")], [2, "busy"])
	w.care.step(1.0)
	assert_eq(w.c.block_at(lamp), TerrainGenerator.AIR, "not yet")
	p.body.global_position += Vector3(9, 0, 0)
	w.care.step(1.0)
	assert_eq(w.c.block_at(lamp), w.c.registry.block_id("torch"), "however high it is")
	assert_true(_kinds(w, A).has("flame_set") and p.brain.errand == null)
	# One it cannot get to: the torch comes back.
	lamp += Vector3i(16, 0, 0)
	dark[0] = lamp
	assert_eq(w.care.handle_care(A, p.id, "flame", "torch"), "too_far")
	(w.bodies[A] as Node3D).global_position = p.body.global_position
	assert_eq(w.care.handle_care(A, p.id, "flame", "torch"), "flame")
	w.care.step(PetCareSync.FLAME_FOR + 1.0)
	assert_eq([inv.count("torch"), w.c.block_at(lamp)], [2, TerrainGenerator.AIR])
	assert_true(_kinds(w, A).has("flame_lost"))
	for kind: String in ["growl", "scent", "flame", "flame_set", "flame_none", "flame_lost"]:
		assert_true(kind in PetCareSync.EVENTS and Strings.has("pet.care." + kind), kind)
	_free(w)


# --- The rules ---

func test_every_need_falls_slowly_and_never_to_nothing() -> void:
	var c := PetCare.new()
	assert_true(c.is_content(), "a new friend wants for nothing")
	c.tick(60.0)
	assert_true(c.is_content(), "nor a minute later")
	for i in 100:
		c.tick(5.0, true, 4.0)
		for n in PetCare.NEEDS:
			assert_true(c.needs[n] >= PetCare.LOWEST and c.needs[n] <= 1.0, n)
	c.tick(-5.0)
	c.tick(NAN)
	assert_true(is_finite(c.needs.food))


func test_a_pet_nobody_tends_sees_to_itself() -> void:
	for n in PetCare.NEEDS:
		var c := PetCare.new()
		c.needs[n] = PetCare.LOWEST
		assert_true(n in c.wants())
		for i in int(PetCare.SELF_CARE) + 2:
			c.tick(1.0)
			if not n in c.wants():
				break
		assert_false(n in c.wants(), n + " came back by itself")
		assert_eq(c.bond, 0.0, "but that makes no friends")


func test_one_kind_act_is_always_enough_and_repeating_it_is_no_use() -> void:
	for n in PetCare.NEEDS:
		var c := PetCare.new()
		c.needs[n] = PetCare.LOWEST
		c.give(n, 0.01)
		assert_false(n in c.wants(), n)
		c.give(n, 1.0)
		var bond := c.bond
		assert_true(bond > 0.0)
		for i in 50:
			c.give(n, 1.0)
		assert_near(c.bond, bond, 0.001, "a full need gives nothing more")
	var odd := PetCare.new()
	assert_false(odd.give("gold", 1.0))
	assert_false(odd.give("food", NAN))
	assert_eq(odd.bond, 0.0)


func test_whatever_happens_every_state_has_a_way_back() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 65
	for run in 40:
		var c := PetCare.new()
		var bond := 0.0
		for i in 120:
			match rng.randi_range(0, 3):
				0, 1:
					c.tick(rng.randf_range(0.0, 400.0), rng.randf() < 0.5, rng.randf_range(0.0, 4.0), rng.randf() < 0.1)
				2:
					c.give(PetCare.NEEDS[rng.randi() % 3], rng.randf_range(-0.5, 1.5))
				3:
					c = PetCare.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
			assert_true(c.bond >= bond - 0.02, "the bond never falls")
			bond = c.bond
			for n in PetCare.NEEDS:
				assert_true(c.needs[n] >= PetCare.LOWEST - 0.001 and c.needs[n] <= 1.0)
		for n in PetCare.NEEDS:
			c.give(n, 0.3)
		assert_true(c.is_content(), "three kind acts from anywhere")


func test_the_bond_has_five_levels() -> void:
	var c := PetCare.new()
	var seen: Array = []
	for points: float in [0.0, 9.9, 10.0, 30.0, 70.0, 130.0, 5000.0]:
		c.bond = points
		seen.append(c.level())
	assert_eq(seen, [0, 0, 1, 2, 3, 4, 4])
	for i in 5:
		assert_true(Strings.has("ui.pets.bond.%d" % i))


func test_saved_care_comes_back_and_odd_saves_are_harmless() -> void:
	var c := PetCare.new()
	c.needs.food = 0.4
	c.bond = 33.0
	c.worn.neck = "red_collar"
	var back := PetCare.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	assert_eq(back.to_dict(), c.to_dict())
	for odd: Variant in [null, 3, [], {"food": "x", "bond": -4, "neck": "leaf_hat", "head": 7}, {"coat": 99, "neck": "stone"}]:
		var o := PetCare.from_dict(odd)
		assert_eq(o.worn, {"neck": "", "head": ""})
		assert_true(o.bond == 0.0 and o.needs.coat <= 1.0)
	assert_eq(PetCare.clean_shown(c.shown()), c.shown())
	for odd: Variant in [null, [], [1, 2, 3], [9, 1, 1, "", 0, "", ""], [1, 1, 1, "gold", 0, "", ""], [1, 1, 1, "", 0, "leaf_hat", ""]]:
		assert_eq(PetCare.clean_shown(odd), [])


func test_the_data_is_whole() -> void:
	var reg := ItemRegistry.load_file()
	for item: String in PetCare.data().foods:
		assert_true(reg.has_item(item), item)
	for biome: String in PetCare.data().finds:
		for item: String in PetCare.data().finds[biome]:
			assert_true(reg.has_item(item), item)
	for item: String in PetCare.data().wear:
		assert_true(reg.has_item(item) and PetCare.wear_slot(item) != "", item)
		for b: Array in PetCare.data().wear[item].boxes:
			assert_eq(b.size(), 9, item)
	for s: PetSpecies in PetSpecies.load_all().values():
		assert_false(PetCare.favourites(s).is_empty(), s.id + " loves something")
		for item in PetCare.favourites(s):
			assert_true(reg.has_item(item) and PetCare.is_food(item), item)
	for kind in PetCareSync.EVENTS:
		assert_true(Strings.has("pet.care." + kind), kind)


# --- With players ---

func test_anybody_may_feed_brush_and_stroke_a_pet() -> void:
	var w := _world()
	var p := _cat(w)
	for n in PetCare.NEEDS:
		p.care.needs[n] = 0.2
	var inv: Inventory = w.c.inventories[B]
	assert_eq(w.care.handle_care(B, p.id, "feed", "berries"), "no_item", "none in the pack")
	inv.add("berries", 2)
	inv.add("pet_brush", 1)
	assert_eq(w.care.handle_care(B, p.id, "feed", "berries"), "fed")
	assert_eq(inv.count("berries"), 1)
	assert_eq(w.care.handle_care(B, p.id, "brush", "pet_brush"), "brushed")
	assert_eq(inv.count("pet_brush"), 1, "a brush is never used up")
	assert_eq(w.care.handle_care(B, p.id, "stroke"), "stroked")
	assert_true(p.care.is_content() and p.care.bond > 0.0)
	p.care.needs.food = 1.0
	w.care.handle_care(B, p.id, "feed", "berries")
	assert_eq(inv.count("berries"), 1, "a full pet leaves the food")
	assert_true("not_hungry" in _kinds(w, B))
	assert_false("not_hungry" in _kinds(w, A), "only the one who offered hears it")
	w.bodies[B].global_position += Vector3(30, 0, 0)
	assert_eq(w.care.handle_care(B, p.id, "stroke"), "too_far")
	for odd: Array in [[null, "feed", "berries"], ["nobody", "feed", "berries"], [p.id, 3, "berries"], [p.id, "feed", null]]:
		assert_true(w.care.handle_care(A, odd[0], odd[1], odd[2]) in ["bad", "no_pet"])
	_free(w)


func test_only_its_own_person_dresses_it_and_nothing_is_lost() -> void:
	var w := _world()
	var p := _cat(w)
	var a: Inventory = w.c.inventories[A]
	var b: Inventory = w.c.inventories[B]
	b.add("red_collar", 1)
	w.care.handle_care(B, p.id, "dress", "red_collar")
	assert_eq([p.care.worn.neck, b.count("red_collar")], ["", 1])
	a.add("red_collar", 1)
	a.add("pet_scarf", 1)
	w.care.handle_care(A, p.id, "dress", "red_collar")
	assert_eq([p.care.worn.neck, a.count("red_collar")], ["red_collar", 0])
	w.care.handle_care(A, p.id, "dress", "pet_scarf")
	assert_eq([p.care.worn.neck, a.count("red_collar"), a.count("pet_scarf")], ["pet_scarf", 1, 0], "the old one comes back")
	assert_eq(w.care.shown[p.id][5], "pet_scarf", "everyone is told")
	w.care.handle_care(B, p.id, "undress", "neck")
	assert_eq(p.care.worn.neck, "pet_scarf")
	w.care.handle_care(A, p.id, "undress", "neck")
	assert_eq([p.care.worn.neck, a.count("pet_scarf")], ["", 1])
	w.care.handle_care(A, p.id, "dress", "pet_scarf")
	assert_true(w.care.undress_all(p, A), "released: it gives back what it wore")
	assert_eq(a.count("pet_scarf"), 1)
	_free(w)


func test_time_passes_only_while_its_person_is_here() -> void:
	var w := _world()
	var p := _cat(w)
	var before: float = p.care.needs.food
	w.care.step(30.0)
	assert_true(p.care.needs.food < before)
	before = p.care.needs.food
	w.mm.players.erase(A)
	w.care.step(3000.0)
	assert_eq(p.care.needs.food, before, "time away never counts")
	_free(w)


func test_a_hungry_pet_eats_from_a_bowl() -> void:
	var w := _world()
	var p := _cat(w)
	var at := Vector3i(43, TerrainGenerator.height_at(SEED, 43, 40) + 1, 40)
	assert_true(w.c.world_edit(at, BlockLibrary.PET_BOWL).ok)
	w.bodies[B].global_position = Vector3(at) + Vector3(1.5, 0, 0.5)
	assert_eq(w.care.handle_fill(B, at, "berries"), "no_item")
	w.c.inventories[B].add("berries", 2)
	w.c.inventories[B].add("stone", 1)
	assert_eq(w.care.handle_fill(B, at, "stone"), "no_item", "not food")
	assert_eq(w.care.handle_fill(B, at, "berries"), "bowl_filled")
	assert_eq(w.care.handle_fill(B, at, "berries"), "bowl_full")
	assert_eq(w.c.inventories[B].count("berries"), 1)
	assert_eq(w.c.block_at(at), BlockLibrary.PET_BOWL_FULL)
	w.care.step(1.0)
	assert_eq(p.brain.errand, null, "not hungry yet")
	p.care.needs.food = 0.2
	w.care.step(1.0)
	assert_true(p.brain.errand is Vector3, "off it goes")
	p.body.global_position = p.brain.errand
	w.care.step(1.0)
	assert_eq(w.c.block_at(at), BlockLibrary.PET_BOWL)
	assert_false("food" in p.care.wants())
	assert_true(w.care.bowls.is_empty())
	_free(w)


func test_a_ball_is_fetched_and_cheers_it() -> void:
	var w := _world()
	var p := _cat(w)
	p.care.needs.company = 0.2
	w.c.inventories[B].add("play_ball", 1)
	assert_eq(w.care.handle_care(B, p.id, "ball", "play_ball"), "ball")
	assert_eq(w.c.inventories[B].count("play_ball"), 1, "the ball stays yours")
	assert_true(p.brain.is_fetching())
	assert_eq(w.care.handle_care(B, p.id, "ball", "play_ball"), "busy")
	w.s._on_fetch_done(p, true)
	assert_true(p.care.needs.company > PetCare.WANTS and "played" in _kinds(w, B))
	p.brain.stop_fetch()
	_free(w)


func test_good_friends_bring_things_and_close_friends_notice_them() -> void:
	var w := _world()
	var p := _cat(w)
	w.care.hidden_things = func(_peer: int) -> Array: return [{"key": "c1", "at": p.body.global_position + Vector3(0, 0, -9)}]
	var inv: Inventory = w.c.inventories[A]
	for i in 30:
		p.care.needs = {"food": 1.0, "company": 1.0, "coat": 1.0}
		w.care.step(60.0)
	assert_true(inv.is_empty() and not "noticed" in _kinds(w, A), "a new friend does neither")
	p.care.bond = 75.0
	for i in 30:
		p.care.needs = {"food": 1.0, "company": 1.0, "coat": 1.0}
		w.care.step(60.0)
	assert_false(inv.is_empty())
	assert_eq(_kinds(w, A).count("noticed"), 1, "each thing once")
	_free(w)


func test_care_is_saved_with_the_pet_and_older_worlds_open() -> void:
	var w := _world()
	var p := _cat(w)
	p.care.bond = 44.0
	p.care.worn.head = "leaf_hat"
	var entry: Dictionary = {}
	for d: Dictionary in w.s.to_save():
		if d.get("id") == p.id:
			entry = d
	assert_eq(entry.care.head, "leaf_hat")
	assert_near(float(entry.care.bond), 44.0, 0.01)
	_free(w)
	var env := WorldSave.migrate({"format_version": 22, "pets": []})
	assert_eq(int(env.envelope.format_version), WorldSave.FORMAT_VERSION)


func test_messages_from_the_host_are_checked() -> void:
	var c := PetCareSync.new()
	c.is_host = false
	c.pet_care("nonsense!", [1, 1, 1, "", 0, "", ""])
	c.pet_care(3, null)
	assert_true(c.shown.is_empty())
	c.care_event(null, null, null, null)
	c.ball_thrown("x", null, Vector3.ZERO)
	c.free()
