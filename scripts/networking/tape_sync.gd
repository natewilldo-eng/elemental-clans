class_name TapeSync
extends Node3D
## S7-6: tape players (BlockLibrary.TAPE_PLAYER) and the tapes in them. The HOST keeps which tape is in each and since when
## it plays (saved as "tapes"); every peer plays the ones near it from the same place in the music, again and again until
## somebody stops it. Meanwhile the music that comes by itself (MusicPlayer) keeps quiet.
##
##   C -> H   req_tape(cell, slot, heard)          E at a player, with what is in that slot; heard: the piece they hear now
##   C -> H   req_tapes()                          a guest who is ready asks for all of them
##   H -> C   tapes_now([[cell, tape, seconds]])   every player with a tape in it; seconds it has played, -1: it is stopped
##   H -> C   tape_now(cell, tape, seconds)        one of them, at each change ("": empty)
##   H -> C   tape_told(what, tape)                a message (TOLD)

signal told(text: String)

const REACH := 6.5
const MAX_PLAYERS := 256
## Heard this far (blocks), the nearest few at once.
const HEARD := 30.0
const AT_ONCE := 2
## Seconds of quiet before it begins again.
const PAUSE := 4.0
const LOOK_SECONDS := 0.4
const TOLD := {"playing": "tape.playing", "recorded": "tape.recorded", "copied": "tape.copied", "nothing_heard": "tape.nothing_heard",
	"no_space": "tape.no_space", "empty": "tape.empty", "too_many": "tape.too_many"}

var building: BuildingController
var is_host := true
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## HOST. Callable() -> bool: is it Christmas (are there carols to hear)?
var christmas: Callable
## This player's own music, if any.
var music: MusicPlayer
## S8-5: optional, Callable() -> bool: something else is to be heard here now (people singing).
var others_play: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Cell -> {tape: item, on: is it playing, since: ticks (ms) when it began (before this game was started, maybe)}.
var players: Dictionary = {}

var _sounds: Dictionary = {}  # cell -> {sound: AudioStreamPlayer3D, tape, since}
var _since := 0.0


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if players.has(cell) and not BlockLibrary.is_tape_player(new):
			_put(cell, "", -1.0))
	if not is_host:
		_send(1, &"req_tapes", [])
		return
	var before := building.keep_block
	building.keep_block = func(cell: Vector3i) -> String:
		var why: String = str(before.call(cell)) if before.is_valid() else ""
		return why if why != "" else ("tape_inside" if players.has(cell) else "")
	load_saved(saved)


## The tape in the player at `cell`, or "".
func tape_at(cell: Vector3i) -> String:
	return str(players[cell].tape) if players.has(cell) else ""


func is_playing(cell: Vector3i) -> bool:
	return players.has(cell) and bool(players[cell].on)


## What E does at the player at `cell` with `held` in hand: words for the prompt.
func prompt_for(cell: Vector3i, held: String) -> String:
	var tape := tape_at(cell)
	if Tapes.is_tape(held):
		return Strings.t("ui.interact.tape_play", {"title": Tapes.title(held)})
	if held == Tapes.BLANK:
		if tape != "":
			return Strings.t("ui.interact.tape_copy", {"title": Tapes.title(tape)})
		return Strings.t("ui.interact.tape_record", {"title": Strings.t("music.%s" % heard())}) if heard() != "" else Strings.t("tape.nothing_heard")
	if tape == "":
		return Strings.t("tape.empty")
	return Strings.t("ui.interact.tape_stop" if is_playing(cell) else "ui.interact.tape_out", {"title": Tapes.title(tape)})


## The piece this player hears by itself now, or "".
func heard() -> String:
	return music.playing if music != null else ""


func request_use(cell: Vector3i, slot: int) -> void:
	if is_host:
		handle_use(BuildingController.LOCAL_PLAYER_ID, cell, slot, heard())
	else:
		_send(1, &"req_tape", [cell, slot, heard()])


