extends "res://tests/base_test.gd"
## S20-4: the planes: how one flies (PlaneMotion), and that it is found, mended, shared and saved like a jeep (PlaneSync, PlaneFleet).

const GROUND := 40
const TICK := 1.0 / 60.0

var _walls: Dictionary = {}


func _block(c: Vector3i) -> int:
	if _walls.has(c):
		return _walls[c]
	return TerrainGenerator.GRASS if c.y < GROUND else TerrainGenerator.AIR


func _motion() -> PlaneMotion:
	_walls = {}
	var m := PlaneMotion.new(PlaneMotion.load_rules(), _block)
	m.place(Vector3(0.5, GROUND, 0.5), 0.0)
	m.manned = true
	return m


func _go(m: PlaneMotion, seconds: float, throttle := 0.0, steer := 0.0, climb := 0.0) -> void:
	m.climb = climb
	for i in roundi(seconds / TICK):
		m.step(TICK, throttle, steer, false, [])


func test_it_needs_a_run_and_then_flies() -> void:
	var m := _motion()
	_go(m, 0.5, 1.0, 0.0, 1.0)
	assert_false(m.in_air, "not from standing")
	_go(m, 1.5, 1.0, 0.0, 1.0)
	assert_true(m.in_air)
	assert_true(m.pos.z < -4.0 and m.pos.z > -30.0, "a short run: %s" % m.pos)
	_go(m, 3.0, 1.0, 0.0, 1.0)
	assert_true(m.pos.y > GROUND + 15.0, str(m.pos))
	assert_near(m.speed, m.rules.num("fly"), 0.1)
	assert_true(m.pitch > 0.1, "nose up")
	# Hands off: on it goes, level.
	_go(m, 2.0)
	var y := m.pos.y
	_go(m, 6.0)
	assert_near(m.pos.y, y, 0.05)
	assert_near(m.speed, m.rules.num("cruise"), 0.1)


func test_it_turns_and_leans_into_it() -> void:
	var m := _motion()
	_go(m, 5.0, 1.0, 0.0, 1.0)
	_go(m, 1.5, 0.0, 1.0)
	assert_true(m.yaw < -0.8, "right is a turn the other way about y")
	assert_true(m.roll < -0.3, "the right side down")
	_go(m, 2.0)
	assert_near(m.roll, 0.0, 0.01)


func test_it_lands_softly_on_land_and_water() -> void:
	for wet: bool in [false, true]:
		var m := _motion()
		if wet:
			for x in range(-3, 4):
				for z in range(-420, -12):
					for y in range(GROUND, GROUND + 3):
						_walls[Vector3i(x, y, z)] = TerrainGenerator.WATER
			m.pos.y += 4.0
			m.in_air = true
			m.speed = 15.0
		_go(m, 4.0, 1.0, 0.0, 1.0)
		assert_true(m.in_air)
		_go(m, 8.0, 0.0, 0.0, -1.0)
		assert_false(m.in_air, "wet %s: %s" % [wet, m.pos])
		assert_near(m.pos.y, GROUND + (3.0 if wet else 0.0), 0.1)
		_go(m, 6.0)
		assert_true(m.at_rest(), "it rolls out and stands")


func test_whatever_is_in_the_way_it_lifts_over() -> void:
	var m := _motion()
	for x in range(-8, 9):
		for y in range(GROUND, GROUND + 30):
			for z in range(-62, -60):
				_walls[Vector3i(x, y, z)] = TerrainGenerator.STONE
	_go(m, 2.6, 1.0, 0.0, 1.0)
	assert_true(m.in_air and m.pos.z > -60.0, str(m.pos))
	var inside := false
	for i in 900:
		m.climb = 0.0
		m.step(TICK, 1.0, 0.0, false, [])
		inside = inside or _block(Vector3i((m.pos + Vector3(0, 0.4, 0)).floor())) == TerrainGenerator.STONE
	assert_true(m.pos.z < -80.0, "over it: %s" % m.pos)
	assert_false(inside, "and never through it")


