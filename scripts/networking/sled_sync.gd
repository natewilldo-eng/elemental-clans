class_name SledSync
extends BoatSync
## S15-4: sleds. A player makes one (data/recipes.json), right-clicks the ground with it in hand to put it down, and E
## sits on it: one steers, one holds on behind, and a pet that follows sits in front. R takes an empty one up. All of it is
## BoatSync's doing, messages too (on this node's own path): the HOST owns the sleds, moves them (SledMotion) and saves
## them ("sleds"), every peer draws them (SledBody). It slides wherever there is snow: on the peaks all year, and
## everywhere after a snowfall in the Christmas season (`snow_lies`).

##
## S18-3: sleds make a train: right click on one hooks it behind the sled next to it (again: unhooks it). The front one is
## steered, and each of the others goes exactly where the one before it went, a rope's length behind.
##
##   C -> H   req_hook(id)              hook it behind the one next to it, or unhook it
##   H -> C   sled_hooked(id, behind)   at each change and to late joiners; behind 0: to none

const SLED := "sled"
## From the middle of one sled to the middle of the next, and how near two must stand to be hooked together.
const ROPE := 2.35
const HOOK_REACH := 4.5
const MOST_IN_A_TRAIN := 6
const TRAIL_STEP := 0.12
const TOLD := {"row": "sled.ride_front", "no_snow": "sled.no_snow", "ride": "sled.ride_back", "full": "sled.full", "no_water": "sled.no_room",
	"too_many": "sled.too_many", "taken": "sled.taken", "bag_full": "boat.bag_full", "in_use": "sled.in_use",
	"hooked": "sled.hooked", "unhooked": "sled.unhooked", "alone": "sled.alone", "long": "sled.long", "follow": "sled.follow"}

## HOST. Callable() -> bool: snow lies on what is open to the sky.
var snow_lies: Callable
var _ropes: Dictionary = {}  # id -> the rope to the one before it


func _init() -> void:
	item = SLED
	events = TOLD
	kind = "sled"
	seats_at = [Vector3(0, -0.04, 0.0), Vector3(0, -0.04, 0.58)]
	pet_at = Vector3(0, 0.3, -0.52)
	keep_off = SledMotion.KEEP_OFF_SLEDS


func _new_motion() -> BoatMotion:
	return SledMotion.new(building.block_at)


func _new_body() -> BoatBody:
	return SledBody.new()


func _before(b: Boat) -> void:
	var m := b.motion as SledMotion
	m.ridden = b.seats != [0, 0]
	m.snow_lies = snow_lies.is_valid() and snow_lies.call()


## Whoever is on foot near it.
func _people(_b: Boat) -> Array:
	var out := []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and not is_riding(peer):
			out.append((all[peer] as Node3D).global_position)
	return out


## HOST. One behind another is pulled along; the front one leaves a trail for them.
func _move(b: Boat, delta: float) -> bool:
	var lead: Boat = boats.get(b.behind)
	if lead == null:
		if b.behind != 0:
			_unhook(b)
		var pulls := _next_after(b) != null
		if pulls and b.motion.speed <= 0.05:
			b.keys[0] = maxf(b.keys[0], 0.0)  # (no pushing a train backwards)
		var moving := super(b, delta)
		if pulls:
			_leave_trail(b)
		return moving
	var m := b.motion
	var far := lead.trail.size()
	var was := m.pos
	b.rope = maxf(ROPE, b.rope - absf(lead.motion.speed) * delta * 0.5)  # (tightens as they get going)
	if far > 1:
		var to := along(lead.trail, b.rope)
		if not to.is_empty():
			m.pos = to[0]
			var way: Vector3 = to[1]
			if Vector2(way.x, way.z).length() > 0.01:
				m.yaw = lerp_angle(m.yaw, atan2(-way.x, -way.z), clampf(12.0 * delta, 0.0, 1.0))
	m.speed = lead.motion.speed if m.pos.distance_to(was) > 0.0005 else 0.0
	if _next_after(b) != null:
		_leave_trail(b)
	return m.speed != 0.0


## HOST. `b` notes where it is, for the one behind it.
func _leave_trail(b: Boat) -> void:
	if b.trail.is_empty() or b.trail[-1].distance_to(b.motion.pos) >= TRAIL_STEP:
		if b.trail.size() > 1 and (b.motion.pos - b.trail[-1]).dot(b.trail[-1] - b.trail[-2]) < 0.0:
			return  # (it slipped back a little: the rope hangs loose)
		b.trail.append(b.motion.pos)
		if b.trail.size() > 160:
			b.trail = b.trail.slice(-90)


## The point `back` blocks before the end of `trail`, and which way it goes there: [pos, way], or [] if it is not that long.
static func along(trail: Array[Vector3], back: float) -> Array:
	var left := back
	for i in range(trail.size() - 1, 0, -1):
		var piece := trail[i] - trail[i - 1]
		var long := piece.length()
		if long >= left and long > 0.0:
			return [trail[i] - piece * (left / long), piece]
		left -= long
	return []


func _next_after(b: Boat) -> Boat:
	for other: Boat in boats.values():
		if other.behind == b.id:
			return other
	return null


## Every sled of the train `b` is in, the front one first.
func train_of(b: Boat) -> Array[Boat]:
	var front := b
	for i in MAX_BOATS:
		if not boats.has(front.behind):
			break
		front = boats[front.behind]
	var out: Array[Boat] = [front]
	for i in MAX_BOATS:
		var next := _next_after(out[-1])
		if next == null or next in out:
			break
		out.append(next)
	return out


func _others(me: Boat) -> Array:
	var train := train_of(me)
	if train.size() == 1:
		return super(me)
	return boats.values().filter(func(b: Boat) -> bool: return not b in train).map(func(b: Boat) -> Vector3: return b.motion.pos)


