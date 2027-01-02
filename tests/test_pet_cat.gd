extends "res://tests/base_test.gd"

## S2-6: the cat in the world. PetBrain (what it wants), PetSync (host-owned, sent to players, saved).
## Hard rule: whatever happens, it comes back to following without anyone's help.

const SEED := 12345
const HOME := Vector3(0.5, 30, 0.5)
const GUEST_ID := "guest-0000-0001"
const OTHER_ID := "other-0000-0002"


func _brain() -> PetBrain:
	var b := PetBrain.new()
	b.home = HOME
	return b


func _events(b: PetBrain) -> Array:
	var out: Array = []
	b.event.connect(func(k: String) -> void: out.append(k))
	return out


# --- PetBrain --------------------------------------------------------------------------------

func test_follows_the_nearest_player_and_runs_to_catch_up() -> void:
	var b := _brain()
	var cat := Vector3(0, 30, 0)
	var o := b.decide(cat, [Vector3(6, 30, 0), Vector3(-20, 30, 0)], 0.1)
	assert_eq(o.pose, "walk")
	assert_eq(o.target, Vector3(6, 30, 0), "the nearest player")
	assert_eq(o.speed, PetBrain.WALK_SPEED)
	assert_eq(b.decide(cat, [Vector3(15, 30, 0)], 0.1).speed, PetBrain.RUN_SPEED, "far behind: runs")
	var close := b.decide(cat, [Vector3(1, 31, 1)], 0.1)
	assert_eq([close.pose, close.target], ["idle", null], "close enough: waits")
	assert_eq(b.decide(cat, [], 0.1).pose, "idle", "nobody about")


func test_follows_its_person_not_whoever_is_nearest() -> void:
	var b := _brain()
	var me := Vector3(20, 30, 0)
	var idle_friend := Vector3(1, 30, 1)
	var o := b.decide(Vector3.ZERO, [me, idle_friend], 0.1, me)
	assert_eq([o.pose, o.target], ["walk", me], "after its person, past the nearer friend")
	# Its person far off, a friend close by: it keeps going, and is not lost.
	var far_me := Vector3(100, 30, 0)
	for i in 20:
		b.decide(Vector3.ZERO, [far_me, idle_friend], 1.0, far_me)
	assert_eq(b.state_name(), "following")


func test_a_cat_chasing_its_person_is_not_stuck() -> void:
	var b := _brain()
	var cat := Vector3.ZERO
	var me := Vector3(6, 30, 0)
	for i in 100:  # 10 s: the player walks away, the cat runs after (a little behind)
		var o := b.decide(cat, [me], 0.1, me)
		assert_eq(o.teleport, null, "no hop while it is getting somewhere (step %d)" % i)
		cat.x += 0.45
		me.x += 0.5


func test_stay_means_stay_and_never_lost() -> void:
	var b := _brain()
	var events := _events(b)
	assert_eq(b.interact(), "stay")
	for i in 100:
		var o := b.decide(Vector3.ZERO, [Vector3(200, 30, 0)], 1.0)
		assert_eq(o.pose, "sit")
	assert_eq(b.state_name(), "following", "a cat told to stay is not lost")
	assert_eq(b.interact(), "follow")
	assert_eq(b.decide(Vector3.ZERO, [Vector3(5, 30, 0)], 0.1).pose, "walk")
	assert_eq(events, [])


func test_left_far_behind_it_gets_lost_then_comes_home_by_itself() -> void:
	var b := _brain()
	var events := _events(b)
	var far := [Vector3(60, 30, 0)]
	var t := 0.0
	while b.state_name() != "lost" and t < 30.0:
		b.decide(Vector3.ZERO, far, 0.5)
		t += 0.5
	assert_near(t, PetBrain.LOST_AFTER, 0.6, "lost after a few seconds")
	assert_eq(b.decide(Vector3.ZERO, far, 0.5).pose, "away")
	# Nobody does anything: it comes home as a spirit light, rests, then follows again.
	var home_seen := false
	var limit := b.machine.worst_case_recovery_seconds() + 5.0
	t = 0.0
	while b.state_name() != "following" and t < limit:
		var o := b.decide(Vector3.ZERO, far, 1.0)
		if o.teleport != null:
			assert_eq(o.teleport, HOME)
			home_seen = true
		t += 1.0
	assert_true(home_seen, "it appeared at home")
	assert_eq(b.state_name(), "following", "back to following within %.0f s" % limit)
	assert_eq(events.slice(0, 2), ["lost", "spirit_return"])
	assert_eq(events.back(), "recovered")