## HOST. Returns what came of it: "playing", "stopped", "taken", "recorded", "copied", or why nothing did.
func handle_use(peer: int, cell: Variant, slot: Variant, piece: Variant) -> String:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null or not cell is Vector3i or not slot is int or slot < 0 or slot >= inv.slot_count() or not piece is String:
		return "malformed"
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) \
			or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5)) > REACH:
		return "too_far"
	if not BlockLibrary.is_tape_player(building.block_at(cell)):
		return "gone"
	var held := str(inv.slot(slot).get("item", ""))
	var inside := tape_at(cell)
	if Tapes.is_tape(held):
		if inside == "" and players.size() >= MAX_PLAYERS:
			return _say(peer, "too_many", held)
		if held != inside and not _swap(inv, held, inside):
			return _say(peer, "no_space", held)
		change(cell, held, 0.0)
		return _say(peer, "playing", held)
	if held == Tapes.BLANK:
		var takes := inside
		if takes == "" and (MusicMaker.PIECES.has(piece) or (MusicMaker.CAROLS.has(piece) and christmas.is_valid() and christmas.call())):
			takes = Tapes.with(piece)
		if takes == "":
			return _say(peer, "nothing_heard", "")
		if not _swap(inv, held, takes):
			return _say(peer, "no_space", takes)
		return _say(peer, "copied" if inside != "" else "recorded", takes)
	if inside == "":
		return _say(peer, "empty", "")
	if is_playing(cell):
		change(cell, inside, -1.0)
		return "stopped"
	if not _swap(inv, "", inside):
		return _say(peer, "no_space", inside)
	change(cell, "", -1.0)
	return "taken"


## One `out` leaves the pack and one `into` comes in ("": none), or nothing at all if there is no room.
static func _swap(inv: Inventory, out: String, into: String) -> bool:
	var after := inv.duplicate_inventory()
	if out != "":
		after.remove(out, 1)
	if into != "" and after.add(into, 1) != 0:
		return false
	if out != "":
		inv.remove(out, 1)
	if into != "":
		inv.add(into, 1)
	return true


## HOST. Tape `tape` is in the player at `cell` now, `seconds` into its music (-1: stopped), for everyone.
func change(cell: Vector3i, tape: String, seconds: float) -> void:
	_put(cell, tape, seconds)
	for peer: int in building.inventories:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, &"tape_now", [cell, tape, seconds])


func _put(cell: Vector3i, tape: String, seconds: float) -> void:
	if tape == "":
		players.erase(cell)
	else:
		players[cell] = {"tape": tape, "on": seconds >= 0.0, "since": Time.get_ticks_msec() - int(maxf(seconds, 0.0) * 1000.0)}
	_since = LOOK_SECONDS


## Seconds the player at `cell` has been on, or -1.
func seconds_of(cell: Vector3i) -> float:
	return (Time.get_ticks_msec() - int(players[cell].since)) / 1000.0 if is_playing(cell) else -1.0


# --- Hearing them -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	if _since < LOOK_SECONDS or building == null:
		return
	_since = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		listen(cam.global_position)


## Plays what is near `ear`, and stops the rest.
func listen(ear: Vector3) -> void:
	var near: Array = players.keys().filter(func(c: Vector3i) -> bool: return is_playing(c) and ear.distance_to(Vector3(c)) < HEARD)
	near.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return ear.distance_squared_to(Vector3(a)) < ear.distance_squared_to(Vector3(b)))
	near = near.slice(0, AT_ONCE)
	for cell: Vector3i in _sounds.keys():
		var s: Dictionary = _sounds[cell]
		if not cell in near or s.tape != players[cell].tape or s.since != players[cell].since:
			(s.sound as Node).queue_free()
			_sounds.erase(cell)
	for cell: Vector3i in near:
		if not _sounds.has(cell):
			_sounds[cell] = {"sound": _make_sound(cell), "tape": players[cell].tape, "since": players[cell].since}
			ResourceLoader.load_threaded_request(MusicPlayer.DIR + Tapes.piece_of(players[cell].tape) + ".res")
		_keep_playing(cell)
	if music != null:
		music.hushed = not near.is_empty() or (others_play.is_valid() and others_play.call())


func _keep_playing(cell: Vector3i) -> void:
	var sound: AudioStreamPlayer3D = _sounds[cell].sound
	var volume := music.volume if music != null else 0.5
	sound.volume_db = linear_to_db(maxf(volume * 1.6, 0.0001))
	if sound.stream == null:
		var path := MusicPlayer.DIR + Tapes.piece_of(players[cell].tape) + ".res"
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		sound.stream = ResourceLoader.load_threaded_get(path) as AudioStream
		if sound.stream == null:
			return
	var at := place_in(seconds_of(cell), sound.stream.get_length())
	var notes: CPUParticles3D = sound.get_child(0)
	notes.emitting = at >= 0.0
	if at >= 0.0 and not sound.playing:
		sound.play(at)


## Where in a piece `length` seconds long a player is that has been on for `seconds`, or -1 in the quiet between.
static func place_in(seconds: float, length: float) -> float:
	var at := fmod(seconds, length + PAUSE)
	return at if at < length - 0.5 else -1.0


