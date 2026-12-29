extends "res://tests/base_test.gd"
## S20-5: the Sky Baron: the rules of the fight in the air (SkyBaron), and the evenings when he comes (BaronSync).

const TICK := 1.0 / 30.0


func _lamps() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 12:
		out.append(Vector3(-40 + 16 * floori(i / 2.0), 0.6, -4 if i % 2 == 0 else 4))
	return out


func _fight(people := 1, hard := 1.0) -> SkyBaron:
	var f := SkyBaron.new()
	f.begin(_lamps(), people, hard)
	return f


func _run(f: SkyBaron, seconds: float, there: Dictionary = {}) -> void:
	for i in roundi(seconds / TICK):
		f.step(TICK, there)


## Somebody who flies with him and always aims well.
func _play(f: SkyBaron, seconds: float, peers: Array = [1], up := true, hawks := true) -> void:
	for i in roundi(seconds / TICK):
		var there := {}
		for peer: int in peers:
			var a := f.angle + 0.3 * peer
			there[peer] = {"pos": Vector3(cos(a) * 30, 24 if up else 1, sin(a) * 30), "up": up}
			var to: Variant = null
			if f.act == "chase":
				to = f.kite
			elif hawks and not f.hawks.is_empty():
				to = f.hawks[0].pos
			else:
				for e in 4:
					if f.is_open(e):
						to = f.engine(e)
			if to != null:
				f.fire(peer, there[peer].pos, to - there[peer].pos)
		f.step(TICK, there)
		if f.over != "" and f.act in ["done", "away"]:
			return


func test_he_comes_and_goes_round() -> void:
	var f := _fight()
	assert_true(f.ship().length() > 150.0)
	_run(f, SkyBaron.COMES + 0.2)
	assert_eq(f.act, "fight")
	var a := f.ship()
	_run(f, 5.0)
	assert_true(f.ship().distance_to(a) > 15.0)
	assert_near(Vector2(f.ship().x, f.ship().z).length(), SkyBaron.RING, 0.1)
	# His nose is where he is going.
	var nose := Basis(Vector3.UP, f.ship_yaw()) * Vector3.FORWARD
	var was := f.ship()
	_run(f, 0.5)
	assert_true(nose.dot((f.ship() - was).normalized()) > 0.95)


func test_only_open_engines_burn() -> void:
	var f := _fight()
	_run(f, SkyBaron.COMES + 0.2)
	var tried := {"open": false, "shut": false}
	for i in 600:
		f.hawks.clear()
		f._next_hawk = 100.0
		var open := f.is_open(0)
		if not tried["open" if open else "shut"]:
			var before := f.engines[0]
			f._hit(0, {"pos": Vector3.ZERO, "by": 1})
			assert_eq(f.engines[0] < before, open)
			tried["open" if open else "shut"] = true
		f.step(TICK, {})
	assert_eq(tried, {"open": true, "shut": true})


func test_one_player_can_do_it_alone_and_so_can_six() -> void:
	for peers: Array in [[1], [1, 2], [1, 2, 3, 4, 5, 6]]:
		var f := _fight(peers.size())
		_play(f, 400.0, peers)
		assert_eq(f.over, "beaten", "%d players: %s %s %s" % [peers.size(), f.act, f.engines, f.lamps_lit()])
		assert_true(f.time > 25.0, "not over at once: %s" % f.time)
		assert_eq(f.helped.size(), peers.size())
		_run(f, SkyBaron.DONE + 1.0)
		assert_true(f.gone)


func test_from_the_ground_too() -> void:
	var f := _fight()
	_play(f, 400.0, [1], false)
	assert_eq(f.over, "beaten")


func test_hawks_chase_planes_and_only_shake_them() -> void:
	var f := _fight()
	_run(f, SkyBaron.COMES + 0.2)
	var caught: Array[int] = []
	for i in roundi(40.0 / TICK):
		caught.append_array(f.step(TICK, {4: {"pos": Vector3(10, 25, 10), "up": true}, 5: {"pos": Vector3(12, 1, 10), "up": false}}))
	assert_true(caught.has(4), "it catches whoever hangs about")
	assert_false(caught.has(5), "and nobody on the ground")