func test_a_long_fall_hurts_and_comfort_helps() -> void:
	var b := _brain()
	var events := _events(b)
	b.on_landed(PetBrain.SAFE_FALL)
	assert_eq(b.state_name(), "following", "short falls are fine")
	b.on_landed(14.0)
	assert_eq(b.state_name(), "injured")
	assert_eq(b.decide(Vector3.ZERO, [Vector3(5, 30, 0)], 0.1).pose, "lie")
	var comforts := 0
	while b.state_name() == "injured" and comforts < 20:
		assert_eq(b.interact(), "comfort")
		comforts += 1
	assert_eq(b.state_name(), "recovering", "comfort gets it up sooner (%d)" % comforts)
	assert_true(comforts <= 3)
	assert_eq(events, ["injured", "recovering"])
	b.decide(Vector3.ZERO, [], b.machine.worst_case_recovery_seconds())
	b.decide(Vector3.ZERO, [], 1.0)
	assert_eq(b.state_name(), "following")


func test_injured_cat_gets_up_by_itself_where_it_lies() -> void:
	var b := _brain()
	b.machine.apply_damage(100.0)
	var limit := b.machine.worst_case_recovery_seconds() + 5.0
	var t := 0.0
	while b.state_name() != "following" and t < limit:
		var o := b.decide(Vector3.ZERO, [], 1.0)
		assert_eq(o.teleport, null, "an injured cat is not whisked home")
		t += 1.0
	assert_eq(b.state_name(), "following")


func test_stuck_cat_hops_to_the_player() -> void:
	var b := _brain()
	var player := Vector3(12, 30, 0)
	var hop: Variant = null
	var t := 0.0
	while hop == null and t < 10.0:
		hop = b.decide(Vector3.ZERO, [player], 0.5).teleport  # it never gets any closer
		t += 0.5
	assert_true(hop != null, "hopped")
	assert_near(t, PetBrain.STUCK_AFTER, 0.6)
	assert_true(PetBrain._flat_distance(hop, player) < 2.0, "just behind the player")


func test_every_state_recovers_without_help() -> void:
	# The hard rule, fuzzed: random events, then nobody touches it.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for run in 40:
		var b := _brain()
		for i in 30:
			match rng.randi_range(0, 4):
				0: b.on_landed(rng.randf_range(0, 40))
				1: b.interact()
				2: b.decide(Vector3.ZERO, [Vector3(rng.randf_range(-80, 80), 30, 0)], rng.randf_range(0.1, 8))
				3: b.machine.mark_lost()
				4: b.decide(Vector3.ZERO, [], rng.randf_range(0.1, 30))
		b.sitting = false
		var limit := b.machine.worst_case_recovery_seconds() + 5.0
		var t := 0.0
		while b.state_name() != "following" and t < limit:
			b.decide(Vector3.ZERO, [], 1.0)
			t += 1.0
		assert_eq(b.state_name(), "following", "run %d" % run)
		assert_true(b.machine.is_valid())


# --- PetSync ---------------------------------------------------------------------------------

func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	inv.add("cat_bed", 2)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


func _host_pet(guest_at: Vector3, saved: Variant = {}) -> Dictionary:
	var c := _controller()
	host.add_child(c)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = guest_at
	var s := PetSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	s.player_positions = func() -> Array: return [body.global_position]
	host.add_child(s)
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest", "id": GUEST_ID}
	s.setup(c, HOME, null, 1, saved)
	return {"c": c, "s": s, "body": body, "mm": mm, "sent": sent}


