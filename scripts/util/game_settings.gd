class_name GameSettings
extends RefCounted
## This player's own settings (not the world's), kept in user://settings.cfg. Each copy of the
## game has its own, so one player hiding memory stones does not hide them for anyone else.
##
##   GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES)  true unless turned off
##   GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, false)

const SHOW_MEMORY_STONES := "show_memory_stones"
## Comfort view (S3-18): no camera motion you did not make yourself (for players who feel motion sick).
const COMFORT_VIEW := "comfort_view"
## Field of view in degrees (FOV_MIN..FOV_MAX).
const FIELD_OF_VIEW := "field_of_view"
const FOV_MIN := 60.0
const FOV_MAX := 100.0
## Graphics quality (S4-13): GraphicsQuality.LOW, MEDIUM or HIGH.
const GRAPHICS_QUALITY := "graphics_quality"
## S4-15: new worlds this player hosts are Peaceful (nothing hurts). Saved with each world when made.
const PEACEFUL_NEW_WORLDS := "peaceful_new_worlds"
## S5-22: how loud the music is, 0 (off)..1.
const MUSIC_VOLUME := "music_volume"
## S6-22: how hard the dangers of new worlds are (Difficulty.LEVELS); "" if never chosen.
const DIFFICULTY_NEW_WORLDS := "difficulty_new_worlds"
## S6-14: how far this player is with the first steps (FirstSteps), and whether they are shown.
const FIRST_STEPS := "first_steps"
const SHOW_FIRST_STEPS := "show_first_steps"
## S8-5: the year of the last Christmas this player was told of the Lantern Walk.
const LANTERN_TOLD := "lantern_told"
## S8-15: the view this player last chose with F5 (ViewCamera.EYES or BEHIND).
const CAMERA_VIEW := "camera_view"
## S12-1: whether the breeze leads this player (BreezeView), and whether they have been told how to call it.
const GUIDING_BREEZE := "guiding_breeze"
const BREEZE_TOLD := "breeze_told"
## S12-2: whether they have been told how to swim fast.
const SWIM_TOLD := "swim_told"
## S13-1: the great dark of the story is never quite black.
const SOFT_DARK := "soft_dark"
const DEFAULTS := {SWIM_TOLD: false, SOFT_DARK: false, GUIDING_BREEZE: true, BREEZE_TOLD: false, CAMERA_VIEW: 0.0, LANTERN_TOLD: 0.0, FIRST_STEPS: -1.0, SHOW_FIRST_STEPS: true, MUSIC_VOLUME: 0.5, SHOW_MEMORY_STONES: true, COMFORT_VIEW: false, FIELD_OF_VIEW: 80.0, GRAPHICS_QUALITY: "low",
	PEACEFUL_NEW_WORLDS: false}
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


## The number setting `key` (its default if never set or unreadable), kept within `lo`..`hi`.
static func get_float(key: String, lo: float = -INF, hi: float = INF) -> float:
	var cfg := ConfigFile.new()
	var fallback := float(DEFAULTS.get(key, 0.0))
	if cfg.load(path) != OK:
		return clampf(fallback, lo, hi)
	var v: Variant = cfg.get_value(SECTION, key, fallback)
	return clampf(float(v), lo, hi) if (v is float or v is int) else clampf(fallback, lo, hi)


## The text setting `key` (its default if never set or unreadable).
static func get_string(key: String) -> String:
	var cfg := ConfigFile.new()
	var fallback := str(DEFAULTS.get(key, ""))
	if cfg.load(path) != OK:
		return fallback
	var v: Variant = cfg.get_value(SECTION, key, fallback)
	return v if v is String else fallback


## Saves `value` for `key`.
static func set_value(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)  # missing is fine: it is made
	cfg.set_value(SECTION, key, value)
	cfg.save(path)


# --- Player ID ---------------------------------------------------------------------------------
# Each copy of the game has a permanent random ID, made the first time it is needed and kept in the
# settings file. The host uses it, not the display name, to know who owns a pet, so two players
# with the same name stay apart and renaming yourself keeps what is yours.

const PLAYER_ID := "player_id"
const ID_MIN_LENGTH := 8
const ID_MAX_LENGTH := 64

## When set (command line `--player-id=ID`, for testing two copies on one PC), used instead of the
## saved ID.
static var override_id := ""


## This copy's player ID: the override, else the saved one, else a new one (saved for next time).
static func local_player_id() -> String:
	if is_valid_id(override_id):
		return override_id
	var cfg := ConfigFile.new()
	cfg.load(path)
	var saved: Variant = cfg.get_value(SECTION, PLAYER_ID, "")
	if is_valid_id(saved):
		return saved
	var id := new_id()
	set_value(PLAYER_ID, id)
	return id


## A fresh random ID (32 hex characters).
static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## True for a usable player ID: a String of ID_MIN_LENGTH..ID_MAX_LENGTH letters, digits, - or _.
static func is_valid_id(v: Variant) -> bool:
	if not v is String:
		return false
	var s: String = v
	if s.length() < ID_MIN_LENGTH or s.length() > ID_MAX_LENGTH:
		return false
	for c in s:
		var ok := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_"
		if not ok:
			return false
	return true


# --- Player name -------------------------------------------------------------------------------
# The name last used to host or join, so the main menu offers it again next time.

const PLAYER_NAME := "player_name"


## The saved player name, or "" if none was saved (or it is unreadable).
static func saved_name() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return ""
	var v: Variant = cfg.get_value(SECTION, PLAYER_NAME, "")
	return (v as String).strip_edges() if v is String else ""


## Saves `player_name` as the player name (blank names are not saved).
static func save_name(player_name: String) -> void:
	var n := player_name.strip_edges()
	if not n.is_empty():
		set_value(PLAYER_NAME, n)
