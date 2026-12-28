class_name StructureSync
extends Node3D
## The things inside structures that are not blocks: notes you can read, chests you can open, and
## carvings (inscriptions) that are faint until the Dawn Lens makes them glow (markers in
## data/structures/*.json). Every peer shows them; the HOST decides about chests.
##
##   C -> H   req_open_chest(key)            host checks this player has not had it yet and is next to it
##   H -> C   chest_result(key, error, items, first) to the player who asked ("" and the loot on success;
##            `first`: the name of whoever found it before them, or "")
##   H -> C   chest_state(keys)              the chests this player has emptied, when they join
##
## Finding something never uses it up for anyone else (S5-30): every player gets the whole loot of every chest
## once, and sees it open or closed by their own finds (saved by player ID through WorldSaver.treasure). A
## chest's puzzle, once solved, is solved for everyone. Notes need no network: everyone reads the same text from data/strings.json.
## Those marked "hidden" are there only while the light of the Dawn Lens lies on them (S6-23).
## Chest and note keys are "<structure id>/<marker id>", e.g. "watchtower/chest".
##
## Ruins players can finish (S4-11, "rebuild" markers: the old stone bridge): every peer watches the
## marker's cells as host-approved edits arrive, and when all of them hold something solid the ruin is
## rebuilt: a chime, sparkles and a message where it happens, and a note appears. Nothing extra is sent
## or saved: whether it is rebuilt is read from the world itself, so a player who joins later, or a
## loaded save, finds the note there too (without the celebration).

## The great lamps of lighthouses (S5-11, "lamp" markers): a light block (a lantern, a torch) standing in the
## lamp's cell lights it, and it shines all night (LighthouseLight) until someone takes that away. As with
## ruins, that is read from the world's blocks, so it is saved and shared with nothing extra.
## A chest with a "lock" (S5-11) opens only once `unlocked` says so.

## Emitted on the asking peer when an open request is answered. `error` is "" on success, else one
## of opened | too_far | no_space | unknown | no_player | malformed.
## `first` names whoever found it before this player ("": nobody did).
signal chest_finished(key: String, error: String, items: Dictionary, first: String)
## Emitted when the local player has emptied a chest (or it is loaded so).
signal chest_changed(key: String)
## Emitted on every peer when light makes a carving glow.
signal inscription_revealed(key: String)
## Emitted on every peer when the last missing block of a ruin is placed (live edits only).
signal rebuilt(key: String)
## Emitted on every peer when a building has been repaired (live edits only, once a session).
signal repaired(key: String)
## Emitted on every peer when a building becomes repaired or stops being so, and when one that is repaired
## already is found.
signal repair_changed(key: String)
## Emitted on every peer when a lighthouse's lamp is lit or goes dark (`live`: just now, not from a save).
signal lamp_changed(key: String, lit: bool, live: bool)

## How close (blocks from the chest's centre) a player must be; the host allows a little more for lag.
const REACH := 4.0
## S6-24: the keys of fallen stars begin so (WeatherEventsView).
const STAR_KEYS := "fallen_star/"
## S18-5: chests of what the story adds to a world.
const STORY_KEYS := "story/"
const HOST_REACH_SLACK := 1.5
## Most players remembered for one chest.
const MAX_FINDERS := 256
## In a world opened without a player ID (straight from the editor), who the local player is.
const NO_ID := "local"
## A faint carving can only be made out from this close; a glowing one from REACH.
const FAINT_REACH := 2.2
## How long a carving glows after light reaches it.
const REVEAL_SECONDS := 90.0
## Books stand side by side: you have to look this close (blocks) to the middle of one.
const BOOK_SIZE := 0.27
## A building somebody is working on is looked at again this often.
const REPAIR_SECONDS := 1.0

var building: BuildingController
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Every note and chest: key -> {key, type, marker (from the data), center: Vector3 (world space)}.
var spots: Dictionary = {}
## The chests the local player has emptied: key -> true.
var opened: Dictionary = {}
## HOST. Who has had each chest: key -> {first: String (a name), by: Array of player IDs}.
var finders: Dictionary = {}
## Glowing carvings: key -> seconds left.
var revealed: Dictionary = {}
## Ruins to finish: key -> {key, marker, cells: Array[Vector3i] (world), done: bool, note_cell: Vector3i,
## kind (the structure's own id), along_x (false: it stands turned)}.
var rebuilds: Dictionary = {}

