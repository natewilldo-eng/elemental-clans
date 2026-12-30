extends "res://tests/base_test.gd"
## S3-7: each species won over its own way, five pets each, names with a kind-words filter, the
## Pets panel commands, giving a pet away, coats, and all of it surviving a save.

const SEED := 12345
const ID_A := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const ID_B := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const HOME := Vector3(0.5, 29, 0.5)
const A := 2
const B := 3


func _species(method: String, needs: float = 0.0) -> String:
	var s := PetSync.species_for("cat")
	var t := PetSpecies.from_dict({"id": "test_" + method, "name_key": "pet.species.cat", "default_name_key": "pet.default_name",
		"home_biome": "meadow", "size": 1.0, "speeds": {"walk": 5.5, "run": 9.0}, "jump_velocity": 7.0,
		"look": {"fur": "#db8038", "chest": "#f5e0bd", "eyes": "#261f1a", "nose": "#e68c8c", "ears": "pointed", "tail": "long"},
		"temperament": "curious", "taming": {"method": method, "treats": ["catnip"]}}, "test_" + method)
	if needs > 0.0:
		t.taming_needs = needs
	PetSync._species_cache[t.id] = t
	assert_true(s != null)
	return t.id


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var bodies := {}
	for peer in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(40, 30, 40)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var s := PetSync.new()
	s.player_for = func(id: int) -> Node3D: return bodies.get(id)
	s.player_positions = func() -> Array: return bodies.values().map(func(b: Node3D) -> Vector3: return b.global_position)
	host.add_child(s)
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[A] = {"name": "Ana", "id": ID_A}
	mm.players[B] = {"name": "Ben", "id": ID_B}
	var day := [0]
	s.day_now = func() -> int: return day[0]
	s.setup(c, HOME, null, 1)
	return {"c": c, "s": s, "bodies": bodies, "mm": mm, "sent": sent, "day": day}


func _free(w: Dictionary) -> void:
	w.mm.players.erase(A)
	w.mm.players.erase(B)
	w.s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()
	for id: String in PetSync._species_cache.keys():
		if id.begins_with("test_"):
			PetSync._species_cache.erase(id)


var _spot_n := 0

## A wild creature of `species` beside player `peer`.
func _wild(w: Dictionary, species: String, peer: int = A) -> PetSync.Pet:
	_spot_n += 1
	var at: Vector3 = w.bodies[peer].global_position + Vector3(1.5, 0.5, 0)
	return w.s._add_wild({"key": "w%d_0_0" % (100 + _spot_n), "pos": at, "species": species, "coat_roll": _spot_n})


func _sent_kinds(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"pet_event").map(func(m: Array) -> String: return m[2][1])


# --- Names ---

func test_names_are_short_simple_and_kind() -> void:
	assert_eq(PetNames.check("  Pip   the  Brave ").name, "Pip the Brave")
	assert_eq(PetNames.check("Pip").error, "")
	assert_eq(PetNames.check("Zoë").error, "", "letters from any language")
	assert_eq(PetNames.check("Mr. O'Toole-2").error, "")
	assert_eq(PetNames.check("   ").error, "empty")
	assert_eq(PetNames.check("A very long name indeed").error, "too_long")
	assert_eq(PetNames.check("<b>Hi</b>").error, "bad_characters")
	assert_eq(PetNames.check("7up").error, "bad_characters", "starts with a letter")
	for bad in ["Fluffy Shit", "sh1t", "F.U.C.K", "Ass", "hell", "Stupid"]:
		assert_eq(PetNames.check(bad).error, "not_kind", bad)
	for fine in ["Cassie", "Grape", "Hello", "Shelly", "Basil", "Pumpkin"]:
		assert_eq(PetNames.check(fine).error, "", fine)


# --- Each taming method ---

func test_food_one_treat_wins_it_over() -> void:
	var w := _world()
	var p := _wild(w, "cat")
	assert_eq(w.s.handle_interact(A, "", p.id), "shy")
	w.c.inventories[A].add("catnip", 1)
	assert_eq(w.s.handle_interact(A, "catnip", p.id), "claimed")
	assert_false(p.wild)
	assert_eq(p.owner_id, ID_A)
	assert_true("name_it" in _sent_kinds(w, A), "asked to name it")
	assert_false("name_it" in _sent_kinds(w, B), "only the tamer is asked")
	_free(w)


