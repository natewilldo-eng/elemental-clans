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
## HOST. Player `player_id` has broken (`new_id` AIR) or placed a block themselves, with what `old_id` was.
signal player_edited(player_id: int, old_id: int, new_id: int)
## HOST. S9-4: a player picked `count` of `item` from a ripe crop; and watered the field at `cell`.
signal harvested(player_id: int, item: String, count: int)
signal watered(cell: Vector3i)
## HOST. S15-6: a Sprout Charm was spent on the block at `cell`.
signal sprouted(cell: Vector3i)

## Peer id of the local player. The ENet host is always peer 1.
const LOCAL_PLAYER_ID := 1
## Player id recorded on edits the world makes itself (sapling growth).
const WORLD_ID := 0

## S5-6: how many berries a ripe bush gives.
const BERRIES_MIN := 2
const BERRIES_MAX := 4

var registry: ItemRegistry
## The local player's inventory (host: peer 1). Null on clients: the host keeps theirs.
var inventory: Inventory
## Host: every player's inventory, by peer id.
var inventories: Dictionary = {}
## Client: Callable(pos: Vector3i, block_id: int, held: int) that sends the request to the host. When set,
## request_edit() never changes the world locally.
var send_request: Callable
## Client: Callable(cell: Vector3i) that asks the host to open or shut the door or gate at `cell`.
var send_toggle: Callable
## HOST. Callable(player_id) -> Array: the accessories that player has won (S18-2: a snowman may wear them too).
var hats_of: Callable
## S4-3, HOST: when set, a player cannot break blocks faster than Digging allows with the best tool
## they carry (allowing DIG_SLACK for lag). Null (tests, tools): breaking is not timed.
var digging: Digging
## HOST. S6-10: the Christmas blocks can be put up only in their season.
var festive := false
## HOST: Callable(cell: Vector3i) -> String: why the block there must stay ("chest_full"), or "". Optional.
var keep_block: Callable
## Milliseconds now; tests replace it.
var clock: Callable = func() -> int: return Time.get_ticks_msec()
## The host accepts a break after this share of the time it should take (network lag, frame timing).
const DIG_SLACK := 0.7
## CLIENT. Callable(cell, slot): asks the host for host_work.
var send_work: Callable
## HOST. S15-6: Callable(cell) -> bool: makes the sapling there a tree now (SaplingGrower.grow).
var grow_sapling: Callable
## What a sickle takes all around, and how far (blocks to each side; one up and down).
const GRASSES := [TerrainGenerator.TALL_GRASS, TerrainGenerator.BEACH_GRASS, TerrainGenerator.FERN, TerrainGenerator.REEDS]
const SICKLE_REACH := 2
## HOST. True while the world clears a place to build: trees that go then do not fall (S9-5).
var clearing := false
var _last_break: Dictionary = {}  # player_id -> msec of their last accepted break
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
	edit_log.terrain_getter = _made_at.bind(world_seed)
	if terrain != null:
		_voxel_tool = terrain.get_voxel_tool()
		_voxel_tool.channel = VoxelBuffer.CHANNEL_TYPE


## Block id at `pos`: the edit if there is one, otherwise the generated terrain. Where the land is loaded it is read from
## there: asking the seed takes 20 to 100 times as long, and waits for the threads that are making new land (S6-7).
func block_at(pos: Vector3i) -> int:
	var id := edit_log.get_block(pos)
	if id != WorldEditLog.NO_EDIT:
		return id
	if _voxel_tool != null and _voxel_tool.is_area_editable(AABB(Vector3(pos), Vector3.ONE)):
		return _voxel_tool.get_voxel(pos)
	return int(edit_log.terrain_getter.call(pos))


## Whether the land up to `reach` blocks round `pos` is loaded, so that block_at() is quick there. True where there is no terrain (tests).
func is_land_there(pos: Vector3i, reach: int) -> bool:
	return _voxel_tool == null or _voxel_tool.is_area_editable(AABB(Vector3(pos) - Vector3.ONE * reach, Vector3.ONE * (reach * 2 + 1)))


## Columns the seed was asked for lately (main thread only): Vector2i(x, z) -> TerrainGenerator.column_at.
const COLUMNS_KEPT := 4096
var _columns: Dictionary = {}
var _columns_of := -1  # the terrain version they were made with


## `known`: Vector2i(x, z) -> TerrainGenerator.column_at, asked for on a worker thread.
func remember_columns(known: Dictionary) -> void:
	if _columns.size() + known.size() < COLUMNS_KEPT and (_columns.is_empty() or _columns_of == TerrainGenerator.version):
		_columns_of = TerrainGenerator.version
		_columns.merge(known)


## What the seed puts at `pos`, whatever has been built or dug there since.
func made_at(pos: Vector3i) -> int:
	return int(edit_log.terrain_getter.call(pos))


## What the seed puts at `pos`.
func _made_at(pos: Vector3i, world_seed: int) -> int:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return TerrainGenerator.block_at(world_seed, pos.x, pos.y, pos.z)
	return TerrainGenerator.block_in_column(column(world_seed, pos.x, pos.z), pos.x, pos.y, pos.z)


