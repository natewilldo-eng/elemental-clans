extends "res://tests/base_test.gd"
## S5-37: updates from the host's PC: what is taken and what is not, fetching over a real connection, and installing.

const PORT := 47391

## Made once for the whole run, and kept on `host`: a static var here made Godot 4.4 crash when it closed.
const KEY := &"test_updates_key"


func _keys() -> Array:
	if not host.has_meta(KEY):
		host.set_meta(KEY, Crypto.new().generate_rsa(2048))
	var key: CryptoKey = host.get_meta(KEY)
	var open := CryptoKey.new()
	open.load_from_string(key.save_to_string(true), true)
	return [key, open]


func _folder(id: String) -> String:
	var dir := OS.get_user_data_dir().path_join("test_update_" + id)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	return dir


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _pack(n: int, fill: int = 7) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	b.fill(fill)
	for i in range(0, n, 997):
		b[i] = i % 251
	return b


func test_only_notes_signed_by_the_maker_are_taken() -> void:
	var dir := _folder("note")
	_write(dir + "/Haven.pck", _pack(5000))
	var note := GameUpdate.make_note(dir + "/Haven.pck", 12, "abc", 47, _keys()[0])
	var m := GameUpdate.read_note(note, _keys()[1])
	assert_eq([m.build, m.version, m.protocol, m.size, m.engine], [12, "abc", 47, 5000, GameUpdate.ENGINE])
	assert_eq(m.sha256, FileAccess.get_sha256(dir + "/Haven.pck"))
	# Changed after signing, signed by someone else, or nonsense.
	assert_eq(GameUpdate.read_note(note.replace("12", "99"), _keys()[1]), {})
	assert_eq(GameUpdate.read_note(note, Crypto.new().generate_rsa(1024)), {})
	for bad: String in ["", "x", "[]", "{}", "{\"manifest\": 3, \"signature\": \"\"}", "{\"manifest\": \"{}\", \"signature\": \"AAAA\"}", "x".repeat(9000)]:
		assert_eq(GameUpdate.read_note(bad, _keys()[1]), {}, bad.left(30))
	assert_eq(GameUpdate.read_note(note, null), {})
	assert_true(GameUpdate.public_key() != null, "the game has its maker's public key")


func test_when_an_update_is_offered() -> void:
	var m := {"build": 12, "engine": GameUpdate.ENGINE}
	assert_eq(GameUpdate.advice(m, 11), "update")
	assert_eq(GameUpdate.advice(m, 12), "", "the same")
	assert_eq(GameUpdate.advice(m, 13), "", "never an older one")
	assert_eq(GameUpdate.advice(m, 0), "", "never over the project")
	assert_eq(GameUpdate.advice({}, 3), "")
	assert_eq(GameUpdate.advice({"build": 12, "engine": "5"}, 11), "zip")
	assert_eq(GameUpdate.advice(m, 11, true), "zip", "a Mac gets a whole new app")
	assert_eq(GameUpdate.advice(m, 12, true), "")
	assert_eq(GameUpdate.build(), 0, "the project itself is no package")


