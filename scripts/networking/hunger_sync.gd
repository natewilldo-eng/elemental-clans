class_name HungerSync
extends Node
## S7-20: how hungry everyone is. The HOST keeps it by player ID (saved as "hunger"), lets it run down while they play, takes
## the half hearts an empty stomach costs (HealthSync) and fills it when they eat (FoodSync). The rules are in Hunger.
## It stands still in a Peaceful world, on a break, during the daze, and for someone who has not moved for a while.
##
##   C -> H   req_hunger()          once this peer's world is ready: "how hungry am I?"
##   H -> C   hunger_now(halves)    what this player has left, 0-10, whenever that changes
##
## Debug: /hunger, /hunger N (host, debug builds).

## On this peer: this player's halves changed.
signal changed
## On this peer: something to tell the player, once: "low" or "empty".
signal told(what: String)

## Someone who has not moved for this long has left the game standing: they do not get hungrier.
const IDLE_SECONDS := 180.0
const MAX_PLAYERS_SAVED := 256

var is_host := true
var local_peer := 1
var health: HealthSync
## This player's own (what HungerBar shows).
var halves := Hunger.HALVES
## HOST. player ID -> how they are (Hunger).
var kept: Dictionary = {}
## HOST. Callable(peer) -> Node3D or null: that player's body.
var player_for: Callable
## Optional (tests), as in HealthSync.
var transport: Callable

var _sent: Dictionary = {}  # HOST. peer -> the halves they were last told
var _stood: Dictionary = {}  # HOST. peer -> [where, for how long]


func setup(p_health: HealthSync, host_mode: int) -> void:
	health = p_health
	is_host = host_mode == 1


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_left.connect(forget)
	else:
		_send(1, &"req_hunger", [])


func _process(delta: float) -> void:
	if is_host:
		tick(delta)


# --- Host -------------------------------------------------------------------------------------------

## HOST. How `peer` is; someone new has just eaten.
func state_of(peer: int) -> Dictionary:
	return kept.get(health._pid(peer), Hunger.fresh())


## HOST. `seconds` pass for everyone in the game.
func tick(seconds: float) -> void:
	for peer: int in health.hearts.keys():
		var pid := health._pid(peer)
		if pid == "":
			continue
		if not kept.has(pid):
			if kept.size() >= MAX_PLAYERS_SAVED:
				continue
			kept[pid] = Hunger.fresh()
		if not (health.peaceful or health.daze_left.has(peer) or health.is_resting(peer) or _is_idle(peer, seconds)):
			kept[pid] = Hunger.after(kept[pid], seconds, health.level)
			_take(peer, kept[pid])
		_tell(peer)


## HOST. Takes what hunger has cost `peer` by now, but never their last half heart.
func _take(peer: int, state: Dictionary) -> void:
	if int(state.taken) < Hunger.due(state) and int(health.hearts[peer]) > 1 and health.hurt(peer, 1, "hunger") > 0:
		state.taken = int(state.taken) + 1


func _is_idle(peer: int, seconds: float) -> bool:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not (is_instance_valid(body) and body is Node3D):
		return false
	var at := (body as Node3D).global_position
	var was: Array = _stood.get(peer, [at, 0.0])
	_stood[peer] = [was[0], float(was[1]) + seconds] if at.distance_to(was[0]) < 0.5 else [at, 0.0]
	return float(_stood[peer][1]) > IDLE_SECONDS


## HOST. True if `peer` has room for something that fills `fill`.
func has_room(peer: int, fill: float) -> bool:
	return not health.peaceful and Hunger.has_room(state_of(peer), fill)


## HOST. `peer` ate something that fills `fill`.
func feed(peer: int, fill: float) -> void:
	var pid := health._pid(peer)
	if pid != "" and fill > 0.0 and (kept.has(pid) or kept.size() < MAX_PLAYERS_SAVED):
		kept[pid] = Hunger.fed(state_of(peer), fill)
		_tell(peer)


## HOST. How many times as fast the hearts of `peer` come back (HealthSync.fed).
func refill_of(peer: int) -> float:
	return Hunger.refill(state_of(peer))


## HOST. `peer` left the game. (How hungry they were is kept.)
func forget(peer: int) -> void:
	_sent.erase(peer)
	_stood.erase(peer)


func _tell(peer: int, again: bool = false) -> void:
	var now := Hunger.halves(float(state_of(peer).food))
	if not again and _sent.get(peer, -1) == now:
		return
	_sent[peer] = now
	if peer == local_peer and not transport.is_valid():
		receive_hunger(now)
	else:
		_send(peer, &"hunger_now", [now])


## HOST. {player ID: [food, empty, taken]}, saved as "hunger".
func to_save() -> Dictionary:
	var out := {}
	for pid: String in kept:
		out[pid] = [snappedf(kept[pid].food, 0.01), snappedf(kept[pid].empty, 0.1), kept[pid].taken]
	return out


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	kept = {}
	if d is Dictionary:
		for pid: Variant in d:
			if GameSettings.is_valid_id(pid) and kept.size() < MAX_PLAYERS_SAVED:
				kept[pid] = Hunger.clean(d[pid])


# --- Every peer -------------------------------------------------------------------------------------

func receive_hunger(now: Variant) -> void:
	if not now is int or now < 0 or now > Hunger.HALVES:
		return
	var was := halves
	halves = now
	changed.emit()
	if health != null and health.peaceful:
		return
	if now == 0 and was > 0:
		told.emit("empty")
	elif now > 0 and now <= Hunger.LOW and was > Hunger.LOW:
		told.emit("low")


## This player walks and runs this many times as fast.
func speed() -> float:
	return 1.0 if health == null or health.peaceful else Hunger.speed(halves)


@rpc("any_peer", "call_remote", "reliable")
func req_hunger() -> void:
	if is_host:
		_tell(multiplayer.get_remote_sender_id(), true)


@rpc("authority", "call_remote", "reliable")
func hunger_now(now: Variant) -> void:
	receive_hunger(now)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
