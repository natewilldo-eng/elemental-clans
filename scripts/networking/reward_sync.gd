class_name RewardSync
extends Node
## Chore rewards over the network (S3-15). When a parent approves a real-world task on a player's
## own computer (BreakTime), that player earns one Sunrise Lantern, a cosmetic found nowhere else.
## The host keeps every inventory, so the player only asks and the host gives it.
##
##   C -> H   req_reward()          host adds one ITEM to that player's pack
##   H -> C   reward_result(error)  "" when it arrived, else no_space | too_many | no_player
##
## The PIN check happens on the player's computer, which the host cannot see, so the host caps
## rewards at MAX_PER_DAY per player (by player ID) per real day.
## The world adds this node (named "RewardSync") from its first frame and calls attach() later.

## Emitted on the asking peer when the host answered (host: at once). `error` is "" on success.
signal reward_finished(error: String)

const ITEM := "sunrise_lantern"
const MAX_PER_DAY := 3

var building: BuildingController
var is_host := true
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable(peer) -> String: that player's ID (MultiplayerManager's by default).
var player_id_for: Callable
## Optional Callable() -> String: today's date (tests).
var today: Callable

var _given: Dictionary = {}  # player ID -> [date, count]


## `host_mode`: 1 host, 0 client, -1 (default) decide from the multiplayer peer.
func attach(p_building: BuildingController, host_mode: int = -1) -> void:
	building = p_building
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1


## The local player asks for the reward they earned. The answer arrives as reward_finished.
func request_reward() -> void:
	if is_host:
		reward_finished.emit(handle_reward(BuildingController.LOCAL_PLAYER_ID))
	else:
		_send(1, &"req_reward", [])


## HOST. Gives player `sender` one ITEM. Returns "" or an error code.
func handle_reward(sender: int) -> String:
	if building == null:
		return "no_player"
	if sender != BuildingController.LOCAL_PLAYER_ID and not _is_joined(sender):
		return "not_joined"
	var inv: Inventory = building.inventories.get(sender)
	if inv == null:
		return "no_player"
	var id := _player_id(sender)
	var date: String = today.call() if today.is_valid() else Time.get_date_string_from_system()
	var g: Array = _given.get(id, [date, 0])
	if g[0] != date:
		g = [date, 0]
	if int(g[1]) >= MAX_PER_DAY:
		return "too_many"
	if inv.duplicate_inventory().add(ITEM, 1) > 0:
		return "no_space"
	inv.add(ITEM, 1)
	g[1] = int(g[1]) + 1
	_given[id] = g
	return ""


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_reward() -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var error := handle_reward(sender)
	if error != "not_joined":
		_send(sender, &"reward_result", [error])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func reward_result(error: Variant) -> void:
	reward_finished.emit(str(error))


# --- Internals ---

func _player_id(peer: int) -> String:
	if player_id_for.is_valid():
		return str(player_id_for.call(peer))
	if peer == BuildingController.LOCAL_PLAYER_ID:
		return GameSettings.local_player_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(peer):
		return str(mm.players[peer].get("id", str(peer)))
	return str(peer)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	else:
		callv(&"rpc_id", [peer, method] + args)


func _is_joined(id: int) -> bool:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm != null and mm.players.has(id)
