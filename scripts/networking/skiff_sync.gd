class_name SkiffSync
extends BoatSync
## S27-2: sand skiffs: a boat on runners with a sail, for two and a pet. It is set down, boarded and taken up as a sled is, and all of that is BoatSync's
## doing, messages too (on this node's own path): the HOST owns the skiffs, moves them (SkiffMotion) and saves them ("skiffs"), every peer draws them
## (SkiffBody). It runs on sand, on beaches and on snow. The run against the storm in Sandhallow is DuneSync's.

const SKIFF := "sand_skiff"
const TOLD := {"row": "skiff.drive", "ride": "skiff.ride", "full": "skiff.full", "no_water": "skiff.no_room", "too_many": "skiff.too_many", "taken": "skiff.taken",
	"bag_full": "boat.bag_full", "in_use": "boat.in_use", "no_sand": "skiff.no_sand"}

## HOST. Callable() -> bool: snow lies on what is open to the sky.
var snow_lies: Callable


func _init() -> void:
	item = SKIFF
	events = TOLD
	kind = "skiff"
	seats_at = [Vector3(0, 0.02, 0.62), Vector3(0, 0.02, -0.28)]
	pet_at = Vector3(0, 0.4, -1.0)
	keep_off = SledMotion.KEEP_OFF_SLEDS
	box = AABB(Vector3(-0.8, -0.1, -1.6), Vector3(1.6, 1.6, 3.2))


func _new_motion() -> BoatMotion:
	return SkiffMotion.new(building.block_at)


func _new_body() -> BoatBody:
	return SkiffBody.new()


func _before(b: Boat) -> void:
	var m := b.motion as SkiffMotion
	m.ridden = not b.is_empty()
	m.snow_lies = snow_lies.is_valid() and snow_lies.call()


## Whoever is on foot near it.
func _people(_b: Boat) -> Array:
	var out := []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and not is_riding(peer):
			out.append((all[peer] as Node3D).global_position)
	return out


func handle_use(peer: int, id: Variant, now_msec: int = -1) -> String:
	var out := super(peer, id, now_msec)
	if out == "row":
		var b := boat_of(peer)
		_before(b)
		if not (b.motion as SkiffMotion).on_snow():
			_refuse(peer, "no_sand")
	return out


## HOST. Puts one down at `at`, facing `yaw` (the one that is mended). Null: no room.
func bring(at: Vector3, yaw: float) -> Boat:
	var fits := _place_near(_new_motion(), at, yaw)
	if fits.is_empty():
		return null
	var b := _add(fits.pos, fits.yaw)
	_send_state(b)
	return b


## HOST. Moves `b` to `at` with whoever sits in it, standing still.
func put(b: Boat, at: Vector3, yaw: float) -> void:
	b.motion.place(at, yaw)
	b.motion.forget()
	b.keys = [0.0, 0.0]
	b.still_sent = false
	_send_state(b)
