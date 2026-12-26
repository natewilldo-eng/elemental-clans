extends "res://tests/base_test.gd"
## S13-1: the story's last scene: the four lamps and the Hush (pure rules, played by pretend players), and the hall on host and guest.

const DT := 0.1


## Plays until the four have joined, or `most` seconds: `mover` says where each player wants to be. Returns the seconds it took.
func _play(h: Hush, people: Dictionary, most: float, mover: Callable) -> float:
	var t := 0.0
	while h.phase == "four" and t < most:
		t += DT
		for peer: int in people:
			var to: Vector3 = mover.call(peer, people[peer])
			people[peer] = (people[peer] as Vector3).move_toward(to, 4.3 * DT)
			for i in 4:
				if h.flames[i] <= 0.0:
					h.use(peer, i, people[peer])
		h.step(DT, people)
	return t


## One who sees to dark lamps first, and otherwise stands where the Hush is going.
func _keeper(h: Hush) -> Callable:
	return func(_peer: int, at: Vector3) -> Vector3:
		var best := Vector3.INF
		for i in 4:
			if h.flames[i] <= 0.0 and (not best.is_finite() or at.distance_to(Hush.LAMPS[i]) < at.distance_to(best)):
				best = Hush.LAMPS[i]
		if best.is_finite():
			return best
		return Hush.LAMPS[h.target] if h.target >= 0 else at


func test_one_player_alone_can_do_it() -> void:
	for hard: float in [0.7, 1.0, 1.2]:
		for friend in [false, true]:
			var h := Hush.new()
			h.hard = hard
			h.has_friend = friend
			var t := _play(h, {1: HeartSync.ENTRANCE}, 200.0, _keeper(h))
			assert_eq(h.phase, "gather", "hard %s friend %s" % [hard, friend])
			assert_true(t > 15.0 and t < 90.0, "%s seconds (hard %s, friend %s)" % [t, hard, friend])


func test_lighting_them_once_is_not_enough() -> void:
	var h := Hush.new()
	var people := {1: Vector3(20, 0, 0)}
	h.flames.fill(1.0)
	var t := _play(h, people, 60.0, func(_p: int, at: Vector3) -> Vector3: return at)
	assert_true(h.phase == "gather" or not h.all_burn(), "it puts them out")
	var g := Hush.new()
	for i in 4:
		g.use(1, i, Hush.LAMPS[i])
	assert_false(g.use(1, 0, Vector3(9, 0, -9)), "from too far off")
	for i in 600:
		g.step(DT, {1: Vector3(20, 0, 0), 2: Vector3(20, 0, 0)})
	assert_true(g.phase == "four" and g.flames.has(0.0), "nobody by them: it never comes to anything (%s)" % t)


func test_a_family_has_to_help_each_other() -> void:
	# Four who each stay at their own lamp: slower than four who come when one is low.
	var h := Hush.new()
	var people := {1: HeartSync.ENTRANCE, 2: HeartSync.ENTRANCE, 3: HeartSync.ENTRANCE, 4: HeartSync.ENTRANCE}
	var t := _play(h, people, 240.0, func(peer: int, _at: Vector3) -> Vector3: return Hush.LAMPS[peer - 1])
	assert_eq(h.phase, "gather", "nobody can get stuck: %s" % t)
	assert_true(t > 25.0 and t < 150.0, str(t))
	# A light held against it runs down, and two last longer than one.
	var one := Hush.new()
	one.flames.fill(1.0)
	one.target = 0
	one._patience = 99.0
	one.pos = Hush.beside(0)
	var seconds := 0.0
	while float(one.lights.get(1, 1.0)) > 0.0 and seconds < 60.0:
		one.step(DT, {1: Hush.LAMPS[0]})
		seconds += DT
	assert_near(seconds, Hush.LIGHT_LASTS, 0.5)


func test_the_dark_the_answers_and_the_dawn() -> void:
	var h := Hush.new()
	h.answers = 5
	h.flames.fill(1.0)
	h.joined = 1.0
	var people := {1: Vector3(2, 0, 2), 2: Vector3(-2, 0, 2)}
	h.step(DT, people)
	assert_eq(h.phase, "gather")
	var seen: Array = []
	var most := 0
	for i in 400:
		h.step(DT, people)
		if not seen.has(h.phase):
			seen.append(h.phase)
		if h.phase == "black":
			assert_true(h.flames.max() == 0.0 and h.lights.values().max() == 0.0, "every light goes out")
		assert_true(h.answered() >= most, "one after another")
		most = h.answered()
	assert_eq([seen, most], [["gather", "black", "friend", "answers", "hands"], 5])
	assert_true(h.use(1, Hush.GREAT, people[1]))
	h.step(DT, people)
	assert_eq(h.phase, "hands", "not before all are there")
	assert_true(h.use(2, Hush.GREAT, people[2]))
	h.step(DT, people)
	assert_eq(h.phase, "dawn")
	for i in 400:
		h.step(DT, people)
	assert_eq([h.phase, h.pos], ["rest", Hush.BED])
	assert_true(h.use(1, Hush.NIGHT_LIGHT, Hush.BED + Vector3(1, 0, 2)))
	assert_true(h.night_light)
	# Somebody who is there but does nothing does not hold the others up for ever.
	var w := Hush.new()
	w.phase = "hands"
	w.use(1, Hush.GREAT, people[1])
	for i in 420:
		w.step(DT, people)
	assert_eq(w.phase, "dawn")


