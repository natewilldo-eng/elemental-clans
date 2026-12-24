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
	assert_eq(sent, [[1, &"req_memory_answer", [KEY, ["a"], false]]])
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
	assert_eq(sent[-1][1], &"memory_bloom")
	assert_eq([sent[0][1], sent[0][2][0], sent[0][2][1][-1]], [&"memory_progress", [], {"id": "john_1_5", "step": 1, "charm": true}], "met, not known yet")
	assert_eq(s.my_verses(), [], "the host has remembered none yet")
	# The guest's copy.
	var g := MemorySync.new()
	g.is_host = false
	host.add_child(g)
	var panel := VersesPanel.new()
	panel.setup(g)
	host.add_child(panel)
	panel.set_open(true)
	g.memory_progress(["john_1_5", "not_a_verse", 4, "john_1_5"], [{"id": "john_3_16", "step": 2, "charm": true}, {"id": "john_1_5"}, 7])
	assert_eq(g.my_learning(), [{"id": "john_3_16", "step": 2, "charm": true}], "real ones, and none they know")
	assert_eq(g.my_verses(), ["john_1_5"])
	assert_eq((panel.find_child("Count", true, false) as Label).text, Strings.t("ui.verses.count", {"count": 1, "total": MemoryChallenge.all().size()}))
	var texts := panel.find_child("List", true, false).get_children().map(func(l: Label) -> String: return l.text)
	assert_true(texts.has(MemoryChallenge.load_id("john_1_5").full_text()) and texts[-1].contains("Psalm 23"))
	assert_true(texts.has("John 3:16   (Step 3 of 5)"), str(texts.slice(0, 5)))
	g.memory_progress("odd", null)
	assert_eq([g.my_verses(), g.my_learning()], [[], []])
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


## Someone who answers what stone `key` asks of player `pid` (peer 2), right.
func _answer(s: MemorySync, pid: String, key: String, now: int, helped := false) -> Dictionary:
	var asked := s._round_for(pid, key)
	return s.handle_answer(2, key, MemoryChallenge.answers_in(asked.challenge.parts_at(asked.step)), now, helped)


func test_each_step_takes_more_words_away_until_all_are_gone() -> void:
	for c: MemoryChallenge in MemoryChallenge.all():
		var before := 0
		var gone_before: Array = []
		for step in MemoryDrill.STEPS:
			var parts := c.parts_at(step)
			assert_eq("".join(parts.map(func(p: Dictionary) -> String: return p.text)), c.full_text(), "%s step %d reads the same" % [c.id, step])
			var right := MemoryChallenge.answers_in(parts)
			assert_true(right.size() <= MemoryChallenge.MOST_GAPS and right.size() <= 32, "%s: %d gaps" % [c.id, right.size()])
			var letters := 0
			for w in right:
				letters += w.length()
			assert_true(letters >= before, "%s step %d: more is gone" % [c.id, step])
			before = letters
			if step < MemoryDrill.STEPS - 1:
				for w: String in gone_before:
					assert_true(right.has(w), "%s step %d: '%s' is still gone" % [c.id, step, w])
				gone_before = Array(right)
			assert_eq(parts, c.parts_at(step), "the same gaps for host and guest")
			for i in range(0, right.size(), MemoryPanel.AT_ONCE):
				var places: Array[int] = []
				places.assign(range(i, mini(i + MemoryPanel.AT_ONCE, right.size())))
				var offered := c.choices_for(places, right, 3)
				for p in places:
					assert_true(offered.has(right[p]))
				assert_true(offered.size() >= 3, "%s step %d: a real choice: %s" % [c.id, step, offered])
		assert_eq(c.parts_at(0), c.parts(), "it starts with the file's gaps")
		for p in c.parts_at(MemoryDrill.STEPS - 1):
			for ch: String in p.text:
				assert_true(p.blank or not MemoryChallenge._is_letter(ch) or ch in ["’", "'"], "%s: nothing left to read: '%s'" % [c.id, p.text])


