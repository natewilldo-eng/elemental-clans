class_name StorageSync
extends Node
## S5-27: what is in the chests the players have built (BlockLibrary.CHEST). The HOST keeps it all; anyone may look
## in any chest, several at once, and everyone looking sees each change. (The old chests found in ruins are
## StructureSync's.)
##
##   C -> H   req_storage_open(cell)             look inside
##   C -> H   req_storage_move(from, to, amount)  move a slot of the chest being looked in, or of the pack (0: all of it)
##   C -> H   req_storage_send(from)             that whole stack to the other side
##   C -> H   req_storage_tidy()                 S20-1: put what is in the chest in order
##   C -> H   req_storage_stow()                 S20-1: everything in the pack (not the hotbar) that the chest has some of goes in
##   C -> H   req_storage_close()                done looking
##   H -> C   storage_now(cell, contents)        what is in it: on opening, and at each change while looking
##   H -> C   storage_shut(why)                  it cannot be looked in (any more): ERRORS
##
## Slots are numbered through: 0..53 the player's pack (from 36 on only with a pack on their back, S6-13), then the chest's own from CHEST_FROM.
## S19-1: two chests side by side are one double chest (BlockLibrary.CHEST_LEFT, CHEST_RIGHT). Each half keeps its own things here, by its cell;
## whoever looks in either sees both, the left one's slots first.
## A chest with something in it cannot be broken (BuildingController.keep_block), so nothing in one is ever lost.

## On this peer: the chest it looks in has `contents` now.
signal contents_changed
## On this peer: the chest was shut by the host. `why`: "" or one of ERRORS.
signal shut(why: String)

const SLOTS := 27
const CHEST_FROM := Inventory.SLOT_COUNT + Inventory.MAX_ROOM
## From the eyes to the middle of the chest.
const REACH := 6.5
const MAX_CHESTS := 4096
const CHECK_SECONDS := 0.5
const ERRORS := {"too_far": "storage.too_far", "gone": "storage.gone", "too_many": "storage.too_many"}

var is_host := true
var building: BuildingController
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already (EditSync.allow_rate)? Optional.
var allow: Callable
## Optional (tests), as in the other syncs: Callable(peer, method, args).
var transport: Callable
## HOST. cell -> Inventory, of every chest somebody has put something in.
var chests: Dictionary = {}
## HOST. peer -> the cell of the chest they look in.
var looking: Dictionary = {}
## This peer: the chest it looks in (Vector3i), or null, and what is in it.
var open_cell: Variant = null
var contents: Inventory
var _asked: Variant = null  # the chest it wants to look in: news of others (one just closed) comes too late

var _since_check := 0.0


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	contents = Inventory.new(building.registry, SLOTS)
	if not is_host:
		return
	building.keep_block = why_kept
	building.block_changed.connect(_on_block_changed)
	load_saved(saved)
	var mm := get_node_or_null("/root/MultiplayerManager") if is_inside_tree() else null
	if mm != null:
		mm.peer_left.connect(func(peer: int) -> void: looking.erase(peer))


## HOST. "chest_full" while the chest at `cell` holds anything, else "".
func why_kept(cell: Vector3i) -> String:
	if not chests.has(cell) or (chests[cell] as Inventory).is_empty():
		return ""
	var both := halves(cell)
	return "chest_full" if both.size() < 2 else "chest_top_full" if both[0] == cell else "chest_bottom_full"


## HOST. S19-1: the cells of the chest at `cell`: itself, or both halves of a double one, the left one first.
func halves(cell: Vector3i) -> Array[Vector3i]:
	var to := BlockLibrary.chest_mate(building.block_at(cell))
	if to == Vector3i.ZERO or BlockLibrary.chest_mate(building.block_at(cell + to)) != -to:
		return [cell]
	var out: Array[Vector3i] = [cell, cell + to]
	if BlockLibrary.run_start(building.block_at(cell)) == BlockLibrary.CHEST_RIGHT:
		out.reverse()
	return out


## HOST. What is in the chest at `cell`, both halves in one, as Inventory.to_dict().
func _all_in(cell: Vector3i) -> Dictionary:
	var out := {}
	for half in halves(cell):
		var d := _inside(half).to_dict()
		if out.is_empty():
			out = d
		else:
			(out.slots as Array).append_array(d.slots)
	return out


## HOST. What the chest or half at `cell` holds.
func _inside(cell: Vector3i) -> Inventory:
	if not chests.has(cell):
		_keep(cell, Inventory.new(building.registry, SLOTS))
	return chests[cell]


