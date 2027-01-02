class_name JeepSync
extends Node
## S5-14: one jeep (S5-24: a world has several, kept by JeepFleet). The HOST owns it: where it is, what has been put into mending it, who sits
## in it and which pets ride along. The driver's peer only sends what they press. Every peer draws it
## (JeepBody) from what the host sends, and sits the riders in it.
##
##   C -> H   req_jeep()                    my world is ready: tell me about it
##   C -> H   req_jeep_use()                E: put parts in, get in, or get out
##   C -> H   req_jeep_drive(throttle, steer, brake)  the driver's keys, DRIVE_HZ times a second (unreliable)
##   H -> C   jeep_state(parts, found, driver, passenger, pets, paint)  when any of it changes
##   H -> C   jeep_pose(pos, yaw, pitch, roll, speed)  POSE_HZ times a second while it moves
##   H -> C   jeep_stands(...)              the same, but sure to arrive: once it has stopped, and on joining
##   H -> C   jeep_out(at)                  you are out of it, standing at `at`
##   H -> C   jeep_event(kind, params)      something to tell the player (EVENTS)
##
## It is never lost: it is saved where it was left, shows on the compass once found, and if it ever ends up
## in deep water or out of the world it is put back on the last dry ground it stood on.
## Nobody is ever hurt by it (JeepMotion.clear_speed), and creatures in its way hop aside.

## On this peer: something to show the player.
signal message(text: String)
## On this peer: who sits where, or what is mended, changed.
signal changed

const POSE_HZ := 20.0
const DRIVE_HZ := 20.0
## The driver's keys count as let go when nothing has come for this long (seconds).
const INPUT_SECONDS := 0.5
const REACH := 4.5
const FIND_REACH := 14.0
const PET_REACH := 12.0
const RESCUE_SECONDS := 3.0
const REST_CHECK := 0.5
## How often creatures in its way are nudged aside.
const ASIDE_SECONDS := 0.6
## Where riders sit (their feet), from the middle of its underside: right, up, back.
const SEATS := [Vector3(-0.4, 0.42, 0.2), Vector3(0.4, 0.42, 0.2)]
## Where pets sit (S6-27): two in the back, and one in the passenger's seat while no player has it. One alone in the back
## has the middle.
const PET_SEATS := [Vector3(-0.36, 0.86, 1.02), Vector3(0.36, 0.86, 1.02), Vector3(0.4, 0.78, 0.14)]
const PET_ALONE := Vector3(0.0, 0.86, 1.02)
const FRONT := 2
const USES_PER_SECOND := 4.0
const EVENTS := {"found": "jeep.found", "parts": "jeep.parts", "nothing": "jeep.nothing", "mended": "jeep.mended",
	"full": "jeep.full", "drive": "jeep.drive", "ride": "jeep.ride", "rescued": "jeep.rescued", "water": "jeep.water",
	"painted": "jeep.painted"}

var is_host := true
## The other jeeps, or null if this is the only one (tests).
var fleet: JeepFleet
var local_peer := 1
var rules: JeepRules
## HOST.
var motion: JeepMotion
var building: BuildingController
var min_y := float(Underhaven.BOTTOM)

# What every peer knows.
var parts: Dictionary = {}
var found := false
## S5-38: the paint it wears once mended (JeepPaints), "" for its own green.
var paint := ""
## Peer ids: [driver, passenger], 0 for nobody.
var seats: Array[int] = [0, 0]
## The ids of the pets riding along, as PET_SEATS; "" for an empty place.
var pet_ids: Array[String] = ["", "", ""]
## True once this peer knows where it is.
var known := false
## Where it is drawn (smoothed towards what the host says).
var shown := {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "speed": 0.0}

## Callable() -> Dictionary {peer: Node3D}: the players' bodies.
var bodies: Callable
## HOST. Callable(peer) -> Node3D.
var player_for: Callable
var pets: PetSync
## HOST. Callable(peer, paint: String) -> bool: whether that player has won that paint. Unset: only the plain green.
var has_paint: Callable
## Callable() -> PlayerController: this peer's player, or null.
var local_player: Callable
## HOST. Callable() -> Array of Vector3: others to stop for (villagers).
var bystanders: Callable
var hour: Callable
## Optional (tests), as in ShadowSync.
var transport: Callable

