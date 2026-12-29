class_name HealthSync
extends Node
## Hearts (S4-15). The HOST decides every hit, every heart and every wake-up; each peer only shows
## its own hearts (HeartsBar) and plays the daze. The rules are in Hearts.
##
## Running out of hearts is never death: a short daze (Hearts.DAZE_SECONDS) where you cannot move,
## then you wake at the bed you last slept in (or your spawn if it is gone or you never slept) with
## full hearts and everything you carried. A "Peaceful" world (chosen when it is made, saved with it)
## never takes hearts at all, and the hearts are not shown.
##
##   C -> H   req_health()        once this peer's world is ready: "send me my hearts"
##   C -> H   req_fall(speed)     this player landed at `speed` m/s (only sent for a hurting fall)
##   H -> C   health_now(p, cause, peaceful)   this player's points now, and why (fall, refill,
##                                 wake, join, debug ...)
##   H -> C   fainted_now()       out of hearts: the daze begins
##   H -> C   wake_at(at)         the daze is over: stand at `at` (Vector3), or null for your spawn
##
## Falls are measured by the falling player's own peer (it moves its body, as with walking) and the
## host believes speeds up to Hearts.FALL_SPEED_LIMIT. Debug: /hearts, /hurt N (host, debug builds).

## On this peer: the local player's points changed (cause: "fall", "refill", "wake", "join", ...).
signal hearts_changed(points: int, cause: String)
## On this peer: out of hearts; the daze begins.
signal fainted
## On this peer: the daze is over; `at` is a Vector3 to stand at, or null for the spawn point.
signal woke(at: Variant)

## How many beds are remembered (one per player ID).
const MAX_PLAYERS_SAVED := 256

var is_host := true
## The world is Peaceful: nothing takes hearts (saved with the world).
var peaceful := false
## HOST. S6-22: how hard the dangers are (Difficulty.LEVELS; saved with the world).
var level := Difficulty.NORMAL
## This peer's own points (shown by HeartsBar).
var points := Hearts.MAX
## True on this peer while its player is dazed.
var dazed := false

## HOST. Points per peer in the game.
var hearts: Dictionary = {}
## HOST. Seconds since each peer was last hurt.
var since_hurt: Dictionary = {}
## HOST. Fractions of a point refilled so far, per peer.
var carry: Dictionary = {}
## HOST. Seconds of daze left, per dazed peer.
var daze_left: Dictionary = {}
## HOST. The bed each player ID last slept in: player ID -> Vector3i (its foot). Saved.
var beds: Dictionary = {}

## Optional Callable(peer, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable() -> Dictionary {peer: {name, id}} (tests). Otherwise MultiplayerManager.players.
var players_info: Callable
## HOST. Callable(cell: Vector3i) -> bool: is there still a bed there?
var bed_check: Callable
## HOST. S22-1: Callable(peer) -> Variant: where they wake instead of at home (LightspireSync.camp_for), or null. Optional.
var camp_for: Callable
## HOST. Callable(peer) -> bool: is that player on a break (they cannot move, so nothing hurts them)?
var resting: Callable
## HOST. Callable(peer) -> bool: true while a player is warm from what they ate (S7-5): hearts come back faster.
var warm: Callable
## HOST. Callable(peer) -> bool: true while a player lands softly from any height (S8-13: the Cloudbell Charm).
var soft: Callable
## HOST. Callable(peer) -> float: how many times as fast hearts come back to someone as hungry as that (S7-20); 0: not at all.
var fed: Callable
## This peer's own id (1 on the host).
var local_peer := 1


## `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer. `p_peaceful` (host): the
## world's setting.
func setup(host_mode: int = -1, p_peaceful: bool = false) -> void:
	if host_mode >= 0:
		is_host = host_mode == 1
	elif is_inside_tree():
		is_host = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	if is_host:
		peaceful = p_peaceful
		if peaceful != (level == Difficulty.PEACEFUL):
			level = Difficulty.PEACEFUL if peaceful else Difficulty.NORMAL


