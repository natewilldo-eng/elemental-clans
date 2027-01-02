class_name RideSync
extends Node
## S25-4: riding. E on your own hearthback (any species with a `saddle`, PetSpecies) gets you on its back, E again gets you down. The rider moves
## themselves, as ever, only faster and over higher things (PlayerController.astride), and every peer draws the beast under them. The HOST keeps who
## rides which (never saved), and has them get down when they sit, sleep or are dazed, when a fight begins, and when the pet cannot any more.
##
##   C -> H   req_ride(id)            get on `id`; "": get down
##   C -> H   req_rides()             a guest who is ready asks who rides which
## S27-4: some beasts (PetSpecies.seats) carry two: E on one that somebody rides gets you up behind them, whoever's beast it is.
##
##   H -> C   rides_now([[peer, id], ...])   at each change; [peer, id, true] for who sits behind
##   H -> C   ride_told(what)         "ui.ride.<what>"

signal told(what: String)

const REACH := 6.0
## Room a rider needs over the ground, in blocks.
const ROOM := 3
## How far a beast goes from one footfall to the next.
const STRIDE := 2.1
const AHEAD := 0.2
## How far behind the rider the second one sits.
const SEAT_BEHIND := 0.52

var pets: PetSync
var is_host := true
var local_peer := 1
var block_at: Callable
## Callable() -> {peer: Node3D}: the players' bodies.
var bodies: Callable
## HOST. Callable(peer) -> bool: they sit, sleep or are dazed; and there is a fight on where they are. Optional.
var busy: Callable
var fighting: Callable
var transport: Callable

## Every peer. Who rides which: peer -> the pet's ID.
var ridden: Dictionary = {}
## Every peer. Who sits behind the rider: peer -> the pet's ID.
var behind: Dictionary = {}
## HOST. What everybody was last told.
var _shown: Dictionary = {}
var _shown_behind: Dictionary = {}
var _was: Dictionary = {}    # peer -> where the beast was in the last frame
var _pace: Dictionary = {}   # peer -> [how fast it goes along the ground, how fast it rises]
var _walked: Dictionary = {}
## The player here sits behind somebody; and how the beast was turned then.
var _up := false
var _yaw := 0.0
var _ahead: Dictionary = {}  # peer -> how far before its rider the middle of the beast is


func setup(p_pets: PetSync, p_block_at: Callable, host_mode: int) -> void:
	pets = p_pets
	block_at = p_block_at
	is_host = host_mode == 1
	process_priority = 10  # (after the players and the pets have moved)
	if not is_host:
		_send(1, &"req_rides", [])


## The pet that the player here rides, or "".
func mine() -> String:
	return str(ridden.get(local_peer, behind.get(local_peer, "")))


func rides(peer: int) -> bool:
	return ridden.has(peer) or behind.has(peer)


## Every peer: could the player here get on pet `id`?
func can_ride(id: String) -> bool:
	var p := pets.pet(id)
	if p != null and id in ridden.values():
		return p.species.seats > 1 and not id in behind.values() and not rides(local_peer)
	return p != null and p.species.saddle > 0.0 and not p.wild and not p.at_home and pets.is_mine(p)


func request(id: String) -> void:
	if is_host:
		handle(local_peer, id)
	else:
		_send(1, &"req_ride", [id])


# --- Host -------------------------------------------------------------------------------------------

## HOST. `peer` gets on `id`, or down. Returns "" or why not.
func handle(peer: int, id: Variant) -> String:
	if not id is String:
		return "malformed"
	if id == "" or rides(peer):
		get_down(peer)
		return ""
	var p := pets.pet(id)
	var body := _body(peer)
	if p != null and body != null and p.species.seats > 1 and id in ridden.values():
		if id in behind.values() or p.body.global_position.distance_to(body.global_position) > REACH or busy.is_valid() and bool(busy.call(peer)):
			return "no"
		behind[peer] = id
		_share()
		_tell(peer, "behind")
		return ""
	if p == null or body == null or p.species.saddle <= 0.0 or p.wild or p.at_home or id in ridden.values() or pets.leader_peer_of(p) != peer or not pets._owns(peer, p) \
			or p.brain.state_name() != "following" or p.body.global_position.distance_to(body.global_position) > REACH or busy.is_valid() and bool(busy.call(peer)):
		return "no"
	if fighting.is_valid() and bool(fighting.call(peer)):
		_tell(peer, "fight")
		return "fight"
	if not has_room(body.global_position):
		_tell(peer, "low")
		return "low"
	p.brain.sitting = false
	ridden[peer] = id
	_share()
	_tell(peer, {"snow": "on", "sand": "on_sand", "rock": "on_rock"}[p.species.rides])
	return ""


