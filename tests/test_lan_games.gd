extends "res://tests/base_test.gd"
## S5-25: finding games on the home network, and settings inside a world.

const FILE := "user://test_lan_settings.cfg"


func _answer(d: Variant) -> PackedByteArray:
	return JSON.stringify(d).to_utf8_buffer()


func test_only_home_addresses_are_asked_and_heard() -> void:
	for a: String in ["127.0.0.1", "192.168.1.7", "10.2.3.4", "172.16.0.9", "169.254.8.1"]:
		assert_true(LanGames.is_home_address(a), a)
	for a: String in ["8.8.8.8", "172.32.0.1", "192.169.1.1", "", "::1", "fe80::1"]:
		assert_false(LanGames.is_home_address(a), a)
	assert_eq(LanGames.ask_addresses(PackedStringArray(["127.0.0.1", "192.168.1.7", "8.8.8.8", "10.0.0.2", "192.168.1.9"])),
		PackedStringArray(["127.0.0.1", "255.255.255.255", "192.168.1.255", "10.0.0.255"]))


func test_the_list_takes_only_real_answers_and_forgets_games_that_end() -> void:
	var l := LanGames.new()
	var good := {"haven": 1, "id": "a1", "name": "Nora\n", "players": 2, "max": 9, "port": 7777, "protocol": 40}
	assert_true(l.take_answer(_answer(good), "192.168.1.7"))
	assert_eq(l.games["192.168.1.7:7777"].name, "Nora")
	assert_false(l.take_answer(_answer(good), "192.168.1.7"), "nothing new")
	assert_false(l.take_answer(_answer(good), "192.168.137.1"), "the same game by another way")
	assert_eq(l.games.size(), 1)
	for bad: Variant in ["x", {}, {"haven": 1}, {"haven": 1, "name": 4, "port": 7777}, {"haven": 1, "name": "A", "port": 0}, {"haven": 1, "name": "A", "port": 99999}]:
		assert_false(l.take_answer(_answer(bad), "192.168.1.8"), str(bad))
	var far := good.duplicate()
	far.id = "b2"
	assert_false(l.take_answer(_answer(far), "8.8.8.8"), "only from home")
	far.name = "x".repeat(900)
	assert_false(l.take_answer(_answer(far), "192.168.1.9"), "too long")
	good.players = 0
	assert_true(l.take_answer(_answer(good), "192.168.1.7"))
	assert_eq(l.games["192.168.1.7:7777"].players, 0, "a world a parent keeps open, with nobody in it yet")
	assert_false(l.age(3.0))
	assert_true(l.age(3.0), "gone")
	assert_true(l.games.is_empty())
	l.free()


func test_a_menu_finds_a_host_for_real() -> void:
	var h := LanGames.new()
	h.about = func() -> Dictionary: return {"id": "real", "name": "Bo", "players": 1, "max": 9, "port": 7790, "protocol": 40}
	host.add_child(h)
	if not h.is_processing():  # (other tests running beside this one have every port)
		h.free()
		skip("no free port")
		return
	var menu := LanGames.new()
	host.add_child(menu)
	for i in 240:
		if menu.games.values().any(func(g: Dictionary) -> bool: return g.id == "real"):
			break
		await host.get_tree().process_frame
	var mine := menu.games.values().filter(func(g: Dictionary) -> bool: return g.id == "real")
	assert_eq(mine.size(), 1, "found, once")
	if not mine.is_empty():
		assert_eq([mine[0].name, mine[0].port, mine[0].players], ["Bo", 7790, 1])
	menu.free()
	h.free()


func test_settings_in_a_world_say_what_changed() -> void:
	var before := GameSettings.path
	GameSettings.path = FILE
	var w := SettingsWindow.new()
	host.add_child(w)
	var keys: Array = []
	w.changed.connect(func(key: String) -> void: keys.append(key))
	var stop := {"on": true}
	w.blocked = func() -> bool: return stop.on
	w.set_open(true)
	assert_false(w.is_open(), "not over the break screen")
	stop.on = false
	w.set_open(true)
	(w.panel.find_child("MusicVolume", true, false) as HSlider).value = 20.0
	(w.panel.find_child("FieldOfView", true, false) as HSlider).value = 95.0
	(w.panel.find_child("MemoryStones", true, false) as CheckBox).button_pressed = false
	assert_eq(keys, [GameSettings.MUSIC_VOLUME, GameSettings.FIELD_OF_VIEW, GameSettings.SHOW_MEMORY_STONES])
	assert_near(GameSettings.get_float(GameSettings.MUSIC_VOLUME), 0.2, 0.001)
	assert_false(GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES))
	var left: Array = []
	w.leave_pressed.connect(func() -> void: left.append(1))
	(w.panel.find_child("Leave", true, false) as Button).pressed.emit()
	assert_eq(left.size(), 1)
	(w.panel.find_child("Done", true, false) as Button).pressed.emit()
	assert_false(w.is_open())
	w.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	GameSettings.path = before
