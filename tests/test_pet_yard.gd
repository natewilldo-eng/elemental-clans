extends "res://tests/base_test.gd"
## S23-1: more pets than come along: five go with their player, the others live at home round a pet post, are never lost,
## are no work, and come when they are asked.

const SEED := 12345
const ID_A := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const ID_B := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const HOME := Vector3(0.5, 29, 0.5)
const POST := Vector3i(60, 61, 60)
const A := 2
const B := 3

var _n := 0


## Two players over a floor of planks high up at POST, and a pet post on it.
func _world(post: bool = true) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	for x in range(-7, 8):
		for z in range(-7, 8):
			c.world_edit(POST + Vector3i(x, -1, z), BlockLibrary.PLANKS)
	var bodies := {}
	for peer in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(200, 30, 200)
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
	s.setup(c, HOME, null, 1)
	if post:
		assert_true(c.world_edit(POST, BlockLibrary.PET_POST).ok)
	return {"c": c, "s": s, "bodies": bodies, "mm": mm, "sent": sent}


func _free(w: Dictionary) -> void:
	w.mm.players.erase(A)
	w.mm.players.erase(B)
	w.s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()
	PetBody.night = 0.0


func _tame(w: Dictionary, peer: int = A) -> PetSync.Pet:
	_n += 1
	w.c.inventories[peer].add("catnip", 1)
	var p: PetSync.Pet = w.s._add_wild({"key": "w%d_0_0" % (400 + _n), "pos": w.bodies[peer].global_position + Vector3(1.5, 0.5, 0),
		"species": "cat", "coat_roll": 0})
	assert_eq(w.s.handle_interact(peer, "catnip", p.id), "claimed")
	return p


func _kinds(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"pet_event").map(func(m: Array) -> String: return m[2][1])


func _from_post(at: Vector3) -> float:
	return Vector2(at.x - POST.x - 0.5, at.z - POST.z - 0.5).length()


func test_the_sixth_goes_to_live_at_the_post() -> void:
	var w := _world()
	var mine: Array = []
	for i in 8:
		mine.append(_tame(w))
	assert_eq(w.s.active_count(A), PetSync.MAX_ACTIVE)
	assert_eq(w.s.owned_count(A), 8)
	assert_eq(mine.slice(5).map(func(p: PetSync.Pet) -> String: return p.state), ["home", "home", "home"])
	assert_eq(_kinds(w, A).count("claimed_home"), 3, "and Ana is told")
	var places := {}
	for p: PetSync.Pet in mine.slice(5):
		assert_eq(p.post, POST)
		assert_true(_from_post(p.body.global_position) <= PetYard.ROAM and p.body.global_position.y > 60.0, str(p.body.global_position))
		places[Vector3i(p.body.global_position)] = true
	assert_eq(places.size(), 3, "each at a place of its own")
	_free(w)


func test_who_comes_along_is_for_the_player_to_choose() -> void:
	var w := _world()
	var mine: Array = []
	for i in 6:
		mine.append(_tame(w))
	var last: PetSync.Pet = mine[5]
	assert_eq(w.s.handle_command(A, last.id, "follow"), "full", "five are with her")
	assert_true("full_along" in _kinds(w, A))
	assert_true(last.at_home)
	assert_eq(w.s.handle_command(A, last.id, "stay"), "home", "it stays anyway")
	assert_eq(w.s.handle_command(B, last.id, "follow"), "not_yours")
	assert_eq(w.s.handle_command(A, mine[0].id, "home"), "home")
	assert_eq([mine[0].state, mine[0].at_home, mine[0].brain.sitting], ["home", true, false])
	assert_eq(w.s.handle_command(A, last.id, "follow"), "follow")
	assert_eq([last.state, last.at_home, w.s.active_count(A)], ["following", false, 5])
	assert_true(last.body.global_position.distance_to(w.bodies[A].global_position) < 4.0, "it comes at once, from any distance")
	# E on one at home asks it along too, for its own person only.
	w.s.handle_command(A, mine[1].id, "home")
	w.bodies[A].global_position = mine[0].body.global_position + Vector3(1, 0, 0)
	w.bodies[B].global_position = w.bodies[A].global_position
	assert_eq(w.s.handle_interact(B, "", mine[0].id), "not_yours")
	assert_true(mine[0].at_home)
	assert_eq(w.s.handle_interact(A, "", mine[0].id), "follow")
	assert_false(mine[0].at_home)
	_free(w)