func _free_host_pet(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.mm.players.erase(3)
	h.s.free()
	h.body.free()
	h.c.free()


func test_villagers_are_told_only_of_a_players_own_pet() -> void:
	var h := _host_pet(HOME)
	var s: PetSync = h.s
	h.mm.players[3] = {"name": "Other", "id": "other-player-0003"}
	assert_eq(s.told_of(2), {}, "nobody's cat yet")
	var cat: PetSync.Pet = s.pets.values()[0]
	cat.owner_id = GUEST_ID
	assert_eq(s.told_of(2).get("name"), cat.pet_name)
	assert_eq(s.told_of(3), {}, "not theirs")
	_free_host_pet(h)


func test_host_checks_who_may_touch_the_cat() -> void:
	var h := _host_pet(Vector3(30, 30, 0))
	var s: PetSync = h.s
	assert_eq(s.cat.global_position, HOME + Vector3(1.5, 0.5, 1.5), "a new cat starts beside the spawn")
	var messages: Array = []
	s.message.connect(func(t: String) -> void: messages.append(t))
	assert_eq(s.handle_interact(99), "no_player")
	assert_eq(s.handle_interact(2), "too_far")
	h.body.global_position = s.cat.global_position + Vector3(1, -0.5, 0)
	assert_eq(s.handle_interact(2), "stay")
	assert_eq(s.leader_id, 2, "it follows whoever looked after it last")
	assert_true(s.sitting)
	assert_true(h.sent.has([2, &"pet_state", ["p1", "cat", "Biscuit", "following", true, "", false, 0]]), "players learn it is sitting")
	assert_true(h.sent.has([2, &"pet_event", ["p1", "stay", "Guest"]]))
	assert_eq(messages, [Strings.t("pet.stay", {"name": "Biscuit"})])
	s.brain.machine.mark_lost()
	s.cat.visible = false
	assert_eq(s.handle_interact(2), "away")
	_free_host_pet(h)


func test_newest_bed_is_home() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	var c: BuildingController = h.c
	assert_eq(s.brain.home, HOME, "no bed: the spawn meadow")
	var bed := Vector3i(4, TerrainGenerator.height_at(SEED, 4, 4) + 1, 4)
	assert_true(c.request_edit(bed, BlockLibrary.CAT_BED).ok)
	assert_eq(s.brain.home, PetSync.bed_spot(bed))
	assert_true(c.request_edit(bed, TerrainGenerator.AIR).ok)
	assert_eq(s.brain.home, HOME, "bed gone: back to the meadow")
	_free_host_pet(h)


func test_cat_survives_save_and_continue() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	s.brain.sitting = true
	s.brain.machine.apply_damage(3.0)
	s.cat.global_position = Vector3(7, 31, -2)
	var env := WorldSaver.make_envelope(h.c.edit_log, null, {}, s.to_save())
	_free_host_pet(h)
	var loaded := WorldSave.migrate(JSON.parse_string(JSON.stringify(env)))
	var pet := WorldSaver.pet_from(loaded.envelope, float(env.saved_unix) + 5.0)
	assert_eq(pet.pos, Vector3(7, 31, -2))
	assert_true(pet.sitting)
	var h2 := _host_pet(Vector3(0, 30, 0), pet)
	assert_eq(h2.s.cat.global_position, Vector3(7, 31, -2), "where it was")
	assert_true(h2.s.brain.sitting, "still waiting")
	assert_near(h2.s.brain.machine.health, 17.0, 0.01)
	_free_host_pet(h2)


func test_a_cat_saved_while_lost_is_home_on_continue() -> void:
	var m := PetStateMachine.new()
	m.mark_lost()
	var d := m.to_dict()
	d["pos"] = [100, 30, 100]
	var env := {"saved_unix": 1000, "pets": [d]}
	var pet := WorldSaver.pet_from(env, 1000.0 + 86400.0)  # a day later
	assert_true(pet.was_lost)
	var h := _host_pet(Vector3(0, 30, 0), pet)
	assert_eq(h.s.brain.state_name(), "following", "came back while the game was closed")
	assert_eq(h.s.cat.global_position, HOME, "waiting at home")
	_free_host_pet(h)
	assert_eq(WorldSaver.pet_from({"pets": []}, 0.0), {})
	assert_eq(WorldSaver.pet_from({"pets": [{"pos": ["x", 1, 2]}]}, 0.0).has("pos"), false, "junk position ignored")


func test_clients_draw_what_the_host_sends() -> void:
	var c := _controller()
	var s := PetSync.new()
	host.add_child(s)
	s.pet_state("p1", "cat", "Biscuit", "injured", false, "Guest")  # arrives before the world started
	s.setup(c, HOME, null, 0)
	assert_eq(s.brain, null, "clients have no brain")
	assert_eq(s.pets.size(), 1, "the pet appeared")
	assert_eq(s.state, "injured", "applied once set up")
	assert_eq(s.owner_name, "Guest")
	s.pet_poses([["p1", Vector3(3, 30, 3), 1.0, "lie", 0.0]])
	assert_eq(s.cat.global_position, Vector3(3, 30, 3), "first sight: straight there")
	assert_eq(s.cat.pose, "lie")
	s.pet_poses([["p1", Vector3(3, 30, 3), 1.0, "away", 0.0]])
	assert_false(s.cat.visible, "a lost cat is not drawn")
	var messages: Array = []
	s.message.connect(func(t: String) -> void: messages.append(t))
	s.pet_event("p1", "spirit_return", "")
	assert_eq(messages, [Strings.t("pet.spirit_return", {"name": "Biscuit"})])
	assert_eq(InteractPrompt.cat_prompt_text("injured", false, "Biscuit"), Strings.t("ui.interact.comfort_pet", {"name": "Biscuit"}))
	assert_eq(InteractPrompt.cat_prompt_text("following", true, "Biscuit"), Strings.t("ui.interact.call_pet", {"name": "Biscuit"}))
	s.free()
	c.free()


func _static_box(size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	s.shape = shape
	b.add_child(s)
	host.add_child(b)
	b.global_position = pos
	return b


func test_cat_hops_up_a_one_block_step() -> void:
	# Floor top at y=0; a 1-block step starts at x=2 (top at y=1).
	var floor_box := _static_box(Vector3(20, 1, 20), Vector3(0, -0.5, 0))
	var step := _static_box(Vector3(10, 1, 20), Vector3(7, 0.5, 0))
	var cat := PetBody.new()
	cat.setup(true, null)
	host.add_child(cat)
	cat.global_position = Vector3(0, 0.05, 0)
	var order := {"pose": "walk", "target": Vector3(6, 1, 0), "speed": PetBrain.WALK_SPEED, "teleport": null}
	for i in 240:  # 4 seconds at 60 Hz
		cat.move_step(order, 1.0 / 60.0)
		await host.get_tree().physics_frame
	assert_true(cat.global_position.y > 0.9, "on top of the step (y %.2f)" % cat.global_position.y)
	assert_true(cat.global_position.x > 3.0, "and walked on (x %.2f)" % cat.global_position.x)
	cat.free()
	step.free()
	floor_box.free()


# --- Claiming ---------------------------------------------------------------------------------

func test_catnip_claims_the_cat() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	h.body.global_position = s.cat.global_position + Vector3(1, -0.5, 0)
	var guest := Inventory.new(h.c.registry)
	h.c.inventories[2] = guest
	assert_eq(s.handle_interact(2, "catnip"), "no_item", "no catnip, no claim")
	assert_eq(s.owner_name, "")
	guest.add("catnip", 2)
	s.brain.machine.apply_damage(5.0)
	assert_eq(s.handle_interact(2, "catnip"), "claimed")
	assert_eq(s.owner_name, "Guest")
	assert_eq(guest.count("catnip"), 1, "one is used up")
	assert_near(s.brain.machine.health, s.brain.machine.max_health - 5.0 + PetBrain.COMFORT_HEAL, 0.01, "and it is comforted")
	assert_true(h.sent.has([2, &"pet_state", ["p1", "cat", "Biscuit", "following", false, "Guest", false, 0]]), "everyone learns whose cat it is")
	assert_true(h.sent.has([2, &"pet_event", ["p1", "claimed", "Guest"]]))
	assert_eq(s.handle_interact(2, "catnip"), "treat", "already theirs")
	assert_eq(guest.count("catnip"), 0)
	# Claimed for good: another player's treat changes nothing.
	s.owner_name = "Someone"
	guest.add("catnip", 1)
	assert_eq(s.handle_interact(2, "catnip"), "treat")
	assert_eq(s.owner_name, "Someone", "still Someone's cat")
	s.owner_name = "Guest"
	assert_eq(s.handle_interact(2, "stick"), "no_item", "only treats")
	# It follows its owner, even after someone else asked it to come along.
	s.leader_id = 7
	assert_eq(s.leader_peer(), 2)
	h.mm.players.erase(2)
	assert_eq(s.leader_peer(), 7, "owner away: whoever looked after it last")
	h.mm.players[2] = {"name": "Guest", "id": GUEST_ID}
	_free_host_pet(h)


func test_owner_is_saved() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	h.s.owner_name = "Guest"
	var env := WorldSaver.make_envelope(h.c.edit_log, null, {}, h.s.to_save())
	_free_host_pet(h)
	var pet := WorldSaver.pet_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(env))).envelope, float(env.saved_unix))
	assert_eq(pet.owner, "Guest")
	var h2 := _host_pet(Vector3(0, 30, 0), pet)
	assert_eq(h2.s.owner_name, "Guest", "still their cat after Continue")
	_free_host_pet(h2)
	assert_eq(WorldSaver.pet_from({"pets": [{"owner": 5}]}, 0.0).owner, "", "junk owner ignored")