## HOST. Makes the dangers as hard as `p_level` from now on, and tells everyone.
func set_level(p_level: String) -> void:
	if not is_host or not p_level in Difficulty.LEVELS:
		return
	level = p_level
	peaceful = level == Difficulty.PEACEFUL
	for peer: int in hearts:
		_tell(peer, &"health_now", [hearts[peer], "level", peaceful])


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_left.connect(forget)
		join(local_peer)
	else:
		_send(1, &"req_health", [])


func _process(delta: float) -> void:
	if is_host:
		tick(delta)


# --- Host ---------------------------------------------------------------------------------------

## HOST. `peer` is in the game (or asked again): full hearts if new, and tell them.
func join(peer: int) -> void:
	if not hearts.has(peer):
		hearts[peer] = Hearts.MAX
		since_hurt[peer] = 999.0
		carry[peer] = 0.0
	_tell(peer, &"health_now", [hearts[peer], "join", peaceful])


## HOST. `peer` left: forget their hearts (they come back with full ones).
func forget(peer: int) -> void:
	hearts.erase(peer)
	since_hurt.erase(peer)
	carry.erase(peer)
	daze_left.erase(peer)


func is_resting(peer: int) -> bool:
	return resting.is_valid() and bool(resting.call(peer))


## HOST. Takes `amount` points from `peer` (cause: "fall", "mist", ...). Nothing in a Peaceful world,
## while dazed or on a break, or for a peer not in the game. Returns the points actually taken.
func hurt(peer: int, amount: int, cause: String) -> int:
	if peaceful or amount <= 0 or not hearts.has(peer) or daze_left.has(peer) or is_resting(peer):
		return 0
	var before: int = hearts[peer]
	hearts[peer] = maxi(before - amount, 0)
	since_hurt[peer] = 0.0
	carry[peer] = 0.0
	_tell(peer, &"health_now", [hearts[peer], cause, peaceful])
	if hearts[peer] == 0:
		daze_left[peer] = Hearts.DAZE_SECONDS
		_tell(peer, &"fainted_now", [])
	return before - hearts[peer]


## HOST. Gives `amount` points back to `peer`, up to all of them. Returns how many that were.
func heal(peer: int, amount: int) -> int:
	if peaceful or amount <= 0 or not hearts.has(peer) or daze_left.has(peer):
		return 0
	var before: int = hearts[peer]
	hearts[peer] = mini(before + amount, Hearts.MAX)
	if hearts[peer] != before:
		_tell(peer, &"health_now", [hearts[peer], "meal", peaceful])
	return hearts[peer] - before


## HOST. `sender` reports landing at `speed` m/s. Returns the points it cost.
func handle_fall(sender: int, speed: Variant) -> int:
	if not (speed is float or speed is int):
		return 0
	if soft.is_valid() and bool(soft.call(sender)):
		return 0
	return hurt(sender, Difficulty.fall_points(level, Hearts.fall_points(float(speed))), "fall")


## HOST. `peer` lay down in the bed whose foot is `foot`: they will wake there.
func remember_bed(peer: int, foot: Vector3i) -> void:
	var pid := _pid(peer)
	if pid == "" or (not beds.has(pid) and beds.size() >= MAX_PLAYERS_SAVED):
		return
	beds[pid] = foot


## HOST. Where `peer` wakes: a standing point on their bed, or null for their spawn.
func wake_point(peer: int) -> Variant:
	var pid := _pid(peer)
	if pid == "" or not beds.has(pid):
		return null
	var foot: Vector3i = beds[pid]
	if bed_check.is_valid() and not bool(bed_check.call(foot)):
		return null
	return Vector3(foot) + Vector3(0.5, 1.0, 0.5)