func test_without_a_pilot_it_glides_down() -> void:
	var m := _motion()
	_go(m, 6.0, 1.0, 0.0, 1.0)
	assert_true(m.pos.y > GROUND + 20.0)
	m.manned = false
	_go(m, 20.0)
	assert_false(m.in_air)
	assert_near(m.pos.y, float(GROUND), 0.1)


func test_it_goes_no_higher_than_it_may() -> void:
	var m := _motion()
	_go(m, 60.0, 1.0, 0.0, 1.0)
	assert_true(m.pos.y <= m.rules.num("top") + 0.5 and m.pos.y > m.rules.num("top") - 5.0, str(m.pos))
	var low := _motion()
	low.ceiling = func(_at: Vector3) -> float: return GROUND + 10.0
	_go(low, 12.0, 1.0, 0.0, 1.0)
	assert_true(low.pos.y <= GROUND + 10.5 and low.in_air, str(low.pos))


func test_walled_in_it_can_still_lift_off() -> void:
	var m := _motion()
	for x in range(-2, 4):
		_walls[Vector3i(x, GROUND, -2)] = TerrainGenerator.STONE
		_walls[Vector3i(x, GROUND + 1, -2)] = TerrainGenerator.STONE
	_go(m, 4.0, 1.0, 0.0, 1.0)
	assert_true(m.in_air and m.pos.y > GROUND + 2.0, str(m.pos))


func _fleets() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var b := BuildingController.new()
	b.setup(12345, reg, Inventory.new(reg))
	host.add_child(b)
	var bodies := {}
	for peer: int in [1, 2, 3]:
		var body := Node3D.new()
		host.add_child(body)
		body.global_position = Vector3(1.5, 90, 0.5)
		bodies[peer] = body
		b.inventories[peer] = Inventory.new(reg)
	var f := PlaneFleet.new()
	f.setup(b, 12345, 1)
	f.give(&"player_for", func(peer: int) -> Node3D: return bodies.get(peer))
	f.give(&"bodies", func() -> Dictionary: return bodies)
	var sent: Array = []
	f.give(&"transport", func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args]))
	host.add_child(f)
	return {"b": b, "f": f, "bodies": bodies, "sent": sent}


func _free(w: Dictionary) -> void:
	for body: Node3D in w.bodies.values():
		body.free()
	w.f.free()
	w.b.free()


func test_there_is_one_for_everybody_once_they_have_a_place() -> void:
	var w := _fleets()
	var f: PlaneFleet = w.f
	assert_eq([f.jeeps.size(), f.to_save()], [6, [{}, {}, {}, {}, {}, {}]])
	assert_true(f.found_places().is_empty() and f.spot_in_view(Vector3.ZERO, Vector3.FORWARD).is_empty())
	var p := f.plane(2)
	p.handle_request(2)
	assert_true(w.sent.is_empty(), "nothing to tell of yet")
	p.place_at(Vector3(0.5, 90, 0.5), 1.0)
	assert_true(p.placed and p.known)
	p.place_at(Vector3(50, 90, 0.5), 1.0)
	assert_eq(p.motion.pos, Vector3(0.5, 90, 0.5), "only once")
	assert_false(f.plane(0).placed)
	_free(w)


