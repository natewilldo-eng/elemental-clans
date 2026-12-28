extends "res://tests/base_test.gd"
## S3-15: break time set by a parent: off by default, the PIN, the play timer, the break, the task
## and its one reward per approval, and the host handing the reward out.

const PATH := "user://test_parent.cfg"
const NOW := 1_800_000_000


func _timer(limit := 60, brk := 15, task := "") -> BreakTime:
	BreakTime.path = PATH
	var b := BreakTime.new()
	assert_eq(b.set_pin("2468", "", NOW), "")
	assert_eq(b.configure("2468", true, limit, brk, task, NOW), "")
	return b


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BreakTime.path = "user://parent.cfg"


func test_off_by_default_and_play_is_never_stopped() -> void:
	BreakTime.path = PATH
	_cleanup()
	BreakTime.path = PATH
	assert_false(FileAccess.file_exists(PATH), "no file left over")
	var b := BreakTime.load_saved()
	assert_false(b.enabled, "enabled %s pin %s" % [b.enabled, b.has_pin()])
	assert_false(b.has_pin())
	assert_eq(b.tick(100000.0, NOW), "play", "off: no limit at all")
	assert_eq(b.phase(NOW), "play")
	_cleanup()


func test_the_pin_is_checked_hashed_and_locks_after_too_many_tries() -> void:
	var b := _timer()
	assert_true(b.has_pin())
	assert_eq(b._pin_hash, BreakTime.hash_pin("2468", b._salt), "only a hash is kept")
	assert_true(b.check_pin("2468", NOW))
	assert_false(b.check_pin("1357", NOW))
	assert_eq(BreakTime.new().set_pin("12a4"), "pin_digits")
	assert_eq(BreakTime.new().set_pin("123"), "pin_digits", "too short")
	assert_eq(b.set_pin("9999", "0000", NOW), "wrong_pin", "changing it needs the old one")
	for i in BreakTime.MAX_WRONG:
		b.check_pin("0000", NOW)
	assert_false(b.check_pin("2468", NOW + 1), "locked: even the right PIN waits")
	assert_eq(b.locked_for(NOW + 1), BreakTime.LOCKOUT_SECONDS - 1)
	assert_true(b.check_pin("2468", NOW + BreakTime.LOCKOUT_SECONDS), "then it works again")
	assert_eq(b.configure("0000", false, 60, 15, "", NOW + 100), "wrong_pin", "settings need the PIN")
	assert_true(b.enabled)
	_cleanup()


func test_play_stops_for_a_break_at_the_limit_and_goes_on_after_it() -> void:
	var b := _timer(30, 10)
	assert_eq(b.tick(29 * 60.0, NOW), "play")
	assert_eq(b.tick(59.0, NOW), "play", "29:59")
	assert_eq(b.tick(2.0, NOW), "break", "30 minutes: a break")
	assert_eq(b.played, 0.0, "the count starts again")
	assert_eq(b.break_left(NOW + 60), 9 * 60)
	assert_eq(b.tick(500.0, NOW + 60), "break", "no play time adds up during a break")
	assert_eq(b.played, 0.0)
	assert_eq(b.tick(1.0, NOW + 600), "play", "the break is over")
	assert_eq(b.break_until, 0)
	# Or a parent ends it early.
	b.start_break(NOW + 1000)
	assert_false(b.end_break("1111", NOW + 1001))
	assert_eq(b.phase(NOW + 1001), "break")
	assert_true(b.end_break("2468", NOW + 1001))
	assert_eq(b.phase(NOW + 1001), "play")
	_cleanup()


func test_a_task_needs_the_parent_and_earns_one_reward_per_approval() -> void:
	var b := _timer(15, 5, "  Tidy your room  ")
	assert_eq(b.task, "Tidy your room", "trimmed")
	b.start_break(NOW)
	assert_true(b.task_waiting)
	assert_false(b.approve_task("2468", NOW + 10), "not during the break itself")
	assert_eq(b.phase(NOW + 301), "task", "after the break the task waits")
	assert_eq(b.tick(100.0, NOW + 301), "task", "no play until it is approved")
	assert_false(b.approve_task("1111", NOW + 302))
	assert_true(b.approve_task("2468", NOW + 303))
	assert_eq(b.rewards_waiting, 1)
	assert_false(b.approve_task("2468", NOW + 304), "once per approval")
	assert_eq(b.rewards_waiting, 1)
	assert_eq(b.phase(NOW + 304), "play")
	b.reward_given()
	assert_eq(b.rewards_waiting, 0)
	assert_eq(b.tasks_approved, 1)
	_cleanup()


