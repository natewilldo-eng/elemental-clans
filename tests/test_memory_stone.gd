extends "res://tests/base_test.gd"

## S2-8: the memory stone by the watchtower. Optional: it can be used, ignored or hidden, wrong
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
	var c := MemoryChallenge.load_id("watchtower_stone")
	assert_true(c != null)
	var answers := c.answers()
	assert_true(answers.size() >= 2, "a few words to remember")
	assert_false(c.full_text().contains("["), "read without brackets")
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
	assert_eq(MemoryChallenge.from_dict({"id": "x", "title": "memory.watchtower.title", "phrase": "ui.memory.ready"}), null, "a phrase needs a blank")


func test_content_is_original_and_gentle() -> void:
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	var dir := MemoryChallenge.DIR
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var c := MemoryChallenge.from_dict(JsonUtil.read_file("%s/%s" % [dir, f]))
		assert_true(c != null, "%s loads" % f)
		var text := (FileAccess.get_file_as_string("%s/%s" % [dir, f]) + Strings.t(c.title_key) + c.full_text()).to_lower()
		for w in forbidden:
			assert_false(text.contains(w), "%s uses '%s'" % [f, w])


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
	s.answer_finished.connect(func(_k: String, e: String, ok: bool) -> void: results.append([e, ok]))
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
