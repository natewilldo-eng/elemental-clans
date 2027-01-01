extends "res://tests/base_test.gd"
## S6-4: scavenger trails: from the seed (Trails), and in the world for everyone (TrailSync).

const SEEDS := [12345, 777, 4242]
const ANN := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BO := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


func _trails(s: int) -> Array:
	return Trails.near(s, Vector2.ZERO, 700.0)


func _solid(s: int, at: Vector3i) -> bool:
	return BuildingController.is_solid(TerrainGenerator.block_at(s, at.x, at.y, at.z))


func test_every_seed_has_trails_that_can_be_followed() -> void:
	for s: int in SEEDS:
		var all := _trails(s)
		assert_true(all.size() >= 3, "seed %d has %d" % [s, all.size()])
		assert_eq(all[0].id, Trails.HOME, "one near spawn")
		for t: Dictionary in all:
			var what := "seed %d, %s" % [s, t.id]
			assert_true(t.stops.size() >= Trails.LEAST and t.stops.size() <= Trails.MOST, what)
			for i in (t.stops as Array).size():
				var at: Vector3i = t.stops[i].at
				assert_true(_solid(s, at + Vector3i.DOWN) and not _solid(s, at) and not _solid(s, at + Vector3i.UP), "%s: post %d stands on the ground" % [what, i])
				assert_true(at.y > TerrainGenerator.SEA_LEVEL + 1, "dry")
				if i > 0:
					assert_true(Vector3(at).distance_to(t.stops[i - 1].at) <= Trails.FURTHEST + 100.0, what)
				# Walking as the note before says ends within sight of the post.
				var text := Trails.note(t, i)
				assert_false(text.contains("trail.") or text.contains("{"), text)
			# Walking as the last note says ends on the chest, which lies in the ground.
			var last: Vector3i = t.stops[-1].at
			var way := Trails.WAYS[t.dir] * int(t.paces)
			assert_eq(Vector2i(last.x, last.z) + way, Vector2i(t.chest.x, t.chest.z), what)
			assert_true(_solid(s, t.chest) and _solid(s, t.chest + Vector3i.UP) and _solid(s, t.chest + Vector3i.DOWN) and not _solid(s, t.chest + Vector3i.UP * 2), what)
			assert_eq(Trails.by_id(s, t.id), t)


func test_the_notes_point_the_right_way() -> void:
	var t := {"theme": 0, "paces": 9, "dir": 3, "stops": [
		{"name_key": "structure.watchtower", "at": Vector3i(0, 30, 0)}, {"name_key": "landmark.falls", "at": Vector3i(100, 50, -100)},
		{"name_key": "landmark.glade", "at": Vector3i(100, 40, 52)}]}
	assert_true(Trails.clue(t, 0).contains("north-east") and Trails.clue(t, 0).contains("140") and Trails.clue(t, 0).contains(Strings.t("trail.to.landmark.falls")), Trails.clue(t, 0))
	assert_true(Trails.clue(t, 1).contains(" south ") and Trails.clue(t, 1).contains("150"), Trails.clue(t, 1))
	assert_true(Trails.clue(t, 2).contains("9 paces west"), Trails.clue(t, 2))


func test_the_data_is_sound() -> void:
	var reg := ItemRegistry.load_file()
	for theme: Dictionary in Trails.data().themes:
		for part: String in ["name", "first", "mid1", "mid2", "last"]:
			assert_true(Strings.has("trail.%s.%s" % [theme.id, part]), "%s.%s" % [theme.id, part])
		assert_true(Color.html_is_valid(theme.color))
	for item: String in Trails.data().loot:
		assert_true(reg.has_item(item), item)
	for tool: Dictionary in Trails.data().tools:
		assert_true(reg.uses(tool.item) > 0, tool.item)
		assert_eq(Enchantments.clean(tool.ench).size(), tool.ench.size())
	for l: Dictionary in Landmarks.all(12345):
		assert_true(l.id in ["lightspire", "storm", "bellhaven", "hoarfell", "sandhallow"] or Strings.has("trail.to." + l.name_key), l.name_key)
	for id: String in ["trail0", "t0_0", "t-3_12"]:
		assert_true(Trails.is_id(id) and Regions.is_place_key(id + "/trail/chest"), id)
	for id: String in ["", "t", "t1", "tx_y", "trail1", "q1_1", "t1_2_3", "t" + "1".repeat(40) + "_1"]:
		assert_false(Trails.is_id(id), id)
	assert_eq(Trails.by_id(12345, "t01_0"), {}, "one name for each")
	assert_eq(Trails.by_id(12345, "t999999999_0"), {})


