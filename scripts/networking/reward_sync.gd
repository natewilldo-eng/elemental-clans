class_name RewardSync
extends Node
## Chore rewards over the network (S3-15). When a real-world task is finished (BreakTime), that player
## earns a prize, drawn at random by the host from data/prizes.json (S5-18); the Sunrise Lantern among
## them is found nowhere else. The host keeps every inventory, so the player only asks and the host gives
## it. (S5-19: one of the prizes is an accessory to wear that this player does not have yet: AccessoryStore.)
## (S5-38: another is a paint for the jeep: JeepPaints, kept there too.)
## (Under the host's own parent controls ParentSync calls give_prize itself.)
##
## (S18-8: or it is one that a parent has chosen for that task: one of choices().)
##
##   C -> H   req_reward(wish)      host adds a prize to that player's pack (wish: the chosen one, or "")
##   H -> C   reward_result(error, item, count)  error "" when it arrived, else no_space | too_many | no_player
##
## The PIN check happens on the player's computer, which the host cannot see, so the host caps
## rewards at MAX_PER_DAY per player (by player ID) per real day.
## The world adds this node (named "RewardSync") from its first frame and calls attach() later.

## Emitted on the asking peer when the host answered (host: at once). `error` is "" on success.
signal reward_finished(error: String)
## HOST. `peer` won an accessory or a paint (it is in `accessories` already).
signal accessory_won(peer: int)

const ITEM := "sunrise_lantern"
const MAX_PER_DAY := 10
## The `item` of the prize that is an accessory; which one is chosen when it is given.
const ACCESSORY := "accessory"
## The `item` of the prize that is a paint for the jeep; which one is chosen when it is given.
const PAINT := "paint"
const PRIZES_PATH := "res://data/prizes.json"

var building: BuildingController
var is_host := true
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable(peer) -> String: that player's ID (MultiplayerManager's by default).
var player_id_for: Callable
## Optional Callable() -> String: today's date (tests).
var today: Callable

## HOST. Who has won which accessory. Null: only items are given.
var accessories: AccessoryStore
## [{item, count, weight}] to draw from (loaded in attach).
var prizes: Array = []
## What the last reward_finished without an error was: {item, count}; item "wear:<id>" for an accessory, "paint:<id>" for a paint.
var last_prize: Dictionary = {}
var rng := RandomNumberGenerator.new()

var _given: Dictionary = {}  # player ID -> [date, count]
var _drawn: Dictionary = {}  # player ID -> the prize drawn that did not fit yet


## `host_mode`: 1 host, 0 client, -1 (default) decide from the multiplayer peer.
func attach(p_building: BuildingController, host_mode: int = -1) -> void:
	building = p_building
	if prizes.is_empty() and building != null:
		prizes = read_prizes(JsonUtil.read_file(PRIZES_PATH), building.registry)
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1


## The usable prizes in `raw` (data/prizes.json); a Sunrise Lantern if there are none.
static func read_prizes(raw: Variant, registry: ItemRegistry) -> Array:
	var out: Array = []
	if raw is Dictionary and raw.get("prizes") is Array:
		for p: Variant in raw.prizes:
			if not p is Dictionary:
				continue
			var own := ""
			for kind: String in [ACCESSORY, PAINT]:
				if p.get(kind) is bool and p[kind]:
					own = kind
			if own == "" and (not p.get("item") is String or not registry.has_item(p.item)):
				continue
			var weight: Variant = p.get("weight", 1)
			if (weight is float or weight is int) and float(weight) > 0.0:
				if own != "":
					out.append({"item": own, "count": 1, "weight": float(weight)})
					continue
				out.append({"item": p.item, "count": clampi(JsonUtil.int_or(p.get("count"), 1), 1, registry.max_stack(p.item)), "weight": float(weight)})
	return out if not out.is_empty() else [{"item": ITEM, "count": 1, "weight": 1.0}]


## S18-8: what a parent can choose from: things to wear, paints for the jeep, and the items among the prizes: [[prize, name], ...]
## in three lists. A prize is "wear:<id>", "paint:<id>" or an item's id.
static func choices(registry: ItemRegistry) -> Array[Array]:
	var wear: Array = Accessories.prizes().map(func(a: String) -> Array: return [Accessories.PRIZE_PREFIX + a, Accessories.name_of(a)])
	var paint: Array = JeepPaints.all().keys().map(func(p: String) -> Array: return [JeepPaints.PRIZE_PREFIX + p, JeepPaints.name_of(p)])
	var items: Array = []
	for p: Dictionary in read_prizes(JsonUtil.read_file(PRIZES_PATH), registry):
		if not p.item in [ACCESSORY, PAINT]:
			items.append([p.item, registry.display_name(p.item) if p.count == 1 else "%d x %s" % [p.count, registry.display_name(p.item)]])
	return [wear, paint, items]


