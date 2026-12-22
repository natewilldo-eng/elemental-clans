extends "res://tests/base_test.gd"

## S5-28: PCs with basic graphics start on Low, and a crashed graphics driver ends the game properly.

var _path := ""


func _own_settings() -> void:
	_path = GameSettings.path
	GameSettings.path = "user://test_guard_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))


func _give_back() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = _path


func test_basic_built_in_graphics_start_on_low() -> void:
	for card: String in ["Intel(R) UHD Graphics 620", "Intel(R) Iris(R) Xe Graphics", "AMD Radeon(TM) Graphics",
			"AMD Radeon(TM) Vega 8 Graphics", "Microsoft Basic Render Driver"]:
		assert_eq(GraphicsQuality.level_for(card), GraphicsQuality.LOW, card)
	for card: String in ["Qualcomm(R) Adreno(TM) X1-85 GPU", "NVIDIA GeForce RTX 3060", "AMD Radeon RX 6600", "Intel(R) Arc(TM) A750 Graphics", ""]:
		assert_eq(GraphicsQuality.level_for(card), GraphicsQuality.DEFAULT, card)


func test_what_the_player_chose_stays() -> void:
	_own_settings()
	assert_eq(GraphicsQuality.current(), GraphicsQuality.level_for(RenderingServer.get_video_adapter_name()))
	GraphicsQuality.save(GraphicsQuality.HIGH)
	assert_eq(GraphicsQuality.current(), GraphicsQuality.HIGH)
	_give_back()


func test_a_lost_driver_ends_the_game_once_and_a_single_miss_does_not() -> void:
	_own_settings()
	var answers := [true, false, true, false, false, false]
	var said: Array = []
	var g := GraphicsGuard.new()
	g.probe = func() -> bool: return answers.pop_front()
	g.stop = func(message: String) -> void: said.append(message)
	assert_false(g.check() or g.check() or g.check() or g.check(), "one miss is not enough")
	assert_eq(said.size(), 0)
	assert_true(g.check())
	assert_eq(said, [Strings.t("graphics.lost")])
	assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW, "Low next time")
	assert_true(g.check())
	assert_eq(said.size(), 1, "said once")
	g.free()
	var again := GraphicsGuard.new()
	again.probe = func() -> bool: return false
	again.stop = func(message: String) -> void: said.append(message)
	again.check()
	again.check()
	assert_eq(said[-1], Strings.t("graphics.lost_on_low"), "already on Low: other advice")
	again.free()
	_give_back()


func test_without_graphics_there_is_nothing_to_lose() -> void:
	var g := GraphicsGuard.new()
	assert_false(g.check() or g.check() or g.check())
	g.free()
