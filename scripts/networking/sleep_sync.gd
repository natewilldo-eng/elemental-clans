class_name SleepSync
extends Node
## Sleeping through the night (S3-11). Once evening comes (DayClock.is_sleep_time) a player can lie
## down in a bed (BlockLibrary.BED and BED_HEAD, two blocks long) with E or a right click. When every
## player in the world is in bed, they rest for REST_SECONDS (S3-17), then the HOST moves the time on to the morning (DayClock.wake_hour) for everyone, and the morning is saved like
## any other time. Anyone can get up again before then (moving, jumping or E), which cancels it.
##
##   C -> H     req_sleep(cell)                 lie down in the bed at `cell`
##   C -> H     req_wake()                      get up
##   H -> C     sleep_refused(error)            to the player who asked
##   H -> all   sleepers(peers, total, rest)    who is in bed now, out of how many players; rest: seconds
##                                              until morning once all are in bed (0: not yet)
##   H -> all   morning()                       everyone slept: it is morning, all get up
##
## The host checks: it is sleep time, the cell holds a bed, the player stands close to it, and
## nobody else is lying in it. A player who walks away or leaves the game is no longer in bed.

## On every peer: who is in bed now (peer IDs) out of `total` players. `rest`: everyone is in bed and
## morning comes in this many seconds (0: someone is still up).
signal sleepers_changed(peers: Array, total: int, rest: float)
## On every peer: everyone slept and it is morning.
signal woke_up
## On the asking peer: the host would not let this player lie down (an error code below).
signal refused(error: String)
## HOST: `peer` lay down in the bed whose foot is `foot` (S4-15: they wake there after a daze).
signal went_to_bed(peer: int, foot: Vector3i)

## How far from a bed (its top) a player may stand to lie down. Further than STAY_DISTANCE away
## (walked off, or pushed) they are no longer in bed. Each peer moves its own player onto the bed.
const REACH := 4.0
const STAY_DISTANCE := 4.5
## Once everyone is in bed they rest this long before the morning (getting up cancels it).
const REST_SECONDS := 10.0

var building: BuildingController
var day_night: DayNight
## HOST, optional (S15-2). Callable(where one lies: Vector3) -> bool: somebody of a town is asleep there.
var occupied: Callable
var is_host := true
## HOST: Callable(peer) -> Node3D, that player's body (or null).
var player_for: Callable
## HOST: Callable() -> Array of the peer IDs in the world. Default: MultiplayerManager.players.
var player_peers: Callable
## HOST: Callable(peer) -> bool: is that player on a break? Nobody waits for them to go to bed.
var resting: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## HOST: peer -> the foot (Vector3i) of the bed they lie in.
var in_bed: Dictionary = {}
## Every peer: who the host last said is in bed.
var asleep: Array = []
## HOST: how long everyone rests before the morning (tests set 0 for at once).
var rest_seconds := REST_SECONDS
## HOST: seconds of rest left once everyone is in bed, or -1 while someone is still up.
var resting_left := -1.0


## `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer.
func setup(p_building: BuildingController, p_day_night: DayNight, host_mode: int = -1) -> void:
	building = p_building
	day_night = p_day_night
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1


## The top middle of the block at `cell`.
static func bed_top(cell: Vector3i) -> Vector3:
	return Vector3(cell) + Vector3(0.5, BlockLibrary.SMALL[BlockLibrary.BED].size.y, 0.5)


## The foot of the whole bed that `cell` (either half) belongs to, or null if it is no whole bed.
func bed_foot(cell: Vector3i) -> Variant:
	var id := building.block_at(cell)
	var other: Variant = building.bed_partner(cell)
	if other == null:
		return null
	return cell if id == BlockLibrary.BED else other


## From the pillow to the foot of the bed that `cell` belongs to (zero if it is no whole bed).
func toward_feet(cell: Vector3i) -> Vector3:
	var foot: Variant = bed_foot(cell)
	if foot == null:
		return Vector3.ZERO
	var head: Variant = building.bed_partner(foot)
	return Vector3(foot - head) if head is Vector3i else Vector3.ZERO


## Where a player lies in the bed that `cell` belongs to: on top, between its two halves.
func lie_point(cell: Vector3i) -> Vector3:
	var other: Variant = building.bed_partner(cell) if building != null else null
	return bed_top(cell) if other == null else (bed_top(cell) + bed_top(other)) / 2.0


## The local player asks to lie down in the bed at `cell`.
func request_sleep(cell: Vector3i) -> void:
	if is_host:
		var r := handle_sleep(BuildingController.LOCAL_PLAYER_ID, cell)
		if r.error != "":
			refused.emit(str(r.error))
	else:
		_send(1, &"req_sleep", [cell])


