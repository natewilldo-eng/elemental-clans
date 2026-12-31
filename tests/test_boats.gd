extends "res://tests/base_test.gd"
## S7-18: rowboats: how they float and go, launching, getting in and out, taking one up, late joiners, and what is saved.

const SEED := 12345
const A := 2
const B := 3
const WATER_Y := 100
const SURFACE := WATER_Y + 1.0


## A pool: water at WATER_Y for x and z from 0 to 19, stone around it, air above.
func _pool(cell: Vector3i) -> int:
	if cell.y > WATER_Y:
		return TerrainGenerator.AIR
	return TerrainGenerator.WATER if cell.y == WATER_Y and cell.x >= 0 and cell.x < 20 and cell.z >= 0 and cell.z < 20 else TerrainGenerator.STONE


func _boat(at := Vector3(10, SURFACE, 10), yaw := 0.0) -> BoatMotion:
	var m := BoatMotion.new(_pool)
	m.place(at, yaw)
	return m


func _row(m: BoatMotion, seconds: float, throttle: float, steer: float, boats: Array = [], people: Array = []) -> void:
	for i in int(seconds * 60.0):
		m.step(1.0 / 60.0, throttle, steer, boats, people)


func test_it_goes_forward_and_glides_to_a_stop() -> void:
	var m := _boat(Vector3(10, SURFACE, 16))
	_row(m, 1.0, 1.0, 0.0)
	assert_true(m.pos.z < 15.0 and m.speed > 3.0, "%s" % m.pos)
	assert_near(m.pos.x, 10.0, 0.01)
	_row(m, 3.0, 0.0, 0.0)
	assert_true(m.at_rest())
	assert_near(m.pos.y, SURFACE, 0.001)


func test_it_stays_on_the_water_and_slides_along_the_shore() -> void:
	var m := _boat()
	_row(m, 10.0, 1.0, 0.0)
	assert_true(m.speed < 0.2, "%s" % m.speed)
	assert_true(m.pos.z >= BoatMotion.HALF.y - 0.1 and m.pos.z < 2.0, "%s" % m.pos)
	var slant := _boat(Vector3(10, SURFACE, 5), 0.6)
	_row(slant, 3.0, 1.0, 0.0)
	assert_true(slant.pos.x < 7.5, "it goes on along the shore: %s" % slant.pos)
	for i in 40:  # wherever anyone steers it, it is still on the water
		_row(m, 0.5, [1.0, -1.0, 1.0][i % 3], [1.0, 0.0, -1.0, 1.0][i % 4])
		assert_true(m.surface(m.pos.x, m.pos.z, m.pos.y) == SURFACE, "%s" % m.pos)


func test_it_can_always_turn_away_from_the_shore_it_met() -> void:
	var m := _boat()
	_row(m, 6.0, 1.0, 0.0)
	_row(m, 1.0, -1.0, 0.0)
	_row(m, 2.5, 0.0, 1.0)
	_row(m, 1.5, 1.0, 0.0)
	assert_true(m.pos.z > 3.5, "%s" % m.pos)


func test_it_stops_for_a_swimmer_and_another_boat() -> void:
	var m := _boat(Vector3(10, SURFACE, 16))
	_row(m, 4.0, 1.0, 0.0, [], [Vector3(10, SURFACE - 1.0, 8)])
	assert_eq(m.stopped_by, "someone")
	assert_true(m.pos.z - 8.0 >= BoatMotion.KEEP_OFF_PEOPLE - 0.01, "%s" % m.pos)
	_row(m, 1.0, -1.0, 0.0, [], [Vector3(10, SURFACE - 1.0, 8)])
	assert_true(m.pos.z > 10.0, "away again it may go")
	var n := _boat(Vector3(10, SURFACE, 16))
	_row(n, 4.0, 1.0, 0.0, [Vector3(10, SURFACE, 8)])
	assert_true(n.pos.z - 8.0 >= BoatMotion.KEEP_OFF_BOATS - 0.01)


