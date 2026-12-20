class_name Strings
extends RefCounted
## Player-facing text from data/strings.json. Use Strings.t("ui.host_game") or
## Strings.t("net.host_failed", {"port": 7777}). A missing key returns the key itself, so a typo
## shows up on screen instead of crashing.

const PATH := "res://data/strings.json"

static var _table: Dictionary = {}
static var _loaded := false


## Looks up `key` and fills {placeholders} from `params`.
static func t(key: String, params: Dictionary = {}) -> String:
	if not _loaded:
		_load()
	var text := str(_table.get(key, key))
	return text.format(params) if not params.is_empty() else text


## True if data/strings.json has `key`.
static func has(key: String) -> bool:
	if not _loaded:
		_load()
	return _table.has(key)


static func _load() -> void:
	_loaded = true
	var data: Variant = JsonUtil.read_file(PATH)
	if data is Dictionary and data.get("strings") is Dictionary:
		_table = data["strings"]
	else:
		push_error("Strings: could not read %s" % PATH)