func test_they_stay_near_the_post_whoever_comes_and_goes() -> void:
	var w := _world()
	var p := _tame(w)
	w.s.handle_command(A, p.id, "home")
	w.mm.players.erase(A)  # Ana leaves the world, and Ben is far off
	for i in 1200:  # two minutes
		w.s._physics_process(0.1)
		if p.brain._wander_to is Vector3:  # (there is no ground to walk on in tests)
			p.body.global_position = p.brain._wander_to
		p.body.global_position.y = 61.05
		assert_true(p.state == "home" and _from_post(p.body.global_position) <= PetYard.ROAM + 4.0, "%s %s" % [p.state, p.body.global_position])
		if p.state != "home":
			break
	p.body.global_position = Vector3(500, 3, 500)  # wherever it got to, it finds its way back
	for i in 10:
		w.s._physics_process(0.1)
	assert_true(_from_post(p.body.global_position) <= PetYard.ROAM + 4.0, str(p.body.global_position))
	_free(w)


## AGENTS.md: every state has a way back.
func test_hurt_or_lost_at_home_it_gets_well_at_home() -> void:
	var w := _world()
	for how: String in ["hurt", "lost"]:
		var p := _tame(w)
		w.s.handle_command(A, p.id, "home")
		if how == "hurt":
			p.brain.machine.apply_damage(1000.0)
		else:
			p.brain.machine.mark_lost()
			p.body.global_position = Vector3(-300, 5, 40)
		w.s._physics_process(0.1)
		assert_true(p.state != "home", how)
		var steps := 0
		while p.state != "home" and steps < 9000:
			w.s._physics_process(0.5)
			p.body.global_position.y = 61.05
			steps += 1
		assert_eq(p.state, "home", how)
		assert_true(_from_post(p.body.global_position) <= PetYard.ROAM + 4.0, "%s: %s" % [how, p.body.global_position])
	_free(w)


func test_the_post_is_taken_away_or_there_never_was_one() -> void:
	var w := _world(false)
	var p := _tame(w)
	assert_eq(w.s.handle_command(A, p.id, "home"), "home")
	assert_eq([p.post, p.state, p.brain.yard], [null, "home", p.brain.home], "no post: where pets go home")
	assert_true(w.c.world_edit(POST, BlockLibrary.PET_POST).ok)
	assert_eq(p.post, POST, "it moves in when there is one")
	var other := POST + Vector3i(5, 0, 5)
	assert_true(w.c.world_edit(other, BlockLibrary.PET_POST).ok)
	assert_eq(p.post, POST, "and stays there")
	assert_true(w.c.world_edit(POST, TerrainGenerator.AIR).ok)
	assert_eq([p.post, p.state], [other, "home"])
	assert_true(w.c.world_edit(other, TerrainGenerator.AIR).ok)
	assert_eq([p.post, p.state], [null, "home"])
	_free(w)


func test_sent_home_from_beside_a_post_it_goes_to_that_one() -> void:
	var posts := {Vector3i(0, 60, 0): true, Vector3i(500, 60, 0): true}
	assert_eq(PetYard.choose(posts, Vector3(490, 60, 5), Vector3i(0, 60, 0), Vector3.ZERO), Vector3i(500, 60, 0), "the one here")
	assert_eq(PetYard.choose(posts, Vector3(250, 60, 5), Vector3i(500, 60, 0), Vector3.ZERO), Vector3i(500, 60, 0), "where the others are")
	assert_eq(PetYard.choose(posts, Vector3(250, 60, 5), null, Vector3(100, 60, 0)), Vector3i(0, 60, 0), "the nearest to home")
	assert_eq(PetYard.choose({}, Vector3.ZERO, null, Vector3.ZERO), null)


