class_name SnowSync
extends Node
## S18-2: snowballs. Right click on snow with an empty hand scoops up a few; right click with one in the hand throws it. The HOST
## gives and takes them, flies every ball and says what it hit; everybody sees them (SnowballView). Nobody is ever hurt:
## a player gets snow in the face, village people have something to say about it (and may throw one back), a gloomwisp flees.
## They fly through pets. Nothing of it is saved.
##
##   C -> H   req_scoop(cell, slot)             take snow from the block at `cell`, into slot `slot` if that is empty
##   C -> H   req_throw(slot, dir)              throw the one in that slot
##   H -> C   ball_thrown(id, by, from, speed)  `by`: a player's peer number, or 0 for somebody of a village
##   H -> C   ball_burst(id, at, who, by)       it is over; `who`: the peer number of the player it hit, or 0
##   H -> C   snow_told(what)                   a message (TOLD)

signal thrown(id: int, by: int, from: Vector3, speed: Vector3)
signal burst(id: int, at: Vector3, who: int, by: int)
signal told(text: String)

const REACH := 6.5
const EYES := 1.6
const GAP := 220
const MAX_BALLS := 60
## How likely a villager throws one back, after how long, and how far at most.
const BACK := 0.6
const BACK_AFTER := 0.9
const BACK_REACH := 16.0
const TOLD := {"full": "snow.full"}

var building: BuildingController
var is_host := true
var local_peer := BuildingController.LOCAL_PLAYER_ID
## Callable() -> {peer: Node3D}.
var bodies: Callable
## Callable() -> bool: snow lies on what is open to the sky.
var snow_lies: Callable
## HOST. Whoever lives here, and the gloomwisps (either may be null).
var npcs: NpcSync
var shadows: ShadowSync
var transport: Callable
var rng := RandomNumberGenerator.new()
var balls: Dictionary = {}  # HOST: id -> {from, speed, age, by}
var _next := 0
var _last: Dictionary = {}
var _back: Array[Dictionary] = []  # HOST: throws to come: {key, peer, wait}


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1


func _physics_process(delta: float) -> void:
	if is_host and building != null:
		tick(delta)


## True if snow can be scooped up where this player points.
func can_scoop(cell: Vector3i) -> bool:
	return building != null and Snowballs.scooped(building.block_at, cell, _lies()) != null


func request_scoop(cell: Vector3i, slot: int) -> void:
	if is_host:
		handle_scoop(local_peer, cell, slot)
	else:
		_send(1, &"req_scoop", [cell, slot])


func request_throw(slot: int, dir: Vector3) -> void:
	if is_host:
		handle_throw(local_peer, slot, dir)
	else:
		_send(1, &"req_throw", [slot, dir])


## HOST. Returns "" or why not.
func handle_scoop(peer: int, cell: Variant, slot: Variant) -> String:
	var body := _body(peer)
	var inv: Inventory = building.inventories.get(peer)
	if not cell is Vector3i or not slot is int or body == null or inv == null or not _in_time(peer):
		return "malformed"
	if (body.global_position + Vector3(0, EYES, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH + 1.0:
		return "too_far"
	if Snowballs.scooped(building.block_at, cell, _lies()) == null:
		return "no_snow"
	var had := inv.count(Snowballs.ITEM)
	if inv.add(Snowballs.ITEM, Snowballs.SCOOP) == Snowballs.SCOOP:
		_tell(peer, "full")
		return "full"
	if had == 0 and slot >= 0 and slot < inv.slot_count() and inv.slot(slot).is_empty():
		for i in inv.slot_count():
			if inv.slot(i).get("item", "") == Snowballs.ITEM:
				inv.move(i, slot)
				break
	return ""


## HOST. Returns "" or why not.
func handle_throw(peer: int, slot: Variant, dir: Variant) -> String:
	var body := _body(peer)
	var inv: Inventory = building.inventories.get(peer)
	if not slot is int or not dir is Vector3 or not (dir as Vector3).is_finite() or (dir as Vector3).length() < 0.01 or body == null or inv == null \
			or balls.size() >= MAX_BALLS or not _in_time(peer):
		return "malformed"
	if inv.slot(slot).get("item", "") != Snowballs.ITEM or not inv.take_from(slot, 1):
		return "none"
	var way := (dir as Vector3).normalized()
	_throw(peer, body.global_position + Vector3(0, EYES, 0) + way * 0.4, way * Snowballs.SPEED)
	return ""


func _throw(by: Variant, from: Vector3, speed: Vector3) -> void:
	_next += 1
	balls[_next] = {"from": from, "speed": speed, "age": 0.0, "by": by}
	var peer: int = by if by is int else 0
	thrown.emit(_next, peer, from, speed)
	_all(&"ball_thrown", [_next, peer, from, speed])


## HOST. Time goes by.
func tick(delta: float) -> void:
	for t: Dictionary in _back:
		t.wait = float(t.wait) - delta
		if t.wait <= 0.0:
			_throw_back(t.key, t.peer)
	_back = _back.filter(func(t: Dictionary) -> bool: return t.wait > 0.0)
	if balls.is_empty():
		return
	var people := {}
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]):
			people[peer] = (all[peer] as Node3D).global_position
	if npcs != null:
		for key: String in npcs.residents:
			var b: Node3D = npcs.residents[key].body
			if b.is_visible_in_tree():
				people[key] = b.global_position
	var wisps := {}
	if shadows != null:
		for id: int in shadows.wisps:
			if shadows.wisps[id].fading < 0.0:
				wisps[[id]] = shadows.wisps[id].pos  # (in an array: no peer's number)
	for id: int in balls.keys():
		var ball: Dictionary = balls[id]
		var hit := Snowballs.step(ball, delta, building.block_at, people, wisps)
		if hit.is_empty():
			continue
		balls.erase(id)
		_hit(id, ball.by, hit)