## Buildings to repair in any style (S5-32, "repair" markers): key -> {key, marker, kind, along_x, origin, size,
## cell: Vector3i (the marker's), missing: Array[String] (RepairCheck.PARTS), done: bool, changes: int (goes up
## with every look at it), ground: the generated blocks seen so far}. Read from the blocks, like ruins.
var repairs: Dictionary = {}
## Lighthouse lamps: key -> {key, marker, cell: Vector3i, lit: bool, kind, along_x}.
var lamps: Dictionary = {}
## Which blocks give light. Unset: no lamp can be lit.
var light_data: BlockLightData
## Callable() -> float: the hour of day, for the lamps' beams.
var hour: Callable
## S11-6. Callable(placement, marker): a "song" marker: the singing stones of PuzzleSync.
var singing: Callable
## Callable(lock: String) -> bool: whether the puzzle a chest is sealed by is solved.
var unlocked: Callable

## True: what was generated in a square is worked out on a worker thread, and the square looked at once that is there (it
## takes up to a second or two, which would be felt by whoever walks up to it). False: at once (tests).
var in_background := false
var _jobs: Dictionary = {}  # key of a repair -> {task, stop, ground}: being worked out
var _to_check: Dictionary = {}  # keys of repairs somebody has built at since they were last looked at
var _since_repairs := 0.0
## S9-1: the marks on what is missing: which building's, and how long they stay.
const GAP_SECONDS := 60.0
const GAP_COLOR := Color(1.0, 0.36, 0.02, 0.8)
## With no more left than this, a post of light stands over each, to be seen from afar.
const FEW_GAPS := 12
var _shown_gaps := ""
var _gaps_left := 0.0
var _gap_marks: MultiMeshInstance3D
var _lamp_lights: Dictionary = {}  # key -> LighthouseLight
var _lids: Dictionary = {}  # key -> Node3D (the chest's lid)
var _chests: Dictionary = {}  # key -> Node3D: hidden chests
var _glows: Dictionary = {}  # key -> [material, OmniLight3D] of a carving
var _pending_opened: Array = []  # chest_state that arrived before setup()
var _rebuild_cells: Dictionary = {}  # world cell -> the key of the ruin it belongs to
var _rebuild_notes: Dictionary = {}  # key -> the note node shown once rebuilt
var _celebrated: Dictionary = {}  # keys celebrated this session (once each, even if unbuilt and rebuilt)
var _placed: Dictionary = {}  # structure ids whose notes and chests are built


## Finds the structures of the world made from `world_seed` and builds their notes and chests.
## `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer.
func setup(world_seed: int, p_building: BuildingController, host_mode: int = -1) -> void:
	building = p_building
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		add_placement(p)
	for key: String in rebuilds:
		_check_rebuild(key, false)
	if building != null:
		building.block_changed.connect(func(pos: Vector3i, _old: int, _new: int) -> void:
			for key: String in lamps:
				if lamps[key].cell == pos:
					_check_lamp(key, true)
			for key: String in repairs:
				var r: Dictionary = repairs[key]
				if AABB(r.origin, r.size + Vector3i(0, RepairCheck.ROOF_REACH, 0)).has_point(pos):
					_to_check[key] = true
			if _rebuild_cells.has(pos):
				_check_rebuild(_rebuild_cells[pos], true))
	load_opened(_pending_opened)
	_pending_opened = []
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: _send(id, &"chest_state", [keys_of(_player_id(id))]))


## Builds the notes, chests and carvings of structure `p` (once: again does nothing). setup() adds those
## near spawn; FarPlaces adds those of the wider world (S5-2) when a player comes near, on every peer.
## A chest this player has already emptied (from a save, or the host) is shown open.
func add_placement(p: StructurePlacer.Placement) -> void:
	for step in steps_for(p):
		step.call()


## S7-7: what add_placement does, in small steps to be taken one after another (none if `p` is here already). Lamps and
## repairs come first: a chest they lock must never be seen without them.
func steps_for(p: StructurePlacer.Placement) -> Array[Callable]:
	var out: Array[Callable] = []
	if _placed.has(p.id):
		return out
	_placed[p.id] = true
	var rest: Array[Callable] = []
	for m: Dictionary in p.structure.markers:
		(out if m.type in ["lamp", "repair", "rebuild"] else rest).append(_add_marker.bind(p, m))
	out.append_array(rest)
	return out