func test_mending_and_two_seats_and_no_getting_out_in_the_air() -> void:
	var w := _fleets()
	var f: PlaneFleet = w.f
	var p := f.plane(0)
	p.place_at(Vector3(0.5, 90, 0.5), 0.0)
	var shut := [true]
	p.locked = func() -> bool: return shut[0]
	assert_eq(p.handle_use(2, 1000), "locked")
	shut[0] = false
	assert_eq(p.handle_use(2, 2000), "nothing")
	for item: String in p.rules.parts:
		w.b.inventories[2].add(item, p.rules.parts[item])
	assert_eq(p.handle_use(2, 3000), "mended")
	assert_eq([p.handle_use(2, 4000), p.handle_use(3, 4000), p.handle_use(1, 4000)], ["drive", "ride", "full"])
	assert_true(f.is_riding(2) and not f.is_flying(2))
	# The pilot's keys reach the plane; the passenger's do not, and nonsense does not either.
	p.take_keys(3, 1.0, 0.0, 1.0)
	p.take_keys(2, 1.0, 0.0, "up")
	p.take_keys(2, 1.0, 0.0, INF)
	assert_eq(p.flight().climb, 0.0)
	p.take_keys(2, 1.0, 0.0, 1.0)
	assert_eq([p.flight().climb, p._keys], [1.0, [1.0, 0.0, false]])
	p.flight().in_air = true
	p.flight().speed = 15.0
	assert_eq(p.handle_use(2, 5000), "land")
	assert_true(f.is_flying(2) and f.is_flying(3) and not f.is_flying(1))
	# What is saved in the air stands on the ground.
	p.flight().pos.y += 40.0
	assert_eq(p.to_save().pos, [0.5, 90.0, 0.5])
	# The pilot is gone: it comes down by itself, with the other in it.
	p.leave(2)
	p.tick(0.02)
	assert_false(p.flight().manned)
	assert_true(p.flight().in_air and f.is_riding(3))
	_free(w)


func test_nobody_sits_in_a_jeep_and_a_plane() -> void:
	var w := _fleets()
	var jeeps := JeepFleet.new()
	var j := JeepSync.new()
	jeeps.jeeps.append(j)
	jeeps.others = w.f
	w.f.others = jeeps
	var p: PlaneSync = w.f.plane(0)
	p.place_at(Vector3(0.5, 90, 0.5), 0.0)
	p.parts = p.rules.parts.duplicate()
	j.seats = [2, 0]
	assert_true(w.f.is_afloat(2))
	assert_eq(p.handle_use(2, 1000), "")
	j.seats = [0, 0]
	assert_eq(p.handle_use(2, 2000), "drive")
	assert_true(jeeps.is_afloat(2))
	j.free()
	jeeps.free()
	_free(w)


func test_planes_are_saved_and_guests_hear_of_them() -> void:
	var w := _fleets()
	var p: PlaneSync = w.f.plane(3)
	p.place_at(Vector3(0.5, 90, 0.5), 1.5)
	p.parts = {"planks": 4}
	p.found = true
	var saved: Variant = JSON.parse_string(JSON.stringify(w.f.to_save()))
	var again := PlaneFleet.new()
	again.setup(w.b, 12345, 1, saved)
	assert_eq([again.plane(3).placed, again.plane(3).parts, again.plane(3).motion.pos, again.plane(2).placed], [true, {"planks": 4}, Vector3(0.5, 90, 0.5), false])
	again.free()
	var guest := PlaneFleet.new()
	guest.setup(w.b, 12345, 0)
	w.sent.clear()
	p.handle_request(2)
	for m: Array in w.sent:
		if m[1] == &"jeep_state":
			guest.plane(3).receive_state.callv(m[2])
		else:
			guest.plane(3).receive_pose.callv(m[2])
	assert_eq(guest.found_places(), [Vector3(0.5, 90, 0.5)])
	guest.free()
	_free(w)


func test_the_six_look_different_and_get_whole() -> void:
	var rules := PlaneMotion.load_rules(ItemRegistry.load_file())
	assert_eq(rules.parts.size(), 5, "every part is a real item")
	var body := PlaneBody.new()
	host.add_child(body)
	body.show_mended(rules, {}, "")
	assert_true(body._disc == null and body.wheels.size() == 1)
	body.show_mended(rules, rules.parts, "")
	assert_true(body._disc != null and body.wheels.size() == 2)
	body.free()
	assert_eq(PlaneBody.COATS.size(), PlaneFleet.PLANES)