func test_it_is_saved_on_this_computer_and_survives_a_restart() -> void:
	var b := _timer(45, 20, "Feed the fish")
	b.played = 600.0
	b.start_break(NOW)
	b.save()
	var again := BreakTime.load_saved()
	assert_true(again.enabled)
	assert_true(again.check_pin("2468", NOW))
	assert_eq(again.limit_minutes, 45)
	assert_eq(again.break_minutes, 20)
	assert_eq(again.task, "Feed the fish")
	assert_eq(again.phase(NOW + 5), "break", "quitting does not end a break")
	# Odd values are snapped to the choices; a file without a PIN is off.
	var cfg := ConfigFile.new()
	cfg.set_value(BreakTime.SECTION, "enabled", true)
	cfg.set_value(BreakTime.SECTION, "limit_minutes", 7)
	cfg.save(PATH)
	var odd := BreakTime.load_saved()
	assert_false(odd.enabled, "no PIN: off")
	assert_eq(odd.limit_minutes, 15)
	assert_eq(ParentPanel.minutes_text(90), "1 hour 30 minutes")
	assert_eq(BreakScreen.clock_text(725), "12:05")
	_cleanup()


func test_the_host_gives_the_reward_with_a_daily_cap() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(1, reg, Inventory.new(reg))
	host.add_child(c)
	var guest := Inventory.new(reg)
	c.inventories[2] = guest
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Gwen", "id": "guest-0000-0002"}
	var r := RewardSync.new()
	host.add_child(r)
	r.prizes = [{"item": RewardSync.ITEM, "count": 1, "weight": 1.0}]
	r.attach(c, 1)
	var day := ["2026-12-20"]
	r.today = func() -> String: return day[0]
	assert_true(reg.has_item(RewardSync.ITEM))
	assert_eq(reg.block_id(RewardSync.ITEM), BlockLibrary.SUNRISE_LANTERN)
	assert_eq(r.handle_reward(9), "not_joined")
	for i in RewardSync.MAX_PER_DAY:
		assert_eq(r.handle_reward(2), "")
	assert_eq(guest.count(RewardSync.ITEM), RewardSync.MAX_PER_DAY)
	assert_eq(r.handle_reward(2), "too_many")
	day[0] = "2026-12-21"
	assert_eq(r.handle_reward(2), "", "a new day")
	# A full pack: nothing is lost, it can be asked again.
	var full := Inventory.new(reg)
	for i in full.slot_count():
		full.add("stone", reg.max_stack("stone"))
	c.inventories[2] = full
	assert_eq(r.handle_reward(2), "no_space")
	# The guest asks over the network: the host answers.
	c.inventories[2] = guest
	var sent: Array = []
	r.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var got: Array = []
	var client := RewardSync.new()
	host.add_child(client)
	client.attach(c, 0)
	client.transport = r.transport
	client.reward_finished.connect(func(e: String) -> void: got.append(e))
	client.request_reward("lantern")
	assert_eq(sent, [[1, &"req_reward", ["lantern"]]])
	client.reward_result("")
	assert_eq(got, [""])
	mm.players.erase(2)
	client.free()
	r.free()
	c.free()


func test_the_break_screen_shows_holds_everything_and_resumes_with_the_pin() -> void:
	var b := _timer(15, 5, "Tidy your room")
	b.played = 15 * 60.0 - 1.0
	var saved := {"n": 0}
	var screen := BreakScreen.new()
	screen.setup(b, null, func() -> void: saved.n += 1)
	host.add_child(screen)
	var shown: Array = []
	screen.showing_changed.connect(func(on: bool) -> void: shown.append(on))
	assert_false(screen.is_showing())
	screen._process(2.0)
	assert_true(screen.is_showing(), "the limit: the break screen")
	assert_eq(saved.n, 1, "the world is saved")
	assert_eq(shown, [true])
	screen.pin_edit.text = "1111"
	screen.press()
	assert_true(screen.is_showing(), "a wrong PIN changes nothing")
	screen.pin_edit.text = "2468"
	screen.press()
	assert_true(screen.is_showing(), "the break is over: now the task")
	assert_eq(screen.phase, "task")
	screen.pin_edit.text = "2468"
	screen.press()
	assert_false(screen.is_showing(), "approved: play goes on")
	assert_eq(b.rewards_waiting, 1)
	assert_eq(shown, [true, false])
	screen.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cleanup()


func test_switching_breaks_off_in_the_settings_is_kept_at_once() -> void:
	var b := _timer(30, 10)
	b.start_break(NOW)
	b.save()
	var panel := ParentPanel.new()
	host.add_child(panel)
	assert_true(panel.timer.enabled)
	panel._pin = "2468"
	panel._show_settings()
	var boxes := panel.find_children("*", "CheckBox", true, false)
	(boxes[0] as CheckBox).button_pressed = false
	panel.free()  # closed with nothing else pressed
	var after := BreakTime.load_saved()
	assert_false(after.enabled, "off, and it stays off")
	assert_eq(after.phase(NOW + 1), "play", "a break already running is over too")
	assert_true(after.has_pin(), "the PIN still guards the settings")
	_cleanup()
