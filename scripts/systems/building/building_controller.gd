class_name BuildingController
extends Node
## The ONE path for changing a block. Input code calls request_edit(); this validates the edit
## against the host's WorldEditLog and Inventory, then applies the resulting delta to the voxels.
## Nothing else may call VoxelTool.set_voxel.
##
## HOST (or single player): request_edit() and host_edit() validate against the WorldEditLog and the
## player's Inventory, record the edit and draw it. EditSync broadcasts every edit_applied delta.
## CLIENT: set `send_request`; request_edit() then only asks the host (via EditSync), and the
## world changes only through receive_delta() with deltas the host sent.
##
## Inventory rules: placing a block consumes one of its item; replacing or breaking a block gives
## the old block's item back (if it fits), plus sometimes its bonus_drop (data/items.json: leaves can
## give a sapling). A rejected edit changes nothing.
##
## Plants (BlockLibrary.PLANTS) are placed only on soil, and pop off (into the breaker's inventory)
## when the block under them is removed.

## Emitted after an edit is accepted and applied (delta as produced by WorldEditLog).
signal edit_applied(delta: Dictionary)
## Emitted when a delta changes what is drawn at `pos` (live edits only; not loading a save or a
## snapshot). For effects: `old_id` is the block that was there, `new_id` the one now there.
signal block_changed(pos: Vector3i, old_id: int, new_id: int)
## Emitted when an edit is refused. `error` is a WorldEditLog code or "no_item".
signal edit_rejected(error: String)

## Peer id of the local player. The ENet host is always peer 1.
const LOCAL_PLAYER_ID := 1
## Player id recorded on edits the world makes itself (sapling growth).
const WORLD_ID := 0

var registry: ItemRegistry
## The local player's inventory (host: peer 1). Null on clients: the host keeps theirs.
var inventory: Inventory
## Host: every player's inventory, by peer id.
var inventories: Dictionary = {}
## Client: Callable(pos: Vector3i, block_id: int) that sends the request to the host. When set,
## request_edit() never changes the world locally.
var send_request: Callable
var edit_log: WorldEditLog
var overlay := EditOverlay.new()
var _voxel_tool: VoxelTool = null


## Wires the controller to a world. `terrain` may be null (headless tests): edits are then only
## recorded, not drawn.
func setup(world_seed: int, p_registry: ItemRegistry, p_inventory: Inventory, terrain: VoxelTerrain = null) -> void:
	registry = p_registry
	inventory = p_inventory
	if inventory != null:
		inventories[LOCAL_PLAYER_ID] = inventory
	edit_log = WorldEditLog.new(world_seed)
	edit_log.allowed_block_ids = {}
	for id in BlockLibrary.block_ids():
		edit_log.allowed_block_ids[id] = true
	edit_log.terrain_getter = func(pos: Vector3i) -> int:
		return TerrainGenerator.block_at(world_seed, pos.x, pos.y, pos.z)
	if terrain != null:
		_voxel_tool = terrain.get_voxel_tool()
		_voxel_tool.channel = VoxelBuffer.CHANNEL_TYPE


## Block id at `pos`: the edit if there is one, otherwise the generated terrain.
func block_at(pos: Vector3i) -> int:
	var id := edit_log.get_block(pos)
	if id == WorldEditLog.NO_EDIT:
		id = int(edit_log.terrain_getter.call(pos))
	return id


## The local player asks to set `pos` to `block_id` (AIR breaks). `player_pos` is the player's eye
## position, used for the reach check; null skips it. Returns {ok, delta} or {ok: false, error}.
## On a client it only sends the request and returns {ok: false, error: "sent", pending: true};
## the answer arrives later as a delta (edit_applied) or edit_rejected.
func request_edit(pos: Vector3i, block_id: int, player_pos: Variant = null) -> Dictionary:
	if send_request.is_valid():
		send_request.call(pos, block_id)
		return {"ok": false, "error": "sent", "pending": true}
	var result := host_edit(LOCAL_PLAYER_ID, pos, block_id, player_pos, inventory)
	if not result.ok:
		edit_rejected.emit(result.error)
	return result