var _net := {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "speed": 0.0}
var _net_age := 0.0
var _keys := [0.0, 0.0, false]
var _keys_age := 0.0
var _since_pose := 0.0
var _since_keys := 0.0
var _since_look := 0.0
var _since_aside := 0.0
var _wet_for := 0.0
var _dry := {}  # {pos, yaw}: the last good place it stood
var _last_use: Dictionary = {}
var _still_sent := false
var _body: JeepBody
var _had_me := false  # this peer's player sat in this one when its state last came


func setup(p_building: BuildingController, world_seed: int, host_mode: int, saved: Variant = null,
		index: int = 0, taken: Array[Vector3] = []) -> void:
	is_host = host_mode == 1
	building = p_building
	rules = _load_rules()
	if not is_host:
		return
	min_y = building.edit_log.min_y
	motion = _make_motion()
	building.edit_applied.connect(func(_d: Dictionary) -> void: motion.forget())
	if not load_saved(saved):
		var at := JeepRules.home(world_seed, motion, index, taken)
		motion.place(at.pos, at.yaw)
	elif Catacombs.on_stairs(world_seed, motion.pos, JeepRules.STAIRS_ROOM):
		# S5-36: an older world was given a stairwell where this one stood: it is moved beside it, as it was.
		var beside := JeepRules.spot_near(world_seed, motion, Vector2(motion.pos.x, motion.pos.z), taken)
		if not beside.is_empty():
			motion.place(beside.pos, beside.yaw)
	_dry = {"pos": motion.pos, "yaw": motion.yaw}
	_take_pose(motion.pos, motion.yaw, 0.0, 0.0, 0.0)


# What a plane does its own way (S20-4: PlaneSync).

func _load_rules() -> JeepRules:
	return JeepRules.load_file(building.registry)


func _make_motion() -> JeepMotion:
	return JeepMotion.new(rules, building.block_at)


func _make_body() -> JeepBody:
	return JeepBody.new()


## What the driver presses, as take_keys() has it.
func _keys_of(me: PlayerController) -> Array:
	return me.drive_keys()


## Where the feet of whoever has seat `i` are.
func _seat(i: int) -> Vector3:
	return SEATS[i]


## The box round it that the eye finds, and what kind of thing it is (InteractPrompt).
func _bounds() -> AABB:
	return AABB(Vector3(-0.95, 0.0, -1.55), Vector3(1.9, 1.75, 3.1))


func _kind() -> String:
	return "jeep"


## The words for event `kind` (data/strings.json), or "".
func _event_key(kind: String) -> String:
	return EVENTS.get(kind, "")


func _ready() -> void:
	process_priority = 20  # after the players and pets have moved: riders are put in their seats last
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	_body = _make_body()
	_body.name = "JeepBody"
	add_child(_body)
	_body.show_mended(rules, parts, paint)
	_body.visible = known
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(leave)
	elif not is_host:
		_send(1, &"req_jeep", [])


func is_mended() -> bool:
	return rules != null and rules.is_mended(parts)


## True while this peer's player sits in it.
func riding() -> bool:
	return local_peer in seats


func driving() -> bool:
	return seats[0] == local_peer


# --- Host -----------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if driving() and me != null:
		var keys := _keys_of(me)
		if is_host:
			take_keys(local_peer, keys[0], keys[1], keys[2])
		else:
			_since_keys += delta
			if _since_keys >= 1.0 / DRIVE_HZ:
				_since_keys = 0.0
				_send(1, &"req_jeep_drive", keys)
	if is_host:
		tick(delta)


