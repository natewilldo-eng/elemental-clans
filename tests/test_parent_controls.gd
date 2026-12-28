extends "res://tests/base_test.gd"
## S5-18: the host's parent controls for everyone: the list of tasks and the time each earns, unlock codes,
## guests' clocks kept by the host, and prizes drawn at random.

const PATH := "user://test_parent_controls.cfg"
const NOW := 1_800_000_000


func _rules(tasks: Variant = []) -> BreakTime:
	BreakTime.path = PATH
	var b := BreakTime.new()
	b.set_pin("2468", "", NOW)
	assert_eq(b.configure("2468", true, 30, 10, tasks, NOW), "")
	return b


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BreakTime.path = "user://parent.cfg"


func test_tasks_come_up_in_order_and_each_earns_its_own_time() -> void:
	var b := _rules([{"text": "Make your bed", "minutes": 20}, {"text": "  "}, {"text": "Walk the dog", "minutes": 45}])
	assert_eq(b.tasks.size(), 2, "the empty one is left out")
	assert_eq(b.tick(30 * 60.0, NOW), "break")
	assert_eq(b.phase(NOW + 601), "task")
	assert_eq(b.task, "Make your bed")
	assert_eq(b.enter("2468", NOW + 602), "")
	assert_eq(b.play_left(), 20 * 60, "its own time")
	assert_eq(b.tick(19 * 60.0, NOW + 700), "play")
	assert_eq(b.tick(61.0, NOW + 701), "task", "time is up: straight to the next task")
	assert_eq(b.task, "Walk the dog")
	b.enter("2468", NOW + 702)
	assert_eq(b.play_left(), 45 * 60)
	assert_eq(b.tick(45 * 60.0, NOW + 800), "break", "after the last a new round starts, with a break")
	assert_eq(b.task, "Make your bed")
	assert_eq(b.rewards_waiting, 2)
	b.configure("2468", true, 30, 10, [], NOW + 801)  # the list is emptied: just the break is left
	assert_eq(b.phase(NOW + 2000), "play")
	_cleanup()


func test_unlock_codes_finish_their_task_once() -> void:
	var b := _rules()
	var codes := b.hash_codes("ab-12 cd, XYZ99; no")
	assert_eq(codes.size(), 2, "the short one is no code")
	b.configure("2468", true, 30, 10, [{"text": "Dishes", "minutes": 15, "codes": codes}, {"text": "Homework", "minutes": 30}], NOW)
	assert_false(FileAccess.file_exists(PATH) and FileAccess.get_file_as_string(PATH).contains("XYZ99"))
	b.start_break(NOW)
	assert_eq(b.enter("xyz99", NOW + 1), "wrong", "not during the break")
	assert_eq(b.enter("AB12CD", NOW + 700), "", "capitals, spaces and dashes do not matter")
	assert_eq(b.play_left(), 15 * 60)
	b.tick(15 * 60.0, NOW + 800)
	assert_eq(b.task, "Homework")
	assert_eq(b.enter("xyz99", NOW + 801), "wrong", "a code belongs to its own task")
	b.enter("2468", NOW + 802)
	b.start_break(NOW + 900)
	assert_eq(b.task, "Dishes")
	assert_eq(b.enter("ab12cd", NOW + 1600), "wrong", "each works once")
	b.configure("2468", true, 30, 10, [{"text": "Dishes", "minutes": 15, "codes": codes}], NOW + 1601)
	assert_eq((b.tasks[0].codes as Array).size(), 1, "an old settings window cannot bring it back")
	assert_eq(b.enter("xyz99", NOW + 1602), "")
	b.configure("2468", true, 30, 10, [{"text": "Dishes", "codes": b.hash_codes("ab12cd")}], NOW + 1603)
	assert_eq((b.tasks[0].codes as Array).size(), 1, "typed in again by the parent, it works again")
	_cleanup()