func test_patience_stand_still_nearby() -> void:
	var w := _world()
	var p := _wild(w, _species("patience", 10.0))
	assert_eq(w.s.handle_interact(A, "", p.id), "shy", "E does not do it")
	assert_true("hint_patience" in _sent_kinds(w, A), "but says how")
	var t := 100.0
	assert_eq(w.s.handle_calm(A, t), 0, "first message: patience starts")
	for i in 4:
		t += 1.0
		w.s.handle_calm(A, t)
	assert_true(p.wild)
	w.bodies[A].global_position += Vector3(2, 0, 0)  # fidgets: that second does not count
	t += 1.0
	w.s.handle_calm(A, t)
	assert_near(w.s.trust.amount(p.wild_key, ID_A, "patience", 10.0), 0.4, 0.01)
	t += 0.2
	assert_eq(w.s.handle_calm(A, t), 0, "too often: ignored")
	var tamed := 0
	for i in 8:
		t += 1.0
		tamed += w.s.handle_calm(A, t)
	assert_eq(tamed, 1)
	assert_false(p.wild)
	assert_true("patience_half" in _sent_kinds(w, A))
	# Too far away counts nothing.
	var q := _wild(w, _species("patience", 10.0))
	w.bodies[A].global_position += Vector3(20, 0, 0)
	for i in 20:
		t += 1.0
		w.s.handle_calm(A, t)
	assert_true(q.wild)
	_free(w)


func test_return_on_different_days() -> void:
	var w := _world()
	var p := _wild(w, _species("return", 3.0))
	assert_eq(w.s.handle_interact(A, "", p.id), "visit")
	assert_eq(w.s.handle_interact(A, "", p.id), "visit")
	assert_true("visit_again" in _sent_kinds(w, A), "the same day twice")
	w.day[0] = 1
	w.s.handle_interact(A, "", p.id)
	assert_true(p.wild, "two days")
	assert_eq(w.s.handle_interact(B, "", p.id), "visit", "Ben starts from nothing")
	w.day[0] = 5
	assert_eq(w.s.handle_interact(A, "", p.id), "claimed")
	_free(w)


func test_fetch_a_few_good_games() -> void:
	var w := _world()
	var p := _wild(w, _species("fetch", 2.0))
	assert_eq(w.s.handle_interact(A, "stick", p.id), "no_item", "needs a real stick")
	w.c.inventories[A].add("stick", 1)
	assert_eq(w.s.handle_interact(A, "stick", p.id), "thrown")
	assert_eq(w.s.handle_interact(A, "stick", p.id), "busy")
	_play_out(w, p)
	assert_eq(w.s.trust.amount(p.wild_key, ID_A, "fetch", 2.0), 0.5)
	assert_true("fetch_good" in _sent_kinds(w, A))
	assert_eq(w.c.inventories[A].count("stick"), 1, "the stick is not used up")
	assert_eq(w.s.handle_interact(A, "stick", p.id), "thrown")
	_play_out(w, p)
	assert_false(p.wild, "two good games")
	assert_eq(p.owner_id, ID_A)
	_free(w)


## Runs the brain until the fetch is over, moving the creature as it says (no physics in tests).
func _play_out(w: Dictionary, p: PetSync.Pet) -> void:
	var pos := p.body.global_position
	for i in 600:
		if not p.brain.is_fetching():
			return
		var o := p.brain.decide(pos, [w.bodies[A].global_position], 0.05, w.bodies[A].global_position)
		if o.target is Vector3:
			var step: Vector3 = o.target - pos
			step.y = 0.0
			pos += step.limit_length(float(o.speed) * 0.05)
		p.body.global_position = pos


func test_fetch_gives_up_if_the_thrower_leaves() -> void:
	var w := _world()
	var p := _wild(w, _species("fetch", 2.0))
	w.c.inventories[A].add("stick", 1)
	w.s.handle_interact(A, "stick", p.id)
	w.s._forget_peer(A)
	assert_false(p.brain.is_fetching())
	assert_eq(p.fetch_peer, 0)
	_free(w)


# --- As many pets as MAX_OWNED each (those that come along: tests/test_pet_yard.gd) ---