## MAIN THREAD. TerrainGenerator.column_at, remembered.
func column(world_seed: int, x: int, z: int) -> Dictionary:
	if _columns_of != TerrainGenerator.version or _columns.size() >= COLUMNS_KEPT:
		_columns = SeedVoxelGenerator.let_go(_columns)
		_columns_of = TerrainGenerator.version
	var c := Vector2i(x, z)
	var col: Variant = _columns.get(c)
	if col == null:
		col = TerrainGenerator.column_at(world_seed, x, z)
		_columns[c] = col
	return col


## The local player asks to set `pos` to `block_id` (AIR breaks). `player_pos` is the player's eye
## position, used for the reach check; null skips it. Returns {ok, delta} or {ok: false, error}.
## On a client it only sends the request and returns {ok: false, error: "sent", pending: true};
## the answer arrives later as a delta (edit_applied) or edit_rejected.
## `held`: the slot of what the player holds (S6-2: a tool breaks faster, and wears), or -1.
func request_edit(pos: Vector3i, block_id: int, player_pos: Variant = null, held: int = -1) -> Dictionary:
	if send_request.is_valid():
		send_request.call(pos, block_id, held)
		return {"ok": false, "error": "sent", "pending": true}
	var result := host_edit(LOCAL_PLAYER_ID, pos, block_id, player_pos, inventory, held)
	if not result.ok:
		edit_rejected.emit(result.error)
	return result


## HOST. Validates and applies an edit by `player_id`, paying from and refunding to `inv`.
## Emits edit_applied on success. Does not emit edit_rejected (the caller tells the right player).
## `held`: the slot of what they hold, or -1 if that is not known (then their best tool counts, and none wears).
func host_edit(player_id: int, pos: Vector3i, block_id: int, player_pos: Variant, inv: Inventory, held: int = -1) -> Dictionary:
	if inv == null:
		return {"ok": false, "error": "no_inventory"}
	var place_item := ""
	if block_id != TerrainGenerator.AIR:
		# S9-7: the player says which half of the cell a slab goes in; it is the same item either way.
		place_item = registry.item_for_block(BlockLibrary.item_block(block_id) if BlockLibrary.is_top_slab(block_id) else block_id)
		if place_item == "" or inv.count(place_item) < 1:
			return {"ok": false, "error": "no_item"}
	if block_id in BlockLibrary.PLANTS and not BlockLibrary.can_grow(block_id, block_at(pos + Vector3i.DOWN)):
		return {"ok": false, "error": "needs_water" if block_id == TerrainGenerator.WATER_LILY else "needs_farmland" if Farming.is_crop(block_id) else "needs_soil"}
	if block_id == TerrainGenerator.LIGHT_THREAD and not _holds_thread(block_at(pos + Vector3i.UP)):
		return {"ok": false, "error": "needs_ceiling"}
	# S4-2: stairs, ladders, doors, fences and gates face the way the player looks.
	var facing := bed_direction(player_pos, pos)
	if block_id != TerrainGenerator.AIR:
		block_id = BlockLibrary.placed(block_id, facing)
	if BlockLibrary.run_start(block_id) == BlockLibrary.SIGN and is_solid(block_at(pos + facing)):
		block_id += BlockLibrary.WALL_SIGN - BlockLibrary.SIGN  # S6-8: it hangs on the wall behind it
	var mate := {}  # S19-1: the chest beside this one, that makes a double chest with it
	if BlockLibrary.run_start(block_id) == BlockLibrary.CHEST:
		mate = chest_beside(pos, BlockLibrary.way_of(block_id))
		block_id = int(mate.get("id", block_id))
	var pair: Variant = null  # S4-2: the door beside this one, if it must swap its hinge to make a pair
	if BlockLibrary.run_start(block_id) == BlockLibrary.DOOR:
		var hinge := door_hinge_choice(pos, block_id)
		block_id = hinge.id
		pair = hinge.flip
	if block_id == BlockLibrary.TORCH and not is_solid(block_at(pos + Vector3i.DOWN)):
		return {"ok": false, "error": "needs_ground"}
	if (BlockLibrary.is_ladder(block_id) or BlockLibrary.is_vine(block_id)) and not is_solid(block_at(pos + facing)):
		return {"ok": false, "error": "needs_wall"}
	if FestiveShapes.has(block_id):
		if not festive and not FestiveShapes.all_year(block_id):
			return {"ok": false, "error": "out_of_season"}
		if FestiveShapes.hangs(block_id):
			if not is_solid(block_at(pos + facing)):
				return {"ok": false, "error": "needs_wall"}
		elif not is_solid(block_at(pos + Vector3i.DOWN)):
			return {"ok": false, "error": "needs_ground"}
		if FestiveShapes.is_tree(block_id) and block_at(pos + Vector3i.UP) != TerrainGenerator.AIR:
			return {"ok": false, "error": "no_room"}
	var door_top := BlockLibrary.door_top_for(block_id)
	if door_top >= 0 and block_at(pos + Vector3i.UP) != TerrainGenerator.AIR:
		return {"ok": false, "error": "no_room"}
	var kept := _must_stay(pos)
	if kept != "":
		return {"ok": false, "error": kept}
	var old_id := block_at(pos)
	var whole := BlockLibrary.joined(old_id, block_id)  # S11-2: the second slab in a cell
	if whole >= 0:
		block_id = whole
	if BlockLibrary.is_water(old_id) and block_id == TerrainGenerator.AIR:
		return {"ok": false, "error": "not_breakable"}  # S4-4: water cannot be dug out (yet)
	if block_id == TerrainGenerator.AIR and digging != null and player_id != WORLD_ID and old_id != TerrainGenerator.AIR:
		var secs := digging.best_seconds(old_id, inv) if held < 0 else digging.slot_seconds(old_id, inv, held)
		var need := int(secs * DIG_SLACK * 1000.0)
		var now: int = clock.call()
		if _last_break.has(player_id) and now - int(_last_break[player_id]) < need:
			return {"ok": false, "error": "too_soon"}
	var head := Vector3i.ZERO
	if block_id == BlockLibrary.BED:  # a bed is two blocks: its head goes the way the player faces
		head = pos + bed_direction(player_pos, pos)
		if block_at(head) != TerrainGenerator.AIR:
			return {"ok": false, "error": "no_room"}
	var partner: Variant = partner_of(pos) if block_id == TerrainGenerator.AIR else null
	var result := edit_log.request_edit(player_id, pos, block_id, player_pos)
	if not result.ok:
		return result
	if block_id == TerrainGenerator.AIR and player_id != WORLD_ID:
		_last_break[player_id] = clock.call()
		if digging != null and held >= 0 and digging.fits(old_id, inv.working_item(held)):
			inv.wear(held, TerrainGenerator.roll(int(result.delta.seq), pos.z, pos.x * 7919 + pos.y))
	if place_item != "":
		inv.remove(place_item, 1)
	if whole < 0:
		_give_drops(inv, old_id, pos, int(result.delta.seq))
	apply_delta(result.delta)
	if not mate.is_empty():
		change_chest(mate.cell, mate.other)
	if block_id == BlockLibrary.BED:
		var h := edit_log.request_edit(player_id, head, BlockLibrary.BED_HEAD, null)
		if not h.ok:  # put things back as they were
			var undo := edit_log.request_edit(player_id, pos, TerrainGenerator.AIR, null)
			if undo.ok:
				apply_delta(undo.delta)
			inv.add(place_item, 1)
			return h
		apply_delta(h.delta)
	if door_top >= 0:  # a door is two blocks high: its upper half goes on top
		var top := edit_log.request_edit(player_id, pos + Vector3i.UP, door_top, null)
		if not top.ok:
			var undo := edit_log.request_edit(player_id, pos, TerrainGenerator.AIR, null)
			if undo.ok:
				apply_delta(undo.delta)
			inv.add(place_item, 1)
			return top
		apply_delta(top.delta)
		if pair != null:  # the other door of a pair swings the other way, both halves
			for cell: Vector3i in [pair, pair + Vector3i.UP]:
				if BlockLibrary.is_door(block_at(cell)):
					var swap := edit_log.request_edit(player_id, cell, BlockLibrary.mirrored(block_at(cell)), null)
					if swap.ok:
						apply_delta(swap.delta)
	if partner != null:  # the other half of a bed or door goes with it (one of them gives the item back)
		var other_id := block_at(partner)
		var gone := edit_log.request_edit(player_id, partner, TerrainGenerator.AIR, null)
		if gone.ok:
			_give_drops(inv, other_id, partner, int(gone.delta.seq))
			apply_delta(gone.delta)
	_lose_footing(player_id, pos, block_id, inv)
	player_edited.emit(player_id, old_id, block_id)
	if block_id == TerrainGenerator.AIR and player_id != WORLD_ID and registry.dig_kind(inv.working_item(held)) == "sickle":
		inv.wear(held, TerrainGenerator.roll(int(result.delta.seq), pos.z, pos.x * 7919 + pos.y))
		_take_all(cut_around(pos, old_id), inv, held, false)
	return result


