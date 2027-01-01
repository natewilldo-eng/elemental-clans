class_name JeepFleet
extends Node
## S5-24: every jeep of the world (JeepSync, one each), so that several players can drive at the same time.
## Each is found, mended, driven and kept on its own; this node only answers for all of them, and lets each know
## of the others: nobody sits in two, and none drives into another.

const COUNT := 4

## On this peer: something to show the player (from any of them).
signal message(text: String)

var jeeps: Array[JeepSync] = []
## The boats (S7-18), or null: nobody sits in both.
var boats: BoatSync
## The sleds (S15-4), or null.
var sleds: SledSync
## The submarines (S24-4), or null.
var subs: SubSync
## The sand skiffs (S27-2), or null.
var skiffs: SkiffSync
## The planes (S20-4) for the jeeps, and the jeeps for the planes: nobody sits in both. Or null.
var others: JeepFleet
## The Christmas sleigh (S8-7), or null: the same.
var sleigh: SleighRide
var _aimed: JeepSync


## `saved`: to_save()'s list (or null). Those not in it stand where they were abandoned.
func setup(building: BuildingController, world_seed: int, host_mode: int, saved: Variant = null) -> void:
	var taken: Array[Vector3] = []
	for i in _count():
		var j := _make()
		j.name = _name_of(i)  # same path on every peer: their RPCs depend on it
		j.fleet = self
		j.setup(building, world_seed, host_mode, saved[i] if saved is Array and i < (saved as Array).size() else null, i, taken + _saved_after(saved, i))
		if j.is_host:
			taken.append(j.motion.pos)
		j.message.connect(message.emit)
		jeeps.append(j)
		add_child(j)


func _count() -> int:
	return COUNT


func _make() -> JeepSync:
	return JeepSync.new()


func _name_of(i: int) -> String:
	return "Jeep%d" % i


## Where the jeeps after number `i` stand in the save (they are not set up yet).
static func _saved_after(saved: Variant, i: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if saved is Array:
		for d: Variant in (saved as Array).slice(i + 1):
			var c: Variant = d.get("pos") if d is Dictionary else null
			if c is Array and (c as Array).size() == 3 and (c as Array).all(func(v: Variant) -> bool: return v is float or v is int):
				out.append(Vector3(c[0], c[1], c[2]))
	return out


## Gives every jeep the same `value` for `property` (what they need of the world: bodies, pets ...).
func give(property: StringName, value: Variant) -> void:
	for j in jeeps:
		j.set(property, value)


## The one this peer's player sits in, or null.
func mine() -> JeepSync:
	for j in jeeps:
		if j.riding():
			return j
	return null


func riding() -> bool:
	return mine() != null


func driving() -> bool:
	return riding() and mine().driving()


## True while `peer` rides in any of them.
func is_riding(peer: int) -> bool:
	return jeeps.any(func(j: JeepSync) -> bool: return j.is_riding(peer))


## True while `peer` sits in a boat (S7-18), on a sled (S15-4), in the sleigh (S8-7) or in a plane (S20-4).
func is_afloat(peer: int) -> bool:
	return (others != null and others.is_riding(peer)) or (boats != null and boats.is_riding(peer)) or (sleds != null and sleds.is_riding(peer)) or (subs != null and subs.is_riding(peer)) or (skiffs != null and skiffs.is_riding(peer)) or (sleigh != null and sleigh.is_riding(peer))


## Where pet `id` sits (Transform3D) if it rides in one of them, or null.
func pet_seat(id: String) -> Variant:
	for j in jeeps:
		var seat: Variant = j.pet_seat(id)
		if seat != null:
			return seat
	return null


## HOST. The corners and middles of all but `me`: what it must not drive into.
func others_than(me: JeepSync) -> Array:
	var out: Array = []
	for j in jeeps:
		if j == me or j.motion.pos.distance_to(me.motion.pos) > 40.0:
			continue
		var f := JeepMotion.forward_of(j.motion.yaw) * JeepMotion.HALF.y
		var r := JeepMotion.right_of(j.motion.yaw) * JeepMotion.HALF.x
		for at: Vector3 in [Vector3.ZERO, f, -f, r, -r, f + r, f - r, r - f, -r - f]:
			out.append(j.motion.pos + at)
	return out


## The nearest one the eye looks at, as JeepSync.spot_in_view, or {}.
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := INF
	for j in jeeps:
		var spot := j.spot_in_view(eye, forward, blocked)
		var d := eye.distance_to(j.shown.pos)
		if not spot.is_empty() and d < best_d:
			best = spot
			best_d = d
			_aimed = j
	return best


## This peer's player presses E: gets out, or uses the one last looked at.
func request_use() -> void:
	var j := mine() if riding() else _aimed
	if j != null:
		j.request_use()


## Where those found so far are (Vector3 each), but for the one this player sits in: for the compass.
func found_places() -> Array:
	var out: Array = []
	for j in jeeps:
		if j.found and j.known and not j.riding():
			out.append(j.shown.pos)
	return out


## The one nearest to `at`, for /jeep.
func nearest(at: Vector3) -> JeepSync:
	var best := jeeps[0]
	for j in jeeps:
		if at.distance_to(j.shown.pos) < at.distance_to(best.shown.pos):
			best = j
	return best


## The mended jeep `at` is beside (for painting), the nearest if there are several, or null.
func paintable(at: Vector3) -> JeepSync:
	var best: JeepSync = null
	var best_d := JeepSync.REACH
	for j in jeeps:
		var d := at.distance_to(j.shown.pos)
		if j.known and j.is_mended() and d <= best_d:
			best = j
			best_d = d
	return best


## HOST. Saved as "jeeps".
func to_save() -> Array:
	return jeeps.map(func(j: JeepSync) -> Dictionary: return j.to_save())