## The name of `prize` (one of choices()), or "" if it is none.
static func prize_name(prize: String, registry: ItemRegistry) -> String:
	for list: Array in choices(registry):
		for c: Array in list:
			if c[0] == prize:
				return c[1]
	return ""


## HOST. Gives `peer` the prize that was chosen. "" if they have it now, "no_space", or "none": there is no such prize, or they have it
## already (something to wear, a paint): then they get a surprise.
func _give_chosen(peer: int, id: String, wish: String) -> String:
	if wish.begins_with(Accessories.PRIZE_PREFIX):
		var a := wish.trim_prefix(Accessories.PRIZE_PREFIX)
		if accessories == null or not a in Accessories.prizes() or not accessories.give(id, a):
			return "none"
	elif wish.begins_with(JeepPaints.PRIZE_PREFIX):
		if accessories == null or not accessories.give_paint(id, wish.trim_prefix(JeepPaints.PRIZE_PREFIX)):
			return "none"
	else:
		for p: Dictionary in prizes:
			if p.item == wish and not wish in [ACCESSORY, PAINT]:
				var inv: Inventory = building.inventories[peer]
				if inv.duplicate_inventory().add(p.item, p.count) > 0:
					return "no_space"
				inv.add(p.item, p.count)
				last_prize = {"item": p.item, "count": p.count}
				return ""
		return "none"
	last_prize = {"item": wish, "count": 1}
	accessory_won.emit(peer)
	return ""


## One of the prizes, by weight (`items_only`: never an accessory or a paint).
func draw(items_only: bool = false) -> Dictionary:
	var from := prizes.filter(func(p: Dictionary) -> bool: return not items_only or not p.item in [ACCESSORY, PAINT])
	if from.is_empty():
		return {"item": ITEM, "count": 1, "weight": 1.0}
	var all := 0.0
	for p: Dictionary in from:
		all += float(p.weight)
	var at := rng.randf() * all
	for p: Dictionary in from:
		at -= float(p.weight)
		if at < 0.0:
			return p
	return from[-1]


## The local player asks for the reward they earned. The answer arrives as reward_finished.
func request_reward(wish: String = "") -> void:
	if is_host:
		reward_finished.emit(handle_reward(BuildingController.LOCAL_PLAYER_ID, wish))
	else:
		_send(1, &"req_reward", [wish])


## HOST. Gives player `sender` a prize (last_prize), at most MAX_PER_DAY a day. Returns "" or an error code.
func handle_reward(sender: int, wish: String = "") -> String:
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
	var error := give_prize(sender, wish)
	if error != "":
		return error
	g[1] = int(g[1]) + 1
	_given[id] = g
	return ""


## HOST. Puts a prize drawn at random (or the one chosen, `wish`) in `peer`'s pack. If it does not fit, the same one is offered next
## time. Returns "" (see last_prize) or an error.
func give_prize(peer: int, wish: String = "") -> String:
	var inv: Inventory = building.inventories.get(peer) if building != null else null
	if inv == null:
		return "no_player"
	var id := _player_id(peer)
	if wish != "":
		var chosen := _give_chosen(peer, id, wish)
		if chosen != "none":
			return chosen
	var prize: Dictionary = _drawn.get(id, {})
	if prize.is_empty():
		prize = draw()
		if prize.item == ACCESSORY:
			var left: Array[String] = []
			if accessories != null:
				left = accessories.missing(id)
			if not left.is_empty() and accessories.give(id, left[rng.randi() % left.size()]):
				last_prize = {"item": Accessories.PRIZE_PREFIX + accessories.owned(id)[-1], "count": 1}
				accessory_won.emit(peer)
				return ""
			prize = draw(true)  # they have them all
		elif prize.item == PAINT:
			var paints: Array[String] = []
			if accessories != null:
				paints = accessories.missing_paints(id)
			if not paints.is_empty() and accessories.give_paint(id, paints[rng.randi() % paints.size()]):
				last_prize = {"item": JeepPaints.PRIZE_PREFIX + accessories.paints(id)[-1], "count": 1}
				accessory_won.emit(peer)
				return ""
			prize = draw(true)
	if inv.duplicate_inventory().add(prize.item, prize.count) > 0:
		_drawn[id] = prize
		return "no_space"
	inv.add(prize.item, prize.count)
	_drawn.erase(id)
	last_prize = {"item": prize.item, "count": prize.count}
	return ""


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_reward(wish: Variant = "") -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var error := handle_reward(sender, BreakTime.clean_prize(wish))
	if error != "not_joined":
		_send(sender, &"reward_result", [error, last_prize.get("item", ""), last_prize.get("count", 0)] if error == "" else [error, "", 0])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func reward_result(error: Variant, item: Variant = "", count: Variant = 0) -> void:
	last_prize = {"item": str(item), "count": JsonUtil.int_or(count, 1)}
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