func test_guessing_locks() -> void:
	var b := _rules([{"text": "Dishes", "codes": []}])
	b.start_break(NOW)
	for i in BreakTime.MAX_WRONG - 1:
		assert_eq(b.enter("guess%d" % i, NOW + 700), "wrong")
	assert_eq(b.enter("guess", NOW + 700), "locked")
	assert_eq(b.enter("2468", NOW + 701), "locked", "even the right one")
	assert_eq(b.enter("2468", NOW + 700 + BreakTime.LOCKOUT_SECONDS), "")
	_cleanup()


func test_it_is_all_saved_and_the_old_single_task_is_kept() -> void:
	var b := _rules([{"text": "Dishes", "minutes": 15}, {"text": "Homework", "minutes": 30}])
	b.start_break(NOW)
	b.enter("2468", NOW + 1)
	b.enter("2468", NOW + 2)
	b.give_minutes(10)
	b.give_minutes(10)
	b.save()
	var again := BreakTime.load_saved()
	assert_eq([again.tasks, again.task, again.play_left()], [b.tasks, "Homework", 35 * 60])
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.erase_section_key(BreakTime.SECTION, "tasks")
	cfg.set_value(BreakTime.SECTION, "task", "Feed the fish")
	cfg.save(PATH)
	assert_eq(BreakTime.load_saved().tasks, [{"for": [], "text": "Feed the fish", "minutes": 0, "codes": [], "prize": ""}])
	_cleanup()


func _pair(rules: BreakTime, rewards: RewardSync = null) -> Array:
	var h := ParentSync.new()
	var g := ParentSync.new()
	host.add_child(h)
	host.add_child(g)
	for s: ParentSync in [h, g]:
		s.set_process(false)
	h.player_id_for = func(_peer: int) -> String: return "guest-one"
	var sent: Array = []
	h.transport = func(_peer: int, method: StringName, args: Array) -> void:
		sent.append([method, args])
		g.callv(method, args)
	g.transport = func(_peer: int, method: StringName, args: Array) -> void:
		sent.append([method, args])
		if method == &"req_parent_state":
			h.handle_ready(7)
		elif method == &"req_break_entry":
			h.handle_entry(7, args[0], args[1])
	h.attach(rules, rewards, 1)
	g.attach(null, null, 0)
	return [h, g, sent]


func test_a_guest_follows_the_hosts_settings() -> void:
	var rules := _rules()
	rules.configure("2468", true, 30, 10, [{"text": "Dishes", "minutes": 15, "codes": rules.hash_codes("SOAP")}, {"text": "Homework", "minutes": 20}], NOW)
	var p := _pair(rules)
	var h: ParentSync = p[0]
	var g: ParentSync = p[1]
	assert_true(g.governs())
	assert_eq(g.state.phase, "play")
	h.tick(30 * 60.0)
	assert_eq(g.state.phase, "break")
	assert_true(g.break_left() > 9 * 60)
	assert_eq(rules.phase(), "play", "the host's own player has their own clock")
	g.submit("1111", "")
	assert_eq(g.state.phase, "break", "a wrong PIN")
	g.submit("2468", "")
	assert_eq(g.state.phase, "task", "the PIN on the guest's PC ends the break")
	assert_eq([g.state.task, g.state.number, g.state.total, g.state.codes], ["Dishes", 1, 2, true])
	g.submit("", "soap")
	assert_eq(g.state.phase, "play", "an unlock code")
	h.tick(15 * 60.0)
	assert_eq([g.state.phase, g.state.task], ["task", "Homework"])
	(h.clocks[7] as BreakTime).finish_task()  # approved on the host's PC
	h.refresh()
	assert_eq(g.state.phase, "play")
	assert_false(str(p[2]).contains("2468") or str(p[2]).contains("soap"), "neither the PIN nor a code is ever sent")
	# Leaving and coming back changes nothing.
	h.tick(5 * 60.0)
	h.forget(7)
	var back := BreakTime.for_guest(BreakTime.load_saved(), "guest-one")
	assert_eq(back.play_left(), 15 * 60)
	# Switched off: the guest is free, and keeps their own PC's settings.
	g._send(1, &"req_parent_state", [])
	rules.configure("2468", false, 30, 10, rules.tasks)
	h.refresh()
	assert_false(g.governs())
	h.free()
	g.free()
	_cleanup()