func test_the_state_travels_whole_or_not_at_all() -> void:
	var h := Hush.new()
	h.use(1, 2, Hush.LAMPS[2])
	h.step(DT, {1: Hush.LAMPS[2]})
	var g := Hush.new()
	assert_true(g.take(bytes_to_var(var_to_bytes(h.state()))))
	assert_eq(g.state(), h.state())
	for bad: Variant in [null, 5, [], [1, 2, 3], h.state().slice(1) + [0]]:
		assert_false(g.take(bad))
	assert_eq(g.state(), h.state())


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	return b


func test_the_hall_opens_and_everybody_goes_home_again() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var bodies := {1: _body(Vector3(3, 40, 3)), 7: _body(Vector3(300, 40, 9))}
	var sent: Array = []
	var s := HeartSync.new()
	s.world_seed = 12345
	s.bodies = func() -> Dictionary: return bodies
	s.block_at = func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 30 else TerrainGenerator.AIR
	s.transport = func(peer: int, m: StringName, a: Array) -> void: sent.append([peer, m, a])
	s.friend_of = func(peer: int) -> Array: return ["wild_dog", 0, "Biscuit"] if peer == 7 else []
	s.mended = func() -> Array: return ["the old library"]
	host.add_child(s)
	s.set_physics_process(false)
	var gone: Array = []
	s.go.connect(func(at: Vector3, _yaw: float) -> void: gone.append(at))
	assert_eq(s.handle(7, true), "heart.closed", "the host opens it")
	s.ask(true)
	assert_true(s.here() and gone.size() == 1)
	assert_true((s.hall as Vector3).y > 60.0, "in the empty air")
	assert_eq(s.names.size(), 3, "at least three answer")
	assert_eq(s.names[0], "the old library")
	bodies[1].global_position = gone[0]
	assert_eq(s.handle(7, true), "")
	assert_eq(sent[0][1], &"heart_come")
	assert_eq(s.friends, [["wild_dog", 0, "Biscuit", 7]])
	bodies[7].global_position = (s.hall as Vector3) + Hush.LAMPS[1]
	assert_true(s.handle_use(7, 1))
	assert_false(s.handle_use(7, 0), "too far")
	assert_false(s.handle_use(9, 0), "not there")
	for i in 5:
		s.step(DT)
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"heart_state" and m[0] == 7))
	# The guest's own side.
	var g := HeartSync.new()
	g.is_host = false
	g.local_peer = 7
	g.bodies = s.bodies
	g.transport = func(_p: int, m: StringName, a: Array) -> void: sent.append([1, m, a])
	host.add_child(g)
	g.receive_come(s.hall, HeartSync.ENTRANCE)
	g.receive_told(s.names, s.friends, PackedInt32Array(s.inside))
	g.receive_state(s.hush.state())
	assert_true(g.here() and Array(g.inside) == [1, 7] and g.hush.flames[1] > 0.0)
	var lamp: Vector3 = (g.hall as Vector3) + Hush.LAMPS[2] + Vector3(0, HeartSync.EYE_LEVEL, 0)
	assert_eq(g.spot_in_view(lamp + Vector3(0, 0, 2), Vector3(0, 0, -1)).get("what"), 2)
	assert_eq(g.spot_in_view(lamp + Vector3(0, 0, 2), Vector3(0, 0, 1)), {})
	g.receive_come("no", 3)
	g.receive_told(1, 2, 3)
	g.receive_state({})
	g.ask(false)
	assert_false(g.here())
	assert_eq(sent[-1], [1, &"req_heart", [false]])
	# The host goes: back to where they stood.
	s.handle(7, false)
	s.ask(false)
	assert_eq(gone[-1], Vector3(3, 40, 3))
	assert_eq(s.hall, null, "nobody is left: it is gone")
	s.free()
	g.free()
	for b: Node3D in bodies.values():
		b.free()


func test_every_word_of_it_exists() -> void:
	for k in ["four", "leans", "out", "join", "low", "low_alone", "gather", "friend", "hand", "alone", "hands", "hand_alone", "dawn", "rest", "night"]:
		assert_true(Strings.has("heart.say.%s" % k), k)
	for id: String in [SilentValley.DOORSTEP, SilentValley.LANE] + Array(SilentValley.SITES):
		assert_true(Strings.has("heart.answer.%s" % id.get_file()), id)