## Runs both ends until `done` says so (or 8 seconds).
func _run(nodes: Array, done: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - t0 < 30000:  # (only a limit: 250 short waits take long on a busy computer)
		for n: Node in nodes:
			n._process(0.01)
		OS.delay_msec(1)


func _pair(server_dir: String, guest_dir: String, note: String, port: int) -> Array:
	var s := UpdateServer.new()
	s.set_process(false)
	host.add_child(s)
	s.offer = {"note": note, "pack": server_dir + "/Haven.pck"} if note != "" else {}
	assert_eq(s.open(port), OK)
	var c := UpdateClient.new()
	c.set_process(false)
	host.add_child(c)
	c.key = _keys()[1]
	c.dir = guest_dir
	return [s, c]


func test_a_guest_fetches_it_whole_and_installs_it() -> void:
	var from := _folder("host")
	var to := _folder("guest")
	var new_game := _pack(1500000)
	_write(from + "/Haven.pck", new_game)
	_write(to + "/Haven.pck", _pack(100, 1))
	var note := GameUpdate.make_note(from + "/Haven.pck", 12, "abc", 47, _keys()[0])
	var p := _pair(from, to, note, PORT)
	var said := []
	var ends := []
	p[1].answered.connect(func(m: Dictionary) -> void: said.append(m))
	p[1].fetched.connect(func(ok: bool) -> void: ends.append(ok))
	p[1].ask("127.0.0.1", PORT)
	_run(p, func() -> bool: return not said.is_empty())
	assert_eq(said.size(), 1)
	assert_eq(said[0].get("build"), 12)
	p[1].fetch()
	_run(p, func() -> bool: return not ends.is_empty())
	assert_eq(ends, [true])
	assert_eq(FileAccess.get_file_as_bytes(GameUpdate.new_pack(to, 12)), new_game)
	assert_eq(FileAccess.get_file_as_bytes(to + "/Haven.pck").size(), 100, "the old game is still there until the new one has started")
	assert_true(GameUpdate.finish(to, 12, _keys()[1]))
	assert_eq(FileAccess.get_file_as_bytes(to + "/Haven.pck"), new_game)
	assert_eq(FileAccess.get_file_as_bytes(to + "/" + GameUpdate.OLD_PACK).size(), 100, "kept to go back to")
	assert_eq(FileAccess.get_file_as_string(to + "/" + GameUpdate.NOTE), note, "so this copy can hand it on")
	_write(to + "/Haven-13.pck", _pack(10))
	_write(to + "/Haven-13.pck.part", _pack(10))
	GameUpdate.tidy(to, 12)
	assert_false(FileAccess.file_exists(GameUpdate.new_pack(to, 12)))
	assert_false(FileAccess.file_exists(to + "/Haven-13.pck.part"))
	assert_true(FileAccess.file_exists(to + "/Haven-13.pck") and FileAccess.file_exists(to + "/Haven.pck"))
	p[0].free()
	p[1].free()


func test_a_damaged_or_swapped_download_is_thrown_away() -> void:
	var from := _folder("host2")
	var to := _folder("guest2")
	_write(from + "/Haven.pck", _pack(50000))
	_write(to + "/Haven.pck", _pack(100, 1))
	var note := GameUpdate.make_note(from + "/Haven.pck", 12, "abc", 47, _keys()[0])
	_write(from + "/Haven.pck", _pack(50000, 8))  # not what was signed
	var p := _pair(from, to, note, PORT + 1)
	var said := []
	var ends := []
	p[1].answered.connect(func(m: Dictionary) -> void: said.append(m))
	p[1].fetched.connect(func(ok: bool) -> void: ends.append(ok))
	p[1].ask("127.0.0.1", PORT + 1)
	_run(p, func() -> bool: return not said.is_empty())
	p[1].fetch()
	_run(p, func() -> bool: return not ends.is_empty())
	assert_eq(ends, [false])
	assert_eq(Array(DirAccess.get_files_at(to)), ["Haven.pck"], "nothing left behind")
	assert_false(GameUpdate.finish(to, 12, _keys()[1]), "and nothing to install")
	assert_eq(FileAccess.get_file_as_bytes(to + "/Haven.pck").size(), 100)
	# A host with nothing to hand on, and no host at all: an empty answer, and joining goes on.
	p[0].offer = {}
	said.clear()
	p[1].ask("127.0.0.1", PORT + 1)
	_run(p, func() -> bool: return not said.is_empty())
	assert_eq(said, [{}])
	p[0].free()
	said.clear()
	p[1].ask("127.0.0.1", PORT + 2)
	_run([p[1]], func() -> bool: return not said.is_empty())
	assert_eq(said, [{}])
	p[1].free()


func test_restarting_keeps_who_and_where() -> void:
	var a := GameUpdate.restart_args("C:/Haven", 12, "192.168.1.20", 7777, "Ana B", "vulkan", PackedStringArray(["--player-id=x", "--host"]))
	assert_eq(Array(a), ["--main-pack", "C:/Haven/Haven-12.pck", "--rendering-driver", "vulkan", "--", "--updated=12", "--join=192.168.1.20", "--port=7777", "--name=Ana B", "--player-id=x"])


func test_the_update_window() -> void:
	var p := UpdatePanel.new()
	host.add_child(p)
	var got := []
	p.wanted.connect(func() -> void: got.append("yes"))
	p._yes.pressed.emit()
	assert_eq(got, ["yes"])
	assert_true(p._yes.disabled)
	p.show_progress(0.5)
	assert_true(p._text.text.contains("50"))
	p.show_failed()
	assert_false(p._yes.disabled)
	p.free()