func _add_marker(p: StructurePlacer.Placement, m: Dictionary) -> void:
	if m.type == "rebuild":
		_add_rebuild(p, m)
		return
	if m.type == "repair":
		var building_key := "%s/%s" % [p.id, str(m.get("id", ""))]
		var part_only := m.get("box") is Array and (m.box as Array).size() == 6  # (only this part of it: corner, size)
		repairs[building_key] = {"key": building_key, "marker": m, "kind": p.structure.id,
			"origin": p.to_world(Vector3i(int(m.box[0]), int(m.box[1]), int(m.box[2]))) if part_only else p.origin,
			"size": Vector3i(int(m.box[3]), int(m.box[4]), int(m.box[5])) if part_only else p.structure.size,
			"along_x": p.structure.size.x >= p.structure.size.z, "cell": p.to_world(m.pos), "missing": RepairCheck.PARTS.duplicate(), "done": false, "changes": 0, "ground": {}}
		if m.get("what") == "square":
			repairs[building_key].missing = RepairCheck.SQUARE_PARTS.duplicate()
			if in_background and building != null:
				_look_in_background(building_key)
				return
		_check_repair(building_key, false)
		return
	if m.type == "lamp":
		var lamp := "%s/%s" % [p.id, str(m.get("id", ""))]
		var at := p.to_world(m.pos)
		lamps[lamp] = {"key": lamp, "marker": m, "cell": at, "lit": false,
			"kind": p.structure.id, "along_x": p.structure.size.x >= p.structure.size.z}
		if m.get("small", false):
			lamps[lamp]["small"] = true  # (an old lamp stand in the catacombs: no beams)
		spots[lamp] = {"key": lamp, "type": "lamp", "marker": m, "cell": at, "center": Vector3(at) + Vector3(0.5, 0.3, 0.5)}
		_check_lamp(lamp, false)
		return
	if m.type == "song":
		if singing.is_valid():
			singing.call(p, m)
		return
	if not m.type in ["chest", "note", "inscription"]:
		return
	var key := "%s/%s" % [p.id, str(m.get("id", ""))]
	var cell := p.to_world(m.pos)
	if m.has("lock"):
		m = m.duplicate()
		m["lock"] = "%s/%s" % [p.id, str(m.lock)]  # (this place's own puzzle)
	if m.type == "inscription":
		var wall := _wall_dir(m)
		spots[key] = {"key": key, "type": m.type, "marker": m, "center": Vector3(cell) + Vector3(0.5, 0.7, 0.5) + Vector3(wall) * 0.48}
		add_child(_make_inscription(key, cell, wall))
		return
	spots[key] = {"key": key, "type": m.type, "marker": m, "center": Vector3(cell) + Vector3(0.5, 0.25, 0.5)}
	add_child(_make_chest(key, cell) if m.type == "chest" else _make_note(cell))
	if opened.has(key):
		_show_open(key)


## The note, chest or carving the camera is pointing at within REACH (a faint carving: FAINT_REACH),
## or {} if none. `blocked`:
## Callable(from: Vector3, to: Vector3) -> bool, true if a block hides `to` (null: nothing does).
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := INF
	for key: String in spots:
		if spots[key].type == "lamp" and lamps[key].lit:
			continue  # (burning: there is nothing left to do)
		if spots[key].marker.get("hidden", false) and not revealed.has(key):
			continue  # (S5-36: only the Dawn Lens shows it)
		var center: Vector3 = spots[key].center
		var v := center - from
		var d := v.dot(forward)
		var reach := FAINT_REACH if spots[key].type == "inscription" and not revealed.has(key) else REACH
		if d < 0.0 or d > reach or (v - forward * d).length() > (BOOK_SIZE if spots[key].type == "book" else 0.6) or d >= best_d:
			continue
		if blocked.is_valid() and blocked.call(from, center - forward * 0.1):
			continue
		best = spots[key]
		best_d = d
	return best


## The local player opens chest `key`. The answer arrives as chest_finished.
func request_open(key: String) -> void:
	if is_host:
		var r := handle_open(BuildingController.LOCAL_PLAYER_ID, key)
		receive_result(key, str(r.error), r.items, str(r.first))
	else:
		_send(1, &"req_open_chest", [key])


## HOST. Opens chest `key` for `sender` if they have not had it yet, they stand next to it and their pack
## has room for everything in it. Returns {ok, error, items, first}.
func handle_open(sender: int, key: Variant) -> Dictionary:
	if building == null or not key is String:
		return _refused("malformed")
	var spot: Dictionary = spots.get(key, {})
	if spot.is_empty() or spot.type != "chest" or (is_hidden(key) and not revealed.has(key)):
		return _refused("unknown")
	var pid := _player_id(sender)
	if pid == "":
		return _refused("no_player")
	var who: Dictionary = finders.get(key, {"first": "", "by": []})
	var by: Array = who.by
	if by.has(pid) or by.size() >= MAX_FINDERS:
		return _refused("opened")
	if is_sealed(key):
		return _refused("sealed")
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(sender)
	if body == null or inv == null:
		return _refused("no_player")
	# Measured from the player's chest height, so standing beside it or on the block above counts.
	if (body.global_position + Vector3(0, 1, 0)).distance_to(spot.center) > REACH + HOST_REACH_SLACK:
		return _refused("too_far")
	var loot := _loot(spot.marker)
	var sim := inv.duplicate_inventory()
	for item: String in loot:
		if sim.add(item, int(loot[item])) > 0:
			return _refused("no_space")
	var tool: Variant = spot.marker.get("tool")  # (S6-4: an enchanted tool as well)
	if tool is Dictionary:
		if not sim.add_enchanted(str(tool.item), tool.ench):
			return _refused("no_space")
		inv.add_enchanted(str(tool.item), tool.ench)
	for item: String in loot:
		inv.add(item, int(loot[item]))
	var first := str(who.first)  # (before this player: "" for the finder themself)
	if by.is_empty():
		who.first = _player_name(sender)
	by.append(pid)
	finders[key] = who
	return {"ok": true, "error": "", "items": loot, "first": first}