func test_six_verses_come_round_until_they_are_known() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	h.c.inventories[2] = Inventory.new(h.c.registry)
	s.player_id_for = func(peer: int) -> String: return "gwen-id" if peer == 2 else ""
	h.body.global_position = s.spots[KEY].center
	var asked: Array = []
	var charms := 0
	var now := 0
	for i in MemoryDrill.SET_SIZE * MemoryDrill.STEPS:
		var r := s._round_for("gwen-id", KEY)
		asked.append(r.id)
		assert_eq(r.step, i / MemoryDrill.SET_SIZE, "all six before any comes again")
		now += 5000
		var done := _answer(s, "gwen-id", KEY, now)
		assert_true(done.correct and done.more.moved, str(done))
		charms += int(done.charm != "")
	assert_eq(asked[0], "john_1_5", "this stone's own verse first")
	assert_eq(asked.slice(0, 6), asked.slice(24, 30))
	for id: String in asked.slice(0, 6):
		assert_eq(MemoryChallenge.find(id).level, 1, "easy ones to start with")
	assert_eq([charms, s.remembered["gwen-id"]], [30, asked.slice(0, 6)], "a keepsake for every step, and all six known")
	assert_eq(s.solved["gwen-id"], 30)
	var next := s._round_for("gwen-id", KEY)
	assert_true(not asked.has(next.id) and next.step == 0 and next.learning.size() == 6, "new ones take their places")
	# Kept after a save, and the same for the guest's own copy.
	_answer(s, "gwen-id", KEY, now + 5000)
	var s2 := MemorySync.new()
	s2.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	assert_eq([s2.remembered, s2.learning, s2.solved], [s.remembered, s.learning, {"gwen-id": 31}])
	s2.is_host = false
	s2.spots = s.spots
	s2.memory_progress(s.remembered["gwen-id"], s.learning["gwen-id"], 31)
	assert_eq(s2.my_solved(), 31)
	for key: String in s.spots.keys().slice(0, 20):
		var a := s._round_for("gwen-id", key)
		var b := s2.my_round(key)
		assert_eq([a.id, a.step], [b.id, b.step], "host and guest ask the same")
	s2.free()
	# Someone who knows them all is asked for the stone's own, whole; nothing breaks.
	s.remembered["gwen-id"] = MemoryChallenge.all().map(func(c: MemoryChallenge) -> String: return c.id)
	var all_known := _answer(s, "gwen-id", KEY, now + 10000)
	assert_eq([all_known.correct, all_known.charm, all_known.more.step], [true, "", MemoryDrill.STEPS])
	_free(h)


func test_looking_or_many_slips_repeat_the_step() -> void:
	assert_true(MemoryDrill.moves_on(0, 3, 0, true), "reading is part of the first steps")
	assert_false(MemoryDrill.moves_on(2, 8, 0, true), "later on it is not")
	assert_true(MemoryDrill.moves_on(3, 12, 2, false), "a slip or two in a long one is fine")
	assert_false(MemoryDrill.moves_on(3, 12, 3, false))
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	h.c.inventories[2] = Inventory.new(h.c.registry)
	s.player_id_for = func(peer: int) -> String: return "gwen-id" if peer == 2 else ""
	h.body.global_position = s.spots[KEY].center
	var wrong: Dictionary = s.handle_answer(2, KEY, ["light", "x", "y"], 0)
	assert_eq([wrong.correct, wrong.more.wrong], [false, [1, 2]], "which ones to try again")
	var fixed := _answer(s, "gwen-id", KEY, 5000)
	assert_eq([fixed.correct, fixed.more.moved, fixed.more.step, fixed.charm != ""], [true, false, 0, true], "flowers and keepsake all the same")
	assert_eq(s.solved.get("gwen-id", 0), 0, "only a step on counts towards paint")
	assert_eq(s.learning["gwen-id"][-1].id, "john_1_5", "the others come before it is asked again")
	_free(h)


func test_the_panel_keeps_the_right_words_and_hides_the_verse_later() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	s.player_for = func(_id: int) -> Node3D: return h.body
	s.player_id_for = func(_peer: int) -> String: return "host-id"
	h.body.global_position = s.spots[KEY].center
	var long := MemoryChallenge.find("psalm_23_1_4")
	s.learning["host-id"] = [{"id": long.id, "step": MemoryDrill.STEPS - 1, "charm": true}]
	s.remembered["host-id"] = MemoryChallenge.all().map(func(c: MemoryChallenge) -> String: return c.id).filter(func(id: String) -> bool: return id != long.id)
	var panel := MemoryPanel.new()
	panel.setup(s)
	host.add_child(panel)
	var mode := Input.mouse_mode
	s.open_stone(KEY)
	var right := MemoryChallenge.answers_in(long.parts_at(MemoryDrill.STEPS - 1))
	assert_false(panel._text.text.contains("shepherd"), "nothing to read first")
	assert_eq(panel.recall_text().count(MemoryPanel.BLANK), right.size())
	for i in right.size():
		var offered := panel._words.get_children().map(func(b: Button) -> String: return b.text)
		assert_true(offered.has(right[i]) and offered.size() <= MemoryPanel.AT_ONCE + 5, "gap %d: %s" % [i, offered])
		if i == 8:  # (one step back over the edge of a group, and on again)
			panel.undo()
			assert_true(panel._words.get_children().any(func(b: Button) -> bool: return b.text == right[7]))
			panel.pick(right[7])
		panel.pick(right[i] if i != 3 else "sheep")
	assert_eq(panel.recall_text().count(MemoryPanel.BLANK), 1, "only the wrong one is open again")
	s._last_try.clear()
	panel.pick(right[3])
	assert_true(s.has_remembered("host-id", long.id), "one slip in a long one: known")
	assert_eq(panel._text.text, long.full_text())
	assert_true(panel._hint.text.contains(Strings.t("ui.memory.mastered")))
	panel.set_open(false)
	panel.free()
	Input.mouse_mode = mode
	_free(h)