func test_a_task_can_be_for_some_players_only() -> void:
	var b := _rules([{"text": "Dishes", "minutes": 15, "for": ["guest-one"]}, {"text": "Everyone tidies"}, {"text": "Walk the dog", "minutes": 20, "for": ["me", "me", 5, ""]},
		{"text": "Homework", "minutes": 45, "for": ["guest-one", "me"]}])
	assert_eq(b.tasks.map(func(t: Dictionary) -> Array: return t.for), [["guest-one"], [], ["me"], ["guest-one", "me"]])
	b.player = "me"
	var texts := func(c: BreakTime) -> Array: return c.mine.map(func(t: Dictionary) -> String: return t.text)
	assert_eq(texts.call(b), ["Everyone tidies", "Walk the dog", "Homework"])
	assert_eq(texts.call(BreakTime.for_guest(b, "guest-one")), ["Dishes", "Everyone tidies", "Homework"])
	assert_eq(texts.call(BreakTime.for_guest(b, "guest-two")), ["Everyone tidies"])
	# Each goes through their own list, with the time their own task earns.
	b.start_break(NOW)
	b.finish_task()
	b.task_waiting = true
	assert_eq(b.task, "Walk the dog")
	b.finish_task()
	assert_eq([b.allowed, b.task], [20, "Homework"])
	# Nothing for somebody: only the break.
	b.configure("2468", true, 30, 10, [{"text": "Dishes", "for": ["guest-one"]}], NOW)
	assert_eq([b.task, b.task_next], ["", 0])
	b.start_break(NOW)
	assert_eq([b.phase(NOW + 5), b.phase(NOW + 601)], ["break", "play"])
	# A code for somebody else's task is no use.
	b.configure("2468", true, 30, 10, [{"text": "Dishes", "codes": b.hash_codes("SOAP"), "for": ["guest-one"]}, {"text": "Sweep"}], NOW)
	b.start_break(NOW)
	assert_eq(b.enter("soap", NOW + 601), "wrong")
	# Saved, with the names to choose from.
	assert_true(b.note_person("guest-one", "Ellie"))
	assert_false(b.note_person("guest-one", "Ellie"))
	b.note_person("guest-two", "Sam")
	b.forget_person("guest-one")  # (kept: a task is for them)
	b.forget_person("guest-two")
	b.save()
	var back := BreakTime.load_saved("me")
	assert_eq([texts.call(back), back.tasks[0].for, back.people], [["Sweep"], ["guest-one"], {"guest-one": "Ellie"}])
	_cleanup()


func test_the_parent_ticks_who_a_task_is_for() -> void:
	var rules := _rules([{"text": "Dishes", "minutes": 15}])
	rules.player = "me"
	var p := _pair(rules)
	var h: ParentSync = p[0]
	var g: ParentSync = p[1]
	assert_eq(rules.people.keys(), ["guest-one"], "whoever joins can be chosen")
	rules.people["guest-one"] = "Ellie"
	var panel := ParentPanel.new()
	panel.timer = rules
	panel.sync = h
	host.add_child(panel)
	panel._pin = "2468"
	panel._show_settings()
	var c: Dictionary = panel._tasks.get_child(0).get_meta(&"task")
	var button: MenuButton = c.who
	assert_eq(button.text, Strings.t("ui.parent.for_all"))
	assert_eq(button.get_popup().item_count, 3, "everyone, this PC, Ellie")
	button.get_popup().index_pressed.emit(1)
	assert_eq(rules.tasks[0].for, ["me"])
	h.tick(30 * 60.0)
	g.submit("2468", "")
	assert_eq(g.state.phase, "play", "nothing to do for the guest")
	button.get_popup().index_pressed.emit(2)
	button.get_popup().index_pressed.emit(1)
	assert_eq(rules.tasks[0].for, ["guest-one"])
	assert_eq(button.text, Strings.t("ui.parent.for_some", {"names": "Ellie"}))
	h.tick(30 * 60.0)
	g.submit("2468", "")
	assert_eq([g.state.phase, g.state.task, g.state.total], ["task", "Dishes", 1])
	button.get_popup().index_pressed.emit(0)
	assert_eq([rules.tasks[0].for, button.text], [[], Strings.t("ui.parent.for_all")])
	for n: Node in [panel, h, g]:
		n.free()
	_cleanup()


