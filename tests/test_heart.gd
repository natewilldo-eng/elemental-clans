extends "res://tests/base_test.gd"
## S13-1, S13-2: the story's last scene: the four lamps and the Snuffer (pure rules, played by pretend players), and the hall on host and guest.

const DT := 0.1


## Plays until the four have joined, or `most` seconds: `mover` says where each player wants to be; `flares`: they raise their lights
## against him. Returns the seconds it took.
func _play(h: Snuffer, people: Dictionary, most: float, mover: Callable, flares := true) -> float:
	var t := 0.0
	while h.phase == "four" and t < most:
		t += DT
		for peer: int in people:
			var to: Vector3 = mover.call(peer, people[peer])
			people[peer] = (people[peer] as Vector3).move_toward(to, 4.3 * DT)
			for i in 4:
				if h.flames[i] <= 0.0:
					h.use(peer, i, people[peer])
			if flares and h.act_t > 0.2 and h.act in ["raise", "press", "swing"]:
				h.use(peer, Snuffer.FLARE, people[peer])
		h.step(DT, people)
	return t


## One who sees to dark lamps first, and otherwise stands where the Snuffer is going.
func _keeper(h: Snuffer) -> Callable:
	return func(_peer: int, at: Vector3) -> Vector3:
		var best := Vector3.INF
		for i in 4:
			if h.flames[i] <= 0.0 and (not best.is_finite() or at.distance_to(Snuffer.LAMPS[i]) < at.distance_to(best)):
				best = Snuffer.LAMPS[i]
		if best.is_finite():
			return best
		return Snuffer.LAMPS[h.target] if h.target >= 0 else at


func test_one_player_alone_can_do_it() -> void:
	for hard: float in [0.7, 1.0, 1.2]:
		for friend in [false, true]:
			var h := Snuffer.new()
			h.hard = hard
			h.has_friend = friend
			var t := _play(h, {1: HeartSync.ENTRANCE}, 240.0, _keeper(h))
			print("[snuffer] alone, hard %s, friend %s: %.0f s, hit %d times" % [hard, friend, t, h.hits.size()])
			assert_eq(h.phase, "gather", "hard %s friend %s" % [hard, friend])
			assert_true(t > 20.0 and t < 120.0, "%s seconds (hard %s, friend %s)" % [t, hard, friend])


func test_lighting_them_once_is_not_enough() -> void:
	for n in 2:
		var h := Snuffer.new()
		h.flames.fill(1.0)
		var people := {1: Vector3(20, 0, 0)} if n == 0 else {1: Vector3(20, 0, 0), 2: Vector3(20, 0, 0)}
		assert_false(h.use(1, 0, Vector3(9, 0, -9)), "from too far off")
		for i in 900:
			h.step(DT, people)
		assert_true(h.phase == "four" and h.flames.max() == 0.0, "nobody by them: he puts out every one")
		assert_eq(h.joined, 0.0)


func test_a_family_has_to_help_each_other() -> void:
	for flares in [true, false]:  # (nobody can get stuck, even if they never find out that a light can be raised)
		var h := Snuffer.new()
		var people := {1: HeartSync.ENTRANCE, 2: HeartSync.ENTRANCE, 3: HeartSync.ENTRANCE, 4: HeartSync.ENTRANCE}
		var t := _play(h, people, 400.0, func(peer: int, _at: Vector3) -> Vector3: return Snuffer.LAMPS[peer - 1], flares)
		print("[snuffer] four, flares %s: %.0f s, hit %d times" % [flares, t, h.hits.size()])
		assert_eq(h.phase, "gather", "%s" % t)
		assert_true(t > 25.0 and t < 200.0, str(t))


func _at_lamp() -> Snuffer:
	var h := Snuffer.new()
	h.flames.fill(1.0)
	h.pos = Snuffer.beside(0)
	h.target = 0
	h._patience = Snuffer.patience(1)
	return h


