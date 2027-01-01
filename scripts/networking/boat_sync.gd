class_name BoatSync
extends Node3D
## S7-18: rowboats. A player makes one (data/recipes.json), right-clicks water with it in hand to launch it, and E gets in:
## one rows, one sits behind, and a pet that follows sits in the bow. An empty one is taken up again with R. The HOST owns
## the boats, moves them (BoatMotion) and saves them ("boats"); every peer draws them (BoatBody) and seats the riders,
## as with the jeep (JeepSync). A boat never sinks, breaks or drifts off.
##
##   C -> H   req_boats()                       a guest who is ready asks for all of them
##   C -> H   req_boat_launch(slot, cell, yaw)  put the boat in my `slot` on the water below `cell`
##   C -> H   req_boat_use(id)                  E: get in, or out of the one I sit in
##   C -> H   req_boat_take(id)                 take up the empty one into my inventory
##   C -> H   req_boat_row(throttle, steer)     the rower's keys, 20 a second (unreliable)
##   C -> H   req_boat_leave()                  I was taken elsewhere: my seat is free
##   H -> C   boat_now(id, pos, yaw, seats, pet)   a boat there is, at each change and to late joiners
##   H -> C   boat_gone(id)                     it was taken up
##   H -> C   boat_pose(id, pos, yaw, speed)    20 a second while it moves (unreliable); boat_stands: once it rests
##   H -> C   boat_out(pos)                     you are out of it, standing there
##   H -> C   boat_event(kind)                  a message (EVENTS)

## SledSync (S15-4) and SubSync (S24-4) are such boats, with what is told apart below done their own way.

signal message(text: String)

const ITEM := "rowboat"
const MAX_BOATS := 32
const HZ := 20.0
const REACH := 4.5
## From a player to the water they launch it on.
const LAUNCH_REACH := 9.0
const PET_REACH := 10.0
const INPUT_SECONDS := 0.5
const REST_CHECK := 0.5
const USES_PER_SECOND := 4.0
## Compass: boats this near.
const COMPASS_REACH := 300.0
## Where riders have their feet, and the pet its paws, from the middle of the water's surface under it: right, up, back.
const SEATS := [Vector3(0, -0.02, 0.22), Vector3(0, -0.02, 0.88)]
const PET_SEAT := Vector3(0, 0.13, -0.68)
const EVENTS := {"row": "boat.row", "ride": "boat.ride", "full": "boat.full", "no_water": "boat.no_water",
	"too_many": "boat.too_many", "taken": "boat.taken", "bag_full": "boat.bag_full", "in_use": "boat.in_use"}


class Boat:
	var id := 0
	var seats: Array[int] = [0, 0]  # peer ids: the rower first, 0 for nobody

	func is_empty() -> bool:
		return seats.all(func(peer: int) -> bool: return peer == 0)

	var pet := ""
	## HOST. S23-5: it carries a wind sail (SailSync).
	var sail := false
	var body: BoatBody
	## Where it is drawn, and what the host last said.
	var shown := {"pos": Vector3.ZERO, "yaw": 0.0, "speed": 0.0}
	var net := {"pos": Vector3.ZERO, "yaw": 0.0, "speed": 0.0}
	var net_age := 0.0
	# HOST.
	var motion: BoatMotion
	var keys := [0.0, 0.0]
	var keys_age := 0.0
	var since_pose := 0.0
	var since_look := 0.0
	var still_sent := true
	## S18-3 (sleds): the one it is hooked behind (its id, or 0); HOST: where it has been lately, the newest last, and how long the rope is now.
	var behind := 0
	var trail: Array[Vector3] = []
	var rope := 0.0
	## S25-5 (sleds): the winch that pulls it up (its cell), or null.
	var winch: Variant = null


## What differs for a sled.
var item := ITEM
var events: Dictionary = EVENTS
var kind := "boat"
var seats_at: Array = SEATS
var pet_at := PET_SEAT
var keep_off := BoatMotion.KEEP_OFF_BOATS
## What of it one can look at, about its middle.
var box := AABB(Vector3(-0.72, -0.15, -1.4), Vector3(1.44, 0.85, 2.6))

