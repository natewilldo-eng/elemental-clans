class_name HeartSync
extends Node
## S13-1, S13-2: the last scene of "The Last Small Light", to try out (docs/FIRST_REGION.md, "The heart, roughly"): a plain round hall that hangs in
## the empty air high over where the host stands, with no blocks at all, so that the world is not touched and nothing is saved. The command
## /heart opens it (host) and takes whoever types it there; everyone goes back to where they stood. HOST decides (Snuffer); HeartView shows it.
##
##   C -> H   req_heart(come)           I should like to come (true), or I go back (false)
##   C -> H   req_heart_use(what)       E at a lamp (0 to 3), the great lamp, the page, or a light raised against him (Snuffer.GREAT, PAGE, FLARE)
##   H -> C   heart_come(at, place)     the hall hangs at `at`: come to `place` in it
##   H -> C   heart_told(names, friends, inside)   who answers in the dark, the creatures that came along ([species, coat, name, peer]), who is there
##   H -> C   heart_knock(impulse)     his pole or a shade has reached you
##   H -> C   heart_back(at)            S17-1: whoever leaves now comes out at `at`
##   H -> C   heart_state(state)        Snuffer.state(), ten times a second to everybody inside

## The player here goes to `at` (HeartView has built the hall there already), looking along `yaw`.
signal go(at: Vector3, yaw: float)
## The hall opens round the player here, or they leave it.
signal opened(is_open: bool)
## The player here is knocked back.
signal knocked(impulse: Vector3)
## Something to tell the player here.
signal told(text: String)
## HOST. S17-1: he has been beaten and has run, and everybody in `peers` was there. Only for those who came through his door, not for /heart.
signal beaten(peers: Array)

const EVERY := 0.1
## How high over the ground it hangs: near enough that the land below stays loaded.
const UP := 58
const ROOM := Vector3i(14, 14, 24)
## Where people stand when they come in, and the way back.
const ENTRANCE := Vector3(0, 0, 8.6)
const WAY_OUT := Vector3(0, 1.2, 12.2)
## How hard his pole and a shade knock (blocks a second), and the half hearts the pole costs: never the last ones.
const KNOCK := {"pole": 9.5, "wave": 7.0, "shade": 3.5}
const POLE_HURTS := 1
const LEAST_LEFT := 2
const EYE_LEVEL := 1.4
const REACH := 3.4
const PLACES := 6

var is_host := true
var local_peer := 1
var world_seed := 0
## Every peer. Callable() -> {peer: Node3D}.
var bodies: Callable
## HOST. Callable(cell) -> int. Callable(peer) -> Array: [species id, coat, name] of a creature that is with them, or []. Callable() -> Array[String]:
## what answers in the dark. Callable() -> float: how hard (Snuffer.hard).
var block_at: Callable
var friend_of: Callable
var mended: Callable
var hardness: Callable
## HOST. Optional. Callable(peer, half hearts, the least that must be left).
var hurt: Callable
var transport: Callable

var fight: Snuffer
## Where the hall hangs (the floor under the great lamp), or null.
var hall: Variant = null
var inside: Array[int] = []
var names: Array = []
var friends: Array = []

## HOST. They came through the iron door (EndingSync).
var _by_door := false
var _back := Vector3.ZERO
var _back_yaw := 0.0
var _since := 0.0


func is_inside(peer: int) -> bool:
	return inside.has(peer)


func here() -> bool:
	return hall is Vector3 and inside.has(local_peer)


# --- Host -----------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_host and hall is Vector3:
		step(delta)


## HOST.
func step(delta: float) -> void:
	var all: Dictionary = bodies.call()
	for peer in inside.duplicate():
		if not is_instance_valid(all.get(peer)):
			inside.erase(peer)
	if inside.is_empty():
		_close()
		return
	var people := {}
	for peer in inside:
		people[peer] = (all[peer] as Node3D).global_position - (hall as Vector3)
	var was := fight.phase
	fight.step(delta, people)
	if fight.phase == "rest" and was != "rest" and _by_door:
		beaten.emit(inside.duplicate())
	for hit: Array in fight.hits:
		_knock(hit)
	fight.hits.clear()
	_since += delta
	if _since >= EVERY:
		_since = 0.0
		for peer in inside:
			if peer != local_peer:
				_send(peer, &"heart_state", [fight.state()])


func _knock(hit: Array) -> void:
	var peer: int = hit[0]
	var impulse := (hit[1] as Vector3) * float(KNOCK[hit[2]]) + Vector3(0, 0.0 if hit[2] == "shade" else 2.5, 0)
	if hit[2] == "pole" and hurt.is_valid():
		hurt.call(peer, POLE_HURTS, LEAST_LEFT)
	if peer == local_peer:
		knocked.emit(impulse)
	else:
		_send(peer, &"heart_knock", [impulse])


