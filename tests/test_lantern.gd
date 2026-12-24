extends "res://tests/base_test.gd"
## S7-10: the Lantern Walk: carrying a village's light to the next one, what dims it and brings it back, that it is never
## lost, the star and the keepsake for each, and that it ends with the season.

const SEED := 12345
const A := 2
const B := 3
const V := {"a": Vector3i(0, 40, 0), "b": Vector3i(300, 40, 0), "c": Vector3i(300, 40, 300), "d": Vector3i(0, 40, 600)}


func _world(saved: Variant = null) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var w := {"c": c, "bodies": {}, "sent": [], "year": 2026, "hour": 21.0, "lamp": false, "wisps": 0}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var s := LanternSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.bodies = func() -> Dictionary: return w.bodies
	s.awake = func() -> Dictionary:
		var out := {}
		for id: String in V:
			out[id] = {"origin": V[id]}
		return out
	s.id_for = func(id: int) -> String: return "id%d" % id
	s.name_for = func(id: int) -> String: return {A: "Ellie", B: "Sam"}.get(id, "")
	s.season = func() -> int: return w.year
	s.hour = func() -> float: return w.hour
	s.by_lamp = func(_at: Vector3) -> bool: return w.lamp
	s.wisps_near = func(_at: Vector3) -> int: return w.wisps
	s.accessories = AccessoryStore.new()
	host.add_child(s)
	s.set_process(false)
	s.setup(c, 1, saved)
	s.tick(0.5)
	w["s"] = s
	return w


func _free(w: Dictionary) -> void:
	for b: Variant in w.bodies.values():
		(b as Node3D).free()
	w.s.free()
	w.c.free()


func _told(w: Dictionary, peer: int) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[0] == peer and m[1] == &"lantern_told").map(func(m: Array) -> String: return m[2][0])


func _stand(w: Dictionary, peer: int, id: String) -> void:
	w.bodies[peer].global_position = Vector3(V[id]) + LanternWalk.STANDS + Vector3(0, 0, 1.5)


## `peer` goes in a straight line to village `id` at `speed`.
func _go(w: Dictionary, peer: int, id: String, speed := 5.0) -> void:
	var b: Node3D = w.bodies[peer]
	var to := Vector3(V[id]) + Vector3(0, 1, 0)
	while b.global_position.distance_to(to) > 0.1 and w.s.carrier == peer:
		b.global_position = b.global_position.move_toward(to, speed * 0.5)
		w.s.tick(0.5)


func test_how_it_burns() -> void:
	var walk := Vector3(2.5, 0, 0)
	assert_eq(LanternWalk.burn(0.8, walk, 0.5, 0, false), 0.8, "walking costs nothing")
	assert_true(LanternWalk.burn(0.8, walk * 1.25, 0.5, 0, false) == 0.8, "nor does walking after a good meal")
	assert_true(LanternWalk.burn(0.8, Vector3(4, 0, 0), 0.5, 0, false) < 0.8, "running does")
	assert_true(LanternWalk.burn(0.8, Vector3(0, -6, 0), 0.5, 0, false) < 0.8, "and falling")
	assert_eq(LanternWalk.burn(0.8, Vector3(0, -1, 0), 0.5, 0, false), 0.8, "a step down does not")
	assert_true(LanternWalk.burn(0.8, Vector3.ZERO, 0.5, 2, false) < LanternWalk.burn(0.8, Vector3.ZERO, 0.5, 1, false))
	assert_true(LanternWalk.burn(0.8, Vector3.ZERO, 0.5, 0, true) > 0.8)
	assert_eq([LanternWalk.burn(1.0, Vector3.ZERO, 9.0, 0, true), LanternWalk.burn(0.1, Vector3.ZERO, 99.0, 3, false)], [1.0, 0.0])
	assert_eq([12.0, 17.9, 18.0, 23.0, 0.0, 5.9, 6.0].map(LanternWalk.is_dark), [false, false, true, true, true, true, false])
	var none: Array[String] = []
	var two: Array[String] = ["a", "b"]
	assert_eq([LanternWalk.joins(none, "a", "a"), LanternWalk.joins(none, "a", "b"), LanternWalk.joins(two, "a", "b"), LanternWalk.joins(two, "c", "a")], [false, true, false, true])
	var places := [{"id": "a", "center": Vector2i(0, 0)}, {"id": "b", "center": Vector2i(50, 0)}, {"id": "c", "center": Vector2i(90, 0)}]
	assert_eq(LanternWalk.next_of(places, none, "a", Vector2.ZERO).id, "b")
	assert_eq(LanternWalk.next_of(places, two, "a", Vector2.ZERO).id, "c")
	assert_eq(LanternWalk.next_of([], two, "a", Vector2.ZERO), {})


