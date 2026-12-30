extends "res://tests/base_test.gd"
## S5-14: the jeep: mending it, how it drives over blocks, stopping for others, seats, the pet that rides
## along, saving, and that it can never be lost.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const STEP := 1.0 / 60.0

var _blocks: Dictionary = {}


## Flat ground with its top at y = 10, but for what _blocks says.
func _block(c: Vector3i) -> int:
	return _blocks.get(c, T.GRASS if c.y < 10 else T.AIR)


func _motion() -> JeepMotion:
	_blocks = {}
	var m := JeepMotion.new(JeepRules.load_file(), _block)
	m.place(Vector3(0.5, 10, 0.5), 0.0)
	return m


func _drive(m: JeepMotion, seconds: float, throttle: float, steer := 0.0, others: Array = []) -> void:
	for i in int(seconds / STEP):
		m.step(STEP, throttle, steer, false, others)


func _wall(z: int, y0: int, y1: int, id := T.STONE, depth := 1) -> void:
	for x in range(-6, 7):
		for y in range(y0, y1 + 1):
			for k in depth:
				_blocks[Vector3i(x, y, z - k)] = id


## A host's JeepSync on flat ground, with player 1 (Ada) and player 7 (Bo) beside it.
func _world(sent: Array) -> Dictionary:
	_blocks = {}
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	c.inventories[7] = Inventory.new(reg)
	c.edit_log.terrain_getter = _block
	host.add_child(c)
	var a := Node3D.new()
	var b := Node3D.new()
	host.add_child(a)
	host.add_child(b)
	var j := JeepSync.new()
	j.setup(c, SEED, 1, {"pos": [0.5, 10, 0.5], "yaw": 0.0})
	j.bodies = func() -> Dictionary: return {1: a, 7: b}
	j.player_for = func(peer: int) -> Node3D: return {1: a, 7: b}.get(peer)
	j.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(j)
	j.set_process(false)
	j.set_physics_process(false)
	a.global_position = Vector3(-1.8, 10, 0.5)
	b.global_position = Vector3(2.8, 10, 0.5)
	return {"j": j, "c": c, "a": a, "b": b}


func _free(w: Dictionary) -> void:
	for n: Node in w.values():
		n.free()


func _mend(j: JeepSync) -> void:
	j.parts = j.rules.parts.duplicate()


func test_the_data() -> void:
	var reg := ItemRegistry.load_file()
	var r := JeepRules.load_file(reg)
	assert_eq(r.parts.size(), 6, "every part is a real item")
	assert_true(r.num("road_speed") > r.num("speed") and r.num("speed") > PlayerController.SPRINT_SPEED, "faster than running")
	var bad := JeepRules.from_dict({"speed": "fast", "turn": -1, "parts": {"unobtainium": 3, "planks": -2}}, reg)
	assert_eq([bad.num("speed"), bad.num("turn"), bad.parts], [JeepRules.DEFAULTS.speed, JeepRules.DEFAULTS.turn, JeepRules.DEFAULT_PARTS])
	for key: String in JeepSync.EVENTS.values():
		assert_true(Strings.has(key), key)


func test_mending_takes_only_what_is_missing() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	var inv: Inventory = w.c.inventories[7]
	assert_eq(j.handle_use(7, 1000), "nothing", "empty hands")
	assert_true(sent.any(func(m: Array) -> bool: return m[0] == 7 and m[1] == &"jeep_event" and m[2][0] == "nothing"))
	inv.add("log", 10)
	inv.add("planks", 3)
	assert_eq(j.handle_use(7, 2000), "parts")
	assert_eq([inv.count("log"), inv.count("planks")], [6, 0], "no more than it needs")
	assert_eq(j.rules.missing(j.parts), {"planks": 5, "glass": 2, "lantern": 2, "stick": 8, "charcoal": 4})
	assert_eq(j.seats, [0, 0] as Array[int], "nobody gets in before it is mended")
	for item: String in j.rules.missing(j.parts):
		inv.add(item, 20)
	assert_eq(j.handle_use(7, 3000), "mended")
	assert_eq([inv.count("planks"), inv.count("charcoal")], [15, 16])
	assert_eq(j.handle_use(7, 3100), "", "not twice in one press")
	assert_eq(j.handle_use(7, 4000), "drive")
	_free(w)