var is_host := true
var local_peer := 1
var building: BuildingController
var boats: Dictionary = {}  # id -> Boat
## Callable() -> Dictionary {peer: Node3D}: the players' bodies.
var bodies: Callable
## HOST. Callable(peer) -> Node3D.
var player_for: Callable
var pets: PetSync
## HOST. Callable(peer) -> bool: they sit or lie elsewhere (a jeep, a chair, a bed). Optional.
var busy: Callable
## Callable() -> PlayerController: this peer's player, or null.
var local_player: Callable
## Callable() -> float: how hard the boats rock (1: calm). Optional.
var swell: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs; peer 0 is everyone.
var transport: Callable

var _next := 1
var _last_use: Dictionary = {}
var _since_keys := 0.0
var _aimed := 0
var _had_me := false  # this peer's player sat in one when a state last came


func _new_motion() -> BoatMotion:
	return BoatMotion.new(building.block_at)


func _new_body() -> BoatBody:
	return BoatBody.new()


## HOST. Before `b` moves a step.
func _before(_b: Boat) -> void:
	pass


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	if is_host:
		building.edit_applied.connect(func(_d: Dictionary) -> void:
			for b: Boat in boats.values():
				b.motion.forget())
		load_saved(saved)


func _ready() -> void:
	process_priority = 20  # after the players and pets have moved, as JeepSync
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(leave)
	elif not is_host:
		_send(1, &"req_boats", [])


## The boat `peer` sits in, or null.
func boat_of(peer: int) -> Boat:
	if peer != 0:
		for b: Boat in boats.values():
			if peer in b.seats:
				return b
	return null


func is_riding(peer: int) -> bool:
	return boat_of(peer) != null


func riding() -> bool:
	return is_riding(local_peer)


## Where pet `id` sits (Transform3D) if it rides along, or null.
func pet_seat(id: String) -> Variant:
	if id != "":
		for b: Boat in boats.values():
			if b.pet == id:
				return seat_transform(b, pet_at)
	return null


# --- Host -----------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var mine := boat_of(local_peer)
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if mine != null and mine.seats[0] == local_peer and me != null:
		var keys := me.drive_keys()
		if is_host:
			take_keys(local_peer, keys[0], keys[1])
		else:
			_since_keys += delta
			if _since_keys >= 1.0 / HZ:
				_since_keys = 0.0
				_send(1, &"req_boat_row", [keys[0], keys[1]])
	if is_host:
		tick(delta)


## HOST. Moves the boats and says where they are.
func tick(delta: float) -> void:
	for b: Boat in boats.values():
		if b.motion.at_rest() and b.is_empty() and not building.is_land_there(Vector3i(b.motion.pos.floor()), 4):
			_take_pose(b, b.motion.pos, b.motion.yaw, b.motion.speed)
			continue  # nobody is anywhere near (S18-1)
		b.keys_age += delta
		if b.seats[0] == 0 or b.keys_age > INPUT_SECONDS:
			b.keys = [0.0, 0.0]
		var moving := _move(b, delta)
		b.since_pose += delta
		if b.since_pose >= 1.0 / HZ and (moving or not b.still_sent):
			b.since_pose = 0.0
			b.still_sent = not moving  # one more once it has stopped, and that one must arrive
			_send_all(&"boat_pose" if moving else &"boat_stands", [b.id, b.motion.pos, b.motion.yaw, b.motion.speed])
		_take_pose(b, b.motion.pos, b.motion.yaw, b.motion.speed)


## HOST. Moves `b` by `delta` seconds; true if it is moving.
func _move(b: Boat, delta: float) -> bool:
	var moving: bool = not b.motion.at_rest() or b.keys != [0.0, 0.0]
	b.since_look += delta
	if moving or b.since_look >= REST_CHECK:  # (at rest it only looks now and then whether its water is still there)
		b.since_look = 0.0
		_before(b)
		b.motion.step(delta, b.keys[0], b.keys[1], _others(b) if moving else [], _people(b) if moving else [])
		moving = moving or not b.motion.at_rest()
	return moving


func _others(me: Boat) -> Array:
	var out := []
	for b: Boat in boats.values():
		if b != me:
			out.append(b.motion.pos)
	return out