## A plant or torch standing on `pos`, where `block_id` is now, goes if it cannot stay on that.
func _lose_footing(player_id: int, pos: Vector3i, block_id: int, inv: Inventory) -> void:
	var above := pos + Vector3i.UP
	var above_id := block_at(above)
	if (above_id in BlockLibrary.PLANTS and not BlockLibrary.can_grow(above_id, block_id)) \
			or (above_id == BlockLibrary.TORCH and not is_solid(block_id)):
		var popped := edit_log.request_edit(player_id, above, TerrainGenerator.AIR, null)
		if popped.ok:
			_give_drops(inv, above_id, above, int(popped.delta.seq))
			apply_delta(popped.delta)
	var below := pos + Vector3i.DOWN  # S28-1: threads of light that hung from it
	while not _holds_thread(block_id) and block_at(below) == TerrainGenerator.LIGHT_THREAD:
		var fell := edit_log.request_edit(player_id, below, TerrainGenerator.AIR, null)
		if not fell.ok:
			break
		_give_drops(inv, TerrainGenerator.LIGHT_THREAD, below, int(fell.delta.seq))
		apply_delta(fell.delta)
		below += Vector3i.DOWN


## S28-1: what a thread of light hangs from: a ceiling, or another thread.
func _holds_thread(id: int) -> bool:
	return id == TerrainGenerator.LIGHT_THREAD or is_solid(id)


