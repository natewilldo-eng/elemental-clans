extends "res://tests/base_test.gd"
## S4-0: the frame counter and /fps.


func test_summary_of_frames() -> void:
	var times: Array[float] = [0.02, 0.02, 0.05, 0.01]
	var s := FrameCounter.summarize(times)
	assert_near(s.avg_fps, 4.0 / 0.10, 0.001, "average over the sample")
	assert_near(s.low_fps, 20.0, 0.001, "the slowest frame as fps")
	assert_near(s.worst_ms, 50.0, 0.001)
	var empty: Array[float] = []
	assert_eq(FrameCounter.summarize(empty).avg_fps, 0.0, "no frames: zeros, no division by zero")


func test_keeps_only_the_last_few_seconds() -> void:
	var fc := FrameCounter.new()
	host.add_child(fc)
	fc.set_process(false)
	for i in 600:
		fc.add_frame(1.0 / 60.0)
	var total := 0.0
	for t in fc.frame_times:
		total += t
	assert_true(total <= FrameCounter.SAMPLE_SECONDS + 0.02 and total >= FrameCounter.SAMPLE_SECONDS - 0.02,
		"about SAMPLE_SECONDS kept, got %s" % total)
	fc.add_frame(0.0)
	fc.add_frame(-1.0)
	assert_near(FrameCounter.summarize(fc.frame_times).avg_fps, 60.0, 0.5, "zero and negative frames are ignored")
	fc.free()


func test_the_line_reads_every_number() -> void:
	var text := FrameCounter.line({"fps": 59.6, "draw_calls": 412, "objects": 900, "waiting": 3},
		{"avg_fps": 58.2, "low_fps": 31.0, "worst_ms": 32.26})
	for part in ["60 fps now", "58 average", "31 slowest", "32.3 ms", "412 draw calls", "900 objects drawn", "3 still building"]:
		assert_true(part in text, "%s in: %s" % [part, text])


func test_f3_shows_and_hides_and_fps_command_answers() -> void:
	var fc := FrameCounter.new()
	host.add_child(fc)
	assert_false(fc.showing(), "hidden at first")
	var ev := InputEventKey.new()
	ev.keycode = KEY_F3
	ev.pressed = true
	fc._input(ev)
	assert_true(fc.showing(), "F3 shows it")
	fc._input(ev)
	assert_false(fc.showing(), "F3 again hides it")
	var console := DebugConsole.new()
	host.add_child(console)
	console.add_command("fps", fc.report)
	assert_true("fps now" in console.run("/fps"), "/fps reports")
	console.free()
	fc.free()


func test_it_shows_where_you_are() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var text := FrameCounter.place_text({"pos": Vector3(-0.5, 31.05, 12.9), "forward": Vector3(1, 0, 0), "seed": 12345})
	assert_eq(text, "X -1   Y 31   Z 12\nFacing east\nSunlit Meadows", "the block your feet are in, west of 0 too")
	for b: String in FrameCounter.BIOME_KEYS:
		assert_true(Strings.has(FrameCounter.BIOME_KEYS[b]), b)
	assert_eq(FrameCounter.place_text({}), "", "no player yet")
