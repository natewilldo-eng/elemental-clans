class_name AccessorySync
extends Node
## S5-19: what players have won and wear. The host keeps the list (AccessoryStore) and checks every change;
## how everyone is dressed goes out with their look (MultiplayerManager.people).
##
##   C -> H   req_accessories()            my world is ready: what is mine?
##   C -> H   req_wear(id, on)             put one on, or take it off
##   H -> C   accessories_owned(owned, worn, paints)   that player's own lists, when they change
## The world adds this node (named "AccessorySync") from its first frame and calls attach() later.

## This player's own list changed (`mine`, `worn`).
signal changed

var is_host := true
## HOST. Null: nobody can win or wear anything.
var store: AccessoryStore
## This player's own, from the host.
var mine: Array[String] = []
var worn: Array[String] = []
## S5-38: the paints for the jeep this player has won.
var paints: Array[String] = []
## Callable(peer) -> String: that player's ID ("" if they are not in the game).
var player_id_for: Callable
## HOST. Callable(peer): tells everyone how that player is dressed now.
var show_everyone: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable


func attach(p_store: AccessoryStore, host_mode: int = -1) -> void:
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	store = p_store
	if is_host:
		tell(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_accessories", [])


## The local player puts `id` on or takes it off.
func request_wear(id: String, on: bool) -> void:
	if is_host:
		handle_wear(BuildingController.LOCAL_PLAYER_ID, id, on)
	else:
		_send(1, &"req_wear", [id, on])


## HOST. Returns true if `peer` may, and did.
func handle_wear(peer: int, id: Variant, on: Variant) -> bool:
	var who := _id(peer)
	if store == null or who == "" or not id is String or not on is bool or not store.wear(who, id, on):
		return false
	tell(peer)
	return true


## HOST. Tells `peer` what is theirs, and everyone how they are dressed.
func tell(peer: int) -> void:
	var who := _id(peer)
	if store == null or who == "":
		return
	if peer == BuildingController.LOCAL_PLAYER_ID:
		_take(store.owned(who), store.worn(who), store.paints(who))
	else:
		_send(peer, &"accessories_owned", [Array(store.owned(who)), Array(store.worn(who)), Array(store.paints(who))])
	if show_everyone.is_valid():
		show_everyone.call(peer)


# --- RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func req_accessories() -> void:
	if is_host:
		tell(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_wear(id: Variant, on: Variant) -> void:
	if is_host:
		handle_wear(multiplayer.get_remote_sender_id(), id, on)


@rpc("authority", "call_remote", "reliable")
func accessories_owned(owned: Variant, p_worn: Variant, p_paints: Variant) -> void:
	_take(Accessories.clean(owned), Accessories.clean_worn(p_worn), JeepPaints.clean_list(p_paints))


# --- Internals ---

func _take(owned: Array[String], p_worn: Array[String], p_paints: Array[String]) -> void:
	mine = owned
	paints = p_paints
	worn = p_worn
	changed.emit()


func _id(peer: int) -> String:
	return str(player_id_for.call(peer)) if player_id_for.is_valid() else ""


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	else:
		callv(&"rpc_id", [peer, method] + args)