func test_nobody_there_to_stop_them_the_lamps_go_out() -> void:
	var f := _fight()
	_run(f, 60.0)
	assert_true(f.lamps_lit() < 12)
	assert_eq(f.over, "")
	assert_true(f.lamps_lit() > 3, "%d: there is time" % f.lamps_lit())
	_run(f, 300.0)
	assert_eq(f.over, "dark", "%d" % f.lamps_lit())
	_run(f, 12.0)
	assert_true(f.gone)


func test_in_his_light_nobody_can_fire() -> void:
	var f := _fight()
	_run(f, SkyBaron.COMES + 0.2)
	var there := {1: {"pos": Vector3(5, 22, 5), "up": true}}
	var was := false
	for i in 900:
		f.hawks.clear()
		f.step(TICK, there)
		if f.is_dazzled(1):
			was = true
			assert_false(f.fire(1, Vector3(5, 22, 5), Vector3.UP))
			break
	assert_true(was, "it finds whoever stays where they are")
	# Whoever flies on, crosswise and fast, gets away.
	var g := _fight()
	_run(g, SkyBaron.COMES + 0.2)
	var seconds := 0.0
	for i in 900:
		var a := i * TICK * 0.55
		g.hawks.clear()
		g.step(TICK, {1: {"pos": Vector3(cos(a) * 36, 22, sin(a) * 36), "up": true}})
		seconds += TICK if g.is_dazzled(1) else 0.0
	assert_true(seconds < 9.0, "%s" % seconds)


func test_flares_take_turns_and_nonsense_does_nothing() -> void:
	var f := _fight()
	assert_true(f.fire(1, Vector3.ZERO, Vector3.UP))
	assert_false(f.fire(1, Vector3.ZERO, Vector3.UP), "one at a time")
	assert_true(f.fire(2, Vector3.ZERO, Vector3.UP))
	assert_false(f.fire(3, Vector3(INF, 0, 0), Vector3.UP) or f.fire(3, Vector3.ZERO, Vector3.ZERO) or f.fire(3, Vector3.ZERO, Vector3(NAN, 0, 0)))
	_run(f, SkyBaron.FLARE_LASTS + 0.1)
	assert_eq(f.flares.size(), 0)


func test_what_is_sent_arrives_and_nonsense_does_not() -> void:
	var f := _fight(2)
	_play(f, 25.0, [1, 2], true, false)
	var g := _fight()
	assert_true(g.take(f.state()))
	assert_eq([g.act, g.engines, g.lit, g.hawks.size(), g.flares.size(), g.counts, g.ship()], [f.act, f.engines, f.lit, f.hawks.size(), f.flares.size(), f.counts, f.ship()])
	var before := g.state()
	for bad: Variant in [null, [], "x", range(21)]:
		assert_false(g.take(bad))
	for i in 21:
		var s := f.state()
		s[i] = {}
		assert_false(g.take(s), str(i))
	assert_eq(g.state(), before)


func _sync() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var b := BuildingController.new()
	b.setup(12345, reg, Inventory.new(reg))
	host.add_child(b)
	var bodies := {1: Node3D.new(), 2: Node3D.new()}
	for body: Node3D in bodies.values():
		host.add_child(body)
	b.inventories[2] = Inventory.new(reg)
	var field := AirfieldSync.new()
	field.building = b
	field._thanks.building = b
	field.world_seed = 12345
	field.bodies = func() -> Dictionary: return bodies
	field.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	field.at = Vector2i(426, -347)
	field.field = Airfield.plan(12345, Vector2i(426, -347), 0)
	host.add_child(field)
	field.set_process(false)
	var sync := BaronSync.new()
	sync.field = field
	sync.building = b
	sync.bodies = field.bodies
	var sent: Array = []
	sync.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(sync)
	sync.set_physics_process(false)
	return {"b": b, "bodies": bodies, "field": field, "sync": sync, "sent": sent}


func _free(w: Dictionary) -> void:
	for body: Node3D in w.bodies.values():
		body.free()
	for key: String in ["sync", "field", "b"]:
		w[key].free()


