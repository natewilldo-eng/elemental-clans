class_name CraftSync
extends Node
## Crafting over the network (docs/EDIT_PROTOCOL.md). The host keeps every player's inventory
## (BuildingController.inventories), so the host does every craft: a client only asks. The changed
## inventory reaches the client through EditSync's inventory_sync, as after any edit.
##
##   C -> H   req_craft(recipe_id)            host checks the recipe, the items and the station
##   C -> H   req_mend(slot)                  mend the tool in that slot of the pack (S6-2; at a workbench)
##   H -> C   mend_result(item, error)
##   H -> C   craft_result(recipe_id, error)  "" when it worked, else a Crafter error code
##
## Stations: a recipe with station "workbench" (or "kiln") needs that block within STATION_RADIUS blocks
## of the player (the host measures from where it sees that player).
## The world adds this node (named "CraftSync") from its first frame and calls attach() later.

## Station blocks -> the station name recipes use (S4-5: the kiln; S7-5: the hearth).
const STATION_BLOCKS := {BlockLibrary.WORKBENCH: "workbench", BlockLibrary.KILN: "kiln", BlockLibrary.HEARTH: "hearth"}

## Emitted on the asking peer when a craft finished (host: at once; client: when the host answers).
## `error` is "" on success, else a Crafter.can_craft() code, or "too_fast" / "no_player".
signal craft_finished(recipe_id: String, error: String)
## HOST. The player at `peer` has made `outputs` ({item: count}).
signal crafted(peer: int, outputs: Dictionary)
## Emitted on the asking peer when mending the tool `item` was answered (S6-2). `error`: "", or as for crafting, or
## "not_worn" / "no_tool".
signal mend_finished(item: String, error: String)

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
	var why := _why_not(sender)
	if why != "":
		return {"ok": false, "error": why, "outputs": {}}
	var inv: Inventory = building.inventories.get(sender)
	var body: Node3D = player_for.call(sender)
	var r := crafter.craft(inv, recipe_id, stations_near(building, body.global_position))
	if r.ok:
		crafted.emit(sender, r.outputs)
	return r


## HOST. Why `sender` may not make anything just now, or "".
func _why_not(sender: int) -> String:
	if sender != BuildingController.LOCAL_PLAYER_ID and not _is_joined(sender):
		return "not_joined"
	if not allow_rate(sender, Time.get_ticks_msec()):
		return "too_fast"
	if building.inventories.get(sender) == null or not player_for.is_valid() or player_for.call(sender) == null:
		return "no_player"
	return ""


## The local player asks to have the tool in slot `slot` of their pack mended. The answer arrives as mend_finished.
func request_mend(slot: int) -> void:
	if is_host:
		var r := handle_mend(BuildingController.LOCAL_PLAYER_ID, slot)
		mend_finished.emit(str(r.item), str(r.error))
	else:
		_send(1, &"req_mend", [slot])


## HOST. Mends the tool in slot `slot` of `sender`'s pack, for what ItemRegistry.mend_cost says. {item, error}.
func handle_mend(sender: int, slot: Variant) -> Dictionary:
	if building == null or not slot is int:
		return {"item": "", "error": "malformed"}
	var why := _why_not(sender)
	if why != "":
		return {"item": "", "error": why}
	var inv: Inventory = building.inventories[sender]
	var item := str(inv.slot(slot).get("item", ""))
	why = why_not_mend(inv, slot, stations_near(building, (player_for.call(sender) as Node3D).global_position))
	if why == "":
		var cost := inv.registry.mend_cost(item)
		for i: String in cost:
			inv.remove(i, int(cost[i]))
		inv.mend(slot)
	return {"item": item, "error": why}


## Why the tool in slot `slot` of `inv` cannot be mended with `stations` near, or "".
static func why_not_mend(inv: Inventory, slot: int, stations: Array) -> String:
	if inv.uses_left(slot) < 0:
		return "no_tool"
	var item := str(inv.slot(slot).item)
	if inv.uses_left(slot) >= inv.registry.uses(item):
		return "not_worn"
	if not stations.has("workbench"):
		return "missing_station"
	var cost := inv.registry.mend_cost(item)
	for i: String in cost:
		if inv.count(i) < int(cost[i]):
			return "missing_items"
	return ""


## Stations within STATION_RADIUS blocks of `where` (e.g. ["workbench", "kiln"]). Those that
## players placed and those the world came with (the villages' workbenches). Clients use this too, to grey out the panel.
static func stations_near(p_building: BuildingController, where: Vector3) -> Array:
	var center := Vector3i(where.floor())
	var r := STATION_RADIUS
	var found: Array = []
	for y in range(center.y - r, center.y + r + 1):
		for z in range(center.z - r, center.z + r + 1):
			for x in range(center.x - r, center.x + r + 1):
				var station: String = STATION_BLOCKS.get(p_building.block_at(Vector3i(x, y, z)), "")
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


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_mend(slot: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var r := handle_mend(sender, slot)
	if r.error != "not_joined":
		_send(sender, &"mend_result", [r.item, r.error])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func mend_result(item: String, error: String) -> void:
	mend_finished.emit(item, error)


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