func test_without_water_it_settles_on_the_ground_and_stays() -> void:
	var dry := func(cell: Vector3i) -> int: return TerrainGenerator.STONE if cell.y < WATER_Y - 3 else TerrainGenerator.AIR
	var m := BoatMotion.new(dry)
	m.place(Vector3(10, SURFACE, 10), 0.0)
	_row(m, 3.0, 1.0, 0.0)
	assert_eq(m.pos, Vector3(10, WATER_Y - 3, 10))
	assert_true(m.at_rest() and not m.afloat)
	var buried := BoatMotion.new(func(cell: Vector3i) -> int: return TerrainGenerator.STONE if cell.y <= WATER_Y + 2 else TerrainGenerator.AIR)
	buried.place(Vector3(10, SURFACE, 10), 0.0)
	_row(buried, 1.0, 0.0, 0.0)
	assert_eq(buried.pos.y, WATER_Y + 3.0)


func test_getting_out_leads_to_dry_ground_when_there_is_some() -> void:
	var by_shore := _boat(Vector3(1.0, SURFACE, 10)).way_out()
	assert_true(by_shore.x < 0.0 and absf(by_shore.y - SURFACE) < 0.1, "%s" % by_shore)
	var at_sea := _boat().way_out()
	assert_true(_pool(Vector3i(at_sea.floor())) == TerrainGenerator.WATER, "%s" % at_sea)


# --- The host ---------------------------------------------------------------------------------------

func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	for x in 12:
		for z in 12:
			c.world_edit(Vector3i(x, WATER_Y, z), TerrainGenerator.WATER)
	var bodies := {}
	for peer: int in [1, A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(6, SURFACE, 6)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
		c.inventories[peer].add("rowboat", 1)
	return {"c": c, "bodies": bodies, "sent": []}


func _sync(w: Dictionary, host_mode := 1, saved: Variant = null) -> BoatSync:
	var s := BoatSync.new()
	s.bodies = func() -> Dictionary: return w.bodies
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	s.setup(w.c, host_mode, saved)
	host.add_child(s)
	s.is_host = host_mode == 1
	s.set_process(false)
	s.set_physics_process(false)
	return s


func _free(w: Dictionary, s: BoatSync) -> void:
	s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


func _told(w: Dictionary, peer: int, method: StringName) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == method).map(func(m: Array) -> Array: return m[2])


const TOP := Vector3i(6, WATER_Y + 1, 6)


func test_launching_uses_up_the_boat_in_hand() -> void:
	var w := _world()
	var s := _sync(w)
	var slot := 0
	assert_eq(s.handle_launch(A, "0", TOP, 0.0, 0), "malformed")
	assert_eq(s.handle_launch(A, 5, TOP, 0.0, 0), "no_item")
	assert_eq(s.handle_launch(A, slot, TOP + Vector3i(60, 0, 0), 0.0, 0), "too_far")
	assert_eq(s.handle_launch(A, slot, Vector3i(6, WATER_Y + 8, 6), 0.0, 1000), "no_water")
	assert_eq(w.c.inventories[A].count("rowboat"), 1, "refused: it is still in the bag")
	assert_eq(s.handle_launch(A, slot, TOP, 0.0, 2000), "")
	assert_eq([w.c.inventories[A].count("rowboat"), s.boats.size()], [0, 1])
	assert_eq(_told(w, 0, &"boat_now").size(), 1)
	assert_eq(s.handle_launch(B, slot, TOP, 0.0, 3000), "", "beside the first")
	var all := s.boats.values()
	assert_true(all[0].motion.pos.distance_to(all[1].motion.pos) >= BoatMotion.KEEP_OFF_BOATS)
	_free(w, s)