func test_it_drives_steers_brakes_and_reverses() -> void:
	var m := _motion()
	_drive(m, 4.0, 1.0)
	assert_near(m.speed, m.rules.num("speed"), 0.01)
	assert_true(m.pos.z < -20.0 and absf(m.pos.x - 0.5) < 0.01 and m.pos.y == 10.0, "straight ahead %s" % m.pos)
	_drive(m, 0.5, 1.0, 1.0)
	assert_true(m.yaw < -0.2, "right is right")
	for i in 60:
		m.step(STEP, 1.0, 0.0, true, [])
	assert_eq(m.speed, 0.0, "braked")
	_drive(m, 1.0, 0.0, 1.0)
	assert_true(m.at_rest(), "does not turn on the spot")
	_drive(m, 2.0, -1.0)
	assert_near(m.speed, -m.rules.num("reverse_speed"), 0.01)
	var road := _motion()
	for z in range(-90, 4):
		for x in range(-2, 4):
			_blocks[Vector3i(x, 9, z)] = T.PATH
	_drive(road, 4.0, 1.0)
	assert_near(road.speed, road.rules.num("road_speed"), 0.01, "faster on the road")


func test_it_climbs_one_block_but_not_two_and_never_enters_a_wall() -> void:
	var m := _motion()
	for z in range(-40, -7):
		_wall(z, 10, 10)
	_drive(m, 3.0, 1.0)
	assert_true(m.pos.z < -12.0, "over the step %s" % m.pos)
	assert_near(m.pos.y, 11.0, 0.01)
	var steep := _motion()
	_wall(-8, 10, 11, T.STONE, 6)
	_drive(steep, 3.0, 1.0)
	assert_near(steep.pos.y, 10.0, 0.01)
	assert_true(steep.pos.z - JeepMotion.HALF.y >= -7.01, "stopped at the wall %s" % steep.pos)
	assert_eq(steep.stopped_by, "blocked")
	_drive(steep, 1.0, -1.0)
	assert_true(steep.pos.z > -4.0, "and backs away")
	var hill := _motion()
	for i in 12:  # a hillside, one up for each block along
		for z in range(-40, -7 - i):
			_wall(z, 10 + i, 10 + i)
	_drive(hill, 4.5, 1.0)
	assert_true(hill.pos.y > 19.0, "up a steep hillside %s" % hill.pos)


func test_it_falls_softly_and_stops_at_deep_water() -> void:
	var m := _motion()
	for z in range(-60, -7):
		for x in range(-6, 7):
			for y in range(6, 10):
				_blocks[Vector3i(x, y, z)] = T.AIR
	_drive(m, 3.0, 1.0)
	assert_near(m.pos.y, 6.0, 0.01, "down off the ledge")
	var pond := _motion()
	for z in range(-60, -7):
		for x in range(-6, 7):
			for y in range(6, 10):
				_blocks[Vector3i(x, y, z)] = T.WATER
	_drive(pond, 3.0, 1.0)
	assert_eq([pond.pos.y, pond.stopped_by], [10.0, "water"])
	assert_true(pond.pos.z > -7.0)
	var ford := _motion()
	for z in range(-14, -7):
		for x in range(-6, 7):
			_blocks[Vector3i(x, 9, z)] = T.WATER
	_drive(ford, 9.0, 1.0)
	assert_true(ford.pos.z < -16.0, "wades through shallow water %s" % ford.pos)


func test_it_never_reaches_anyone_whatever_the_driver_does() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for trial in 40:
		var m := _motion()
		var who := Vector3(rng.randf_range(-1.2, 2.2), 10, rng.randf_range(-25, -8))
		for i in 420:
			m.step(STEP, 1.0, rng.randf_range(-0.2, 0.2), false, [who])
			var to := who - m.pos
			var inside := absf(to.dot(JeepMotion.right_of(m.yaw))) < JeepMotion.HALF.x and absf(to.dot(JeepMotion.forward_of(m.yaw))) < JeepMotion.HALF.y
			assert_false(inside, "trial %d: never touches them" % trial)
			if inside:
				return
	var back := _motion()
	_drive(back, 4.0, -1.0, 0.0, [Vector3(0.5, 10, 7)])
	assert_true(back.pos.z + JeepMotion.HALF.y < 6.5, "nor backwards")
	assert_eq(back.stopped_by, "someone")
	_drive(back, 1.0, 1.0, 0.0, [Vector3(0.5, 10, 7)])
	assert_true(back.speed > 1.0, "and can drive away from them")


