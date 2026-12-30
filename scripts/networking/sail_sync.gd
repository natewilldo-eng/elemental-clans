class_name SailSync
extends Node
## S23-5: wind sails: cloth from the Storm Isles that never quite hangs still. Right click with one near a rowboat or a mended plane rigs it, and it
## goes faster. The HOST does it (the sail is kept with the boat or the plane: BoatSync.Boat.sail, PlaneSync.sail; taking the boat up gives it
## back) and says which have one; every peer shows it.
##
##   C -> H   req_sails()         a guest who is ready asks which have one
##   C -> H   req_sail(slot)      the sail in that slot, onto the nearest that has none
##   H -> C   sails_now(keys)     "b" and a boat's id, "p" and a plane's number
##   H -> C   sail_told(what)     MESSAGES

signal told(what: String)

const ITEM := "wind_sail"
const REACH := 5.0
const LOOK := 0.3
const MESSAGES := {"rigged": "sail.rigged", "none": "sail.none", "has": "sail.has"}

var building: BuildingController
var boats: BoatSync
var planes: PlaneFleet
var is_host := true
var player_for: Callable
var allow: Callable
var transport: Callable
## Every peer: key -> true.
var rigged: Dictionary = {}

var _since := LOOK


func setup(p_building: BuildingController, p_boats: BoatSync, p_planes: PlaneFleet, host_mode: int) -> void:
	building = p_building
	boats = p_boats
	planes = p_planes
	is_host = host_mode == 1
	if not is_host:
		_send(1, &"req_sails", [])


func request(slot: int) -> void:
	if is_host:
		handle_rig(BuildingController.LOCAL_PLAYER_ID, slot)
	else:
		_send(1, &"req_sail", [slot])


## HOST. Returns what `peer` is told: "rigged", "has", "none", or "" if it was refused.
func handle_rig(peer: int, slot: Variant) -> String:
	var inv: Inventory = building.inventories.get(peer)
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if inv == null or not slot is int or not body is Node3D or str(inv.slot(slot).get("item", "")) != ITEM:
		return ""
	var at := (body as Node3D).global_position
	var best: Object = null
	var least := REACH
	var near_one := false
	for b: BoatSync.Boat in boats.boats.values():
		var d := b.motion.pos.distance_to(at)
		near_one = near_one or (d < REACH and b.sail)
		if d < least and not b.sail:
			least = d
			best = b
	for j in planes.jeeps:
		var p := j as PlaneSync
		if not p.placed or not p.is_mended():
			continue
		var d := p.motion.pos.distance_to(at)
		near_one = near_one or (d < REACH and p.sail)
		if d < least and not p.sail:
			least = d
			best = p
	var what := "rigged" if best != null else "has" if near_one else "none"
	if best != null and inv.take_from(slot, 1) != null:
		best.set(&"sail", true)
		look()
	_tell(peer, what)
	return what


func _tell(peer: int, what: String) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		told.emit(what)
	else:
		_send(peer, &"sail_told", [what])


## HOST. Which have one now, and how fast that makes them; the guests hear when it changes.
func look() -> void:
	var now := {}
	for b: BoatSync.Boat in boats.boats.values():
		b.motion.boost = BoatMotion.SAILS if b.sail else 1.0
		if b.sail:
			now["b%d" % b.id] = true
	for j in planes.jeeps:
		var p := j as PlaneSync
		if p.flight() != null:
			p.flight().boost = PlaneMotion.SAILS if p.sail else 1.0
		if p.sail:
			now["p%d" % p.number] = true
	if now != rigged:
		rigged = now
		for id: int in _guests():
			_send(id, &"sails_now", [rigged.keys()])


func receive(keys: Variant) -> void:
	rigged.clear()
	for k: Variant in (keys if keys is Array else []):
		if k is String and (k as String).length() < 12:
			rigged[k] = true


func _process(delta: float) -> void:
	_since += delta
	if _since < LOOK or boats == null:
		return
	_since = 0.0
	if is_host:
		look()
	for b: BoatSync.Boat in boats.boats.values():
		if b.body != null:
			b.body.set_sail(rigged.has("b%d" % b.id))
	for j in planes.jeeps:
		var p := j as PlaneSync
		if p.body_shown() != null:
			p.body_shown().set_sail(rigged.has("p%d" % p.number))


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_sails() -> void:
	if is_host:
		_send(multiplayer.get_remote_sender_id(), &"sails_now", [rigged.keys()])


@rpc("any_peer", "call_remote", "reliable")
func req_sail(slot: Variant) -> void:
	if is_host:
		var sender := multiplayer.get_remote_sender_id()
		if not allow.is_valid() or allow.call(sender):
			handle_rig(sender, slot)


@rpc("authority", "call_remote", "reliable")
func sails_now(keys: Variant) -> void:
	receive(keys)


@rpc("authority", "call_remote", "reliable")
func sail_told(what: Variant) -> void:
	if what is String and MESSAGES.has(what):
		told.emit(what)


func _guests() -> Array:
	return building.inventories.keys().filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		callv(&"rpc_id", [peer, method] + args)
