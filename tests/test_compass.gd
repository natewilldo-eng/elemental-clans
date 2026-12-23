extends "res://tests/base_test.gd"
## S4-14: finding your way. The landmarks the compass can show, finding them (host, per player ID),
## saving the finds, the roster of players, and where things sit on the compass bar.

const SEED := 12345
const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BOB := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


func _sync(players: Dictionary, sent: Array) -> CompassSync:
	TerrainGenerator.use_version(5)
	var s := CompassSync.new()
	s.setup(SEED, 1)
	s.players_info = func() -> Dictionary: return players
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	return s


# --- Landmarks ------------------------------------------------------------------------------------

func test_the_landmarks_of_a_new_world() -> void:
	TerrainGenerator.use_version(5)
	var list := Landmarks.all(SEED)
	var ids: Array = list.map(func(l: Dictionary) -> String: return l.id)
	for id: String in ["watchtower", "library", "bridge_ruin", "shrine", "grove", "falls"]:
		assert_true(ids.has(id), "%s can be found" % id)
	assert_false(ids.has("falls_nook"), "the nook stays a secret")
	assert_true(ids.any(func(id: String) -> bool: return id.begins_with("glade/")), "enchanted groves")
	for l: Dictionary in list:
		assert_true(Strings.has(l.name_key), "%s has a name" % l.id)
		assert_true(float(l.radius) > 10.0)
	assert_eq(Landmarks.all(SEED), list, "the same every time")
	assert_eq(ids.size(), ids.filter(func(id: String) -> bool: return ids.count(id) == 1).size(), "no id twice")
	TerrainGenerator.use_version(3)
	var old: Array = Landmarks.all(SEED).map(func(l: Dictionary) -> String: return l.id)
	assert_false(old.has("grove") or old.has("library"), "older worlds have only what they had")
	TerrainGenerator.use_version(5)


func test_reaching_a_landmark() -> void:
	TerrainGenerator.use_version(5)
	var list := Landmarks.all(SEED)
	var tower := Landmarks.by_id(list, "watchtower")
	var c: Vector2 = tower.center
	assert_eq(Landmarks.reached(list, Vector3(c.x + 3, 40, c.y), {}), ["watchtower"] as Array[String])
	assert_eq(Landmarks.reached(list, Vector3(c.x + 3, 40, c.y), {"watchtower": true}), [] as Array[String], "once")
	var far := c + Vector2(float(tower.radius) + 2.0, 0)
	assert_false(Landmarks.reached(list, Vector3(far.x, 40, far.y), {}).has("watchtower"), "not from outside its reach")


# --- Finding, per player --------------------------------------------------------------------------