func get_down(peer: int) -> void:
	var id := str(ridden.get(peer, ""))
	if behind.erase(peer) or ridden.erase(peer):
		for other: int in behind.keys():
			if behind[other] == id:  # (nobody rides on alone behind)
				behind.erase(other)
		_share()


## Whether somebody on a beast fits in at `at` (feet).
func has_room(at: Vector3) -> bool:
	for i in range(1, ROOM):
		if not BlockLibrary.walk_through(int(block_at.call(Vector3i((at + Vector3(0, i + 0.1, 0)).floor())))):
			return false
	return true


## HOST. PetSync asks before pet `p` does anything of its own: true while it is ridden (_process puts it under its rider).
func along(p: PetSync.Pet, _delta: float) -> bool:
	return p.id in ridden.values()


func _physics_process(_delta: float) -> void:
	if is_host:
		check()


## HOST. Whoever sat down, was dazed or has gone gets down; and so does everybody whose beast cannot any more.
func check() -> void:
	for peer: int in behind.keys():
		if _body(peer) == null or busy.is_valid() and bool(busy.call(peer)):
			get_down(peer)
	for peer: int in ridden.keys():
		var p := pets.pet(ridden[peer])
		if p == null or _body(peer) == null or p.brain.sitting or not pets._owns(peer, p) or p.wild or p.at_home or p.brain.state_name() != "following" or busy.is_valid() and bool(busy.call(peer)):
			get_down(peer)
		elif fighting.is_valid() and bool(fighting.call(peer)):
			_tell(peer, "fight")
			get_down(peer)


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var out: Variant = all.get(peer)
	return out as Node3D if is_instance_valid(out) else null


# --- Every peer -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	for peer: int in ridden:
		var p := pets.pet(ridden[peer])
		var body := _body(peer) as PlayerController
		if p == null or p.body == null or body == null:
			continue
		body.mount = p.species.rides
		body.astride = p.species.saddle
		_carry(peer, p.body, body, delta)
	for peer: int in behind:
		var p := pets.pet(behind[peer])
		var body := _body(peer) as PlayerController
		var before := _body(int(ridden.find_key(behind[peer]))) as PlayerController if behind[peer] in ridden.values() else null
		if p == null or body == null or before == null:
			continue
		var yaw := before.global_rotation.y
		if peer == local_peer:
			if not _up:
				_up = true
				body.start_riding(yaw)
			elif not body.riding:  # (they were taken elsewhere: woke in their bed)
				_up = false
				request("")
				continue
			else:
				body.rotation.y += angle_difference(_yaw, yaw)
			_yaw = yaw
		body.pillion = true
		body.global_position = before.global_position + Basis(Vector3.UP, yaw) * Vector3(0, before.lifted(), SEAT_BEHIND)


## Puts the beast under its rider: walking, running or climbing as fast as they really go.
func _carry(peer: int, beast: PetBody, body: PlayerController, delta: float) -> void:
	var at := body.global_position
	var step: Vector3 = at - (_was.get(peer, at) as Vector3)
	_was[peer] = at
	if step.length() > 4.0:
		step = Vector3.ZERO  # (brought somewhere else)
	var pace: Vector2 = _pace.get(peer, Vector2.ZERO)
	if delta > 0.0:
		pace = pace.lerp(Vector2(Vector2(step.x, step.z).length(), step.y) / delta, 1.0 - exp(-delta * 9.0))
	_pace[peer] = pace
	# Up a wall it goes with its head up.
	var climbs := clampf((pace.y - 1.2) / 2.5, 0.0, 1.0) * clampf(1.6 - pace.x * 0.35, 0.0, 1.0)
	# Its rider sits a little behind its middle; before a wall it draws back, so that its head is not in there.
	var ahead := Basis(Vector3.UP, body.global_rotation.y) * Vector3.FORWARD
	var wall := climbs < 0.1 and not BlockLibrary.walk_through(int(block_at.call(Vector3i((at + ahead * 1.5 + Vector3(0, 1.2, 0)).floor()))))
	_ahead[peer] = lerpf(float(_ahead.get(peer, AHEAD)), -0.35 if wall else -0.22 if ridden.get(peer) in behind.values() else AHEAD * (1.0 - climbs), 1.0 - exp(-delta * 8.0))
	beast.pull(Transform3D(Basis(Vector3.UP, body.global_rotation.y) * Basis(Vector3.RIGHT, climbs * 0.85), at + ahead * float(_ahead[peer])), maxf(pace.x, climbs * 4.0))
	if pace.x < 0.35 and climbs < 0.1:
		beast.pose = "idle"
	beast.show_blanket(true)
	_walked[peer] = float(_walked.get(peer, 0.0)) + (step.length() if absf(pace.y) < 3.5 or climbs > 0.0 else 0.0)
	if float(_walked[peer]) > STRIDE:
		_walked[peer] = 0.0
		_footfall(at, body)