func test_catnip_comes_from_wildflowers() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.bonus_drop("wildflower").get("item"), "catnip", "picking flowers sometimes gives catnip")
	var crafter := Crafter.load_file(reg)
	assert_eq(crafter.recipes["catnip"].inputs, {"wildflower": 2})
	assert_eq(crafter.recipes["catnip"].station, "hand")
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Biscuit", "Guest", "catnip"),
		Strings.t("ui.interact.treat_pet", {"name": "Biscuit", "item": "catnip"}) + "\n" + Strings.t("ui.interact.owned_pet", {"player": "Guest"}))
	assert_eq(InteractPrompt.cat_prompt_text("following", false, "Biscuit", "", "dirt"),
		Strings.t("ui.interact.stay_pet", {"name": "Biscuit"}), "only a treat changes what E does")


# --- Ownership by player ID (S3-0) ------------------------------------------------------------

func _claim_as_guest(h: Dictionary) -> void:
	h.body.global_position = h.s.cat.global_position + Vector3(1, -0.5, 0)
	var inv := Inventory.new(h.c.registry)
	inv.add("catnip", 1)
	h.c.inventories[2] = inv
	assert_eq(h.s.handle_interact(2, "catnip"), "claimed")


func test_claim_records_the_player_id() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	_claim_as_guest(h)
	assert_eq(h.s.owner_id, GUEST_ID)
	assert_eq(h.s.owner_name, "Guest")
	assert_eq(h.s.to_save()[0].owner_id, GUEST_ID, "saved with the world")
	_free_host_pet(h)