func test_the_host_records_each_players_finds_and_tells_only_them() -> void:
	var sent: Array = []
	var players := {1: {"name": "Host", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}
	var s := _sync(players, sent)
	var heard: Array = []
	s.discovered.connect(func(id: String) -> void: heard.append(id))
	var tower: Vector2 = Landmarks.by_id(s.landmarks, "watchtower").center
	var at := Vector3(tower.x, 40, tower.y)
	assert_eq(s.check_player(7, at), ["watchtower"] as Array[String])
	assert_eq(sent, [[7, &"compass_found", ["watchtower"]]], "Bo is told")
	assert_eq(heard, [], "the host's own bar says nothing: it was not the host")
	assert_eq(s.check_player(7, at), [] as Array[String], "found once")
	assert_eq(s.check_player(1, at), ["watchtower"] as Array[String], "the host finds it for themself")
	assert_eq(heard, ["watchtower"])
	assert_true(s.mine.has("watchtower"))
	assert_eq(s.found, {BOB: ["watchtower"], ALICE: ["watchtower"]})
	assert_eq(s.check_player(99, at), [] as Array[String], "an unknown peer finds nothing")
	s.free()


func test_a_player_who_comes_back_gets_their_finds_and_the_roster() -> void:
	var sent: Array = []
	var players := {1: {"name": "Host", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}
	var s := _sync(players, sent)
	s.found = {BOB: ["library", "shrine"]}
	s.handle_request(7)
	assert_eq(sent[0], [7, &"compass_known", [["library", "shrine"]]])
	assert_eq(sent[1][1], &"compass_roster")
	var roster: Dictionary = sent[1][2][0]
	assert_eq(roster.keys(), [1, 7])
	assert_eq(roster[7][0], "Bo")
	assert_eq(roster[7][1], CompassMath.color_for(BOB).to_html(false), "a colour from the player ID")
	assert_eq(s.roster[7].name, "Bo", "the host's own bar knows everyone too")
	# Someone leaves: the roster is sent again without them.
	players.erase(7)
	sent.clear()
	s.listeners.erase(7)
	s.listeners[9] = true
	s.broadcast_roster()
	assert_eq((sent[0][2][0] as Dictionary).keys(), [1])
	assert_false(s.roster.has(7), "their dot leaves the bar")
	s.free()


func test_a_client_keeps_its_own_finds() -> void:
	TerrainGenerator.use_version(5)
	var c := CompassSync.new()
	c.setup(SEED, 0)
	c.receive_known(["library", "nonsense", 5])
	assert_eq(c.mine.keys(), ["library"], "unknown ids are dropped")
	var heard: Array = []
	c.discovered.connect(func(id: String) -> void: heard.append(id))
	c.receive_found("shrine")
	c.receive_found("shrine")
	c.receive_found("no_such_place")
	assert_eq(heard, ["shrine"], "told once")
	assert_eq(c.found_landmarks().map(func(l: Dictionary) -> String: return l.id), ["library", "shrine"], "in list order")
	c.receive_roster({2: ["Ann", "ff0000"], "x": ["bad"], 3: "bad"})
	assert_eq(c.roster.keys(), [2])
	assert_eq(c.roster[2].color, Color(1, 0, 0))
	c.free()


func test_finds_are_saved_per_player_id() -> void:
	var sent: Array = []
	var s := _sync({1: {"name": "Host", "id": ALICE}}, sent)
	s.found = {ALICE: ["watchtower", "grove"], BOB: ["library"]}
	var env := WorldSave.build_envelope(WorldEditLog.new())
	env["discoveries"] = s.to_save()
	var back := _sync({1: {"name": "Host", "id": ALICE}}, sent)
	back.load_saved(JSON.parse_string(JSON.stringify(env)).discoveries)
	assert_eq(back.found, s.found)
	assert_eq(back.mine.keys(), ["watchtower", "grove"], "the host's own finds show on their bar")
	back.load_saved({"not an id": ["x"], BOB: "x", ALICE: ["grove", "grove", 3]})
	assert_eq(back.found, {ALICE: ["grove"]}, "malformed parts are skipped")
	back.load_saved(null)
	assert_eq(back.found, {})
	# Older saves: nothing found yet.
	var m := WorldSave.migrate({"format_version": 9, "saved_unix": 0, "world": {}})
	assert_true(m.ok)
	assert_eq(m.envelope.discoveries, {})
	assert_eq(m.envelope.format_version, WorldSave.FORMAT_VERSION)
	s.free()
	back.free()


# --- The bar --------------------------------------------------------------------------------------

func test_where_things_sit_on_the_bar() -> void:
	var north := Vector3(0, 0, -1)
	assert_near(CompassMath.bearing(north), 0.0)
	assert_near(CompassMath.bearing(Vector3(1, 0, 0)), PI / 2.0, 0.0001, "east is a quarter turn clockwise")
	var o := Vector3.ZERO
	assert_near(CompassMath.offset_of(o, north, Vector3(0, 5, -20)), 0.0, 0.0001, "straight ahead: the middle")
	assert_near(CompassMath.offset_of(o, north, Vector3(20, 0, -20)), 0.5, 0.0001, "45 degrees right: half way right")
	assert_near(CompassMath.offset_of(o, north, Vector3(-20, 0, -20)), -0.5, 0.0001, "and left")
	assert_near(CompassMath.offset_of(o, north, Vector3(20, 0, 0)), 1.0, 0.0001, "due east: the right end")
	assert_eq(CompassMath.offset_of(o, north, Vector3(1, 0, 20)), INF, "behind you: off the bar")
	assert_eq(CompassMath.offset_of(o, north, Vector3(0.1, 9, 0.1)), INF, "right where you stand")
	# Turning moves things along the bar the other way.
	var east := Vector3(1, 0, 0)
	assert_near(CompassMath.offset_of(o, east, Vector3(0, 0, -20)), -1.0, 0.0001, "face east: north is at the left end")
	assert_near(CompassMath.offset(deg_to_rad(350.0), deg_to_rad(10.0)), deg_to_rad(20.0) / CompassMath.HALF_SPAN, 0.0001,
		"across north")
	assert_eq(CompassMath.color_for(ALICE), CompassMath.color_for(ALICE), "a player keeps their colour")


func test_the_bar_shows_found_places_and_other_players() -> void:
	var sent: Array = []
	var s := _sync({1: {"name": "Host", "id": ALICE}, 4: {"name": "Bo", "id": BOB}}, sent)
	s.broadcast_roster()
	var players := Node3D.new()
	host.add_child(players)
	var me := Node3D.new()
	me.name = "1"
	players.add_child(me)
	var bo := Node3D.new()
	bo.name = "4"
	players.add_child(bo)
	bo.global_position = Vector3(3, 30, -40)
	var bar := CompassBar.new()
	bar.setup(s, players, Callable())
	host.add_child(bar)
	var from := Vector3(0, 30, 0)
	var marks := bar.marks(from, Vector3(0, 0, -1))
	var dirs: Array = marks.filter(func(m: Dictionary) -> bool: return m.kind == "dir").map(func(m: Dictionary) -> String: return m.text)
	assert_true(dirs.has("N") and dirs.has("E") and dirs.has("W"), "N in the middle, E and W at the ends")
	assert_false(dirs.has("S"), "S is behind")
	var dots: Array = marks.filter(func(m: Dictionary) -> bool: return m.kind == "player")
	assert_eq(dots.size(), 1, "one dot: Bo (not yourself)")
	assert_true(dots[0].near)
	assert_eq(dots[0].text, Strings.t("compass.player", {"name": "Bo", "distance": 40}), "name and distance near the middle")
	assert_eq(dots[0].color, CompassMath.color_for(BOB))
	assert_eq(marks.filter(func(m: Dictionary) -> bool: return m.kind == "landmark").size(), 0, "nothing found yet")
	# Bo off to the side: a dot without a name.
	bo.global_position = Vector3(40, 30, -40)
	var side: Dictionary = bar.marks(from, Vector3(0, 0, -1)).filter(func(m: Dictionary) -> bool: return m.kind == "player")[0]
	assert_false(side.near)
	assert_eq(side.text, "")
	# Found the tower: it shows by name.
	var t: Vector2 = Landmarks.by_id(s.landmarks, "watchtower").center
	s.check_player(1, Vector3(t.x, 30, t.y))
	var toward := Vector3(t.x, 30, t.y) - from
	var lm: Array = bar.marks(from, toward.normalized()).filter(func(m: Dictionary) -> bool: return m.kind == "landmark")
	assert_eq(lm.size(), 1)
	assert_eq(lm[0].text, CompassBar.title(Strings.t("structure.watchtower")))
	assert_near(float(lm[0].at), 0.0, 0.01)
	# Bo leaves: his dot goes.
	s.players_info = func() -> Dictionary: return {1: {"name": "Host", "id": ALICE}}
	s.broadcast_roster()
	assert_eq(bar.marks(from, Vector3(0, 0, -1)).filter(func(m: Dictionary) -> bool: return m.kind == "player").size(), 0)
	bar.show_discovered("watchtower")
	assert_eq((bar.get_node("Discovered") as Label).text, Strings.t("compass.discovered", {"name": CompassBar.title(Strings.t("structure.watchtower"))}))
	bar.free()
	players.free()
	s.free()


func test_home_is_the_bed_you_last_slept_in() -> void:
	var sent: Array = []
	var s := _sync({1: {"name": "Host", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}, sent)
	var homes := {}
	s.home_for = func(peer: int) -> Variant: return homes.get(peer)
	s.check_homes()
	assert_eq(sent, [], "nobody has slept yet: nothing to say")
	homes.merge({1: Vector3(0.5, 31, -39.5), 7: Vector3(4.5, 30, 9.5)})
	s.check_homes()
	s.check_homes()
	assert_eq(sent, [[7, &"compass_home", [Vector3(4.5, 30, 9.5)]]], "Bo is told of their own bed, once")
	assert_eq(s.home, Vector3(0.5, 31, -39.5))
	s.handle_request(7)
	sent.clear()
	s.check_homes()
	assert_eq(sent.size(), 1, "told again when they come back")
	var bar := CompassBar.new()
	bar.setup(s, null, Callable())
	var home := func(forward: Vector3) -> Array:
		return bar.marks(Vector3(0.5, 30, 0.5), forward).filter(func(m: Dictionary) -> bool: return m.kind == "home")
	assert_eq(home.call(Vector3(0, 0, -1))[0].text, "Home, 40 blocks", "ahead: how far")
	assert_eq(home.call(Vector3(1, 0, -1))[0].text, "Home", "to the side: just the name")
	assert_eq(home.call(Vector3(0, 0, 1)), [], "behind you")
	homes.erase(1)
	s.check_homes()
	assert_eq(s.home, null, "the bed is broken: no home")
	assert_eq(home.call(Vector3(0, 0, -1)), [])
	s.receive_home("nonsense")
	assert_eq(s.home, null)
	bar.free()
	s.free()
