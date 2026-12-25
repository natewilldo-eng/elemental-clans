extends "res://tests/base_test.gd"
## S8-7: riding in the Christmas sleigh: who may, the way it flies, getting out again, and its goodbye.

const SEED := 12345
const A := 2
const B := 3
const AT := Vector3(0.5, 27.0, -25.5)


func _world() -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var w := {"c": c, "bodies": {}, "sent": [], "hour": 20.0, "last": false}
	for peer: int in [A, B, 4, 5, 6]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = AT + Vector3(2, 0, 0)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var parts := {}
	for item: String in Sleigh.rules(reg).parts:
		parts[item] = Sleigh.rules(reg).parts[item]
	var home := [2, [0.5, 27.0, -29.0], 0.0]
	var s := SleighSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.bodies = func() -> Dictionary: return w.bodies
	s.id_for = func(id: int) -> String: return "id%d" % id
	s.season = func() -> int: return 2026
	s.hour = func() -> float: return w.hour
	s.last_evening = func() -> bool: return w.last
	host.add_child(s)
	s.set_process(false)
	s.setup(c, 1, {"year": 2026, "pos": [AT.x, AT.y, AT.z], "yaw": 0.0, "parts": parts, "found": true, "deer": [home, home, home], "given": ["id2", "id3", "id4", "id5", "id6"]})
	var r := SleighRide.new()
	r.transport = s.transport
	r.bodies = s.bodies
	r.hour = s.hour
	r.day = func() -> int: return 7
	host.add_child(r)
	r.set_process(false)
	r.setup(s, 1)
	w["s"] = s
	w["r"] = r
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.r.free()
	w.s.free()
	w.c.free()


func _told(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"sleigh_told").map(func(m: Array) -> String: return m[2][0])


func test_the_way_it_goes() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	for at: Vector3 in [AT, Vector3(400, 40, -300), Vector3(-700, 35, 650)]:
		var r := Sleigh.route(SEED, at, PI / 2.0)
		assert_eq(r, Sleigh.route(SEED, at, PI / 2.0))
		var before := Sleigh.on_route(r, 0.0)
		assert_true(before.origin.is_equal_approx(at), "from where it stands")
		var last := Sleigh.on_route(r, Sleigh.RIDE_SECONDS)
		assert_true(last.origin.distance_to(at) < 0.01 and (last.basis.z - before.basis.z).length() < 0.01, "and back again, facing the same way")
		var steep := 0.0
		for i in range(1, int(Sleigh.RIDE_SECONDS * 10.0)):
			var t := i / 10.0
			var now := Sleigh.on_route(r, t)
			var way := now.origin - before.origin
			assert_true(way.length() < 1.9, "no jumps: %.2f at %.1f" % [way.length(), t])
			if t > 8.0 and t < Sleigh.RIDE_SECONDS - 8.0:
				steep = maxf(steep, absf(way.y) / way.length())
				assert_true((-now.basis.z).dot(way.normalized()) > 0.4, "nose first at %.1f" % t)
			if t > 16.0 and t < Sleigh.RIDE_SECONDS - 16.0:
				assert_true(now.origin.y > TerrainGenerator.height_at(SEED, floori(now.origin.x), floori(now.origin.z)) + 24.0)
			before = now
	var f := Sleigh.farewell(Vector3.ZERO, 3, 0.3)
	var g := Sleigh.farewell(Vector3.ZERO, 3, 0.301)
	assert_true(Vector3.FORWARD.rotated(Vector3.UP, f.yaw).dot(((g.pos - f.pos) as Vector3).normalized()) > 0.95, "nose first here too")
	assert_true((Sleigh.farewell(Vector3.ZERO, 3, 1.0).pos as Vector3).length() > 150.0)


