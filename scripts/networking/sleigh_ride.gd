class_name SleighRide
extends Node
## S8-7: a ride in the mended sleigh (SleighSync): after dark up to four climb in, a little later the reindeer take off, fly a
## wide round over the land and come down where they started. The HOST says who sits in it and when it leaves; the way it
## goes comes from the seed and the clock alone (Sleigh.route), so every peer flies it by itself.
##
##   C -> H   req_ride_leave()        climb out (before it leaves), or: this player was taken elsewhere
##   H -> C   ride_state(state)       {riders: [peer or 0 x 4], at: seconds since it left, below 0 before} or {} when it is over
##
## Climbing in is E at the sleigh (SleighSync.handle_use calls board).

## Where they sit, in the sleigh: two on the bench, two up on the sack behind. (As with the jeep: where their feet would be
## if they stood. PlayerBody puts someone sitting 0.35 lower.)
const SEATS := [Vector3(-0.27, 0.36, 0.1), Vector3(0.27, 0.36, 0.1), Vector3(-0.27, 0.68, 0.78), Vector3(0.27, 0.68, 0.78)]
## Seconds from the first one climbing in until it leaves.
const WAIT := 12.0

var sync: SleighSync
var bodies: Callable
var local_player: Callable
## HOST. Callable(peer) -> bool: they sit, lie or ride somewhere else.
var busy: Callable
## Callable() -> float, and Callable() -> int: the shared clock.
var hour: Callable
var day: Callable
var transport: Callable
var is_host := true
var local_peer := BuildingController.LOCAL_PLAYER_ID

var riders: Array[int] = [0, 0, 0, 0]
## Every peer: where the sleigh is now, while somebody rides.
var at := Transform3D.IDENTITY
## The day it last flew with somebody: it does not cross the sky by itself as well that night.
var flew_on := -1
var _leaves := 0  # (Time.get_ticks_msec)
var _route: Dictionary = {}
var _told_lift := false
var _had_me := false
var _turned_from := 0.0
var _my_seat := 0
var _rode: Array[int] = []  # who sat in it just now: each of them has a place of their own


func setup(p_sync: SleighSync, host_mode: int) -> void:
	sync = p_sync
	is_host = host_mode == 1
	sync.ride = self


func is_active() -> bool:
	return riders.any(func(p: int) -> bool: return p != 0)


## Seconds since it left; below 0 while it waits.
func seconds() -> float:
	return (Time.get_ticks_msec() - _leaves) / 1000.0


func is_flying() -> bool:
	return is_active() and seconds() >= 0.0


func is_riding(peer: int) -> bool:
	return peer != 0 and peer in riders


## True on a night that somebody rode in it.
func flew_tonight() -> bool:
	return flew_on >= 0 and day.is_valid() and flew_on == day.call()


## True while the local player sits in it, and still may climb out.
func may_leave() -> bool:
	return is_riding(local_peer) and not is_flying()


## HOST. `peer` climbs in. Returns what came of it (a key of SleighSync.TOLD).
func board(peer: int) -> String:
	if is_riding(peer) or sync.is_away() or (busy.is_valid() and busy.call(peer)):
		return "busy"
	if hour.is_valid() and not LanternWalk.is_dark(hour.call()):
		sync._say(peer, "rest", {})
		return "rest"
	var seat := riders.find(0)
	if seat < 0:
		sync._say(peer, "full", {})
		return "full"
	if not is_active():
		_leaves = Time.get_ticks_msec() + int(WAIT * 1000.0)
	riders[seat] = peer
	_changed()
	sync._say(peer, "aboard", {"left": ceili(-seconds())})
	return "aboard"


## HOST. `peer` gets out of it, wherever it is (they were taken elsewhere, or it has not left yet).
func get_out(peer: int) -> void:
	if is_riding(peer):
		riders[riders.find(peer)] = 0
		_changed()


func request_leave() -> void:
	if is_host:
		_leave(local_peer)
	else:
		_send(1, &"req_ride_leave", [])


func _leave(peer: int) -> void:
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	# In the air only somebody who is not in it any more (they woke in their bed) leaves it.
	if not is_flying() or not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(at.origin) > 6.0:
		get_out(peer)


func _changed() -> void:
	_refresh()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, &"ride_state", [state()])


func state() -> Dictionary:
	return {"riders": riders.duplicate(), "at": seconds()} if is_active() else {}


