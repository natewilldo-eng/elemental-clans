class_name WaystoneSync
extends Node3D
## S7-13: waystones (BlockLibrary.WAYSTONE): marker stones that players put where they like, give a name, and tie their
## compass to. The HOST keeps the names (anybody may name any waystone, in kind words) and which stones each player's
## compass is tied to (by player ID); both are saved as "waystones". Breaking a stone lets every compass go of it.
##
##   C -> H   req_waystones()               a guest who is ready asks for the names and their own ties
##   C -> H   req_waystone_name(cell, text) call the waystone there `text` ("": no name)
##   C -> H   req_waystone_tie(cell, on)    tie my compass to it, or let it go (letting go works from anywhere)
##   H -> C   waystones_now([[cell, name], ...])  every waystone with a name
##   H -> C   waystone_now(cell, name)      one waystone's name, at each change
##   H -> C   waystone_ties([cell, ...])    this player's own ties
##   H -> C   waystone_refused(why)         ERRORS

signal refused(why: String)
## Every peer: a name, or this player's ties, changed.
signal changed

const MAX_LENGTH := 24
const MAX_NAMED := 512
## Stones one compass can be tied to (more would crowd the bar).
const MAX_TIES := 5
const MAX_PLAYERS_SAVED := 256
## From the eyes to the middle of the stone.
const REACH := 6.5
## Names float over stones this near the camera (blocks).
const SHOWN_WITHIN := 14.0
const LOOK_SECONDS := 0.4
const ERRORS := {"not_kind": "waystone.not_kind", "too_far": "waystone.too_far", "gone": "waystone.gone",
	"too_many": "waystone.too_many", "too_many_ties": "waystone.too_many_ties"}

var building: BuildingController
var is_host := true
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> String: their player ID.
var id_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Every peer. Cell -> the name of the waystone there (only those that have one).
var names: Dictionary = {}
## Every peer. The waystones this player's compass is tied to, the oldest tie first.
var mine: Array[Vector3i] = []
## HOST. Player ID -> Array[Vector3i].
var ties: Dictionary = {}

var _labels: Dictionary = {}  # cell -> Label3D
var _since := LOOK_SECONDS


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	building.block_changed.connect(_on_block_changed)
	if is_host:
		load_saved(saved)
	else:
		_send(1, &"req_waystones", [])


## What to call the waystone at `cell`.
func title_of(cell: Vector3i) -> String:
	return names.get(cell, Strings.t("compass.waystone"))


func request_name(cell: Vector3i, text: String) -> void:
	if is_host:
		handle_name(BuildingController.LOCAL_PLAYER_ID, cell, text)
	else:
		_send(1, &"req_waystone_name", [cell, text])


func request_tie(cell: Vector3i, on: bool) -> void:
	if is_host:
		handle_tie(BuildingController.LOCAL_PLAYER_ID, cell, on)
	else:
		_send(1, &"req_waystone_tie", [cell, on])


# --- Host -------------------------------------------------------------------------------------------

## HOST. Returns "" or why not (ERRORS, "malformed").
func handle_name(peer: int, cell: Variant, text: Variant) -> String:
	if not cell is Vector3i or not text is String:
		return "malformed"
	var clean := SignSync.tidy(text).left(MAX_LENGTH).strip_edges()
	var why := _why_not_here(peer, cell)
	if why == "" and PetNames.is_unkind(clean):
		why = "not_kind"
	elif why == "" and clean != "" and not names.has(cell) and names.size() >= MAX_NAMED:
		why = "too_many"
	if why != "":
		return _refuse(peer, why)
	_put(cell, clean)
	for other: int in _guests():
		_send(other, &"waystone_now", [cell, clean])
	return ""


## HOST. Returns "" or why not (ERRORS, "malformed").
func handle_tie(peer: int, cell: Variant, on: Variant) -> String:
	var pid := _id_of(peer)
	if not cell is Vector3i or not on is bool or pid == "":
		return "malformed"
	var have: Array[Vector3i] = []
	have.assign(ties.get(pid, []))
	if have.has(cell) == on:
		return ""
	if on:
		var why := _why_not_here(peer, cell)
		if why == "" and have.size() >= MAX_TIES:
			why = "too_many_ties"
		elif why == "" and not ties.has(pid) and ties.size() >= MAX_PLAYERS_SAVED:
			why = "too_many"
		if why != "":
			return _refuse(peer, why)
		have.append(cell)
	else:
		have.erase(cell)
	ties[pid] = have
	if have.is_empty():
		ties.erase(pid)
	_tell_ties(peer)
	return ""


func _why_not_here(peer: int, cell: Vector3i) -> String:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) \
			or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH:
		return "too_far"
	return "" if building.block_at(cell) == BlockLibrary.WAYSTONE else "gone"


func _refuse(peer: int, why: String) -> String:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		refused.emit(why)
	else:
		_send(peer, &"waystone_refused", [why])
	return why


## HOST. Tells the player at `peer` which stones their compass is tied to.
func _tell_ties(peer: int) -> void:
	var list: Array = (ties.get(_id_of(peer), []) as Array).duplicate()
	if peer == BuildingController.LOCAL_PLAYER_ID:
		receive_ties(list)
	else:
		_send(peer, &"waystone_ties", [list])


func _on_block_changed(cell: Vector3i, _old: int, new: int) -> void:
	if new == BlockLibrary.WAYSTONE:
		return
	if names.has(cell):
		_put(cell, "")
	if not is_host:
		return  # (the host says which ties are left)
	for pid: String in ties.keys():
		var have: Array = ties[pid]
		if not have.has(cell):
			continue
		have.erase(cell)
		if have.is_empty():
			ties.erase(pid)
		for peer: int in _guests() + [BuildingController.LOCAL_PLAYER_ID]:
			if _id_of(peer) == pid:
				_tell_ties(peer)


