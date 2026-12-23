class_name SignSync
extends Node3D
## S6-8: what is written on signs (BlockLibrary.is_sign). The HOST keeps the words (saved as "signs") and checks them:
## one short line in kind words (PetNames.is_unkind). Anybody may write on any sign. Every peer draws the words on
## the signs near its camera.
##
##   C -> H   req_sign_write(cell, text)     write on the sign there ("": wipe it clean)
##   C -> H   req_signs()                    a guest who is ready asks for all of them
##   H -> C   signs_now([[cell, text], ...]) every sign with words on it
##   H -> C   sign_now(cell, text)           one sign's words, at each change
##   H -> C   sign_refused(why)              ERRORS

signal refused(why: String)

const MAX_LENGTH := 60
const MAX_SIGNS := 1024
## From the eyes to the middle of the sign.
const REACH := 6.5
## Words are drawn this near the camera (blocks).
const SHOWN_WITHIN := 28.0
const LOOK_SECONDS := 0.4
const ERRORS := {"not_kind": "sign.not_kind", "too_far": "sign.too_far", "gone": "sign.gone", "too_many": "sign.too_many"}
const INK := Color(0.2, 0.13, 0.07)

var building: BuildingController
var is_host := true
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Cell -> the words on the sign there.
var words: Dictionary = {}

var _labels: Dictionary = {}  # cell -> Label3D
var _since := LOOK_SECONDS


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	building.block_changed.connect(_on_block_changed)
	if is_host:
		load_saved(saved)
	else:
		_send(1, &"req_signs", [])


func request_write(cell: Vector3i, text: String) -> void:
	if is_host:
		handle_write(BuildingController.LOCAL_PLAYER_ID, cell, text)
	else:
		_send(1, &"req_sign_write", [cell, text])


## `text` as it may stand on a sign: one line, no odd characters, no longer than MAX_LENGTH.
static func tidy(text: String) -> String:
	var out := ""
	for ch in text.left(MAX_LENGTH * 4):
		out += ch if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127 else " "
	return " ".join(out.split(" ", false)).left(MAX_LENGTH).strip_edges()


## HOST. Returns "" or why not (ERRORS, "malformed").
func handle_write(peer: int, cell: Variant, text: Variant) -> String:
	if not cell is Vector3i or not text is String:
		return "malformed"
	var clean := tidy(text)
	var why := ""
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) \
			or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH:
		why = "too_far"
	elif not BlockLibrary.is_sign(building.block_at(cell)):
		why = "gone"
	elif PetNames.is_unkind(clean):
		why = "not_kind"
	elif not words.has(cell) and words.size() >= MAX_SIGNS:
		why = "too_many"
	if why != "":
		if peer == BuildingController.LOCAL_PLAYER_ID:
			refused.emit(why)
		else:
			_send(peer, &"sign_refused", [why])
		return why
	write(cell, clean)
	return ""


## HOST. Puts `clean` (tidy, kind words) on the sign at `cell`, for everyone.
func write(cell: Vector3i, clean: String) -> void:
	_put(cell, clean)
	for other: int in building.inventories:
		if other != BuildingController.LOCAL_PLAYER_ID:
			_send(other, &"sign_now", [cell, clean])


func _put(cell: Vector3i, text: String) -> void:
	if text == "":
		words.erase(cell)
	else:
		words[cell] = text
	if _labels.has(cell):
		_labels[cell].queue_free()
		_labels.erase(cell)
	_since = LOOK_SECONDS


func _on_block_changed(cell: Vector3i, _old: int, new: int) -> void:
	if not BlockLibrary.is_sign(new) and words.has(cell):
		_put(cell, "")


# --- Drawing ----------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	if _since < LOOK_SECONDS or building == null:
		return
	_since = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for cell: Vector3i in words:
		var near := cam.global_position.distance_to(Vector3(cell)) < SHOWN_WITHIN and BlockLibrary.is_sign(building.block_at(cell))
		if near and not _labels.has(cell):
			_labels[cell] = _make_label(cell)
		elif not near and _labels.has(cell):
			_labels[cell].queue_free()
			_labels.erase(cell)


func _make_label(cell: Vector3i) -> Label3D:
	var l := Label3D.new()
	l.text = words[cell]
	l.font_size = 40
	l.pixel_size = label_scale(words[cell].length())
	l.width = 0.86 / l.pixel_size
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.line_spacing = -8.0
	l.modulate = INK
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	add_child(l)
	l.global_transform = label_at(cell, building.block_at(cell))
	return l


## Few words are written large, many small, so they always fit the board.
static func label_scale(letters: int) -> float:
	return 0.0042 if letters <= 12 else (0.0032 if letters <= 28 else 0.0024)


## Where the words of the sign block `id` at `cell` go: just off the front of its board, facing whoever put it up.
static func label_at(cell: Vector3i, id: int) -> Transform3D:
	var back := Vector3(BlockLibrary.DIRS[BlockLibrary.way_of(id)])
	var wall := BlockLibrary.run_start(id) == BlockLibrary.WALL_SIGN
	var middle := Vector3(cell) + Vector3(0.5, 0.5 if wall else 0.68, 0.5)
	middle += back * (0.5 - 0.08 - 0.006) if wall else -back * (0.05 + 0.006)
	return Transform3D(Basis.looking_at(back, Vector3.UP), middle)


# --- Saving and messages ----------------------------------------------------------------------------

## HOST. [{pos: [x, y, z], text}] saved as "signs".
func to_save() -> Array:
	return words.keys().map(func(c: Vector3i) -> Dictionary: return {"pos": [c.x, c.y, c.z], "text": words[c]})


func load_saved(d: Variant) -> void:
	if not d is Array:
		return
	for e: Variant in d:
		if words.size() >= MAX_SIGNS or not e is Dictionary or not e.get("text") is String or not e.get("pos") is Array:
			continue
		var p: Array = e.pos
		if p.size() != 3 or not p.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
			continue
		var cell := Vector3i(int(p[0]), int(p[1]), int(p[2]))
		if tidy(e.text) != "" and BlockLibrary.is_sign(building.block_at(cell)):
			words[cell] = tidy(e.text)


func receive_all(list: Variant) -> void:
	if not list is Array:
		return
	for e: Variant in (list as Array).slice(0, MAX_SIGNS):
		if e is Array and (e as Array).size() == 2:
			receive_one(e[0], e[1])


func receive_one(cell: Variant, text: Variant) -> void:
	if cell is Vector3i and text is String and (words.has(cell) or words.size() < MAX_SIGNS):
		_put(cell, tidy(text))


@rpc("any_peer", "call_remote", "reliable")
func req_sign_write(cell: Variant, text: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_write(sender, cell, text)


@rpc("any_peer", "call_remote", "reliable")
func req_signs() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"signs_now", [words.keys().map(func(c: Vector3i) -> Array: return [c, words[c]])])


@rpc("authority", "call_remote", "reliable")
func signs_now(list: Variant) -> void:
	receive_all(list)


@rpc("authority", "call_remote", "reliable")
func sign_now(cell: Variant, text: Variant) -> void:
	receive_one(cell, text)


@rpc("authority", "call_remote", "reliable")
func sign_refused(why: Variant) -> void:
	if why is String and ERRORS.has(why):
		refused.emit(why)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
