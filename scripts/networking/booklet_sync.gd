class_name BookletSync
extends Node
## S6-1: every player's progress booklet (Booklet). The HOST keeps them by player ID (saved as `booklet`). Most of
## what is in one is known elsewhere already (places found, pets, verses, chests, mended places), so once a second
## the host looks there for everyone who is in the game and writes down what is new: worlds that were played before
## there was a booklet fill in by themselves. What is written stays, even if the pet is given away or the lamp goes
## out. Blocks, things made and gloomwisps are counted as they happen.
## What a world shares (mended places, puzzles, people who came back) counts for everyone who is there; for someone who
## comes to it later, only what happens from then on (S6-17), or a new player would start several levels up.
##
##   C -> H   req_booklet()                 my world is ready: send me mine
##   H -> C   booklet_now(record)           yours, when something new is written in it
##   H -> C   booklet_counts(counts)        only the numbers, when only they changed

## On this peer: the booklet of the player here has changed.
signal changed
## On this peer: the player here reached a level, or badges (not for what was there on joining).
signal level_reached(level: int)
signal badges_won(ids: Array[String])

const CHECK_SECONDS := 1.0
const MAX_PLAYERS_SAVED := 256
const NO_ID := "local"
## What is shared and written in a newcomer's booklet within this many looks was there before them (a world that has just
## opened finds some of it only after a few seconds).
const LOOKS_FOR_BEFORE := 10

var is_host := true
## The booklet of the player at this PC.
var mine: Dictionary = Booklet.empty()
## HOST. Player ID -> record.
var records: Dictionary = {}
## HOST. Callable(peer: int, pid: String) -> Dictionary {set: Array of keys}: what is known of that player.
var look: Callable
## Optional (tests), as in CompassSync.
var transport: Callable
var players_info: Callable

var _known := false  # the player's own booklet has been shown here once
var _since := 0.0
var _new_keys: Dictionary = {}  # HOST. player IDs with something new in a set
var _new_counts: Dictionary = {}  # HOST. player IDs with only new numbers
var _newcomers: Dictionary = {}  # HOST. player ID -> looks left of LOOKS_FOR_BEFORE
var _asked: Dictionary = {}  # HOST. peers whose world is ready


func setup(host_mode: int) -> void:
	is_host = host_mode == 1
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(func(id: int) -> void: _asked.erase(id))


func _process(delta: float) -> void:
	_since += delta
	if is_host and _since >= CHECK_SECONDS:
		_since = 0.0
		check()


## Whether this player's own booklet has come (a guest's takes a moment).
func known() -> bool:
	return _known


## Asks the host for this player's booklet (once in the world).
func request() -> void:
	if is_host:
		check()
	else:
		_send(1, &"req_booklet", [])


# --- Host -----------------------------------------------------------------------------------------

## HOST. Writes down what is new for everyone in the game, and tells them.
func check() -> void:
	var info := _players()
	for peer: int in info:
		var pid := _id_of(peer)
		if _record(pid).is_empty():
			continue
		var known: Dictionary = look.call(peer, pid) if look.is_valid() else {}
		for fact: String in known:
			for key: Variant in known[fact]:
				if note(peer, fact, key) and _newcomers.has(pid) and fact in Booklet.SHARED:
					records[pid].counts["before_" + fact] += 1
		if _newcomers.has(pid) and not known.is_empty():
			_newcomers[pid] -= 1
			if _newcomers[pid] <= 0:
				_newcomers.erase(pid)
	for peer: int in info:
		var pid := _id_of(peer)
		if not records.has(pid):
			continue
		if peer == BuildingController.LOCAL_PLAYER_ID:
			if _new_keys.has(pid) or _new_counts.has(pid) or not _known:
				receive(records[pid])
		elif _asked.has(peer):
			if _new_keys.has(pid):
				_send(peer, &"booklet_now", [records[pid].duplicate(true)])
			elif _new_counts.has(pid):
				_send(peer, &"booklet_counts", [records[pid].counts.duplicate()])
		else:
			continue  # (they get all of it when they ask)
	_new_keys.clear()
	_new_counts.clear()


