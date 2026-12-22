extends "res://tests/base_test.gd"

## S2-8, S3-10: memory stones with Bible verses (the watchtower stone and stones in the open). Optional: it can be used, ignored or hidden, wrong
## words cost nothing, and right words make flowers bloom for everyone (as host edits).

const SEED := 12345
const KEY := "watchtower/stone"


func _host(guest_at: Vector3) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = guest_at
	var s := MemorySync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	host.add_child(s)
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.setup(SEED, c, 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	return {"c": c, "s": s, "body": body, "mm": mm, "sent": sent}


func _free(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.s.free()
	h.body.free()
	h.c.free()


func test_the_challenge_reads_and_checks() -> void:
	var c := MemoryChallenge.load_id("john_1_5")
	assert_true(c != null)
	var answers := c.answers()
	assert_true(answers.size() >= 2, "a few words to remember")
	assert_eq(c.full_text(), "The light shines in the darkness, and the darkness hasn’t overcome it.", "exactly as printed")
	assert_eq(c.answers(), ["light", "darkness", "overcome"] as Array[String])
	assert_eq(c.title(), "John 1:5  (level 1)")
	assert_true(c.check(answers))
	var shouty: Array = answers.map(func(w: String) -> String: return " " + w.to_upper())
	assert_true(c.check(shouty), "case and spaces don't matter")
	var reversed := answers.duplicate()
	reversed.reverse()
	assert_false(c.check(reversed), "order matters")
	assert_false(c.check(answers.slice(1)))
	assert_false(c.check("light"))
	assert_false(c.check([1, 2, 3]))
	var choices := c.choices(7)
	for w in answers:
		assert_true(choices.has(w), "every answer is offered")
	assert_true(choices.size() > answers.size(), "with some wrong words beside them")
	assert_eq(choices, c.choices(7), "the same shuffle for the same number")
	assert_eq(MemoryChallenge.load_id("../secrets"), null)
	assert_eq(MemoryChallenge.load_id("nope"), null)
	var ok := {"id": "x", "reference": "X 1:1", "translation": "WEBBE", "level": 1, "text": "Love is kind.", "blanks": ["kind"]}
	assert_true(MemoryChallenge.from_dict(ok) != null)
	for bad: Dictionary in [{"blanks": []}, {"blanks": ["kin"]}, {"level": 4}, {"text": ""}, {"translation": ""}, {"blanks": ["kind", "Love"]}]:
		var d := ok.duplicate()
		d.merge(bad, true)
		assert_eq(MemoryChallenge.from_dict(d), null, str(bad))
	var twice := MemoryChallenge.from_dict({"id": "x", "reference": "X", "translation": "WEBBE", "level": 1,
		"text": "the light and the light", "blanks": ["light", "light"]})
	assert_eq(twice.parts().map(func(p: Dictionary) -> String: return p.text), ["the ", "light", " and the ", "light"], "each blank after the one before")


func test_every_verse_file_is_complete() -> void:
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	var reg := ItemRegistry.load_file()
	var files := Array(DirAccess.get_files_at(MemoryChallenge.DIR)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	assert_eq(MemoryChallenge.all().size(), files.size(), "every verse file loads")
	var per_level := {1: 0, 2: 0, 3: 0}
	for f: String in files:
		var d: Variant = JsonUtil.read_file("%s/%s" % [MemoryChallenge.DIR, f])
		var c := MemoryChallenge.from_dict(d)
		assert_true(c != null, "%s loads" % f)
		if c == null:
			continue
		assert_eq(c.id + ".json", f, "the ID is the file name")
		assert_eq(int(d.format_version), 1)
		assert_eq(c.translation, "WEBBE", f)
		assert_true(c.text.strip_edges() != "" and c.reference != "", f)
		assert_false(c.text.contains("Yahweh"), "%s: the British Edition says the LORD" % f)
		per_level[c.level] += 1
		var n := c.answers().size()
		assert_true(n >= [0, 2, 4, 7][c.level] and n <= [0, 3, 6, 10][c.level], "%s: %d blanks for level %d" % [f, n, c.level])
		for w in (d.extra_words as Array):
			assert_false(c.answers().has(w), "%s: '%s' is both right and wrong" % [f, w])
		assert_true(c.choices(1).size() > n, "%s offers wrong words too" % f)
		assert_true(reg.has_item(c.charm_item()), "%s gives a real item" % f)
		for w in forbidden:
			assert_false(JSON.stringify(d).to_lower().contains(w), "%s uses '%s'" % [f, w])
	assert_true(files.size() >= 100, "about a hundred verses")
	for level: int in per_level:
		assert_true(per_level[level] >= 25, "easy to hard: %s" % per_level)


func test_right_words_bloom_for_everyone() -> void:
	var h := _host(Vector3(1000, 0, 0))
	var s: MemorySync = h.s
	assert_true(s.spots.has(KEY), "the tower has its stone")
	var spot: Dictionary = s.spots[KEY]
	var answers: Array = spot.challenge.answers()
	assert_eq(s.handle_answer(2, KEY, answers, 0).error, "too_far")
	h.body.global_position = spot.center + Vector3(2, -1, 0)
	assert_eq(s.handle_answer(2, "elsewhere", answers, 0).error, "unknown")
	assert_eq(s.handle_answer(9, KEY, answers, 0).error, "no_player")
	assert_eq(s.handle_answer(2, KEY, "light", 0).error, "malformed")
	var edits: Array = []
	h.c.edit_applied.connect(func(d: Dictionary) -> void: edits.append(d))
	var wrong: Dictionary = s.handle_answer(2, KEY, ["stone", "away", "down"], 0)
	assert_eq([wrong.ok, wrong.correct, wrong.flowers], [true, false, 0], "wrong words: no harm, nothing changes")
	assert_true(edits.is_empty())
	assert_eq(s.handle_answer(2, KEY, answers, 100).error, "too_fast")
	var right: Dictionary = s.handle_answer(2, KEY, answers, 5000)
	assert_eq([right.ok, right.correct], [true, true])
	assert_eq(right.flowers, MemorySync.BLOOM_MAX, "a ring of flowers")
	assert_eq(edits.size(), right.flowers, "as host edits, which every peer gets and the save keeps")
	for d: Dictionary in edits:
		var cell := Vector3i(d.x, d.y, d.z)
		assert_eq(int(d.id), TerrainGenerator.FLOWER)
		assert_true(Vector2(cell.x - spot.cell.x, cell.z - spot.cell.z).length() <= MemorySync.BLOOM_RADIUS)
		assert_true(h.c.block_at(cell + Vector3i.DOWN) in BlockLibrary.SOIL, "on soil")
	assert_eq(h.sent, [[2, &"memory_bloom", [KEY, "Guest"]]], "sparkles for everyone else")
	# Remembering again fills in more of the meadow until there is no room left.
	var total: int = right.flowers
	for i in 20:
		total += s.handle_answer(2, KEY, answers, 10000 + i * 2000).flowers
	assert_eq(s.bloom_cells(spot.cell), [] as Array[Vector3i], "all the free grass nearby has flowers")
	assert_true(s.handle_answer(2, KEY, answers, 100000).correct, "still fine with nowhere left to bloom")
	assert_true(total > MemorySync.BLOOM_MAX)
	_free(h)


func test_flowers_never_land_on_the_stone_or_the_path() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	var stone: Vector3i = s.spots[KEY].cell
	var cells := s.bloom_cells(stone)
	assert_false(cells.has(stone), "the stone's own cell stays clear")
	assert_eq(cells, s.bloom_cells(stone), "the same order every time")
	for i in range(1, cells.size()):
		assert_true((cells[i] - stone).length_squared() >= (cells[i - 1] - stone).length_squared(), "nearest first")
	_free(h)


func test_the_stone_can_be_hidden_and_ignored() -> void:
	var path := GameSettings.path
	GameSettings.path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	assert_true(GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES), "shown unless turned off")
	GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, false)
	assert_false(GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES))
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	var center: Vector3 = s.spots[KEY].center
	var eye := center + Vector3(2, 0.5, 0)
	var look := (center - eye).normalized()
	assert_eq(s.spot_in_view(eye, look).get("key"), KEY)
	assert_eq(InteractPrompt.prompt_text(s.spot_in_view(eye, look), false), Strings.t("ui.interact.memory_stone"))
	var opened: Array = []
	s.stone_opened.connect(func(k: String) -> void: opened.append(k))
	s.open_stone(KEY)
	s.set_stones_visible(false)
	assert_eq(s.spot_in_view(eye, look), {}, "hidden: nothing to look at")
	s.open_stone(KEY)
	assert_eq(opened, [KEY], "and it cannot be opened")
	for n in s.get_children():
		assert_false((n as Node3D).visible)
	_free(h)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = path


