extends "res://tests/base_test.gd"
## S5-20: a parent keeps a world open without playing in it: no player of its own, and the screen that shows who
## is playing and, after the PIN, lets the parent approve tasks.

const PIN := "2468"
const PATH := "user://test_hosting.cfg"


func test_no_player_is_made_for_the_parent() -> void:
	var mm := host.get_node("/root/MultiplayerManager")
	for keeping: bool in [false, true]:
		mm.keeping = keeping
		var world := Node3D.new()
		var players := Node3D.new()
		players.name = "Players"
		world.add_child(players)
		var spawner := PlayerSpawner.new()
		spawner.world_seed = 12345
		spawner.spawn_path = NodePath("../Players")
		world.add_child(spawner)
		host.add_child(world)
		assert_eq(players.get_child_count(), 0 if keeping else 1)
		spawner.spawn_player(7)
		assert_true(players.has_node("7"), "guests get theirs")
		world.free()
	mm.leave()
	assert_false(mm.keeping, "leaving ends it")


func test_the_screen_shows_everyone_and_acts_only_after_the_pin() -> void:
	BreakTime.path = PATH
	var rules := BreakTime.new()
	var sync := _sync(rules)
	var screen := HostScreen.new()
	screen.setup(rules, sync, PackedStringArray(["192.168.1.20"]))
	host.add_child(screen)
	screen.set_process(false)
	assert_true(screen._nobody.visible and not screen._unlock.visible, "nobody yet, and no PIN chosen")
	assert_eq(screen._note.text, Strings.t("ui.keep.no_pin"))
	rules.set_pin(PIN)
	rules.configure(PIN, true, 30, 10, [{"text": "Dishes", "minutes": 15}])
	sync.handle_ready(7)
	screen.refresh()
	assert_eq(screen.times.get_child_count(), 1, "only the guest: nobody plays on this PC")
	assert_false(screen._nobody.visible)
	assert_eq(screen._note.text, "")
	assert_false(screen.waiting_task())
	(sync.clocks[7] as BreakTime).tick(30 * 60.0)
	(sync.clocks[7] as BreakTime).parent_end_break()
	assert_true(screen.waiting_task(), "a task waits: the window asks for attention")
	assert_false(screen.waiting_task(), "once")
	screen.refresh()
	assert_true(_text(screen).contains("Dishes"), _text(screen))
	assert_eq(_buttons(screen).size(), 0, "no buttons before the PIN")
	screen._pin.text = "1111"
	screen.toggle_lock()
	assert_eq(_buttons(screen).size(), 0)
	assert_eq(screen._note.text, Strings.t("ui.break.wrong_pin"))
	screen._pin.text = PIN
	screen.toggle_lock()
	assert_eq([_buttons(screen).size(), screen._pin.text, screen._pin.visible], [1, "", false])
	_buttons(screen)[0].pressed.emit()
	assert_eq((sync.clocks[7] as BreakTime).phase(), "play", "approved")
	assert_eq((sync.clocks[7] as BreakTime).rewards_waiting, 1)
	screen._process(HostScreen.LOCK_AFTER + 1.0)
	assert_eq(_buttons(screen).size(), 0, "locked again after a while")
	screen.free()
	sync.free()
	_cleanup()


func test_closing_the_world_asks_first_while_someone_plays() -> void:
	BreakTime.path = PATH
	var rules := BreakTime.new()
	var sync := _sync(rules)
	var screen := HostScreen.new()
	screen.setup(rules, sync, PackedStringArray())
	host.add_child(screen)
	screen.set_process(false)
	var left: Array = []
	screen.leave_pressed.connect(func() -> void: left.append(true))
	screen._leave.pressed.emit()
	assert_eq(left.size(), 1, "nobody there: at once")
	sync.handle_ready(7)
	screen._leave.pressed.emit()
	assert_eq(left.size(), 1)
	screen._process(9.0)
	assert_eq(screen._leave.text, Strings.t("ui.keep.leave"), "forgotten after a few seconds")
	screen._leave.pressed.emit()
	screen._leave.pressed.emit()
	assert_eq(left.size(), 2, "the second click")
	screen.free()
	sync.free()
	_cleanup()


func test_the_last_save_still_knows_who_was_who() -> void:
	BreakTime.path = PATH
	var rules := BreakTime.new()
	rules.set_pin(PIN)
	rules.configure(PIN, true, 30, 10, [])
	var here := {7: "guest-one"}
	var sync := _sync(rules)
	sync.player_id_for = func(peer: int) -> String: return here.get(peer, str(peer))
	sync.handle_ready(7)
	here.clear()  # (leaving a world forgets the players before the world closes)
	sync.save_all()
	assert_eq(rules.guests.keys(), ["guest-one"])
	sync.free()
	_cleanup()


func _sync(rules: BreakTime) -> ParentSync:
	var s := ParentSync.new()
	host.add_child(s)
	s.set_process(false)
	s.host_plays = false
	s.player_id_for = func(_peer: int) -> String: return "guest-one"
	s.transport = func(_peer: int, _method: StringName, _args: Array) -> void: pass
	s.attach(rules, null, 1)
	return s


func _buttons(screen: HostScreen) -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in screen.times.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion():
			out.append(b)
	return out


func _text(screen: HostScreen) -> String:
	return " ".join(screen.times.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BreakTime.path = "user://parent.cfg"