func test_same_name_is_not_the_owner() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	_claim_as_guest(h)
	h.mm.players.erase(2)
	h.mm.players[3] = {"name": "Guest", "id": OTHER_ID}
	h.s.leader_id = 7
	assert_false(h.s.adopt_owner(3), "a namesake takes nothing")
	assert_eq(h.s.owner_id, GUEST_ID)
	assert_eq(h.s.leader_peer(), 7, "it does not follow the namesake as its owner")
	h.mm.players[2] = {"name": "Guest", "id": GUEST_ID}
	assert_eq(h.s.leader_peer(), 2, "only the real owner")
	_free_host_pet(h)


func test_renamed_owner_keeps_the_cat() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	_claim_as_guest(h)
	h.mm.players[2] = {"name": "Gus", "id": GUEST_ID}  # rejoined under a new name
	h.sent.clear()
	assert_true(h.s.adopt_owner(2))
	assert_eq(h.s.owner_name, "Gus", "shown under the new name")
	assert_eq(h.s.leader_peer(), 2)
	assert_true(h.sent.has([2, &"pet_state", ["p1", "cat", "Biscuit", h.s.state, h.s.sitting, "Gus", false, 0]]), "everyone sees the new name")
	assert_false(h.s.adopt_owner(2), "nothing more to change")
	_free_host_pet(h)