func test_the_panel_reads_then_recalls() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	s.player_for = func(_id: int) -> Node3D: return h.body  # the host plays too (peer 1)
	h.body.global_position = s.spots[KEY].center
	var panel := MemoryPanel.new()
	panel.setup(s)
	host.add_child(panel)
	var mode := Input.mouse_mode
	s.open_stone(KEY)
	assert_true(panel.is_open())
	var answers: Array = s.spots[KEY].challenge.answers()
	panel.start_recall()
	assert_eq(panel.recall_text().count(MemoryPanel.BLANK), answers.size(), "the words are hidden")
	panel.pick("wind")
	panel.undo()
	assert_eq(panel.picked, [] as Array[String])
	var results: Array = []
	s.answer_finished.connect(func(_k: String, e: String, ok: bool, _charm: String) -> void: results.append([e, ok]))
	for w: String in answers:
		panel.pick(w)
	assert_eq(results, [["", true]], "the host (here, this peer) checked the words")
	assert_false(panel.recall_text().contains(MemoryPanel.BLANK))
	panel.set_open(false)
	panel.free()
	Input.mouse_mode = mode
	# A client only asks.
	var c := MemorySync.new()
	host.add_child(c)
	var sent: Array = []
	c.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	c.setup(SEED, h.c, 0)
	c.request_answer(KEY, ["a"])
	assert_eq(sent, [[1, &"req_memory_answer", [KEY, ["a"]]]])
	var blooms: Array = []
	c.bloomed.connect(func(k: String, p: String) -> void: blooms.append([k, p]))
	c.memory_bloom(KEY, "Host")
	assert_eq(blooms, [[KEY, "Host"]])
	c.free()
	_free(h)