func test_beds_at_night_and_up_in_the_morning() -> void:
	var w := _world()
	var bed := POST + Vector3i(3, 0, 3)
	assert_true(w.c.world_edit(bed, BlockLibrary.PET_BED).ok)
	var p := _tame(w)
	w.s.handle_command(A, p.id, "home")
	PetBody.night = 1.0
	for i in 80:
		w.s._physics_process(0.1)
	assert_eq([p.bed, w.s.bed_claims.get(bed)], [bed, p.id])
	PetBody.night = 0.0
	for i in 5:
		w.s._physics_process(0.1)
	assert_eq([p.bed, w.s.bed_claims.has(bed), p.state], [null, false, "home"])
	_free(w)


func test_at_home_they_are_no_work() -> void:
	var c := PetCare.new()
	for n: String in PetCare.NEEDS:
		c.needs[n] = 0.0
	c.settle()
	assert_true(c.is_content(), "never short of anything")


func test_given_away_and_released_from_home() -> void:
	var w := _world()
	for i in 5:
		_tame(w, B)
	var p := _tame(w)
	w.s.handle_command(A, p.id, "home")
	assert_eq(w.s.handle_command(A, p.id, "give", str(B)), "offered")
	assert_eq(w.s.handle_command(B, p.id, "accept"), "given")
	assert_eq([p.owner_id, p.at_home, w.s.active_count(B)], [ID_B, true, 5], "Ben has five with him: it lives at home")
	assert_true(str(w.s.handle_command(B, p.id, "release")).begins_with("released"))
	assert_false(p.at_home)
	_free(w)


func test_kept_in_a_save_and_older_worlds_open() -> void:
	var w := _world()
	var p := _tame(w)
	var q := _tame(w)
	w.s.handle_command(A, p.id, "home")
	var env := WorldSaver.make_envelope(w.c.edit_log, null, {}, w.s.to_save())
	var back := WorldSaver.pets_from(WorldSave.migrate(JSON.parse_string(JSON.stringify(env))).envelope, 0.0)
	var got := {}
	for d: Dictionary in back:
		got[d.id] = d
	assert_eq(got[p.id].at_home, POST)
	assert_false(got[q.id].has("at_home"))
	for id: String in [p.id, q.id]:
		w.s.pets[id].body.queue_free()
		w.s.pets.erase(id)
	var again: PetSync.Pet = w.s._add_host_pet(got[p.id])
	assert_eq([again.at_home, again.post, again.state, again.owner_id], [true, POST, "home", ID_A])
	assert_false(w.s._add_host_pet(got[q.id]).at_home)
	var old := WorldSave.migrate({"format_version": 54, "pets": [{"id": "p1", "species": "cat"}]})
	assert_true(old.ok)
	assert_eq(int(old.envelope.format_version), WorldSave.FORMAT_VERSION)
	_free(w)


func test_the_window_shows_who_is_along_and_who_is_at_home() -> void:
	var w := _world()
	for i in 7:
		_tame(w)
	var panel := PetsPanel.new()
	panel.setup(w.s)
	host.add_child(panel)
	var was: Variant = w.mm.players.get(1)
	w.mm.players[1] = w.mm.players[A]  # (as Ana sees it)
	panel._root.visible = true
	panel.refresh()
	var words := _words(panel._rows)
	assert_true(Strings.t("ui.pets.along", {"count": 5, "max": 5}) in words, str(words))
	assert_true(Strings.t("ui.pets.at_home", {"count": 2}) in words)
	assert_eq([words.count(Strings.t("ui.pets.take")), words.count(Strings.t("ui.pets.home"))], [2, 5])
	panel.free()
	if was == null:
		w.mm.players.erase(1)
	else:
		w.mm.players[1] = was
	_free(w)


func _words(under: Node) -> Array:
	var out: Array = []
	for c in under.get_children():
		if c is Label or c is Button:
			out.append(c.get("text"))
		out.append_array(_words(c))
	return out


func test_everything_has_its_words() -> void:
	for key: String in ["pet.full_along", "pet.claimed_home", "ui.pets.take", "ui.interact.pet_post", "ui.interact.take_pet"]:
		assert_true(Strings.has(key), key)
	assert_eq(PetsPanel.state_text("home", false), Strings.t("ui.pets.state.home"))
	assert_eq(ItemRegistry.load_file().block_id("pet_post"), BlockLibrary.PET_POST)
