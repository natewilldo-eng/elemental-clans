class_name AccessoryStore
extends RefCounted
## S5-19, HOST: which accessories each player (by player ID) has won and what they are wearing, and (S5-38) which
## paints for the jeep they have won. Kept in its own
## file on the host's PC, not in a world, so that what someone earned is still theirs in the next world.
## Written like a world save: a new file first, the old one kept as .bak.

## 2: paints (S5-38). A file of version 1 simply has none.
const FORMAT_VERSION := 2

## "" keeps nothing on disk (tests).
var path := ""
var _players: Dictionary = {}  # player ID -> {owned: Array[String], worn: Array[String], paints: Array[String], verses: int (paints given for verses so far)}
## Things this version of the game does not know (from a newer one), kept as they were: player ID -> Array.
var _unknown: Dictionary = {}
var _unknown_paints: Dictionary = {}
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
	_unknown_paints = {}
	for id: Variant in raw.players:
		var p: Variant = raw.players[id]
		if not id is String or not p is Dictionary:
			continue
		var has := Accessories.clean(p.get("owned"))
		_players[id] = {"owned": has, "worn": _only(Accessories.clean_worn(p.get("worn")), has),
			"paints": JeepPaints.clean_list(p.get("paints")), "verses": maxi(0, JsonUtil.int_or(p.get("verse_paints"), 0))}
		if p.get("paints") is Array:
			_unknown_paints[id] = (p.paints as Array).filter(func(a: Variant) -> bool: return a is String and JeepPaints.clean(a) == "")
		if p.get("owned") is Array:
			_unknown[id] = (p.owned as Array).filter(func(a: Variant) -> bool: return a is String and not has.has(a))
	return true


func owned(id: String) -> Array[String]:
	return _list(id, "owned")


func worn(id: String) -> Array[String]:
	return _list(id, "worn")


## The prizes among the accessories that `id` has not won yet.
func missing(id: String) -> Array[String]:
	var out: Array[String] = []
	var has := owned(id)
	for a: String in Accessories.prizes():
		if not has.has(a):
			out.append(a)
	return out


## The paints `id` has won, and those they have not won yet.
func paints(id: String) -> Array[String]:
	return _list(id, "paints")


func missing_paints(id: String) -> Array[String]:
	var out: Array[String] = []
	var has := paints(id)
	for p: String in JeepPaints.all():
		if not has.has(p):
			out.append(p)
	return out


## `id` won `paint`. False if it is not one or already theirs.
func give_paint(id: String, paint: String) -> bool:
	if id == "" or JeepPaints.clean(paint) == "" or paints(id).has(paint):
		return false
	_known(id)
	(_players[id].paints as Array[String]).append(paint)
	save()
	return true


## `id` has remembered enough verses for `worth` paints. Gives those they have not had for it yet, each one they do
## not own, as long as there are any; returns them. (Counted once for each player, whatever world they do it in.)
func give_for_verses(id: String, worth: int, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	if id == "" or worth <= 0:
		return out
	_known(id)
	while int(_players[id].verses) < worth:
		var left := missing_paints(id)
		if left.is_empty():
			break
		_players[id].verses = int(_players[id].verses) + 1
		out.append(left[rng.randi() % left.size()])
		give_paint(id, out[-1])
	return out


## `id` won `accessory`. It is put on at once if nothing is worn there. False if it is not one or already theirs.
func give(id: String, accessory: String) -> bool:
	if id == "" or not Accessories.all().has(accessory) or owned(id).has(accessory):
		return false
	_known(id)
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
		out[id] = {"owned": Array(_players[id].owned) + (_unknown.get(id, []) as Array), "worn": Array(_players[id].worn),
			"paints": Array(_players[id].paints) + (_unknown_paints.get(id, []) as Array), "verse_paints": _players[id].verses}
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


func _known(id: String) -> void:
	if not _players.has(id):
		_players[id] = {"owned": [] as Array[String], "worn": [] as Array[String], "paints": [] as Array[String], "verses": 0}


func _list(id: String, which: String) -> Array[String]:
	var out: Array[String] = []
	if _players.has(id):
		out.assign(_players[id][which])
	return out


static func _only(a: Array[String], has: Array[String]) -> Array[String]:
	return a.filter(func(id: String) -> bool: return has.has(id))
