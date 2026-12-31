class_name EditSync
extends Node
## Network side of block building (docs/EDIT_PROTOCOL.md): moves edit requests to the host and
## deltas back out, sends joiners the world, and repairs clients that missed a delta. All rules
## live in BuildingController / WorldEditLog; this node only carries their dictionaries and keeps
## each player's inventory on the host.
##
##   C -> H   req_edit(x, y, z, block_id, held slot)   host takes the player from the sender id
##   H -> all edit_delta(delta)             every accepted edit, the host's own included
##   H -> C   edit_rejected(error)          only to the player who asked
##   H -> C   inventory_sync(dict)          that player's inventory after it changed
##   C -> H   req_bag(slot)                S6-13: put on the pack in that slot, or (-1) take off the one worn
##   C -> H   req_move_slot(from, to, amount)  (0: all of it) rearrange our own inventory (Inventory.move); refused
##                                          moves are answered with inventory_sync, so the view is right
##   H -> C   snapshot_packet(packet)       the whole edit log on join (header first, in order)
##   C -> H   resync(have_seq)              "I missed something": host sends the missing deltas
##   H -> C   resync_done()                 end of a resync answer
##
## Client states: DOWNLOADING (deltas are buffered until the snapshot is complete), then LIVE.
## The world adds this node (named "EditSync") from its first frame, so clients can receive at
## once, and calls attach() when the BuildingController exists.

## Host drops edit requests above this rate per player (docs/EDIT_PROTOCOL.md).
const MAX_EDITS_PER_SEC := 30
## Height of the player's eyes above their feet (the Head node in player.tscn).
const EYE_HEIGHT := 1.6


## Where the eyes of the player whose body is `body` are: higher on the back of a hearthback (S25-4).
static func eye_of(body: Node3D) -> Vector3:
	return body.global_position + Vector3(0, EYE_HEIGHT + ((body as PlayerController).lifted() if body is PlayerController else 0.0), 0)


## Host answers at most one resync per player in this time.
const RESYNC_COOLDOWN_MSEC := 1000
## Client asks again if a gap is still there this long after its last resync request.
const RESYNC_RETRY_MSEC := 2000
const SNAPSHOT_EDITS_PER_PACKET := 2000

enum State { DOWNLOADING, LIVE }

## Client: the snapshot is in and buffered deltas are applied; the world may be drawn now.
signal went_live
## HOST. S6-13: `peer` wears another pack, or none (or came in with one on).
signal bag_changed(peer: int)
## Client: the snapshot from the host could not be used. `error` is a WorldEditLog code.
signal snapshot_failed(error: String)
## Client: an earlier delta is missing; a resync was requested.
signal resync_requested(have_seq: int)

var building: BuildingController
## True on the host (or single player). Set by attach().
var is_host := true
var state := State.DOWNLOADING
## HOST: Callable(peer_id) -> Node3D (that player's body, or null). Server-side reach checks use it.
var player_for: Callable
## HOST: Callable() -> Inventory, a new player's starting inventory.
var new_inventory: Callable
## HOST: guests' inventories by player ID. Kept when a guest leaves and saved with the world
## (WorldSaver), so a guest who comes back, in this session or after Continue, gets theirs back.
## A guest without a player ID (tests) is not kept.
var guest_inventories: Dictionary = {}
## CLIENT: copy of our inventory as the host last sent it (shown by the hotbar).
var local_inventory: Inventory
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests connect
## two EditSyncs in one process with it).
var transport: Callable

var awaiting_resync := false
var _resync_sent_msec := 0
var _snapshot: Array = []
var _pending_deltas: Array = []
var _pending_inventory: Variant = null
var _rate: Dictionary = {}  # peer_id -> [window_start_msec, count]
var _last_resync: Dictionary = {}  # peer_id -> msec
var _drop_next: Dictionary = {}  # peer_id -> true (debug: skip that peer's next delta)


## Connects to the world's BuildingController once it exists. `host_mode`: 1 host, 0 client,
## -1 (default) decide from the multiplayer peer.
func attach(p_building: BuildingController, host_mode: int = -1) -> void:
	building = p_building
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	if is_host:
		state = State.LIVE
		building.edit_applied.connect(_broadcast)
		var mm := _mm()
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: add_player(id))
			mm.peer_left.connect(remove_player)
			for id in mm.players:
				if id != multiplayer.get_unique_id():
					add_player(id)
		return
	building.send_request = func(pos: Vector3i, block_id: int, held: int) -> void:
		_send(1, &"req_edit", [pos.x, pos.y, pos.z, block_id, held])
	building.send_toggle = func(cell: Vector3i) -> void:
		_send(1, &"req_toggle", [cell.x, cell.y, cell.z])
	building.send_work = func(cell: Vector3i, held: int, down: bool) -> void:
		_send(1, &"req_work", [cell, held, down])
	local_inventory = Inventory.new(building.registry)
	if _pending_inventory != null:
		inventory_sync(_pending_inventory)
	_try_finish_snapshot()