# --- This peer --------------------------------------------------------------------------------------

func request_open(cell: Vector3i) -> void:
	_asked = cell
	if is_host:
		handle_open(BuildingController.LOCAL_PLAYER_ID, cell)
	else:
		_send(1, &"req_storage_open", [cell])


func request_move(from: int, to: int, amount: int = 0) -> void:
	if is_host:
		handle_move(BuildingController.LOCAL_PLAYER_ID, from, to, amount)
	else:
		_send(1, &"req_storage_move", [from, to, amount])


func request_send(from: int) -> void:
	if is_host:
		handle_send(BuildingController.LOCAL_PLAYER_ID, from)
	else:
		_send(1, &"req_storage_send", [from])


func request_tidy() -> void:
	if is_host:
		handle_tidy(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_storage_tidy", [])


func request_stow() -> void:
	if is_host:
		handle_stow(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_storage_stow", [])


## This peer has stopped looking.
func close() -> void:
	_asked = null
	if open_cell == null:
		return
	open_cell = null
	if is_host:
		looking.erase(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_storage_close", [])


func receive_now(cell: Variant, d: Variant) -> void:
	if not cell is Vector3i or not d is Dictionary or _asked != cell:
		return
	open_cell = cell
	var double: bool = d.get("slots") is Array and (d.slots as Array).size() > SLOTS
	contents.replace_with(Inventory.from_dict(d, building.registry, SLOTS * 2 if double else SLOTS))
	contents_changed.emit()


func receive_shut(why: Variant) -> void:
	open_cell = null
	_asked = null
	shut.emit(str(why))


# --- Host -------------------------------------------------------------------------------------------

## HOST. `peer` opens the chest at `cell`. Returns "" or why not (ERRORS, "malformed").
func handle_open(peer: int, cell: Variant) -> String:
	if not cell is Vector3i:
		return "malformed"
	var why := _why_not(peer, cell)
	if why == "" and chests.size() >= MAX_CHESTS and halves(cell).any(func(c: Vector3i) -> bool: return not chests.has(c)):
		why = "too_many"
	if why != "":
		looking.erase(peer)
		_tell(peer, &"storage_shut", [why])
		return why
	looking[peer] = cell
	_tell(peer, &"storage_now", [cell, _all_in(cell)])
	return ""


## HOST. Returns whether anything moved.
func handle_move(peer: int, from: Variant, to: Variant, amount: Variant = 0) -> bool:
	if not from is int or not to is int or not amount is int or not _may_reach_in(peer):
		return false
	var a := _side(peer, from)
	var b := _side(peer, to)
	return (a[0] as Inventory).move_to(a[1], b[0], b[1], amount)


## HOST. The whole stack in `from` goes to the other side. Returns whether any of it did.
func handle_send(peer: int, from: Variant) -> bool:
	return from is int and _may_reach_in(peer) and _send_over(peer, from)


## HOST. S20-1: the chest `peer` looks in is put in order. Returns whether anything moved.
func handle_tidy(peer: int) -> bool:
	return _may_reach_in(peer) and Inventory.tidy(halves(looking[peer]).map(_inside))


## HOST. S20-1: all in the pack of `peer` that the chest has some of already goes in, as far as there is room; what is in the hotbar,
## and tools, stay. Returns whether anything did.
func handle_stow(peer: int) -> bool:
	if not _may_reach_in(peer):
		return false
	var pack: Inventory = building.inventories[peer]
	var into := halves(looking[peer]).map(_inside)
	var any := false
	for i in range(Inventory.HOTBAR_SIZE, pack.slot_count()):
		var item := str(pack.slot(i).get("item", ""))
		if item != "" and building.registry.uses(item) == 0 and into.any(func(half: Inventory) -> bool: return half.count(item) > 0):
			any = _send_over(peer, i) or any
	return any


func _send_over(peer: int, from: int) -> bool:
	var a := _side(peer, from)
	var source: Inventory = a[0]
	if from >= CHEST_FROM:
		return source.send_to(a[1], building.inventories[peer])
	var item := str(source.slot(a[1]).get("item", ""))
	var into := halves(looking[peer]).map(_inside)
	if into.size() > 1 and (into[0] as Inventory).count(item) == 0 and (into[1] as Inventory).count(item) > 0:
		into.reverse()  # (to more of the same)
	var any := false
	for half: Inventory in into:
		any = source.send_to(a[1], half) or any
	return any


func handle_close(peer: int) -> void:
	looking.erase(peer)


## [the inventory slot number `i` belongs to, its index there]; the inventory checks the index.
func _side(peer: int, i: int) -> Array:
	if i < CHEST_FROM:
		return [building.inventories[peer], i]
	var both := halves(looking[peer])
	var half := clampi((i - CHEST_FROM) / SLOTS, 0, both.size() - 1)
	return [_inside(both[half]), i - CHEST_FROM - half * SLOTS]


## True if `peer` looks in a chest that is still there and near, and does not ask too fast. If it is not, it is shut.
func _may_reach_in(peer: int) -> bool:
	if not looking.has(peer) or building.inventories.get(peer) == null or (allow.is_valid() and not allow.call(peer)):
		return false
	return _still_looking(peer)


func _still_looking(peer: int) -> bool:
	var why := _why_not(peer, looking[peer])
	if why != "":
		looking.erase(peer)
		_tell(peer, &"storage_shut", [why])
	return why == ""


func _why_not(peer: int, cell: Vector3i) -> String:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) \
			or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH:
		return "too_far"
	return "" if BlockLibrary.is_chest(building.block_at(cell)) else "gone"


func _process(delta: float) -> void:
	if not is_host or looking.is_empty():
		return
	_since_check += delta
	if _since_check >= CHECK_SECONDS:
		_since_check = 0.0
		for peer: int in looking.keys():
			_still_looking(peer)  # (walked or was carried away: it shuts)


func _keep(cell: Vector3i, inv: Inventory) -> void:
	chests[cell] = inv
	inv.changed.connect(_tell_lookers.bind(cell))


func _tell_lookers(cell: Vector3i) -> void:
	var both := halves(cell)
	for peer: int in looking.keys():
		if looking.get(peer) in both:
			_tell(peer, &"storage_now", [looking[peer], _all_in(cell)])


## The chest at `cell` was broken (it was empty), built, or joined to another or taken from it.
func _on_block_changed(cell: Vector3i, old: int, new: int) -> void:
	var to := BlockLibrary.chest_mate(old)
	if to != Vector3i.ZERO and BlockLibrary.chest_mate(building.block_at(cell + to)) == -to:  # the half that is left is a chest of its own
		building.change_chest(cell + to, BlockLibrary.CHEST + BlockLibrary.way_of(old))
	if BlockLibrary.is_chest(new) and BlockLibrary.is_chest(old):
		_tell_lookers(cell)
		return
	if BlockLibrary.is_chest(new) or not chests.has(cell):
		return
	chests.erase(cell)
	for peer: int in looking.keys():
		if looking[peer] == cell:
			_still_looking(peer)


## HOST. [{pos: [x, y, z], items: Inventory.to_dict()}] of every chest with something in it, saved as "storage".
func to_save() -> Array:
	var out: Array = []
	for cell: Vector3i in chests:
		if not (chests[cell] as Inventory).is_empty():
			out.append({"pos": [cell.x, cell.y, cell.z], "items": (chests[cell] as Inventory).to_dict()})
	return out


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	if not d is Array:
		return
	for e: Variant in d:
		if chests.size() >= MAX_CHESTS or not e is Dictionary or not e.get("items") is Dictionary or not e.get("pos") is Array:
			continue
		var p: Array = e.pos
		if p.size() != 3 or not p.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
			continue
		_keep(Vector3i(int(p[0]), int(p[1]), int(p[2])), Inventory.from_dict(e.items, building.registry, SLOTS))


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_storage_open(cell: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_open(sender, cell)


@rpc("any_peer", "call_remote", "reliable")
func req_storage_move(from: Variant, to: Variant, amount: Variant) -> void:
	if is_host:
		handle_move(multiplayer.get_remote_sender_id(), from, to, amount)


@rpc("any_peer", "call_remote", "reliable")
func req_storage_send(from: Variant) -> void:
	if is_host:
		handle_send(multiplayer.get_remote_sender_id(), from)


@rpc("any_peer", "call_remote", "reliable")
func req_storage_tidy() -> void:
	if is_host:
		handle_tidy(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_storage_stow() -> void:
	if is_host:
		handle_stow(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_storage_close() -> void:
	if is_host:
		handle_close(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func storage_now(cell: Variant, d: Variant) -> void:
	receive_now(cell, d)


@rpc("authority", "call_remote", "reliable")
func storage_shut(why: Variant) -> void:
	receive_shut(why)


func _tell(peer: int, method: StringName, args: Array) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID and not transport.is_valid():
		if method == &"storage_now":
			receive_now(args[0], args[1])
		else:
			receive_shut(args[0])
	else:
		_send(peer, method, args)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
