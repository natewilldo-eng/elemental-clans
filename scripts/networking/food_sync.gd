class_name FoodSync
extends Node
## S7-5: eating. The HOST takes the dish out of the pack, gives hearts back (HealthSync) and keeps what each player has left of
## what it gave (Meals). It is not saved: who leaves the game starts without.
##
##   C -> H   req_eat(slot, item)         the player eats what is in that slot
##   H -> C   meal_now(left, item)        what they have left now: {"quick": seconds, "warm": seconds}
##   H -> C   meal_refused(why)           ERRORS

## On this peer: this player ate `item`.
signal ate(item: String)
signal refused(why: String)
## On this peer: what this player has left began or ran out.
signal changed

const EATS_PER_SECOND := 2.0
const ERRORS := {"full": "meal.full", "no_item": "meal.no_item"}

var is_host := true
var building: BuildingController
var health: HealthSync
## HOST. S7-20: how hungry everyone is. Null: nobody is.
var hunger: HungerSync
var local_peer := 1
## This player's: effect -> seconds left.
var mine: Dictionary = {}
## HOST. peer -> {effect -> seconds left}.
var left: Dictionary = {}
## Optional (tests), as in HealthSync.
var transport: Callable

var _last: Dictionary = {}


func setup(p_building: BuildingController, p_health: HealthSync, host_mode: int) -> void:
	building = p_building
	health = p_health
	is_host = host_mode == 1


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(forget)


func _process(delta: float) -> void:
	tick(delta)


## Time goes by, on every peer.
func tick(delta: float) -> void:
	for peer: int in left:
		_wear_off(left[peer], delta)
	if _wear_off(mine, delta):
		changed.emit()


## Takes `delta` seconds off everything in `of`. True if something ran out.
static func _wear_off(of: Dictionary, delta: float) -> bool:
	var over := false
	for effect: String in of.keys():
		of[effect] = float(of[effect]) - delta
		if float(of[effect]) <= 0.0:
			of.erase(effect)
			over = true
	return over


## HOST. True while `peer` is warm from what they ate.
func is_warm(peer: int) -> bool:
	return (left.get(peer, {}) as Dictionary).has("warm")


func forget(peer: int) -> void:
	left.erase(peer)
	_last.erase(peer)


## This peer: whether eating `item` would do this player any good, as far as they can see (the host has the last word).
func may_eat(item: String) -> bool:
	var mortal := health != null and not health.peaceful
	return Meals.would_help(item, mine, health.points if health != null else Hearts.MAX, mortal) \
		or (mortal and hunger != null and Hunger.has_room({"food": hunger.halves * Hunger.FULL / Hunger.HALVES}, Meals.fill(item)))


## This player eats what is in slot `slot` of their pack.
func request_eat(slot: int, item: String) -> void:
	if is_host:
		handle_eat(local_peer, slot, item)
	else:
		_send(1, &"req_eat", [slot, item])


## HOST. Returns "" or why not: one of ERRORS, or "malformed", "too_fast", "no_player".
func handle_eat(peer: int, slot: Variant, item: Variant, now_msec: int = -1) -> String:
	if building == null or not slot is int or not item is String or not Meals.can_eat(item):
		return "malformed"
	var inv: Inventory = building.inventories.get(peer)
	if inv == null or (health != null and (health.daze_left.has(peer) or health.is_resting(peer))):
		return "no_player"
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	if now - int(_last.get(peer, -100000)) < int(1000.0 / EATS_PER_SECOND):
		return "too_fast"
	_last[peer] = now
	if slot < 0 or slot >= inv.slot_count() or inv.slot(slot).get("item", "") != item:
		return _refuse(peer, "no_item")  # (it moved meanwhile)
	var has: Dictionary = left.get(peer, {})
	var points: int = health.hearts.get(peer, Hearts.MAX) if health != null else Hearts.MAX
	if not Meals.would_help(item, has, points, health != null and not health.peaceful) and not (hunger != null and hunger.has_room(peer, Meals.fill(item))):
		return _refuse(peer, "full")
	if not inv.take_from(slot, 1):
		return _refuse(peer, "no_item")
	left[peer] = Meals.after(item, has)
	if health != null:
		health.heal(peer, Meals.hearts(item))
	if hunger != null:
		hunger.feed(peer, Meals.fill(item))
	if peer == local_peer and not transport.is_valid():
		receive_meal(left[peer], item)
	else:
		_send(peer, &"meal_now", [left[peer], item])
	return ""


func _refuse(peer: int, why: String) -> String:
	if peer == local_peer and not transport.is_valid():
		refused.emit(why)
	else:
		_send(peer, &"meal_refused", [why])
	return why


func receive_meal(now: Variant, item: Variant) -> void:
	if not now is Dictionary or not item is String or not Meals.can_eat(item):
		return
	mine = {}
	for effect in Meals.EFFECTS:
		var s: Variant = (now as Dictionary).get(effect)
		if (s is float or s is int) and float(s) > 0.0 and float(s) <= Meals.LONGEST:
			mine[effect] = float(s)
	changed.emit()
	ate.emit(item)


@rpc("any_peer", "call_remote", "reliable")
func req_eat(slot: Variant, item: Variant) -> void:
	if is_host:
		handle_eat(multiplayer.get_remote_sender_id(), slot, item)


@rpc("authority", "call_remote", "reliable")
func meal_now(now: Variant, item: Variant) -> void:
	receive_meal(now, item)


@rpc("authority", "call_remote", "reliable")
func meal_refused(why: Variant) -> void:
	if why is String and ERRORS.has(why):
		refused.emit(why)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