func test_two_sit_in_it_and_only_the_first_rows() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, TOP, 0.0, 0)
	var b: BoatSync.Boat = s.boats.values()[0]
	assert_eq(s.handle_use(A, b.id, 1000), "row")
	assert_eq(s.handle_use(B, b.id, 1000), "ride")
	assert_eq(s.handle_use(1, b.id, 1000), "full")
	assert_true(s.is_riding(A) and s.is_riding(B) and not s.is_riding(1) and not s.is_riding(0))
	assert_eq(s.handle_take(1, b.id, 2000), "in_use")
	var from := b.motion.pos
	w.bodies[1].global_position = Vector3(40, SURFACE, 40)
	s.take_keys(B, 1.0, 0.0)
	assert_eq(b.keys, [0.0, 0.0])
	s.take_keys(A, NAN, 0.0)
	assert_eq(b.keys, [0.0, 0.0])
	s.take_keys(A, 1.0, 0.0)
	for i in 20:
		s.tick(1.0 / 60.0)
	assert_true(b.motion.pos.z < from.z, "it goes")
	for i in 240:  # nothing more from the rower: it glides to a stop, and that is said for certain
		s.tick(1.0 / 60.0)
	assert_true(b.motion.at_rest())
	assert_eq(_told(w, 0, &"boat_stands").back()[1], b.motion.pos)
	assert_eq(s.handle_use(A, b.id, 3000), "out")
	assert_eq([b.seats, _told(w, A, &"boat_out").size()], [[0, B], 1])
	s.leave(B)  # they left the game
	assert_eq(b.seats, [0, 0])
	_free(w, s)


func test_whoever_sits_elsewhere_or_far_off_does_not_get_in() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, TOP, 0.0, 0)
	var id: int = s.boats.keys()[0]
	s.busy = func(peer: int) -> bool: return peer == B
	assert_eq(s.handle_use(B, id, 1000), "")
	w.bodies[A].global_position = Vector3(30, SURFACE, 6)
	assert_eq(s.handle_use(A, id, 1000), "")
	assert_eq(s.handle_use(A, "x", 2000), "")
	assert_eq(s.handle_use(1, 999, 2000), "")
	_free(w, s)


func test_an_empty_one_is_taken_up_if_there_is_room() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, TOP, 0.0, 0)
	var id: int = s.boats.keys()[0]
	var inv: Inventory = w.c.inventories[B]
	while inv.can_add("rowboat", 1):
		inv.add("rowboat", 1)
	assert_eq(s.handle_take(B, id, 1000), "bag_full")
	assert_eq(s.boats.size(), 1)
	assert_eq(s.handle_take(A, id, 1000), "")
	assert_eq([s.boats.size(), w.c.inventories[A].count("rowboat")], [0, 1])
	assert_eq(_told(w, 0, &"boat_gone"), [[id]])
	assert_eq(s.handle_take(1, id, 1000), "too_far", "only one of them gets it")
	_free(w, s)


func test_boats_are_saved_and_older_worlds_have_none() -> void:
	var w := _world()
	var s := _sync(w)
	s.handle_launch(A, 0, TOP, 1.0, 0)
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var pos: Vector3 = s.boats.values()[0].motion.pos
	s.free()
	(saved as Array).append_array([{"pos": [1, "x", 3], "yaw": 0}, 7, {"pos": [1, 2, 3]}])
	var again := _sync(w, 1, saved)
	assert_eq(again.boats.size(), 1, "what is broken is left out")
	assert_true(again.boats.values()[0].motion.pos.distance_to(pos) < 0.01)
	assert_near(again.boats.values()[0].motion.yaw, 1.0, 0.01)
	var r := WorldSave.migrate({"format_version": 33})
	assert_eq([r.envelope.format_version, r.envelope.boats], [WorldSave.FORMAT_VERSION, []])
	_free(w, again)