## Swimmers and waders near it. (Whoever stands on a jetty is no reason to stop.)
func _people(b: Boat) -> Array:
	var out := []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and not is_riding(peer) and (all[peer] as Node3D).global_position.y < b.motion.pos.y - 0.1:
			out.append((all[peer] as Node3D).global_position)
	return out


## HOST. `peer`'s keys. Only the rower's count.
func take_keys(peer: int, throttle: Variant, steer: Variant) -> void:
	var b := boat_of(peer)
	if b == null or b.seats[0] != peer:
		return
	for v: Variant in [throttle, steer]:
		if not (v is float or v is int) or not is_finite(float(v)):
			return
	b.keys = [clampf(float(throttle), -1.0, 1.0), clampf(float(steer), -1.0, 1.0)]
	b.keys_age = 0.0


## HOST. Returns "" or why not (EVENTS, "malformed", "too_far", "no_item", "too_fast").
func handle_launch(peer: int, slot: Variant, cell: Variant, yaw: Variant, now_msec: int = -1) -> String:
	if not slot is int or not cell is Vector3i or not (yaw is float or yaw is int) or not is_finite(float(yaw)):
		return "malformed"
	var inv: Inventory = building.inventories.get(peer)
	var at := Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	if inv == null or is_riding(peer) or not _near(peer, at, LAUNCH_REACH):
		return "too_far"
	if slot < 0 or slot >= inv.slot_count() or inv.slot(slot).get("item", "") != item:
		return "no_item"
	if _too_fast(peer, now_msec):
		return "too_fast"
	if boats.size() >= MAX_BOATS:
		return _refuse(peer, "too_many")
	var motion := _new_motion()
	var fits := _place_near(motion, at, float(yaw))
	if fits.is_empty():
		return _refuse(peer, "no_water")
	if not inv.take_from(slot, 1):
		return "no_item"
	_send_state(_add(fits.pos, fits.yaw))
	return ""


## Room for a boat at `at` or a little further out, facing `yaw` or turned: {pos, yaw}, or {}.
func _place_near(motion: BoatMotion, at: Vector3, yaw: float) -> Dictionary:
	for r: float in [0.0, 1.0, 2.0, 3.0]:
		for i in (1 if r == 0.0 else 8):
			var to := at + JeepMotion.forward_of(yaw + TAU * i / 8.0) * r
			for turn: float in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0]:
				var level := motion.floats(to, yaw + turn)
				if level == BoatMotion.NONE:
					continue
				var pos := Vector3(to.x, level, to.z)
				if boats.values().all(func(b: Boat) -> bool: return b.motion.pos.distance_to(pos) >= keep_off):
					return {"pos": pos, "yaw": wrapf(yaw + turn, -PI, PI)}
	return {}


func _no_seats() -> Array[int]:
	var out: Array[int] = []
	out.resize(seats_at.size())
	return out


func _add(pos: Vector3, yaw: float) -> Boat:
	var b := Boat.new()
	b.id = _next
	b.seats = _no_seats()
	_next += 1
	b.motion = _new_motion()
	b.motion.place(pos, yaw)
	boats[b.id] = b
	_take_pose(b, pos, yaw, 0.0)
	b.shown = b.net.duplicate()
	return b


## HOST. `peer` pressed E at boat `id`, or in one. Returns "out", "row", "ride", "full" or "" if it was refused.
func handle_use(peer: int, id: Variant, now_msec: int = -1) -> String:
	if not id is int or _too_fast(peer, now_msec):
		return ""
	if is_riding(peer):
		get_out(peer)
		return "out"
	var b: Boat = boats.get(id)
	if b == null or not _near(peer, b.motion.pos, REACH + 1.5) or (busy.is_valid() and busy.call(peer)):
		return ""
	var seat := b.seats.find(0)
	if seat < 0:
		return _refuse(peer, "full")
	b.seats[seat] = peer
	b.keys = [0.0, 0.0]
	if b.pet == "" and pets != null:
		b.pet = JeepSync.follower_near(pets, peer, b.motion.pos, PET_REACH)
	_send_state(b)
	return _refuse(peer, "row" if seat == 0 else "ride")  # (not refused: told what the keys are)