## HOST. S6-5: the open chests player `peer` has not had yet, for a pet to notice: [{key, at}].
func chests_left(peer: int) -> Array:
	var pid := _player_id(peer)
	var out: Array = []
	for key: String in spots:
		var spot: Dictionary = spots[key]
		if spot.type != "chest" or spot.marker.get("hidden", false) or is_sealed(key):
			continue
		if not ((finders.get(key, {"by": []}) as Dictionary).by as Array).has(pid):
			out.append({"key": key, "at": spot.center})
	return out


static func _refused(error: String) -> Dictionary:
	return {"ok": false, "error": error, "items": {}, "first": ""}


## On the peer that asked: the host's answer.
func receive_result(key: String, error: String, items: Dictionary, first: String) -> void:
	if error == "" or error == "opened":
		_mark_opened(key)
	chest_finished.emit(key, error, items, first)


## True if chest `key` waits for its puzzle to be solved.
func is_sealed(key: String) -> bool:
	var lock: Variant = spots[key].marker.get("lock") if spots.has(key) else null
	if lock is String and (lock as String).ends_with("/lamps"):  # S5-36: the catacombs' vault: every lamp must burn
		return lamps_dark((lock as String).trim_suffix("lamps")) > 0
	if lock is String and (lock as String).ends_with("/repair"):  # S5-39: the street-wardens' chest: the square has to be whole
		return not repairs.get(lock, {}).get("done", false)
	return lock is String and not (unlocked.is_valid() and unlocked.call(lock))


## How many of the lamps whose keys begin with `prefix` ("<place>/<structure>/") do not burn.
func lamps_dark(prefix: String) -> int:
	return lamps.keys().filter(func(k: String) -> bool: return k.begins_with(prefix) and not lamps[k].lit).size()


## S11-5: the cells of all the lamps that do not burn.
func dark_lamps() -> Array:
	return lamps.values().filter(func(l: Dictionary) -> bool: return not l.lit).map(func(l: Dictionary) -> Vector3i: return l.cell)


## Looks again at lamp `key`: a light block in its cell lights it.
func _check_lamp(key: String, live: bool) -> void:
	var lamp: Dictionary = lamps[key]
	var lit: bool = building != null and light_data != null and light_data.gives_light(building.block_at(lamp.cell))
	if lit == lamp.lit:
		return
	lamp.lit = lit
	if lamp.has("small"):
		if lit and live:
			celebrate(self, Vector3(lamp.cell) + Vector3(0.5, 0.6, 0.5))
	elif lit:
		var light := LighthouseLight.new()
		light.hour = hour
		light.position = Vector3(lamp.cell) + Vector3(0.5, 0.6, 0.5)
		add_child(light)
		_lamp_lights[key] = light
		if live:
			celebrate(self, light.position)
	elif _lamp_lights.has(key):
		(_lamp_lights[key] as Node).queue_free()
		_lamp_lights.erase(key)
	lamp_changed.emit(key, lit, live)


## S14-2: the light of lighthouse `key`, if it burns.
func light_of(key: String) -> LighthouseLight:
	return _lamp_lights.get(key) as LighthouseLight


## HOST. The chests the player with ID `pid` has emptied, sorted.
func keys_of(pid: String) -> Array:
	var keys := finders.keys().filter(func(k: String) -> bool: return (finders[k].by as Array).has(pid))
	keys.sort()
	return keys


## HOST. Who has had what, for the save.
func to_save() -> Dictionary:
	return finders.duplicate(true)


## HOST. Takes to_save()'s data, skipping anything malformed, and shows the local player's chests open.
func load_saved(d: Variant) -> void:
	finders = {}
	if d is Dictionary:
		for key: Variant in d:
			var who: Variant = d[key]
			# (A far place's chest may not be built yet: it is remembered, and shown open once it is.)
			if not key is String or not (spots.has(key) or Regions.is_place_key(key) or (key as String).begins_with(STORY_KEYS)) or not who is Dictionary \
					or not (who as Dictionary).get("by") is Array:
				continue
			var by: Array = []
			for pid: Variant in who["by"]:
				if pid is String and (GameSettings.is_valid_id(pid) or pid == NO_ID) and not by.has(pid) and by.size() < MAX_FINDERS:
					by.append(pid)
			if not by.is_empty():
				finders[key] = {"first": str(who.get("first", "")).left(MultiplayerManager.MAX_NAME_LENGTH), "by": by}
	load_opened(keys_of(_player_id(BuildingController.LOCAL_PLAYER_ID)))