func test_spike2_save_goes_to_the_player_with_that_name() -> void:
	# A format 3 save: the owner is known only by name.
	var machine := PetStateMachine.new()
	var d := machine.to_dict()
	d["owner"] = "Guest"
	var old := {"format_version": 3, "terrain_version": TerrainGenerator.VERSION, "saved_unix": 0,
		"world": WorldEditLog.new(SEED).to_dict(), "pets": [d], "structures": {"opened_chests": []}}
	var r := WorldSave.migrate(JSON.parse_string(JSON.stringify(old)))
	assert_true(r.ok)
	assert_eq(r.envelope.format_version, WorldSave.FORMAT_VERSION)
	assert_eq(r.envelope.pets[0].owner_id, "", "not known yet")
	var pet := WorldSaver.pet_from(r.envelope, 0.0)
	assert_eq(pet.owner, "Guest")
	assert_eq(pet.owner_id, "")
	var h := _host_pet(Vector3(0, 30, 0), pet)
	assert_eq(h.s.owner_id, "", "nobody matched yet (the guest joins after the world starts)")
	h.mm.players[3] = {"name": "Someone", "id": OTHER_ID}
	assert_false(h.s.adopt_owner(3), "a different name does not take it")
	assert_true(h.s.adopt_owner(2), "the player with the saved name does")
	assert_eq(h.s.owner_id, GUEST_ID)
	h.mm.players[3] = {"name": "Guest", "id": OTHER_ID}
	assert_false(h.s.adopt_owner(3), "and a later namesake cannot")
	assert_eq(h.s.owner_id, GUEST_ID)
	_free_host_pet(h)


func test_owner_id_survives_save_and_continue() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	_claim_as_guest(h)
	var env := WorldSaver.make_envelope(h.c.edit_log, null, {}, h.s.to_save())
	_free_host_pet(h)
	var pet := WorldSaver.pet_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(env))).envelope, float(env.saved_unix))
	assert_eq(pet.owner_id, GUEST_ID)
	var h2 := _host_pet(Vector3(0, 30, 0), pet)
	assert_eq(h2.s.owner_id, GUEST_ID)
	assert_eq(h2.s.leader_peer(), 2)
	_free_host_pet(h2)
	assert_eq(WorldSaver.pet_from({"pets": [{"owner_id": "bad id"}]}, 0.0).owner_id, "", "junk ID ignored")


# --- Many pets (S3-5) -------------------------------------------------------------------------

func test_many_pets_each_with_their_own_id_and_mind() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	assert_eq(s.pets.keys(), ["p1"], "a new world has its cat")
	for i in 9:
		assert_true(s.spawn_pet("cat", HOME + Vector3(i, 0.5, 3)) != null)
	assert_eq(s.pets.size(), 10)
	var ids := {}
	var brains := {}
	for p: PetSync.Pet in s.pets.values():
		ids[p.id] = true
		brains[p.brain] = true
		assert_true(PetSync.is_valid_pet_id(p.id))
	assert_eq(ids.size(), 10, "unique IDs")
	assert_eq(brains.size(), 10, "each has its own state machine")
	assert_eq(s.first.pet_name, "Biscuit", "the first pet is still Biscuit")
	assert_true(h.sent.any(func(m: Array) -> bool: return m[1] == &"pet_state" and m[2][0] == "p10"), "guests learn of new pets")
	# Interacting with one pet changes only that one.
	var p5: PetSync.Pet = s.pet("p5")
	h.body.global_position = p5.body.global_position + Vector3(1, -0.5, 0)
	assert_eq(s.handle_interact(2, "", "p5"), "stay")
	assert_true(p5.sitting)
	assert_false(s.first.sitting)
	assert_eq(s.handle_interact(2, "", "p99"), "no_pet")
	_free_host_pet(h)


func test_only_nearby_pets_send_poses() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	s.spawn_pet("cat", Vector3(10, 30, 0))
	s.spawn_pet("cat", Vector3(PetSync.POSE_RANGE + 20.0, 30, 0))
	var ids: Array = s.poses_near(2).map(func(e: Array) -> String: return e[0])
	assert_true("p2" in ids and not "p3" in ids, "near yes, far no (%s)" % [ids])
	assert_eq(s.poses_near(99), [], "no body, no poses")
	_free_host_pet(h)