## HOST. Drives, sends where it is, notices who finds it.
func tick(delta: float) -> void:
	if seats.all(func(peer: int) -> bool: return peer == 0) and motion.at_rest() and not building.is_land_there(Vector3i(motion.pos.floor()), 4):
		_take_pose(motion.pos, motion.yaw, motion.pitch, motion.roll, motion.speed)
		return  # nobody is anywhere near: asking the seed what it stands on took up to half a second as a world opened (S18-1)
	_since_look += delta
	var look := _since_look >= REST_CHECK
	if look:
		_since_look = 0.0
		if not found:
			_look_for_finders()
	_keys_age += delta
	if seats[0] == 0 or _keys_age > INPUT_SECONDS:
		_keys = [0.0, 0.0, seats[0] == 0]
	var moving: bool = not motion.at_rest() or _keys[0] != 0.0
	# At rest it only checks its footing now and then (someone may dig under it).
	if moving or look:
		var was := motion.stopped_by
		var before := motion.pos
		motion.step(delta, _keys[0], _keys[1], _keys[2], _others() if moving else [])
		if motion.pos != before:
			moving = true
			_since_look = REST_CHECK  # (still settling: look again at once)
		if motion.stopped_by == "water" and was != "water" and seats[0] != 0:
			_tell(seats[0], "water")
		_since_aside += delta
		if motion.stopped_by == "someone" and _since_aside >= ASIDE_SECONDS:
			_since_aside = 0.0
			_ask_aside()
	_mind_the_water(delta)
	_since_pose += delta
	if _since_pose >= 1.0 / POSE_HZ and (moving or not _still_sent):
		_since_pose = 0.0
		_still_sent = not moving  # one more once it has stopped, and that one must arrive
		_send_all(&"jeep_pose" if moving else &"jeep_stands", _pose())
	_take_pose(motion.pos, motion.yaw, motion.pitch, motion.roll, motion.speed)


func _pose() -> Array:
	return [motion.pos, motion.yaw, motion.pitch, motion.roll, motion.speed]


## The feet of everyone it must not reach: players and creatures not in it, and villagers.
func _others() -> Array:
	var out: Array = []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not peer in seats and is_instance_valid(all[peer]):
			out.append((all[peer] as Node3D).global_position)
	if pets != null:
		for p: PetSync.Pet in pets.pets.values():
			if not p.id in pet_ids and p.body != null and p.body.visible and p.body.global_position.distance_to(motion.pos) < 24.0:
				out.append(p.body.global_position)
	if bystanders.is_valid():
		out.append_array(bystanders.call())
	if fleet != null:
		out.append_array(fleet.others_than(self))
	return out


## Creatures right in front of it hop aside, away from its middle.
func _ask_aside() -> void:
	if pets == null:
		return
	var way := JeepMotion.forward_of(motion.yaw) * (-1.0 if float(_keys[0]) < 0.0 else 1.0)
	var right := JeepMotion.right_of(motion.yaw)
	for p: PetSync.Pet in pets.pets.values():
		if _rides(p.id) or p.body == null or not p.body.visible:
			continue
		var to := p.body.global_position - motion.pos
		if to.dot(way) > 0.0 and to.length() < 7.0 and absf(to.dot(right)) < JeepMotion.HALF.x + JeepMotion.BESIDE + 0.2:
			p.body.nudge(right * (5.0 if to.dot(right) >= 0.0 else -5.0) + Vector3(0, 4.0, 0))


## True if pet `id` sits in this one or another.
func _rides(id: String) -> bool:
	return id in pet_ids or (fleet != null and fleet.pet_seat(id) != null)


func _look_for_finders() -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(motion.pos) <= FIND_REACH:
			found = true
			_state_changed()
			_tell_all("found")
			return


## Remembers the last dry place, and puts it back there from deep water or from under the world.
func _mind_the_water(delta: float) -> void:
	if motion.pos.y < min_y:
		_rescue()
		return
	if motion.depth >= JeepMotion.TOO_DEEP:
		_wet_for += delta
		if _wet_for >= RESCUE_SECONDS:
			_rescue()
		return
	_wet_for = 0.0
	if _since_look == 0.0 and motion.falling == 0.0 and _is_dry(motion.pos, motion.yaw):
		_dry = {"pos": motion.pos, "yaw": motion.yaw}


func _is_dry(at: Vector3, facing: float) -> bool:
	var g := motion.ground(at, facing)
	return g.ok and g.depth == 0 and absf(float(g.y) - at.y) < 0.6


func _rescue() -> void:
	_wet_for = 0.0
	motion.place(_dry_place(), _dry.yaw)
	_still_sent = false
	_tell_all("rescued")


## The last dry place it stood, or if that is under water now too, the nearest dry one around it.
func _dry_place() -> Vector3:
	var from: Vector3 = _dry.pos
	if _is_dry(from, _dry.yaw):
		return from
	for r in range(2, 62, 3):
		for i in 12:
			var x := from.x + cos(TAU * i / 12.0) * r
			var z := from.z + sin(TAU * i / 12.0) * r
			for up in range(-4, 9):
				var at := Vector3(x, from.y + up, z)
				if _is_dry(at, _dry.yaw):
					return Vector3(x, motion.ground(at, _dry.yaw).y, z)
	return from + Vector3(0, 2, 0)