func test_two_seats_and_only_the_driver_drives() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	_mend(j)
	w.b.global_position = Vector3(30, 10, 0)
	assert_eq(j.handle_use(7, 1000), "", "too far away")
	w.b.global_position = Vector3(2.0, 10, 0.5)
	assert_eq(j.handle_use(7, 2000), "drive")
	assert_eq(j.handle_use(1, 2000), "ride")
	assert_eq(j.seats, [7, 1] as Array[int])
	assert_true(j.is_riding(7) and j.is_riding(1) and not j.is_riding(0))
	j.take_keys(1, 1.0, 0.0, false)
	j.tick(STEP)
	assert_eq(j.motion.speed, 0.0, "the passenger's keys do nothing")
	j.take_keys(7, INF, 0.0, false)
	j.take_keys(7, "go", 0.0, false)
	j.tick(STEP)
	assert_eq(j.motion.speed, 0.0, "nor does nonsense")
	for i in 60:
		j.take_keys(7, 1.0, 0.0, false)
		j.tick(STEP)
	assert_true(j.motion.speed > 4.0)
	for i in 240:
		j.tick(STEP)
	assert_eq(j.motion.speed, 0.0, "a driver who goes quiet lets it roll to a stop")
	assert_eq(j.handle_use(7, 9000), "out")
	assert_eq(j.seats, [0, 1] as Array[int])
	var out: Array = sent.filter(func(m: Array) -> bool: return m[1] == &"jeep_out")
	assert_eq(out[0][0], 7)
	var at: Vector3 = out[0][2][0]
	assert_true(at.distance_to(j.motion.pos) > 1.2 and at.distance_to(j.motion.pos) < 3.0 and absf(at.y - 10.0) < 0.1, "beside it")
	j.leave(1)
	assert_eq(j.seats, [0, 0] as Array[int], "a player who left the game leaves their seat")
	_free(w)


func test_way_out_avoids_walls() -> void:
	var m := _motion()
	for y in range(10, 14):
		for z in range(-4, 5):
			_blocks[Vector3i(-2, y, z)] = T.STONE
	assert_true(m.way_out(-1.0).x > 1.0, "the other side")
	for y in range(10, 14):
		for z in range(-6, 7):
			for x in [2, 3]:
				_blocks[Vector3i(x, y, z)] = T.STONE
	m.forget()
	assert_true(absf(m.way_out(-1.0).z - 0.5) > 1.5, "behind it")


## Pets for `w`, who know its jeep. Biscuit is there already.
func _pets(w: Dictionary) -> PetSync:
	var j: JeepSync = w.j
	var s := PetSync.new()
	s.player_for = j.player_for
	s.player_positions = func() -> Array: return [w.a.global_position]
	s.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(s)
	s.setup(w.c, Vector3(0.5, 10, 0.5), null, 1)
	s.set_physics_process(false)
	j.pets = s
	s.rides = j.pet_seat
	s.is_riding = j.is_riding
	return s


func _owned(s: PetSync, species: String, at: Vector3, called: String) -> PetSync.Pet:
	var p: PetSync.Pet = s.spawn_pet(species, at, called)
	p.owner_name = "Ada"
	return p


