class_name SledRuns
extends Node
## S18-3: sled runs. Players put a start flag at the top of a hill and a finish flag at the bottom (blocks,
## FestiveShapes.RUN_START and RUN_FINISH). Whoever sleds away from a start flag has a clock running, and the next finish flag
## they pass stops it. The HOST keeps the time (nobody can send one) and each player's best for each pair of flags (saved as
## "sled_runs", by player ID). A flag that is taken away takes its times with it.
##
##   C -> H   req_runs()                        a guest who is ready asks for the boards
##   H -> C   runs_now([[from, to, [[name, seconds], ...], mine], ...])   the fastest of each run, and this player's own best (0: none)
##   H -> C   run_clock(state)                  to the rider: 1 at the start, 2 the clock runs, 0 it is off
##   H -> C   run_done(name, seconds, best, kind, mine)   to everybody: KINDS; `best`: the rider's best before

signal told(text: String)

## How near a flag counts, and how much higher or lower.
const START_NEAR := 3.5
const FINISH_NEAR := 5.0
const HIGH := 6.0
## A run is no shorter than this (blocks, straight), and given up after so long.
const SHORTEST := 12.0
const LONGEST_SECONDS := 600.0
const MAX_FLAGS := 128
const MAX_RUNS := 64
const MAX_NAMES := 64
const TOP := 3
enum {OFF, READY, RUNNING}
const KINDS := ["first", "record", "best", "done"]

var building: BuildingController
var is_host := true
var local_peer := 1
var sleds: SledSync
## HOST. Callable(peer) -> String: their player ID; their name.
var id_for: Callable
var name_for: Callable
var transport: Callable
var flags: Dictionary = {}  # HOST: cell -> its block
## HOST. [from, to] -> {player ID: [name, seconds]}.
var times: Dictionary = {}
var clocks: Dictionary = {}  # HOST: peer -> {state, from, seconds}
var boards: Array = []  # every peer: as runs_now has them
var state := OFF  # this peer's player's
var seconds := 0.0
var _label: Label


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		building.block_changed.connect(_on_block_changed)
		_boards_changed()


func _ready() -> void:
	if not is_host:
		_send(1, &"req_runs", [])
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_label.offset_top = 56
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 34)
	_label.add_theme_color_override("font_outline_color", Color(0.12, 0.1, 0.08))
	_label.add_theme_constant_override("outline_size", 8)
	_label.visible = false
	layer.add_child(_label)


func _physics_process(delta: float) -> void:
	if is_host and building != null:
		tick(delta)


func _process(delta: float) -> void:
	_label.visible = state != OFF
	if state == RUNNING:
		seconds += delta
	if state != OFF:
		_label.text = Strings.t("run.ready") if state == READY else Strings.t("run.clock", {"time": "%.1f" % seconds})


func _on_block_changed(cell: Vector3i, old: int, new: int) -> void:
	if FestiveShapes.is_flag(old) and old != new:
		flags.erase(cell)
		for run: Array in times.keys():
			if cell in run:
				times.erase(run)
		_boards_changed()
	if FestiveShapes.is_flag(new) and flags.size() < MAX_FLAGS:
		flags[cell] = new


## HOST. The flag of `kind` within `near` of `at`, or null.
func _flag_near(at: Vector3, kind: int, near: float) -> Variant:
	for cell: Vector3i in flags:
		if flags[cell] == kind and absf(at.y - cell.y) < HIGH and Vector2(at.x - cell.x - 0.5, at.z - cell.z - 0.5).length() < near:
			return cell
	return null


## HOST. Follows everybody who sits on a sled.
func tick(delta: float) -> void:
	var riders := {}
	if not flags.is_empty():
		for b: BoatSync.Boat in sleds.boats.values():
			for peer in b.seats:
				if peer != 0:
					riders[peer] = b.motion.pos
	for peer: int in clocks.keys():
		if not riders.has(peer):
			_set_clock(peer, OFF)
	for peer: int in riders:
		var at: Vector3 = riders[peer]
		var c: Dictionary = clocks.get(peer, {"state": OFF, "from": Vector3i.ZERO, "seconds": 0.0})
		var start: Variant = _flag_near(at, FestiveShapes.RUN_START, START_NEAR)
		if start != null:
			if c.state != READY or c.from != start:
				clocks[peer] = {"state": READY, "from": start, "seconds": 0.0}
				_tell_clock(peer, READY)
			continue
		if c.state == OFF:
			continue
		if c.state == READY:
			c.state = RUNNING
			_tell_clock(peer, RUNNING)
		c.seconds = float(c.seconds) + delta
		var finish: Variant = _flag_near(at, FestiveShapes.RUN_FINISH, FINISH_NEAR)
		if not flags.has(c.from) or c.seconds > LONGEST_SECONDS:
			_set_clock(peer, OFF)
		elif finish != null and Vector3(finish - (c.from as Vector3i)).length() >= SHORTEST:
			_arrive(peer, c.from, finish, c.seconds)
			_set_clock(peer, OFF)


func _set_clock(peer: int, to: int) -> void:
	if to == OFF and clocks.erase(peer):
		_tell_clock(peer, OFF)


func _tell_clock(peer: int, to: int) -> void:
	if peer == local_peer:
		receive_clock(to)
	else:
		_send(peer, &"run_clock", [to])