## HOST. `peer`'s keys. Only the driver's count.
func take_keys(peer: int, throttle: Variant, steer: Variant, brake: Variant) -> void:
	if peer != seats[0] or peer == 0 or not is_mended():
		return
	if not (throttle is float or throttle is int) or not (steer is float or steer is int) or not brake is bool:
		return
	if not is_finite(float(throttle)) or not is_finite(float(steer)):
		return
	_keys = [clampf(float(throttle), -1.0, 1.0), clampf(float(steer), -1.0, 1.0), brake]
	_keys_age = 0.0


## HOST. `peer` pressed E at it (or in it). Returns what happened: "out", "parts", "nothing", "mended",
## "drive", "ride", "full", or "" if it was refused.
func handle_use(peer: int, now_msec: int = -1) -> String:
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	if now - int(_last_use.get(peer, -100000)) < int(1000.0 / USES_PER_SECOND):
		return ""
	_last_use[peer] = now
	if peer in seats:
		get_out(peer)
		return "out"
	if fleet != null and (fleet.is_riding(peer) or fleet.is_afloat(peer)):
		return ""  # (one seat each)
	if not can_reach(peer):
		return ""
	if not is_mended():
		return _mend(peer)
	var seat := seats.find(0)
	if seat < 0:
		_tell(peer, "full")
		return "full"
	seats[seat] = peer
	if seat == 0:
		_keys = [0.0, 0.0, false]
		_keys_age = 0.0
	else:
		_clear_front()
	_let_pets_in(peer)
	_state_changed()
	_tell(peer, "drive" if seat == 0 else "ride")
	return "drive" if seat == 0 else "ride"


## The local player paints it.
func request_paint(id: String) -> void:
	if is_host:
		handle_paint(local_peer, id)
	else:
		_send(1, &"req_jeep_paint", [id])


## HOST. `peer` wants it in paint `id` ("" for its own green). True if it is now.
func handle_paint(peer: int, id: Variant) -> bool:
	if not id is String or (id != "" and JeepPaints.clean(id) == "") or id == paint or not is_mended() or not can_reach(peer):
		return false
	if id != "" and not (has_paint.is_valid() and has_paint.call(peer, id)):
		return false
	paint = id
	_state_changed()
	_tell(peer, "painted")
	return true


## HOST. True if `peer` stands beside it or sits in it.
func can_reach(peer: int) -> bool:
	var body: Node3D = player_for.call(peer) if player_for.is_valid() else null
	return body != null and body.global_position.distance_to(motion.pos + Vector3(0, 0.5, 0)) <= REACH + 1.5


func _mend(peer: int) -> String:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null:
		return ""
	var put := rules.put_in(parts, inv)
	if put.is_empty():
		_tell(peer, "nothing", {"missing": rules.missing(parts)})
		return "nothing"
	found = true
	_state_changed()
	if is_mended():
		_tell_all("mended")
		return "mended"
	_tell(peer, "parts", {"put": put, "missing": rules.missing(parts)})
	return "parts"


## HOST. The pets of `peer` that are near hop in, as far as there is room.
func _let_pets_in(peer: int) -> void:
	for i in PET_SEATS.size():
		if pet_ids[i] == "" and (i != FRONT or seats[1] == 0):
			pet_ids[i] = _pet_for(peer)


## HOST. A player takes the passenger's seat: a pet there moves to the back, or if that is full hops down beside it and waits.
func _clear_front() -> void:
	var id := pet_ids[FRONT]
	pet_ids[FRONT] = ""
	if id == "":
		return
	var back := pet_ids.find("")
	if back < FRONT:
		pet_ids[back] = id
		return
	var p: PetSync.Pet = pets.pet(id) if pets != null else null
	if p != null and p.body != null:
		p.body.global_position = motion.way_out(1.0)  # (not under it: it would never drive off)


## HOST. The next pet that hops in with `peer`: the nearest that is following them and is well, or "".
func _pet_for(peer: int) -> String:
	return follower_near(pets, peer, motion.pos, PET_REACH, _rides) if pets != null else ""


