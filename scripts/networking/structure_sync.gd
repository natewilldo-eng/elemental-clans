class_name StructureSync
extends Node3D
## The things inside structures that are not blocks: notes you can read and chests you can open
## (markers in data/structures/*.json). Every peer shows them; the HOST decides about chests.
##
##   C -> H   req_open_chest(key)            host checks the chest is full and the player is next to it
##   H -> C   chest_result(key, error, items) to the player who asked ("" and the loot on success)
##   H -> all chest_opened(key)              the chest is empty now: show it open
##   H -> C   chest_state(keys)              every emptied chest, sent to a player who joins
##
## A chest gives its loot once per world, to whoever opens it first, and stays open (saved through
## WorldSaver.opened_chests). Notes need no network: everyone reads the same text from data/strings.json.
## Chest and note keys are "<structure id>/<marker id>", e.g. "watchtower/chest".

## Emitted on the asking peer when an open request is answered. `error` is "" on success, else one
## of opened | too_far | no_space | unknown | no_player | malformed.
signal chest_finished(key: String, error: String, items: Dictionary)
## Emitted on every peer when a chest becomes empty (or is loaded empty).
signal chest_changed(key: String)

## How close (blocks from the chest's centre) a player must be; the host allows a little more for lag.
const REACH := 4.0
const HOST_REACH_SLACK := 1.5

var building: BuildingController
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Every note and chest: key -> {key, type, marker (from the data), center: Vector3 (world space)}.
var spots: Dictionary = {}
## Emptied chests: key -> true.
var opened: Dictionary = {}

var _lids: Dictionary = {}  # key -> Node3D (the chest's lid)
var _pending_opened: Array = []  # chest_state that arrived before setup()


## Finds the structures of the world made from `world_seed` and builds their notes and chests.
## `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer.
func setup(world_seed: int, p_building: BuildingController, host_mode: int = -1) -> void:
	building = p_building
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		for m in p.structure.markers:
			if m.type != "chest" and m.type != "note":
				continue
			var key := "%s/%s" % [p.id, str(m.get("id", ""))]
			var cell := p.to_world(m.pos)
			spots[key] = {"key": key, "type": m.type, "marker": m, "center": Vector3(cell) + Vector3(0.5, 0.25, 0.5)}
			add_child(_make_chest(key, cell) if m.type == "chest" else _make_note(cell))
	load_opened(_pending_opened)
	_pending_opened = []
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: _send(id, &"chest_state", [opened_keys()]))


## The note or chest the camera is pointing at within REACH, or {} if none. `blocked`:
## Callable(from: Vector3, to: Vector3) -> bool, true if a block hides `to` (null: nothing does).
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := INF
	for key: String in spots:
		var center: Vector3 = spots[key].center
		var v := center - from
		var d := v.dot(forward)
		if d < 0.0 or d > REACH or (v - forward * d).length() > 0.6 or d >= best_d:
			continue
		if blocked.is_valid() and blocked.call(from, center):
			continue
		best = spots[key]
		best_d = d
	return best


## The local player opens chest `key`. The answer arrives as chest_finished.
func request_open(key: String) -> void:
	if is_host:
		var r := handle_open(BuildingController.LOCAL_PLAYER_ID, key)
		chest_finished.emit(key, str(r.error), r.items)
	else:
		_send(1, &"req_open_chest", [key])


## HOST. Opens chest `key` for `sender` if it is still full, they stand next to it and their pack
## has room for everything in it. Returns {ok, error, items}.
func handle_open(sender: int, key: Variant) -> Dictionary:
	if building == null or not key is String:
		return {"ok": false, "error": "malformed", "items": {}}
	var spot: Dictionary = spots.get(key, {})
	if spot.is_empty() or spot.type != "chest":
		return {"ok": false, "error": "unknown", "items": {}}
	if opened.has(key):
		return {"ok": false, "error": "opened", "items": {}}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(sender)
	if body == null or inv == null:
		return {"ok": false, "error": "no_player", "items": {}}
	# Measured from the player's chest height, so standing beside it or on the block above counts.
	if (body.global_position + Vector3(0, 1, 0)).distance_to(spot.center) > REACH + HOST_REACH_SLACK:
		return {"ok": false, "error": "too_far", "items": {}}
	var loot := _loot(spot.marker)
	var sim := inv.duplicate_inventory()
	for item: String in loot:
		if sim.add(item, int(loot[item])) > 0:
			return {"ok": false, "error": "no_space", "items": {}}
	for item: String in loot:
		inv.add(item, int(loot[item]))
	_mark_opened(key)
	for id in _clients():
		_send(id, &"chest_opened", [key])
	return {"ok": true, "error": "", "items": loot}