func test_pets_ride_along_and_the_others_wait() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	_mend(j)
	var s := _pets(w)
	var cat: PetSync.Pet = s.first
	cat.body.global_position = Vector3(-3, 10, 2)
	var two: PetSync.Pet = _owned(s, "mosspuff", Vector3(-3.5, 10, 2), "Moss")
	var three: PetSync.Pet = _owned(s, "skerrel", Vector3(-4, 10, 2), "Nut")
	var dog: PetSync.Pet = _owned(s, "wild_dog", Vector3(-6, 10, 4), "Rex")
	assert_eq(j.handle_use(1, 1000), "drive")
	assert_eq(j.pet_ids, [cat.id, two.id, three.id] as Array[String], "the nearest hop in, one of them up front")
	j.motion.pos = Vector3(200, 10, 0)  # far away in no time
	w.a.global_position = Vector3(200, 10, 0)
	var stayed := dog.body.global_position
	for i in 60 * 40:
		s._physics_process(STEP)
	assert_eq(dog.brain.machine.state, PetStateMachine.State.FOLLOWING, "the other waits and is not lost")
	assert_true(dog.body.global_position.distance_to(stayed) < 3.0 or dog.body.global_position.y < 9.0)
	j._seat_riders(0.0)
	for i in 3:
		var p: PetSync.Pet = [cat, two, three][i]
		assert_eq(p.body.pose, "sit")
		assert_near(p.body.global_position.distance_to(j.seat_transform(JeepSync.PET_SEATS[i]).origin), 0.0, 0.01)
	j.handle_use(1, 5000)
	assert_eq(j.pet_ids, ["", "", ""] as Array[String], "and hop out again")
	s.free()
	_free(w)


## S6-27: the passenger's seat is a player's first.
func test_a_player_takes_the_seat_a_pet_had() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	_mend(j)
	var s := _pets(w)
	var cat: PetSync.Pet = s.first
	cat.body.global_position = Vector3(-3, 10, 2)
	assert_eq(j.handle_use(1, 1000), "drive")
	assert_eq(j.pet_ids, [cat.id, "", ""] as Array[String])
	assert_eq((j.pet_seat(cat.id) as Transform3D).origin, j.seat_transform(JeepSync.PET_ALONE).origin, "alone, it has the middle")
	j.handle_use(1, 2000)
	var two: PetSync.Pet = _owned(s, "mosspuff", Vector3(-3.5, 10, 2), "Moss")
	var three: PetSync.Pet = _owned(s, "skerrel", Vector3(-4, 10, 2), "Nut")
	cat.body.global_position = Vector3(-3, 10, 2)
	j.handle_use(1, 3000)
	assert_eq(j.pet_ids, [cat.id, two.id, three.id] as Array[String])
	assert_eq(j.handle_use(7, 4000), "ride", "a pet up front does not keep a player out")
	assert_eq(j.seats, [1, 7] as Array[int])
	assert_eq(j.pet_ids, [cat.id, two.id, ""] as Array[String])
	assert_eq(j.pet_seat(three.id), null)
	var beside := three.body.global_position
	assert_true(absf(beside.x - j.motion.pos.x) > 1.2 and absf(beside.y - 10.0) < 0.1, "it stands beside it")
	w.a.global_position = j.motion.pos
	w.b.global_position = j.motion.pos
	var from := j.motion.pos
	for i in 120:
		s._physics_process(STEP)
		j.take_keys(1, 1.0, 0.0, false)
		j.tick(STEP)
	assert_true(j.motion.pos.distance_to(from) > 5.0, "the one that hopped down is not in its way")
	assert_eq(three.brain.machine.state, PetStateMachine.State.FOLLOWING, "it waits, and is not lost")
	# Back where it waits, the passenger gets out: there is room for it again.
	j.motion.pos = from
	three.body.global_position = beside  # (there is no ground in this test: it fell)
	j.handle_use(7, 9000)
	assert_eq(j.pet_ids, [cat.id, two.id, three.id] as Array[String], "it hops up again")
	# With room in the back, the one up front moves there.
	j.pet_ids.assign([cat.id, "", three.id])
	two.brain.sitting = true
	j.handle_use(7, 11000)
	assert_eq(j.pet_ids, [cat.id, three.id, ""] as Array[String])
	# The driver leaves the game: nobody is left to look after them but the passenger, who has none.
	j.leave(1)
	assert_eq(j.pet_ids, ["", "", ""] as Array[String])
	s.free()
	_free(w)


