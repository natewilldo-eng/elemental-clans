class_name WindTowers
extends Node3D
## S23-5: small wind towers that players put up (BlockLibrary.WIND_TOWER). Each decides the weather round it: right click goes on to the next of
## KINDS. The HOST keeps what each is set to (saved as `wind_towers`); every peer has that weather where it stands (DayNight.local_weather), and
## sees the little sails turn.
##
##   C -> H   req_wind_towers()              a guest who is ready asks for all of them
##   C -> H   req_wind_turn(cell)            the next weather, please
##   H -> C   wind_towers_now([[cell, kind], ...])
##   H -> C   wind_tower_now(cell, kind)     at each change
##   H -> C   wind_tower_refused(why)

signal refused(why: String)
## Every peer: the tower at `cell` was set to `kind` by somebody.
signal turned(cell: Vector3i, kind: String)

## "": as it comes.
static var KINDS: Array[String] = ["", Weather.CLEAR, Weather.RAIN, Weather.FOG]
const REACH := 6.5
## How far round it the weather goes (over the ground).
const AROUND := 72.0
const MOST := 64
const DRAWN := 70.0
const ERRORS := {"too_far": "windtower.too_far", "gone": "windtower.gone", "too_many": "windtower.too_many"}

var building: BuildingController
var is_host := true
var player_for: Callable
## Optional: Callable(peer) -> bool: may they ask for something again already?
var allow: Callable
var transport: Callable
## Every peer. Cell -> what it is set to (only those that are set to something).
var kinds: Dictionary = {}
## Every peer. Every tower: cell -> true.
var cells: Dictionary = {}

var _sails: Dictionary = {}
var _since := 0.0


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.WIND_TOWER:
				cells[pos] = true
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if new == BlockLibrary.WIND_TOWER:
			cells[cell] = true
		else:
			cells.erase(cell)
			kinds.erase(cell))
	if is_host:
		for one: Variant in (saved if saved is Array else []):
			if one is Array and (one as Array).size() == 4 and one[3] is String and one[3] in KINDS and (one as Array).slice(0, 3).all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(float(v))):
				var c := Vector3i(int(one[0]), int(one[1]), int(one[2]))
				if building.block_at(c) == BlockLibrary.WIND_TOWER:
					_take(c, one[3])
	else:
		_send(1, &"req_wind_towers", [])


func to_save() -> Array:
	return kinds.keys().map(func(c: Vector3i) -> Array: return [c.x, c.y, c.z, kinds[c]])


## The weather a tower makes at `at`: one of KINDS ("": none does).
func weather_at(at: Vector3) -> String:
	var best := ""
	var least := AROUND
	for c: Vector3i in kinds:
		var d := Vector2(c.x + 0.5 - at.x, c.z + 0.5 - at.z).length()
		if d < least:
			least = d
			best = kinds[c]
	return best


func request_turn(cell: Vector3i) -> void:
	if is_host:
		handle_turn(BuildingController.LOCAL_PLAYER_ID, cell)
	else:
		_send(1, &"req_wind_turn", [cell])


## HOST. Returns "" or why not.
func handle_turn(peer: int, cell: Variant) -> String:
	if not cell is Vector3i:
		return "malformed"
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	var why := ""
	if not body is Node3D or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > REACH:
		why = "too_far"
	elif building.block_at(cell) != BlockLibrary.WIND_TOWER:
		why = "gone"
	elif not kinds.has(cell) and kinds.size() >= MOST:
		why = "too_many"
	if why != "":
		if peer == BuildingController.LOCAL_PLAYER_ID:
			refused.emit(why)
		else:
			_send(peer, &"wind_tower_refused", [why])
		return why
	var next := KINDS[(KINDS.find(str(kinds.get(cell, ""))) + 1) % KINDS.size()]
	_take(cell, next)
	turned.emit(cell, next)
	for id: int in _guests():
		_send(id, &"wind_tower_now", [cell, next])
	return ""


func _take(cell: Vector3i, kind: String) -> void:
	if kind == "":
		kinds.erase(cell)
	else:
		kinds[cell] = kind


func receive_all(list: Variant) -> void:
	kinds.clear()
	for one: Variant in (list if list is Array else []):
		if one is Array and (one as Array).size() == 2 and one[0] is Vector3i and one[1] is String and one[1] in KINDS:
			_take(one[0], one[1])


# --- What one sees ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	var cam := get_viewport().get_camera_3d()
	if cam != null and _since > 0.4:
		_since = 0.0
		for c: Vector3i in _sails.keys():
			if not cells.has(c) or Vector3(c).distance_to(cam.global_position) > DRAWN + 8.0:
				(_sails[c] as Node).queue_free()
				_sails.erase(c)
		for c: Vector3i in cells:
			if not _sails.has(c) and Vector3(c).distance_to(cam.global_position) < DRAWN:
				var s := make_sails()
				s.position = Vector3(c) + Vector3(0.5, 0.8, 0.5 + 0.34)
				add_child(s)
				_sails[c] = s
	for c: Vector3i in _sails:
		(_sails[c] as Node3D).rotation.z -= delta * (2.6 if kinds.has(c) else 0.5)


## Four little sails on a hub, before the tower's head.
static func make_sails() -> MeshInstance3D:
	var parts: Array = [PetShape.box(Vector3(0.14, 0.14, 0.12), Vector3.ZERO, StormTowersView.IRON)]
	for k in 4:
		var turn := Vector3(0, 0, TAU * k / 4.0)
		var b := Basis.from_euler(turn)
		parts.append(PetShape.box(Vector3(0.04, 0.56, 0.04), b * Vector3(0, 0.28, 0), StormTowersView.WOOD, turn))
		parts.append(PetShape.box(Vector3(0.15, 0.4, 0.02), b * Vector3(0.085, 0.34, 0.01), StormTowersView.CLOTH, turn))
	return StormTowersView._part(parts)


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_wind_towers() -> void:
	if is_host:
		_send(multiplayer.get_remote_sender_id(), &"wind_towers_now", [kinds.keys().map(func(c: Vector3i) -> Array: return [c, kinds[c]])])


@rpc("any_peer", "call_remote", "reliable")
func req_wind_turn(cell: Variant) -> void:
	if is_host:
		var sender := multiplayer.get_remote_sender_id()
		if not allow.is_valid() or allow.call(sender):
			handle_turn(sender, cell)


@rpc("authority", "call_remote", "reliable")
func wind_towers_now(list: Variant) -> void:
	receive_all(list)


@rpc("authority", "call_remote", "reliable")
func wind_tower_now(cell: Variant, kind: Variant) -> void:
	if cell is Vector3i and kind is String and kind in KINDS:
		_take(cell, kind)
		turned.emit(cell, kind)


@rpc("authority", "call_remote", "reliable")
func wind_tower_refused(why: Variant) -> void:
	if why is String and ERRORS.has(why):
		refused.emit(why)


func _guests() -> Array:
	return building.inventories.keys().filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		callv(&"rpc_id", [peer, method] + args)