func test_he_comes_in_the_evening_when_the_jobs_are_done_and_somebody_is_there() -> void:
	var w := _sync()
	var sync: BaronSync = w.sync
	var t := [5.0 + 18.0 / 24.0]
	sync.now = func() -> float: return t[0]
	sync.baron_days = func() -> float: return 3.0
	sync.tick()
	assert_true(sync.fight == null, "the jobs come first")
	w.field.jobs = ["door", "mast", "wires"] as Array[String]
	sync.tick()
	assert_true(sync.fight == null, "nobody is there")
	w.bodies[2].global_position = sync.center() + Vector3(5, 0, 5)
	t[0] = 5.0 + 12.0 / 24.0
	sync.tick()
	assert_true(sync.fight == null, "not at noon")
	t[0] = 5.0 + 17.0 / 24.0
	sync.tick()
	assert_eq(w.sent.back(), [2, &"baron_told", ["dusk"]])
	t[0] = 5.0 + 18.0 / 24.0
	sync.tick()
	assert_true(sync.fight != null)
	assert_eq(sync.fight.lamps.size(), 12)
	# Only from where they stand.
	assert_false(sync.handle_fire(2, sync.center() + Vector3(80, 0, 0), Vector3.UP))
	assert_true(sync.handle_fire(2, w.bodies[2].global_position + Vector3(0, 1.6, 0), Vector3.UP))
	# Beaten: whoever helped is thanked, the field is won, and he stays away for some days.
	sync.fight.helped[2] = true
	sync.fight.over = "beaten"
	sync._ended()
	assert_true(w.field.won and w.b.inventories[2].count("glass") == 4)
	sync.fight = null
	t[0] += 1.0
	sync.tick()
	assert_true(sync.fight == null)
	t[0] += 2.0
	sync.tick()
	assert_true(sync.fight != null, "and back he is")
	_free(w)


func test_in_a_peaceful_world_he_only_drops_the_letters() -> void:
	var w := _sync()
	var sync: BaronSync = w.sync
	sync.now = func() -> float: return 5.75
	sync.baron_days = func() -> float: return 0.0
	w.field.jobs = ["door", "mast", "wires"] as Array[String]
	w.bodies[2].global_position = sync.center()
	sync.tick()
	assert_true(sync.fight == null and w.field.won)
	assert_eq(w.sent.back(), [2, &"baron_told", ["peaceful"]])
	assert_eq([Difficulty.baron_days("peaceful"), Difficulty.baron_days("gentle"), Difficulty.baron_days("normal"), Difficulty.baron_days("bold")], [0.0, 4.0, 3.0, 2.0])
	_free(w)


func test_letters_come_down_on_villages() -> void:
	var w := _sync()
	var field: AirfieldSync = w.field
	var planes := PlaneFleet.new()
	planes.setup(w.b, 12345, 1)
	field.planes = planes
	host.add_child(planes)
	field.won = true
	var t := [10.0]
	field.now = func() -> float: return t[0]
	var to: Variant = field.next_village(Vector3.ZERO)
	assert_true(to is Vector3)
	var p := planes.plane(0)
	p.place_at(to + Vector3(10, 90, 0), 0.0)
	p.seats = [2, 0]
	p.flight().in_air = true
	var told: Array = []
	field.told.connect(func(text: String) -> void: told.append(text))
	field._drop_letters()
	assert_true(field.letters.is_empty(), "too high")
	p.flight().pos.y -= 70.0
	field._drop_letters()
	assert_eq(field.letters.size(), 1)
	assert_eq(w.b.inventories[2].count("iron_ingot"), 1)
	field._drop_letters()
	assert_eq(w.b.inventories[2].count("iron_ingot"), 1, "once")
	field._next_at = -10.0
	assert_true(field.next_village(Vector3.ZERO) != to, "the next one")
	t[0] += AirfieldSync.POST_DAYS + 0.1
	field._drop_letters()
	assert_eq(w.b.inventories[2].count("iron_ingot"), 2, "some days later there are more")
	field.receive_post(field.letters.keys()[0], 0, true, 3.0)
	assert_eq(told.size(), 1)
	for bad: Array in [["q9_9999", 0, true, 1.0], [5, 0, true, 1.0], [field.letters.keys()[0], 999, true, 1.0], [field.letters.keys()[0], 0, true, NAN]]:
		field.receive_post(bad[0], bad[1], bad[2], bad[3])
	assert_eq(told.size(), 1)
	planes.free()
	_free(w)