func test_saved_where_it_was_left_and_bad_saves_start_it_at_home() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	j.parts = {"planks": 3}
	j.found = true
	j.motion.place(Vector3(40.25, 10, -7.5), 1.25)
	var saved: Variant = JSON.parse_string(JSON.stringify(j.to_save()))
	var k := JeepSync.new()
	k.setup(w.c, SEED, 1, saved)
	assert_near(k.motion.pos.distance_to(Vector3(40.25, 10, -7.5)), 0.0, 0.001)
	assert_near(k.motion.yaw, 1.25, 0.001)
	assert_eq([k.parts, k.found], [{"planks": 3}, true])
	k.free()
	for bad: Variant in [null, {}, {"pos": [1, 2], "yaw": 0.0}, {"pos": [1, "a", 2], "yaw": 0.0}, {"pos": [0, -9999, 0], "yaw": 0.0}]:
		assert_false(j.load_saved(bad))
	assert_eq(j.rules.clean_parts({"planks": 999, "gold": 4, "glass": -3}), {"planks": 8})
	var env := WorldSave.migrate({"format_version": 12})
	assert_eq(env.envelope.jeeps[0], {}, "an older world: still where it was abandoned")
	_free(w)


func test_it_comes_back_from_deep_water_and_from_under_the_world() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	_mend(j)
	j.tick(STEP)
	for y in range(10, 14):
		for x in range(-4, 5):
			for z in range(-4, 5):
				_blocks[Vector3i(x + 60, y, z)] = T.WATER
	j.motion.place(Vector3(60.5, 10, 0.5), 0.0)
	for i in 60 * 5:
		j.tick(STEP)
	assert_near(j.motion.pos.distance_to(Vector3(0.5, 10, 0.5)), 0.0, 0.1, "out of the lake")
	for c: Vector3i in _blocks.keys():
		_blocks[c - Vector3i(60, 0, 0)] = T.WATER  # a flood where it stands
	j.motion.forget()
	for i in 60 * 5:
		j.tick(STEP)
	assert_true(j._is_dry(j.motion.pos, j.motion.yaw), "flooded: moved to dry ground close by %s" % j.motion.pos)
	assert_true(j.motion.pos.length() < 25.0)
	j.motion.place(Vector3(0.5, -500, 0.5), 0.0)
	j.tick(STEP)
	assert_true(j.motion.pos.y >= 10.0, "back from under the world")
	_free(w)


func test_digging_under_it_and_building_over_it() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	for x in range(-3, 4):
		for z in range(-3, 4):
			w.c.world_edit(Vector3i(x, 9, z), T.AIR)
	for i in 90:
		j.tick(STEP)
	assert_near(j.motion.pos.y, 9.0, 0.01, "settles into the hole")
	w.c.world_edit(Vector3i(0, 9, 0), T.STONE)
	for i in 120:
		j.tick(STEP)
	assert_true(j.motion.ground(j.motion.pos, j.motion.yaw).ok and j.motion.pos.y >= 9.0, "never stuck in a block")
	_free(w)


func test_guests_draw_what_the_host_sends() -> void:
	var sent: Array = []
	var w := _world(sent)
	var g := JeepSync.new()
	g.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	g.setup(w.c, SEED, 0)
	host.add_child(g)
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"req_jeep"), "asks when its world is ready")
	assert_false(g.known)
	w.j.handle_request(7)
	for m: Array in sent.duplicate():
		if m[1] == &"jeep_state":
			g.receive_state(m[2][0], m[2][1], m[2][2], m[2][3], m[2][4], m[2][5])
		elif m[1] == &"jeep_pose" or m[1] == &"jeep_stands":
			g.receive_pose(m[2][0], m[2][1], m[2][2], m[2][3], m[2][4])
	assert_true(g.known)
	assert_eq(g.shown.pos, w.j.motion.pos)
	g.receive_pose(Vector3.INF, 0.0, 0.0, 0.0, 0.0)
	g.receive_state("x", 1, 2, 3, 4, 5)
	g.receive_state({}, true, 7, 0, ["cat"], "")
	g.receive_state({}, true, 7, 0, ["cat", 2, ""], "")
	assert_eq(g.seats, [0, 0] as Array[int])
	g.receive_state({}, true, 7, 0, ["cat", "dog", ""], "")
	assert_eq(g.pet_ids, ["cat", "dog", ""] as Array[String], "a guest knows who rides where")
	assert_eq(g._net.pos, w.j.motion.pos, "nonsense changes nothing")
	var spot := g.spot_in_view(Vector3(-2.5, 11.5, 0.5), Vector3(1, -0.3, 0).normalized())
	assert_eq([spot.get("type"), spot.get("mended")], ["jeep", false])
	assert_true(InteractPrompt.prompt_text(spot, false).contains("Lantern"))
	assert_eq(g.spot_in_view(Vector3(-2.5, 11.5, 0.5), Vector3(-1, 0, 0)), {}, "looking away")
	g.free()
	_free(w)