func receive_state(s: Variant) -> void:
	riders.assign([0, 0, 0, 0])
	if s is Dictionary and s.get("riders") is Array and (s.riders as Array).size() == SEATS.size() and s.get("at") is float and is_finite(s.at) \
			and (s.riders as Array).all(func(p: Variant) -> bool: return p is int):
		riders.assign(s.riders)
		_leaves = Time.get_ticks_msec() - int(clampf(s.at, -WAIT, Sleigh.RIDE_SECONDS) * 1000.0)
	_refresh()


func _process(delta: float) -> void:
	if sync == null or not is_active():
		return
	if is_host:
		var all: Dictionary = bodies.call() if bodies.is_valid() else {}
		for peer in riders.duplicate():
			if peer != 0 and not all.has(peer):
				get_out(peer)
		if not is_active():
			return
		if seconds() >= Sleigh.RIDE_SECONDS or not sync.is_ready():
			riders.assign([0, 0, 0, 0])
			_changed()
			return
	step(delta)


## Moves it and everyone in it to where they are now.
func step(_delta: float) -> void:
	if _route.is_empty():
		_route = Sleigh.route(sync.building.edit_log.world_seed, sync.pos, sync.yaw)
	var now := clampf(seconds(), 0.0, Sleigh.RIDE_SECONDS)
	at = Sleigh.on_route(_route, now)
	if is_flying():
		flew_on = day.call() if day.is_valid() else 0
		if not _told_lift:
			_told_lift = true
			if is_riding(local_peer):
				sync.show_told("lifts", {})
	var heading := Sleigh.heading(_route, now)
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null and is_riding(local_peer):
		if me.riding:
			me.rotation.y += wrapf(heading - _turned_from, -PI, PI)
		else:  # they were taken elsewhere
			riders[riders.find(local_peer)] = 0
			_had_me = false
			if is_host:
				_changed()
			else:
				_send(1, &"req_ride_leave", [])
	_turned_from = heading
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for i in SEATS.size():
		var who: Variant = all.get(riders[i]) if riders[i] != 0 else null
		if who is Node3D and is_instance_valid(who):
			(who as Node3D).global_position = at * (SEATS[i] as Vector3)


## What follows from a new state, on every peer.
func _refresh() -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	var mine := is_riding(local_peer)
	if me != null and mine and not _had_me:
		_turned_from = sync.yaw
		_my_seat = riders.find(local_peer)
		me.start_riding(sync.yaw)
	elif me != null and not mine and _had_me and me.riding:
		me.stop_riding(stand_by(_my_seat))
		if not is_active() and _told_lift:
			sync.show_told("down", {})
	_had_me = mine
	_rode.assign(riders.filter(func(p: int) -> bool: return p != 0))
	if not is_active():
		_route = {}
		_told_lift = false


## A place to stand beside it for whoever sat in `seat`: another one for each seat (S8-16), where nobody else is standing.
func stand_by(seat: int = 0) -> Vector3:
	var spots := _spots()
	var i := seat
	while i < spots.size():
		if not _is_taken(spots[i]):
			return spots[i]
		i += SEATS.size()  # (so that two seats never choose the same one)
	if seat < spots.size():
		return spots[seat]
	return sync.pos + Vector3(-0.4 if seat % 2 == 0 else 0.4, 1.8, -0.5 if seat < 2 else 0.5).rotated(Vector3.UP, sync.yaw)


## Everywhere around it that one can stand, nearest first, each in a block of its own.
func _spots() -> Array[Vector3]:
	var found: Array[Vector3] = []
	var cells := {}
	for wider: float in [0.0, 1.2, 2.4]:
		for out: Vector3 in [Vector3(-1.7, 0, 0.3), Vector3(1.7, 0, 0.3), Vector3(-1.7, 0, 1.5), Vector3(1.7, 0, 1.5), Vector3(0, 0, 2.4), Vector3(-1.7, 0, -1.0), Vector3(1.7, 0, -1.0)]:
			var p := sync.pos + (out + out.normalized() * wider).rotated(Vector3.UP, sync.yaw)
			var cell := Vector2i(floori(p.x), floori(p.z))
			if cells.has(cell):
				continue
			cells[cell] = true
			var y: Variant = Sleigh.stand(sync.building.block_at, cell.x, cell.y, roundi(sync.pos.y))
			if y is int:
				found.append(Vector3(cell.x + 0.5, int(y) + 0.05, cell.y + 0.5))
	return found


func _is_taken(spot: Vector3) -> bool:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		var body: Variant = all[peer]
		if peer != local_peer and not peer in _rode and body is Node3D and is_instance_valid(body) and (body as Node3D).global_position.distance_to(spot) < 0.9:
			return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func req_ride_leave() -> void:
	if is_host and sync != null:
		_leave(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func ride_state(s: Variant) -> void:
	receive_state(s)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
