class_name SubSync
extends BoatSync
## S24-4: the submarine: four seats under a dome of glass, a place for a pet in its nose, and good air for as long as you like. It is launched,
## boarded and taken up as a rowboat is, and all of that is BoatSync's doing, messages too (on this node's own path): the HOST owns the
## submarines, moves them (SubMotion) and saves them ("subs"), every peer draws them (SubBody). Nothing under the sea can hurt whoever sits in
## one (CombatSync.out_of_it), and nobody can fight from it.
##
##   C -> H   req_dive(throttle, steer, climb)   the driver's keys, 20 a second (unreliable)

const SUB := "submarine"
const TOLD := {"row": "sub.drive", "ride": "sub.ride", "full": "sub.full", "no_water": "sub.no_water", "too_many": "sub.too_many", "taken": "sub.taken",
	"bag_full": "boat.bag_full", "in_use": "boat.in_use"}


func _init() -> void:
	item = SUB
	events = TOLD
	kind = "sub"
	seats_at = [Vector3(-0.48, -0.86, -0.95), Vector3(0.48, -0.86, -0.95), Vector3(-0.48, -0.8, 0.1), Vector3(0.48, -0.8, 0.1)]
	pet_at = Vector3(0, -0.36, -1.72)
	keep_off = SubMotion.KEEP_OFF_SUBS
	box = AABB(Vector3(-1.15, -1.1, -2.4), Vector3(2.3, 2.3, 4.9))


func _new_motion() -> BoatMotion:
	return SubMotion.new(building.block_at)


func _new_body() -> BoatBody:
	return SubBody.new()


func _physics_process(delta: float) -> void:
	var mine := boat_of(local_peer)
	var me: PlayerController = local_player.call() if local_player.is_valid() else null
	if mine != null and mine.seats[0] == local_peer and me != null:
		var keys := me.fly_keys()
		if is_host:
			take_dive(local_peer, keys[0], keys[1], keys[2])
		else:
			_since_keys += delta
			if _since_keys >= 1.0 / HZ:
				_since_keys = 0.0
				_send(1, &"req_dive", keys)
	if is_host:
		tick(delta)


## HOST. The driver's keys.
func take_dive(peer: int, throttle: Variant, steer: Variant, climb: Variant) -> void:
	var b := boat_of(peer)
	if b == null or b.seats[0] != peer or not (_is_number(throttle) and _is_number(steer) and _is_number(climb)):
		return
	take_keys(peer, throttle, steer)
	(b.motion as SubMotion).climb = clampf(float(climb), -1.0, 1.0)


func _move(b: Boat, delta: float) -> bool:
	var m := b.motion as SubMotion
	if b.seats[0] == 0 or b.keys_age > INPUT_SECONDS:
		m.climb = 0.0
	if m.climb != 0.0:
		b.since_look = REST_CHECK  # (it moves, whatever the other keys say)
	return super(b, delta)


## Swimmers near it, at its own height.
func _people(b: Boat) -> Array:
	var out := []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and not is_riding(peer):
			out.append((all[peer] as Node3D).global_position + Vector3(0, 0.8, 0))
	return out


@rpc("any_peer", "call_remote", "unreliable_ordered")
func req_dive(throttle: Variant, steer: Variant, climb: Variant) -> void:
	if is_host:
		take_dive(multiplayer.get_remote_sender_id(), throttle, steer, climb)
