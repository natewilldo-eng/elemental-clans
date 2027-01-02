class_name DeepDoors
extends Node
## S28-3: deep doors (TerrainGenerator.DEEP_DOOR): a hatch that players build and lay into the ground at home. Whoever opens it (right click or E) goes straight
## down to the cavern of Underhaven beneath it, where its other half lies; that one leads up again. The HOST decides, lays the other half the first time, and
## keeps which belong together (saved as `deep_doors`). When one is taken up the other is gone.
##
##   C -> H   req_deep_door(cell)
##   H -> C   deep_door_told(why)

## To be said to the player here: a key of MESSAGES.
signal told(what: String)
## Every peer hears it: a door has been used.
signal used(cell: Vector3i)

const MESSAGES := {"no_cave": "ui.deep_door.no_cave", "blocked": "ui.deep_door.blocked", "too_many": "ui.deep_door.too_many", "resting": "ui.deep_door.resting"}
const MOST := 128
const REACH := 7.0
## The other half is laid within so many blocks of straight below (or above).
const AROUND := 96

var building: BuildingController
var world_seed := 0
var is_host := true
## HOST. Callable(peer) -> Node3D; Callable(peer, at, yaw): out of whatever they sit in, and there.
var player_for: Callable
var move: Callable
## HOST. Callable(peer) -> bool: asleep, dazed, in a fight. Optional.
var busy: Callable
var transport: Callable
## HOST. Cell -> the cell of its other half, both ways round.
var pairs: Dictionary = {}
var _taking := false


func setup(p_building: BuildingController, p_seed: int, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		building.block_changed.connect(_on_block_changed)


func load_saved(saved: Variant) -> void:
	pairs.clear()
	if not saved is Array:
		return
	for e: Variant in saved:
		if e is Array and (e as Array).size() == 6 and (e as Array).all(func(v: Variant) -> bool: return (v is int or v is float) and absf(float(v)) < 1.0e6) and pairs.size() < MOST * 2:
			_tie(Vector3i(int(e[0]), int(e[1]), int(e[2])), Vector3i(int(e[3]), int(e[4]), int(e[5])))


func to_save() -> Array:
	var out := []
	for a: Vector3i in pairs:
		var b: Vector3i = pairs[a]
		if a.y > b.y:
			out.append([a.x, a.y, a.z, b.x, b.y, b.z])
	return out


func _tie(a: Vector3i, b: Vector3i) -> void:
	if a != b and not pairs.has(a) and not pairs.has(b):
		pairs[a] = b
		pairs[b] = a


func request(cell: Vector3i) -> void:
	if is_host:
		handle(1, cell)
	else:
		_send(1, &"req_deep_door", [cell])


## HOST. `peer` opens the door at `cell`. Returns "" or why not.
func handle(peer: int, cell: Variant) -> String:
	if not cell is Vector3i or building.block_at(cell) != TerrainGenerator.DEEP_DOOR:
		return "malformed"
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or (body as Node3D).global_position.distance_to(Vector3(cell as Vector3i) + Vector3.ONE * 0.5) > REACH:
		return "malformed"
	if busy.is_valid() and bool(busy.call(peer)):
		return _say(peer, "resting")
	if not pairs.has(cell):
		if pairs.size() >= MOST * 2:
			return _say(peer, "too_many")
		var spot: Variant = spot_for(cell)
		if spot == null or not bool(building.world_edit(spot, TerrainGenerator.DEEP_DOOR).ok):
			return _say(peer, "no_cave")
		_tie(cell, spot)
	var to: Vector3i = pairs[cell]
	for up: int in [1, 2]:
		if not BlockLibrary.walk_through(building.block_at(to + Vector3i(0, up, 0))):
			return _say(peer, "blocked")
	used.emit(cell)
	move.call(peer, Vector3(to) + Vector3(0.5, 0.3, 0.5), (body as Node3D).global_rotation.y)
	return ""


## HOST. Where the other half of the door at `cell` goes: as near to straight below as there is a dry, level cavern (or above, to open ground); or null.
func spot_for(cell: Vector3i) -> Variant:
	var down := cell.y >= Underhaven.FROM
	if not DeepLands.exists():
		return null
	for far in range(0, AROUND + 1, 6):
		for i in maxi(1, far):
			if i > 24:
				break
			var at := Vector2i((Vector2(cell.x, cell.z) + Vector2.from_angle(TAU * i / mini(maxi(far, 1), 25)) * far).round())
			var y := 0
			if down:
				var h := Underhaven.hollow(world_seed, at.x, at.y)
				y = h.x + 1
				if h.x <= Underhaven.LAKE or h.y < h.x + 8 or Underhaven.lie(world_seed, at.x + 3, at.y).x < h.x - 3 or Underhaven.lie(world_seed, at.x - 3, at.y).x < h.x - 3:
					continue
			else:
				y = TerrainGenerator.height_at(world_seed, at.x, at.y) + 1
				if y <= TerrainGenerator.SEA_LEVEL + 1:
					continue
			if _fits(Vector3i(at.x, y, at.y)):
				return Vector3i(at.x, y, at.y)
	return null


func _fits(c: Vector3i) -> bool:
	var ground := building.block_at(c + Vector3i.DOWN)
	if not BuildingController.is_solid(ground) or ground in [TerrainGenerator.EMBER_FLOW, TerrainGenerator.CRACKED_CRUST] or BlockLibrary.is_leaves(ground):
		return false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for dy in range(1, 3):
				if not BlockLibrary.walk_through(building.block_at(c + Vector3i(dx, dy, dz))) or BlockLibrary.is_water(building.block_at(c + Vector3i(dx, dy, dz))):
					return false
	return building.block_at(c) == TerrainGenerator.AIR or building.block_at(c) in BlockLibrary.PLANTS


func _on_block_changed(cell: Vector3i, _old: int, new: int) -> void:
	if _taking or new == TerrainGenerator.DEEP_DOOR or not pairs.has(cell):
		return
	var other: Vector3i = pairs[cell]
	pairs.erase(cell)
	pairs.erase(other)
	if building.block_at(other) == TerrainGenerator.DEEP_DOOR:
		_taking = true
		building.world_edit(other, TerrainGenerator.AIR)
		_taking = false


func _say(peer: int, why: String) -> String:
	if peer == 1:
		told.emit(why)
	else:
		_send(peer, &"deep_door_told", [why])
	return why


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_deep_door(cell: Variant) -> void:
	if is_host:
		handle(multiplayer.get_remote_sender_id(), cell)


@rpc("authority", "call_remote", "reliable")
func deep_door_told(why: Variant) -> void:
	if why is String and MESSAGES.has(why):
		told.emit(why)
