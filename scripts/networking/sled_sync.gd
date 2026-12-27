class_name SledSync
extends BoatSync
## S15-4: sleds. A player makes one (data/recipes.json), right-clicks the ground with it in hand to put it down, and E
## sits on it: one steers, one holds on behind, and a pet that follows sits in front. R takes an empty one up. All of it is
## BoatSync's doing, messages too (on this node's own path): the HOST owns the sleds, moves them (SledMotion) and saves
## them ("sleds"), every peer draws them (SledBody). It slides wherever there is snow: on the peaks all year, and
## everywhere after a snowfall in the Christmas season (`snow_lies`).

const SLED := "sled"
const TOLD := {"row": "sled.ride_front", "no_snow": "sled.no_snow", "ride": "sled.ride_back", "full": "sled.full", "no_water": "sled.no_room",
	"too_many": "sled.too_many", "taken": "sled.taken", "bag_full": "boat.bag_full", "in_use": "sled.in_use"}

## HOST. Callable() -> bool: snow lies on what is open to the sky.
var snow_lies: Callable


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


func handle_use(peer: int, id: Variant, now_msec: int = -1) -> String:
	var out := super(peer, id, now_msec)
	if out == "row":
		var b := boat_of(peer)
		_before(b)
		if not (b.motion as SledMotion).on_snow():
			_refuse(peer, "no_snow")
	return out