func test_so_many_pets_each_and_one_more_stays_free() -> void:
	var w := _world()
	var most := PetSync.MAX_OWNED
	w.c.inventories[A].add("catnip", most + 5)
	for i in most:
		assert_eq(w.s.handle_interact(A, "catnip", _wild(w, "cat").id), "claimed")
	assert_eq(w.s.owned_count(A), most)
	var sixth := _wild(w, "cat")
	assert_eq(w.s.handle_interact(A, "catnip", sixth.id), "full")
	assert_true(sixth.wild, "it won't follow")
	assert_eq(w.c.inventories[A].count("catnip"), 5, "the treat is kept")
	assert_true("full" in _sent_kinds(w, A))
	# Patience and fetch respect it too.
	var calm := _wild(w, _species("patience", 2.0))
	var t := 0.0
	for i in 5:
		t += 1.0
		w.s.handle_calm(A, t)
	assert_true(calm.wild)
	# Biscuit counts if you own it.
	w.c.inventories[B].add("catnip", most + 1)
	w.bodies[B].global_position = w.s.first.body.global_position + Vector3(1, -0.5, 0)
	assert_eq(w.s.handle_interact(B, "catnip", w.s.first.id), "claimed")
	for i in most - 1:
		assert_eq(w.s.handle_interact(B, "catnip", _wild(w, "cat", B).id), "claimed")
	assert_eq(w.s.handle_interact(B, "catnip", _wild(w, "cat", B).id), "full")
	_free(w)


# --- Panel commands ---

func _tamed(w: Dictionary, peer: int = A) -> PetSync.Pet:
	w.c.inventories[peer].add("catnip", 1)
	var p := _wild(w, "cat", peer)
	assert_eq(w.s.handle_interact(peer, "catnip", p.id), "claimed")
	return p


func test_follow_stay_and_go_home() -> void:
	var w := _world()
	var p := _tamed(w)
	assert_eq(w.s.handle_command(A, p.id, "stay"), "stay")
	assert_true(p.brain.sitting)
	assert_eq(w.s.handle_command(A, p.id, "follow"), "follow")
	assert_false(p.brain.sitting)
	assert_eq(p.leader_id, A)
	assert_eq(w.s.handle_command(A, p.id, "home"), "home")
	assert_eq(p.body.global_position, p.brain.home)
	assert_true(p.at_home, "it stays at home")
	assert_eq(w.s.handle_command(B, p.id, "stay"), "not_yours", "another player can't")
	assert_eq(w.s.handle_command(A, p.id, "dance"), "bad_command")
	assert_eq(w.s.handle_command(A, "p999", "stay"), "no_pet")
	p.brain.machine.apply_damage(100.0)
	assert_eq(w.s.handle_command(A, p.id, "stay"), "away", "hurt: it rests first")
	_free(w)


func test_rename_and_refused_names_are_never_shown() -> void:
	var w := _world()
	var p := _tamed(w)
	assert_eq(w.s.handle_command(A, p.id, "rename", "  Pepper "), "renamed")
	assert_eq(p.pet_name, "Pepper")
	w.sent.clear()
	assert_eq(w.s.handle_command(A, p.id, "rename", "Stupid Cat"), "not_kind")
	assert_eq(p.pet_name, "Pepper")
	assert_false(w.sent.any(func(m: Array) -> bool: return m[1] == &"pet_state"), "nobody sees it")
	assert_eq(_sent_kinds(w, A), ["name_not_kind"])
	assert_eq(w.s.handle_command(B, p.id, "rename", "Mine"), "not_yours")
	assert_eq(p.pet_name, "Pepper")
	_free(w)


func test_give_a_pet_to_another_player() -> void:
	var w := _world()
	var p := _tamed(w)
	assert_eq(w.s.handle_command(B, p.id, "accept"), "no_offer", "no taking without a gift")
	assert_eq(p.owner_id, ID_A)
	assert_eq(w.s.handle_command(A, p.id, "give", str(A)), "no_player", "not to yourself")
	assert_eq(w.s.handle_command(A, p.id, "give", "99"), "no_player")
	assert_eq(w.s.handle_command(A, p.id, "give", str(B)), "offered")
	assert_true(w.sent.any(func(m: Array) -> bool: return m[0] == B and m[1] == &"pet_offer" and m[2] == [p.id, "Ana"]))
	assert_eq(p.owner_id, ID_A, "still Ana's until Ben says yes")
	assert_eq(w.s.handle_command(B, p.id, "decline"), "declined")
	assert_true("declined" in _sent_kinds(w, A))
	assert_eq(w.s.handle_command(B, p.id, "accept"), "no_offer", "that offer is gone")
	w.s.handle_command(A, p.id, "give", str(B))
	assert_eq(w.s.handle_command(B, p.id, "accept"), "given")
	assert_eq(p.owner_id, ID_B)
	assert_eq(p.owner_name, "Ben")
	assert_eq(w.s.leader_peer_of(p), B, "it follows its new owner")
	assert_eq(w.s.handle_command(A, p.id, "stay"), "not_yours")
	var saved: Array = w.s.to_save().filter(func(d: Dictionary) -> bool: return d.id == p.id)
	assert_eq(saved[0].owner_id, ID_B, "survives a save")
	_free(w)