func test_what_he_does_at_a_lamp() -> void:
	# Nobody there: he caps it.
	var h := _at_lamp()
	var far := {1: Vector3(-8, 0, -8)}
	var seconds := 0.0
	while h.flames[0] > 0.0 and seconds < 20.0:
		h.step(DT, far)
		seconds += DT
	assert_near(seconds, Snuffer.raise_seconds(1), 0.5)
	# A light held against him keeps it burning, until he swings: that knocks back whoever is near, and he goes elsewhere.
	h = _at_lamp()
	var near := {1: Snuffer.LAMPS[0]}
	var acts: Array = []
	for i in 80:
		h.step(DT, near)
		if not acts.has(h.act):
			acts.append(h.act)
		if h.hits.size() > 0:
			break
	assert_eq(acts, ["raise", "press", "swing", "walk"])
	assert_eq([h.hits[0][0], h.hits[0][2], h.flames[0], h._last], [1, "pole", 1.0, 0])
	assert_true((h.hits[0][1] as Vector3).dot(Snuffer.LAMPS[0]) > 0.0, "away from him")
	# Raised, it throws him back; then he shields his eyes for a while.
	h = _at_lamp()
	for i in 12:
		h.step(DT, near)
	assert_false(h.use(1, Snuffer.FLARE, Vector3(-8, 0, -8)), "from too far off")
	assert_true(h.use(1, Snuffer.FLARE, near[1]))
	assert_eq(h.act, "reel")
	assert_true(float(h.lights[1]) < 0.6)
	var before := h.pos.distance_to(near[1])
	for i in 25:
		h.step(DT, near)
	assert_true(h.pos.distance_to(near[1]) > before + 2.0 and h.braced())
	h.lights[1] = 1.0
	assert_false(h.use(1, Snuffer.FLARE, h.pos + Vector3(1, 0, 0)), "he has his hand before his eyes")
	assert_eq(h.lights[1], 1.0, "and it costs nothing")
	h._braced = 0.0
	h.lights[1] = 0.2
	assert_false(h.use(1, Snuffer.FLARE, h.pos + Vector3(1, 0, 0)), "too little light left")
	assert_true(Vector2(h.pos.x, h.pos.z).length() < 9.5)


func test_he_charges_once_he_has_been_thrown_back_twice() -> void:
	var h := Snuffer.new()
	h.flames.fill(1.0)
	h._reeled = 1
	h._do("reel")
	var people := {1: Vector3(0, 0, 8)}
	var acts: Array = []
	for i in 60:
		h.step(DT, people)
		if not acts.has(h.act):
			acts.append(h.act)
		if h.act == "charge":
			assert_false(h.can_throw_back(h.pos), "no light stops him then")
		if not h.hits.is_empty():
			break
	assert_eq(acts, ["reel", "charge", "swing", "walk"])
	assert_eq([h.hits[0][0], h.hits[0][2]], [1, "pole"])


func test_the_ring_of_dark_is_jumped_over() -> void:
	for y: float in [0.0, 0.8]:
		var h := Snuffer.new()
		h.flames.fill(1.0)
		h.joined = Snuffer.SLAMS_AT[0]
		h.pos = Snuffer.beside(0)
		h._shades_in = 99.0
		var people := {1: h.pos + Vector3(-2, y, 1)}
		h.step(DT, people)
		assert_eq(h.act, "slam")
		assert_true(h.can_throw_back(people[1]), "a quick light stops it")
		while h.act == "slam":
			h.step(DT, people)
		assert_eq(h.hits.map(func(a: Array) -> String: return a[2]), ["wave"] if y == 0.0 else [])
		assert_eq(h.flames[0], 1.0 if not h.guarding(0, people).is_empty() else 0.0, "the lamp beside him")
		assert_true(h.flames[2] > 0.0, "the one across the hall is too far off")


func test_his_shades() -> void:
	var h := Snuffer.new()
	h.flames.fill(1.0)
	h.joined = 0.6
	var people := {1: Vector3(0, 0, 8)}
	h.step(DT, people)
	h._slams = Snuffer.SLAMS_AT.size()
	assert_eq(h.shades.filter(func(s: Vector3) -> bool: return s != Snuffer.NO_SHADE).size(), 3)
	for i in 120:
		h.flames.fill(1.0)
		h.joined = 0.6
		h.step(DT, people)
		if not h.hits.is_empty():
			break
	assert_eq([h.hits[0][0], h.hits[0][2]], [1, "shade"])
	assert_true(float(h.lights[1]) < 0.8, "it has put out some of the light")
	h.lights[1] = 1.0
	h.shades[3] = Vector3(0, 0, 6)
	h.pos = Vector3(0, 0, -9)
	assert_true(h.use(1, Snuffer.FLARE, people[1]))
	assert_eq(h.shades[3], Snuffer.NO_SHADE)
	assert_true(h.act != "reel", "he was too far off")


