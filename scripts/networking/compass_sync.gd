class_name CompassSync
extends Node
## Finding your way (S4-14): which landmarks each player has found, and who is in the game, for the
## compass bar (CompassBar).
##
## The HOST decides: a few times a second it looks where every player stands, and the first time one
## comes within reach of a landmark (Landmarks.reached) it remembers that for their player ID (saved
## with the world, see to_save()) and tells them. Each peer keeps only its own finds and the roster.
##
##   C -> H   req_compass()            once this peer's world is ready: "send me my finds and the roster"
##   H -> C   compass_known(ids)       everything this player has found before (in this world)
##   H -> C   compass_found(id)        this player has just found landmark `id`
##   H -> C   compass_rumors(ids, new)  S12-4: the places this player has only heard of (all of them); `new`: the one just told, or ""
##   H -> C   compass_home(at)         the bed this player last slept in (Vector3), or null without one
##   H -> all compass_roster(roster)   who is in the game: {peer: [name, colour (html)]}, sent again
##                                     when someone joins or leaves
##
## Debug: /found shows your finds; /found all (host, debug builds) finds them all.

## On this peer: the local player has just found landmark `id` (the bar says so).
signal discovered(id: String)
## On this peer: somebody has just told the player here of landmark `id` (S12-4).
signal rumored(id: String)
## On this peer: the finds were loaded (joining, or a loaded world).
signal known_changed
## On this peer: someone joined or left.
signal roster_changed

## How often the host looks where everyone stands (seconds).
const CHECK_SECONDS := 0.5
## Most players whose finds are kept (a family world never gets near this).
const MAX_PLAYERS_SAVED := 256
## A player has at most this many rumors to follow at a time.
const MOST_RUMORS := 3

var landmarks: Array = []
var world_seed := 0
var is_host := true
## This peer's finds: landmark id -> true.
var mine: Dictionary = {}
## Who is in the game: peer -> {name: String, color: Color}.
var roster: Dictionary = {}
## This peer's home, the bed its player last slept in: Vector3, or null.
var home: Variant = null
## HOST. Every player's finds: player ID -> [landmark ids] (saved).
var found: Dictionary = {}
## HOST. What each player has heard of and not found: player ID -> [landmark ids] (saved as "rumors"). And this peer's own, id -> where to go.
var rumors: Dictionary = {}
var my_rumors: Dictionary = {}
## HOST. Peers that asked (they get roster updates).
var listeners: Dictionary = {}

## Optional Callable(peer, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable() -> Dictionary {peer: {name, id}} (tests). Otherwise MultiplayerManager.players.
var players_info: Callable
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> Variant: where that player's bed is (Vector3), or null (HealthSync.wake_point).
var home_for: Callable
## This peer's own id (1 on the host).
var local_peer := 1

var _since_check := 0.0
var _homes: Dictionary = {}  # HOST. peer -> the home it was last told


## `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer.
func setup(p_seed: int, host_mode: int = -1) -> void:
	world_seed = p_seed
	landmarks = Landmarks.all(world_seed)
	if host_mode >= 0:
		is_host = host_mode == 1
	elif is_inside_tree():
		is_host = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()  # (known once in the tree)
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host:
		if mm != null:
			mm.peer_joined.connect(func(_id: int, _n: String) -> void: broadcast_roster())
			mm.peer_left.connect(func(id: int) -> void:
				listeners.erase(id)
				_homes.erase(id)
				broadcast_roster())
		broadcast_roster()
	else:
		_send(1, &"req_compass", [])


func _process(delta: float) -> void:
	if not is_host:
		return
	_since_check += delta
	if _since_check >= CHECK_SECONDS:
		_since_check = 0.0
		check_players()
		check_homes()


# --- Host -----------------------------------------------------------------------------------------

