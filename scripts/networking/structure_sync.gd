class_name StructureSync
extends Node3D
## The things inside structures that are not blocks: notes you can read, chests you can open, and
## carvings (inscriptions) that are faint until the Dawn Lens makes them glow (markers in
## data/structures/*.json). Every peer shows them; the HOST decides about chests.
##
##   C -> H   req_open_chest(key)            host checks the chest is full and the player is next to it
##   H -> C   chest_result(key, error, items) to the player who asked ("" and the loot on success)
##   H -> all chest_opened(key)              the chest is empty now: show it open
##   H -> C   chest_state(keys)              every emptied chest, sent to a player who joins
##
## A chest gives its loot once per world, to whoever opens it first, and stays open (saved through
## WorldSaver.opened_chests). Notes need no network: everyone reads the same text from data/strings.json.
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
signal chest_finished(key: String, error: String, items: Dictionary)
## Emitted on every peer when a chest becomes empty (or is loaded empty).
signal chest_changed(key: String)
## Emitted on every peer when light makes a carving glow.
signal inscription_revealed(key: String)
## Emitted on every peer when the last missing block of a ruin is placed (live edits only).
signal rebuilt(key: String)
## Emitted on every peer when a lighthouse's lamp is lit or goes dark (`live`: just now, not from a save).
signal lamp_changed(key: String, lit: bool, live: bool)

## How close (blocks from the chest's centre) a player must be; the host allows a little more for lag.
const REACH := 4.0
const HOST_REACH_SLACK := 1.5
## A faint carving can only be made out from this close; a glowing one from REACH.
const FAINT_REACH := 2.2
## How long a carving glows after light reaches it.
const REVEAL_SECONDS := 90.0

var building: BuildingController
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Every note and chest: key -> {key, type, marker (from the data), center: Vector3 (world space)}.
var spots: Dictionary = {}
## Emptied chests: key -> true.
var opened: Dictionary = {}
## Glowing carvings: key -> seconds left.
var revealed: Dictionary = {}
## Ruins to finish: key -> {key, marker, cells: Array[Vector3i] (world), done: bool, note_cell: Vector3i}.
var rebuilds: Dictionary = {}

## Lighthouse lamps: key -> {key, marker, cell: Vector3i, lit: bool}.
var lamps: Dictionary = {}
## Which blocks give light. Unset: no lamp can be lit.
var light_data: BlockLightData
## Callable() -> float: the hour of day, for the lamps' beams.
var hour: Callable
## Callable(lock: String) -> bool: whether the puzzle a chest is sealed by is solved.
var unlocked: Callable

var _lamp_lights: Dictionary = {}  # key -> LighthouseLight
var _lids: Dictionary = {}  # key -> Node3D (the chest's lid)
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
			if _rebuild_cells.has(pos):
				_check_rebuild(_rebuild_cells[pos], true))
	load_opened(_pending_opened)
	_pending_opened = []
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: _send(id, &"chest_state", [opened_keys()]))


## Builds the notes, chests and carvings of structure `p` (once: again does nothing). setup() adds those
## near spawn; FarPlaces adds those of the wider world (S5-2) when a player comes near, on every peer.
## A chest that is already empty (from a save, or the host) is shown open.
func add_placement(p: StructurePlacer.Placement) -> void:
	if _placed.has(p.id):
		return
	_placed[p.id] = true
	for m in p.structure.markers:
		if m.type == "rebuild":
			_add_rebuild(p, m)
			continue
		if m.type == "lamp":
			var lamp := "%s/%s" % [p.id, str(m.get("id", ""))]
			var at := p.to_world(m.pos)
			lamps[lamp] = {"key": lamp, "marker": m, "cell": at, "lit": false}
			spots[lamp] = {"key": lamp, "type": "lamp", "marker": m, "cell": at, "center": Vector3(at) + Vector3(0.5, 0.3, 0.5)}
			_check_lamp(lamp, false)
			continue
		if not m.type in ["chest", "note", "inscription"]:
			continue
		var key := "%s/%s" % [p.id, str(m.get("id", ""))]
		var cell := p.to_world(m.pos)
		if m.has("lock"):
			m = m.duplicate()
			m["lock"] = "%s/%s" % [p.id, str(m.lock)]  # (this place's own puzzle)
		if m.type == "inscription":
			var wall := _wall_dir(m)
			spots[key] = {"key": key, "type": m.type, "marker": m, "center": Vector3(cell) + Vector3(0.5, 0.7, 0.5) + Vector3(wall) * 0.48}
			add_child(_make_inscription(key, cell, wall))
			continue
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
		var center: Vector3 = spots[key].center
		var v := center - from
		var d := v.dot(forward)
		var reach := FAINT_REACH if spots[key].type == "inscription" and not revealed.has(key) else REACH
		if d < 0.0 or d > reach or (v - forward * d).length() > 0.6 or d >= best_d:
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
		chest_finished.emit(key, str(r.error), r.items)
	else:
		_send(1, &"req_open_chest", [key])