func test_a_ride_from_climbing_in_to_climbing_out() -> void:
	var w := _world()
	var r: SleighRide = w.r
	var s: SleighSync = w.s
	w.hour = 12.0
	assert_eq(s.handle_use(A), "rest")
	assert_false(r.is_active())
	w.hour = 20.0
	assert_eq([s.handle_use(A), s.handle_use(A), s.handle_use(B), s.handle_use(4), s.handle_use(5), s.handle_use(6)], ["aboard", "busy", "aboard", "aboard", "aboard", "full"])
	assert_true(r.is_riding(A) and not r.is_flying() and "aboard" in _told(w, A))
	r._leave(5)
	assert_false(r.is_riding(5), "out again before it leaves")
	r._process(0.1)
	assert_true((w.bodies[A] as Node3D).global_position.distance_to(AT) < 2.0)
	# A guest hears of it and flies it the same way.
	var g := SleighRide.new()
	g.sync = s
	g.receive_state(bytes_to_var(var_to_bytes(r.state())))
	assert_eq(g.riders, r.riders)
	assert_near(g.seconds(), r.seconds(), 0.1)
	for bad: Variant in [null, 4, {"riders": [1]}, {"riders": [A, 0, 0, "x"], "at": 1.0}, {"riders": [A, 0, 0, 0], "at": NAN}]:
		g.receive_state(bad)
		assert_false(g.is_active())
	g.free()
	r._leaves -= 50000
	r._process(0.1)
	assert_true(r.is_flying() and s.is_away())
	assert_true((w.bodies[A] as Node3D).global_position.y > AT.y + 20.0, "up they go")
	assert_eq(s.spot_in_view(AT + Vector3(3, 1.6, 0), Vector3.LEFT), {}, "it is not there now")
	assert_eq(s.handle_use(6), "busy")
	r._leave(A)
	assert_true(r.is_riding(A), "nobody climbs out up there")
	(w.bodies[B] as Node3D).global_position = Vector3(500, 30, 0)  # (woke in their bed)
	r._leave(B)
	assert_false(r.is_riding(B))
	(w.bodies[4] as Node3D).free()
	w.bodies.erase(4)
	r._process(0.1)
	assert_true(r.is_riding(A) and not r.is_riding(4), "who has left the game is out")
	r._leaves -= 60000
	r._process(0.1)
	assert_false(r.is_active())
	assert_eq(w.sent.filter(func(m: Array) -> bool: return m[1] == &"ride_state").back()[2][0], {})
	var by := r.stand_by()
	assert_true(by.distance_to(AT) < 4.0 and by.distance_to(AT) > 1.0)
	assert_true(r.flew_tonight())
	w.hour = 21.2
	assert_false(s.is_away(), "it has flown tonight")
	_free(w)


func test_the_goodbye() -> void:
	var w := _world()
	var s: SleighSync = w.s
	w.hour = 21.2
	s.tick(1.0)
	assert_true(s.is_away() and not s.last)
	assert_false("farewell" in _told(w, A))
	w.last = true
	s.tick(1.0)
	s.tick(1.0)
	assert_eq(_told(w, A).count("farewell"), 1)
	assert_true(s.state().last)
	s.receive_state(s.state().merged({"had": true}))
	assert_true(s.last and s.had)
	w.r.flew_on = 7
	assert_true(s.is_away(), "even if they rode in it before")
	for key: String in ["rest", "full", "aboard", "lifts", "down", "farewell"]:
		assert_true(Strings.t(SleighSync.TOLD[key]) != SleighSync.TOLD[key])
	_free(w)


func test_whoever_rides_really_sits_in_it() -> void:
	var w := _world()
	var me := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PlayerController
	host.add_child(me)
	me.set_physics_process(false)
	w.bodies[A].free()
	w.bodies[A] = me
	var r: SleighRide = w.r
	r.local_peer = A
	r.local_player = func() -> PlayerController: return me
	w.s.handle_use(B)
	me.global_position = AT + Vector3(2, 0, 0)
	assert_eq(w.s.handle_use(A), "aboard")
	assert_true(me.riding)
	assert_eq(w.s.spot_in_view(AT, Vector3.FORWARD).type, "sleigh_out")
	r._leaves -= 40000
	var before := me.rotation.y
	r._process(0.1)
	assert_true(absf(wrapf(me.rotation.y - before, -PI, PI)) > 0.05, "turned with it")
	assert_eq(w.s.spot_in_view(AT, Vector3.FORWARD).type, "sleigh_fly")
	r._leaves -= 90000
	r._process(0.1)
	assert_false(me.riding)
	assert_true(me.global_position.distance_to(AT) < 4.0, "standing beside it")
	me.free()
	w.bodies.erase(A)
	_free(w)


func test_everybody_gets_out_at_a_place_of_their_own() -> void:
	var w := _world()
	var r: SleighRide = w.r
	for turn in 16:
		w.s.yaw = turn * TAU / 16.0
		(w.bodies[6] as Node3D).global_position = AT + Vector3(50, 0, 0)
		var at: Array = range(4).map(func(seat: int) -> Vector3: return r.stand_by(seat))
		(w.bodies[6] as Node3D).global_position = at[1]  # (someone who is watching)
		at.append(r.stand_by(1))
		for i in at.size():
			assert_true(at[i].distance_to(AT) < 6.5 and at[i].distance_to(AT) > 1.0, str(at[i]))
			for k in i:
				assert_true(at[i].distance_to(at[k]) > 0.95, "%d and %d at turn %d" % [i, k, turn])
	_free(w)
