class_name FinSync
extends Node
## S24-4: bellfins under water. One whose person swims goes along beside them, wherever that is; and E on your own takes hold of its fin: it
## pulls you, much faster than you swim, and as long as you hold on you have air. E again lets go. The HOST swims them (PetSync asks `along`
## before it lets a pet do anything of its own) and keeps who holds which (never saved); every peer draws a held one beside its person.
##
##   C -> H   req_fin(id)            take hold of bellfin `id`; "": let go
##   C -> H   req_fins()             a guest who is ready asks who holds which
##   H -> C   fins_now([[peer, id], ...])   at each change
##   H -> C   fin_told(what)         "ui.fin.<what>"

signal told(what: String)

const KIND := "bellfin"
const REACH := 6.0
## It swims this fast to keep up (blocks a second), and is brought beside them from further than FAR, or when it has been stuck for a while.
const PACE := 12.0
const FAR := 22.0
const STUCK_SECONDS := 2.5
## Out of the water for this long, one lets go.
const DRY_SECONDS := 0.7
## Where it is, from a swimmer's feet: to the right, up, ahead; swimming along by itself, and held.
const BESIDE := Vector3(1.7, 0.2, 0.5)
const HELD := Vector3(0.95, 0.1, 1.15)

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

## Every peer. Who holds which: peer -> the pet's ID.
var held: Dictionary = {}
var _dry: Dictionary = {}
var _stuck: Dictionary = {}


func setup(p_pets: PetSync, p_block_at: Callable, host_mode: int) -> void:
	pets = p_pets
	block_at = p_block_at
	is_host = host_mode == 1
	if is_host:
		pets.along = along
	else:
		_send(1, &"req_fins", [])


## The bellfin that the player here holds, or "".
func mine() -> String:
	return str(held.get(local_peer, ""))


func holds(peer: int) -> bool:
	return held.has(peer)


## Every peer: could the player here take hold of pet `id` now?
func can_hold(id: String) -> bool:
	var p := pets.pet(id)
	var body := _body(local_peer)
	return p != null and body != null and p.species.id == KIND and pets.is_mine(p) and not p.wild and not p.at_home and not id in held.values() and swims(body)


## Chest under water.
func swims(body: Node3D) -> bool:
	return _wet(body.global_position + Vector3(0, PlayerController.SWIM_HEIGHT, 0))


func request(id: String) -> void:
	if is_host:
		handle(local_peer, id)
	else:
		_send(1, &"req_fin", [id])


# --- Host -------------------------------------------------------------------------------------------

## HOST. `peer` takes hold of `id`, or lets go. Returns "" or why not.
func handle(peer: int, id: Variant) -> String:
	if not id is String:
		return "malformed"
	if id == "" or held.has(peer):
		_let_go(peer)
		return ""
	var p := pets.pet(id)
	var body := _body(peer)
	if p == null or body == null or p.species.id != KIND or p.wild or p.at_home or id in held.values() or pets.leader_peer_of(p) != peer or not pets._owns(peer, p) \
			or p.brain.state_name() != "following" or p.body.global_position.distance_to(body.global_position + Vector3(0, 1, 0)) > REACH \
			or not swims(body) or busy.is_valid() and bool(busy.call(peer)):
		return "no"
	if fighting.is_valid() and bool(fighting.call(peer)):
		_tell(peer, "fight")
		return "fight"
	p.brain.sitting = false
	held[peer] = id
	_dry[peer] = 0.0
	_share()
	_tell(peer, "held")
	return ""


func _let_go(peer: int) -> void:
	if held.erase(peer):
		_dry.erase(peer)
		_share()