## HOST. The nearest pet within `reach` of `at` that is following `peer` and is well, or "". `rides`: Callable(id) ->
## bool, those that sit in something already (else as PetSync knows). Also for the boats (S7-18).
static func follower_near(pets: PetSync, peer: int, at: Vector3, reach: float, rides: Callable = Callable()) -> String:
	var best := ""
	var best_d := reach
	for p: PetSync.Pet in pets.pets.values():
		if (rides.is_valid() and rides.call(p.id)) or (pets.rides.is_valid() and pets.rides.call(p.id) != null) or p.wild or p.at_home or p.species.saddle > 0.0 or p.body == null or p.brain == null or p.brain.sitting or not p.is_owned() and p != pets.first \
				or p.brain.machine.state != PetStateMachine.State.FOLLOWING or pets.owner_away(p) or pets.leader_peer_of(p) != peer:
			continue
		var d := p.body.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = p.id
	return best


## HOST. `peer` gets out and is told where they stand.
func get_out(peer: int) -> void:
	var seat := seats.find(peer)
	if peer == 0 or seat < 0:
		return
	var at := motion.way_out(-1.0 if seat == 0 else 1.0)
	leave(peer)
	if peer == local_peer and not transport.is_valid():
		receive_out(at)
	else:
		_send(peer, &"jeep_out", [at])


## HOST. `peer`'s seat is free again (they got out, left the game, or woke up in their bed).
func leave(peer: int) -> void:
	var seat := seats.find(peer)
	if peer == 0 or seat < 0:
		return
	seats[seat] = 0
	if seat == 0:
		_keys = [0.0, 0.0, true]
	for i in pet_ids.size():
		if pet_ids[i] != "" and (seats == [0, 0] or _pet_follows(pet_ids[i], peer)):
			pet_ids[i] = ""
	for other in seats:
		if other != 0:
			_let_pets_in(other)  # (there may be room now for one that was waiting)
	_state_changed()


func _pet_follows(id: String, peer: int) -> bool:
	var p: PetSync.Pet = pets.pet(id) if pets != null else null
	return p == null or pets.leader_peer_of(p) == peer


## HOST. True while `peer` rides: their other pets wait for them (PetSync).
func is_riding(peer: int) -> bool:
	return peer != 0 and peer in seats


## Where pet `id` sits (Transform3D) while it rides, or null.
func pet_seat(id: String) -> Variant:
	var i := pet_ids.find(id) if id != "" else -1
	return seat_transform(_pet_place(i)) if i >= 0 else null


## Where the pet in place `i` sits.
func _pet_place(i: int) -> Vector3:
	return PET_ALONE if i != FRONT and pet_ids[1 - i] == "" else PET_SEATS[i]


func _state() -> Array:
	return [parts, found, seats[0], seats[1], pet_ids.duplicate(), paint]


func _state_changed() -> void:
	_send_all(&"jeep_state", _state())
	_refresh()


## HOST. A peer's world is ready.
func handle_request(sender: int) -> void:
	_send(sender, &"jeep_state", _state())
	_send(sender, &"jeep_stands", _pose())


## HOST. Saved as "jeep".
func to_save() -> Dictionary:
	return {"parts": parts.duplicate(), "found": found, "paint": paint, "pos": [motion.pos.x, motion.pos.y, motion.pos.z], "yaw": motion.yaw}


## HOST. Takes to_save()'s data. False (and nothing changes) if it has no usable place.
func load_saved(d: Variant) -> bool:
	if not d is Dictionary:
		return false
	var c: Variant = d.get("pos")
	var y: Variant = d.get("yaw")
	if not (c is Array and (c as Array).size() == 3 and (c as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(v))):
		return false
	if not (y is float or y is int) or not is_finite(float(y)) or float(c[1]) < min_y:
		return false
	parts = rules.clean_parts(d.get("parts"))
	found = d.get("found") == true
	paint = JeepPaints.clean(d.get("paint"))
	motion.place(Vector3(c[0], c[1], c[2]), float(y))
	return true


# --- Every peer -------------------------------------------------------------------------------------

## An empty one this far from the player here is seen to only this often (S22-4).
const IDLE_FAR := 100.0
const IDLE_SECONDS := 0.5
var _idle_left := 0.0