## Keys of the chests the local player has emptied, sorted.
func opened_keys() -> Array:
	var keys := opened.keys()
	keys.sort()
	return keys


## Marks chests as emptied by the local player (from the save, or the host's chest_state).
func load_opened(keys: Array) -> void:
	for k: Variant in keys:
		# (A far place's chest may not be built yet: it is remembered, and shown open once it is.)
		if k is String and (spots.has(k) or Regions.is_place_key(k) or (k as String).begins_with(STAR_KEYS) or (k as String).begins_with(STORY_KEYS)):
			_mark_opened(k)


## Light shone at `origin` (every peer, from ElementSync): carvings within `light_range` glow for
## REVEAL_SECONDS. Returns the keys of the carvings it reached.
func reveal_near(origin: Vector3, light_range: float) -> Array:
	var out: Array = []
	for key: String in spots:
		if (spots[key].type == "inscription" or is_hidden(key)) and (spots[key].center as Vector3).distance_to(origin) <= light_range:
			out.append(key)
			var was := revealed.has(key)
			revealed[key] = REVEAL_SECONDS
			_set_glow(key, 1.0)
			if not was:
				inscription_revealed.emit(key)
	return out


## True if only the Dawn Lens shows spot `key` (S5-36; chests too, S6-23).
func is_hidden(key: String) -> bool:
	return spots[key].marker.get("hidden", false)


## S6-23: the nearest place within `reach` of `at` where something hidden waits that this player has not had or seen just now, or "".
func hidden_near(at: Vector3, reach: float) -> String:
	var best := ""
	for key: String in spots:
		if is_hidden(key) and not revealed.has(key) and not opened.has(key):
			var d := (spots[key].center as Vector3).distance_to(at)
			if d <= reach:
				reach = d
				best = key
	return best.get_base_dir()


func _look_in_background(key: String) -> void:
	var job := {"stop": false, "ground": {}}
	var cells := RepairCheck.square_cells(repairs[key].origin, repairs[key].marker)
	var generated: Callable = building.edit_log.terrain_getter
	job["task"] = WorkerThreadPool.add_task(func() -> void:
		for at in cells:
			if job.stop:
				return
			job.ground[at] = generated.call(at), false, "an old square")
	_jobs[key] = job


func _exit_tree() -> void:
	for key: String in _jobs:
		_jobs[key].stop = true
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
	_jobs.clear()


func _process(delta: float) -> void:
	for key: String in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[key].task):
			WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
			repairs[key].ground = _jobs[key].ground
			_jobs.erase(key)
			_check_repair(key, false)
	if _shown_gaps != "":
		_fade_gaps(delta)
	_since_repairs += delta
	if _since_repairs >= REPAIR_SECONDS:
		_since_repairs = 0.0
		check_repairs()
	for key: String in revealed.keys():
		revealed[key] -= delta
		if revealed[key] <= 0.0:
			revealed.erase(key)
			_set_glow(key, 0.0)
		elif revealed[key] < 5.0:
			_set_glow(key, revealed[key] / 5.0)  # fades out


## True if every one of `cells` holds something solid (a full block, a slab or a stair: something to
## walk on). `block_at`: Callable(Vector3i) -> int.
static func is_rebuilt(cells: Array, block_at: Callable) -> bool:
	for c: Vector3i in cells:
		if not BuildingController.is_solid(int(block_at.call(c))):
			return false
	return not cells.is_empty()


## Looks again at the buildings somebody has built at since the last time.
func check_repairs() -> void:
	for key: String in _to_check.keys():
		_check_repair(key, true)
	_to_check.clear()


func _check_repair(key: String, live: bool) -> void:
	if building == null or _jobs.has(key):  # (it is looked at when the job is done)
		return
	var r: Dictionary = repairs[key]
	var ground: Dictionary = r.ground
	var block_at := func(at: Vector3i) -> int:
		var id := building.edit_log.get_block(at)
		if id != WorldEditLog.NO_EDIT:
			return id
		if not ground.has(at):  # (working out the generated block is slow, and it never changes)
			ground[at] = building.block_at(at)
		return ground[at]
	var is_light := func(id: int) -> bool: return light_data != null and light_data.gives_light(id)
	var gaps := {}
	var counts := {}
	if r.marker.get("what") == "square":
		r.missing = RepairCheck.square_missing(r.origin, r.marker, block_at, _placed_around(r.origin, r.size), is_light, gaps, counts)
	else:
		r.missing = RepairCheck.missing(r.origin, r.size, r.marker, block_at, is_light, gaps, counts)
	r["gaps"] = gaps
	r["counts"] = counts
	if key == _shown_gaps:
		_mark_gaps()
	r.changes += 1
	var was: bool = r.done
	r.done = (r.missing as Array).is_empty()
	if r.done != was:  # (also for one a player comes near that was mended before)
		repair_changed.emit(key)
	if r.done and not was and live and not _celebrated.has(key):
		_celebrated[key] = true
		celebrate(self, Vector3(r.cell) + Vector3(0.5, 0.5, 0.5))
		repaired.emit(key)


