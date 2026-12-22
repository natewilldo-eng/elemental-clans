class_name AccessoryStore
extends RefCounted
## S5-19, HOST: which accessories each player (by player ID) has won and what they are wearing. Kept in its own
## file on the host's PC, not in a world, so that what someone earned is still theirs in the next world.
## Written like a world save: a new file first, the old one kept as .bak.

const FORMAT_VERSION := 1

## "" keeps nothing on disk (tests).
var path := ""
var _players: Dictionary = {}  # player ID -> {owned: Array[String], worn: Array[String]}
## Things this version of the game does not know (from a newer one), kept as they were: player ID -> Array.
var _unknown: Dictionary = {}
var _read_only := false


static func open(p_path: String) -> AccessoryStore:
	var s := AccessoryStore.new()
	s.path = p_path
	for file: String in [p_path, p_path + ".bak"]:
		if FileAccess.file_exists(file) and s.read(JsonUtil.read_file(file)):
			break
	return s


## Takes a file's content. False if it is not one.
func read(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("players") is Dictionary:
		return false
	var version := JsonUtil.int_or(raw.get("format_version"), 0)
	if version < 1:
		return false
	_read_only = version > FORMAT_VERSION  # (never overwrite what a newer game wrote)
	_players = {}
	_unknown = {}
	for id: Variant in raw.players:
		var p: Variant = raw.players[id]
		if not id is String or not p is Dictionary:
			continue
		var has := Accessories.clean(p.get("owned"))
		_players[id] = {"owned": has, "worn": _only(Accessories.clean_worn(p.get("worn")), has)}
		if p.get("owned") is Array:
			_unknown[id] = (p.owned as Array).filter(func(a: Variant) -> bool: return a is String and not has.has(a))
	return true


func owned(id: String) -> Array[String]:
	return _list(id, "owned")


func worn(id: String) -> Array[String]:
	return _list(id, "worn")


## The accessories `id` has not won yet.
func missing(id: String) -> Array[String]:
	var out: Array[String] = []
	var has := owned(id)
	for a: String in Accessories.all():
		if not has.has(a):
			out.append(a)
	return out


## `id` won `accessory`. It is put on at once if nothing is worn there. False if it is not one or already theirs.
func give(id: String, accessory: String) -> bool:
	if id == "" or not Accessories.all().has(accessory) or owned(id).has(accessory):
		return false
	if not _players.has(id):
		_players[id] = {"owned": [] as Array[String], "worn": [] as Array[String]}
	(_players[id].owned as Array[String]).append(accessory)
	var slot: String = Accessories.all()[accessory].slot
	if not worn(id).any(func(a: String) -> bool: return Accessories.all()[a].slot == slot):
		_players[id].worn = Accessories.clean_worn(worn(id) + [accessory])
	save()
	return true


## `id` puts `accessory` on (in place of what is worn there) or takes it off. False if it is not theirs.
func wear(id: String, accessory: String, on: bool) -> bool:
	if not owned(id).has(accessory):
		return false
	var now := worn(id)
	now.erase(accessory)
	if on:
		now.append(accessory)
	_players[id].worn = Accessories.clean_worn(now)
	save()
	return true


func save() -> void:
	if path == "" or _read_only:
		return
	var out := {}
	for id: String in _players:
		out[id] = {"owned": Array(_players[id].owned) + (_unknown.get(id, []) as Array), "worn": Array(_players[id].worn)}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("AccessoryStore: cannot write %s" % tmp)
		return
	f.store_string(JSON.stringify({"format_version": FORMAT_VERSION, "players": out}, "\t"))
	f.close()
	if not JsonUtil.read_file(tmp) is Dictionary:
		push_warning("AccessoryStore: %s was not written whole" % tmp)
		return
	var full := ProjectSettings.globalize_path(path)
	# (A main file that cannot be read never takes the place of a good .bak.)
	if FileAccess.file_exists(path) and JsonUtil.read_file(path) is Dictionary:
		DirAccess.rename_absolute(full, full + ".bak")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), full) != OK:
		push_warning("AccessoryStore: cannot replace %s" % path)


func _list(id: String, which: String) -> Array[String]:
	var out: Array[String] = []
	if _players.has(id):
		out.assign(_players[id][which])
	return out


static func _only(a: Array[String], has: Array[String]) -> Array[String]:
	return a.filter(func(id: String) -> bool: return has.has(id))
