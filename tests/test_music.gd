extends "res://tests/base_test.gd"
## S5-22: Haven's own music: the pieces, choosing them at random, the quiet between and the volume.

const FILE := "user://test_music.cfg"


func test_every_piece_is_made_and_fits_its_notes() -> void:
	for id in MusicPlayer.pieces():
		var notes := MusicMaker.compose(id)
		assert_eq(notes, MusicMaker.compose(id), id + ": the same tune every time")
		assert_true(notes.size() > 150)
		for n: Array in notes:
			if n[1] < 28 or n[1] > 91 or n[2] <= 0.0 or n[3] <= 0.0 or n[3] > 0.7:
				assert_true(false, "%s: odd note %s" % [id, n])
				break
		var sound := load(MusicPlayer.DIR + id + ".res") as AudioStreamWAV
		assert_true(sound != null, id + " has been rendered (tools/make_music.gd)")
		if sound != null:
			assert_near(sound.get_length(), MusicMaker.seconds(id), 0.2, id + ": rendered from these notes")
			assert_true(sound.get_length() > 60.0 and sound.get_length() < 240.0)


func test_the_notes_sound_together() -> void:
	# Long notes struck on a bar's first beat belong to its chord: no wrong notes.
	for id: String in MusicMaker.PIECES:
		var p: Dictionary = MusicMaker.PIECES[id]
		for half: String in ["a", "b"]:
			var rng := RandomNumberGenerator.new()
			var bars := MusicMaker._tune(p, p[half], rng)
			for i in bars.size():
				var chord: Array = MusicMaker._chord(p, p[half][i]).map(func(n: int) -> int: return n % 12)
				assert_true(int(bars[i][0][1]) % 12 in chord, "%s %s bar %d" % [id, half, i + 1])


func test_all_pieces_come_before_any_comes_again() -> void:
	var m := MusicPlayer.new()
	var last := ""
	for round_i in 5:
		var seen := {}
		for i in MusicPlayer.pieces().size():
			var id := m.pick()
			assert_true(id != last, "never the same twice running")
			last = id
			seen[id] = true
		assert_eq(seen.size(), MusicPlayer.pieces().size())
	m._player.free()
	m.free()


func test_quiet_then_a_piece_and_off_means_off() -> void:
	var before := GameSettings.path
	GameSettings.path = FILE
	var m := MusicPlayer.new()
	host.add_child(m)
	m.set_process(false)
	assert_true(m.quiet >= MusicPlayer.FIRST_GAP.x and m.playing == "", "it starts quiet")
	m._process(5.0)
	assert_eq(m.playing, "")
	m.set_volume(0.0)
	m._process(1000.0)
	assert_eq(m.playing, "", "off: nothing plays")
	m.set_volume(0.8)
	m._process(0.1)
	assert_true(m.playing != "")
	m._process(MusicPlayer.FADE)
	var first := m.playing
	m.next()
	m._process(MusicPlayer.FADE)
	m._process(0.1)
	assert_true(m.playing != "" and m.playing != first, "on to another")
	m._process(MusicPlayer.FADE)
	m.set_volume(0.0)
	m._process(MusicPlayer.FADE)
	assert_eq(m.playing, "", "turned off: it fades away")
	assert_true(m.quiet >= MusicPlayer.GAP.x)
	m.free()
	var again := MusicPlayer.new()
	host.add_child(again)
	assert_near(again.volume, 0.0, 0.001, "remembered")
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	GameSettings.path = before