func test_new_lands_moved_no_trail() -> void:
	var before := TerrainGenerator.version
	for world_seed: int in [12345, 777, 4242]:
		var found := []
		for v: int in [13, 14, 15, 16]:
			TerrainGenerator.use_version(v)
			var trail := Trails.by_id(world_seed, Trails.HOME)
			found.append(trail)
			assert_false((trail.get("stops", []) as Array).any(func(s: Dictionary) -> bool: return s.place in ["lightspire", "storm"]), "v%d" % v)
		assert_eq(found[0], found[1], "seed %d" % world_seed)
		assert_eq(found[1], found[2], "seed %d" % world_seed)
	TerrainGenerator.use_version(before)


## A host with two players' bodies beside the first post of the home trail.
func _setup(host_mode: int = 1) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[7] = Inventory.new(reg)
	var bodies := {1: Node3D.new(), 7: Node3D.new()}
	for b: Node3D in bodies.values():
		host.add_child(b)
	var ss := StructureSync.new()
	ss.player_for = func(p: int) -> Node3D: return bodies.get(p)
	ss.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(ss)
	ss.setup(12345, c, host_mode)
	var sent: Array = []
	var ts := TrailSync.new()
	ts.transport = func(p: int, m: StringName, a: Array) -> void: sent.append([p, m, a.duplicate(true)])
	ts.bodies = func() -> Dictionary: return bodies
	host.add_child(ts)
	ts.set_process(false)
	ts.setup(12345, c, ss, host_mode)
	return {"c": c, "ss": ss, "ts": ts, "bodies": bodies, "sent": sent, "trail": Trails.by_id(12345, Trails.HOME)}


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	for k: String in ["ts", "ss", "c"]:
		w[k].free()


func _stand(w: Dictionary, peer: int, at: Vector3i) -> void:
	(w.bodies[peer] as Node3D).global_position = Vector3(at) + Vector3(1.5, 0, 0.5)


func test_following_one_to_the_end() -> void:
	var w := _setup()
	var ts: TrailSync = w.ts
	var ss: StructureSync = w.ss
	var t: Dictionary = w.trail
	var n: int = t.stops.size()
	ts.wake_near(Vector3(t.stops[0].at))
	assert_true(ss.spots.has("trail0/trail/note0") and not ss.spots.has("trail0/trail/note1"), "only the first post is there")
	assert_eq(ts.begun(), [] as Array[Dictionary])
	assert_eq(ss.note_text(ss.spots["trail0/trail/note0"]), Trails.note(t, 0))
	_stand(w, 7, Vector3i(t.stops[0].at) + Vector3i(20, 0, 0))
	assert_eq(ts.handle_read(7, "trail0", 0), "far")
	_stand(w, 7, t.stops[0].at)
	assert_eq(ts.handle_read(7, "trail0", 1), "unknown", "one after the other")
	for bad: Array in [[5, 0], ["trail0", "0"], ["nonsense", 0], ["trail0", -1]]:
		assert_true(ts.handle_read(7, bad[0], bad[1]) != "", str(bad))
	assert_eq(ts.handle_read(9, "trail0", 0), "no_player")
	assert_eq(ts.handle_read(7, "trail0", 0), "")
	assert_true(ss.spots.has("trail0/trail/note1"), "the next one is there for everyone")
	assert_eq(w.sent, [[7, &"trail_read", ["trail0", 1, ""]]])
	assert_eq(ts.handle_read(7, "trail0", 0), "unknown", "once")
	assert_eq(ts.begun()[0].clue, Trails.clue(t, 0))
	for i in range(1, n):
		_stand(w, 1, t.stops[i].at)
		assert_false(ss.spots.has("trail0/trail/chest"))
		ts.read("trail0/trail/note%d" % i)
	assert_eq(ts.states, {"trail0": n})
	assert_true(ss.spots.has("trail0/trail/chest"))
	assert_eq(ts.begun()[0].done, false)
	assert_eq(ts._marks.keys(), [Vector3i(t.chest) + Vector3i.UP], "pebbles on the ground over it")
	w.c.world_edit(Vector3i(t.chest) + Vector3i.UP, TerrainGenerator.AIR)
	assert_eq(ts._marks.size(), 0, "gone once somebody digs there")
	# Everyone gets the whole of it, with the tool.
	var tool: Dictionary = Trails.data().tools[t.tool]
	for peer: int in [1, 7]:
		_stand(w, peer, Vector3i(t.chest) + Vector3i.UP * 2)
		var inv: Inventory = w.c.inventories[peer]
		for i in inv.slot_count() - 1:
			inv.add("wood_pickaxe", 1)
		if peer == 1:
			assert_eq(ss.handle_open(1, "trail0/trail/chest").error, "no_space")
			assert_eq(inv.count("skystone"), 0, "nothing by halves")
		for i in 6:
			inv.remove("wood_pickaxe", 1)
		if peer == 7:
			continue  # (guests need an ID from the game itself)
		ss.request_open("trail0/trail/chest")
		assert_eq(inv.count("skystone"), 6)
		var at := -1
		for i in inv.slot_count():
			if inv.slot(i).get("item") == tool.item:
				at = i
		assert_eq(inv.enchantments(at), Enchantments.clean(tool.ench))
	assert_eq(ts.begun()[0].done, true)
	_free(w)


