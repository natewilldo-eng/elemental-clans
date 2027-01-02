class_name MapSync
extends Node
## S20-2: the map (MapPanel). The land everybody has seen is drawn on one map that all share: the HOST marks the squares around each
## player as they go (further from high up, hardly any under the ground) and saves them ("map"). Each player may also put one flag of
## their own on it, which their compass shows (kept by player ID).
##
##   C -> H   req_map()                a guest who is ready asks for it
##   C -> H   req_map_flag(at)         put my flag at `at` (Vector2: x, z), or take it away (null)
##   H -> C   map_all(tiles)           all that has been seen: [[x, z, bits], ...] (MapDrawing)
##   H -> C   map_seen(tiles)          the same for the tiles that have changed
##   H -> C   map_flag(at)             this player's own flag, or null

## Every peer: `tiles` (Array[Vector2i]) have changed.
signal changed(tiles: Array)
signal flag_changed

const CHECK_SECONDS := 0.5
## How far a player on the ground sees (blocks), and the most from high up.
const SIGHT := 88.0
const FAR_SIGHT := 220.0
## Under the ground: only what is right over them.
const BELOW_SIGHT := 30.0
const MAX_TILES := 20000
const MAX_FLAGS := 256

var is_host := true
var world_seed := 0
var building: BuildingController
## HOST. Callable() -> Dictionary: peer -> body (Node3D) of everybody who is here.
var bodies: Callable
## HOST. Callable(peer) -> String: their player ID.
var id_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Every peer: tile -> 64 bits.
var seen: Dictionary = {}
## Every peer: this player's own flag (Vector2), or null.
var flag: Variant = null
## HOST. Player ID -> Vector2.
var flags: Dictionary = {}

var _since := 0.0
var _asked := false
var _listeners: Dictionary = {}
var _stood: Dictionary = {}  # peer -> where they stood when it was last worked out


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1


func _ready() -> void:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null:
		mm.peer_left.connect(func(peer: int) -> void:
			_listeners.erase(peer)
			_stood.erase(peer))


func _process(delta: float) -> void:
	if building == null:
		return
	if not is_host:
		if not _asked:
			_asked = true
			_send(1, &"req_map", [])
		return
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		check()


## HOST. Marks what everybody can see from where they are now.
func check() -> void:
	var here: Dictionary = bodies.call() if bodies.is_valid() else {}
	var news: Array[Vector2i] = []
	for peer: int in here:
		var body: Variant = here[peer]
		if not body is Node3D or not is_instance_valid(body):
			continue
		var pos := (body as Node3D).global_position
		if _stood.has(peer) and (_stood[peer] as Vector3).distance_to(pos) < 6.0:
			continue
		_stood[peer] = pos
		if pos.y < Underhaven.FROM:
			continue  # (the map is of the land above)
		for t in MapDrawing.see(seen, Vector2(pos.x, pos.z), sight_from(world_seed, pos)):
			if not news.has(t):
				news.append(t)
	if news.is_empty():
		return
	changed.emit(news)
	for peer: int in _listeners:
		_send(peer, &"map_seen", [_packed(news)])


## How far somebody at `pos` sees.
static func sight_from(p_seed: int, pos: Vector3) -> float:
	var ground := TerrainGenerator.height_at(p_seed, floori(pos.x), floori(pos.z))
	if pos.y < ground - 5.0:
		return BELOW_SIGHT
	return clampf(SIGHT + (pos.y - TerrainGenerator.SEA_LEVEL - 14.0) * 1.6, SIGHT, FAR_SIGHT)


func _packed(tiles: Array) -> Array:
	return tiles.map(func(t: Vector2i) -> Array: return [t.x, t.y, int(seen[t])])


## This player puts their flag at `at` (Vector2), or takes it away (null).
func request_flag(at: Variant) -> void:
	if is_host:
		handle_flag(BuildingController.LOCAL_PLAYER_ID, at)
	else:
		_send(1, &"req_map_flag", [at])


## HOST. Returns whether it was done.
func handle_flag(peer: int, at: Variant) -> bool:
	var pid := str(id_for.call(peer)) if id_for.is_valid() else ""
	if pid == "" or not (at == null or (at is Vector2 and (at as Vector2).is_finite() and (at as Vector2).length() < 1000000.0)):
		return false
	if at == null:
		flags.erase(pid)
	elif flags.has(pid) or flags.size() < MAX_FLAGS:
		flags[pid] = at
	else:
		return false
	_tell_flag(peer)
	return true