## HOST. `peer` came from the flag `from` to the flag `to`. Returns one of KINDS.
func _arrive(peer: int, from: Vector3i, to: Vector3i, took: float) -> String:
	var run := [from, to]
	if not times.has(run) and times.size() >= MAX_RUNS:
		return ""
	var table: Dictionary = times.get_or_add(run, {})
	var id: String = id_for.call(peer) if id_for.is_valid() else str(peer)
	var called: String = name_for.call(peer) if name_for.is_valid() else str(peer)
	took = snappedf(took, 0.01)
	var had: float = table[id][1] if table.has(id) else 0.0
	var fastest := INF
	for other: String in table:
		fastest = minf(fastest, table[other][1])
	var kind := "first" if table.is_empty() else ("record" if took < fastest else ("best" if had == 0.0 or took < had else "done"))
	if kind != "done" and (table.has(id) or table.size() < MAX_NAMES):
		table[id] = [called, took]
		_boards_changed()
	for other: int in _peers():
		var args := [called, took, had, kind, other == peer]
		if other == local_peer:
			run_done.callv(args)
		else:
			_send(other, &"run_done", args)
	return kind


## Everybody in the game (HOST).
func _peers() -> Array:
	var out := [local_peer]
	if transport.is_valid():
		return building.inventories.keys()
	if is_inside_tree() and multiplayer.has_multiplayer_peer():
		out.append_array(multiplayer.get_peers())
	return out


## HOST. The boards as `peer` gets them.
func boards_for(peer: int) -> Array:
	var id: String = id_for.call(peer) if id_for.is_valid() else str(peer)
	var out := []
	for run: Array in times:
		var table: Dictionary = times[run]
		var all := table.values()
		all.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		out.append([run[0], run[1], all.slice(0, TOP), table[id][1] if table.has(id) else 0.0])
	return out


func _boards_changed() -> void:
	boards = boards_for(local_peer)
	for peer: int in _peers():
		if peer != local_peer:
			_send(peer, &"runs_now", [boards_for(peer)])


## What the start flag at `cell` says.
func board_text(cell: Vector3i) -> String:
	var out := PackedStringArray()
	for b: Array in boards:
		if b[0] == cell and not (b[2] as Array).is_empty():
			out.append(Strings.t("run.board", {"list": ", ".join((b[2] as Array).map(func(e: Array) -> String: return "%s %.1f s" % [e[0], e[1]]))}))
			if float(b[3]) > 0.0:
				out.append(Strings.t("run.board_mine", {"time": "%.1f" % float(b[3])}))
	return Strings.t("run.board_empty") if out.is_empty() else "\n".join(out)


func to_save() -> Dictionary:
	var list := []
	for run: Array in times:
		list.append({"from": _numbers(run[0]), "to": _numbers(run[1]), "times": times[run]})
	return {"flags": flags.keys().map(func(c: Vector3i) -> Array: return _numbers(c) + [flags[c]]), "runs": list}


static func _numbers(c: Vector3i) -> Array:
	return [c.x, c.y, c.z]


static func _cell(v: Variant) -> Variant:
	if v is Array and (v as Array).size() >= 3 and (v as Array).all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(float(n))):
		return Vector3i(int(v[0]), int(v[1]), int(v[2]))
	return null


func load_saved(saved: Variant) -> void:
	if not saved is Dictionary:
		return
	for f: Variant in (saved.get("flags") if saved.get("flags") is Array else []):
		var cell: Variant = _cell(f)
		if cell != null and (f as Array).size() == 4 and FestiveShapes.is_flag(int(f[3])) and flags.size() < MAX_FLAGS \
				and building.edit_log.get_block(cell) == int(f[3]):
			flags[cell] = int(f[3])
	for r: Variant in (saved.get("runs") if saved.get("runs") is Array else []):
		if not r is Dictionary or not r.get("times") is Dictionary:
			continue
		var from: Variant = _cell(r.get("from"))
		var to: Variant = _cell(r.get("to"))
		if from == null or to == null or not flags.has(from) or not flags.has(to) or times.size() >= MAX_RUNS:
			continue
		var table := {}
		for id: Variant in r.times:
			var e: Variant = r.times[id]
			if id is String and e is Array and (e as Array).size() == 2 and e[0] is String and (e[1] is float or e[1] is int) and float(e[1]) > 0.0 and is_finite(float(e[1])):
				table[id] = [str(e[0]).left(24), float(e[1])]
		times[[from, to]] = table


func receive_clock(to: Variant) -> void:
	if to is int and to >= OFF and to <= RUNNING:
		state = to
		if to != OFF:
			seconds = 0.0


@rpc("any_peer", "call_remote", "reliable")
func req_runs() -> void:
	if is_host and building != null:
		var peer := multiplayer.get_remote_sender_id()
		_send(peer, &"runs_now", [boards_for(peer)])


@rpc("authority", "call_remote", "reliable")
func runs_now(list: Variant) -> void:
	if not list is Array or (list as Array).size() > MAX_RUNS:
		return
	var fine := (list as Array).filter(func(b: Variant) -> bool:
		return b is Array and (b as Array).size() == 4 and b[0] is Vector3i and b[1] is Vector3i and b[2] is Array and (b[3] is float or b[3] is int) \
			and (b[2] as Array).all(func(e: Variant) -> bool: return e is Array and (e as Array).size() == 2 and e[0] is String and (e[1] is float or e[1] is int)))
	boards = fine


@rpc("authority", "call_remote", "reliable")
func run_clock(to: Variant) -> void:
	receive_clock(to)


@rpc("authority", "call_remote", "reliable")
func run_done(called: Variant, took: Variant, best: Variant, kind: Variant, mine: Variant) -> void:
	if not (called is String and (took is float or took is int) and (best is float or best is int) and kind in KINDS and mine is bool):
		return
	var words := {"name": called, "time": "%.1f" % float(took), "best": "%.1f" % float(best)}
	told.emit(Strings.t(("run.%s" % kind) if mine else ("run.other_record" if kind == "record" else "run.other"), words))


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