## HOST. Takes the empty boat `id` into `peer`'s inventory. Returns "" or why not.
func handle_take(peer: int, id: Variant, now_msec: int = -1) -> String:
	var b: Boat = boats.get(id) if id is int else null
	var inv: Inventory = building.inventories.get(peer)
	if b == null or inv == null or is_riding(peer) or not _near(peer, b.motion.pos, REACH + 1.5):
		return "too_far"
	if _too_fast(peer, now_msec):
		return "too_fast"
	if not b.is_empty():
		return _refuse(peer, "in_use")
	if not inv.can_add(item, 1) or (b.sail and not inv.can_add(SailSync.ITEM, 1)):
		return _refuse(peer, "bag_full")
	inv.add(item, 1)
	if b.sail:
		inv.add(SailSync.ITEM, 1)
	receive_gone(b.id)
	_send_all(&"boat_gone", [b.id])
	_refuse(peer, "taken")
	return ""


## HOST. `peer` gets out and is told where they stand; the pet hops out with the last of them.
func get_out(peer: int) -> void:
	var b := boat_of(peer)
	if b == null:
		return
	var at := b.motion.way_out()
	var pet := b.pet
	leave(peer)
	if pet != "" and b.pet == "":
		var p: PetSync.Pet = pets.pet(pet) if pets != null else null
		if p != null and p.body != null:
			p.body.global_position = at + Vector3(0, 0.1, 0)
	if peer == local_peer and not transport.is_valid():
		receive_out(at)
	else:
		_send(peer, &"boat_out", [at])


## HOST. `peer`'s seat is free again (they got out, left the game, or woke up in their bed).
func leave(peer: int) -> void:
	var b := boat_of(peer)
	if b == null:
		return
	var seat := b.seats.find(peer)
	b.seats[seat] = 0
	if seat == 0:
		b.keys = [0.0, 0.0]
	if b.pet != "":
		var p: PetSync.Pet = pets.pet(b.pet) if pets != null else null
		if p == null or b.is_empty() or pets.leader_peer_of(p) == peer:
			b.pet = ""
	_send_state(b)


func _near(peer: int, at: Vector3, reach: float) -> bool:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	return body is Node3D and is_instance_valid(body) and (body as Node3D).global_position.distance_to(at) <= reach


func _too_fast(peer: int, now_msec: int) -> bool:
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	if now - int(_last_use.get(peer, -100000)) < int(1000.0 / USES_PER_SECOND):
		return true
	_last_use[peer] = now
	return false


## HOST. Tells `peer` about `what` (EVENTS) and returns it.
func _refuse(peer: int, what: String) -> String:
	if peer == local_peer and not transport.is_valid():
		receive_event(what)
	else:
		_send(peer, &"boat_event", [what])
	return what


func _state(b: Boat) -> Array:
	return [b.id, b.motion.pos, b.motion.yaw, b.seats.duplicate(), b.pet]


func _send_state(b: Boat) -> void:
	_send_all(&"boat_now", _state(b))
	_refresh()


## HOST. A peer's world is ready.
func handle_request(sender: int) -> void:
	for b: Boat in boats.values():
		_send(sender, &"boat_now", _state(b))


## HOST. Saved as "boats".
func to_save() -> Array:
	return boats.values().map(func(b: Boat) -> Dictionary: return {"pos": [b.motion.pos.x, b.motion.pos.y, b.motion.pos.z], "yaw": b.motion.yaw, "sail": b.sail})


func load_saved(saved: Variant) -> void:
	for d: Variant in (saved if saved is Array else []):
		var c: Variant = d.get("pos") if d is Dictionary else null
		var y: Variant = d.get("yaw") if d is Dictionary else null
		if boats.size() < MAX_BOATS and c is Array and (c as Array).size() == 3 and (c as Array).all(_is_number) and _is_number(y):
			_add(Vector3(c[0], c[1], c[2]), float(y)).sail = d.get("sail") == true


static func _is_number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