func _hit(id: int, by: Variant, hit: Dictionary) -> void:
	var who: int = hit.who if hit.who is int else 0
	var thrower: int = by if by is int else 0
	burst.emit(id, hit.at, who, thrower)
	_all(&"ball_burst", [id, hit.at, who, thrower])
	if hit.who is Array and shadows != null and shadows.drive_off(hit.who[0]) and thrower != 0:
		shadows.driven_off.emit(thrower)
	if hit.who is String and thrower != 0 and npcs != null and not npcs.asleep(hit.who):
		if rng.randf() < BACK and not _back.any(func(t: Dictionary) -> bool: return t.key == hit.who):
			_back.append({"key": hit.who, "peer": thrower, "wait": BACK_AFTER})
		else:
			_say(thrower, hit.who, "hit")
		var body := _body(thrower)
		if body != null:
			npcs.face(hit.who, body.global_position)


## HOST. The villager `key` throws one at the player who hit them: well, but not too well.
func _throw_back(key: String, peer: int) -> void:
	var body := _body(peer)
	if npcs == null or body == null or not npcs.residents.has(key):
		return
	var from: Vector3 = (npcs.residents[key].body as Node3D).global_position + Vector3(0, 1.4, 0)
	var to := body.global_position + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(0.8, 1.7), rng.randf_range(-0.7, 0.7))
	if from.distance_to(to) > BACK_REACH:
		return
	_say(peer, key, "back")
	_throw(key, from, Snowballs.aimed(from, to))


func _say(peer: int, key: String, which: String) -> void:
	var lines: Array = Snowballs.data().get(which, [])
	if not lines.is_empty():
		npcs.say(peer, key, str(lines[rng.randi_range(0, lines.size() - 1)]))


func _lies() -> bool:
	return snow_lies.is_valid() and snow_lies.call()


func _in_time(peer: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(peer, -100000)) < GAP:
		return false
	_last[peer] = now
	return true


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var b: Variant = all.get(peer)
	return b if is_instance_valid(b) else null


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		snow_told(what)
	else:
		_send(peer, &"snow_told", [what])


@rpc("any_peer", "call_remote", "reliable")
func req_scoop(cell: Variant, slot: Variant) -> void:
	if is_host and building != null:
		handle_scoop(multiplayer.get_remote_sender_id(), cell, slot)


@rpc("any_peer", "call_remote", "reliable")
func req_throw(slot: Variant, dir: Variant) -> void:
	if is_host and building != null:
		handle_throw(multiplayer.get_remote_sender_id(), slot, dir)


@rpc("authority", "call_remote", "reliable")
func ball_thrown(id: Variant, by: Variant, from: Variant, speed: Variant) -> void:
	if id is int and by is int and from is Vector3 and speed is Vector3 and (from as Vector3).is_finite() and (speed as Vector3).is_finite():
		thrown.emit(id, by, from, speed)


@rpc("authority", "call_remote", "reliable")
func ball_burst(id: Variant, at: Variant, who: Variant, by: Variant) -> void:
	if id is int and at is Vector3 and who is int and by is int and (at as Vector3).is_finite():
		burst.emit(id, at, who, by)


@rpc("authority", "call_remote", "reliable")
func snow_told(what: Variant) -> void:
	if what is String and TOLD.has(what):
		told.emit(Strings.t(TOLD[what]))


func _all(method: StringName, args: Array) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if peer != local_peer:
			_send(peer, method, args)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