func test_gifts_need_room_and_lapse_when_someone_leaves() -> void:
	var w := _world()
	var p := _tamed(w)
	for i in PetSync.MAX_OWNED:
		_tamed(w, B)
	assert_eq(w.s.handle_command(A, p.id, "give", str(B)), "full")
	assert_true("full_other" in _sent_kinds(w, A))
	var q := _tamed(w)
	var mine: Array = w.s.pets_of(B)
	assert_eq(w.s.handle_command(B, mine[0].id, "give", str(A)), "offered")
	w.s._forget_peer(A)
	assert_true(w.s.offers.is_empty(), "the offer lapsed")
	assert_eq(mine[0].owner_id, ID_B, "and the pet stayed with its owner")
	assert_true(q != null)
	_free(w)


# --- Coats ---

func test_wild_coats_vary_and_are_kept() -> void:
	var cat := PetSync.species_for("cat")
	assert_true(cat.coats.size() >= 6, "several coats")
	assert_eq(cat.coat(0).fur, cat.fur, "coat 0 is Biscuit's ginger")
	assert_eq(cat.coat(99).fur, cat.fur, "out of range: coat 0")
	var seen := {}
	for s: Dictionary in WildSpawner.spots_near(SEED, Vector3.ZERO, 200.0, {"meadow": ["cat"]}):
		seen[int(s.coat_roll) % cat.coats.size()] = true
	assert_true(seen.size() >= 4, "wild cats come in different coats (%d)" % seen.size())
	var w := _world()
	assert_eq(w.s.first.coat, 0, "Biscuit stays ginger")
	var p := _tamed(w)
	p.coat = 3
	var env := WorldSaver.make_envelope(w.c.edit_log, null, {}, w.s.to_save())
	var back := WorldSaver.pets_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(env))).envelope, 0.0)
	var mine: Array = back.filter(func(d: Dictionary) -> bool: return d.id == p.id)
	assert_eq(int(mine[0].coat), 3)
	assert_true(w.sent.any(func(m: Array) -> bool: return m[1] == &"pet_state" and m[2][0] == p.id and m[2].size() == 8))
	_free(w)


func test_clients_draw_the_coat_and_ignore_bad_ones() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var s := PetSync.new()
	host.add_child(s)
	s.setup(c, HOME, null, 0)
	s.pet_state("w1_2_0", "cat", "Cat", "following", false, "", true, 2)
	assert_eq(s.pet("w1_2_0").coat, 2)
	assert_eq(s.pet("w1_2_0").body.coat, 2)
	s.pet_state("w1_2_1", "cat", "Cat", "following", false, "", true, 500)
	assert_eq(s.pet("w1_2_1").coat, PetSync.species_for("cat").coats.size() - 1, "clamped")
	s.pet_state("w1_2_2", "cat", "Cat", "following", false, "", true, "red")
	assert_false(s.pets.has("w1_2_2"))
	s.free()
	c.free()


# --- Saves, days, species ---