## HOST. Looks where every player stands (player_for) and records what they have reached.
func check_players() -> void:
	if not player_for.is_valid():
		return
	for peer: int in _players():
		var body: Variant = player_for.call(peer)
		if body is Node3D and is_instance_valid(body):
			check_player(peer, (body as Node3D).global_position)


## HOST. Player `peer` stands at `pos`: the landmarks they reach for the first time are recorded for
## their player ID and they are told. Returns those landmark ids.
func check_player(peer: int, pos: Vector3) -> Array[String]:
	var pid := _id_of(peer)
	if pid == "":
		return []
	var have := {}
	for id: Variant in found.get(pid, []):
		have[str(id)] = true
	var new := Landmarks.reached(landmarks + Landmarks.around(world_seed, pos), pos, have)
	if new.is_empty():
		return new
	if not found.has(pid):
		if found.size() >= MAX_PLAYERS_SAVED:
			return []
		found[pid] = []
	for id in new:
		(found[pid] as Array).append(id)
		if peer == local_peer:
			receive_found(id)
		else:
			_send(peer, &"compass_found", [id])
		if (rumors.get(pid, []) as Array).has(id):
			(rumors[pid] as Array).erase(id)
			_tell_rumors(peer, "")
	return new


## HOST. S12-4: `peer` has been told of landmark `id`. False if they know of it already.
func add_rumor(peer: int, id: String) -> bool:
	var pid := _id_of(peer)
	if pid == "" or (found.get(pid, []) as Array).has(id) or (rumors.get(pid, []) as Array).has(id) or open_rumors(peer) >= MOST_RUMORS \
			or (not rumors.has(pid) and rumors.size() >= MAX_PLAYERS_SAVED):
		return false
	if not rumors.has(pid):
		rumors[pid] = []
	(rumors[pid] as Array).append(id)
	_tell_rumors(peer, id)
	return true


## HOST. How many places `peer` has heard of and not found.
func open_rumors(peer: int) -> int:
	return (rumors.get(_id_of(peer), []) as Array).size()


func _tell_rumors(peer: int, new: String) -> void:
	var ids: Array = (rumors.get(_id_of(peer), []) as Array).duplicate()
	if peer == local_peer:
		receive_rumors(ids, new)
	else:
		_send(peer, &"compass_rumors", [ids, new])


## HOST. Takes saved rumors (rumors, as saved), skipping anything malformed.
func load_rumors(d: Variant) -> void:
	rumors = {}
	if d is Dictionary:
		for pid: Variant in d:
			if pid is String and GameSettings.is_valid_id(pid) and d[pid] is Array and rumors.size() < MAX_PLAYERS_SAVED:
				var ids: Array = []
				for id: Variant in d[pid]:
					if id is String and not ids.has(id) and not (found.get(pid, []) as Array).has(id) and ids.size() < MOST_RUMORS and Rumors.entrance(world_seed, id).is_finite():
						ids.append(id)
				rumors[pid] = ids
	receive_rumors(rumors.get(_id_of(local_peer), []), "")


## HOST. Tells every player whose home has changed (a new bed slept in, or theirs broken).
func check_homes() -> void:
	if not home_for.is_valid():
		return
	for peer: int in _players():
		var at: Variant = home_for.call(peer)
		if at == _homes.get(peer):
			continue
		_homes[peer] = at
		if peer == local_peer:
			receive_home(at)
		else:
			_send(peer, &"compass_home", [at])


## HOST. `sender` asked for its finds and the roster.
func handle_request(sender: int) -> void:
	listeners[sender] = true
	_send(sender, &"compass_known", [(found.get(_id_of(sender), []) as Array).duplicate()])
	if open_rumors(sender) > 0:
		_tell_rumors(sender, "")
	_homes.erase(sender)  # (their home is sent at the next check)
	broadcast_roster()


## HOST. Who is in the game: {peer: [name, colour html]}.
func make_roster() -> Dictionary:
	var out := {}
	var info := _players()
	for peer: int in info:
		var p: Dictionary = info[peer]
		out[peer] = [str(p.get("name", "")), CompassMath.color_for(str(p.get("id", ""))).to_html(false)]
	return out