## What a sickle takes along when it cuts `id` at `pos`: all the grasses around, or all the flowers of that kind.
func cut_around(pos: Vector3i, id: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var kinds: Array = GRASSES if id in GRASSES else [id] if id == TerrainGenerator.FLOWER else []
	if kinds.is_empty():
		return out
	for dy: int in [1, 0, -1]:
		for dx in range(-SICKLE_REACH, SICKLE_REACH + 1):
			for dz in range(-SICKLE_REACH, SICKLE_REACH + 1):
				var cell := pos + Vector3i(dx, dy, dz)
				if cell != pos and block_at(cell) in kinds:
					out.append(cell)
	return out


## HOST. Takes all the blocks at `cells` into `inv` at once, as far as they fit; the rest stay. `wears`: each wears the tool in
## slot `held`. These are the world's edits, so they are quiet.
func _take_all(cells: Array[Vector3i], inv: Inventory, held: int, wears: bool) -> void:
	var got := {}
	var worn := 0
	var chance := Enchantments.wear_chance(inv.enchantments(held))
	for cell in cells:
		var item := registry.item_for_block(BlockLibrary.item_block(block_at(cell)))
		if item == "" or not inv.can_add(item, int(got.get(item, 0)) + 1):
			break
		var r := world_edit(cell, TerrainGenerator.AIR)
		if not r.ok:
			continue
		got[item] = int(got.get(item, 0)) + 1
		var roll := TerrainGenerator.roll(int(r.delta.seq), cell.x, cell.y * 7919 + cell.z)
		var bonus := registry.bonus_drop(item)
		if not bonus.is_empty() and roll < float(bonus.chance):
			got[bonus.item] = int(got.get(bonus.item, 0)) + 1
		if wears and roll < chance:
			worn += 1
	for item: String in got:
		inv.add(item, int(got[item]))
	if worn > 0:
		inv.wear(held, 0.0, worn)


## S6-21. True if a right click with `item` does something to block `id`: a shovel treads a path (or loosens one again), a
## builder's hammer turns what faces a way, a hoe makes a field, a watering can wets it and a sickle picks what is ripe (S9-4).
func workable(id: int, item: String) -> bool:
	if item == Sprouting.CHARM:
		return Sprouting.may(id)
	match registry.dig_kind(item):
		"shovel":
			return id in BlockLibrary.SOIL or id == TerrainGenerator.PATH
		"hammer":
			return BlockLibrary.turned(id) >= 0 or BlockLibrary.is_chest(id)
		"hoe":
			return id in BlockLibrary.SOIL
		"can":
			return Farming.is_farmland(id) or Farming.is_crop(id)
		"sickle":
			return Farming.is_ripe(id)
		EarthWork.KIND:
			return EarthWork.is_soft(id)
		PalmFan.KIND:
			return PalmFan.is_loose(id)
	return false


## The local player uses the tool in slot `held` on the block at `cell` (workable). A client asks the host.
## `down`: the other way round (the Earth Staff lowers the ground instead of raising it).
func request_work(cell: Vector3i, held: int, eye: Variant = null, down: bool = false) -> Dictionary:
	if send_work.is_valid():
		send_work.call(cell, held, down)
		return {"ok": false, "error": "sent", "pending": true}
	var result := host_work(LOCAL_PLAYER_ID, cell, eye, inventory, held, down)
	if not result.ok:
		edit_rejected.emit(result.error)
	return result


## HOST. `player_id` uses the tool in slot `held` of `inv` on the block at `cell`.
func host_work(player_id: int, cell: Vector3i, eye: Variant, inv: Inventory, held: int, down: bool = false) -> Dictionary:
	if inv == null:
		return {"ok": false, "error": "no_inventory"}
	var id := block_at(cell)
	if Bucket.is_bucket(inv.working_item(held)):
		return _bucket(player_id, cell, eye, inv, held)
	if not workable(id, inv.working_item(held)):
		return {"ok": false, "error": "no_use"}
	if inv.working_item(held) == Sprouting.CHARM:
		return _sprout(cell, eye, inv, held)
	var kind := registry.dig_kind(inv.working_item(held))
	if kind == "can":
		return _water(player_id, cell if Farming.is_farmland(id) else cell + Vector3i.DOWN, eye, inv, held)
	if kind == EarthWork.KIND:
		return _shape_earth(cell, eye, inv, held, down)
	if kind == PalmFan.KIND:
		if fanned.is_valid():
			fanned.call(player_id, cell)
		return _blow(cell, eye)
	if kind == "sickle":
		return _reap(player_id, cell, eye, inv, held)
	var now := BlockLibrary.turned(id) if kind == "hammer" else -1
	var mate := {}
	if kind == "hammer" and BlockLibrary.is_chest(id):  # S19-1: two that face the same way join; one of a double chest is turned away from it
		mate = chest_beside(cell, BlockLibrary.way_of(id), true) if BlockLibrary.run_start(id) == BlockLibrary.CHEST else {}
		now = int(mate.get("id", BlockLibrary.turned(BlockLibrary.CHEST + BlockLibrary.way_of(id))))
	if now < 0:
		now = Farming.FARMLAND if kind == "hoe" else TerrainGenerator.DIRT if id == TerrainGenerator.PATH else TerrainGenerator.PATH
		if not BlockLibrary.walk_through(block_at(cell + Vector3i.UP)) or BlockLibrary.is_water(block_at(cell + Vector3i.UP)):
			return {"ok": false, "error": "no_room"}
	var partner: Variant = partner_of(cell)
	var result := edit_log.request_edit(player_id, cell, now, eye)
	if not result.ok:
		return result
	apply_delta(result.delta)
	if not mate.is_empty():
		change_chest(mate.cell, mate.other)
	if partner != null:  # both halves of a door
		var other := edit_log.request_edit(player_id, partner, BlockLibrary.turned(block_at(partner)), null)
		if other.ok:
			apply_delta(other.delta)
	inv.wear(held, TerrainGenerator.roll(int(result.delta.seq), cell.z, cell.x * 7919 + cell.y))
	if kind == "shovel" or kind == "hoe":
		_lose_footing(player_id, cell, now, inv)
	return result


## S22-6, HOST. Callable(cell) -> bool: somebody (a player, a pet, a villager) is in it. Optional.
var somebody_in: Callable


## HOST. S22-6: the Earth Staff in slot `held` raises the ground round `cell`, or lowers it (EarthWork).
func _shape_earth(cell: Vector3i, eye: Variant, inv: Inventory, held: int, down: bool) -> Dictionary:
	if eye is Vector3 and (eye as Vector3).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > edit_log.max_reach:
		return {"ok": false, "error": "out_of_reach"}
	var moved := 0
	for change: Array in EarthWork.changes(cell, down, block_at, somebody_in):
		if world_edit(change[0], int(change[1])).ok:
			moved += 1
	if moved == 0:
		return {"ok": false, "error": "no_room"}
	inv.wear(held, TerrainGenerator.roll(edit_log.seq, cell.z, cell.x * 7919 + cell.y))
	return {"ok": true, "delta": {"seq": edit_log.seq}}


## HOST, S27-2. Callable(peer, cell): a palm fan blows there. Optional.
var fanned: Callable


## HOST. S27-1: one puff of the palm fan at `cell`.
func _blow(cell: Vector3i, eye: Variant) -> Dictionary:
	if eye is Vector3 and (eye as Vector3).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > PalmFan.REACH + 3.0:  # (whoever a storm blows along is a step ahead of what the host sees)
		return {"ok": false, "error": "out_of_reach"}
	var moved := 0
	for change: Array in PalmFan.changes(cell, block_at):
		if world_edit(change[0], int(change[1])).ok:
			moved += 1
	return {"ok": true, "delta": {"seq": edit_log.seq}} if moved > 0 else {"ok": false, "error": "no_use"}


## HOST. S15-6: the charm in slot `held` is spent on `cell`, unless nothing can grow there.
func _sprout(cell: Vector3i, eye: Variant, inv: Inventory, held: int) -> Dictionary:
	if eye is Vector3 and (eye as Vector3).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > edit_log.max_reach:
		return {"ok": false, "error": "out_of_reach"}
	if BlockLibrary.SAPLING_KINDS.has(block_at(cell)):
		if not grow_sapling.is_valid() or not grow_sapling.call(cell):
			return {"ok": false, "error": "no_room"}
	else:
		var grown := 0
		var growth := Sprouting.growth(cell, block_at)
		for at: Vector3i in growth:
			if world_edit(at, int(growth[at])).ok:
				grown += 1
		if grown == 0:
			return {"ok": false, "error": "nothing_grows"}
	inv.take_from(held, 1)
	sprouted.emit(cell)
	return {"ok": true, "delta": {"seq": edit_log.seq}}


## HOST. S21-1: the empty bucket in slot `held` is filled at the water at `cell`, or the full one poured out there (Bucket).
func _bucket(player_id: int, cell: Vector3i, eye: Variant, inv: Inventory, held: int) -> Dictionary:
	if eye is Vector3 and (eye as Vector3).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > edit_log.max_reach:
		return {"ok": false, "error": "out_of_reach"}
	var id := block_at(cell)
	var result := {"ok": true, "delta": {"seq": edit_log.seq}}
	if inv.working_item(held) == Bucket.EMPTY:
		if not BlockLibrary.is_water(id) and id != BlockLibrary.FOUNTAIN:
			return {"ok": false, "error": "no_use"}
		if Bucket.takes(id):
			result = edit_log.request_edit(player_id, cell, TerrainGenerator.AIR, null)
			if not result.ok:
				return result
			apply_delta(result.delta)
		inv.exchange(held, Bucket.FULL)
		return result
	if Farming.is_farmland(id) or Farming.is_crop(id):
		result = _water(player_id, cell if Farming.is_farmland(id) else cell + Vector3i.DOWN, eye, inv, held)
	else:
		var at: Variant = Bucket.rest(cell, block_at)
		if at == null:
			return {"ok": false, "error": "no_pour"}
		if not BlockLibrary.is_water(block_at(at)):
			result = edit_log.request_edit(player_id, at, BlockLibrary.FLOWING_WATER, null)
			if result.ok:
				apply_delta(result.delta)
	if result.ok:
		inv.exchange(held, Bucket.EMPTY)
	return result


## HOST. S9-4: water over the field at `cell` and those around it.
func _water(player_id: int, cell: Vector3i, eye: Variant, inv: Inventory, held: int) -> Dictionary:
	if not Farming.is_farmland(block_at(cell)):
		return {"ok": false, "error": "no_use"}
	var result := edit_log.request_edit(player_id, cell, Farming.FARMLAND_WET, eye)
	if result.ok:
		apply_delta(result.delta)
	elif result.error == "no_change":  # (wet already, but maybe not for long, and those around it may be dry)
		result = {"ok": true, "delta": {"seq": edit_log.seq}}
	else:
		return result
	for x in range(-Farming.POUR, Farming.POUR + 1):
		for z in range(-Farming.POUR, Farming.POUR + 1):
			var at := cell + Vector3i(x, 0, z)
			if block_at(at) == Farming.FARMLAND:
				world_edit(at, Farming.FARMLAND_WET)
			if block_at(at) == Farming.FARMLAND_WET:
				watered.emit(at)
	inv.wear(held, TerrainGenerator.roll(int(result.delta.seq), cell.z, cell.x * 7919 + cell.y))
	return result


## HOST. S9-4: a sickle picks everything ripe around `cell`, as far as it fits in the pack.
func _reap(player_id: int, cell: Vector3i, eye: Variant, inv: Inventory, held: int) -> Dictionary:
	var result := _pick(player_id, cell, eye, inv)
	if not result.ok:
		return result
	for y: int in [0, 1, -1]:
		for x in range(-Farming.REAP, Farming.REAP + 1):
			for z in range(-Farming.REAP, Farming.REAP + 1):
				var at := cell + Vector3i(x, y, z)
				if Farming.is_ripe(block_at(at)):
					_pick(WORLD_ID, at, null, inv, player_id)
	inv.wear(held, TerrainGenerator.roll(int(result.delta.seq), cell.z, cell.x * 7919 + cell.y))
	return result


## HOST. S9-4: what is ripe at `cell` goes into `inv`, and the plant starts again. `by`: whose edit it is; `who`: who picked
## (when that is another).
func _pick(by: int, cell: Vector3i, eye: Variant, inv: Inventory, who: int = -1) -> Dictionary:
	var id := block_at(cell)
	var item := Farming.gives(id)
	if not inv.can_add(item, Farming.MOST):
		return {"ok": false, "error": "no_space"}
	var result := edit_log.request_edit(by, cell, Farming.seed_of(id), eye)
	if result.ok:
		apply_delta(result.delta)
		_give_crop(inv, id, cell, int(result.delta.seq), by if who < 0 else who, true)
	return result


## What the ripe crop `id` bears goes into `inv`, and now and then (`seeds`) a seed.
func _give_crop(inv: Inventory, id: int, cell: Vector3i, seq: int, who: int, seeds: bool) -> void:
	var count := Farming.how_many(TerrainGenerator.roll(seq, cell.x, cell.y * 7919 + cell.z))
	inv.add(Farming.gives(id), count)
	if seeds and TerrainGenerator.roll(seq, cell.z, cell.y * 7919 + cell.x) < Farming.SEED_CHANCE:
		inv.add(registry.item_for_block(Farming.seed_of(id)), 1)
	harvested.emit(who, Farming.gives(id), count)


## True for a block something can stand on or hang from: not air, a plant, a torch or another
## small or shaped block (slabs and stairs count: you can put a torch on them).
static func is_solid(id: int) -> bool:
	if BlockLibrary.walk_through(id):
		return false
	var start := BlockLibrary.run_start(id)
	if BlockLibrary.STAIRS.has(start) or BlockLibrary.SLABS.has(id) or BlockLibrary.is_top_slab(id) or id == BlockLibrary.TABLE:
		return true
	return BlockLibrary.boxes(id).is_empty()


## The other half of a two-block thing at `cell` (a bed's head or foot, a door's upper or lower
## half), or null.
func partner_of(cell: Vector3i) -> Variant:
	var id := block_at(cell)
	if BlockLibrary.is_door(id):
		var other := cell + (Vector3i.DOWN if BlockLibrary.is_door_top(id) else Vector3i.UP)
		return other if BlockLibrary.is_door(block_at(other)) else null
	return bed_partner(cell)


## S19-1: the single chest beside `pos` that a chest there, facing `way`, makes a double one with: {cell, id: what the chest at `pos` is
## then, other: what that one is}, or {}. One facing the same way comes first; `only`: no other will do (else the new one turns to it).
func chest_beside(pos: Vector3i, way: int, only: bool = false) -> Dictionary:
	var out := {}
	for d in BlockLibrary.DIRS:
		var id := block_at(pos + d)
		if BlockLibrary.run_start(id) != BlockLibrary.CHEST:
			continue
		var w := BlockLibrary.way_of(id)
		var right := BlockLibrary.chest_right(w)
		if (d != right and d != -right) or (w != way and (only or not out.is_empty())):
			continue
		var here_left := d == right
		out = {"cell": pos + d, "id": (BlockLibrary.CHEST_LEFT if here_left else BlockLibrary.CHEST_RIGHT) + w,
			"other": (BlockLibrary.CHEST_RIGHT if here_left else BlockLibrary.CHEST_LEFT) + w}
		if w == way:
			break
	return out


## HOST. S19-1: the chest at `cell` becomes `id`, another shape of chest, with all that is in it (so `keep_block` is not asked).
func change_chest(cell: Vector3i, id: int) -> void:
	if not BlockLibrary.is_chest(block_at(cell)) or not BlockLibrary.is_chest(id):
		return
	var result := edit_log.request_edit(WORLD_ID, cell, id, null)
	if result.ok:
		apply_delta(result.delta)


## Which way a new door (`block_id`, closed lower half facing its way) at `pos` hinges: {id: the
## door or its mirrored twin, flip: the cell of a door beside it that must swap its hinge, or null}.
## Two doors side by side make a pair that opens outward from the middle; a lone door hinges on the
## side that touches a solid block (a wall), or the usual side if neither or both do.
func door_hinge_choice(pos: Vector3i, block_id: int) -> Dictionary:
	var h := BlockLibrary.hinge_side(BlockLibrary.DIRS[BlockLibrary.way_of(block_id)])
	var mirrored := BlockLibrary.mirrored(block_id)
	if _pair_door(pos + h, block_id):  # its door on our usual hinge side: we hinge on the far side
		var other := block_at(pos + h)
		return {"id": mirrored, "flip": pos + h if BlockLibrary.door_hinge(other) != h else null}
	if _pair_door(pos - h, block_id):  # we keep the usual side; it should hinge on its far side
		var other := block_at(pos - h)
		return {"id": block_id, "flip": pos - h if BlockLibrary.door_hinge(other) != -h else null}
	if not is_solid(block_at(pos + h)) and is_solid(block_at(pos - h)):
		return {"id": mirrored, "flip": null}
	return {"id": block_id, "flip": null}


## True if `cell` holds the lower half of a door facing the same way as door `block_id`.
func _pair_door(cell: Vector3i, block_id: int) -> bool:
	var id := block_at(cell)
	return BlockLibrary.is_door(id) and not BlockLibrary.is_door_top(id) and BlockLibrary.way_of(id) == BlockLibrary.way_of(block_id)


## The local player opens or shuts the door or gate at `cell` (E). `eye`: their eye position, for
## the reach check. A client asks the host (send_toggle) and the change arrives as deltas.
func request_toggle(cell: Vector3i, eye: Variant = null) -> Dictionary:
	if send_toggle.is_valid():
		send_toggle.call(cell)
		return {"ok": false, "error": "sent", "pending": true}
	return host_toggle(LOCAL_PLAYER_ID, cell, eye)


## HOST. Opens or shuts the door (both halves) or gate at `cell` for `player_id` (eye at `eye`; null
## skips the reach check). Nothing is paid or given. Emits edit_applied for each half.
## S5-6: on a bush with ripe berries, picks them instead (host_pick).
func host_toggle(player_id: int, cell: Vector3i, eye: Variant) -> Dictionary:
	if block_at(cell) in [TerrainGenerator.RIPE_BERRY_BUSH, TerrainGenerator.FRUIT_CACTUS] or Farming.is_ripe(block_at(cell)):
		return host_pick(player_id, cell, eye)
	var flip := BlockLibrary.toggled(block_at(cell))
	if FestiveShapes.is_snowman(block_at(cell)):  # S18-2: another hat
		flip = FestiveShapes.next_hat(block_at(cell), hats_of.call(player_id) if hats_of.is_valid() else [])
	if flip < 0:
		return {"ok": false, "error": "not_a_door"}
	if BlockLibrary.run_start(flip) == BlockLibrary.GATE_SWUNG:
		flip = gate_swing(cell, eye)
	var partner: Variant = partner_of(cell)
	var result := edit_log.request_edit(player_id, cell, flip, eye)
	if not result.ok:
		return result
	apply_delta(result.delta)
	if partner != null:
		var other := edit_log.request_edit(player_id, partner, BlockLibrary.toggled(block_at(partner)), null)
		if other.ok:
			apply_delta(other.delta)
	return result


## S6-9. How the shut gate at `cell` opens for somebody whose eye is at `eye` (or null): the open block. It hangs on
## the end beside something that stays put (best a solid block, or else a fence; never another gate, so a pair opens from the
## middle), and swings away from them, unless something is in its way on that side only.
func gate_swing(cell: Vector3i, eye: Variant) -> int:
	var axis := BlockLibrary.way_of(block_at(cell))
	var along := Vector3i(1, 0, 0) if axis == 0 else Vector3i(0, 0, 1)
	var over := Vector3i(0, 0, 1) if axis == 0 else Vector3i(1, 0, 0)
	var high := _holds_gate(cell + along) > _holds_gate(cell - along)
	var up := true
	if eye is Vector3:
		up = ((eye as Vector3) - Vector3(cell) - Vector3(0.5, 0.5, 0.5)).dot(Vector3(over)) <= 0.0
	var away := over if up else -over
	if not BlockLibrary.walk_through(block_at(cell + away)) and BlockLibrary.walk_through(block_at(cell - away)):
		up = not up
	return BlockLibrary.GATE_SWUNG + axis * 4 + (2 if high else 0) + (1 if up else 0)


## How well a gate hangs on what is at `cell`.
func _holds_gate(cell: Vector3i) -> int:
	var id := block_at(cell)
	if is_solid(id):
		return 2
	return 1 if BlockLibrary.run_start(id) == BlockLibrary.FENCE else 0


## HOST. S5-6: `player_id` picks the berries at `cell`: they go in their pack and the bush stays, to
## ripen again (PlantGrower). Refused if there is no room for them.
func host_pick(player_id: int, cell: Vector3i, eye: Variant) -> Dictionary:
	var inv: Inventory = inventories.get(player_id)
	if inv == null:
		return {"ok": false, "error": "no_inventory"}
	if Farming.is_ripe(block_at(cell)):
		return _pick(player_id, cell, eye, inv)
	var cactus := block_at(cell) == TerrainGenerator.FRUIT_CACTUS  # (S27-5)
	var what := FRUIT if cactus else "berries"
	if not inv.can_add(what, BERRIES_MAX):
		return {"ok": false, "error": "no_space"}
	var result := edit_log.request_edit(player_id, cell, TerrainGenerator.CACTUS if cactus else TerrainGenerator.BERRY_BUSH, eye)
	if result.ok:
		inv.add(what, FRUITS if cactus else _berries_at(cell, int(result.delta.seq)))
		apply_delta(result.delta)
	return result


## What a cactus bears, and how many.
const FRUIT := "cactus_fruit"
const FRUITS := 2


## How many berries a ripe bush gives this time.
static func _berries_at(cell: Vector3i, seq: int) -> int:
	return BERRIES_MIN + int(TerrainGenerator.roll(seq, cell.x, cell.y * 7919 + cell.z) * (BERRIES_MAX - BERRIES_MIN + 1))


## Which way a bed placed at `pos` by a player whose eye is at `eye` points (towards its head): the
## way they face, along x or z. +x if `eye` is null.
static func bed_direction(eye: Variant, pos: Vector3i) -> Vector3i:
	if not eye is Vector3:
		return Vector3i(1, 0, 0)
	var d := Vector3(pos) + Vector3(0.5, 0, 0.5) - (eye as Vector3)
	if absf(d.x) >= absf(d.z):
		return Vector3i(1 if d.x >= 0.0 else -1, 0, 0)
	return Vector3i(0, 0, 1 if d.z >= 0.0 else -1)


## The other half of the bed at `cell` (its head for a foot, its foot for a head), or null if `cell`
## is not a bed or has lost its other half. Beds side by side never mix up: a half next to two
## possible partners picks the one with no other choice.
func bed_partner(cell: Vector3i) -> Variant:
	var id := block_at(cell)
	var want := BlockLibrary.BED_HEAD if id == BlockLibrary.BED else (BlockLibrary.BED if id == BlockLibrary.BED_HEAD else -1)
	if want < 0:
		return null
	var found: Array[Vector3i] = []
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		if block_at(cell + d) == want:
			found.append(cell + d)
	if found.size() > 1:
		for c in found:
			var choices := 0
			for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				if block_at(c + d) == id:
					choices += 1
			if choices == 1:
				return c
	return found[0] if not found.is_empty() else null


## HOST. Places a whole bed (foot at `foot`, head one step along `dir`) as a world edit (tests and
## debug). Returns true if both halves were placed.
func world_bed(foot: Vector3i, dir: Vector3i = Vector3i(1, 0, 0)) -> bool:
	return world_edit(foot, BlockLibrary.BED).ok and world_edit(foot + dir, BlockLibrary.BED_HEAD).ok


## HOST. An edit made by the world itself (a sapling growing), not by a player: no inventory, no
## reach check. Recorded with player id 0 and broadcast like any other edit.
func world_edit(pos: Vector3i, block_id: int) -> Dictionary:
	var kept := _must_stay(pos)
	if kept != "":
		return {"ok": false, "error": kept}
	var result := edit_log.request_edit(WORLD_ID, pos, block_id, null)
	if result.ok:
		apply_delta(result.delta)
	return result


func _must_stay(pos: Vector3i) -> String:
	return str(keep_block.call(pos)) if keep_block.is_valid() else ""


## S11-1: what digging up block `id` gives that `inv` has no room for (then it is lost), or "".
func no_room_for(id: int, inv: Inventory) -> String:
	var block := BlockLibrary.item_block(id) if id != TerrainGenerator.AIR else -1
	var item := registry.item_for_block(block) if block >= 0 else ""
	if item == "" or inv == null:
		return ""
	item = registry.drop_of(item)
	return "" if inv.can_add(item, 1) else item


## The block's item, and its bonus_drop if the roll (repeatable: from the edit's seq and position)
## comes up. A full inventory simply loses the drop for now.
func _give_drops(inv: Inventory, old_id: int, pos: Vector3i, seq: int) -> void:
	if old_id == TerrainGenerator.AIR:
		return
	var block := BlockLibrary.item_block(old_id)  # every way a stair or door faces gives the same item
	if block < 0:
		return  # a door's upper half: the lower half gives the door back
	var drop := registry.item_for_block(block)
	if drop == "":
		return
	inv.add(registry.drop_of(drop), 1)
	if FestiveShapes.is_tree(old_id):  # (and what hung on it)
		for item: String in Christmas.TRIMMINGS:
			if (old_id - FestiveShapes.TREE) & int(Christmas.TRIMMINGS[item]):
				inv.add(item, 1)
	if old_id == TerrainGenerator.RIPE_BERRY_BUSH:
		inv.add("berries", _berries_at(pos, seq))
	if old_id == TerrainGenerator.FRUIT_CACTUS:
		inv.add(FRUIT, FRUITS)
	if Farming.is_ripe(old_id):  # (dug up instead of picked)
		_give_crop(inv, old_id, pos, seq, WORLD_ID, false)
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


## S22-1. Every peer: what the seed puts at `pos` is `id` now: draws it there, if that land is loaded and nobody has changed it. Returns
## true if something else was drawn there.
func repaint(pos: Vector3i, id: int) -> bool:
	if _voxel_tool == null or edit_log.get_block(pos) != WorldEditLog.NO_EDIT or not _voxel_tool.is_area_editable(AABB(Vector3(pos), Vector3.ONE)) \
			or _voxel_tool.get_voxel(pos) == id:
		return false
	_voxel_tool.set_voxel(pos, id)
	return true


## S22-1. What the seed was asked for before is not so any more.
func forget_columns() -> void:
	_columns = SeedVoxelGenerator.let_go(_columns)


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