func test_every_pet_survives_save_and_continue() -> void:
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	for i in 11:
		s.spawn_pet("cat", Vector3(i * 2, 31, 5), "Pip %d" % i)
	s.pet("p4").brain.machine.apply_damage(5.0)
	s.pet("p7").brain.machine.mark_lost()
	s.pet("p9").owner_id = GUEST_ID
	s.pet("p9").owner_name = "Guest"
	var env := WorldSaver.make_envelope(h.c.edit_log, null, {}, s.to_save())
	_free_host_pet(h)
	var loaded := WorldSave.migrate(JSON.parse_string(JSON.stringify(env)))
	var saved := WorldSaver.pets_from(loaded.envelope, float(env.saved_unix) + 1.0)
	assert_eq(saved.size(), 12)
	var h2 := _host_pet(Vector3(0, 30, 0), saved)
	var s2: PetSync = h2.s
	assert_eq(s2.pets.size(), 12, "every pet came back")
	assert_eq(s2.pet("p1").pet_name, "Biscuit")
	assert_eq(s2.pet("p5").pet_name, "Pip 3")
	assert_eq(s2.pet("p5").body.global_position, Vector3(6, 31, 5))
	assert_near(s2.pet("p4").brain.machine.health, s2.pet("p4").brain.machine.max_health - 5.0, 0.01)
	assert_eq(s2.pet("p7").brain.state_name(), "lost", "still lost, still on its way home")
	assert_eq(s2.pet("p9").owner_id, GUEST_ID)
	var fresh := s2.spawn_pet("cat", HOME)
	assert_eq(fresh.id, "p13", "new IDs never reuse old ones")
	_free_host_pet(h2)


func test_spike3_saves_with_one_cat_migrate() -> void:
	var m := PetStateMachine.new()
	var d := m.to_dict()
	d["owner"] = "Guest"
	d["owner_id"] = GUEST_ID
	var env := {"format_version": 5, "saved_unix": 1000, "pets": [d], "world": {}}
	var r := WorldSave.migrate(env)
	assert_true(r.ok)
	var p: Dictionary = r.envelope.pets[0]
	assert_eq([p.id, p.species, p.name], ["p1", "cat", ""])
	var h := _host_pet(Vector3(0, 30, 0), WorldSaver.pets_from(r.envelope, 1000.0))
	assert_eq(h.s.first.pet_name, "Biscuit", "an empty name is the species' default")
	assert_eq(h.s.first.owner_id, GUEST_ID)
	_free_host_pet(h)


func test_bad_pet_data_from_the_network_or_a_save_is_ignored() -> void:
	var c := _controller()
	var s := PetSync.new()
	host.add_child(s)
	s.setup(c, HOME, null, 0)
	s.pet_state(5, "cat", "X", "following", false, "")
	s.pet_state("p1", "cat", "X", "following", "yes", "")
	assert_eq(s.pets.size(), 0, "junk makes no pet")
	s.pet_state("p1", "no_such_species", "Rex", "following", false, "")
	assert_eq(s.pet("p1").species.id, "cat", "unknown species: drawn as a cat")
	s.pet_poses("junk")
	s.pet_poses([["p1", Vector3(INF, 0, 0), 0.0, "walk", 1.0], ["p1"], 7])
	s.pet_event("p404", "lost", "")
	s.free()
	c.free()
	var h := _host_pet(Vector3(0, 30, 0), [{"id": "p1"}, {"id": "p1"}, {"id": "../x", "species": 3, "name": 12}])
	assert_eq(h.s.pets.size(), 3)
	assert_eq(h.s.pets.keys().size(), 3, "duplicate and bad IDs get new ones")
	for p: PetSync.Pet in h.s.pets.values():
		assert_true(PetSync.is_valid_pet_id(p.id), p.id)
	_free_host_pet(h)


