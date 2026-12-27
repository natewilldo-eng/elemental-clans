class_name TradeSync
extends Node
## S8-1: swapping things with the people of a village. What they offer is worked out from the seed and the day (Trades); the
## HOST says which day it is, makes the swaps, and keeps how often each has been made today (saved as "trades"). An offer
## is shared: what one player takes is gone for the others until tomorrow.
##
##   C -> H   req_trades()                       a guest who is ready asks
##   C -> H   req_swap(key, i, day)              make offer `i` of resident `key` (NpcSync), as it was on `day`
##   H -> C   trades_now(day, {offer key: times made}, [villages with a stall])
##   H -> C   swap_done(why)                     "" or REFUSED

## What is on offer, or how much is left of it, may be different now.
signal changed
## On the peer that asked: how it went, "" or REFUSED.
signal answered(why: String)

const CHECK_SECONDS := 1.0
const MAX_DONE := 4096
const REFUSED := {"not_enough": "trade.not_enough", "no_space": "trade.no_space", "gone": "trade.gone", "too_far": "trade.too_far", "closed": "trade.closed"}

var is_host := true
var building: BuildingController
var villages: VillageSync
## Optional (S15-1): people of restored towns swap as well.
var towns: TownSync
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable

var day := 0
## "<village>/<person>/<offer>" -> how often it has been made today.
var done: Dictionary = {}
## The villages with a market stall.
var stalls: Array = []

var _world_seed := 0
var _since := 0.0


func setup(world_seed: int, p_building: BuildingController, p_villages: VillageSync, host_mode: int, saved: Variant = null) -> void:
	_world_seed = world_seed
	building = p_building
	villages = p_villages
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		tick()
	else:
		_send(1, &"req_trades", [])


func _process(delta: float) -> void:
	_since += delta
	if _since < CHECK_SECONDS or building == null or not is_host:
		return
	_since = 0.0
	tick()


## HOST. A new day brings new offers, and a new stall one more.
func tick() -> void:
	var today := floori(villages._now())
	var with_stall: Array = villages.towns.keys().filter(func(id: String) -> bool: return has_stall(int(villages.towns[id].built)))
	if today == day and with_stall == stalls:
		return
	if today != day:
		done = {}
	day = today
	stalls = with_stall
	_tell_all()


## True once `built` stages of a village are there and one of them is its stall.
static func has_stall(built: int) -> bool:
	return (Favors.data().stages as Array).slice(0, built).any(func(s: Dictionary) -> bool: return s.what == "stall")


## Whoever `key` is, if they swap at all: {id (of their village or town), n (which of its people), place, work, stall}, or {}.
func who(key: String) -> Dictionary:
	var id := villages.village_of(key)
	if id == "":
		var them := towns.who(key) if towns != null else {}
		return them.merged({"stall": them.work == "shop"}) if not them.is_empty() else {}
	var n := person(key)
	return {"id": id, "n": n, "place": villages.awake[id].place, "work": villages.work_of(id, n), "stall": stalls.has(id)} if n >= 0 else {}


## The person `key` is in their village or town, or -1 for anybody else.
func person(key: String) -> int:
	var id := villages.village_of(key)
	if id == "":
		return int(towns.who(key).get("n", -1)) if towns != null else -1
	var tail := key.trim_prefix(str(villages.awake[id].home) + ":person")
	return int(tail) if tail.is_valid_int() else -1


## What resident `key` offers now: Trades.offers, each with "left" (how often it can still be made today). Empty for
## those who are not of a village or town.
func offers_of(key: String) -> Array[Dictionary]:
	var them := who(key)
	if them.is_empty():
		return []
	var out := Trades.offers(_world_seed, them.place, them.n, day, them.stall, them.work)
	for i in out.size():
		out[i]["left"] = maxi(Trades.times() - int(done.get("%s/%d/%d" % [them.id, them.n, i], 0)), 0)
	return out


## S15-2: the shop of a town is shut while its keeper sleeps.
func closed(key: String) -> bool:
	return towns != null and towns.who(key).get("work") == "shop" and NpcSync.is_bedtime(villages.npcs.hour())


## The player here makes offer `i` of resident `key`.
func request_swap(key: String, i: int) -> void:
	if is_host:
		handle_swap(BuildingController.LOCAL_PLAYER_ID, key, i, day)
	else:
		_send(1, &"req_swap", [key, i, day])


## HOST. Returns "" or why not (REFUSED, "malformed"). Either everything changes hands, or nothing does.
func handle_swap(peer: int, key: Variant, i: Variant, on_day: Variant) -> String:
	if not key is String or not i is int or not on_day is int:
		return "malformed"
	var offers := offers_of(key)
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(peer)
	var why := ""
	if closed(key):
		why = "closed"
	elif on_day != day or i < 0 or i >= offers.size() or offers[i].left <= 0 or not villages.npcs.residents.has(key):
		why = "gone"
	elif not body is Node3D or not is_instance_valid(body) or inv == null \
			or (body as Node3D).global_position.distance_to(villages.npcs.where(key).pos) > NpcSync.TALK_REACH + NpcSync.HOST_REACH_SLACK:
		why = "too_far"
	elif inv.count(offers[i].want) < offers[i].want_count:
		why = "not_enough"
	else:
		var after := inv.duplicate_inventory()
		after.remove(offers[i].want, offers[i].want_count)
		if not after.can_add(offers[i].give, offers[i].give_count):
			why = "no_space"
	if why == "":
		inv.remove(offers[i].want, offers[i].want_count)
		inv.add(offers[i].give, offers[i].give_count)
		var them := who(key)
		var at := "%s/%d/%d" % [them.id, them.n, i]
		done[at] = int(done.get(at, 0)) + 1
		_tell_all()
	if peer == BuildingController.LOCAL_PLAYER_ID:
		answered.emit(why)
	else:
		_send(peer, &"swap_done", [why])
	return why


func _tell_all() -> void:
	for other: int in building.inventories:
		if other != BuildingController.LOCAL_PLAYER_ID:
			_send(other, &"trades_now", [day, done, stalls])
	changed.emit()


func to_save() -> Dictionary:
	return {"day": day, "done": done.duplicate()}


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	day = 0
	done = {}
	if d is Dictionary:
		day = JsonUtil.int_or(d.get("day"), 0)
		done = _counts(d.get("done"))


static func _counts(d: Variant) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for at: Variant in d:
			var n := JsonUtil.int_or(d[at], 0)
			if at is String and (at as String).length() < 100 and n > 0 and out.size() < MAX_DONE:
				out[at] = mini(n, Trades.times())
	return out


# --- RPCs -------------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_trades() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"trades_now", [day, done, stalls])


@rpc("any_peer", "call_remote", "reliable")
func req_swap(key: Variant, i: Variant, on_day: Variant) -> void:
	if not is_host or building == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	if building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_swap(sender, key, i, on_day)


@rpc("authority", "call_remote", "reliable")
func trades_now(p_day: Variant, p_done: Variant, p_stalls: Variant) -> void:
	if not p_day is int or not p_done is Dictionary or not p_stalls is Array:
		return
	day = p_day
	done = _counts(p_done)
	stalls = (p_stalls as Array).filter(func(id: Variant) -> bool: return id is String)
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func swap_done(why: Variant) -> void:
	if why is String and (why == "" or REFUSED.has(why)):
		answered.emit(why)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