## HOST. Sends the roster to everyone who asked, and uses it here.
func broadcast_roster() -> void:
	var r := make_roster()
	receive_roster(r)
	for peer: int in listeners:
		_send(peer, &"compass_roster", [r])


## HOST. The finds to save: {player ID: [landmark ids]}.
func to_save() -> Dictionary:
	return found.duplicate(true)


## HOST. Takes saved finds (anything malformed is skipped) and this player's own from them.
func load_saved(d: Variant) -> void:
	found = {}
	if d is Dictionary:
		for pid: Variant in d:
			if found.size() >= MAX_PLAYERS_SAVED:
				break
			if pid is String and GameSettings.is_valid_id(pid) and d[pid] is Array:
				var ids: Array = []
				for id: Variant in d[pid]:
					if id is String and not ids.has(id):
						ids.append(id)
				found[pid] = ids
	receive_known(found.get(_id_of(local_peer), []))


# --- Every peer -----------------------------------------------------------------------------------

## This player's finds, from the host.
func receive_known(ids: Variant) -> void:
	mine = {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and not Landmarks.find(world_seed, landmarks, id).is_empty():
				mine[id] = true
	known_changed.emit()


## This player has just found `id`.
func receive_found(id: Variant) -> void:
	if not id is String or mine.has(id) or Landmarks.find(world_seed, landmarks, id).is_empty():
		return
	mine[id] = true
	discovered.emit(id)


## What this player has heard of, from the host.
func receive_rumors(ids: Variant, new: Variant) -> void:
	my_rumors = {}
	if ids is Array:
		for id: Variant in ids:
			if id is String and my_rumors.size() < MOST_RUMORS:
				var at := Rumors.entrance(world_seed, id)
				if at.is_finite():
					my_rumors[id] = at
	if new is String and my_rumors.has(new):
		rumored.emit(new)


## Where this player's home is, from the host (null: none).
func receive_home(at: Variant) -> void:
	home = at if at is Vector3 and (at as Vector3).is_finite() else null


## Who is in the game, from the host.
func receive_roster(r: Variant) -> void:
	roster = {}
	if r is Dictionary:
		for peer: Variant in r:
			var e: Variant = r[peer]
			if (peer is int) and e is Array and (e as Array).size() == 2:
				roster[peer] = {"name": str(e[0]), "color": Color.from_string(str(e[1]), Color.WHITE)}
	roster_changed.emit()


## The landmarks this player has found, as Landmarks.all gives them: those near spawn in list order,
## then those of the wider world.
func found_landmarks() -> Array:
	var out := landmarks.filter(func(l: Dictionary) -> bool: return mine.has(l.id))
	for id: String in mine:
		var p := Landmarks.far(world_seed, id)
		if not p.is_empty():
			out.append(p)
	return out


# --- RPCs -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_compass() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func compass_known(ids: Variant) -> void:
	if not is_host:
		receive_known(ids)


@rpc("authority", "call_remote", "reliable")
func compass_found(id: Variant) -> void:
	if not is_host:
		receive_found(id)


@rpc("authority", "call_remote", "reliable")
func compass_rumors(ids: Variant, new: Variant) -> void:
	if not is_host:
		receive_rumors(ids, new)


@rpc("authority", "call_remote", "reliable")
func compass_home(at: Variant) -> void:
	if not is_host:
		receive_home(at)


@rpc("authority", "call_remote", "reliable")
func compass_roster(r: Variant) -> void:
	if not is_host:
		receive_roster(r)


func _players() -> Dictionary:
	if players_info.is_valid():
		return players_info.call()
	if not is_inside_tree():
		return {}  # still being set up
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm.players if mm != null else {}


func _id_of(peer: int) -> String:
	var p: Variant = _players().get(peer)
	return str((p as Dictionary).get("id", "")) if p is Dictionary else ""


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