## HOST. A player joined: in this same frame (docs/EDIT_PROTOCOL.md, join step 2) they are already
## in the broadcast set, so sending the snapshot now means they miss nothing. Also gives them their
## inventory: the one kept for their player ID, or a starting one.
func add_player(id: int) -> void:
	send_snapshot(id)
	if building.inventories.has(id):
		return
	var pid := _player_id(id)
	var inv: Inventory = guest_inventories.get(pid) if pid != "" else null
	if inv == null:
		inv = new_inventory.call()
		if pid != "":
			guest_inventories[pid] = inv
			inv.changed.connect(_on_guest_inventory_changed.bind(pid))
		else:
			inv.changed.connect(_send_inventory.bind(id))
	building.inventories[id] = inv
	_send_inventory(id)
	if inv.bag != "":
		bag_changed.emit(id)


## HOST. The kept guest inventories as save data: player ID -> Inventory.to_dict().
func guest_inventories_to_save() -> Dictionary:
	var out := {}
	for pid: String in guest_inventories:
		out[pid] = (guest_inventories[pid] as Inventory).to_dict()
	return out


## HOST. Takes the kept guest inventories from a save (WorldSaver.guest_inventories_from). Call
## before any guest joins.
func load_guest_inventories(inventories: Dictionary) -> void:
	for pid: String in inventories:
		var inv: Inventory = inventories[pid]
		guest_inventories[pid] = inv
		inv.changed.connect(_on_guest_inventory_changed.bind(pid))


## HOST. Forgets a player who left. (Their inventory stays in guest_inventories.)
func remove_player(id: int) -> void:
	building.inventories.erase(id)
	_rate.erase(id)
	_last_resync.erase(id)
	_drop_next.erase(id)


## HOST. Sends the whole edit log to `id`.
func send_snapshot(id: int) -> void:
	for p in building.edit_log.snapshot_packets(SNAPSHOT_EDITS_PER_PACKET):
		_send(id, &"snapshot_packet", [p])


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
func handle_request(sender: int, x: Variant, y: Variant, z: Variant, block_id: Variant, held: Variant = -1) -> Dictionary:
	if building == null or not _is_joined(sender):
		return {"ok": false, "error": "not_joined"}
	if not (x is int and y is int and z is int and block_id is int and held is int):
		return {"ok": false, "error": "malformed"}
	if not allow_rate(sender, Time.get_ticks_msec()):
		print("EditSync: peer %d is editing too fast; dropped" % sender)
		return {"ok": false, "error": "too_fast"}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return {"ok": false, "error": "no_player"}
	var eye := eye_of(body)
	return building.host_edit(sender, Vector3i(x, y, z), block_id, eye, building.inventories.get(sender), held)


## HOST. A client asks to open or shut the door or gate at (x, y, z) (S4-2). Checked like an edit:
## joined, well-formed, not too fast, within reach. Returns the BuildingController result.
func handle_toggle(sender: int, x: Variant, y: Variant, z: Variant) -> Dictionary:
	if building == null or not _is_joined(sender):
		return {"ok": false, "error": "not_joined"}
	if not (x is int and y is int and z is int):
		return {"ok": false, "error": "malformed"}
	if not allow_rate(sender, Time.get_ticks_msec()):
		return {"ok": false, "error": "too_fast"}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return {"ok": false, "error": "no_player"}
	return building.host_toggle(sender, Vector3i(x, y, z), eye_of(body))


## HOST. A client uses the tool in slot `held` on the block at `cell` (S6-21). Checked like an edit.
func handle_work(sender: int, cell: Variant, held: Variant, down: Variant = false) -> Dictionary:
	if building == null or not _is_joined(sender):
		return {"ok": false, "error": "not_joined"}
	if not (cell is Vector3i and held is int and down is bool):
		return {"ok": false, "error": "malformed"}
	if not allow_rate(sender, Time.get_ticks_msec()):
		return {"ok": false, "error": "too_fast"}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return {"ok": false, "error": "no_player"}
	return building.host_work(sender, cell, eye_of(body), building.inventories.get(sender), held, down)