## What players changed in and around the box at `origin` of `size`: {Vector3i: block id}.
func _placed_around(origin: Vector3i, size: Vector3i) -> Dictionary:
	var out := {}
	var from := Vector3i((Vector3(origin) / WorldEditLog.CHUNK_SIZE).floor())
	var to := Vector3i((Vector3(origin + size) / WorldEditLog.CHUNK_SIZE).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				out.merge(building.edit_log.chunk_edits(Vector3i(x, y, z)))
	return out


## The books that can be read at `place` from now on: [{id, center: Vector3, title, text (string keys)}] (S5-32).
func set_books(place: String, books: Array[Dictionary]) -> void:
	for key: String in spots.keys():
		if spots[key].type == "book" and spots[key].place == place:
			spots.erase(key)
	for b: Dictionary in books:
		spots[b.id] = {"key": b.id, "type": "book", "place": place, "marker": {"title": b.title, "text": b.text}, "center": b.center}


## S9-1: marks the places that still want a block at the building note `note_key` belongs to, for GAP_SECONDS (only for this
## player). Returns how many there are.
func show_gaps(note_key: String) -> int:
	_hide_gaps()
	if not spots.has(note_key) or spots[note_key].marker.get("mends") == false or spots[note_key].type != "note":
		return 0
	for key: String in repairs:
		if note_key.get_base_dir() == key.get_base_dir() and not repairs[key].done:
			_shown_gaps = key
			_gaps_left = GAP_SECONDS
			return _mark_gaps()
	return 0


## The cells marked now.
func gap_cells() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for part: String in repairs.get(_shown_gaps, {}).get("gaps", {}):
		out.append_array(repairs[_shown_gaps].gaps[part])
	return out


func _mark_gaps() -> int:
	var cells := gap_cells()
	if _gap_marks == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true  # (seen through snow, roofs and walls: that is what it is for)
		mat.disable_fog = true
		mat.albedo_color = GAP_COLOR
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.86
		box.material = mat
		_gap_marks = MultiMeshInstance3D.new()
		_gap_marks.multimesh = MultiMesh.new()
		_gap_marks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_gap_marks.multimesh.mesh = box
		var post := BoxMesh.new()
		post.size = Vector3(0.1, 6.0, 0.1)
		post.material = mat
		var posts := MultiMeshInstance3D.new()
		posts.name = "Posts"
		posts.multimesh = MultiMesh.new()
		posts.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		posts.multimesh.mesh = post
		posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gap_marks.add_child(posts)
		_gap_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_gap_marks)
	_gap_marks.multimesh.instance_count = cells.size()
	for i in cells.size():
		_gap_marks.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(cells[i]) + Vector3.ONE * 0.5))
	var over := (_gap_marks.get_node("Posts") as MultiMeshInstance3D).multimesh
	over.instance_count = cells.size() if cells.size() <= FEW_GAPS else 0
	for i in over.instance_count:
		over.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(cells[i]) + Vector3(0.5, 3.9, 0.5)))
	return cells.size()


func _hide_gaps() -> void:
	_shown_gaps = ""
	if _gap_marks != null:
		_gap_marks.queue_free()
		_gap_marks = null


func _fade_gaps(delta: float) -> void:
	_gaps_left -= delta
	if _gaps_left <= 0.0 or repairs.get(_shown_gaps, {}).get("done", true):
		_hide_gaps()
	elif _gap_marks != null:
		var beat := 0.75 + 0.25 * sin(_gaps_left * 4.0)
		((_gap_marks.multimesh.mesh as BoxMesh).material as StandardMaterial3D).albedo_color.a = GAP_COLOR.a * beat * minf(1.0, _gaps_left / 3.0)


