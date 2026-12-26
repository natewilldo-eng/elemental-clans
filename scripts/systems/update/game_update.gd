class_name GameUpdate
extends RefCounted
## S5-37: updates of the packaged game, passed from the host's PC to guests over the home network.
##
## An update is Haven.pck (the game's own files; not Haven.exe) and a signed note about it:
##   {"manifest": "<JSON text>", "signature": "<base64>"}
##   manifest: {build, version, protocol, engine, size, sha256}
## Only notes signed with the private key of the person who makes the game are taken (tools/sign_update.gd; the
## matching public key is data/update_key.json), and only for a newer build than this one.
##
## Installing: the new files are saved beside the old ones as Haven-<build>.pck and the game starts again from
## them. Only once the new game has reached its menu does it take the place of Haven.pck (finish()); the one before
## stays as Haven.old.pck. So an update that does not start leaves the old game as it was.
##
## A copy run from the project (build() 0) never updates itself, but hosts the package in build/updates.

## Goes up when Haven.exe or the voxel library changes: then the files alone are not enough.
const ENGINE := "4.4.1-1"
const PACK := "Haven.pck"
const OLD_PACK := "Haven.old.pck"
const NOTE := "Haven.update.json"
const MOST_BYTES := 128 * 1024 * 1024
const MOST_NOTE := 4096
const BUILD_FILE := "res://data/build.json"
const KEY_FILE := "res://data/update_key.json"

static var _build := -1


## This package's build number; 0 when run from the project.
static func build() -> int:
	if _build < 0:
		var d: Variant = JsonUtil.read_file(BUILD_FILE) if FileAccess.file_exists(BUILD_FILE) else null
		_build = maxi(JsonUtil.int_or(d.get("build"), 0), 0) if d is Dictionary else 0
	return _build


## The folder Haven.exe is in.
static func folder() -> String:
	return OS.get_executable_path().get_base_dir()


static func public_key() -> CryptoKey:
	var d: Variant = JsonUtil.read_file(KEY_FILE)
	var key := CryptoKey.new()
	if not d is Dictionary or key.load_from_string(str(d.get("public_key", "")), true) != OK:
		return null
	return key


## The signed note for `pack` (a file), made with the private `key`; "" if it cannot be read.
static func make_note(pack: String, p_build: int, version: String, protocol: int, key: CryptoKey) -> String:
	var f := FileAccess.open(pack, FileAccess.READ)
	if f == null:
		return ""
	var text := JSON.stringify({"build": p_build, "version": version, "protocol": protocol, "engine": ENGINE, "size": f.get_length(),
		"sha256": FileAccess.get_sha256(pack)})
	var signature := Crypto.new().sign(HashingContext.HASH_SHA256, text.sha256_buffer(), key)
	return JSON.stringify({"manifest": text, "signature": Marshalls.raw_to_base64(signature)})


## What the note `text` (from a file or the network: anything goes) says, or {} if it is not signed with `key` or
## makes no sense.
static func read_note(text: String, key: CryptoKey) -> Dictionary:
	if key == null or text.length() > MOST_NOTE:
		return {}
	var d: Variant = JsonUtil.parse(text)
	if not d is Dictionary or not d.get("manifest") is String or not d.get("signature") is String:
		return {}
	var said: String = d.manifest
	var signature := Marshalls.base64_to_raw(d.signature) if (d.signature as String).length() % 4 == 0 else PackedByteArray()
	if signature.is_empty() or not Crypto.new().verify(HashingContext.HASH_SHA256, said.sha256_buffer(), signature, key):
		return {}
	var m: Variant = JsonUtil.parse(said)
	if not m is Dictionary:
		return {}
	var out := {"build": JsonUtil.int_or(m.get("build"), 0), "version": str(m.get("version", "")).left(24), "protocol": JsonUtil.int_or(m.get("protocol"), 0),
		"engine": str(m.get("engine", "")), "size": JsonUtil.int_or(m.get("size"), 0), "sha256": str(m.get("sha256", ""))}
	if out.build <= 0 or out.size <= 0 or out.size > MOST_BYTES or not (out.sha256 as String).is_valid_hex_number() or (out.sha256 as String).length() != 64:
		return {}
	return out


