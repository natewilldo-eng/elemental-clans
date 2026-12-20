class_name GameSettings
extends RefCounted
## This player's own settings (not the world's), kept in user://settings.cfg. Each copy of the
## game has its own, so one player hiding memory stones does not hide them for anyone else.
##
##   GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES)  true unless turned off
##   GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, false)

const SHOW_MEMORY_STONES := "show_memory_stones"
const DEFAULTS := {SHOW_MEMORY_STONES: true}
const SECTION := "settings"

## Where the settings live; tests point it somewhere else.
static var path := "user://settings.cfg"


## The setting `key` (its default if never set or unreadable).
static func get_bool(key: String) -> bool:
	var cfg := ConfigFile.new()
	var fallback: bool = DEFAULTS.get(key, false)
	if cfg.load(path) != OK:
		return fallback
	var v: Variant = cfg.get_value(SECTION, key, fallback)
	return v if v is bool else fallback


## Saves `value` for `key`.
static func set_value(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)  # missing is fine: it is made
	cfg.set_value(SECTION, key, value)
	cfg.save(path)
