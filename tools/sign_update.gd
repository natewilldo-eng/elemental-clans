extends SceneTree
## Signs a package so guests can take it as an update (S5-37, GameUpdate).
##
##   make the keys, once:  godot --headless --path . -s tools/sign_update.gd -- --make-key=config/update_signing.key
##   sign a package:       godot --headless --path . -s tools/sign_update.gd -- --key=<file> --pack=<Haven.pck> --build=<n> --version=<text> --out=<Haven.update.json>
##
## The private key stays on this PC (git-ignored, never in a package). The public one goes into data/update_key.json,
## in the game. If the private key is lost, everyone needs one more zip with a new public key.

func _initialize() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0).trim_prefix("--")] = s.substr(s.find("=") + 1)
	quit(_make_key(a["make-key"]) if a.has("make-key") else _sign(a))


func _make_key(path: String) -> int:
	if FileAccess.file_exists(path):
		print("SIGN: there is a key already; not touching it")
		return 1
	var key := Crypto.new().generate_rsa(3072)
	var f := FileAccess.open(GameUpdate.KEY_FILE, FileAccess.WRITE)
	if key.save(path) != OK or f == null:
		print("SIGN: could not save the keys")
		return 1
	f.store_string(JSON.stringify({"format_version": 1, "public_key": key.save_to_string(true)}, "\t") + "\n")
	print("SIGN: made the keys")
	return 0


func _sign(a: Dictionary) -> int:
	var key := CryptoKey.new()
	if key.load(str(a.get("key", ""))) != OK:
		print("SIGN: no signing key")
		return 1
	var protocol: int = load("res://scripts/autoload/multiplayer_manager.gd").get_script_constant_map().PROTOCOL_VERSION
	var note := GameUpdate.make_note(str(a.pack), str(a.build).to_int(), str(a.version), protocol, key)
	if GameUpdate.read_note(note, GameUpdate.public_key()).is_empty():
		print("SIGN: this key does not match the game's public key")
		return 1
	var f := FileAccess.open(str(a.out), FileAccess.WRITE)
	if f == null or not f.store_string(note):
		print("SIGN: could not write the note")
		return 1
	print("SIGN: signed build %s" % a.build)
	return 0