func test_taming_progress_survives_a_save() -> void:
	var t := PetTrust.new()
	t.add_calm("w1_1_0", ID_A, 1.0)
	t.add_calm("w1_1_0", ID_A, 50.0)
	assert_near(t.amount("w1_1_0", ID_A, "patience", 10.0), 0.25, 0.001, "one message counts at most 1.5 s")
	t.add_visit("w1_1_1", ID_A, 3)
	t.add_visit("w1_1_1", ID_A, 3)
	t.add_visit("w1_1_1", ID_A, 4)
	t.add_game("w2_0_2", ID_B)
	var back := PetTrust.from_dict(JSON.parse_string(JSON.stringify(t.to_dict())))
	assert_near(back.amount("w1_1_0", ID_A, "patience", 10.0), 0.25, 0.001)
	assert_eq(back.amount("w1_1_1", ID_A, "return", 4.0), 0.5)
	assert_eq(back.amount("w2_0_2", ID_B, "fetch", 3.0), 1.0 / 3.0)
	var junk := PetTrust.from_dict({"bad key": {}, "w1_1_0": {"not an id": {}, ID_A: {"calm": "lots", "days": [1, "x"]}}, "w1_1_2": 5})
	assert_eq(junk.progress.keys(), ["w1_1_0"])
	assert_eq(junk.progress["w1_1_0"][ID_A].days, [1])
	assert_eq(PetTrust.from_dict("nope").progress, {})
	var w := _world()
	var p := _wild(w, _species("return", 3.0))
	w.s.handle_interact(A, "", p.id)
	w.s.handle_interact(A, "", p.id)
	w.c.inventories[A].add("catnip", 1)
	_free(w)


func test_format_7_saves_migrate_and_days_are_counted() -> void:
	var r := WorldSave.migrate({"format_version": 7, "saved_unix": 0, "world": {}, "time": {"hour": 9.0}})
	assert_true(r.ok)
	assert_eq(r.envelope.pet_trust, {})
	assert_eq(r.envelope.time.day, 0)
	assert_eq(WorldSaver.day_from({"time": {"hour": 3.0, "day": 12}}), 12)
	assert_eq(WorldSaver.day_from({}), 0)
	assert_eq(WorldSaver.day_from({"time": {"day": "x"}}), 0)
	var clock := DayClock.load_default()
	clock.hour = 23.0
	clock.advance(clock.day_length_seconds / 12.0)  # two hours: past midnight
	assert_eq(clock.day, 1)
	clock.advance(clock.day_length_seconds / 24.0)
	assert_eq(clock.day, 1)


func test_species_taming_needs() -> void:
	assert_eq(PetSync.species_for("cat").taming_needs, 1.0)
	var s := PetSpecies.from_dict({"taming": {"method": "patience", "treats": []}})
	assert_eq(s.taming_needs, 20.0, "default for patience")
	s = PetSpecies.from_dict({"taming": {"method": "fetch", "needs": 5, "treats": []}})
	assert_eq(s.taming_needs, 5.0)


func test_prompt_says_how_each_creature_is_won_over() -> void:
	var t := func(method: String, held: String) -> String:
		return InteractPrompt.cat_prompt_text("following", false, "Cat", "", held, ["catnip"], true, method)
	assert_eq(t.call("food", "catnip"), Strings.t("ui.interact.treat_pet", {"name": "Cat", "player": "", "item": "catnip"}))
	assert_eq(t.call("patience", ""), Strings.t("ui.interact.wild_wait", {"name": "Cat", "player": ""}))
	assert_eq(t.call("return", ""), Strings.t("ui.interact.wild_hello", {"name": "Cat", "player": ""}))
	assert_eq(t.call("fetch", "stick"), Strings.t("ui.interact.throw_stick", {"name": "Cat", "player": ""}))
	assert_eq(t.call("fetch", ""), Strings.t("ui.interact.wild_stick", {"name": "Cat", "player": ""}))
	assert_eq(PetsPanel.state_text("following", true), Strings.t("ui.pets.state.sitting"))
	assert_eq(PetsPanel.state_text("lost", false), Strings.t("ui.pets.state.lost"))


# --- Debug commands (S3-9) ---

func test_pets_command_lists_every_pet_with_owner_and_state() -> void:
	var w := _world()
	var p := _tamed(w)
	w.s.handle_command(A, p.id, "rename", "Pepper")
	w.s.handle_command(A, p.id, "stay")
	_wild(w, "cat")
	var text: String = w.s.roster_text()
	var lines := text.split("\n")
	assert_eq(lines.size(), 3, text)
	assert_eq(lines[0], Strings.t("debug.pets_line", {"id": "p1", "name": "Biscuit", "species": Strings.t("pet.species.cat"),
		"owner": Strings.t("debug.pets_nobody"), "state": Strings.t("ui.pets.state.following")}))
	assert_eq(lines[1], Strings.t("debug.pets_line", {"id": p.id, "name": "Pepper", "species": Strings.t("pet.species.cat"),
		"owner": "Ana", "state": Strings.t("ui.pets.state.sitting")}))
	assert_eq(lines[2], Strings.t("debug.pets", {"total": 2, "wild": 1}), "wild ones are counted, not listed")
	for i in 3:
		w.s.spawn_pet("cat", HOME, "Extra %d" % i)
	var short: String = w.s.roster_text(2)
	assert_true(short.contains(Strings.t("debug.pets_more", {"count": 3})), short)
	_free(w)