## A heavy, soft step, and a little snow or dust.
func _footfall(at: Vector3, body: PlayerController) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var under := int(block_at.call(Vector3i((at + Vector3(0, -0.1, 0)).floor())))
	if BlockLibrary.walk_through(under):
		return
	BlockEffects.sound(body, at, BlockSfx.pick("land"), -15.0).pitch_scale = randf_range(0.75, 0.9)
	if under in [TerrainGenerator.SNOW, TerrainGenerator.SOFT_SNOW]:
		BlockEffects.sound(body, at, BlockSfx.pick("place", under), -12.0)
		BlockEffects.burst(body, at + Vector3(0, 0.1, 0), Color(0.95, 0.97, 1.0), 6, 1.6, 0.08)
	elif under == TerrainGenerator.SAND:
		BlockEffects.burst(body, at + Vector3(0, 0.1, 0), SandBody.SAND, 6, 1.6, 0.08)


func receive(list: Variant) -> void:
	var now := {}
	var after := {}
	for one: Variant in (list if list is Array else []):
		if one is Array and (one as Array).size() == 3 and one[0] is int and one[1] is String and after.size() < 16:
			after[one[0]] = one[1]
		elif one is Array and (one as Array).size() == 2 and one[0] is int and one[1] is String and now.size() < 16:
			now[one[0]] = one[1]
	for peer: int in ridden:
		if now.get(peer) != ridden[peer]:
			_let_go(peer, str(ridden[peer]))
	ridden = now
	for peer: int in behind:
		if after.get(peer) != behind[peer]:
			_climb_off(peer, str(behind[peer]))
	behind = after


func _climb_off(peer: int, id: String) -> void:
	var body := _body(peer) as PlayerController
	if body == null:
		return
	body.pillion = false
	if peer == local_peer:
		_up = false
		if body.riding:
			var p := pets.pet(id)
			var at := (p.body.global_position if p != null and p.body != null else body.global_position) + body.global_basis.x * 1.2
			body.stop_riding(at + Vector3(0, 0.3, 0) if has_room(at) else body.global_position)


func _let_go(peer: int, id: String) -> void:
	_was.erase(peer)
	_pace.erase(peer)
	_walked.erase(peer)
	_ahead.erase(peer)
	var body := _body(peer) as PlayerController
	if body != null:
		body.astride = 0.0
		body.mount = "snow"
	var p := pets.pet(id)
	if p != null and p.body != null:
		p.body.let_go()
		p.body.show_blanket(false)
		if is_host:
			p.body.set_down()


func _list() -> Array:
	return ridden.keys().map(func(peer: int) -> Array: return [peer, ridden[peer]]) + behind.keys().map(func(peer: int) -> Array: return [peer, behind[peer], true])


func _share() -> void:
	var list := _list()
	ridden = _shown  # (so that it is seen who got down)
	behind = _shown_behind
	receive(list)
	_shown = ridden.duplicate()
	_shown_behind = behind.duplicate()
	_send(0, &"rides_now", [list])


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"ride_told", [what])


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		if peer == 0:
			callv(&"rpc", [method] + args)
		elif multiplayer.get_peers().has(peer):
			callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_ride(id: Variant) -> void:
	if is_host:
		handle(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func req_rides() -> void:
	if is_host:
		_send(multiplayer.get_remote_sender_id(), &"rides_now", [_list()])


@rpc("authority", "call_remote", "reliable")
func rides_now(list: Variant) -> void:
	receive(list)


@rpc("authority", "call_remote", "reliable")
func ride_told(what: Variant) -> void:
	if what is String and what in ["on", "on_sand", "on_rock", "fight", "low", "behind"]:
		told.emit(what)
