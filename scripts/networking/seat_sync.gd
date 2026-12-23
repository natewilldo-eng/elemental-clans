class_name SeatSync
extends Node
## S6-8: sitting on chairs (BlockLibrary.is_chair). The HOST keeps who sits where, one to a chair; every peer shows
## them sitting. Whoever sits looks about freely and gets up with E or the jump key; they are up at once when the
## chair is gone. Nothing is saved: on joining, everybody stands.
##
##   C -> H   req_sit(cell), req_rise(), req_seats()    sit down; get up; a guest who is ready asks who sits
##   H -> C   seats_now([[peer, cell], ...])            everyone who sits, at each change

## From the eyes to the middle of the chair.
const REACH := 6.5
## Where a player's feet are, above the bottom of the chair, for them to sit on its seat (PlayerBody lowers them).
const SEAT_UP := 0.06
const CHECK_SECONDS := 0.5
const MAX_SEATS := 64

var building: BuildingController
var is_host := true
## Callable(peer) -> Node3D: that player's body, or null. HOST.
var player_for: Callable
## Callable() -> Dictionary: peer -> body, of every player here (every peer).
var bodies: Callable
## Callable() -> PlayerController: this peer's own player, or null.
var local_player: Callable
## HOST. Callable(peer) -> bool: they are busy (in the jeep, in bed). Optional.
var busy: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Peer -> the chair (Vector3i) they sit on.
var seats: Dictionary = {}
## This peer's number (tests set it).
var me_id := 0

var _mine: Variant = null
var _came_from := Vector3.ZERO
var _asked_up := false
var _since := 0.0


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1
	if me_id == 0:
		me_id = BuildingController.LOCAL_PLAYER_ID if is_host else multiplayer.get_unique_id()
	if not is_host:
		_send(1, &"req_seats", [])
		return
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null:
		mm.peer_left.connect(handle_rise)


func sitting() -> bool:
	return _mine is Vector3i


func request_sit(cell: Vector3i) -> void:
	if sitting():
		return
	if is_host:
		handle_sit(me_id, cell)
	else:
		_send(1, &"req_sit", [cell])


func request_rise() -> void:
	if not sitting() or _asked_up:
		return
	_asked_up = true
	if is_host:
		handle_rise(me_id)
	else:
		_send(1, &"req_rise", [])


## HOST. Returns "" or why not: "malformed", "gone", "taken", "too_far", "busy".
func handle_sit(peer: int, cell: Variant) -> String:
	if not cell is Vector3i:
		return "malformed"
	if not BlockLibrary.is_chair(building.block_at(cell)):
		return "gone"
	if cell in seats.values():
		return "taken"
	if seats.has(peer) or seats.size() >= MAX_SEATS or (busy.is_valid() and busy.call(peer)):
		return "busy"
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) \
			or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH:
		return "too_far"
	seats[peer] = cell
	_tell()
	return ""


func handle_rise(peer: int) -> void:
	if seats.erase(peer):
		_tell()


func _tell() -> void:
	var list := _list()
	for peer: int in building.inventories:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, &"seats_now", [list])
	_refresh()


func _list() -> Array:
	return seats.keys().map(func(peer: int) -> Array: return [peer, seats[peer]])


func receive_seats(list: Variant) -> void:
	if not list is Array or (list as Array).size() > MAX_SEATS:
		return
	var now := {}
	for e: Variant in list:
		if e is Array and (e as Array).size() == 2 and e[0] is int and e[1] is Vector3i:
			now[e[0]] = e[1]
	seats = now
	_refresh()


## What follows from who sits where, on every peer.
func _refresh() -> void:
	var me := _me()
	if me == null:
		return
	var cell: Variant = seats.get(me_id)
	if cell == _mine:
		return
	if cell is Vector3i:
		if not sitting():
			_came_from = me.global_position
		_mine = cell
		_asked_up = false
		me.start_riding(facing(building.block_at(cell)))
	else:
		var chair: Vector3i = _mine
		_mine = null
		me.on_chair = false
		if me.riding:  # (not if they were taken elsewhere meanwhile)
			me.stop_riding(stand_at(chair, _came_from))


## Which way somebody on chair block `id` looks (radians): away from its back.
static func facing(id: int) -> float:
	var back := BlockLibrary.DIRS[BlockLibrary.way_of(id)]
	return atan2(back.x, back.z)


## Where the feet of somebody on the chair at `cell` are.
static func seat_at(cell: Vector3i) -> Vector3:
	return Vector3(cell) + Vector3(0.5, SEAT_UP, 0.5)


## Where to stand on getting up from the chair at `cell`: in front of it if there is room and a floor, or beside or
## behind it, else back at `from`.
func stand_at(cell: Vector3i, from: Vector3) -> Vector3:
	var way := BlockLibrary.way_of(building.block_at(cell)) if BlockLibrary.is_chair(building.block_at(cell)) else 0
	var order: Array[Vector3i] = [-BlockLibrary.DIRS[way]]
	for d in BlockLibrary.DIRS:
		if not d in order:
			order.append(d)
	for d in order:
		var c := cell + d
		if BlockLibrary.walk_through(building.block_at(c)) and BlockLibrary.walk_through(building.block_at(c + Vector3i.UP)) \
				and BuildingController.is_solid(building.block_at(c + Vector3i.DOWN)):
			return Vector3(c) + Vector3(0.5, 0.05, 0.5)
	return from


func _process(delta: float) -> void:
	if building == null:
		return
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and all[peer] is PlayerController:
			(all[peer] as PlayerController).on_chair = seats.has(peer)
	var me := _me()
	if me != null and sitting():
		if me.riding:
			me.global_position = seat_at(_mine)
		else:  # taken elsewhere (woke in their bed, went to another player)
			me.on_chair = false
			request_rise()
	if not is_host or seats.is_empty():
		return
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		for peer: int in seats.keys():
			if not BlockLibrary.is_chair(building.block_at(seats[peer])):
				handle_rise(peer)


func _unhandled_input(event: InputEvent) -> void:
	if sitting() and event.is_action_pressed("jump") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		request_rise()
		get_viewport().set_input_as_handled()


func _me() -> PlayerController:
	var me: Variant = local_player.call() if local_player.is_valid() else null
	return me as PlayerController if is_instance_valid(me) else null


@rpc("any_peer", "call_remote", "reliable")
func req_sit(cell: Variant) -> void:
	if is_host and building != null and building.inventories.has(multiplayer.get_remote_sender_id()):
		handle_sit(multiplayer.get_remote_sender_id(), cell)


@rpc("any_peer", "call_remote", "reliable")
func req_rise() -> void:
	if is_host and building != null:
		handle_rise(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_seats() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"seats_now", [_list()])


@rpc("authority", "call_remote", "reliable")
func seats_now(list: Variant) -> void:
	if building != null:
		receive_seats(list)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
