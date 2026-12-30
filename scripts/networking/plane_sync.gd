class_name PlaneSync
extends JeepSync
## S20-4: one of Larkfield's planes (docs/AIRFIELD.md): found, mended, shared and saved as a jeep is (JeepSync, with its messages), but it
## flies (PlaneMotion). It is nowhere (`placed` false) until the host knows where the airfield is.

const PLANE_SEATS := [Vector3(0.0, 0.62, -0.35), Vector3(0.0, 0.62, 0.62)]
## The first two behind the seats, the last in the passenger's seat while no player has it.
const PLANE_PETS := [Vector3(-0.2, 0.92, 1.45), Vector3(0.2, 0.92, 1.45), Vector3(0.0, 1.0, 0.6)]
const PLANE_PET_ALONE := Vector3(0.0, 0.92, 1.45)
const PLANE_EVENTS := {"found": "plane.found", "parts": "plane.parts", "nothing": "plane.nothing", "mended": "plane.mended", "full": "plane.full",
	"drive": "plane.drive", "ride": "plane.ride", "rescued": "plane.rescued", "painted": "plane.painted", "land": "plane.land", "locked": "plane.locked"}

## Which of them it is: 0 to 5 (its colour).
var number := 0
## HOST. S23-5: it carries wind sails (SailSync).
var sail := false
## HOST. It has a place in the world.
var placed := false
## HOST. Optional: Callable() -> bool: it stands behind a door that is still shut.
var locked: Callable


func _load_rules() -> JeepRules:
	return PlaneMotion.load_rules(building.registry)


func _make_motion() -> JeepMotion:
	return PlaneMotion.new(rules, building.block_at)


func _make_body() -> JeepBody:
	var b := PlaneBody.new()
	b.number = number
	return b


func _keys_of(me: PlayerController) -> Array:
	return me.fly_keys()


func _seat(i: int) -> Vector3:
	return PLANE_SEATS[i]


func _pet_place(i: int) -> Vector3:
	return PLANE_PET_ALONE if i != FRONT and pet_ids[1 - i] == "" else PLANE_PETS[i]


func _bounds() -> AABB:
	return AABB(Vector3(-1.0, 0.0, -2.2), Vector3(2.0, 2.3, 4.6))


func _kind() -> String:
	return "plane"


func _event_key(kind: String) -> String:
	return PLANE_EVENTS.get(kind, "")


func flight() -> PlaneMotion:
	return motion as PlaneMotion


func setup(p_building: BuildingController, world_seed: int, host_mode: int, saved: Variant = null, index: int = 0, _taken: Array[Vector3] = []) -> void:
	number = index
	is_host = host_mode == 1
	building = p_building
	rules = _load_rules()
	if not is_host:
		return
	min_y = building.edit_log.min_y
	motion = _make_motion()
	flight().wind = func(at: Vector3) -> Vector3: return StormIsles.push(world_seed, at, Lightspire.lit.has(Lightspire.GREAT))
	building.edit_applied.connect(func(_d: Dictionary) -> void: motion.forget())
	if load_saved(saved):
		sail = (saved as Dictionary).get("sail") == true
		_begin()


func body_shown() -> PlaneBody:
	return _body as PlaneBody


## HOST. It stands at `at` from now on, unless it has a place already.
func place_at(at: Vector3, yaw: float) -> void:
	if placed or not is_host:
		return
	motion.place(at, yaw)
	_begin()
	_send_all(&"jeep_state", _state())
	_send_all(&"jeep_stands", _pose())


func _begin() -> void:
	placed = true
	_dry = {"pos": motion.pos, "yaw": motion.yaw}
	_take_pose(motion.pos, motion.yaw, 0.0, 0.0, 0.0)


func tick(delta: float) -> void:
	if not placed:
		return
	var f := flight()
	f.manned = seats[0] != 0
	if not f.manned or _keys_age + delta > INPUT_SECONDS:
		f.climb = 0.0
	super(delta)


func take_keys(peer: int, throttle: Variant, steer: Variant, up: Variant) -> void:
	if not (up is float or up is int) or not is_finite(float(up)):
		return
	super(peer, throttle, steer, false)
	if peer == seats[0] and peer != 0:
		flight().climb = clampf(float(up), -1.0, 1.0)


func handle_use(peer: int, now_msec: int = -1) -> String:
	if not placed:
		return ""
	if peer in seats and flight().in_air:
		_tell(peer, "land")
		return "land"
	if not peer in seats and can_reach(peer) and locked.is_valid() and locked.call():
		_tell(peer, "locked")
		return "locked"
	return super(peer, now_msec)


func handle_request(sender: int) -> void:
	if placed:
		super(sender)


func to_save() -> Dictionary:
	if not placed:
		return {}
	var out := super()
	out.sail = sail
	if flight().in_air:  # (it is found again on the ground)
		out.pos = [_dry.pos.x, _dry.pos.y, _dry.pos.z]
		out.yaw = _dry.yaw
	return out