func test_the_model_shows_what_is_missing() -> void:
	var r := JeepRules.load_file()
	var b := JeepBody.new()
	host.add_child(b)
	b.show_mended(r, {}, "")
	assert_eq([b.wheels.size(), b._lamps], [2, null])
	b.show_mended(r, r.parts, "")
	assert_eq(b.wheels.size(), 4)
	assert_true(b._lamps != null)
	b.show_at({"pos": Vector3(1, 2, 3), "yaw": 0.5, "pitch": 0.0, "roll": 0.0, "speed": 5.0}, 0.1, true, 22.0)
	assert_true(b._beam.visible, "lamps lit at night while driven")
	b.show_at({"pos": Vector3(1, 2, 3), "yaw": 0.5, "pitch": 0.0, "roll": 0.0, "speed": 5.0}, 0.1, true, 12.0)
	assert_false(b._beam.visible)
	b.free()


## It once stood at the world's middle before it was placed, and a player joining there took it for land
## that had loaded, and fell through the ground.
func test_it_is_never_taken_for_the_ground() -> void:
	var b := JeepBody.new()
	host.add_child(b)
	assert_eq(b._box.collision_layer, 0, "not solid before it has a place")
	var p: PlayerController = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	host.add_child(p)
	b.show_at({"pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "speed": 0.0}, 0.1, false, 12.0)
	assert_eq(b._box.collision_layer, JeepBody.LAYER)
	p.global_position = Vector3(0, 4, 0)
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	assert_false(p._ground_below(), "the jeep is not land")
	p.free()
	b.free()


func _fleet(sent: Array) -> Dictionary:
	var w := _world([])
	w.j.free()
	var f := JeepFleet.new()
	f.setup(w.c, SEED, 1, [{"pos": [0.5, 10, 0.5], "yaw": 0.0}, {"pos": [8.5, 10, 0.5], "yaw": 0.0}, {"pos": [30.5, 10, 0.5], "yaw": 0.0}, {"pos": [60.5, 10, 0.5], "yaw": 0.0}])
	f.give(&"bodies", func() -> Dictionary: return {1: w.a, 7: w.b})
	f.give(&"player_for", func(peer: int) -> Node3D: return {1: w.a, 7: w.b}.get(peer))
	f.give(&"transport", func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args]))
	host.add_child(f)
	for j in f.jeeps:
		j.set_process(false)
		j.set_physics_process(false)
	w.j = f
	return w


func test_two_players_drive_two_jeeps_at_once() -> void:
	var w := _fleet([])
	var f: JeepFleet = w.j
	w.b.global_position = Vector3(6.8, 10, 0.5)
	assert_eq(f.jeeps[0].handle_use(1, 0), "nothing", "each is mended on its own")
	_mend(f.jeeps[0])
	assert_false(f.jeeps[1].is_mended())
	_mend(f.jeeps[1])
	assert_eq(f.jeeps[0].handle_use(1, 1000), "drive")
	assert_eq(f.jeeps[1].handle_use(7, 1000), "drive")
	assert_true(f.is_riding(1) and f.is_riding(7) and f.mine() == f.jeeps[0])
	w.b.global_position = Vector3(1.8, 10, 0.5)
	assert_eq(f.jeeps[0].handle_use(7, 2000), "", "nobody sits in two")
	w.b.global_position = Vector3(200, 10, 0.5)  # (its body is not put in the seat here)
	w.a.global_position = Vector3(200, 10, 4.5)
	for i in 60:
		f.jeeps[0].take_keys(1, 1.0, 0.0, false)
		f.jeeps[1].take_keys(7, -1.0, 0.0, false)
		for j in f.jeeps:
			j.tick(1.0 / 30.0)
	assert_true(f.jeeps[0].motion.pos.z < -5.0 and f.jeeps[1].motion.pos.z > 3.0, "each goes its own way: %s %s" % [f.jeeps[0].motion.pos, f.jeeps[1].motion.pos])
	assert_near(f.jeeps[2].motion.pos.x, 30.5, 0.01, "the others stay")
	var saved: Variant = JSON.parse_string(JSON.stringify(f.to_save()))
	assert_eq((saved as Array).size(), JeepFleet.COUNT)
	assert_near(float(saved[1].pos[2]), f.jeeps[1].motion.pos.z, 0.01)
	_free(w)


