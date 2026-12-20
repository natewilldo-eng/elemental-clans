class_name PetTrust
extends RefCounted
## HOST. How far each player has got with winning a wild creature's trust, for the taming methods
## that take time (PetSpecies.taming_method):
##   patience  seconds spent standing still nearby with nothing in hand (add_calm)
##   return    different days on which the player came and said hello (add_visit)
##   fetch     good games of fetch (add_game)
## ("food" needs no tracking: one treat does it.) Pure data, saved with the world (to_dict), keyed
## by the creature's WildSpawner key and the player's ID, so it survives the creature fading out
## and the world closing.

## How much a few seconds without a word from a player may count (a patience message is sent every
## second; a gap longer than this is the player leaving, not waiting).
const MAX_CALM_STEP := 1.5
## Entries kept at most (oldest dropped first), so a long-lived world's save stays small.
const MAX_ENTRIES := 512

## key -> player_id -> {"calm": float seconds, "days": [int, ...], "games": int}
var progress: Dictionary = {}


## Adds `seconds` of patient waiting by `player_id` near creature `key`. Returns the total.
func add_calm(key: String, player_id: String, seconds: float) -> float:
	var e := _entry(key, player_id)
	e.calm = float(e.calm) + clampf(seconds, 0.0, MAX_CALM_STEP)
	return e.calm


## The player said hello on day `day`. Returns how many different days they have come.
func add_visit(key: String, player_id: String, day: int) -> int:
	var e := _entry(key, player_id)
	if not day in e.days:
		e.days.append(day)
	return e.days.size()


## One good game of fetch. Returns the number of games played.
func add_game(key: String, player_id: String) -> int:
	var e := _entry(key, player_id)
	e.games = int(e.games) + 1
	return e.games


## How far `player_id` has got with creature `key`, from 0 to 1, for a species tamed by `method`
## needing `needed` (seconds, days or games).
func amount(key: String, player_id: String, method: String, needed: float) -> float:
	var e: Dictionary = progress.get(key, {}).get(player_id, {})
	if e.is_empty() or needed <= 0.0:
		return 0.0
	var have := 0.0
	match method:
		"patience":
			have = float(e.get("calm", 0.0))
		"return":
			have = float((e.get("days", []) as Array).size())
		"fetch":
			have = float(e.get("games", 0))
	return clampf(have / needed, 0.0, 1.0)


## Forgets creature `key` (it was tamed: nobody needs to win it over again).
func forget(key: String) -> void:
	progress.erase(key)


func to_dict() -> Dictionary:
	return progress.duplicate(true)


## From a saved dictionary; anything malformed is skipped.
static func from_dict(raw: Variant) -> PetTrust:
	var t := PetTrust.new()
	if not raw is Dictionary:
		return t
	for key: Variant in raw:
		if not (key is String and WildSpawner.is_valid_key(key) and raw[key] is Dictionary):
			continue
		for pid: Variant in raw[key]:
			var e: Variant = raw[key][pid]
			if not (pid is String and GameSettings.is_valid_id(pid) and e is Dictionary):
				continue
			var entry := t._entry(key, pid)
			var calm: Variant = e.get("calm")
			if (calm is float or calm is int) and is_finite(float(calm)):
				entry.calm = maxf(float(calm), 0.0)
			var games: Variant = e.get("games")
			if games is float or games is int:
				entry.games = maxi(int(games), 0)
			if e.get("days") is Array:
				for d: Variant in (e.days as Array).slice(0, 64):
					if (d is float or d is int) and not int(d) in entry.days:
						entry.days.append(int(d))
	return t


func _entry(key: String, player_id: String) -> Dictionary:
	if not progress.has(key):
		if progress.size() >= MAX_ENTRIES:
			progress.erase(progress.keys()[0])
		progress[key] = {}
	if not progress[key].has(player_id):
		progress[key][player_id] = {"calm": 0.0, "days": [], "games": 0}
	return progress[key][player_id]