## What to do about the update `m` (read_note) for a copy of build `mine`: "" (nothing: not newer, or none),
## "update", or "zip" (it needs a newer Haven.exe too; or this is a Mac, where the program and its files are one sealed thing, S9-6).
static func advice(m: Dictionary, mine: int, on_mac: bool = OS.has_feature("macos")) -> String:
	if mine <= 0 or m.is_empty() or int(m.build) <= mine:
		return ""
	return "update" if m.engine == ENGINE and not on_mac else "zip"


## HOST. What this PC can hand on: {note: String, pack: String (a path)}, or {}. Only a version that can join this one.
static func offer(protocol: int, dir: String = "", mine: int = -1) -> Dictionary:
	var own := build() if mine < 0 else mine
	if dir == "":
		dir = folder() if own > 0 else ProjectSettings.globalize_path("res://build/updates")
	var pack := dir.path_join(PACK)
	var note := dir.path_join(NOTE)
	if not FileAccess.file_exists(pack) or not FileAccess.file_exists(note):
		return {}
	var text := FileAccess.get_file_as_string(note)
	var m := read_note(text, public_key())
	if m.is_empty() or m.protocol != protocol or (own > 0 and m.build != own):
		return {}
	var f := FileAccess.open(pack, FileAccess.READ)
	return {"note": text, "pack": pack} if f != null and f.get_length() == m.size else {}


## Where the files of build `b` go until they have started once.
static func new_pack(dir: String, b: int) -> String:
	return dir.path_join("Haven-%d.pck" % b)


## The arguments that start the game again from the files of build `b`, joining `address` as `player`.
static func restart_args(dir: String, b: int, address: String, port: int, player: String, driver: String, user_args: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray(["--main-pack", new_pack(dir, b)])
	if driver in ["vulkan", "d3d12", "opengl3"]:  # (the graphics mode it was started with)
		out.append_array(["--rendering-driver", driver])
	out.append_array(["--", "--updated=%d" % b, "--join=" + address, "--port=%d" % port, "--name=" + player])
	for a in user_args:
		if a.begins_with("--player-id=") or a.begins_with("--world="):
			out.append(a)
	return out


## The new game (build `b`), once it runs: takes the place of Haven.pck in `dir`. False if that did not work (yet):
## the old one is then still there.
static func finish(dir: String, b: int, key: CryptoKey) -> bool:
	var from := new_pack(dir, b)
	var note := FileAccess.get_file_as_string(from + ".json") if FileAccess.file_exists(from + ".json") else ""
	var m := read_note(note, key)
	if m.is_empty() or m.build != b or FileAccess.get_sha256(from) != m.sha256:
		return false
	var pack := dir.path_join(PACK)
	var part := pack + ".part"
	var old := dir.path_join(OLD_PACK)
	if DirAccess.copy_absolute(from, part) != OK or FileAccess.get_sha256(part) != m.sha256:
		DirAccess.remove_absolute(part)
		return false
	if FileAccess.file_exists(pack) and DirAccess.rename_absolute(pack, old) != OK:
		DirAccess.remove_absolute(part)
		return false
	if DirAccess.rename_absolute(part, pack) != OK:
		DirAccess.rename_absolute(old, pack)
		return false
	var f := FileAccess.open(dir.path_join(NOTE), FileAccess.WRITE)
	if f != null:
		f.store_string(note)
	return true


## Clears away files of updates up to build `mine` (they are in Haven.pck now) and half-finished downloads.
static func tidy(dir: String, mine: int) -> void:
	for f in DirAccess.get_files_at(dir):
		if not f.begins_with("Haven-") or not f.contains(".pck"):
			continue
		var n := f.trim_prefix("Haven-").get_slice(".", 0)
		if n.is_valid_int() and (n.to_int() <= mine or f.ends_with(".part")):
			DirAccess.remove_absolute(dir.path_join(f))