## HOST. Validates and applies an edit by `player_id`, paying from and refunding to `inv`.
## Emits edit_applied on success. Does not emit edit_rejected (the caller tells the right player).
func host_edit(player_id: int, pos: Vector3i, block_id: int, player_pos: Variant, inv: Inventory) -> Dictionary:
	if inv == null:
		return {"ok": false, "error": "no_inventory"}
	var place_item := ""
	if block_id != TerrainGenerator.AIR:
		place_item = registry.item_for_block(block_id)
		if place_item == "" or inv.count(place_item) < 1:
			return {"ok": false, "error": "no_item"}
	if block_id in BlockLibrary.PLANTS and not block_at(pos + Vector3i.DOWN) in BlockLibrary.SOIL:
		return {"ok": false, "error": "needs_soil"}
	var old_id := block_at(pos)
	var result := edit_log.request_edit(player_id, pos, block_id, player_pos)
	if not result.ok:
		return result
	if place_item != "":
		inv.remove(place_item, 1)
	_give_drops(inv, old_id, pos, int(result.delta.seq))
	apply_delta(result.delta)
	# A plant standing on this block loses its footing.
	var above := pos + Vector3i.UP
	var above_id := block_at(above)
	if above_id in BlockLibrary.PLANTS and not block_id in BlockLibrary.SOIL:
		var popped := edit_log.request_edit(player_id, above, TerrainGenerator.AIR, null)
		if popped.ok:
			_give_drops(inv, above_id, above, int(popped.delta.seq))
			apply_delta(popped.delta)
	return result


## HOST. An edit made by the world itself (a sapling growing), not by a player: no inventory, no
## reach check. Recorded with player id 0 and broadcast like any other edit.
func world_edit(pos: Vector3i, block_id: int) -> Dictionary:
	var result := edit_log.request_edit(WORLD_ID, pos, block_id, null)
	if result.ok:
		apply_delta(result.delta)
	return result


## The block's item, and its bonus_drop if the roll (repeatable: from the edit's seq and position)
## comes up. A full inventory simply loses the drop for now.
func _give_drops(inv: Inventory, old_id: int, pos: Vector3i, seq: int) -> void:
	if old_id == TerrainGenerator.AIR:
		return
	var drop := registry.item_for_block(old_id)
	if drop == "":
		return
	inv.add(drop, 1)
	var bonus := registry.bonus_drop(drop)
	if not bonus.is_empty() and TerrainGenerator.roll(seq, pos.x, pos.y * 7919 + pos.z) < float(bonus.chance):
		inv.add(str(bonus.item), 1)


## Draws an accepted delta. Records it in the overlay first so a chunk that is loading right now
## still picks it up.
func apply_delta(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	# The overlay still holds what was drawn before (the edit log may already have the new block).
	var old_id := overlay.get_block(pos)
	if old_id == WorldEditLog.NO_EDIT:
		old_id = int(edit_log.terrain_getter.call(pos))
	overlay.set_block(pos, int(delta.id))
	if _voxel_tool != null and _voxel_tool.is_area_editable(AABB(Vector3(pos), Vector3.ONE)):
		_voxel_tool.set_voxel(pos, int(delta.id))
	edit_applied.emit(delta)
	if old_id != int(delta.id):
		block_changed.emit(pos, old_id, int(delta.id))


## CLIENT. Replaces the whole edit log with one downloaded from the host (join or full resync), keeping
## this controller's rules, and redraws every edit in chunks that are already loaded.
func load_log(log: WorldEditLog) -> void:
	log.allowed_block_ids = edit_log.allowed_block_ids
	log.terrain_getter = edit_log.terrain_getter
	edit_log = log
	overlay.load_from(log)
	if _voxel_tool == null:
		return
	for key in log.chunk_keys():
		var edits: Dictionary = log.chunk_edits(key)
		for pos in edits:
			if _voxel_tool.is_area_editable(AABB(Vector3(pos), Vector3.ONE)):
				_voxel_tool.set_voxel(pos, int(edits[pos]))


## CLIENT. Applies a delta the host broadcast: records it, then draws it if it was new.
## Returns WorldEditLog.apply_delta()'s result (need_resync: true means an earlier delta is missing).
func receive_delta(delta: Dictionary) -> Dictionary:
	var r := edit_log.apply_delta(delta)
	if r.ok and not r.get("duplicate", false):
		apply_delta(delta)
	return r