## HOST. `peer` comes in, the hall opening over them if there is none, or goes back. "" or why not (a key in data/strings.json).
## `by_door`: through the iron door, which lets guests in first, too.
func handle(peer: int, come: bool, by_door := false) -> String:
	var body: Variant = (bodies.call() as Dictionary).get(peer)
	if not come:
		inside.erase(peer)
		if inside.is_empty():
			_close()
		else:
			_tell_inside()
		return ""
	if not is_instance_valid(body):
		return "heart.no"
	if inside.has(peer):
		return ""
	if hall == null:
		if peer != local_peer and not by_door:
			return "heart.closed"
		var at: Variant = _spot((body as Node3D).global_position)
		if at == null:
			return "heart.no_room"
		hall = at
		_by_door = by_door
		fight = Snuffer.new()
		fight.hard = hardness.call() if hardness.is_valid() else 1.0
		names = answers_of(mended.call() if mended.is_valid() else [])
		fight.answers = names.size()
		friends = []
	var friend: Array = friend_of.call(peer) if friend_of.is_valid() else []
	if not friend.is_empty():
		friends.append(friend + [peer])
		fight.has_friend = true
	inside.append(peer)
	var place := ENTRANCE + Vector3((inside.size() - 1) % PLACES * 1.1 - 1.1, 0.05, 0)
	if peer == local_peer:
		receive_come(hall, place)
	else:
		_send(peer, &"heart_come", [hall, place])
	_tell_inside()
	return ""


## What answers in the dark: Orsa's lamp first, and at least three, so that the scene can be tried in any world.
static func answers_of(list: Array) -> Array:
	var out: Array = []
	for n: Variant in list + ["heart.answer.doorstep", "heart.answer.lane", "heart.answer.well"].slice(0, maxi(0, 3 - list.size())).map(func(k: String) -> String: return Strings.t(k)):
		if not out.has(str(n)) and out.size() < 24:
			out.append(str(n))
	return out


## High over `from`, where nothing is; or null.
func _spot(from: Vector3) -> Variant:
	var c := Vector3i(from.floor())
	var ground := TerrainGenerator.height_at(world_seed, c.x, c.z)
	for up: int in [UP, UP + 14, UP + 28]:
		var at := Vector3i(c.x, maxi(ground, c.y if c.y < ground + 40 else ground) + up, c.z)
		var free := true
		for y in range(-2, ROOM.y, 4):
			for z in range(-ROOM.z, ROOM.z + 1, 6):
				for x in range(-ROOM.x, ROOM.x + 1, 7):
					free = free and int(block_at.call(at + Vector3i(x, y, z))) == TerrainGenerator.AIR
		if free:
			return Vector3(at) + Vector3(0.5, 0, 0.5)
	return null


## HOST. S17-1: from now on whoever is in the hall comes out at `at` (null: where they came from).
func come_back_at(at: Variant) -> void:
	if not at is Vector3:
		return
	for i in inside.size():
		var spot := (at as Vector3) + Vector3((i % PLACES) * 0.8 - 1.2, 0, -0.5 * floori(i / float(PLACES)))
		if inside[i] == local_peer:
			receive_back(spot)
		else:
			_send(inside[i], &"heart_back", [spot])


func _tell_inside() -> void:
	for peer in inside:
		if peer == local_peer:
			continue
		_send(peer, &"heart_told", [names, friends, PackedInt32Array(inside)])


func _close() -> void:
	hall = null
	fight = null
	inside.clear()
	names = []
	friends = []


## HOST. `peer` uses `what`.
func handle_use(peer: int, what: int) -> bool:
	var body: Variant = (bodies.call() as Dictionary).get(peer)
	return hall is Vector3 and inside.has(peer) and is_instance_valid(body) and fight.use(peer, what, (body as Node3D).global_position - (hall as Vector3))


# --- Every peer -----------------------------------------------------------------------------------

## The player here asks to come, or goes back.
func ask(come: bool) -> void:
	if not come and here():
		var there := _back
		if is_host:
			handle(local_peer, false)
		else:
			_send(1, &"req_heart", [false])
			_close()
		opened.emit(false)
		go.emit(there, _back_yaw)
	elif come and not here():
		if is_host:
			var why := handle(local_peer, true)
			if why != "":
				told.emit(Strings.t(why))
		else:
			_send(1, &"req_heart", [true])


func receive_come(at: Variant, place: Variant) -> void:
	if not at is Vector3 or not (at as Vector3).is_finite() or not place is Vector3 or not (place as Vector3).is_finite():
		return
	var me: Variant = (bodies.call() as Dictionary).get(local_peer)
	if is_instance_valid(me):
		_back = (me as Node3D).global_position
		_back_yaw = (me as Node3D).rotation.y
	hall = at
	if fight == null:
		fight = Snuffer.new()
	if not inside.has(local_peer):
		inside.append(local_peer)
	opened.emit(true)
	go.emit((at as Vector3) + (place as Vector3), 0.0)