# --- Every peer -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var rocks: float = swell.call() if swell.is_valid() else 1.0
	for b: Boat in boats.values():
		if b.body == null:
			b.body = _new_body()
			b.body.name = "Boat%d" % b.id
			add_child(b.body)
		b.body.swell = rocks
		b.net_age += delta
		var to: Vector3 = b.net.pos + JeepMotion.forward_of(b.net.yaw) * float(b.net.speed) * (0.0 if is_host else minf(b.net_age, 0.15))
		var turned := angle_difference(b.shown.yaw, b.net.yaw)
		if (b.shown.pos as Vector3).distance_to(to) > 8.0:
			b.shown = b.net.duplicate()
		else:
			var k := clampf((20.0 if is_host else 12.0) * delta, 0.0, 1.0)
			turned *= k
			b.shown = {"pos": (b.shown.pos as Vector3).lerp(to, k), "yaw": wrapf(float(b.shown.yaw) + turned, -PI, PI), "speed": lerpf(b.shown.speed, b.net.speed, k)}
		b.body.show_at(b.shown, delta, b.seats[0] != 0)
		_seat_riders(b, turned)


## Puts whoever rides in their seat, on every peer. This peer's player turns with it.
func _seat_riders(b: Boat, turned: float) -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null and local_peer in b.seats:
		if me.riding:
			me.rotation.y += turned
		else:  # they were taken elsewhere (woke in their bed, fell out of the world)
			_ask_leave()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for i in b.seats.size():
		var who: Variant = all.get(b.seats[i]) if b.seats[i] != 0 else null
		if who is Node3D and is_instance_valid(who) and (who != me or me.riding):
			(who as Node3D).global_position = seat_transform(b, seats_at[i]).origin
	var p: PetSync.Pet = pets.pet(b.pet) if b.pet != "" and pets != null else null
	if p != null and p.body != null:
		p.body.ride(seat_transform(b, pet_at))


## A place in it as it is drawn now.
func seat_transform(b: Boat, seat: Vector3) -> Transform3D:
	var t := b.body.global_transform if b.body != null and b.body.is_inside_tree() else Transform3D(Basis(Vector3.UP, b.shown.yaw), b.shown.pos)
	return Transform3D(t.basis, t * seat)


func _ask_leave() -> void:
	if is_host:
		leave(local_peer)
	else:
		var b := boat_of(local_peer)
		b.seats[b.seats.find(local_peer)] = 0  # (do not ask again every frame)
		_had_me = false
		_send(1, &"req_boat_leave", [])


## The local player right-clicks water with a boat in `slot`: `cell` is the open one on top of the water, or null.
func request_launch(slot: int, cell: Variant, yaw: float) -> void:
	if not cell is Vector3i:
		receive_event("no_water")
	elif is_host:
		handle_launch(local_peer, slot, cell, yaw)
	else:
		_send(1, &"req_boat_launch", [slot, cell, yaw])


## The local player presses E in a boat, or at the one last looked at.
func request_use() -> void:
	if is_host:
		handle_use(local_peer, _aimed)
	else:
		_send(1, &"req_boat_use", [_aimed])


## The local player presses R at the one last looked at.
func request_take() -> void:
	if is_host:
		handle_take(local_peer, _aimed)
	else:
		_send(1, &"req_boat_take", [_aimed])


## The nearest boat the eye looks at, as a spot for the prompt: {type "boat", key, full, empty}, or {}. `blocked` as in
## StructureSync.spot_in_view.
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := REACH
	for b: Boat in boats.values():
		if (b.shown.pos as Vector3).distance_to(eye) > REACH + 2.5:
			continue
		var place := Transform3D(Basis(Vector3.UP, b.shown.yaw), b.shown.pos)
		var inside := place.affine_inverse()
		var from := inside * eye
		var hit: Variant = from if box.has_point(from) else box.intersects_ray(from, inside.basis * forward)
		if not hit is Vector3 or from.distance_to(hit) > best_d:
			continue
		var at: Vector3 = place * (hit as Vector3)
		if blocked.is_valid() and at.distance_to(eye) > 0.3 and blocked.call(eye, at):
			continue
		best_d = from.distance_to(hit)
		_aimed = b.id
		best = {"type": kind, "key": kind, "full": not 0 in b.seats, "empty": b.is_empty()}
	return best