func _process(delta: float) -> void:
	if not known:
		return
	_net_age += delta
	if _is_idle():
		_idle_left -= delta
		if _idle_left > 0.0:
			return
		_idle_left = IDLE_SECONDS
	else:
		_idle_left = 0.0
	var ahead := JeepMotion.forward_of(_net.yaw) * float(_net.speed) * (0.0 if is_host else minf(_net_age, 0.15))
	var k := clampf((20.0 if is_host else 12.0) * delta, 0.0, 1.0)
	var to: Vector3 = _net.pos + ahead
	var turned := 0.0
	if (shown.pos as Vector3).distance_to(to) > 8.0:
		turned = angle_difference(shown.yaw, _net.yaw)
		shown = _net.duplicate()
	else:
		turned = angle_difference(shown.yaw, _net.yaw) * k
		shown.pos = (shown.pos as Vector3).lerp(to, k)
		shown.yaw = wrapf(float(shown.yaw) + turned, -PI, PI)
		for f: String in ["pitch", "roll", "speed"]:
			shown[f] = lerpf(shown[f], _net[f], k)
	if _body != null:
		_body.show_at(shown, delta, seats[0] != 0, float(hour.call()) if hour.is_valid() else 12.0)
	_seat_riders(turned)


## Nobody and nothing is in it, it stands where it is drawn, and the player here is far from it.
func _is_idle() -> bool:
	if (shown.pos as Vector3).distance_squared_to(_net.pos) > 0.01 or absf(float(_net.speed)) > 0.01:
		return false
	for peer: int in seats:
		if peer != 0:
			return false
	for id: String in pet_ids:
		if id != "":
			return false
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	return me != null and me.global_position.distance_squared_to(_net.pos) > IDLE_FAR * IDLE_FAR


## Puts whoever rides in their seat, on every peer. This peer's player turns with it.
func _seat_riders(turned: float) -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null:
		if riding() and me.riding:
			me.rotation.y += turned
		elif riding() and not me.riding:  # they were taken elsewhere (woke in their bed, fell out of the world)
			_ask_leave()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and all[peer] is PlayerController:
			(all[peer] as PlayerController).seated = fleet.is_riding(peer) or fleet.is_afloat(peer) if fleet != null else peer in seats
	for i in 2:
		var b: Variant = all.get(seats[i]) if seats[i] != 0 else null
		if b is Node3D and is_instance_valid(b) and (b != me or me.riding):
			(b as Node3D).global_position = seat_transform(_seat(i)).origin
	for i in pet_ids.size():
		var p: PetSync.Pet = pets.pet(pet_ids[i]) if pet_ids[i] != "" and pets != null else null
		if p != null and p.body != null:
			p.body.ride(seat_transform(_pet_place(i)))


## A place in it (right, up, back from the middle of its underside) as it is drawn now.
func seat_transform(seat: Vector3) -> Transform3D:
	var basis := JeepBody.lean(shown.yaw, shown.pitch, shown.roll)
	return Transform3D(basis, (shown.pos as Vector3) + basis * seat)


func _ask_leave() -> void:
	if is_host:
		leave(local_peer)
	else:
		seats[seats.find(local_peer)] = 0  # (do not ask again every frame)
		_send(1, &"req_jeep_leave", [])


## This peer's player presses E at it, or in it.
func request_use() -> void:
	if is_host:
		handle_use(local_peer)
	else:
		_send(1, &"req_jeep_use", [])


## It, as a spot for the E prompt: {type "jeep", key, mended, missing_text, full}, if the eye looks at it from
## within reach, or {}. `blocked` as in StructureSync.spot_in_view.
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	if not known or riding():
		return {}
	var basis := JeepBody.lean(shown.yaw, 0.0, 0.0)
	var inside := Transform3D(basis, shown.pos).affine_inverse()
	var box := _bounds()
	var hit: Variant = box.intersects_ray(inside * eye, inside.basis * forward)
	if box.has_point(inside * eye):
		hit = inside * eye
	if not hit is Vector3 or (inside * eye).distance_to(hit) > REACH:
		return {}
	var at: Vector3 = Transform3D(basis, shown.pos) * (hit as Vector3)
	if blocked.is_valid() and at.distance_to(eye) > 0.3 and blocked.call(eye, at):
		return {}
	return {"type": _kind(), "key": "jeep", "mended": is_mended(), "missing_text": list_items(rules.missing(parts)), "full": not 0 in seats}


## "4 Logs, 2 Glass" for item -> count.
func list_items(items: Variant) -> String:
	var out := PackedStringArray()
	if items is Dictionary:
		for item: Variant in items:
			if item is String and building.registry.has_item(item):
				out.append("%d %s" % [JsonUtil.int_or(items[item], 0), building.registry.display_name(item)])
	return ", ".join(out)


