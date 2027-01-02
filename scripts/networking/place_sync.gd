class_name PlaceSync
extends Node
## Coming back where you left off: the HOST remembers where each player last stood and which way they
## faced (by player ID, saved with the world as "places"), and puts them back there when the world is
## opened again or they rejoin. A player new to the world starts at the spawn.
##
##   C -> H   req_place()          my world is ready: where was I?
##   H -> C   place_is(at, yaw)    there (Vector3), or null: the spawn
##   C -> H   placed()             I stand there now: remember me from here on
##
## Until a peer has said `placed`, what is saved for them is left alone: their body still stands at the
## spawn. Ending in mid-air (a glide, a jump) brings them back on the ground below (safe_spot).

## On this peer: stand at `at` (a Vector3) facing `yaw`, or at the spawn if null.
signal place_known(at: Variant, yaw: float)

const CHECK_SECONDS := 1.0
const MAX_PLAYERS_SAVED := 256
## A body moved by its own peer shows here a little later than its `placed`.
const SETTLE_SECONDS := 2.0

var is_host := true
var local_peer := 1
## HOST. player ID -> {pos: Vector3, yaw: float}.
var places: Dictionary = {}
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(cell: Vector3i) -> int: the block there, loaded or not.
var block_at: Callable
## HOST. The lowest and highest y anyone can build at.
var min_y := Underhaven.BOTTOM
var max_y := 319
## Optional (tests), as in HealthSync.
var transport: Callable
var players_info: Callable

var _following: Dictionary = {}  # HOST. peer -> seconds until their place is remembered
var _since_check := 0.0


func setup(host_mode: int) -> void:
	is_host = host_mode == 1


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(func(peer: int) -> void: _following.erase(peer))


func _process(delta: float) -> void:
	if is_host:
		tick(delta)


## The local player is in the world: place_known follows (at once on the host).
func request() -> void:
	if is_host:
		var p := place_of(local_peer)
		receive_place(p.get("pos"), p.get("yaw", 0.0))
	else:
		_send(1, &"req_place", [])


## This peer's answer from the host.
func receive_place(at: Variant, yaw: Variant) -> void:
	var there: bool = at is Vector3 and (at as Vector3).is_finite() and yaw is float and is_finite(yaw)
	place_known.emit(at if there else null, float(yaw) if there else 0.0)
	if is_host:
		handle_placed(local_peer)
	else:
		_send(1, &"placed", [])


# --- Host -----------------------------------------------------------------------------------------

## HOST. Remembers where everyone who has been placed stands.
func tick(delta: float) -> void:
	_since_check += delta
	if _since_check < CHECK_SECONDS:
		return
	for peer: int in _following:
		_following[peer] = maxf(float(_following[peer]) - _since_check, 0.0)
		var body: Variant = player_for.call(peer) if player_for.is_valid() else null
		if float(_following[peer]) <= 0.0 and body is Node3D and is_instance_valid(body) and (body as Node3D).is_inside_tree():
			remember(peer, (body as Node3D).global_position, (body as Node3D).global_rotation.y)
	_since_check = 0.0


## HOST. `peer` stands at `pos`.
func remember(peer: int, pos: Vector3, yaw: float) -> void:
	var pid := _pid(peer)
	if pid == "" or not pos.is_finite() or pos.y < min_y or (not places.has(pid) and places.size() >= MAX_PLAYERS_SAVED):
		return
	places[pid] = {"pos": pos, "yaw": yaw}


## HOST. Where `peer` comes back: {pos, yaw}, or {} for the spawn.
func place_of(peer: int) -> Dictionary:
	var p: Dictionary = places.get(_pid(peer), {})
	if p.is_empty():
		return {}
	var at: Variant = safe_spot(p.pos)
	return {"pos": at, "yaw": float(p.yaw)} if at is Vector3 else {}


## HOST. The nearest place to `pos` in its column where a player can stand: up out of blocks that have
## been built there since, or down to the ground (or water) under a glide. Null if there is none.
func safe_spot(pos: Vector3) -> Variant:
	if not block_at.is_valid():
		return pos
	var x := floori(pos.x)
	var z := floori(pos.z)
	var y := clampi(floori(pos.y + 0.05), min_y + 1, max_y - 2)
	if not (_open(x, y, z) and _open(x, y + 1, z)):
		while y < max_y - 2 and not (_open(x, y, z) and _open(x, y + 1, z)):
			y += 1
		return Vector3(pos.x, y + 0.05, pos.z) if _open(x, y, z) and _open(x, y + 1, z) else null
	var from := y
	while y > min_y and _open(x, y - 1, z) and not BlockLibrary.is_water(block_at.call(Vector3i(x, y, z))):
		y -= 1
	if y <= min_y:
		return null  # nothing under it
	return Vector3(pos.x, (pos.y if y == from else float(y)) + 0.05, pos.z)


func _open(x: int, y: int, z: int) -> bool:
	return BlockLibrary.walk_through(block_at.call(Vector3i(x, y, z)))


func handle_request(sender: int) -> void:
	_following.erase(sender)
	var p := place_of(sender)
	_send(sender, &"place_is", [p.get("pos"), p.get("yaw", 0.0)])


func handle_placed(sender: int) -> void:
	_following[sender] = SETTLE_SECONDS


## HOST. {player ID: [x, y, z, yaw]}, saved as "places".
func to_save() -> Dictionary:
	var out := {}
	for pid: String in places:
		var p: Vector3 = places[pid].pos
		out[pid] = [p.x, p.y, p.z, places[pid].yaw]
	return out


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	places = {}
	if not d is Dictionary:
		return
	for pid: Variant in d:
		var c: Variant = d[pid]
		if pid is String and GameSettings.is_valid_id(pid) and c is Array and (c as Array).size() == 4 and places.size() < MAX_PLAYERS_SAVED \
				and (c as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(v)):
			places[pid] = {"pos": Vector3(c[0], c[1], c[2]), "yaw": float(c[3])}


# --- RPCs -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_place() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func placed() -> void:
	if is_host:
		handle_placed(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func place_is(at: Variant, yaw: Variant) -> void:
	if not is_host:
		receive_place(at, yaw)


func _pid(peer: int) -> String:
	var info: Dictionary = {}
	if players_info.is_valid():
		info = players_info.call()
	elif is_inside_tree():
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			info = mm.players
	var entry: Variant = info.get(peer)
	return str(entry.get("id", "")) if entry is Dictionary else ""


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