func test_jeeps_never_drive_into_each_other() -> void:
	var w := _fleet([])
	var f: JeepFleet = w.j
	f.jeeps[1].motion.place(Vector3(0.5, 10, -14.5), 0.7)
	_mend(f.jeeps[0])
	f.jeeps[0].handle_use(1, 0)
	w.a.global_position = Vector3(200, 10, 0)
	for i in 200:
		f.jeeps[0].take_keys(1, 1.0, 0.0, false)
		f.jeeps[0].tick(1.0 / 30.0)
	var gap := f.jeeps[0].motion.pos.distance_to(f.jeeps[1].motion.pos)
	assert_true(gap > 2.8 and gap < 6.0, "it stops short: %f" % gap)
	for i in 60:
		f.jeeps[0].take_keys(1, -1.0, 0.0, false)
		f.jeeps[0].tick(1.0 / 30.0)
	assert_true(f.jeeps[0].motion.pos.distance_to(f.jeeps[1].motion.pos) > gap + 2.0, "and backs away")
	_free(w)


func test_the_jeep_of_an_older_save_is_the_first_of_several() -> void:
	var old := {"format_version": 14, "jeep": {"pos": [5.5, 10, 6.5], "yaw": 1.0, "found": true, "parts": {}}}
	var r := WorldSave.migrate(old)
	assert_true(r.ok)
	assert_false(r.envelope.has("jeep"))
	assert_eq((r.envelope.jeeps as Array)[0].pos, [5.5, 10, 6.5])
	for v: int in [5, TerrainGenerator.VERSION]:
		TerrainGenerator.version = v
		var m := JeepMotion.new(JeepRules.load_file(), func(c: Vector3i) -> int: return TerrainGenerator.block_at(SEED, c.x, c.y, c.z))
		var taken: Array[Vector3] = []
		for i in JeepFleet.COUNT:
			var at := JeepRules.home(SEED, m, i, taken)
			for t in taken:
				assert_true(t.distance_to(at.pos) >= 6.0, "v%d: %s and %s" % [v, t, at.pos])
			taken.append(at.pos)
		print("jeep homes v%d: %s" % [v, taken])
	TerrainGenerator.version = TerrainGenerator.VERSION


func test_every_world_has_one_on_dry_level_ground() -> void:
	for v: int in [5, 6]:
		TerrainGenerator.version = v
		for s: int in [12345, 1, 777]:
			var m := JeepMotion.new(JeepRules.load_file(), func(c: Vector3i) -> int: return TerrainGenerator.block_at(s, c.x, c.y, c.z))
			var at := JeepRules.home(s, m)
			var g := m.ground(at.pos, at.yaw)
			assert_true(g.ok and g.level and g.depth == 0, "v%d seed %d at %s" % [v, s, at.pos])
			assert_near(g.y, (at.pos as Vector3).y, 0.01)
			assert_eq(JeepRules.home(s, m), at, "the same every time")
			print("jeep home v%d seed %d: %s (%d from spawn)" % [v, s, at.pos, Vector2(at.pos.x, at.pos.z).length()])
	TerrainGenerator.version = TerrainGenerator.VERSION


func test_an_empty_jeep_far_away_is_left_alone() -> void:  # S22-4
	var j := JeepSync.new()
	var me := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PlayerController
	host.add_child(me)
	me.global_position = Vector3(JeepSync.IDLE_FAR + 20, 0, 0)
	assert_false(j._is_idle(), "nobody to be far from")
	j.local_player = func() -> PlayerController: return me
	assert_true(j._is_idle())
	j.seats[0] = 7
	assert_false(j._is_idle(), "somebody drives it")
	j.seats[0] = 0
	j._net.pos = Vector3(5, 0, 0)
	assert_false(j._is_idle(), "it is still on its way there")
	j._net.pos = Vector3.ZERO
	me.global_position = Vector3(20, 0, 0)
	assert_false(j._is_idle(), "close by")
	me.free()
	j.free()