func _tell_flag(peer: int) -> void:
	var at: Variant = flags.get(str(id_for.call(peer)) if id_for.is_valid() else "")
	if peer == BuildingController.LOCAL_PLAYER_ID:
		receive_flag(at)
	else:
		_send(peer, &"map_flag", [at])


## HOST. `peer` asks for the whole map.
func handle_request(peer: int) -> void:
	_listeners[peer] = true
	_send(peer, &"map_all", [_packed(seen.keys())])
	_tell_flag(peer)


func receive(tiles: Variant, all: bool) -> void:
	if not tiles is Array:
		return
	if all:
		seen = {}
	var news: Array[Vector2i] = []
	for e: Variant in tiles:
		if e is Array and (e as Array).size() == 3 and (e as Array).all(func(v: Variant) -> bool: return v is int):
			var t := Vector2i(e[0], e[1])
			seen[t] = int(seen.get(t, 0)) | int(e[2])
			news.append(t)
	changed.emit(news)


func receive_flag(at: Variant) -> void:
	flag = at if at is Vector2 and (at as Vector2).is_finite() else null
	flag_changed.emit()


# --- Saving -----------------------------------------------------------------------------------------

## HOST. {seen: {"x,z": the bits, in hex}, flags: {player ID: [x, z]}}, saved as "map".
func to_save() -> Dictionary:
	var tiles := {}
	for t: Vector2i in seen:
		tiles["%d,%d" % [t.x, t.y]] = "%08x%08x" % [(int(seen[t]) >> 32) & 0xffffffff, int(seen[t]) & 0xffffffff]
	var f := {}
	for pid: String in flags:
		f[pid] = [snappedf(flags[pid].x, 0.1), snappedf(flags[pid].y, 0.1)]
	return {"seen": tiles, "flags": f}


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	seen = {}
	flags = {}
	if d is Dictionary and d.get("seen") is Dictionary:
		for key: Variant in d.seen:
			var at := str(key).split(",")
			var bits: Variant = d.seen[key]
			if at.size() == 2 and at[0].is_valid_int() and at[1].is_valid_int() and bits is String and (bits as String).length() == 16 \
					and (bits as String).is_valid_hex_number() and seen.size() < MAX_TILES:
				seen[Vector2i(int(at[0]), int(at[1]))] = ((bits as String).left(8).hex_to_int() << 32) | (bits as String).right(8).hex_to_int()
	if d is Dictionary and d.get("flags") is Dictionary:
		for pid: Variant in d.flags:
			var at: Variant = d.flags[pid]
			if pid is String and GameSettings.is_valid_id(pid) and at is Array and at.size() == 2 and flags.size() < MAX_FLAGS \
					and (at as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
				flags[pid] = Vector2(at[0], at[1])
	if is_host and is_inside_tree():
		_tell_flag(BuildingController.LOCAL_PLAYER_ID)


## HOST. A world from before there was a map: what is around the places somebody has found, `spots` (Vector2), and around all
## that has been built.
func remember(spots: Array) -> void:
	for at: Vector2 in spots:
		MapDrawing.see(seen, at, SIGHT)
	var many := {}
	for chunk: Vector3i in building.edit_log.chunk_keys():
		for cell: Vector3i in building.edit_log.chunk_edits(chunk):
			var c := MapDrawing.cell_of(Vector2(cell.x, cell.z))
			many[c] = int(many.get(c, 0)) + 1
	for c: Vector2i in many:
		if int(many[c]) >= 12:  # (a grown sapling or a flower that spread is no place)
			MapDrawing.see(seen, (Vector2(c) + Vector2.ONE * 0.5) * MapDrawing.CELL, SIGHT)


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_map() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and not _listeners.has(sender):
		handle_request(sender)


@rpc("any_peer", "call_remote", "reliable")
func req_map_flag(at: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(sender)):
		handle_flag(sender, at)


@rpc("authority", "call_remote", "reliable")
func map_all(tiles: Variant) -> void:
	receive(tiles, true)


@rpc("authority", "call_remote", "reliable")
func map_seen(tiles: Variant) -> void:
	receive(tiles, false)


@rpc("authority", "call_remote", "reliable")
func map_flag(at: Variant) -> void:
	receive_flag(at)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