## The text of note `spot`. In a building that needs repairing, what is still missing is pencilled underneath.
func note_text(spot: Dictionary) -> String:
	if spot.marker.has("body"):
		return str(spot.marker.body)  # (S6-4: a trail's, put together already)
	var text := Strings.t(str(spot.marker.get("text", "")))
	if spot.type != "note":
		return text
	for key: String in repairs:
		if str(spot.key).get_base_dir() != key.get_base_dir() or repairs[key].done or spot.marker.get("mends") == false:
			continue
		var parts := PackedStringArray()
		for part: String in repairs[key].missing:
			var part_key := "repair.missing." + part
			var words: Variant = repairs[key].marker.get("words")
			if words is Dictionary and words.has(part):
				part_key = str(words[part])
			parts.append(Strings.t(part_key))
		text += "\n\n" + Strings.t("repair.missing", {"parts": ", ".join(parts)})
		if not (repairs[key].get("gaps", {}) as Dictionary).is_empty():
			text += "\n\n" + Strings.t("repair.gaps")
	return text


## How many blocks of ruin `key` are still open (S11-1).
func rebuild_left(key: String) -> int:
	return (rebuilds[key].cells as Array).filter(func(c: Vector3i) -> bool: return not BuildingController.is_solid(building.block_at(c))).size()


## Where ruin `key` is (the middle of its cells), for effects and the /rebuild command.
func rebuild_center(key: String) -> Vector3:
	var sum := Vector3.ZERO
	var cells: Array = rebuilds[key].cells
	for c: Vector3i in cells:
		sum += Vector3(c) + Vector3(0.5, 0.5, 0.5)
	return sum / maxf(1.0, cells.size())


func _add_rebuild(p: StructurePlacer.Placement, m: Dictionary) -> void:
	var key := "%s/%s" % [p.id, str(m.get("id", ""))]
	var cells: Array[Vector3i] = []
	var raw: Variant = m.get("cells", [])
	for c: Variant in (raw as Array if raw is Array else []):
		if c is Array and (c as Array).size() == 3:
			var cell := p.to_world(Vector3i(JsonUtil.int_or(c[0], 0), JsonUtil.int_or(c[1], 0), JsonUtil.int_or(c[2], 0)))
			cells.append(cell)
			_rebuild_cells[cell] = key
	rebuilds[key] = {"key": key, "marker": m, "cells": cells, "done": false, "note_cell": p.to_world(m.pos),
		"kind": p.structure.id, "along_x": p.structure.size.x >= p.structure.size.z}


## Looks again at ruin `key`. Rebuilt: its note appears (and, when `live`, the celebration plays the
## first time this session). Broken again: the note goes until it is mended.
func _check_rebuild(key: String, live: bool) -> void:
	var r: Dictionary = rebuilds[key]
	var done := building != null and is_rebuilt(r.cells, building.block_at)
	if done == r.done:
		return
	r.done = done
	if done:
		var cell: Vector3i = r.note_cell
		spots[key] = {"key": key, "type": "note", "marker": r.marker, "center": Vector3(cell) + Vector3(0.5, 0.25, 0.5)}
		var note := _make_note(cell)
		_rebuild_notes[key] = note
		add_child(note)
		if live and not _celebrated.has(key):
			_celebrated[key] = true
			celebrate(self, rebuild_center(key))
			rebuilt.emit(key)
	else:
		spots.erase(key)
		if _rebuild_notes.has(key):
			(_rebuild_notes[key] as Node).queue_free()
			_rebuild_notes.erase(key)


## A chime and golden sparkles rising at `at`, under node `on`.
static func celebrate(on: Node, at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0, 0.8, 0)
	on.add_child(root)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 90
	p.lifetime = 3.0
	p.explosiveness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.0, 0.3, 2.0)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.2, 0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.9, 0.55)
	mesh.material = mat
	p.mesh = mesh
	root.add_child(p)
	p.emitting = true
	var sound := AudioStreamPlayer3D.new()
	sound.stream = BlockSfx.chime()
	sound.unit_size = 12.0
	root.add_child(sound)
	if sound.is_inside_tree():
		sound.play()
	if on.is_inside_tree():
		on.get_tree().create_timer(3.5).timeout.connect(root.queue_free)
	else:
		root.queue_free()

# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_open_chest(key: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null or not mm.players.has(sender):
		return
	var r := handle_open(sender, key)
	_send(sender, &"chest_result", [str(key), str(r.error), r.items, str(r.first)])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func chest_result(key: String, error: String, items: Dictionary, first: String) -> void:
	receive_result(key, error, items, first)


## H -> C, on join.
@rpc("authority", "call_remote", "reliable")
func chest_state(keys: Array) -> void:
	if building == null:
		_pending_opened = keys  # the world is still starting
	else:
		load_opened(keys)


# --- Internals ---

func _mark_opened(key: String) -> void:
	if opened.has(key):
		return
	opened[key] = true
	_show_open(key)
	chest_changed.emit(key)


func _show_open(key: String) -> void:
	var lid: Node3D = _lids.get(key)
	if lid != null:
		lid.rotation.x = -1.9  # tipped back on its hinge