## HOST. PetSync asks before pet `p` does anything of its own: true if it is swimming along or held, and has been moved.
func along(p: PetSync.Pet, delta: float) -> bool:
	if p.species.id != KIND or p.wild or p.brain == null:
		return false
	if p.id in held.values():
		return true  # (_physics_process has put it beside its person)
	if p.brain.sitting or p.brain.state_name() != "following" or pets.owner_away(p):
		return false
	var peer := pets.leader_peer_of(p)
	var body := _body(peer)
	if body == null or not swims(body) or busy.is_valid() and bool(busy.call(peer)):
		_stuck.erase(p.id)
		return false
	var goal := body.global_position + Basis(Vector3.UP, body.global_rotation.y) * Vector3(BESIDE.x, BESIDE.y, -BESIDE.z)
	if not _free(goal):
		goal = body.global_position + Vector3(0, 0.4, 0)
	var from := p.body.global_position
	var way := goal - from
	if way.length() > FAR or float(_stuck.get(p.id, 0.0)) > STUCK_SECONDS:
		_stuck.erase(p.id)
		p.body.global_position = goal
		p.body.set_down()
		p.body.spirit_glow()
		return true
	var step := way.normalized() * minf(minf(PACE, way.length() * 2.2) * delta, way.length())
	var to := from
	for one: Vector3 in [step, Vector3(step.x, 0, step.z), Vector3(0, step.y, 0), Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
		if one.length_squared() > 0.0 and _free(from + one):
			to = from + one
			break
	_stuck[p.id] = float(_stuck.get(p.id, 0.0)) + delta if way.length() > 2.5 and from.distance_to(to) < 0.25 * step.length() else 0.0
	var speed := from.distance_to(to) / maxf(delta, 0.001)
	p.body.swim_to(to, atan2(-way.x, -way.z) if Vector2(way.x, way.z).length() > 0.6 else body.global_rotation.y, speed, delta)
	return true


func _physics_process(delta: float) -> void:
	if is_host:
		check(delta)


## HOST. Whoever left the water, sat down, was dazed or has gone lets go; and so does everybody whose bellfin cannot any more.
func check(delta: float) -> void:
	for peer: int in held.keys():
		var p := pets.pet(held[peer])
		var body := _body(peer)
		if p == null or body == null or p.wild or p.at_home or p.brain.state_name() != "following" or busy.is_valid() and bool(busy.call(peer)):
			_let_go(peer)
			continue
		_dry[peer] = 0.0 if swims(body) else float(_dry.get(peer, 0.0)) + delta
		if _dry[peer] > DRY_SECONDS:
			_let_go(peer)
		elif fighting.is_valid() and bool(fighting.call(peer)):
			_tell(peer, "fight")
			_let_go(peer)


func _free(at: Vector3) -> bool:
	for up: float in [0.15, 0.75]:
		var id := int(block_at.call(Vector3i((at + Vector3(0, up, 0)).floor())))
		if not BlockLibrary.is_water(id) and not BlockLibrary.walk_through(id):
			return false
	return true


func _wet(at: Vector3) -> bool:
	return BlockLibrary.is_water(int(block_at.call(Vector3i(at.floor()))))


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var out: Variant = all.get(peer)
	return out as Node3D if is_instance_valid(out) else null


# --- Every peer -------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	for peer: int in held:
		var p := pets.pet(held[peer])
		var body := _body(peer)
		if p != null and p.body != null and body != null:
			p.body.pull(seat(body), 6.0)
	var me := _body(local_peer) as PlayerController
	if me != null:
		me.towed = held.has(local_peer)


## Where a held bellfin is beside `body`: it looks where they look.
static func seat(body: Node3D) -> Transform3D:
	var pitch := 0.0
	if body is PlayerController and (body as PlayerController).head != null:
		pitch = clampf((body as PlayerController).head.rotation.x, -1.1, 1.1)
	var basis := Basis(Vector3.UP, body.global_rotation.y) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis, body.global_position + Vector3(0, HELD.y, 0) + basis * Vector3(HELD.x, 0, -HELD.z))


func receive(list: Variant) -> void:
	var now := {}
	for one: Variant in (list if list is Array else []):
		if one is Array and (one as Array).size() == 2 and one[0] is int and one[1] is String and now.size() < 16:
			now[one[0]] = one[1]
	for peer: int in held:
		if now.get(peer) != held[peer]:
			var p := pets.pet(held[peer])
			if p != null and p.body != null:
				p.body.let_go()
	held = now


func _share() -> void:
	var list := held.keys().map(func(peer: int) -> Array: return [peer, held[peer]])
	held = _shown  # (so that it is seen who let go)
	receive(list)
	_shown = held.duplicate()
	_send(0, &"fins_now", [list])


## HOST. What everybody was last told.
var _shown: Dictionary = {}


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"fin_told", [what])


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		if peer == 0:
			callv(&"rpc", [method] + args)
		elif multiplayer.get_peers().has(peer):
			callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_fin(id: Variant) -> void:
	if is_host:
		handle(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func req_fins() -> void:
	if is_host:
		_send(multiplayer.get_remote_sender_id(), &"fins_now", [held.keys().map(func(peer: int) -> Array: return [peer, held[peer]])])


@rpc("authority", "call_remote", "reliable")
func fins_now(list: Variant) -> void:
	receive(list)


@rpc("authority", "call_remote", "reliable")
func fin_told(what: Variant) -> void:
	if what is String and what in ["held", "fight"]:
		told.emit(what)