func receive_state(p_parts: Variant, p_found: Variant, driver: Variant, passenger: Variant, p_pets: Variant, p_paint: Variant) -> void:
	if not (p_found is bool and driver is int and passenger is int and p_pets is Array and (p_pets as Array).size() == PET_SEATS.size() \
			and (p_pets as Array).all(func(id: Variant) -> bool: return id is String)):
		return
	parts = rules.clean_parts(p_parts)
	found = p_found
	seats = [driver, passenger]
	pet_ids.assign(p_pets)
	paint = JeepPaints.clean(p_paint)
	_refresh()


## What follows from a new state, on every peer.
func _refresh() -> void:
	if _body != null:
		_body.show_mended(rules, parts, paint)
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null and riding() and not me.riding:
		me.start_riding(shown.yaw)
	elif me != null and me.riding and _had_me and not riding():
		me.stop_riding(me.global_position)  # (jeep_out says where to stand)
	_had_me = riding()
	changed.emit()


func receive_pose(at: Variant, p_yaw: Variant, p_pitch: Variant, p_roll: Variant, p_speed: Variant) -> void:
	if not at is Vector3 or not (at as Vector3).is_finite():
		return
	for v: Variant in [p_yaw, p_pitch, p_roll, p_speed]:
		if not (v is float or v is int) or not is_finite(float(v)):
			return
	_take_pose(at, float(p_yaw), float(p_pitch), float(p_roll), float(p_speed))


func _take_pose(at: Vector3, p_yaw: float, p_pitch: float, p_roll: float, p_speed: float) -> void:
	_net = {"pos": at, "yaw": p_yaw, "pitch": p_pitch, "roll": p_roll, "speed": p_speed}
	_net_age = 0.0
	if not known:
		known = true
		shown = _net.duplicate()
		if _body != null:
			_body.visible = true


func receive_out(at: Variant) -> void:
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if me != null and at is Vector3 and (at as Vector3).is_finite():
		me.stop_riding(at)


func receive_event(kind: Variant, params: Variant) -> void:
	if not kind is String or _event_key(kind) == "":
		return
	var d: Dictionary = params if params is Dictionary else {}
	message.emit(Strings.t(_event_key(kind), {"put": list_items(d.get("put")), "missing": list_items(d.get("missing"))}))


# --- Messages ---------------------------------------------------------------------------------------

func _tell(peer: int, kind: String, params: Dictionary = {}) -> void:
	if peer == local_peer and not transport.is_valid():
		receive_event(kind, params)
	else:
		_send(peer, &"jeep_event", [kind, params])


func _tell_all(kind: String) -> void:
	receive_event(kind, {})
	_send_all(&"jeep_event", [kind, {}])


@rpc("any_peer", "call_remote", "reliable")
func req_jeep() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_jeep_use() -> void:
	if is_host:
		handle_use(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_jeep_paint(id: Variant) -> void:
	if is_host:
		handle_paint(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func req_jeep_leave() -> void:
	if is_host:
		leave(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "unreliable_ordered")
func req_jeep_drive(throttle: Variant, steer: Variant, brake: Variant) -> void:
	if is_host:
		take_keys(multiplayer.get_remote_sender_id(), throttle, steer, brake)


@rpc("authority", "call_remote", "reliable")
func jeep_state(p_parts: Variant, p_found: Variant, driver: Variant, passenger: Variant, p_pets: Variant, p_paint: Variant) -> void:
	receive_state(p_parts, p_found, driver, passenger, p_pets, p_paint)


@rpc("authority", "call_remote", "unreliable_ordered")
func jeep_pose(at: Variant, p_yaw: Variant, p_pitch: Variant, p_roll: Variant, p_speed: Variant) -> void:
	receive_pose(at, p_yaw, p_pitch, p_roll, p_speed)


@rpc("authority", "call_remote", "reliable")
func jeep_stands(at: Variant, p_yaw: Variant, p_pitch: Variant, p_roll: Variant, p_speed: Variant) -> void:
	receive_pose(at, p_yaw, p_pitch, p_roll, p_speed)


@rpc("authority", "call_remote", "reliable")
func jeep_out(at: Variant) -> void:
	receive_out(at)


@rpc("authority", "call_remote", "reliable")
func jeep_event(kind: Variant, params: Variant) -> void:
	receive_event(kind, params)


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