## The sled `b` could be hooked behind: the nearest that has none behind it and is not in its train. Every peer.
func _hook_for(b: Boat) -> Boat:
	var best: Boat = null
	var train := train_of(b)
	for other: Boat in boats.values():
		if not other in train and _next_after(other) == null and (other.shown.pos as Vector3).distance_to(b.shown.pos) <= HOOK_REACH \
				and (best == null or (other.shown.pos as Vector3).distance_to(b.shown.pos) < (best.shown.pos as Vector3).distance_to(b.shown.pos)):
			best = other
	return best


## The local player right-clicks the sled last looked at.
func request_hook() -> void:
	if is_host:
		handle_hook(local_peer, _aimed)
	else:
		_send(1, &"req_hook", [_aimed])


## HOST. Returns "hooked", "unhooked", or why not.
func handle_hook(peer: int, id: Variant, now_msec: int = -1) -> String:
	var b: Boat = boats.get(id) if id is int else null
	if b == null or is_riding(peer) or not _near(peer, b.motion.pos, REACH + 1.5):
		return "too_far"
	if _too_fast(peer, now_msec):
		return "too_fast"
	if b.behind != 0:
		_unhook(b)
		return _refuse(peer, "unhooked")
	var lead := _hook_for(b)
	if lead == null:
		return _refuse(peer, "alone")
	if train_of(lead).size() + train_of(b).size() > MOST_IN_A_TRAIN:
		return _refuse(peer, "long")
	_hook(b, lead)
	return _refuse(peer, "hooked")


func _hook(b: Boat, lead: Boat) -> void:
	b.behind = lead.id
	b.rope = maxf(ROPE, b.motion.pos.distance_to(lead.motion.pos))
	lead.trail = [b.motion.pos, lead.motion.pos]
	_send_all(&"sled_hooked", [b.id, lead.id])


func _unhook(b: Boat) -> void:
	b.behind = 0
	b.motion.speed = 0.0
	b.motion.forget()
	_send_all(&"sled_hooked", [b.id, 0])


func receive_gone(id: Variant) -> void:
	super(id)
	for b: Boat in boats.values():
		if id is int and b.behind == id:
			b.behind = 0


func handle_request(sender: int) -> void:
	super(sender)
	for b: Boat in boats.values():
		if b.behind != 0:
			_send(sender, &"sled_hooked", [b.id, b.behind])


func receive_hooked(id: Variant, behind: Variant) -> void:
	if id is int and behind is int and boats.has(id) and (behind == 0 or boats.has(behind)) and id != behind:
		(boats[id] as Boat).behind = behind


## Adds what a right click would do: "hook" (there is one to hook it to), "loose" (unhook it) or "".
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var spot := super(eye, forward, blocked)
	if not spot.is_empty():
		var b: Boat = boats[_aimed]
		spot["hook"] = "loose" if b.behind != 0 else ("hook" if _hook_for(b) != null else "")
	return spot


func _process(delta: float) -> void:
	super(delta)
	for id: int in _ropes.keys():
		if not boats.has(id) or (boats[id] as Boat).behind == 0:
			(_ropes[id] as Node).queue_free()
			_ropes.erase(id)
	for b: Boat in boats.values():
		var lead: Boat = boats.get(b.behind)
		if lead == null:
			continue
		if not _ropes.has(b.id):
			var m := MeshInstance3D.new()
			m.mesh = PetShape.mesh([PetShape.box(Vector3(0.045, 0.045, 1.0), Vector3.ZERO, Color("#c9a56a"))])
			m.material_override = PetAnimator._material()
			m.top_level = true
			add_child(m)
			_ropes[b.id] = m
		var from := seat_transform(lead, Vector3(0, 0.2, 0.9)).origin
		var to := seat_transform(b, Vector3(0, 0.3, -1.0)).origin
		var way := to - from
		if way.length() > 0.05:
			(_ropes[b.id] as Node3D).global_transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.RIGHT) * Basis.from_scale(Vector3(1, 1, way.length())), (from + to) * 0.5)


func to_save() -> Array:
	var ids := boats.keys()
	var out := super()
	for i in out.size():
		out[i]["behind"] = ids.find((boats[ids[i]] as Boat).behind)
	return out


func load_saved(saved: Variant) -> void:
	super(saved)
	var ids := boats.keys()
	if not saved is Array or ids.size() != (saved as Array).size():
		return
	for i in ids.size():
		var behind: Variant = saved[i].get("behind", -1)
		if _is_number(behind) and int(behind) >= 0 and int(behind) < ids.size() and int(behind) != i:
			var b: Boat = boats[ids[i]]
			var lead: Boat = boats[ids[int(behind)]]
			if _next_after(lead) == null and not lead in train_of(b) and b.motion.pos.distance_to(lead.motion.pos) <= HOOK_REACH + 1.0:
				_hook(b, lead)


@rpc("any_peer", "call_remote", "reliable")
func req_hook(id: Variant) -> void:
	if is_host:
		handle_hook(multiplayer.get_remote_sender_id(), id)


@rpc("authority", "call_remote", "reliable")
func sled_hooked(id: Variant, behind: Variant) -> void:
	receive_hooked(id, behind)


func handle_use(peer: int, id: Variant, now_msec: int = -1) -> String:
	var out := super(peer, id, now_msec)
	if out == "row" and boat_of(peer).behind != 0:
		_refuse(peer, "follow")
	elif out == "row":
		var b := boat_of(peer)
		_before(b)
		if not (b.motion as SledMotion).on_snow():
			_refuse(peer, "no_snow")
	return out