## HOST. Opens chest `key` for `sender` if it is still full, they stand next to it and their pack
## has room for everything in it. Returns {ok, error, items}.
func handle_open(sender: int, key: Variant) -> Dictionary:
	if building == null or not key is String:
		return {"ok": false, "error": "malformed", "items": {}}
	var spot: Dictionary = spots.get(key, {})
	if spot.is_empty() or spot.type != "chest":
		return {"ok": false, "error": "unknown", "items": {}}
	if opened.has(key):
		return {"ok": false, "error": "opened", "items": {}}
	if is_sealed(key):
		return {"ok": false, "error": "sealed", "items": {}}
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(sender)
	if body == null or inv == null:
		return {"ok": false, "error": "no_player", "items": {}}
	# Measured from the player's chest height, so standing beside it or on the block above counts.
	if (body.global_position + Vector3(0, 1, 0)).distance_to(spot.center) > REACH + HOST_REACH_SLACK:
		return {"ok": false, "error": "too_far", "items": {}}
	var loot := _loot(spot.marker)
	var sim := inv.duplicate_inventory()
	for item: String in loot:
		if sim.add(item, int(loot[item])) > 0:
			return {"ok": false, "error": "no_space", "items": {}}
	for item: String in loot:
		inv.add(item, int(loot[item]))
	_mark_opened(key)
	for id in _clients():
		_send(id, &"chest_opened", [key])
	return {"ok": true, "error": "", "items": loot}


## True if chest `key` waits for its puzzle to be solved.
func is_sealed(key: String) -> bool:
	var lock: Variant = spots[key].marker.get("lock") if spots.has(key) else null
	return lock is String and not (unlocked.is_valid() and unlocked.call(lock))


## Looks again at lamp `key`: a light block in its cell lights it.
func _check_lamp(key: String, live: bool) -> void:
	var lamp: Dictionary = lamps[key]
	var lit: bool = building != null and light_data != null and light_data.gives_light(building.block_at(lamp.cell))
	if lit == lamp.lit:
		return
	lamp.lit = lit
	if lit:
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


## Keys of every emptied chest, sorted (saved with the world).
func opened_keys() -> Array:
	var keys := opened.keys()
	keys.sort()
	return keys


## Marks chests from a save (or the host's chest_state) as emptied.
func load_opened(keys: Array) -> void:
	for k: Variant in keys:
		# (A far place's chest may not be built yet: it is remembered, and shown open once it is.)
		if k is String and (spots.has(k) or Regions.is_place_key(k)):
			_mark_opened(k)


## Light shone at `origin` (every peer, from ElementSync): carvings within `light_range` glow for
## REVEAL_SECONDS. Returns the keys of the carvings it reached.
func reveal_near(origin: Vector3, light_range: float) -> Array:
	var out: Array = []
	for key: String in spots:
		if spots[key].type == "inscription" and (spots[key].center as Vector3).distance_to(origin) <= light_range:
			out.append(key)
			var was := revealed.has(key)
			revealed[key] = REVEAL_SECONDS
			_set_glow(key, 1.0)
			if not was:
				inscription_revealed.emit(key)
	return out


func _process(delta: float) -> void:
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
	rebuilds[key] = {"key": key, "marker": m, "cells": cells, "done": false, "note_cell": p.to_world(m.pos)}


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
	_send(sender, &"chest_result", [str(key), str(r.error), r.items])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func chest_result(key: String, error: String, items: Dictionary) -> void:
	chest_finished.emit(key, error, items)


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func chest_opened(key: String) -> void:
	if building == null:
		_pending_opened.append(key)
	else:
		_mark_opened(key)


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


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	var out: Array = []
	if mm != null:
		for id: int in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	return out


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
	_glows[key] = [mat, glow]
	return root


func _set_glow(key: String, amount: float) -> void:
	var g: Array = _glows.get(key, [])
	if g.is_empty():
		return
	(g[0] as StandardMaterial3D).emission_energy_multiplier = 2.5 * amount
	(g[1] as OmniLight3D).light_energy = 1.2 * amount


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m