func test_tamepet_tames_the_nearest_wild_creature_within_reach() -> void:
	var w := _world()
	var me: Vector3 = w.bodies[A].global_position
	assert_eq(w.s.tame_nearest(A, me + Vector3(100, 0, 0)).result, "none", "nothing near")
	var near := _wild(w, "cat")
	var far: PetSync.Pet = w.s._add_wild({"key": "w300_0_0", "pos": me + Vector3(9, 0.5, 0), "species": "cat", "coat_roll": 0})
	var r: Dictionary = w.s.tame_nearest(A, me)
	assert_eq(r.result, "claimed")
	assert_eq(r.pet, near)
	assert_eq(near.owner_id, ID_A)
	assert_true(far.wild)
	assert_eq(w.s.tame_nearest(A, me).result, "claimed")
	assert_false(far.wild, "the next nearest")
	for i in PetSync.MAX_OWNED - 2:
		_wild(w, "cat")
		assert_eq(w.s.tame_nearest(A, me).result, "claimed")
	var one_more := _wild(w, "cat")
	assert_eq(w.s.tame_nearest(A, me).result, "full", "the limit still applies")
	assert_true(one_more.wild)
	_free(w)


func test_a_pet_waits_for_its_owner_and_comes_running_when_they_return() -> void:
	var w := _world()
	var p := _tamed(w)
	var waited_at := p.body.global_position
	w.mm.players.erase(A)  # Ana leaves; Ben walks far away
	w.bodies[B].global_position = waited_at + Vector3(200, 0, 0)
	assert_true(w.s.owner_away(p))
	for i in 600:  # 60 seconds
		w.s._physics_process(0.1)
	assert_eq(p.brain.state_name(), "following", "never lost while waiting")
	var moved := p.body.global_position - waited_at
	assert_true(Vector2(moved.x, moved.z).length() < 1.0, "it stayed where she left it (no ground in tests: only falls)")
	assert_false(w.s.owner_away(w.s.first), "nobody's pets are not waiting for anyone")
	w.mm.players[A] = {"name": "Ana", "id": ID_A}  # she is back, far off
	w.bodies[A].global_position = waited_at + Vector3(0, 0, 80)
	w.sent.clear()
	w.s._physics_process(0.1)
	assert_true(p.waiting, "it gives them a moment to arrive")
	for i in 40:
		w.s._physics_process(0.1)
	var gap: Vector3 = p.body.global_position - w.bodies[A].global_position
	assert_true(Vector2(gap.x, gap.z).length() < 3.0, "it comes running")
	assert_eq(_sent_kinds(w, A), ["welcome"])
	assert_false(p.waiting)
	_free(w)


func test_a_guest_places_every_pet_from_poses_sent_before_it_was_ready() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var s := PetSync.new()
	host.add_child(s)
	# The host sends state and a first pose as the guest joins, before its world is set up.
	s.pet_state("w9_9_0", "cat", "Cat", "following", false, "", true, 0)
	s.pet_poses([["w9_9_0", Vector3(400, 31, 420), 0.0, "idle", 0.0]])
	s.setup(c, HOME, null, 0)
	var p: PetSync.Pet = s.pet("w9_9_0")
	assert_eq(p.body.global_position, Vector3(400, 31, 420), "not left at the world's origin")
	assert_true(p.body.visible)
	s.pet_state("w9_9_1", "cat", "Cat", "following", false, "", true, 0)
	assert_false(s.pet("w9_9_1").body.visible, "hidden until a pose says where it is")
	# A pose that overtakes the message making the pet is kept for it.
	s.pet_poses([["w9_9_2", Vector3(10, 31, 12), 0.0, "idle", 0.0]])
	s.pet_state("w9_9_2", "cat", "Cat", "following", false, "", true, 0)
	assert_eq(s.pet("w9_9_2").body.global_position, Vector3(10, 31, 12))
	assert_true(s.pet("w9_9_2").body.visible)
	s.free()
	c.free()