func _guests() -> Array:
	return building.inventories.keys().filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _id_of(peer: int) -> String:
	return str(id_for.call(peer)) if id_for.is_valid() else ""


# --- Every peer -------------------------------------------------------------------------------------

func _put(cell: Vector3i, text: String) -> void:
	if text == "":
		names.erase(cell)
	else:
		names[cell] = text
	if _labels.has(cell):
		_labels[cell].queue_free()
		_labels.erase(cell)
	_since = LOOK_SECONDS
	changed.emit()


func _process(delta: float) -> void:
	_since += delta
	if _since < LOOK_SECONDS or building == null:
		return
	_since = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for cell: Vector3i in names:
		var near := cam.global_position.distance_to(Vector3(cell)) < SHOWN_WITHIN
		if near and not _labels.has(cell):
			_labels[cell] = _make_label(cell)
		elif not near and _labels.has(cell):
			_labels[cell].queue_free()
			_labels.erase(cell)


func _make_label(cell: Vector3i) -> Label3D:
	var l := Label3D.new()
	l.text = names[cell]
	l.font_size = 48
	l.pixel_size = 0.0034
	l.outline_size = 14
	l.modulate = Color(0.82, 0.95, 1.0)
	l.outline_modulate = Color(0.05, 0.08, 0.14, 0.8)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(l)
	l.global_position = Vector3(cell) + Vector3(0.5, 1.3, 0.5)
	return l


func receive_all(list: Variant) -> void:
	if not list is Array:
		return
	for e: Variant in (list as Array).slice(0, MAX_NAMED):
		if e is Array and (e as Array).size() == 2:
			receive_one(e[0], e[1])


func receive_one(cell: Variant, text: Variant) -> void:
	if cell is Vector3i and text is String and (names.has(cell) or names.size() < MAX_NAMED):
		_put(cell, SignSync.tidy(text).left(MAX_LENGTH))


func receive_ties(list: Variant) -> void:
	if not list is Array:
		return
	mine.assign((list as Array).filter(func(c: Variant) -> bool: return c is Vector3i).slice(0, MAX_TIES))
	changed.emit()


# --- Saving -----------------------------------------------------------------------------------------

## HOST. {names: [{pos: [x, y, z], text}], ties: {player ID: [[x, y, z], ...]}}, saved as "waystones".
func to_save() -> Dictionary:
	var out := {"names": [], "ties": {}}
	for c: Vector3i in names:
		out.names.append({"pos": [c.x, c.y, c.z], "text": names[c]})
	for pid: String in ties:
		out.ties[pid] = ties[pid].map(func(c: Vector3i) -> Array: return [c.x, c.y, c.z])
	return out


## HOST. Takes saved names and ties; anything malformed, or with no waystone there, is left out.
func load_saved(d: Variant) -> void:
	names = {}
	ties = {}
	if d is Dictionary:
		for e: Variant in (d.get("names") if d.get("names") is Array else []):
			if names.size() < MAX_NAMED and e is Dictionary and e.get("text") is String:
				var cell: Variant = _stone_at(e.get("pos"))
				var text := SignSync.tidy(e.text).left(MAX_LENGTH)
				if cell != null and text != "":
					names[cell] = text
		var saved: Dictionary = d.ties if d.get("ties") is Dictionary else {}
		for pid: Variant in saved:
			if ties.size() >= MAX_PLAYERS_SAVED or not pid is String or not GameSettings.is_valid_id(pid) or not saved[pid] is Array:
				continue
			var have: Array[Vector3i] = []
			for p: Variant in saved[pid]:
				var cell: Variant = _stone_at(p)
				if cell != null and not have.has(cell) and have.size() < MAX_TIES:
					have.append(cell)
			if not have.is_empty():
				ties[pid] = have
	_tell_ties(BuildingController.LOCAL_PLAYER_ID)


## The cell saved as `p` ([x, y, z]) if a waystone stands there, else null.
func _stone_at(p: Variant) -> Variant:
	if not p is Array or (p as Array).size() != 3 or not (p as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
		return null
	var cell := Vector3i(int(p[0]), int(p[1]), int(p[2]))
	return cell if building.block_at(cell) == BlockLibrary.WAYSTONE else null


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_waystones() -> void:
	if is_host and building != null:
		var sender := multiplayer.get_remote_sender_id()
		_send(sender, &"waystones_now", [names.keys().map(func(c: Vector3i) -> Array: return [c, names[c]])])
		_tell_ties(sender)


@rpc("any_peer", "call_remote", "reliable")
func req_waystone_name(cell: Variant, text: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if _may_ask(sender):
		handle_name(sender, cell, text)


@rpc("any_peer", "call_remote", "reliable")
func req_waystone_tie(cell: Variant, on: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if _may_ask(sender):
		handle_tie(sender, cell, on)


func _may_ask(sender: int) -> bool:
	return is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender))


@rpc("authority", "call_remote", "reliable")
func waystones_now(list: Variant) -> void:
	receive_all(list)


@rpc("authority", "call_remote", "reliable")
func waystone_now(cell: Variant, text: Variant) -> void:
	receive_one(cell, text)


@rpc("authority", "call_remote", "reliable")
func waystone_ties(list: Variant) -> void:
	receive_ties(list)


@rpc("authority", "call_remote", "reliable")
func waystone_refused(why: Variant) -> void:
	if why is String and ERRORS.has(why):
		refused.emit(why)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