## Where the boats near `at` are that nobody sits in, for the compass.
func places_near(at: Vector3) -> Array:
	return boats.values().filter(func(b: Boat) -> bool: return b.is_empty() and (b.shown.pos as Vector3).distance_to(at) <= COMPASS_REACH) \
		.map(func(b: Boat) -> Vector3: return b.shown.pos)


func receive_boat(id: Variant, pos: Variant, yaw: Variant, seats: Variant, pet: Variant) -> void:
	if not (id is int and pos is Vector3 and (pos as Vector3).is_finite() and _is_number(yaw) and pet is String):
		return
	if not seats is Array or (seats as Array).size() != seats_at.size() or not (seats as Array).all(func(v: Variant) -> bool: return v is int):
		return
	var b: Boat = boats.get(id)
	if b == null:
		if boats.size() >= MAX_BOATS:
			return
		b = Boat.new()
		b.id = id
		boats[id] = b
		_take_pose(b, pos, float(yaw), 0.0)
		b.shown = b.net.duplicate()
	b.seats.assign(seats)
	b.pet = pet
	_refresh()


func receive_gone(id: Variant) -> void:
	var b: Boat = boats.get(id) if id is int else null
	if b == null:
		return
	if b.body != null:
		b.body.queue_free()
	boats.erase(id)
	_refresh()


func receive_pose(id: Variant, pos: Variant, yaw: Variant, speed: Variant) -> void:
	if id is int and boats.has(id) and pos is Vector3 and (pos as Vector3).is_finite() and _is_number(yaw) and _is_number(speed):
		_take_pose(boats[id], pos, float(yaw), float(speed))


func _take_pose(b: Boat, pos: Vector3, yaw: float, speed: float) -> void:
	b.net = {"pos": pos, "yaw": yaw, "speed": speed}
	b.net_age = 0.0


## What follows from a new state, on every peer.
func _refresh() -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	var mine := boat_of(local_peer)
	if me != null and mine != null and not me.riding:
		me.start_riding(mine.shown.yaw)
	elif me != null and mine == null and me.riding and _had_me:
		me.stop_riding(me.global_position)  # (boat_out says where to stand)
	_had_me = mine != null


func receive_out(at: Variant) -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null and at is Vector3 and (at as Vector3).is_finite():
		me.stop_riding(at)


func receive_event(what: Variant) -> void:
	if what is String and events.has(what):
		message.emit(Strings.t(events[what]))


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_boats() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_boat_launch(slot: Variant, cell: Variant, yaw: Variant) -> void:
	if is_host:
		handle_launch(multiplayer.get_remote_sender_id(), slot, cell, yaw)


@rpc("any_peer", "call_remote", "reliable")
func req_boat_use(id: Variant) -> void:
	if is_host:
		handle_use(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func req_boat_take(id: Variant) -> void:
	if is_host:
		handle_take(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func req_boat_leave() -> void:
	if is_host:
		leave(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "unreliable_ordered")
func req_boat_row(throttle: Variant, steer: Variant) -> void:
	if is_host:
		take_keys(multiplayer.get_remote_sender_id(), throttle, steer)


@rpc("authority", "call_remote", "reliable")
func boat_now(id: Variant, pos: Variant, yaw: Variant, seats: Variant, pet: Variant) -> void:
	receive_boat(id, pos, yaw, seats, pet)


@rpc("authority", "call_remote", "reliable")
func boat_gone(id: Variant) -> void:
	receive_gone(id)


@rpc("authority", "call_remote", "unreliable_ordered")
func boat_pose(id: Variant, pos: Variant, yaw: Variant, speed: Variant) -> void:
	receive_pose(id, pos, yaw, speed)


@rpc("authority", "call_remote", "reliable")
func boat_stands(id: Variant, pos: Variant, yaw: Variant, speed: Variant) -> void:
	receive_pose(id, pos, yaw, speed)


@rpc("authority", "call_remote", "reliable")
func boat_out(at: Variant) -> void:
	receive_out(at)


@rpc("authority", "call_remote", "reliable")
func boat_event(what: Variant) -> void:
	receive_event(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


func _send_all(method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(0, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		for peer in multiplayer.get_peers():
			_send(peer, method, args)