func test_fuzz_many_pets_always_recover() -> void:
	# Random things happen to twelve pets at once; every pet must always be able to come back, and the
	# world must always save and load every one of them.
	var h := _host_pet(Vector3(0, 30, 0))
	var s: PetSync = h.s
	for i in 11:
		s.spawn_pet("cat", HOME + Vector3(i, 0.5, -3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var ids: Array = s.pets.keys()
	for step in 600:
		var p: PetSync.Pet = s.pet(ids[rng.randi() % ids.size()])
		match rng.randi() % 6:
			0:
				p.brain.machine.apply_damage(rng.randf_range(0.0, 30.0))
			1:
				p.brain.machine.mark_lost()
			2:
				p.brain.interact()
			3:
				p.brain.machine.heal(rng.randf_range(0.0, 10.0))
			_:
				pass
		for q: PetSync.Pet in s.pets.values():
			q.brain.decide(q.body.global_position, [h.body.global_position], rng.randf_range(0.05, 3.0))
	# Left alone long enough, every pet is back on its feet.
	for i in 400:
		for q: PetSync.Pet in s.pets.values():
			q.brain.decide(q.body.global_position, [q.body.global_position], 1.0)
	for q: PetSync.Pet in s.pets.values():
		assert_true(q.brain.state_name() in ["following", "recovering"], "%s recovered (%s)" % [q.id, q.brain.state_name()])
	assert_eq(WorldSaver.pets_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(
		WorldSaver.make_envelope(h.c.edit_log, null, {}, s.to_save())))).envelope, 0.0).size(), 12)
	_free_host_pet(h)


func test_a_pet_down_inside_a_bed_steps_up_onto_the_cushion() -> void:
	var bed := BlockLibrary.CAT_BED
	assert_near(PetBody.small_top(bed, Vector3(0.5, 0.0, 0.5)), 0.3, 0.001, "on the bed's floor: up to the top")
	assert_eq(PetBody.small_top(bed, Vector3(0.5, 0.3, 0.5)), 0.0, "already on top")
	assert_eq(PetBody.small_top(bed, Vector3(0.02, 0.0, 0.5)), 0.0, "beside the bed, not in it")
	assert_eq(PetBody.small_top(TerrainGenerator.GRASS, Vector3(0.5, 0.0, 0.5)), 0.0)
	assert_near(PetBody.small_top(BlockLibrary.LANTERN, Vector3(0.5, 0.2, 0.5)), 0.62, 0.001)


## S28-5: one that rests is seen to only every few ticks. Falling, it was taken for caught, and hopped higher and higher through the air.
func test_a_pet_that_is_seen_to_rarely_falls_all_the_same() -> void:
	var cat := PetBody.new()
	cat.setup(true, null)
	host.add_child(cat)
	cat.global_position = Vector3(0, 30, 0)
	await host.get_tree().physics_frame
	var top := 30.0
	for i in 60:
		cat.move_step({"target": null, "pose": "lie", "speed": 0.0, "teleport": null}, 8.0 / 60.0)
		top = maxf(top, cat.global_position.y)
	assert_true(top <= 30.0 and cat.global_position.y < 20.0, "%.1f, at most %.1f" % [cat.global_position.y, top])
	cat.free()


## S23-5: caught between two edges with nothing under it, a pet "fell" faster and faster without moving, and took
## more and more of the computer's time.
func test_a_pet_caught_on_an_edge_hops_free() -> void:
	# Squeezed between two walls, a little too close together for it.
	var a := _static_box(Vector3(1, 12, 6), Vector3(-0.5 - 0.17, 0, 0))
	var b := _static_box(Vector3(1, 12, 6), Vector3(0.5 + 0.17, 0, 0))
	var cat := PetBody.new()
	cat.setup(true, null)
	host.add_child(cat)
	cat.global_position = Vector3(0, 3, 0)
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	var hopped := false
	var fastest := 0.0
	for i in 600:
		cat.move_step({"target": null, "pose": "idle", "speed": 0.0, "teleport": null}, 1.0 / 60.0)
		hopped = hopped or cat.velocity.y > 1.0
		if i > 300:
			fastest = minf(fastest, cat.velocity.y)
	assert_true(hopped, "it hops when it is caught")
	assert_true(fastest > -20.0, "and does not go on falling faster where it hangs (%.0f)" % fastest)
	for n: Node in [cat, a, b]:
		n.free()