func test_stones_stand_in_the_open_and_each_verse_is_met_again() -> void:
	var verses := MemoryChallenge.all()
	for world_seed in [SEED, 4242, 777]:
		var stones := StonePlacer.stones(world_seed, verses.size())
		assert_eq(stones, StonePlacer.stones(world_seed, verses.size()), "the same stones every time")
		assert_true(stones.size() >= 30, "seed %d: %d stones" % [world_seed, stones.size()])
		var seen := {}
		for s: Dictionary in stones:
			var c: Vector3i = s.cell
			var d := Vector2(c.x, c.z).length()
			assert_true(d >= StonePlacer.SPAWN_CLEAR and (d <= StonePlacer.FIELD_RADIUS or String(s.key).begins_with("glade_")), "(every enchanted grove has one, however far)")
			assert_false(StructurePlacer.near(world_seed, c.x, c.z, StonePlacer.STRUCTURE_MARGIN))
			assert_eq(TerrainGenerator.block_at(world_seed, c.x, c.y, c.z), TerrainGenerator.AIR, "on open ground")
			assert_true(TerrainGenerator.block_at(world_seed, c.x, c.y - 1, c.z) in BlockLibrary.SOIL)
			seen[s.verse_index] = int(seen.get(s.verse_index, 0)) + 1
		for i in verses.size():
			assert_true(int(seen.get(i, 0)) >= 2, "seed %d: %s is at %d stones" % [world_seed, verses[i].id, int(seen.get(i, 0))])
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	assert_eq((s.spots[KEY].challenge as MemoryChallenge).id, "john_1_5", "the watchtower stone reads John 1:5")
	assert_eq(s.spots.size(), StonePlacer.stones(SEED, verses.size()).size() + 1)
	assert_true(s.stones_with("psalm_23_1_4").size() >= 2)
	_free(h)


func test_each_player_sees_their_own_progress() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	h.c.inventories[2] = Inventory.new(h.c.registry)
	s.player_id_for = func(peer: int) -> String: return "gwen-id" if peer == 2 else "host-id"
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	h.body.global_position = s.spots[KEY].center
	assert_true(s.handle_answer(2, KEY, s.spots[KEY].challenge.answers(), 0).charm != "")
	assert_true(sent.has([2, &"memory_progress", [["john_1_5"]]]), str(sent))
	assert_eq(s.my_verses(), [], "the host has remembered none yet")
	# The guest's copy.
	var g := MemorySync.new()
	g.is_host = false
	host.add_child(g)
	var panel := VersesPanel.new()
	panel.setup(g)
	host.add_child(panel)
	panel.set_open(true)
	g.memory_progress(["john_1_5", "not_a_verse", 4, "john_1_5"])
	assert_eq(g.my_verses(), ["john_1_5"])
	assert_eq((panel.find_child("Count", true, false) as Label).text, Strings.t("ui.verses.count", {"count": 1, "total": MemoryChallenge.all().size()}))
	var texts := panel.find_child("List", true, false).get_children().map(func(l: Label) -> String: return l.text)
	assert_true(texts.has(MemoryChallenge.load_id("john_1_5").full_text()) and texts[-1].contains("Psalm 23"))
	g.memory_progress("odd")
	assert_eq(g.my_verses(), [])
	panel.set_open(false)
	panel.free()
	g.free()
	_free(h)


