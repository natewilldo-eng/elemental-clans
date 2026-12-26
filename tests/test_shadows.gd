extends "res://tests/base_test.gd"
## S4-15: shadow creatures (gloomwisps). Where they may appear, drifting to players (never pets),
## the nudge and the half heart, driving them off (a swing, the Dawn Lens, light, dawn) and Peaceful.

const SEED := 12345
const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BOB := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const FAR := Vector3(200, 30, 40)

var _hour := 23.0


func _world(sent: Array, peaceful := false) -> Dictionary:
	var h := HealthSync.new()
	h.setup(1, peaceful)
	h.players_info = func() -> Dictionary: return {1: {"name": "Ada", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}
	h.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	h.join(7)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = FAR
	var s := ShadowSync.new()
	s.setup(SEED, ShadowRules.load_file(), DarkMist.new(SEED), h, 1)
	s.rng.seed = 7
	_hour = 23.0
	s.hour = func() -> float: return _hour
	s.ground = func(_x: int, _z: int) -> float: return 29.0
	s.bodies = func() -> Dictionary: return {7: body}
	s.player_for = func(peer: int) -> Node3D: return body if peer == 7 else null
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	return {"s": s, "h": h, "body": body}


func _free(w: Dictionary) -> void:
	(w.s as Node).free()
	(w.h as Node).free()
	(w.body as Node).free()


func test_the_data() -> void:
	var r := ShadowRules.load_file()
	assert_eq(r.d.kind, "gloomwisp")
	assert_true(Strings.has(r.d.name_key))
	assert_true(r.num("safe_from_spawn") >= DarkMist.SAFE_RADIUS, "never near the spawn meadow")
	var bad := ShadowRules.from_dict({"speed": "fast", "chance": -1, "reach": 2, "nonsense": 3})
	assert_eq(bad.num("speed"), ShadowRules.DEFAULTS.speed)
	assert_eq(bad.num("chance"), ShadowRules.DEFAULTS.chance)
	assert_eq(bad.num("reach"), 2.0)
	assert_eq(ShadowRules.from_dict(null).d, ShadowRules.DEFAULTS)


func test_where_one_may_appear() -> void:
	var r := ShadowRules.load_file()
	var lights := LightChooser.new()
	var ranges := {BlockLibrary.LANTERN: 6.0}
	assert_true(r.may_appear(FAR, 23.0, lights, ranges, []), "deep night, far out, in the dark")
	assert_false(r.may_appear(FAR, 12.0, lights, ranges, []), "never by day")
	assert_false(r.may_appear(FAR, 20.0, lights, ranges, []), "not at dusk either")
	assert_false(r.may_appear(Vector3(30, 30, 20), 23.0, lights, ranges, []), "never near the spawn")
	assert_false(r.may_appear(FAR, 23.0, lights, ranges, [Vector3i(210, 30, 40)]), "never near a bed")
	lights.put(Vector3i(200, 30, 50), BlockLibrary.LANTERN)
	assert_false(r.may_appear(FAR, 23.0, lights, ranges, []), "never near a lantern")
	assert_true(r.may_appear(FAR + Vector3(0, 0, -30), 23.0, lights, ranges, []), "but away from it, yes")


func test_they_come_out_near_players_in_the_dark_and_not_too_many() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	s.rules.d["chance"] = 1.0
	s.rules.d["chance_near_mist"] = 1.0
	s.rules.d["spawn_every"] = 1.0
	for i in 20:
		s.tick(0.5)
	assert_eq(s.wisps.size(), int(s.rules.num("per_player")), "at most per_player near each player")
	for wisp: ShadowSync.Wisp in s.wisps.values():
		assert_true(Vector2(wisp.pos.x, wisp.pos.z).distance_to(Vector2(FAR.x, FAR.z)) <= s.rules.num("spawn_far") + 3.0)
	_free(w)


func test_none_by_day_in_the_light_or_in_a_peaceful_world() -> void:
	for case in ["day", "light", "peaceful", "spawn"]:
		var sent: Array = []
		var w := _world(sent, case == "peaceful")
		var s: ShadowSync = w.s
		s.rules.d["chance"] = 1.0
		s.rules.d["chance_near_mist"] = 1.0
		s.rules.d["spawn_every"] = 1.0
		if case == "day":
			_hour = 13.0
		elif case == "light":
			s.lights = LightChooser.new()
			s.lights.put(Vector3i(201, 30, 40), BlockLibrary.LANTERN)
			s.ranges = {BlockLibrary.LANTERN: 6.0}
		elif case == "spawn":
			(w.body as Node3D).global_position = Vector3(5, 30, 5)
		for i in 40:
			s.tick(0.5)
		assert_eq(s.wisps.size(), 0, "none: " + case)
		_free(w)


func test_they_drift_to_a_player_nudge_them_and_take_half_a_heart() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	var h: HealthSync = w.h
	s.rules.d["spawn_every"] = 1000.0
	var id := s.spawn(FAR + Vector3(10, 1.3, 0))
	var pet := Node3D.new()  # a pet right beside the wisp: never looked at
	host.add_child(pet)
	pet.global_position = FAR + Vector3(11, 0, 0)
	var start: float = (s.wisps[id] as ShadowSync.Wisp).pos.distance_to(FAR)
	for i in 10:
		s.tick(0.1)
	assert_true((s.wisps[id] as ShadowSync.Wisp).pos.distance_to(FAR) < start, "toward the player")
	for i in 100:
		s.tick(0.1)
	var nudges: Array = sent.filter(func(m: Array) -> bool: return m[1] == &"shadow_nudge")
	assert_true(nudges.size() >= 1)
	assert_eq(nudges[0][0], 7, "the player is nudged")
	var impulse: Vector3 = nudges[0][2][0]
	assert_true(impulse.x < 0.0 and impulse.y > 0.0, "back, away from it, and a little up")
	assert_true(h.hearts[7] < Hearts.MAX, "half a heart")
	assert_true(h.hearts[7] >= Hearts.MAX - nudges.size(), "one half heart per nudge")
	pet.free()
	_free(w)


func test_a_dazed_player_is_left_alone() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	var h: HealthSync = w.h
	s.rules.d["spawn_every"] = 1000.0
	h.hurt(7, Hearts.MAX, "debug")
	s.spawn(FAR + Vector3(1, 1.1, 0))
	sent.clear()
	for i in 30:
		s.tick(0.1)
	assert_eq(sent.filter(func(m: Array) -> bool: return m[1] == &"shadow_nudge"), [])
	_free(w)


func test_driving_one_off() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	s.rules.d["spawn_every"] = 1000.0
	var eye := FAR + Vector3(0, 1.6, 0)
	var id := s.spawn(eye + Vector3(0, 0, -3))
	assert_false(s.handle_drive_off(7, id, Vector3(0, 0, 1), 1000), "swinging the other way")
	assert_false(s.handle_drive_off(7, id, Vector3(0, 0, -1), 1100), "too soon after a swing")
	assert_false(s.handle_drive_off(7, "x", Vector3(0, 0, -1), 2000), "malformed")
	assert_false(s.handle_drive_off(99, id, Vector3(0, 0, -1), 3000), "not a player")
	assert_true(s.handle_drive_off(7, id, Vector3(0, 0, -1), 4000), "a swing that reaches")
	assert_false(s.handle_drive_off(7, id, Vector3(0, 0, -1), 5000), "already going")
	var far_id := s.spawn(eye + Vector3(0, 0, -s.rules.num("drive_off_reach") - 1.0))
	assert_false(s.handle_drive_off(7, far_id, Vector3(0, 0, -1), 6000), "out of reach")
	for i in 20:
		s.tick(0.1)
	assert_false(s.wisps.has(id), "faded back into the dark")
	# The Dawn Lens: everything near.
	assert_eq(s.lens_shone(eye), 1)
	for i in 20:
		s.tick(0.1)
	assert_eq(s.wisps.size(), 0)
	_free(w)


func test_light_and_dawn_send_them_away() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	s.rules.d["spawn_every"] = 1000.0
	var id := s.spawn(FAR + Vector3(0, 1.3, -12))
	s.lights = LightChooser.new()
	s.ranges = {BlockLibrary.LANTERN: 6.0}
	s.lights.put(Vector3i(200, 30, 30), BlockLibrary.LANTERN)
	s.tick(0.1)
	assert_true((s.wisps[id] as ShadowSync.Wisp).fading >= 0.0, "inside a lantern's reach: it fades")
	var id2 := s.spawn(FAR + Vector3(20, 1.3, 0))
	_hour = 6.5
	s.tick(0.1)
	assert_true((s.wisps[id2] as ShadowSync.Wisp).fading >= 0.0, "dawn")
	_free(w)


func test_what_every_peer_sees() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	var id := s.spawn(FAR + Vector3(0, 1.6, -2))
	s.tick(0.5)
	s.broadcast()
	var msg: Array = sent.filter(func(m: Array) -> bool: return m[1] == &"shadows_now")[0]
	var c := ShadowSync.new()
	c.setup(SEED, ShadowRules.load_file(), null, null, 0)
	c.receive_shown(msg[2][0])
	assert_eq(c.shown.keys(), [id])
	assert_true(float(c.shown[id].alpha) > 0.0)
	assert_eq(c.swing_target(FAR + Vector3(0, 1.6, 0), Vector3(0, 0, -1)), id, "a click ahead is a swing at it")
	assert_eq(c.swing_target(FAR + Vector3(0, 1.6, 0), Vector3(0, 0, 1)), -1)
	c.receive_shown([[1, Vector3.INF, 1.0, false, 0], ["x"], [2, Vector3.ZERO, 0.5], [3, Vector3.ZERO, 0.5, false, 9]])
	assert_eq(c.shown, {}, "malformed entries are dropped")
	var asked: Array = []
	c.transport = func(peer: int, method: StringName, args: Array) -> void: asked.append([peer, method])
	c.request_drive_off(id, Vector3(0, 0, -1))
	assert_eq(asked, [[1, &"req_drive_off"]])
	c.free()
	_free(w)


func test_a_stillshade_only_moves_while_nobody_looks() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	s.rules.d["spawn_every"] = 1000.0
	var id := s.spawn(FAR + Vector3(0, 1.3, -14), ShadowRules.STILLSHADE)  # (the player faces -Z)
	for i in 20:
		s.tick(0.1)
	assert_near((s.wisps[id] as ShadowSync.Wisp).pos.z, FAR.z - 14.0, 0.01, "looked at")
	(w.body as Node3D).rotation.y = PI
	for i in 20:
		s.tick(0.1)
	assert_true((s.wisps[id] as ShadowSync.Wisp).pos.z > FAR.z - 6.0, "behind their back it comes, and fast")
	assert_true(s.handle_drive_off(7, id, Vector3(0, 0, -1), 1000) or (s.wisps[id] as ShadowSync.Wisp).pos.distance_to(FAR) > 4.0)
	_free(w)


func test_flits_come_together_and_dart_away_again() -> void:
	var sent: Array = []
	var w := _world(sent)
	var s: ShadowSync = w.s
	s.rules.d["chance"] = 1.0
	s.rules.d["chance_near_mist"] = 1.0
	s.rules.d["spawn_every"] = 1.0
	s.rules.kinds[ShadowRules.STILLSHADE]["share"] = 0.0
	s.rules.kinds[ShadowRules.FLIT]["share"] = 1.0
	for i in 12:
		s.tick(0.1)
	assert_eq(s.wisps.size(), 3)
	assert_true(s.wisps.values().all(func(o: ShadowSync.Wisp) -> bool: return o.kind == ShadowRules.FLIT))
	s.rules.d["spawn_every"] = 1000.0
	var least := 99.0
	var after := 0.0
	for i in 150:
		s.tick(0.1)
		var near: float = s.wisps.values().map(func(o: ShadowSync.Wisp) -> float: return o.pos.distance_to(FAR)).min()
		if near < least:
			least = near
			after = 0.0
		after = maxf(after, near)
	assert_true(least < 2.5, "%s" % least)
	assert_true(after > least + 1.5, "and away again: %s" % after)
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"shadow_nudge"))
	_free(w)


func test_which_kind_comes() -> void:
	var r := ShadowRules.load_file()
	assert_eq([r.pick(0.0, 0, false), r.pick(0.0, 1, true), r.pick(0.3, 0, false), r.pick(0.3, 1, false), r.pick(0.9, 0, false)],
		[ShadowRules.STILLSHADE, "", ShadowRules.FLIT, "", ""])
	assert_near(r.num_of("", "speed"), 2.2)
	r.over = {"speed": 1.1}
	assert_near(r.num_of(ShadowRules.FLIT, "speed"), 2.2, 0.001, "gentler with the world")
	for kind: String in ShadowRules.KINDS:
		assert_true(kind == "" or Strings.has("shadow.%s" % kind) and r.kinds.has(kind))