func test_what_was_overheard_cannot_be_played_back() -> void:
	var p := _pair(_rules())
	var h: ParentSync = p[0]
	var g: ParentSync = p[1]
	h.tick(30 * 60.0)
	g.submit("2468", "")
	assert_eq(g.state.phase, "play")
	var heard: Array = (p[2] as Array).filter(func(m: Array) -> bool: return m[0] == &"req_break_entry")[0][1]
	h.tick(30 * 60.0)
	assert_eq(g.state.phase, "break")
	assert_eq(h.handle_entry(7, heard[0], heard[1]), "wrong")
	assert_eq(h.handle_entry(7, 5, null), "wrong")
	assert_eq(h.handle_entry(99, "x", "y"), "wrong", "nobody it knows")
	h.free()
	g.free()
	_cleanup()


func test_prizes_are_drawn_by_the_host_and_wait_for_room() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(1, reg, Inventory.new(reg))
	host.add_child(c)
	var guest := Inventory.new(reg)
	c.inventories[7] = guest
	var r := RewardSync.new()
	host.add_child(r)
	r.player_id_for = func(peer: int) -> String: return "guest-%d" % peer
	r.attach(c, 1)
	r.rng.seed = 5
	assert_true(r.prizes.size() >= 8, "every prize in data/prizes.json is a real item")
	assert_eq(r.prizes.size(), (JsonUtil.read_file(RewardSync.PRIZES_PATH).prizes as Array).size())
	var kinds := {}
	for i in 600:
		kinds[r.draw().item] = true
	assert_eq(kinds.size(), r.prizes.size(), "each can come up")
	assert_eq(RewardSync.read_prizes({"prizes": [{"item": "moon_rock"}, 5]}, reg)[0].item, RewardSync.ITEM)
	var p := _pair(_rules([{"text": "Dishes", "minutes": 15}]), r)
	var h: ParentSync = p[0]
	var got: Array = []
	(p[1] as ParentSync).prize_given.connect(func(error: String, item: String, count: int) -> void: got.append([error, item, count]))
	for i in guest.slot_count():
		guest.add("stone", reg.max_stack("stone"))
	(h.clocks[7] as BreakTime).rewards_waiting = 1
	h.tick(0.1)
	assert_eq(got, [["no_space", "", 0]])
	var waiting: Dictionary = r._drawn["guest-7"]
	guest.remove("stone", reg.max_stack("stone"))
	h.tick(ParentSync.REWARD_RETRY + 1.0)
	assert_eq(got[-1], ["", waiting.item, waiting.count], "the same prize, once there is room")
	assert_eq(guest.count(waiting.item), waiting.count)
	assert_eq((h.clocks[7] as BreakTime).rewards_waiting, 0)
	for n: Node in [h, p[1], r, c]:
		n.free()
	_cleanup()


func test_the_panel_keeps_the_list_and_shows_who_is_playing() -> void:
	var rules := _rules([{"text": "Dishes", "minutes": 15}])
	var p := _pair(rules)
	var h: ParentSync = p[0]
	h.tick(30 * 60.0)
	var panel := ParentPanel.new()
	panel.timer = rules
	panel.sync = h
	host.add_child(panel)
	panel._pin = "2468"
	panel._show_settings()
	assert_eq(panel._players.get_child_count(), 2, "this PC and the guest")
	var c := panel.add_task_row({})
	(c.prize as OptionButton).selected = 2  # (S18-8: the first thing to wear; 1 is a heading)
	(c.text as LineEdit).text = "Homework"
	(c.typed as LineEdit).text = "A1B2, C3D4"
	(c.typed as LineEdit).text_submitted.emit("")
	assert_eq(rules.tasks.size(), 2)
	assert_eq([rules.tasks[1].text, rules.tasks[1].minutes, (rules.tasks[1].codes as Array).size()], ["Homework", 15, 2])
	assert_eq((c.typed as LineEdit).text, "", "only a count is shown from now on")
	var row := panel._players.get_child(1)
	(row.get_child(1) as Button).pressed.emit()
	assert_eq((p[1] as ParentSync).state.phase, "task", "the break ended from the list")
	((panel._players.get_child(1)).get_child(1) as Button).pressed.emit()
	assert_eq((p[1] as ParentSync).state.phase, "play", "and the task approved")
	for n: Node in [panel, h, p[1]]:
		n.free()
	_cleanup()