func receive_back(at: Variant) -> void:
	if here() and at is Vector3 and (at as Vector3).is_finite():
		_back = at
		_back_yaw = PI


func receive_told(p_names: Variant, p_friends: Variant, p_inside: Variant) -> void:
	if p_names is Array and p_friends is Array and p_inside is PackedInt32Array:
		names = (p_names as Array).filter(func(n: Variant) -> bool: return n is String)
		friends = (p_friends as Array).filter(func(f: Variant) -> bool: return f is Array and (f as Array).size() == 4 and f[0] is String and f[1] is int and f[2] is String and f[3] is int)
		inside.assign(Array(p_inside))


func receive_state(d: Variant) -> void:
	if hall is Vector3 and fight != null:
		fight.take(d)


## What E does for the player here, as InteractPrompt wants it: {type: "heart", key, text, what (-1: the way back)} or {}.
func spot_in_view(eye: Vector3, forward: Vector3) -> Dictionary:
	if not here():
		return {}
	var at: Vector3 = hall
	if _looks_at(eye, forward, at + WAY_OUT, 1.2):
		return {"type": "heart", "key": "heart_out", "what": -1, "text": "heart.use.up" if fight.phase == "rest" else "heart.use.out"}
	if fight.phase == "four":
		for i in 4:
			if fight.flames[i] < 0.35 and _looks_at(eye, forward, at + Snuffer.LAMPS[i] + Vector3(0, EYE_LEVEL, 0), 0.7):
				return {"type": "heart", "key": "heart_%d" % i, "what": i, "text": "heart.use.lamp" if fight.flames[i] <= 0.0 else "heart.use.feed"}
		if fight.can_throw_back(eye - at) and float(fight.lights.get(local_peer, 1.0)) >= Snuffer.FLARE_COSTS and _looks_at(eye, forward, at + fight.pos + Vector3(0, 1.5, 0), 1.2, Snuffer.FLARE_FAR):
			return {"type": "heart", "key": "heart_flare", "what": Snuffer.FLARE, "text": "heart.use.flare"}
	elif fight.phase == "hands" and _looks_at(eye, forward, at + Vector3(0, 1.8, 0), 1.6):
		return {"type": "heart", "key": "heart_great", "what": Snuffer.GREAT, "text": "heart.use.waiting" if fight.hands.has(local_peer) else "heart.use.great"}
	elif fight.phase == "rest" and not fight.page and _looks_at(eye, forward, at + HeartView.PAGE_AT, 0.9):
		return {"type": "heart", "key": "heart_page", "what": Snuffer.PAGE, "text": "heart.use.page"}
	return {}


static func _looks_at(eye: Vector3, forward: Vector3, at: Vector3, near: float, far := REACH) -> bool:
	var to := at - eye
	var along := to.dot(forward)
	return along > 0.0 and to.length() < far + near and (to - forward * along).length() < near


func request_use(what: int) -> void:
	if what < 0:
		ask(false)
	elif is_host:
		handle_use(local_peer, what)
	else:
		_send(1, &"req_heart_use", [what])


@rpc("any_peer", "call_remote", "reliable")
func req_heart(come: Variant) -> void:
	if is_host and come is bool:
		var peer := multiplayer.get_remote_sender_id()
		var why := handle(peer, come)
		if why != "":
			_send(peer, &"heart_no", [why])


@rpc("any_peer", "call_remote", "reliable")
func req_heart_use(what: Variant) -> void:
	if is_host and what is int:
		handle_use(multiplayer.get_remote_sender_id(), what)


@rpc("authority", "call_remote", "reliable")
func heart_no(why: Variant) -> void:
	if why is String and (why as String).begins_with("heart.") and Strings.has(why):
		told.emit(Strings.t(why))


@rpc("authority", "call_remote", "reliable")
func heart_come(at: Variant, place: Variant) -> void:
	receive_come(at, place)


@rpc("authority", "call_remote", "reliable")
func heart_back(at: Variant) -> void:
	receive_back(at)


@rpc("authority", "call_remote", "reliable")
func heart_told(p_names: Variant, p_friends: Variant, p_inside: Variant) -> void:
	receive_told(p_names, p_friends, p_inside)


@rpc("authority", "call_remote", "reliable")
func heart_knock(impulse: Variant) -> void:
	if here() and impulse is Vector3 and (impulse as Vector3).is_finite():
		knocked.emit((impulse as Vector3).limit_length(12.0))


@rpc("authority", "call_remote", "unreliable_ordered")
func heart_state(d: Variant) -> void:
	receive_state(d)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