func test_a_guest_learns_of_boats_and_sees_through_them_to_nothing() -> void:
	var w := _world()
	var h := _sync(w)
	h.handle_launch(A, 0, TOP, 0.0, 0)
	w.sent.clear()
	h.handle_request(B)
	var state: Array = _told(w, B, &"boat_now")[0]
	var g := _sync(w, 0)
	g.local_peer = B
	g.callv(&"receive_boat", state)
	g.receive_boat("x", Vector3.ZERO, 0.0, [0, 0], "")
	g.receive_pose(state[0], Vector3(INF, 0, 0), 0.0, 0.0)
	g.receive_pose(77, Vector3.ZERO, 0.0, 0.0)
	assert_eq(g.boats.size(), 1)
	var at: Vector3 = state[1]
	assert_eq(g.spot_in_view(at + Vector3(3, 1, 0), Vector3(-3, -0.8, 0).normalized()), {"type": "boat", "key": "boat", "full": false, "empty": true})
	assert_eq(g.spot_in_view(at + Vector3(3, 1, 0), Vector3.UP), {})
	assert_eq(g.places_near(at), [at])
	g.request_use()
	assert_true(w.sent.has([1, &"req_boat_use", [state[0]]]))
	g.receive_boat(state[0], at, 0.0, [B, 0], "")
	assert_true(g.riding())
	assert_eq(g.places_near(at), [])
	g.receive_gone(state[0])
	assert_true(g.boats.is_empty() and not g.riding())
	h.free()
	_free(w, g)


func test_it_can_be_made_and_every_word_is_there() -> void:
	var reg := ItemRegistry.load_file()
	assert_true(reg.has_item(BoatSync.ITEM))
	for key: String in BoatSync.EVENTS.values() + ["boat.hint", "compass.boat", "ui.interact.boat_empty"]:
		assert_true(Strings.t(key) != key, key)
	var body := BoatBody.new()
	host.add_child(body)
	for i in 90:
		body.show_at({"pos": Vector3(0, 5, 0), "yaw": 1.0, "speed": 6.0}, 1.0 / 60.0, true)
	assert_true(body.global_position.distance_to(Vector3(0, 5, 0)) < 0.2)
	body.free()


func test_a_pet_rides_in_the_bow_and_is_put_down_beside_its_player() -> void:
	var w := _world()
	var s := _sync(w)
	var pets := PetSync.new()
	pets.player_for = s.player_for
	pets.player_positions = func() -> Array: return [w.bodies[1].global_position]
	pets.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(pets)
	pets.setup(w.c, Vector3(6, SURFACE, 6), null, 1)
	pets.set_physics_process(false)
	pets.rides = s.pet_seat
	pets.is_riding = s.is_riding
	s.pets = pets
	var cat: PetSync.Pet = pets.first
	cat.body.global_position = Vector3(5, SURFACE, 5)
	s.handle_launch(1, 0, TOP, 0.0, 0)
	var b: BoatSync.Boat = s.boats.values()[0]
	assert_eq(s.handle_use(1, b.id, 1000), "row")
	assert_eq(b.pet, cat.id)
	b.motion.pos += Vector3(0, 0, 300)  # far away in no time
	s._take_pose(b, b.motion.pos, b.motion.yaw, 0.0)
	w.bodies[1].global_position = b.motion.pos
	for i in 60 * 30:
		pets._physics_process(1.0 / 60.0)
	assert_eq(cat.brain.machine.state, PetStateMachine.State.FOLLOWING, "it is not lost on the way")
	s._process(1.0)
	assert_eq(cat.body.pose, "sit")
	assert_near(cat.body.global_position.distance_to(s.seat_transform(b, BoatSync.PET_SEAT).origin), 0.0, 0.05)
	assert_eq(s.handle_use(1, b.id, 5000), "out")
	assert_eq([b.pet, pets.rides.call(cat.id)], ["", null])
	assert_true(cat.body.global_position.distance_to(b.motion.pos) < 4.0, "%s" % cat.body.global_position)
	s.handle_use(1, b.id, 6000)  # and if its player leaves the game it is free too
	b.pet = cat.id
	s.leave(1)
	assert_eq(b.pet, "")
	s.pets = null
	pets.free()
	_free(w, s)