## HOST. Writes `key` in set `fact` of the booklet of the player at `peer`. True if it is new there.
func note(peer: int, fact: String, key: Variant) -> bool:
	var r := _record(_id_of(peer))
	if not r.is_empty() and r.sets.has(fact) and Booklet.add(r, fact, key):
		_new_keys[_id_of(peer)] = true
		return true
	return false


## HOST. Counts `n` more of `fact` for the player at `peer`.
func count(peer: int, fact: String, n: int = 1) -> void:
	var r := _record(_id_of(peer))
	if not r.is_empty() and r.counts.has(fact):
		r.counts[fact] = mini(int(r.counts[fact]) + n, Booklet.MAX_COUNT)
		_new_counts[_id_of(peer)] = true


## HOST. The points the player at `peer` has for enchanting (S6-3).
func points_of(peer: int) -> int:
	var r := _record(_id_of(peer))
	return Booklet.points(r) if not r.is_empty() else 0


## HOST. How many times in a row their enchanting has not brought the gift; and whether it came this time.
func without_gift(peer: int) -> int:
	var r := _record(_id_of(peer))
	return int(r.counts.without_gift) if not r.is_empty() else 0


func gift_came(peer: int, came: bool) -> void:
	var r := _record(_id_of(peer))
	if not r.is_empty():
		r.counts.without_gift = 0 if came else int(r.counts.without_gift) + 1
		_new_counts[_id_of(peer)] = true


## HOST. The booklet of player `pid`, begun if there is none; {} if nobody can say who they are.
func _record(pid: String) -> Dictionary:
	if pid == "":
		return {}
	if not records.has(pid):
		if records.size() >= MAX_PLAYERS_SAVED:
			return {}
		if not records.is_empty():  # (whoever is first in a world comes before everything)
			_newcomers[pid] = LOOKS_FOR_BEFORE
		records[pid] = Booklet.empty()
	return records[pid]


## HOST. `sender`'s world is ready.
func handle_request(sender: int) -> void:
	var r := _record(_id_of(sender))
	if not r.is_empty():
		_asked[sender] = true
		check()
		_send(sender, &"booklet_now", [r.duplicate(true)])


## HOST. {player ID: record}, for the save.
func to_save() -> Dictionary:
	return records.duplicate(true)


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	records = {}
	if d is Dictionary:
		for pid: Variant in d:
			if records.size() < MAX_PLAYERS_SAVED and (pid is String and (pid == NO_ID or GameSettings.is_valid_id(pid))):
				records[pid] = Booklet.clean(d[pid])


# --- Every peer -----------------------------------------------------------------------------------

## The booklet of the player here is now `record`.
func receive(record: Variant) -> void:
	var was := mine
	mine = Booklet.clean(record)
	if _known:
		var had := Booklet.badges(was)
		var won: Array[String] = []
		for b in Booklet.badges(mine):
			if not had.has(b):
				won.append(b)
		if not won.is_empty():
			badges_won.emit(won)
		if Booklet.level(mine) > Booklet.level(was):
			level_reached.emit(Booklet.level(mine))
	_known = true
	changed.emit()


# --- RPCs -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_booklet() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func booklet_now(record: Variant) -> void:
	if not is_host:
		receive(record)


@rpc("authority", "call_remote", "reliable")
func booklet_counts(counts: Variant) -> void:
	if not is_host and counts is Dictionary:
		receive({"sets": mine.sets, "counts": counts})


func _players() -> Dictionary:
	if players_info.is_valid():
		return players_info.call()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.is_online():
		return mm.players
	return {BuildingController.LOCAL_PLAYER_ID: {}}  # (a world opened straight from the editor)


func _id_of(peer: int) -> String:
	var p: Variant = _players().get(peer)
	var id := str((p as Dictionary).get("id", "")) if p is Dictionary else ""
	return NO_ID if id == "" and peer == BuildingController.LOCAL_PLAYER_ID else id


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