func _make_sound(cell: Vector3i) -> AudioStreamPlayer3D:
	var s := AudioStreamPlayer3D.new()
	s.unit_size = 7.0
	s.max_distance = HEARD
	s.attenuation_filter_cutoff_hz = 20500.0
	add_child(s)
	s.global_position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	s.add_child(make_notes(Tapes.all()[players[cell].tape].color))
	return s


## Little notes of this colour rising from where music comes from (not yet: set `emitting`).
static func make_notes(color: Color) -> CPUParticles3D:
	var notes := CPUParticles3D.new()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := PetShape.mesh([PetShape.box(Vector3(0.09, 0.07, 0.05), Vector3(-0.035, 0, 0), color),
		PetShape.box(Vector3(0.025, 0.2, 0.03), Vector3(0, 0.1, 0), color), PetShape.box(Vector3(0.08, 0.035, 0.03), Vector3(0.035, 0.19, 0), color)])
	mesh.surface_set_material(0, paint)
	notes.mesh = mesh
	notes.amount = 3
	notes.lifetime = 2.4
	notes.position = Vector3(0, 0.25, 0)
	notes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	notes.emission_box_extents = Vector3(0.25, 0.02, 0.1)
	notes.direction = Vector3.UP
	notes.spread = 25.0
	notes.gravity = Vector3.ZERO
	notes.initial_velocity_min = 0.3
	notes.initial_velocity_max = 0.5
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.3))
	fade.add_point(Vector2(0.2, 1))
	fade.add_point(Vector2(1, 0))
	notes.scale_amount_curve = fade
	notes.emitting = false
	return notes


# --- Saving and messages ----------------------------------------------------------------------------

## HOST. [{pos: [x, y, z], tape, on}] saved as "tapes".
func to_save() -> Array:
	return players.keys().map(func(c: Vector3i) -> Dictionary: return {"pos": [c.x, c.y, c.z], "tape": players[c].tape, "on": is_playing(c)})


func load_saved(d: Variant) -> void:
	if not d is Array:
		return
	for e: Variant in d:
		if players.size() >= MAX_PLAYERS or not e is Dictionary or not e.get("tape") is String or not Tapes.is_tape(e.tape) or not e.get("pos") is Array:
			continue
		var p: Array = e.pos
		if p.size() != 3 or not p.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
			continue
		var cell := Vector3i(int(p[0]), int(p[1]), int(p[2]))
		if BlockLibrary.is_tape_player(building.block_at(cell)):
			_put(cell, e.tape, 0.0 if e.get("on") is bool and e.on else -1.0)


func receive_all(list: Variant) -> void:
	if not list is Array:
		return
	players.clear()
	for e: Variant in (list as Array).slice(0, MAX_PLAYERS):
		if e is Array and (e as Array).size() == 3:
			receive_one(e[0], e[1], e[2])


func receive_one(cell: Variant, tape: Variant, seconds: Variant) -> void:
	if cell is Vector3i and tape is String and (tape == "" or Tapes.is_tape(tape)) and (seconds is float or seconds is int) and is_finite(float(seconds)) \
			and (players.has(cell) or players.size() < MAX_PLAYERS):
		_put(cell, tape, float(seconds))


func _say(peer: int, what: String, tape: String) -> String:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		show_told(what, tape)
	else:
		_send(peer, &"tape_told", [what, tape])
	return what


func show_told(what: Variant, tape: Variant) -> void:
	if not what is String or not TOLD.has(what) or not tape is String:
		return
	var key: String = TOLD[what]
	if what == "playing" and music != null and music.volume <= 0.0:
		key = "tape.music_off"
	told.emit(Strings.t(key, {"title": Tapes.title(tape) if Tapes.is_tape(tape) else ""}))


@rpc("any_peer", "call_remote", "reliable")
func req_tape(cell: Variant, slot: Variant, piece: Variant) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(peer)):
		handle_use(peer, cell, slot, piece)


@rpc("any_peer", "call_remote", "reliable")
func req_tapes() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"tapes_now", [players.keys().map(func(c: Vector3i) -> Array: return [c, players[c].tape, seconds_of(c)])])


@rpc("authority", "call_remote", "reliable")
func tapes_now(list: Variant) -> void:
	receive_all(list)


@rpc("authority", "call_remote", "reliable")
func tape_now(cell: Variant, tape: Variant, seconds: Variant) -> void:
	receive_one(cell, tape, seconds)


@rpc("authority", "call_remote", "reliable")
func tape_told(what: Variant, tape: Variant) -> void:
	show_told(what, tape)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