func test_posts_follow_the_ground() -> void:
	var w := _setup()
	var at: Vector3i = w.trail.stops[0].at
	w.ts.wake_near(Vector3(at))
	var spot: Dictionary = w.ss.spots["trail0/trail/note0"]
	var y: float = spot.center.y
	w.c.world_edit(at + Vector3i.DOWN, TerrainGenerator.AIR)
	assert_near(spot.center.y, y - 1.0, 0.001, "dug away under it")
	w.c.world_edit(at + Vector3i.DOWN, TerrainGenerator.STONE)
	w.c.world_edit(at, TerrainGenerator.STONE)
	assert_near(spot.center.y, y + 1.0, 0.001, "built over")
	_free(w)


func test_saved_and_told_to_who_joins() -> void:
	var w := _setup()
	var n: int = w.trail.stops.size()
	w.ts.load_saved({"trail0": float(n), "t0_0": 99, "bad": 1, "t1_1": "x", 5: 2})
	assert_eq(w.ts.to_save(), {"trail0": n})
	assert_true(w.ss.spots.has("trail0/trail/chest"), "the chest is there again")
	w.ts.load_saved("nonsense")
	_free(w)
	var g := _setup(0)
	assert_eq(g.sent, [[1, &"req_trails", []]])
	g.ts.trail_state({"trail0": 1})
	assert_true(g.ss.spots.has("trail0/trail/note1") and not g.ss.spots.has("trail0/trail/note2"))
	var said: Array = []
	g.ts.moved_on.connect(func(id: String, player: String) -> void: said.append([id, player]))
	g.ts.read("trail0/trail/note0")
	g.ts.read("watchtower/note")
	assert_eq(g.sent.size(), 1, "nothing new in those")
	g.ts.read("trail0/trail/note1")
	assert_eq(g.sent[1], [1, &"req_read", ["trail0", 1]])
	g.ts.trail_read("trail0", 2, "Ann")
	assert_eq(said, [["trail0", "Ann"]])
	_free(g)
	var old := WorldSave.migrate({"format_version": 21, "terrain_version": TerrainGenerator.VERSION, "world": {}, "pets": []})
	assert_true(old.ok)
	assert_eq(old.envelope.trails, {})


func test_the_booklet_keeps_them_a_surprise() -> void:
	var w := _setup()
	var reg := ItemRegistry.load_file()
	var b := BookletSync.new()
	host.add_child(b)
	b.set_process(false)
	var p := BookletPanel.new()
	p.setup(b, reg, Crafter.load_file(reg))
	p.trails = w.ts
	host.add_child(p)
	p.set_open(true)
	assert_false((p._tabs.trails as Button).visible, "no page before one has begun")
	p.show_page("badges")
	var text := func() -> String: return "|".join(p.find_child("Grid", true, false).find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	assert_false(text.call().contains(BookletPanel.badge_name("trail_follower")))
	assert_false(text.call().contains("Trails"))
	w.ts.load_saved({"trail0": 1})
	assert_true((p._tabs.trails as Button).visible)
	p.show_page("trails")
	assert_true(text.call().contains(Trails.clue(w.trail, 0)))
	Booklet.add(b.mine, "trails", "trail0/trail/chest")
	p.show_page("badges")
	assert_true(text.call().contains(BookletPanel.badge_name("trail_follower")))
	p.free()
	b.free()
	_free(w)
