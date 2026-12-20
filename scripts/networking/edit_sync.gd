class_name EditSync
extends Node
## Network side of block building (docs/EDIT_PROTOCOL.md): moves edit requests to the host and
## deltas back out. All rules live in BuildingController / WorldEditLog; this node only carries
## their dictionaries and keeps each player's inventory on the host.
##
##   C -> H  req_edit(x, y, z, block_id)    host takes the player from the sender id
##   H -> all edit_delta(delta)             every accepted edit, the host's own included
##   H -> C  edit_rejected(error)           only to the player who asked
##   H -> C  inventory_sync(inventory dict) that player's inventory after it changed
##
## The world adds it (named "EditSync") from its first frame, so clients can receive at once, and
## calls attach() when the BuildingController exists.

## Host drops edit requests above this rate per player (docs/EDIT_PROTOCOL.md).
const MAX_EDITS_PER_SEC := 30
## Height of the player's eyes above their feet (the Head node in player.tscn).
const EYE_HEIGHT := 1.6

## Client: an earlier delta is missing; T5 adds the resync that recovers from this.
signal resync_needed(have_seq: int)

var building: BuildingController
## HOST: Callable(peer_id) -> Node3D (that player's body, or null). Server-side reach checks use it.
var player_for: Callable
## HOST: Callable() -> Inventory, a new player's starting inventory.
var new_inventory: Callable
## CLIENT: copy of our inventory as the host last sent it (shown by the hotbar).
var local_inventory: Inventory

var _pending_deltas: Array = []
var _pending_inventory: Variant = null
var _rate: Dictionary = {}  # peer_id -> [window_start_msec, count]


## Connects to the world's BuildingController once it exists.
func attach(p_building: BuildingController) -> void:
	building = p_building
	if multiplayer.is_server():
		building.edit_applied.connect(_broadcast)
		var mm := _mm()
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: add_player(id))
			mm.peer_left.connect(remove_player)
			for id in mm.players:
				if id != multiplayer.get_unique_id():
					add_player(id)
	else:
		building.send_request = func(pos: Vector3i, block_id: int) -> void:
			req_edit.rpc_id(1, pos.x, pos.y, pos.z, block_id)
		local_inventory = Inventory.new(building.registry)
		if _pending_inventory != null:
			inventory_sync(_pending_inventory)
		for d in _pending_deltas:
			_receive(d)
		_pending_deltas.clear()


## HOST. Gives peer `id` a starting inventory and sends it to them.
func add_player(id: int) -> void:
	if building.inventories.has(id):
		return
	var inv: Inventory = new_inventory.call()
	building.inventories[id] = inv
	inv.changed.connect(_send_inventory.bind(id))
	_send_inventory(id)


## HOST. Forgets a player who left.
func remove_player(id: int) -> void:
	building.inventories.erase(id)
	_rate.erase(id)


## HOST. True if `id` may make another edit now (at most MAX_EDITS_PER_SEC per second).
func allow_rate(id: int, now_msec: int) -> bool:
	var w: Array = _rate.get(id, [now_msec, 0])
	if now_msec - int(w[0]) >= 1000:
		w = [now_msec, 0]
	if int(w[1]) >= MAX_EDITS_PER_SEC:
		_rate[id] = w
		return false
	w[1] = int(w[1]) + 1
	_rate[id] = w
	return true


## HOST. Handles one client request. Returns the BuildingController result (for tests).
func handle_request(sender: int, x: Variant, y: Variant, z: Variant, block_id: Variant) -> Dictionary:
	var mm := _mm()
	if building == null or mm == null or not mm.players.has(sender):
		return {"ok": false, "error": "not_joined"}
	if not (x is int and y is int and z is int and block_id is int):
		return {"ok": false, "error": "malformed"}
	if not allow_rate(sender, Time.get_ticks_msec()):
		print("EditSync: peer %d is editing too fast; dropped" % sender)
		return {"ok": false, "error": "too_fast"}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return {"ok": false, "error": "no_player"}
	var eye := body.global_position + Vector3(0, EYE_HEIGHT, 0)
	return building.host_edit(sender, Vector3i(x, y, z), block_id, eye, building.inventories.get(sender))


# --- RPCs ---

## C -> H. Never trusts anything but the sender id the network layer reports.
@rpc("any_peer", "call_remote", "reliable")
func req_edit(x: Variant, y: Variant, z: Variant, block_id: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var r := handle_request(sender, x, y, z, block_id)
	if not r.ok and r.error != "not_joined":
		edit_rejected.rpc_id(sender, str(r.error))


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func edit_delta(delta: Dictionary) -> void:
	if building == null:
		_pending_deltas.append(delta)  # arrived before the seed; apply after attach()
		return
	_receive(delta)


## H -> C. Our request was refused.
@rpc("authority", "call_remote", "reliable")
func edit_rejected(error: String) -> void:
	print("EditSync: edit refused (%s)" % error)
	if building != null:
		building.edit_rejected.emit(error)


## H -> C. Our inventory, as the host has it.
@rpc("authority", "call_remote", "reliable")
func inventory_sync(d: Dictionary) -> void:
	if local_inventory == null:
		_pending_inventory = d
		return
	local_inventory.replace_with(Inventory.from_dict(d, building.registry))


func _send_inventory(id: int) -> void:
	var inv: Inventory = building.inventories.get(id)
	if inv != null and multiplayer.get_peers().has(id):
		inventory_sync.rpc_id(id, inv.to_dict())


func _receive(delta: Dictionary) -> void:
	var r := building.receive_delta(delta)
	if r.get("need_resync", false):
		push_warning("EditSync: missed edits (%s, have seq %d); rejoin to catch up until T5 adds resync" % [r.error, building.edit_log.seq])
		resync_needed.emit(building.edit_log.seq)


## HOST. Sends an accepted delta to every joined client.
func _broadcast(delta: Dictionary) -> void:
	var mm := _mm()
	if mm == null:
		return
	for id in mm.players:
		if id != multiplayer.get_unique_id():
			edit_delta.rpc_id(id, delta)


func _mm() -> Node:
	return get_node_or_null("/root/MultiplayerManager")