## Moves inventory slot `from` onto `to` for the local player (the inventory screen). The host does
## it at once; a client asks the host, and the result arrives as inventory_sync.
func request_move(from: int, to: int, amount: int = 0) -> void:
	if is_host:
		if building.inventory != null:
			building.inventory.move(from, to, amount)
	else:
		_send(1, &"req_move_slot", [from, to, amount])


## S6-13: the local player puts on the pack in `slot`, or (-1) takes off the one they wear.
func request_bag(slot: int) -> void:
	if is_host:
		if building.inventory != null and (building.inventory.take_off() if slot < 0 else building.inventory.put_on(slot)):
			bag_changed.emit(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_bag", [slot])


## HOST. `sender` puts a pack on or takes it off. Returns whether they did.
func handle_bag(sender: int, slot: Variant) -> bool:
	if building == null or not _is_joined(sender) or not slot is int:
		return false
	var inv: Inventory = building.inventories.get(sender)
	if inv == null or not allow_rate(sender, Time.get_ticks_msec()) or not (inv.take_off() if slot < 0 else inv.put_on(slot)):
		return false
	bag_changed.emit(sender)
	return true


## HOST. `sender` asks to move a slot in their own inventory. Returns whether it moved.
func handle_move(sender: int, from: Variant, to: Variant, amount: Variant = 0) -> bool:
	if building == null or not _is_joined(sender) or not (from is int and to is int and amount is int):
		return false
	var inv: Inventory = building.inventories.get(sender)
	if inv == null or not allow_rate(sender, Time.get_ticks_msec()):
		return false
	return inv.move(from, to, amount)


## HOST. Answers `resync(have_seq)` from `sender`: the deltas after have_seq, or a full snapshot
## when the journal no longer reaches back that far. Returns "deltas", "snapshot" or "ignored".
func handle_resync(sender: int, have_seq: Variant, now_msec: int) -> String:
	if building == null or not _is_joined(sender) or not have_seq is int:
		return "ignored"
	if now_msec - int(_last_resync.get(sender, -RESYNC_COOLDOWN_MSEC)) < RESYNC_COOLDOWN_MSEC:
		return "ignored"
	_last_resync[sender] = now_msec
	var missing: Variant = building.edit_log.edits_since(have_seq)
	if missing == null:
		print("EditSync: peer %d is too far behind (seq %d); sending a full snapshot" % [sender, have_seq])
		send_snapshot(sender)
		return "snapshot"
	print("EditSync: resending %d edit(s) to peer %d" % [(missing as Array).size(), sender])
	for d in missing:
		_send(sender, &"edit_delta", [d])
	_send(sender, &"resync_done", [])
	return "deltas"


## HOST, debug: skip the next delta to `id`, so that client detects a gap and resyncs.
func drop_next(id: int) -> void:
	_drop_next[id] = true


## HOST. Joined peers other than the host itself (the broadcast set).
func clients() -> Array:
	var mm := _mm()
	var out: Array = []
	if mm != null:
		for id in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	out.sort()
	return out


# --- RPCs ---

## C -> H. Never trusts anything but the sender id the network layer reports.
@rpc("any_peer", "call_remote", "reliable")
func req_edit(x: Variant, y: Variant, z: Variant, block_id: Variant, held: Variant) -> void:
	if not is_host:
		return
	var sender := _sender()
	var r := handle_request(sender, x, y, z, block_id, held)
	if not r.ok and r.error != "not_joined":
		_send(sender, &"edit_rejected", [str(r.error)])


## C -> H. Use a shovel or a builder's hammer on a block (S6-21).
@rpc("any_peer", "call_remote", "reliable")
func req_work(cell: Variant, held: Variant, down: Variant) -> void:
	if not is_host:
		return
	var sender := _sender()
	var r := handle_work(sender, cell, held, down)
	if not r.ok and r.error != "not_joined":
		_send(sender, &"edit_rejected", [str(r.error)])


## C -> H. Open or shut a door or gate (S4-2).
@rpc("any_peer", "call_remote", "reliable")
func req_toggle(x: Variant, y: Variant, z: Variant) -> void:
	if not is_host:
		return
	var sender := _sender()
	var r := handle_toggle(sender, x, y, z)
	if not r.ok and r.error != "not_joined":
		_send(sender, &"edit_rejected", [str(r.error)])


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_bag(slot: Variant) -> void:
	if is_host and not handle_bag(_sender(), slot):
		_send_inventory(_sender())


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_move_slot(from: Variant, to: Variant, amount: Variant) -> void:
	if not is_host:
		return
	var sender := _sender()
	if not handle_move(sender, from, to, amount):
		_send_inventory(sender)  # put their view right


## C -> H. The client missed a delta.
@rpc("any_peer", "call_remote", "reliable")
func resync(have_seq: Variant) -> void:
	if is_host:
		handle_resync(_sender(), have_seq, Time.get_ticks_msec())


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func edit_delta(delta: Dictionary) -> void:
	if building == null or state != State.LIVE:
		_pending_deltas.append(delta)  # downloading: apply once the snapshot is in
		return
	_receive(delta)


## H -> C. One packet of the host's edit log; a header starts a new download.
@rpc("authority", "call_remote", "reliable")
func snapshot_packet(packet: Dictionary) -> void:
	if packet.get("kind") == "header":
		_snapshot = [packet]
		state = State.DOWNLOADING
	elif not _snapshot.is_empty():
		_snapshot.append(packet)
	_try_finish_snapshot()


## H -> C. The host has sent everything we asked for.
@rpc("authority", "call_remote", "reliable")
func resync_done() -> void:
	awaiting_resync = false
	if building != null:
		print("EditSync: resync done (seq %d)" % building.edit_log.seq)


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


# --- Internals ---

## Client: once every packet the header announced is here (and the controller exists), loads the
## log, applies the deltas that arrived meanwhile, and goes LIVE.
func _try_finish_snapshot() -> void:
	if building == null or _snapshot.is_empty():
		return
	var expected := WorldEditLog.int_or(_snapshot[0].get("packet_count"), -1)
	if _snapshot.size() - 1 < expected:
		return
	var r := WorldEditLog.from_packets(_snapshot)
	_snapshot = []
	if r.ok and str(r.log.world_seed) != str(building.edit_log.world_seed):
		r = {"ok": false, "error": "wrong_seed"}
	if not r.ok:
		push_warning("EditSync: could not use the host's world (%s)" % r.error)
		snapshot_failed.emit(str(r.error))
		return
	building.load_log(r.log)
	awaiting_resync = false
	var was_live := state == State.LIVE
	state = State.LIVE
	print("EditSync: world downloaded (seq %d, %d edits)" % [r.log.seq, r.log.edit_count()])
	var buffered := _pending_deltas
	_pending_deltas = []
	for d in buffered:
		_receive(d)  # duplicates of what the snapshot had are ignored
	if not was_live:
		went_live.emit()


func _receive(delta: Dictionary) -> void:
	var r := building.receive_delta(delta)
	if not r.get("need_resync", false):
		return
	var now := Time.get_ticks_msec()
	if not awaiting_resync or now - _resync_sent_msec >= RESYNC_RETRY_MSEC:
		awaiting_resync = true
		_resync_sent_msec = now
		var have := building.edit_log.seq
		push_warning("EditSync: missed edits (%s, have seq %d); asking the host" % [r.error, have])
		resync_requested.emit(have)
		_send(1, &"resync", [have])


func _send_inventory(id: int) -> void:
	var inv: Inventory = building.inventories.get(id)
	if inv != null and (transport.is_valid() or multiplayer.get_peers().has(id)):
		_send(id, &"inventory_sync", [inv.to_dict()])


## HOST. Sends an accepted delta to every joined client.
func _broadcast(delta: Dictionary) -> void:
	for id in clients():
		if _drop_next.erase(id):
			print("EditSync: debug: not sending edit #%d to peer %d" % [delta.seq, id])
			continue
		_send(id, &"edit_delta", [delta])


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	else:
		callv(&"rpc_id", [peer, method] + args)


func _sender() -> int:
	return multiplayer.get_remote_sender_id()


## HOST. A kept guest inventory changed: send it to that guest if they are in the game.
func _on_guest_inventory_changed(pid: String) -> void:
	var mm := _mm()
	var peer: int = mm.peer_with_id(pid) if mm != null else 0
	if peer != 0 and building.inventories.get(peer) == guest_inventories.get(pid):
		_send_inventory(peer)


## A peer's player ID, or "" if unknown or unusable.
func _player_id(id: int) -> String:
	var mm := _mm()
	if mm == null or not mm.players.has(id):
		return ""
	var v: Variant = mm.players[id].get("id", "")
	return v if GameSettings.is_valid_id(v) else ""


func _is_joined(id: int) -> bool:
	var mm := _mm()
	return mm != null and mm.players.has(id)


func _mm() -> Node:
	return get_node_or_null("/root/MultiplayerManager")