func test_three_villages_share_one_light() -> void:
	var w := _world()
	var s: LanternSync = w.s
	assert_true(s.on and not s.is_done())
	_stand(w, A, "a")
	_stand(w, B, "c")
	w.hour = 12.0
	assert_eq(s.handle_use(A, "a"), "day")
	w.hour = 21.0
	assert_eq([s.handle_use(A, "b"), s.handle_use(A, 5), s.handle_use(A, "nowhere"), s.handle_use(7, "a")], ["too_far", "malformed", "too_far", "malformed"])
	assert_eq(s.handle_use(A, "a"), "take")
	assert_eq([s.carrier, s.from], [A, "a"])
	assert_eq(s.handle_use(B, "c"), "busy", "one at a time")
	_go(w, A, "b")
	assert_eq([s.joined, s.carrier], [["a", "b"], 0])
	assert_true("arrive" in _told(w, A) and "arrive" in _told(w, B))
	# Between two that share it already it joins nothing, and says so once.
	_stand(w, A, "b")
	assert_eq(s.handle_use(A, "b"), "take")
	_go(w, A, "a")
	for i in 5:
		s.tick(0.5)
	assert_eq(_told(w, A).count("again"), 1)
	assert_eq(s.carrier, A, "still carried: go on")
	_go(w, A, "c")
	assert_eq(s.joined, ["b", "a", "c"] if s.joined[0] == "b" else ["a", "b", "c"])
	assert_true(s.is_done() and "done" in _told(w, B))
	assert_true(s.song == "c" and s.song_seconds() >= 0.0, "S8-5: its people sing")
	assert_false(s.sing("b"), "one song at a time")
	var g := LanternSync.new()
	g.receive_state(bytes_to_var(var_to_bytes(s.state())))
	assert_eq(g.song, "c")
	var began := g.song_from
	g.receive_state(s.state())
	assert_eq(g.song_from, began, "not begun anew by every message")
	for bad: Variant in [null, 5, ["c"], [1, 2.0], ["c", NAN], ["c", 1.0e9], ["", -1.0]]:
		g._take_song(bad)
		assert_eq(g.song, "")
	g.free()
	# Everyone gets one, whoever carried it, at any light that shares it, by day too.
	w.hour = 12.0
	assert_eq([s.handle_use(B, "c"), s.handle_use(B, "c")], ["gift", "had"])
	s.song_from -= int(LanternWalk.song_length() * 1000.0) + 100
	s._process(0.0)
	assert_eq(s.song, "", "it ends")
	assert_eq([s.handle_use(B, "c"), s.song], ["had", "c"], "and may be asked for again")
	assert_eq(s.accessories.owned("id%d" % B), ["star_lantern"] as Array[String])
	_stand(w, A, "d")
	assert_eq(s.handle_use(A, "d"), "not_joined")
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	_free(w)
	w = _world(saved)
	assert_true(w.s.is_done(), "kept")
	_stand(w, B, "a")
	assert_eq(w.s.handle_use(B, "a"), "had")
	# Another year begins anew; out of season there is nothing.
	w.year = 0
	w.s.tick(1.0)
	assert_eq([w.s.on, w.s.is_done(), w.s.to_save()], [false, false, {}])
	assert_eq(w.s.handle_use(B, "a"), "malformed")
	w.year = 2027
	w.s.tick(1.0)
	assert_eq([w.s.on, w.s.joined.size(), w.s.given.size()], [true, 0, 0])
	_free(w)


func test_it_can_go_out_but_is_never_lost() -> void:
	var w := _world()
	var s: LanternSync = w.s
	_stand(w, B, "d")
	_stand(w, A, "a")
	s.handle_use(A, "a")
	_go(w, A, "b", 8.0)
	assert_eq([s.carrier, s.joined.size()], [0, 0], "somebody ran all the way")
	assert_true("low" in _told(w, A) and "out" in _told(w, A))
	_stand(w, A, "a")
	assert_eq(s.handle_use(A, "a"), "take", "it burns there again")
	# A lamp brings it back, and a friend who has a light with them.
	s.light = 0.5
	s.tick(0.5)
	assert_eq(s.light, 0.5)
	w.bodies[B].global_position = w.bodies[A].global_position + Vector3(2, 0, 0)
	s.tick(0.5)
	assert_eq(s.light, 0.5, "a friend without one")
	w.c.inventories[B].add("lantern", 1)
	s.tick(0.5)
	assert_true(s.light > 0.5)
	w.c.inventories[B].remove("lantern", 1)
	w.lamp = true
	var was := s.light
	s.tick(0.5)
	assert_true(s.light > was)
	w.lamp = false
	w.wisps = 1
	was = s.light
	s.tick(0.5)
	assert_true(s.light < was)
	w.wisps = 0
	# Taking turns.
	assert_eq([s.handle_hand(A), s.handle_hand(B), s.carrier], ["too_far", "", B])
	w.bodies[A].global_position += Vector3(50, 0, 0)
	assert_eq(s.handle_hand(A), "too_far")
	# Going to another player, or leaving, takes nobody's light away for good.
	w.bodies[B].global_position += Vector3(200, 0, 0)
	s.tick(0.5)
	assert_eq([s.carrier, _told(w, B).back()], [0, "gone"])
	_stand(w, A, "a")
	s.handle_use(A, "a")
	(w.bodies[A] as Node3D).free()
	w.bodies.erase(A)
	s.tick(0.5)
	assert_eq([s.carrier, s.from], [0, ""])
	assert_eq(s.to_save().keys(), ["year", "joined", "given"])
	_free(w)


