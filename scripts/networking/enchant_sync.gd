class_name EnchantSync
extends Node
## S6-3: enchanting tools (Enchantments) with the points that levels bring (Booklet.points). Done at a workbench or in
## an enchanted grove. The HOST checks and does it, takes the points, and mends tools that mend themselves.
##
##   C -> H   req_enchant(slot, id)            one more rank of `id` on the tool in that slot of the pack
##   H -> C   enchant_result(item, id, rank, error, gift)   `gift`: the tool has become everlasting as well
##
## The changed pack and booklet arrive as after anything else (EditSync, BookletSync).

## On the asking peer. `error`: "" or no_tool | missing_station | no_points | full | malformed | no_player.
signal enchant_finished(item: String, id: String, rank: int, error: String, gift: bool)

const MEND_SECONDS := 10.0

var is_host := true
var building: BuildingController
var booklet: BookletSync
var world_seed := 0
## HOST. Callable(peer) -> Node3D.
var player_for: Callable
## HOST. Callable(peer) -> bool: that they do not ask too fast. Optional.
var allow: Callable
## HOST. Callable() -> float in 0..1, for the gift; tests replace it.
var luck: Callable = func() -> float: return randf()
var transport: Callable

var _since := 0.0


func setup(p_building: BuildingController, p_booklet: BookletSync, p_seed: int, host_mode: int) -> void:
	building = p_building
	booklet = p_booklet
	world_seed = p_seed
	is_host = host_mode == 1


func _process(delta: float) -> void:
	if not is_host or building == null:
		return
	_since += delta
	if _since >= MEND_SECONDS:
		_since = 0.0
		mend_all()


## HOST. Every tool with "mending" in a player's pack gets a little better.
func mend_all() -> void:
	for peer: int in building.inventories:
		var inv: Inventory = building.inventories[peer]
		if inv == null:
			continue
		for i in inv.slot_count():
			var by := int(Enchantments.strength(inv.enchantments(i), "mending"))
			if by > 0:
				inv.mend(i, by)


## The local player asks for one more rank of `id` on the tool in slot `slot`.
func request(slot: int, id: String) -> void:
	if is_host:
		var r := handle_enchant(BuildingController.LOCAL_PLAYER_ID, slot, id)
		enchant_finished.emit(r.item, id, r.rank, r.error, r.gift)
	else:
		_send(1, &"req_enchant", [slot, id])


## HOST. {item, rank, error, gift}.
func handle_enchant(sender: int, slot: Variant, id: Variant) -> Dictionary:
	if not slot is int or not id is String or (allow.is_valid() and not allow.call(sender)):
		return _no("", "malformed")
	var inv: Inventory = building.inventories.get(sender)
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if inv == null or body == null:
		return _no("", "no_player")
	var item := str(inv.slot(slot).get("item", ""))
	var grove := Glades.inside(world_seed, body.global_position)
	var why := why_not(inv, slot, id, booklet.points_of(sender), grove or CraftSync.stations_near(building, body.global_position).has("workbench"))
	if why != "":
		return _no(item, why)
	booklet.count(sender, "spent", Enchantments.next_cost(inv.enchantments(slot), id))
	booklet.count(sender, "enchanted")
	var gift := false
	if not inv.enchantments(slot).has("everlasting"):
		gift = luck.call() < Enchantments.gift_chance(booklet.without_gift(sender), grove)
		booklet.gift_came(sender, gift)
	inv.enchant(slot, id)
	if gift:
		inv.enchant(slot, "everlasting")
	booklet.check()
	return {"item": item, "rank": int(inv.enchantments(slot)[id]), "error": "", "gift": gift}


## Why `id` cannot go on the tool in slot `slot` of `inv` with `points` to spend, or "". `here`: at a workbench or in a grove.
static func why_not(inv: Inventory, slot: int, id: String, points: int, here: bool) -> String:
	if inv.uses_left(slot) < 0:
		return "no_tool"
	var cost := Enchantments.next_cost(inv.enchantments(slot), id)
	if cost < 0:
		return "full"
	if not here:
		return "missing_station"
	return "no_points" if points < cost else ""


static func _no(item: String, why: String) -> Dictionary:
	return {"item": item, "rank": 0, "error": why, "gift": false}


@rpc("any_peer", "call_remote", "reliable")
func req_enchant(slot: Variant, id: Variant) -> void:
	if not is_host or building == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	var r := handle_enchant(sender, slot, id)
	_send(sender, &"enchant_result", [r.item, id if id is String else "", r.rank, r.error, r.gift])


@rpc("authority", "call_remote", "reliable")
func enchant_result(item: String, id: String, rank: int, error: String, gift: bool) -> void:
	enchant_finished.emit(item, id, rank, error, gift)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