static func _loot(marker: Dictionary) -> Dictionary:
	var out := {}
	var loot: Variant = marker.get("loot")
	if loot is Dictionary:
		for item: Variant in loot:
			var n := JsonUtil.int_or(loot[item], 0)
			if item is String and n > 0:
				out[item] = n
	return out


## HOST. The ID of the player `peer`, or "".
func _player_id(peer: int) -> String:
	var id := str(_player(peer).get("id", ""))
	return NO_ID if id == "" and peer == BuildingController.LOCAL_PLAYER_ID else id


func _player_name(peer: int) -> String:
	return str(_player(peer).get("name", ""))


func _player(peer: int) -> Dictionary:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm.players.get(peer, {}) if mm != null else {}


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


## A small wooden chest with iron bands, sitting in the cell (no collision: it never blocks a path).
func _make_chest(key: String, cell: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.33, 0.18)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.25, 0.25, 0.27)
	iron.metallic = 0.6
	iron.roughness = 0.4
	var body := _box(Vector3(0.8, 0.45, 0.55), wood)
	body.position.y = 0.225
	root.add_child(body)
	for x in [-0.3, 0.3]:
		var band := _box(Vector3(0.06, 0.47, 0.57), iron)
		band.position = Vector3(x, 0.225, 0)
		root.add_child(band)
	var hinge := Node3D.new()  # the lid turns about the back edge
	hinge.position = Vector3(0, 0.45, -0.275)
	root.add_child(hinge)
	var lid := _box(Vector3(0.82, 0.16, 0.57), wood)
	lid.position = Vector3(0, 0.08, 0.285)
	hinge.add_child(lid)
	var latch := _box(Vector3(0.1, 0.12, 0.04), iron)
	latch.position = Vector3(0, 0.02, 0.58)
	hinge.add_child(latch)
	_lids[key] = hinge
	if is_hidden(key):  # S6-23: there only while the light of the Dawn Lens lies on it, and shining a little
		root.visible = false
		wood.albedo_color = Color(0.72, 0.56, 0.3)
		wood.emission_enabled = true
		wood.emission = Color(1.0, 0.8, 0.4)
		wood.emission_energy_multiplier = 0.25
		_chests[key] = root
	return root


## A sheet of old paper lying on the floor, slightly askew, held down by a pebble.
func _make_note(cell: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	root.rotation.y = 0.35
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.9, 0.85, 0.7)
	paper.emission_enabled = true  # a faint glow so it is found in the dim room
	paper.emission = Color(0.9, 0.85, 0.7)
	paper.emission_energy_multiplier = 0.25
	var sheet := _box(Vector3(0.42, 0.015, 0.55), paper)
	sheet.position.y = 0.01
	root.add_child(sheet)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.44, 0.42)
	var pebble := _box(Vector3(0.1, 0.06, 0.08), stone)
	pebble.position = Vector3(0.12, 0.045, -0.18)
	root.add_child(pebble)
	return root


## The direction from the marker cell to the wall the carving is on (default: -z).
static func _wall_dir(m: Dictionary) -> Vector3i:
	var w: Variant = m.get("wall")
	if w is Array and w.size() == 3:
		var v := Vector3i(JsonUtil.int_or(w[0], 0), JsonUtil.int_or(w[1], 0), JsonUtil.int_or(w[2], 0))
		if v.length_squared() == 1:
			return v
	return Vector3i(0, 0, -1)


## Lines of carving on the face of the wall: barely lighter than the stone until light reaches them.
func _make_inscription(key: String, cell: Vector3i, wall: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0.7, 0.5) + Vector3(wall) * 0.495
	root.basis = Basis.looking_at(Vector3(wall))  # -z towards the wall, lines lie on its face
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.61, 0.58)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.88, 0.5)
	mat.emission_energy_multiplier = 0.0
	var widths := [0.7, 0.55, 0.75, 0.4]
	for i in widths.size():
		var line := _box(Vector3(widths[i], 0.035, 0.01), mat)
		line.position = Vector3(0, 0.18 - i * 0.12, 0)
		root.add_child(line)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.5)
	glow.omni_range = 3.0
	glow.light_energy = 0.0
	glow.position = Vector3(0, 0, 0.4)
	root.add_child(glow)
	_glows[key] = [mat, glow, root]
	root.visible = not spots[key].marker.get("hidden", false)
	return root


func _set_glow(key: String, amount: float) -> void:
	if spots[key].type == "chest":
		(_chests[key] as Node3D).visible = amount > 0.0
		return
	var g: Array = _glows.get(key, [])
	if g.is_empty():
		return
	(g[0] as StandardMaterial3D).emission_energy_multiplier = 2.5 * amount
	(g[1] as OmniLight3D).light_energy = 1.2 * amount
	if spots[key].marker.get("hidden", false):
		(g[2] as Node3D).visible = amount > 0.0


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m