## Keys of every emptied chest, sorted (saved with the world).
func opened_keys() -> Array:
	var keys := opened.keys()
	keys.sort()
	return keys


## Marks chests from a save (or the host's chest_state) as emptied.
func load_opened(keys: Array) -> void:
	for k: Variant in keys:
		if k is String and spots.has(k):
			_mark_opened(k)


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_open_chest(key: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null or not mm.players.has(sender):
		return
	var r := handle_open(sender, key)
	_send(sender, &"chest_result", [str(key), str(r.error), r.items])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func chest_result(key: String, error: String, items: Dictionary) -> void:
	chest_finished.emit(key, error, items)


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func chest_opened(key: String) -> void:
	if building == null:
		_pending_opened.append(key)
	else:
		_mark_opened(key)


## H -> C, on join.
@rpc("authority", "call_remote", "reliable")
func chest_state(keys: Array) -> void:
	if building == null:
		_pending_opened = keys  # the world is still starting
	else:
		load_opened(keys)


# --- Internals ---

func _mark_opened(key: String) -> void:
	if opened.has(key):
		return
	opened[key] = true
	var lid: Node3D = _lids.get(key)
	if lid != null:
		lid.rotation.x = -1.9  # tipped back on its hinge
	chest_changed.emit(key)


static func _loot(marker: Dictionary) -> Dictionary:
	var out := {}
	var loot: Variant = marker.get("loot")
	if loot is Dictionary:
		for item: Variant in loot:
			var n := JsonUtil.int_or(loot[item], 0)
			if item is String and n > 0:
				out[item] = n
	return out


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	var out: Array = []
	if mm != null:
		for id: int in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	return out


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


## A small wooden chest with iron bands, sitting in the cell (no collision: it never blocks a path).
func _make_chest(key: String, cell: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.33, 0.18)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.25, 0.25, 0.27)
	iron.metallic = 0.6
	iron.roughness = 0.4
	var body := _box(Vector3(0.8, 0.45, 0.55), wood)
	body.position.y = 0.225
	root.add_child(body)
	for x in [-0.3, 0.3]:
		var band := _box(Vector3(0.06, 0.47, 0.57), iron)
		band.position = Vector3(x, 0.225, 0)
		root.add_child(band)
	var hinge := Node3D.new()  # the lid turns about the back edge
	hinge.position = Vector3(0, 0.45, -0.275)
	root.add_child(hinge)
	var lid := _box(Vector3(0.82, 0.16, 0.57), wood)
	lid.position = Vector3(0, 0.08, 0.285)
	hinge.add_child(lid)
	var latch := _box(Vector3(0.1, 0.12, 0.04), iron)
	latch.position = Vector3(0, 0.02, 0.58)
	hinge.add_child(latch)
	_lids[key] = hinge
	return root


## A sheet of old paper lying on the floor, slightly askew, held down by a pebble.
func _make_note(cell: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	root.rotation.y = 0.35
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.9, 0.85, 0.7)
	paper.emission_enabled = true  # a faint glow so it is found in the dim room
	paper.emission = Color(0.9, 0.85, 0.7)
	paper.emission_energy_multiplier = 0.25
	var sheet := _box(Vector3(0.42, 0.015, 0.55), paper)
	sheet.position.y = 0.01
	root.add_child(sheet)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.44, 0.42)
	var pebble := _box(Vector3(0.1, 0.06, 0.08), stone)
	pebble.position = Vector3(0.12, 0.045, -0.18)
	root.add_child(pebble)
	return root


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m