func test_stones_found_in_the_background_are_the_same_ones() -> void:
	var h := _host(Vector3.ZERO)
	var s := MemorySync.new()
	host.add_child(s)
	s.setup(SEED, h.c, 1, false, true)
	for i in 600:
		if s.spots.size() == (h.s as MemorySync).spots.size():
			break
		await host.get_tree().process_frame
	assert_eq(s.spots.size(), (h.s as MemorySync).spots.size())
	for key: String in s.spots:
		assert_eq(s.spots[key].cell, (h.s as MemorySync).spots[key].cell)
	assert_false((s._nodes.values()[-1] as Node3D).visible, "still hidden for a player who hides them")
	s.free()
	_free(h)


func test_a_charm_the_first_time_only_and_kept_after_saving() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	var reg: ItemRegistry = h.c.registry
	var bag := Inventory.new(reg)
	h.c.inventories[2] = bag
	s.player_id_for = func(peer: int) -> String: return "gwen-id" if peer == 2 else ""
	var by_level := {}
	for key: String in s.spots:
		var c: MemoryChallenge = s.spots[key].challenge
		if not by_level.has(c.level) and c.charm == "":
			by_level[c.level] = key
	var now := 0
	for level in [1, 2, 3]:
		var key: String = by_level[level]
		var c: MemoryChallenge = s.spots[key].challenge
		h.body.global_position = s.spots[key].center
		now += 5000
		var wrong: Dictionary = s.handle_answer(2, key, ["x"], now)
		assert_eq(wrong.charm, "", "no charm for wrong words")
		now += 5000
		var r: Dictionary = s.handle_answer(2, key, c.answers(), now)
		assert_eq(r.charm, MemoryChallenge.LEVEL_CHARMS[level])
		assert_eq(bag.count(r.charm), 1)
		now += 5000
		var again: Dictionary = s.handle_answer(2, key, c.answers(), now)
		assert_true(again.correct, "remembering it again still blooms")
		assert_eq(again.charm, "", "but the charm comes only once")
		# The same verse at another stone counts as remembered too.
		for other: String in s.stones_with(c.id):
			if other != key:
				h.body.global_position = s.spots[other].center
				now += 5000
				assert_eq(s.handle_answer(2, other, c.answers(), now).charm, "")
				break
		assert_eq(bag.count(r.charm), 1)
	# Isaiah 40:31 ("wings like eagles") gives the Updraft Charm.
	var isaiah: String = s.stones_with("isaiah_40_31")[0]
	h.body.global_position = s.spots[isaiah].center
	assert_eq(s.handle_answer(2, isaiah, s.spots[isaiah].challenge.answers(), now + 5000).charm, "updraft_charm")
	# Kept after a save.
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var s2 := MemorySync.new()
	s2.load_saved(saved)
	assert_true(s2.has_remembered("gwen-id", "isaiah_40_31"))
	assert_eq((s2.remembered["gwen-id"] as Array).size(), 4)
	s2.load_saved({"x": ["not_a_verse", 3, "john_1_5", "john_1_5"], 5: ["john_1_5"], "y": "nope"})
	assert_eq(s2.remembered, {"x": ["john_1_5"]}, "unknown and malformed entries are dropped")
	s2.free()
	# A full bag: no charm yet, and the verse is not marked, so it can be had next time.
	var full := Inventory.new(reg)
	for i in full.slot_count():
		full.add("planks", 64)
	h.c.inventories[2] = full
	s.player_id_for = func(_peer: int) -> String: return "ben-id"
	h.body.global_position = s.spots[KEY].center
	assert_eq(s.handle_answer(2, KEY, s.spots[KEY].challenge.answers(), now + 20000).charm, "")
	assert_false(s.has_remembered("ben-id", "john_1_5"))
	_free(h)


