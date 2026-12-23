class_name GiveSync
extends Node
## S6-19: handing what you hold to a player in front of you. The HOST moves it from one inventory to the other, all in one
## step, so nothing is ever lost or doubled; what does not fit stays with the giver. A tool keeps its wear and enchantments.
##
##   C -> H   req_hand(to, slot, item, whole)   give one of `item` in my slot (or the whole stack) to player `to`
##   H -> C   handed(peer, item, n, giving)     to both: I gave to `peer` (giving), or got from them, `n` of `item`
##   H -> C   not_handed(why)                   it did not happen: ERRORS

## On this peer: it gave (`giving`) or got `n` of `item`; `peer` is the other player.
signal gave(peer: int, item: String, n: int, giving: bool)
## On this peer: the host could not do it. `why`: one of ERRORS.
signal refused(why: String)

## From the giver's eyes to the other player's middle, and how much further the host allows (people move meanwhile).
const REACH := 4.0
const SLACK := 1.5
const EYES := 1.6
const MIDDLE := 0.95
## How near the look must pass by somebody's middle (their height counts for less).
const AIM := 0.45
const HALF_HEIGHT := 0.85
## Milliseconds between two gifts of one player.
const GAP := 100
const ERRORS := {"too_far": "give.too_far", "no_space": "give.no_space", "changed": "give.changed"}

var building: BuildingController
var is_host := true
## Callable(peer) -> Node3D: that player's body, or null. HOST.
var player_for: Callable
## Callable() -> Dictionary: peer -> body, of every player here (every peer).
var bodies: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## This peer's number (tests set it).
var me_id := 0
var _last: Dictionary = {}  # HOST: peer -> when they last gave


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1
	if me_id == 0:
		me_id = BuildingController.LOCAL_PLAYER_ID if is_host else multiplayer.get_unique_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(func(peer: int) -> void: _last.erase(peer))


## The player looked at from `eye` along `forward`, within REACH: their peer number, or 0. `blocked`: Callable(from, to)
## -> bool, a wall between.
func player_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> int:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var best := 0
	var nearest := REACH
	for peer: int in all:
		if peer == me_id or not is_instance_valid(all[peer]):
			continue
		var middle := (all[peer] as Node3D).global_position + Vector3(0, MIDDLE, 0)
		var along := (middle - eye).dot(forward)
		if along <= 0.0 or eye.distance_to(middle) > nearest:
			continue
		var off := eye + forward * along - middle
		if Vector2(off.x, off.z).length() > AIM or absf(off.y) > HALF_HEIGHT:
			continue
		if blocked.is_valid() and blocked.call(eye, middle):
			continue
		best = peer
		nearest = eye.distance_to(middle)
	return best


## Gives one of `item` in slot `slot` of this player's inventory (`whole`: all of that stack) to player `to`.
func request_hand(to: int, slot: int, item: String, whole: bool) -> void:
	if item == "" or to == me_id:
		return
	if is_host:
		var why := handle_hand(me_id, to, slot, item, whole)
		if ERRORS.has(why):
			refused.emit(why)
	else:
		_send(1, &"req_hand", [to, slot, item, whole])


## HOST. Returns "" or why not: one of ERRORS, or "malformed", "too_fast", "no_player".
func handle_hand(from: int, to: Variant, slot: Variant, item: Variant, whole: Variant) -> String:
	if not (to is int and slot is int and item is String and whole is bool) or to == from:
		return "malformed"
	var mine: Inventory = building.inventories.get(from)
	var theirs: Inventory = building.inventories.get(to)
	if mine == null or theirs == null:
		return "no_player"
	var now := Time.get_ticks_msec()
	if _last.has(from) and now - int(_last[from]) < GAP:
		return "too_fast"
	_last[from] = now
	var a: Variant = player_for.call(from) if player_for.is_valid() else null
	var b: Variant = player_for.call(to) if player_for.is_valid() else null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return "no_player"
	if ((a as Node3D).global_position + Vector3(0, EYES, 0)).distance_to((b as Node3D).global_position + Vector3(0, MIDDLE, 0)) > REACH + SLACK:
		return "too_far"
	if item == "" or str(mine.slot(slot).get("item", "")) != item:
		return "changed"  # (something else is there by now)
	var n := mine.hand_to(theirs, slot, whole)
	if n == 0:
		return "no_space"
	_tell(from, [to, item, n, true])
	_tell(to, [from, item, n, false])
	return ""


func _tell(peer: int, args: Array) -> void:
	if peer == me_id:
		gave.emit.callv(args)
	else:
		_send(peer, &"handed", args)


@rpc("any_peer", "call_remote", "reliable")
func req_hand(to: Variant, slot: Variant, item: Variant, whole: Variant) -> void:
	if not is_host or building == null:
		return
	var from := multiplayer.get_remote_sender_id()
	var why := handle_hand(from, to, slot, item, whole)
	if ERRORS.has(why):
		_send(from, &"not_handed", [why])


@rpc("authority", "call_remote", "reliable")
func handed(peer: int, item: String, n: int, giving: bool) -> void:
	gave.emit(peer, item, n, giving)


@rpc("authority", "call_remote", "reliable")
func not_handed(why: String) -> void:
	if ERRORS.has(why):
		refused.emit(why)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
