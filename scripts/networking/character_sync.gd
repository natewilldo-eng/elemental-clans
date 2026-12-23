class_name CharacterSync
extends Node
## S6-11: playing on as yourself from another computer. A player is known by the ID their copy of the game keeps
## (GameSettings.local_player_id), so on another PC they are somebody new. Here a guest says who they are, the person at
## the HOST says yes or no, and on a yes the guest's copy takes over that ID, name and look, and joins again. What their
## computer called itself before is kept there, so it can go back to that.
##
##   C -> H   req_characters()                    who has played here and is away?
##   H -> C   characters_now(names)
##   C -> H   req_become(index)                   I am that one (an index into the names last sent)
##   H -> C   become(id, name, look)              yes. Only ever sent after a yes at the host
##   H -> C   character_told(key, name)           what became of it (TOLD)

## On a guest: who could be chosen.
signal names_came(names: Array)
signal message(text: String)
## On the host: a guest asks to be `name` (or, with "", the question is over).
signal question(who: String, name: String)
## On the host: nobody will be the player with this ID any more (they became somebody else).
signal renounced(id: String)
## On a guest: it is somebody else now; join again.
signal switched(p_name: String)

const MAX_KNOWN := 64
const ASK_SECONDS := 60.0
const NO_SECONDS := 20.0
const TOLD := {"asked": "character.asked", "no": "character.no", "no_answer": "character.no_answer", "here": "character.here", "busy": "character.busy",
	"wait": "character.wait"}
## What this computer called itself before (settings).
const BEFORE := "character_before"

var is_host := true
## HOST. Callable() -> Dictionary: who is in the game: {peer: {name, id, look}} (MultiplayerManager.players).
var players: Callable
## HOST. This PC's own player ID: nobody else may be that.
var own_id := ""
## HOST, optional. Callable() -> Dictionary: more names the world remembers: {player ID: name}.
var remembered: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable

## HOST. Player ID -> {name, look: Array}: everybody who has played in this world.
var known: Dictionary = {}
## HOST. The question now: {peer, who, id, name, left}, or {}.
var asking: Dictionary = {}

var _offered: Dictionary = {}  # HOST. peer -> the IDs behind the names they were last sent
var _refused: Dictionary = {}  # HOST. peer -> seconds until they may ask again


func setup(host_mode: int, saved: Variant = null) -> void:
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)


## HOST. Writes down everybody who is here.
func note_players() -> void:
	var here: Dictionary = players.call()
	for peer: int in here:
		var id := str(here[peer].get("id", ""))
		if GameSettings.is_valid_id(id) and id != own_id and (known.has(id) or known.size() < MAX_KNOWN):
			known[id] = {"name": str(here[peer].name), "look": Array(here[peer].get("look", []))}


func _process(delta: float) -> void:
	if is_host:
		tick(delta)


## HOST. Counts down.
func tick(delta: float) -> void:
	for peer: int in _refused.keys():
		_refused[peer] -= delta
		if _refused[peer] <= 0.0:
			_refused.erase(peer)
	if asking.is_empty():
		return
	asking.left -= delta
	if not (players.call() as Dictionary).has(asking.peer):
		_over()
	elif asking.left <= 0.0:
		_say(asking.peer, "no_answer", asking.name)
		_over()


func _over() -> void:
	asking = {}
	question.emit("", "")


## HOST. {player ID: name} of everybody who has played here and is not here now.
func away() -> Dictionary:
	var out: Dictionary = remembered.call() if remembered.is_valid() else {}
	for id: String in known:
		out[id] = known[id].name
	for p: Dictionary in (players.call() as Dictionary).values():
		out.erase(str(p.get("id", "")))
	out.erase(own_id)
	for id: String in out.keys():
		if not GameSettings.is_valid_id(id) or str(out[id]).strip_edges() == "":
			out.erase(id)
	return out


# --- The guest --------------------------------------------------------------------------------------

func request_names() -> void:
	_send(1, &"req_characters", [])


func request_become(index: int) -> void:
	_send(1, &"req_become", [index])


## What this computer was before it became somebody else: {id, name, look}, or {}.
static func before() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.path)
	var v: Variant = cfg.get_value(GameSettings.SECTION, BEFORE, {})
	return v if v is Dictionary and GameSettings.is_valid_id(v.get("id")) else {}


