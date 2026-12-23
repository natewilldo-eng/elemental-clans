class_name CraftSync
extends Node
## Crafting over the network (docs/EDIT_PROTOCOL.md). The host keeps every player's inventory
## (BuildingController.inventories), so the host does every craft: a client only asks. The changed
## inventory reaches the client through EditSync's inventory_sync, as after any edit.
##
##   C -> H   req_craft(recipe_id)            host checks the recipe, the items and the station
##   H -> C   craft_result(recipe_id, error)  "" when it worked, else a Crafter error code
##
## Stations: a recipe with station "workbench" (or "kiln") needs that block within STATION_RADIUS blocks
## of the player (the host measures from where it sees that player).
## The world adds this node (named "CraftSync") from its first frame and calls attach() later.

## Station blocks -> the station name recipes use (S4-5: the kiln).
const STATION_BLOCKS := {BlockLibrary.WORKBENCH: "workbench", BlockLibrary.KILN: "kiln"}

## Emitted on the asking peer when a craft finished (host: at once; client: when the host answers).
## `error` is "" on success, else a Crafter.can_craft() code, or "too_fast" / "no_player".
signal craft_finished(recipe_id: String, error: String)
## HOST. The player at `peer` has made `outputs` ({item: count}).
signal crafted(peer: int, outputs: Dictionary)

const STATION_RADIUS := 4
const MAX_CRAFTS_PER_SEC := 10

var building: BuildingController
var crafter: Crafter
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable

var _rate: Dictionary = {}  # peer_id -> [window_start_msec, count]


## `host_mode`: 1 host, 0 client, -1 (default) decide from the multiplayer peer.
func attach(p_building: BuildingController, p_crafter: Crafter, host_mode: int = -1) -> void:
	building = p_building
	crafter = p_crafter
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1


## The local player asks to craft `recipe_id` once. The answer arrives as craft_finished.
func request_craft(recipe_id: String) -> void:
	if is_host:
		var r := handle_craft(BuildingController.LOCAL_PLAYER_ID, recipe_id)
		craft_finished.emit(recipe_id, str(r.error))
	else:
		_send(1, &"req_craft", [recipe_id])


## HOST. Crafts `recipe_id` for `sender` if their inventory and position allow it. Returns Crafter's
## result ({ok, error, outputs}).
func handle_craft(sender: int, recipe_id: Variant) -> Dictionary:
	if building == null or not recipe_id is String:
		return {"ok": false, "error": "malformed", "outputs": {}}
	if sender != BuildingController.LOCAL_PLAYER_ID and not _is_joined(sender):
		return {"ok": false, "error": "not_joined", "outputs": {}}
	if not allow_rate(sender, Time.get_ticks_msec()):
		return {"ok": false, "error": "too_fast", "outputs": {}}
	var inv: Inventory = building.inventories.get(sender)
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if inv == null or body == null:
		return {"ok": false, "error": "no_player", "outputs": {}}
	var r := crafter.craft(inv, recipe_id, stations_near(building, body.global_position))
	if r.ok:
		crafted.emit(sender, r.outputs)
	return r


## Stations within STATION_RADIUS blocks of `where` (e.g. ["workbench", "kiln"]). Stations only exist
## as player edits, so only the edit log is searched. Clients use this too, to grey out the panel.
static func stations_near(p_building: BuildingController, where: Vector3) -> Array:
	var center := Vector3i(where.floor())
	var r := STATION_RADIUS
	var log := p_building.edit_log
	var found: Array = []
	for y in range(center.y - r, center.y + r + 1):
		for z in range(center.z - r, center.z + r + 1):
			for x in range(center.x - r, center.x + r + 1):
				var station: String = STATION_BLOCKS.get(log.get_block(Vector3i(x, y, z)), "")
				if station != "" and not found.has(station):
					found.append(station)
	return found


## HOST. True if `id` may craft again now (at most MAX_CRAFTS_PER_SEC per second).
func allow_rate(id: int, now_msec: int) -> bool:
	var w: Array = _rate.get(id, [now_msec, 0])
	if now_msec - int(w[0]) >= 1000:
		w = [now_msec, 0]
	if int(w[1]) >= MAX_CRAFTS_PER_SEC:
		_rate[id] = w
		return false
	w[1] = int(w[1]) + 1
	_rate[id] = w
	return true


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_craft(recipe_id: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var r := handle_craft(sender, recipe_id)
	if r.error != "not_joined":
		_send(sender, &"craft_result", [str(recipe_id), str(r.error)])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func craft_result(recipe_id: String, error: String) -> void:
	craft_finished.emit(recipe_id, error)


# --- Internals ---

func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	else:
		callv(&"rpc_id", [peer, method] + args)


func _is_joined(id: int) -> bool:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm != null and mm.players.has(id)