func test_a_guests_break_screen_shows_what_the_host_says() -> void:
	var rules := _rules()
	rules.configure("2468", true, 30, 10, [{"text": "Dishes", "minutes": 15, "codes": rules.hash_codes("SOAP")}], NOW)
	var p := _pair(rules)
	var h: ParentSync = p[0]
	var screen := BreakScreen.new()
	screen.remote = p[1]
	screen.setup(BreakTime.new(), null)
	host.add_child(screen)
	assert_false(screen.is_showing())
	h.tick(30 * 60.0)
	assert_true(screen.is_showing())
	assert_false(screen.code_edit.visible, "a break has no code")
	screen.pin_edit.text = "2468"
	screen.press()
	assert_eq(screen.phase, "task")
	assert_true(screen.code_edit.visible)
	screen.code_edit.text = "bubbles"
	screen.press()
	assert_true(screen.is_showing() and screen._note.text != "", "wrong")
	screen.code_edit.text = "soap"
	screen.press()
	assert_false(screen.is_showing())
	for n: Node in [screen, h, p[1]]:
		n.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cleanup()


func test_everyone_takes_the_break_together() -> void:
	var rules := _rules("Feed the cat")
	var now := 1000
	var sync := ParentSync.new()
	host.add_child(sync)
	sync.set_process(false)
	sync.player_id_for = func(peer: int) -> String: return "guest-%d" % peer
	var told := {}
	sync.transport = func(peer: int, method: StringName, args: Array) -> void:
		if method == &"parent_state":
			told[peer] = args[0]
	sync.attach(rules, null, 1)
	for peer in [2, 3, 4]:
		sync.handle_ready(peer)
	(sync.clocks[3] as BreakTime).allowed = 30  # playing on time earned with a task
	(sync.clocks[4] as BreakTime).give_minutes(10)  # a parent gave this one more
	rules.played = rules.limit_minutes * 60.0 - 1.0  # the host has played long, the guests have just come in
	sync.tick(0.5, now)
	assert_eq(told[2].phase, "play")
	assert_eq(rules.tick(2.0, now), "break")
	sync.tick(0.5, now)
	assert_eq([told[2].phase, told[2].left], ["break", rules.break_left(now)], "for as long as the host's")
	assert_eq([told[3].phase, told[4].phase], ["play", "play"], "time in hand is kept")
	# A parent lets one guest go on: they are not sent back into the same break.
	(sync.clocks[2] as BreakTime).parent_end_break()
	(sync.clocks[2] as BreakTime).finish_task()
	(sync.clocks[2] as BreakTime).allowed = 0
	sync.tick(0.5, now + 5)
	assert_eq(told[2].phase, "play")
	# Opening the world again during the host's own old break sends nobody on one.
	sync.clocks.clear()
	sync.attach(rules, null, 1)
	sync.handle_ready(5)
	sync.tick(0.5, now + 10)
	assert_eq(sync.clocks[5].phase(now + 10), "play")
	# A parent who only keeps the world open has no break of their own to share.
	sync.host_plays = false
	sync._shared_break = 0
	sync.tick(0.5, now + 11)
	assert_eq(sync.clocks[5].phase(now + 11), "play")
	sync.clocks.clear()
	sync.free()
	_cleanup()
