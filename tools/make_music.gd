extends SceneTree
## Makes Haven's music (MusicMaker) into data/music/<piece>.res, small enough to ship (QOA). Run it after changing
## a piece: godot --headless --path . -s tools/make_music.gd -- first_light   (no name: all of them, one by one)

func _initialize() -> void:
	var names := OS.get_cmdline_user_args()
	for id: String in (names if not names.is_empty() else PackedStringArray(MusicMaker.PIECES.keys() + MusicMaker.CAROLS.keys() + ["choir_silent_night", "valley_tune", "valley_tune_2", "valley_tune_3", "valley_tune_4"])):
		var plain := OS.get_temp_dir().path_join("haven_%s.wav" % id)
		(MusicMaker.play(MusicMaker.valley_notes(maxi(0, id.trim_prefix("valley_tune_").to_int() - 1)), 101) if id.begins_with("valley_tune") else MusicMaker.make_choir(id.trim_prefix("choir_")) if id.begins_with("choir_") else MusicMaker.make(id)).save_to_wav(plain)
		var small := AudioStreamWAV.load_from_file(plain, {"compress/mode": 2})  # (QOA)
		DirAccess.remove_absolute(plain)
		var to := "res://data/music/%s.res" % id
		var err := ResourceSaver.save(small, to, ResourceSaver.FLAG_COMPRESS)
		print("%s: %.0f s, %d KB, error %d" % [to, small.get_length(), FileAccess.get_file_as_bytes(to).size() / 1024, err])
	quit()
