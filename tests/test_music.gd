extends "res://tests/base_test.gd"
## S5-22: Haven's own music: the pieces, choosing them at random, the quiet between and the volume.

const FILE := "user://test_music.cfg"


func test_every_piece_is_made_and_fits_its_notes() -> void:
	for id in MusicPlayer.pieces() + MusicPlayer.carols():
		var notes := MusicMaker.compose(id)
		assert_eq(notes, MusicMaker.compose(id), id + ": the same tune every time")
		assert_true(notes.size() > 120, "%s: %d notes" % [id, notes.size()])
		for n: Array in notes:
			if n[1] < 28 or n[1] > 91 or n[2] <= 0.0 or n[3] <= 0.0 or n[3] > 0.7:
				assert_true(false, "%s: odd note %s" % [id, n])
				break
		var sound := load(MusicPlayer.DIR + id + ".res") as AudioStreamWAV
		assert_true(sound != null, id + " has been rendered (tools/make_music.gd)")
		if sound != null:
			assert_near(sound.get_length(), MusicMaker.seconds(id), 0.2, id + ": rendered from these notes")
			assert_true(sound.get_length() > 50.0 and sound.get_length() < 240.0, "%s: %.0f s" % [id, sound.get_length()])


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


func test_the_carols_are_whole_and_only_for_christmas() -> void:
	for id in MusicPlayer.carols():
		var p: Dictionary = MusicMaker.CAROLS[id]
		assert_eq(p.bars.size(), p.chords.size(), id)
		for i in p.bars.size():
			var beats := 0.0
			for n: Array in p.bars[i]:
				beats += float(n[1])
			assert_near(beats, float(p.bar), 0.001, "%s bar %d is full" % [id, i + 1])
			if p.bars[i][0][0] == null:
				continue  # (it begins with a rest)
			var first: Array = MusicMaker._chord(p, p.chords[i][0]).map(func(n: int) -> int: return n % 12)
			assert_true(MusicMaker._scale(p, int(p.bars[i][0][0])) % 12 in first, "%s bar %d: its first note belongs to its chord" % [id, i + 1])
	var m := MusicPlayer.new()
	for i in 20:
		assert_false(m.pick() in MusicPlayer.carols(), "not in the rest of the year")
	m.christmas = true
	var got: Array = range(8).map(func(_i: int) -> String: return m.pick())
	for i in 8:
		assert_eq(got[i] in MusicPlayer.carols(), i % 2 == 0, "every other piece")
	assert_true(got[0] != got[2] and got[2] != got[4], "in turn")
	m.christmas = false
	assert_false(m.pick() in MusicPlayer.carols())
	m._player.free()
	m.free()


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