func test_a_guest_sees_it_and_nonsense_does_no_harm() -> void:
	var w := _world()
	_stand(w, A, "a")
	w.s.handle_use(A, "a")
	w.s.goal = Vector3(300, 40, 0)
	w.s.light = 0.6
	var g := LanternSync.new()
	host.add_child(g)
	g.set_process(false)
	g.local_peer = B
	g.awake = w.s.awake
	g.bodies = w.s.bodies
	g.hour = w.s.hour
	g.name_for = w.s.name_for
	g.receive_state(bytes_to_var(var_to_bytes(w.s.state())))
	assert_eq([g.on, g.carrier, g.from, g.goal], [true, A, "a", Vector3(300, 40, 0)])
	assert_near(g.light, 0.6, 0.001)
	var chest: Vector3 = w.bodies[A].global_position + Vector3(0, 1.0, 0)
	assert_eq(g.spot_in_view(chest + Vector3(0, 0, 3), Vector3.FORWARD).get("name"), "Ellie")
	var lamp := Vector3(V["b"]) + LanternWalk.STANDS + Vector3(0, 0.3, 0)
	assert_eq(g.spot_in_view(lamp + Vector3(0, 0, 3), Vector3.FORWARD).state, "busy")
	assert_eq(g.spot_in_view(lamp + Vector3(0, 0, 3), Vector3.BACK), {})
	assert_eq(g.spot_in_view(lamp + Vector3(0, 0, 3), Vector3.FORWARD, func(_a: Vector3, _b: Vector3) -> bool: return true), {}, "not through a wall")
	for bad: Variant in [null, 5, {}, {"on": 1, "joined": "x", "carrier": "y", "light": "z", "goal": 3}, {"on": true, "joined": [1, "a", "a"], "light": NAN, "goal": Vector3(INF, 0, 0)}]:
		g.receive_state(bad)
		assert_true(g.carrier == 0 and g.goal == null and is_finite(g.light))
		var s := LanternSync.new()
		s.load_saved(bad)
		assert_eq(s.on, false)
		s.free()
	g.show_told("take", null)
	g.show_told("nothing", {})
	for what: String in LanternSync.TOLD.values():
		assert_true(Strings.t(what) != what, what)
	for what: String in ["take", "day", "busy", "gift", "hand"]:
		assert_true(Strings.t("ui.interact.lantern_%s" % what) != "ui.interact.lantern_%s" % what, what)
	assert_eq(Accessories.all()[LanternWalk.data().keepsake].from, "lantern_walk", "no prize for tasks")
	for item: String in LanternWalk.data().friend_lights:
		assert_true(w.c.registry.has_item(item), item)
	var view := LanternView.new()
	host.add_child(view)
	view.setup(g, func() -> float: return 1.0)
	view._process(0.1)
	assert_true(LanternView.text_for(0.5) != LanternView.text_for(1.0))
	view.free()
	g.free()
	_free(w)


## S8-5: nobody finds the walk by themselves: a word soon after coming in, once a season, and one near a light.
func test_players_are_told_of_it() -> void:
	var was := GameSettings.path
	GameSettings.path = "user://test_lantern_hint.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	var w := _world()
	var s: LanternSync = w.s
	s.local_peer = A
	var heard: Array[String] = []
	s.told.connect(func(text: String) -> void: heard.append(text))
	var hears := func(what: String) -> bool: return heard.size() == 1 and heard[0] == Strings.t("lantern." + what)
	w.bodies[A].global_position = Vector3(150, 40, 0)
	for i in 100:
		s._hint(1.0)
	assert_true(hears.call("about"), "once")
	assert_true(Strings.t("lantern.about") != "lantern.about")
	heard.clear()
	s._hinted.clear()
	s._hint(1.0)
	assert_eq(heard.size(), 0, "not again this season")
	_stand(w, A, "a")
	w.hour = 12.0
	for i in 5:
		s._hint(1.0)
	assert_true(hears.call("near_day"))
	heard.clear()
	w.hour = 21.0
	for i in 5:
		s._hint(1.0)
	assert_true(hears.call("near"))
	heard.clear()
	s.joined.assign(["a", "b", "c"])
	for i in 5:
		s._hint(1.0)
	assert_true(hears.call("near_done"))
	heard.clear()
	s._hinted.clear()
	s.on = false
	s._hint(1.0)
	assert_eq(heard.size(), 0, "nothing after Christmas")
	_free(w)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = was