## This computer's player is `id` from now on.
static func take_over(id: String, p_name: String, look: Array) -> void:
	if before().is_empty():  # (the first switch: that is this computer's own)
		GameSettings.set_value(BEFORE, {"id": GameSettings.local_player_id(), "name": GameSettings.saved_name(), "look": Array(PlayerLook.saved())})
	_be(id, p_name, look)


## This computer is again who it was at first. Returns their name.
static func go_back() -> String:
	var b := before()
	if b.is_empty():
		return ""
	_be(b.id, str(b.get("name", "")), b.get("look") if b.get("look") is Array else [])
	GameSettings.set_value(BEFORE, {})
	return GameSettings.saved_name()


static func _be(id: String, p_name: String, look: Array) -> void:
	GameSettings.override_id = ""
	GameSettings.set_value(GameSettings.PLAYER_ID, id)
	GameSettings.save_name(p_name)
	if not look.is_empty():
		PlayerLook.save(PlayerLook.clean(look, id))


# --- The host ---------------------------------------------------------------------------------------

## HOST. Returns the names sent.
func handle_names(peer: int) -> Array:
	var all := away()
	var ids: Array = all.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return str(all[a]).naturalnocasecmp_to(all[b]) < 0)
	_offered[peer] = ids
	var names: Array = ids.map(func(id: String) -> String: return all[id])
	_send(peer, &"characters_now", [names])
	return names


## HOST. Returns what `peer` is told, or "bad".
func handle_become(peer: int, index: Variant) -> String:
	var here: Dictionary = players.call()
	var ids: Array = _offered.get(peer, [])
	if peer == 1 or not here.has(peer) or not index is int or index < 0 or index >= ids.size():
		return "bad"
	var id: String = ids[index]
	var all := away()
	if not all.has(id):
		return _say(peer, "here", "")
	if _refused.has(peer):
		return _say(peer, "wait", all[id])
	if not asking.is_empty() and asking.peer != peer:
		return _say(peer, "busy", all[id])
	asking = {"peer": peer, "who": str(here[peer].name), "id": id, "name": str(all[id]), "left": ASK_SECONDS}
	question.emit(asking.who, asking.name)
	return _say(peer, "asked", all[id])


## HOST. The person at the host answers. Returns "become", "no", "here" or "" (no question).
func reply(yes: bool) -> String:
	if asking.is_empty():
		return ""
	var q := asking
	_over()
	if not yes:
		_refused[q.peer] = NO_SECONDS
		return _say(q.peer, "no", q.name)
	if not away().has(q.id):
		return _say(q.peer, "here", q.name)  # (they came back meanwhile)
	_offered.erase(q.peer)
	var was := str((players.call() as Dictionary)[q.peer].get("id", ""))
	known.erase(was)  # (who they were for a moment is nobody to choose)
	renounced.emit(was)
	_send(q.peer, &"become", [q.id, q.name, known[q.id].look if known.has(q.id) else []])
	return "become"


func _say(peer: int, key: String, who: String) -> String:
	_send(peer, &"character_told", [key, who])
	return key


# --- Saving and messages ----------------------------------------------------------------------------

## HOST. Saved as "characters".
func to_save() -> Dictionary:
	return known.duplicate(true)


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	if not d is Dictionary:
		return
	for id: Variant in d:
		var k: Variant = d[id]
		if GameSettings.is_valid_id(id) and k is Dictionary and k.get("name") is String and known.size() < MAX_KNOWN:
			known[id] = {"name": k.name, "look": Array(PlayerLook.clean(k.get("look"), id)) if k.get("look") is Array and not (k.look as Array).is_empty() else []}


@rpc("any_peer", "call_remote", "reliable")
func req_characters() -> void:
	if is_host and players.is_valid():
		handle_names(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_become(index: Variant) -> void:
	if is_host and players.is_valid():
		handle_become(multiplayer.get_remote_sender_id(), index)


@rpc("authority", "call_remote", "reliable")
func characters_now(names: Variant) -> void:
	if names is Array:
		names_came.emit((names as Array).map(func(n: Variant) -> String: return str(n)))


@rpc("authority", "call_remote", "reliable")
func become(id: Variant, p_name: Variant, look: Variant) -> void:
	if is_host or not GameSettings.is_valid_id(id) or not p_name is String or not look is Array:
		return
	take_over(id, p_name, look)
	switched.emit(p_name)


@rpc("authority", "call_remote", "reliable")
func character_told(key: Variant, who: Variant) -> void:
	if key is String and who is String and TOLD.has(key):
		message.emit(Strings.t(TOLD[key], {"name": who}))


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
