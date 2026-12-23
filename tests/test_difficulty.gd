extends "res://tests/base_test.gd"
## S6-22: how hard the dangers of a world are.


func test_normal_is_as_it_was_and_the_others_go_in_order() -> void:
	assert_eq(Difficulty.fall_points("normal", 4), 4)
	assert_eq(Difficulty.mist_seconds("normal"), DarkMist.HURT_SECONDS)
	assert_eq(Difficulty.refill("normal"), 1.0)
	assert_true(Difficulty.wisps("normal").is_empty())
	assert_true(Difficulty.mist_seconds("gentle") > DarkMist.HURT_SECONDS and Difficulty.mist_seconds("bold") < DarkMist.HURT_SECONDS)
	assert_true(Difficulty.refill("gentle") > 1.0 and Difficulty.refill("bold") < 1.0)
	for points in range(1, Hearts.FALL_MAX_POINTS + 1):
		var g := Difficulty.fall_points("gentle", points)
		var b := Difficulty.fall_points("bold", points)
		assert_true(g >= 1 and g <= points and b >= points and b < Hearts.MAX, "no fall from full hearts knocks anyone out")
	assert_eq(Difficulty.fall_points("bold", 0), 0, "a soft landing is soft")
	var rules := ShadowRules.load_file()
	for level: String in Difficulty.LEVELS:
		assert_true(Strings.has("difficulty." + level))
		for key: String in Difficulty.wisps(level):
			assert_true(rules.d.has(key), key)
	assert_eq(Difficulty.clean("nonsense"), "normal")


func _health() -> HealthSync:
	var h := HealthSync.new()
	h.players_info = func() -> Dictionary: return {}
	host.add_child(h)
	h.set_process(false)
	return h


func test_the_host_changes_it_and_it_is_saved() -> void:
	var h := _health()
	h.setup(1, false)
	h.join(1)
	assert_eq([h.level, h.peaceful], ["normal", false])
	h.set_level("nonsense")
	assert_eq(h.level, "normal")
	h.set_level("bold")
	var hard := h.handle_fall(1, 28.0)
	assert_eq(hard, Difficulty.fall_points("bold", Hearts.fall_points(28.0)))
	h.set_level("peaceful")
	assert_eq(h.handle_fall(1, 40.0), 0)
	h.set_level("gentle")
	assert_false(h.peaceful)
	var again := _health()
	assert_false(again.load_saved(JSON.parse_string(JSON.stringify(h.to_save()))))
	assert_eq(again.level, "gentle")
	again.setup(1, false)
	assert_eq(again.level, "gentle", "setting up keeps it")
	h.free()
	again.free()


func test_older_worlds() -> void:
	for peaceful: bool in [true, false]:
		var r := WorldSave.migrate({"format_version": 28, "health": {"peaceful": peaceful, "beds": {}}})
		assert_true(r.ok)
		assert_eq(r.envelope.health.level, "peaceful" if peaceful else "normal")


func test_gloomwisps_follow_it() -> void:
	var r := ShadowRules.load_file()
	var normal := r.num("per_player")
	r.over = Difficulty.wisps("bold")
	assert_true(r.num("per_player") > normal)
	r.over = Difficulty.wisps("normal")
	assert_eq(r.num("per_player"), normal)