## The local player gets up.
func request_wake() -> void:
	if is_host:
		handle_wake(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_wake", [])


## HOST. `sender` lies down in the bed at `cell`. Returns {error, morning}: error "" or one of
## malformed | not_night | not_a_bed | too_far | taken | no_player. morning: true if this was the last
## player to go to bed and the night was skipped.
func handle_sleep(sender: int, cell: Variant) -> Dictionary:
	var out := {"error": "", "morning": false}
	if not cell is Vector3i:
		out.error = "malformed"
		return out
	if day_night == null or not day_night.clock.is_sleep_time(day_night.clock.hour):
		out.error = "not_night"
		return out
	var foot: Variant = bed_foot(cell) if building != null else null
	if foot == null:
		out.error = "not_a_bed"
		return out
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		out.error = "no_player"
		return out
	if body.global_position.distance_to(lie_point(foot)) > REACH:
		out.error = "too_far"
		return out
	if occupied.is_valid() and occupied.call(lie_point(foot)):
		out.error = "taken"
		return out
	for peer: int in in_bed:
		if peer != sender and in_bed[peer] == foot:
			out.error = "taken"
			return out
	in_bed[sender] = foot
	went_to_bed.emit(sender, foot)
	out.morning = _check()
	return out


## HOST. `sender` gets up (nothing happens if they were not in bed).
func handle_wake(sender: int) -> void:
	if in_bed.erase(sender):
		_check()


## HOST. Called every physics frame (`delta` seconds): players who walked away from their bed, whose bed is gone, or
## who left the game are no longer in bed, and the morning comes if everyone left is asleep. At
## dawn anyone still in bed gets up.
func tick(delta: float = 0.0) -> void:
	if in_bed.is_empty():
		resting_left = -1.0
		return
	if not day_night.clock.is_sleep_time(day_night.clock.hour):
		in_bed.clear()
		resting_left = -1.0  # dawn came while some were still up: the sleepers wake with the sun
		_tell_all(&"morning", [])
		return
	var players := _peers()
	var changed := false
	for peer: int in in_bed.keys():
		var body: Node3D = player_for.call(peer) if player_for.is_valid() else null
		var cell: Vector3i = in_bed[peer]
		if not players.has(peer) or body == null or bed_foot(cell) != cell \
				or body.global_position.distance_to(lie_point(cell)) > STAY_DISTANCE:
			in_bed.erase(peer)
			changed = true
	var everyone := _all_in_bed()
	if resting_left >= 0.0 and not changed and everyone:
		resting_left -= delta
		if resting_left <= 0.0:
			_morning()
		return
	if changed or everyone:  # (everyone: a player who was still up has left the game)
		_check()


## HOST. Tells everyone who is in bed; if that is every player and it is still night, it is morning.
## Returns true if the night was skipped.
func _check() -> bool:
	var players := _awaited()
	var everyone := _all_in_bed()
	if everyone and day_night.clock.is_sleep_time(day_night.clock.hour):
		if rest_seconds <= 0.0:
			_morning()
			return true
		if resting_left < 0.0:
			resting_left = rest_seconds  # everyone is in bed: a short rest, then the morning
		_tell_all(&"sleepers", [in_bed.keys(), players.size(), resting_left])
		return false
	resting_left = -1.0
	_tell_all(&"sleepers", [in_bed.keys(), players.size(), 0.0])
	return false


## HOST. Everyone slept: the morning, for everyone.
func _morning() -> void:
	in_bed.clear()
	resting_left = -1.0
	day_night.set_hour(day_night.clock.wake_hour)  # saved and sent like any other time
	_tell_all(&"morning", [])


## HOST. The players the night waits for: everyone but those on a break who are not in bed.
func _awaited() -> Array:
	return _peers().filter(func(peer: int) -> bool: return in_bed.has(peer) or not (resting.is_valid() and bool(resting.call(peer))))


func _all_in_bed() -> bool:
	var who := _awaited()
	return not who.is_empty() and who.all(func(peer: int) -> bool: return in_bed.has(peer))


func _peers() -> Array:
	if player_peers.is_valid():
		return player_peers.call()
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm.players.keys() if mm != null else [BuildingController.LOCAL_PLAYER_ID]


func _tell_all(method: StringName, args: Array) -> void:
	callv(method, args)  # this peer too
	for peer: int in _peers():
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, method, args)


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_sleep(cell: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peers().has(sender):
		return
	var r := handle_sleep(sender, cell)
	if r.error != "":
		_send(sender, &"sleep_refused", [str(r.error)])


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_wake() -> void:
	if is_host:
		handle_wake(multiplayer.get_remote_sender_id())


## H -> C.
@rpc("authority", "call_remote", "reliable")
func sleep_refused(error: String) -> void:
	refused.emit(error)


## H -> all.
@rpc("authority", "call_remote", "reliable")
func sleepers(peers: Array, total: int, rest: float = 0.0) -> void:
	asleep = peers.filter(func(p: Variant) -> bool: return p is int)
	sleepers_changed.emit(asleep, total, clampf(rest, 0.0, REST_SECONDS * 2.0))


## H -> all.
@rpc("authority", "call_remote", "reliable")
func morning() -> void:
	asleep = []
	woke_up.emit()


func _physics_process(delta: float) -> void:
	if is_host:
		tick(delta)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