func test_the_dark_the_answers_and_the_dawn() -> void:
	var h := Snuffer.new()
	h.answers = 5
	h.flames.fill(1.0)
	h.joined = 1.0
	var people := {1: Vector3(2, 0, 2), 2: Vector3(-2, 0, 2)}
	h.step(DT, people)
	assert_eq(h.phase, "gather")
	var seen: Array = []
	var most := 0
	for i in 420:
		h.step(DT, people)
		if not seen.has(h.phase):
			seen.append(h.phase)
		if h.phase == "black":
			assert_true(h.flames.max() == 0.0 and h.lights.values().max() == 0.0, "every light goes out")
		assert_true(h.answered() >= most, "one after another")
		most = h.answered()
	assert_eq([seen, most], [["gather", "black", "friend", "answers", "hands"], 5])
	assert_true(h.hits.is_empty(), "once the four have joined he hurts nobody")
	assert_true(h.use(1, Snuffer.GREAT, people[1]))
	h.step(DT, people)
	assert_eq(h.phase, "hands", "not before all are there")
	assert_true(h.use(2, Snuffer.GREAT, people[2]))
	h.step(DT, people)
	assert_eq(h.phase, "dawn")
	var acts: Array = []
	for i in 400:
		h.step(DT, people)
		if not acts.has(h.act):
			acts.append(h.act)
	assert_eq(acts, ["walk", "broken", "run"])
	assert_eq([h.phase, h.pos], ["rest", Snuffer.GONE])
	assert_true(h.use(1, Snuffer.PAGE, Snuffer.TABLE + Vector3(-1, 0, 2)))
	assert_true(h.page)
	# Somebody who is there but does nothing does not hold the others up for ever.
	var w := Snuffer.new()
	w.phase = "hands"
	w.use(1, Snuffer.GREAT, people[1])
	for i in 420:
		w.step(DT, people)
	assert_eq(w.phase, "dawn")


func test_the_state_travels_whole_or_not_at_all() -> void:
	var h := Snuffer.new()
	h.use(1, 2, Snuffer.LAMPS[2])
	h.step(DT, {1: Snuffer.LAMPS[2]})
	var g := Snuffer.new()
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
	bodies[7].global_position = (s.hall as Vector3) + Snuffer.LAMPS[1]
	assert_true(s.handle_use(7, 1))
	assert_false(s.handle_use(7, 0), "too far")
	assert_false(s.handle_use(9, 0), "not there")
	for i in 5:
		s.step(DT)
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"heart_state" and m[0] == 7))
	# His pole reaches the guest: knocked back, and half a heart, but never one of the last.
	var hurts: Array = []
	s.hurt = func(peer: int, points: int, least: int) -> void: hurts.append([peer, points, least])
	s.fight.hits.append([7, Vector3(1, 0, 0), "pole"])
	s.fight.hits.append([1, Vector3(1, 0, 0), "shade"])
	var knocks: Array = []
	s.knocked.connect(func(v: Vector3) -> void: knocks.append(v))
	s.step(DT)
	assert_eq([hurts, knocks], [[[7, 1, 2]], [Vector3(3.5, 0, 0)]])
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"heart_knock" and m[0] == 7))
	# The guest's own side.
	var g := HeartSync.new()
	g.is_host = false
	g.local_peer = 7
	g.bodies = s.bodies
	g.transport = func(_p: int, m: StringName, a: Array) -> void: sent.append([1, m, a])
	host.add_child(g)
	g.receive_come(s.hall, HeartSync.ENTRANCE)
	g.receive_told(s.names, s.friends, PackedInt32Array(s.inside))
	g.receive_state(s.fight.state())
	assert_true(g.here() and Array(g.inside) == [1, 7] and g.fight.flames[1] > 0.0)
	var lamp: Vector3 = (g.hall as Vector3) + Snuffer.LAMPS[2] + Vector3(0, HeartSync.EYE_LEVEL, 0)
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
	for k in ["four", "raise", "press", "swing", "charge", "slam", "faint", "shades", "out", "join", "low", "low_alone", "friend", "hand", "alone", "hands", "hand_alone", "dawn", "rest", "page"]:
		assert_true(Strings.has("heart.say.%s" % k), k)
	for k in ["four", "out0", "out1", "out2", "out3", "light", "light2", "charge", "charge2", "shades", "gather", "nobody", "doubt", "stop", "hands", "run"]:
		assert_true(Strings.has("heart.he.%s" % k), k)
	for id: String in [SilentValley.DOORSTEP, SilentValley.LANE] + Array(SilentValley.SITES):
		assert_true(Strings.has("heart.answer.%s" % id.get_file()), id)