func test_old_saves_gain_an_empty_memory() -> void:
	var r := WorldSave.migrate({"format_version": 8, "terrain_version": 4, "world": {}, "pets": []})
	assert_true(r.ok)
	assert_eq(r.envelope.memory, {})
	assert_eq(int(r.envelope.format_version), WorldSave.FORMAT_VERSION)


func test_the_updraft_is_timed_by_the_host() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.tool_kind("updraft_charm"), "updraft")
	assert_eq(Crafter.load_file(reg).recipes.has("updraft_charm"), false, "charms are never crafted")
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[2] = Inventory.new(reg)
	var body := Node3D.new()
	host.add_child(body)
	var here := {"on": true}  # (a lambda keeps a copy of plain locals)
	var e := ElementSync.new()
	e.player_for = func(id: int) -> Node3D: return body if id == 2 and here.on else null
	var sent: Array = []
	e.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(e)
	e.setup(c, null, null, 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Gwen"}
	var heard: Array = []
	e.updraft_changed.connect(func(peer: int, secs: float) -> void: heard.append([peer, secs]))
	assert_eq(e.handle_use(2, "updraft_charm", Vector3.FORWARD, 0).error, "no_tool")
	c.inventories[2].add("updraft_charm", 1)
	assert_true(e.handle_use(2, "updraft_charm", Vector3.FORWARD, 2000).ok)
	assert_true(e.is_flying(2))
	assert_eq(heard, [[2, ElementSync.UPDRAFT_SECONDS]], "every peer hears it, this one too")
	assert_eq(sent, [[2, &"updraft", [2, ElementSync.UPDRAFT_SECONDS]]])
	assert_eq(e.handle_use(2, "updraft_charm", Vector3.FORWARD, 5000).error, "flying")
	e.tick(2000 + 179000)
	assert_true(e.is_flying(2))
	e.tick(2000 + 180000)
	assert_false(e.is_flying(2))
	assert_eq(heard[-1], [2, 0.0], "it ends for everyone")
	var resting: Dictionary = e.handle_use(2, "updraft_charm", Vector3.FORWARD, 2000 + 200000)
	assert_eq(resting.error, "resting")
	assert_eq(resting.wait, ElementSync.UPDRAFT_REST_SECONDS - 20.0)
	assert_true(e.handle_use(2, "updraft_charm", Vector3.FORWARD, 2000 + 180000 + 300000).ok, "rested")
	here.on = false  # she leaves mid-flight
	e.tick(2000 + 490000)
	assert_false(e.is_flying(2))
	mm.players.erase(2)
	e.free()
	body.free()
	c.free()


func test_flying_rises_with_the_fan_and_always_comes_down_gently() -> void:
	var fly := func(vy: float, jump: bool, fan: bool, on: bool, floating: bool, height := 50.0) -> float:
		return PlayerController.flight_velocity_y(vy, jump, fan, on, floating, height)
	assert_eq(fly.call(-3.0, true, true, true, false), PlayerController.FLY_RISE_SPEED, "Space and the fan lift you")
	assert_eq(fly.call(-3.0, true, true, true, false, PlayerController.FLY_CEILING), 0.0, "up to a ceiling")
	assert_eq(fly.call(-9.0, true, false, true, false), -PlayerController.FLOAT_FALL_SPEED, "without the fan you sink slowly")
	assert_eq(fly.call(-9.0, false, true, true, false), -PlayerController.FLOAT_FALL_SPEED)
	assert_eq(fly.call(-9.0, true, true, false, true), -PlayerController.FLOAT_FALL_SPEED, "after it ends: no rising, a gentle drift")
	assert_eq(fly.call(-9.0, true, true, false, false), -9.0, "no updraft: ordinary falling")
	assert_eq(PlayerController.landing_strength(PlayerController.FLOAT_FALL_SPEED), 0.0, "a soft landing")
	var p := PlayerController.new()
	p.set_updraft(180.0)
	assert_true(p.updraft_on)
	p.set_updraft(0.0)
	assert_false(p.updraft_on)
	assert_true(p.floating_down, "ending in the air drifts down")
	p.free()
	assert_eq(load("res://scripts/world/world.gd").clock_text(179.2), "3:00")
	assert_eq(load("res://scripts/world/world.gd").clock_text(65.0), "1:05")