func test_its_own_charm_the_first_time_only_and_kept_after_saving() -> void:
	var h := _host(Vector3.ZERO)
	var s: MemorySync = h.s
	var reg: ItemRegistry = h.c.registry
	var bag := Inventory.new(reg)
	h.c.inventories[2] = bag
	s.player_id_for = func(peer: int) -> String: return "gwen-id" if peer == 2 else ""
	h.body.global_position = s.spots[KEY].center
	var now := 0
	for id: String in ["john_1_5", "isaiah_40_31"] + MemoryChallenge.all().filter(func(c: MemoryChallenge) -> bool: return c.level > 1 and c.charm == "").map(func(c: MemoryChallenge) -> String: return c.id).slice(0, 4):
		var c := MemoryChallenge.find(id)
		var had := bag.count(c.charm_item())
		# (She knows all the others, so this is the only one she is asked for.)
		s.remembered["gwen-id"] = MemoryChallenge.all().map(func(o: MemoryChallenge) -> String: return o.id).filter(func(o: String) -> bool: return o != id)
		s.learning["gwen-id"] = []
		now += 5000
		assert_eq(s.handle_answer(2, KEY, ["x"], now).charm, "", "no charm for wrong words")
		now += 5000
		assert_eq(_answer(s, "gwen-id", KEY, now).charm, c.charm_item())
		assert_eq(bag.count(c.charm_item()), had + 1)
		now += 5000
		var again := _answer(s, "gwen-id", KEY, now)
		assert_eq([again.correct, again.charm], [true, MemoryChallenge.LEVEL_CHARMS[c.level]], "a further step brings its level's charm")
	assert_eq(MemoryChallenge.find("isaiah_40_31").charm_item(), "updraft_charm", "\"wings like eagles\"")
	assert_true(bag.count("updraft_charm") == 1)
	# Its stone starts it for someone new, whatever its level.
	assert_eq(MemoryDrill.round_at([], [], "isaiah_40_31").id, "isaiah_40_31")
	var s2 := MemorySync.new()
	s2.load_saved({"x": {"known": ["not_a_verse", 3, "john_1_5", "john_1_5"], "learning": "odd"}, 5: {"known": []}, "y": "nope", "z": ["john_1_5"]})
	assert_eq([s2.remembered, s2.learning, s2.solved], [{"x": ["john_1_5"]}, {"x": []}, {"x": 1}], "unknown and malformed entries are dropped")
	s2.free()
	# A full bag: it can be practised, but it is done only once there is room for its keepsake.
	var full := Inventory.new(reg)
	for i in full.slot_count():
		full.add("planks", 64)
	h.c.inventories[2] = full
	s.player_id_for = func(_peer: int) -> String: return "ben-id"
	s.learning["ben-id"] = [{"id": "john_1_5", "step": MemoryDrill.STEPS - 1, "charm": false}]
	var held := _answer(s, "ben-id", KEY, now + 20000)
	assert_eq([held.correct, held.charm, held.more.moved, s.has_remembered("ben-id", "john_1_5")], [true, "", false, false])
	h.c.inventories[2] = bag
	s.learning["ben-id"] = [{"id": "john_1_5", "step": MemoryDrill.STEPS - 1, "charm": false}]
	assert_true(_answer(s, "ben-id", KEY, now + 40000).charm != "" and s.has_remembered("ben-id", "john_1_5"))
	_free(h)


func test_verses_remembered_before_stay_remembered() -> void:
	var r := WorldSave.migrate({"format_version": 19, "world": {}, "pets": [], "memory": {"gwen-id": ["john_1_5", "john_3_16"], "odd": 4}})
	assert_true(r.ok)
	var s := MemorySync.new()
	s.load_saved(r.envelope.memory)
	assert_eq(s.remembered, {"gwen-id": ["john_1_5", "john_3_16"]})
	s.free()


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