## HOST. Advances refilling and dazes by `delta` seconds.
func tick(delta: float) -> void:
	for peer: int in daze_left.keys():
		daze_left[peer] = float(daze_left[peer]) - delta
		if float(daze_left[peer]) <= 0.0:
			daze_left.erase(peer)
			hearts[peer] = Hearts.MAX
			since_hurt[peer] = 999.0
			carry[peer] = 0.0
			var camp: Variant = camp_for.call(peer) if camp_for.is_valid() else null
			_tell(peer, &"wake_at", [camp if camp != null else wake_point(peer)])
			_tell(peer, &"health_now", [Hearts.MAX, "wake", peaceful])
	for peer: int in hearts:
		if daze_left.has(peer):
			continue
		var p: int = hearts[peer]
		if p < Hearts.MAX:
			var r := Hearts.refill(p, float(since_hurt[peer]), delta, float(carry[peer]), Difficulty.refill(level) * (Meals.warm_refill() if warm.is_valid() and warm.call(peer) else 1.0) * (float(fed.call(peer)) if fed.is_valid() else 1.0))
			carry[peer] = r[1]
			if int(r[0]) != p:
				hearts[peer] = int(r[0])
				_tell(peer, &"health_now", [hearts[peer], "refill", peaceful])
		since_hurt[peer] = minf(float(since_hurt[peer]) + delta, 999.0)


## HOST. {"peaceful": bool, "level": String, "beds": {player ID: [x, y, z]}}, saved as "health".
func to_save() -> Dictionary:
	var b := {}
	for pid: String in beds:
		var c: Vector3i = beds[pid]
		b[pid] = [c.x, c.y, c.z]
	return {"peaceful": peaceful, "level": level, "beds": b}


## HOST. Loads to_save()'s data, skipping anything malformed. Returns the saved Peaceful setting
## (false if there is none).
func load_saved(d: Variant) -> bool:
	beds = {}
	if not d is Dictionary:
		return false
	var b: Variant = (d as Dictionary).get("beds")
	if b is Dictionary:
		for pid: Variant in b:
			var c: Variant = b[pid]
			if GameSettings.is_valid_id(pid) and c is Array and c.size() == 3 and beds.size() < MAX_PLAYERS_SAVED \
					and (c as Array).all(func(v: Variant) -> bool: return v is float or v is int):
				beds[pid] = Vector3i(int(c[0]), int(c[1]), int(c[2]))
	var p: Variant = (d as Dictionary).get("peaceful")
	level = Difficulty.clean((d as Dictionary).get("level"))
	if p is bool and p:
		level = Difficulty.PEACEFUL
	return level == Difficulty.PEACEFUL


# --- Every peer ---------------------------------------------------------------------------------

## This peer's player landed at `speed` m/s: asks the host to count it (only falls that hurt).
func report_fall(speed: float) -> void:
	if peaceful or Hearts.fall_points(speed) <= 0:
		return
	if is_host:
		handle_fall(local_peer, speed)
	else:
		_send(1, &"req_fall", [speed])


func receive_health(p: int, cause: String, p_peaceful: bool) -> void:
	peaceful = p_peaceful
	points = clampi(p, 0, Hearts.MAX)
	hearts_changed.emit(points, cause)


func receive_fainted() -> void:
	dazed = true
	fainted.emit()


func receive_wake(at: Variant) -> void:
	dazed = false
	woke.emit(at if at is Vector3 else null)


func _tell(peer: int, method: StringName, args: Array) -> void:
	if peer == local_peer and not transport.is_valid():
		match method:
			&"health_now": receive_health(args[0], args[1], args[2])
			&"fainted_now": receive_fainted()
			&"wake_at": receive_wake(args[0])
	else:
		_send(peer, method, args)


func _pid(peer: int) -> String:
	var info: Dictionary = {}
	if players_info.is_valid():
		info = players_info.call()
	else:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			info = mm.players
	var entry: Variant = info.get(peer)
	return str(entry.get("id", "")) if entry is Dictionary else ""


# --- RPCs ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_health() -> void:
	if is_host:
		join(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_fall(speed: Variant) -> void:
	if is_host:
		handle_fall(multiplayer.get_remote_sender_id(), speed)


@rpc("authority", "call_remote", "reliable")
func health_now(p: int, cause: String, p_peaceful: bool) -> void:
	receive_health(p, cause, p_peaceful)


@rpc("authority", "call_remote", "reliable")
func fainted_now() -> void:
	receive_fainted()


@rpc("authority", "call_remote", "reliable")
func wake_at(at: Variant) -> void:
	receive_wake(at)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
