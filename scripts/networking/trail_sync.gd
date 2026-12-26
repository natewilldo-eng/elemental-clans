class_name TrailSync
extends Node3D
## S6-4: brings the scavenger trails (Trails) to life: the posts with their notes, and the buried chest at the end.
## How far a trail has been followed is shared by everyone in the world, so a family follows one together: whoever reads
## a note makes the next post appear for all. The chest gives every player their own finds (StructureSync). The HOST decides.
##
##   C -> H   req_trails()                  my world is ready
##   C -> H   req_read(id, note)            I have read that note; the host checks they stand by it and it is the newest
##   H -> C   trail_state(states)           {id: how many of its notes have been read}, on joining
##   H -> C   trail_read(id, count, name)   someone has just read a note
##
## The keys of its notes and chest in StructureSync are "<id>/trail/note<i>" and "<id>/trail/chest".

## On every peer: someone has just read the newest note of trail `id`. `player`: their name.
signal moved_on(id: String, player: String)
## On every peer: what is known of the trails has changed.
signal changed

const REACH := 170.0
const CHECK_SECONDS := 1.0
const READ_REACH := StructureSync.REACH + StructureSync.HOST_REACH_SLACK
const MAX_SAVED := 500
## How far a post looks for the ground, if that has been dug or built on.
const SETTLE := 48

var world_seed := 0
var is_host := true
var building: BuildingController
var structures: StructureSync
## Callable() -> Dictionary: peer -> Node3D, the players' bodies.
var bodies: Callable
## Optional (tests), as in the other syncs.
var transport: Callable
## Id -> how many notes have been read, for every trail begun.
var states: Dictionary = {}
## Id -> the trail (Trails), once it is worked out ({}: there is none).
var known: Dictionary = {}
## True: trails are worked out on a worker thread. False: at once (tests).
var in_background := false

var _jobs: Dictionary = {}  # id -> the task that works it out
var _stop := {"now": false}  # shared with the tasks: those not begun yet do nothing
var _posts: Dictionary = {}  # key of a note -> {at: Vector3i, node: Node3D}
var _columns: Dictionary = {}  # Vector2i -> key of the note whose post stands there
var _marks: Dictionary = {}  # Vector3i (the block they lie on) -> the pebbles
var _since := CHECK_SECONDS


func setup(p_seed: int, p_building: BuildingController, p_structures: StructureSync, host_mode: int, saved: Variant = null) -> void:
	world_seed = p_seed
	building = p_building
	structures = p_structures
	is_host = host_mode == 1
	building.block_changed.connect(func(pos: Vector3i, _old: int, _new: int) -> void:
		if _marks.has(pos) and not _solid(pos):  # (dug up)
			(_marks[pos] as Node).queue_free()
			_marks.erase(pos)
		var key: Variant = _columns.get(Vector2i(pos.x, pos.z))
		if key != null:
			_settle(key))
	if is_host:
		load_saved(saved)
	else:
		_send(1, &"req_trails", [])


func _process(delta: float) -> void:
	for id: String in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[id]):
			WorkerThreadPool.wait_for_task_completion(_jobs[id])
			_jobs.erase(id)
			_learn(id)
	_since += delta
	if _since < CHECK_SECONDS or not bodies.is_valid():
		return
	_since = 0.0
	for body: Node3D in (bodies.call() as Dictionary).values():
		wake_near(body.global_position)


func _exit_tree() -> void:
	_stop.now = true
	for id: String in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[id])
	_jobs.clear()


## Every trail that may pass near `pos` comes to life.
func wake_near(pos: Vector3) -> void:
	for id in Trails.ids_near(Vector2(pos.x, pos.z), REACH):
		_wake(id)


func _wake(id: String) -> void:
	if known.has(id) or _jobs.has(id):
		return
	if in_background:
		var s := world_seed
		var stop := _stop
		_jobs[id] = WorkerThreadPool.add_task(func() -> void:
			if not stop.now:
				Trails.by_id(s, id), false, "a trail")
	else:
		_learn(id)


func _learn(id: String) -> void:
	known[id] = Trails.by_id(world_seed, id)
	_show(id)
	if states.has(id):
		changed.emit()


# --- Host -----------------------------------------------------------------------------------------

## The player here has opened note `key` (any note: others are left alone).
func read(key: String) -> void:
	var parts := key.split("/")
	if parts.size() != 3 or not known.has(parts[0]) or not parts[2].begins_with("note"):
		return
	var i := parts[2].trim_prefix("note").to_int()
	if i != int(states.get(parts[0], 0)):
		return  # (read before)
	if is_host:
		handle_read(BuildingController.LOCAL_PLAYER_ID, parts[0], i)
	else:
		_send(1, &"req_read", [parts[0], i])


## HOST. `sender` has read note `i` of trail `id`. Returns "" or why that does not count.
func handle_read(sender: int, id: Variant, i: Variant) -> String:
	if not id is String or not i is int or not Trails.is_id(id):
		return "malformed"
	var body: Variant = (bodies.call() as Dictionary).get(sender) if bodies.is_valid() else null
	if not body is Node3D:
		return "no_player"
	var pos := (body as Node3D).global_position
	if not known.has(id):
		if not Trails.ids_near(Vector2(pos.x, pos.z), 0.0).has(id):
			return "far"
		_learn(id)  # (they were quicker than the worker thread)
	var trail: Dictionary = known[id]
	if trail.is_empty() or i != int(states.get(id, 0)) or i >= (trail.stops as Array).size():
		return "unknown"
	if (pos + Vector3(0, 1, 0)).distance_to(structures.spots[note_key(id, i)].center) > READ_REACH:
		return "far"
	if states.size() >= MAX_SAVED and not states.has(id):
		return "unknown"
	var player := structures._player_name(sender)
	for peer in _others():
		_send(peer, &"trail_read", [id, i + 1, player])
	_take_read(id, i + 1, player)
	return ""


func _take_read(id: String, count: int, player: String) -> void:
	states[id] = count
	_wake(id)
	_show(id)
	moved_on.emit(id, player)
	changed.emit()


func to_save() -> Dictionary:
	return states.duplicate()


func load_saved(d: Variant) -> void:
	if not d is Dictionary:
		return
	for id: Variant in d:
		var n := JsonUtil.int_or(d[id], 0)
		if id is String and Trails.is_id(id) and n > 0 and n <= Trails.MOST and states.size() < MAX_SAVED:
			states[id] = n
			_wake(id)
			_show(id)
	changed.emit()


# --- What there is to see -------------------------------------------------------------------------

static func note_key(id: String, i: int) -> String:
	return "%s/trail/note%d" % [id, i]


static func chest_key(id: String) -> String:
	return id + "/trail/chest"


## The trails somebody has begun, as far as they are known here: [{id, name, clue, done (this player has had the chest)}].
func begun() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in states:
		var trail: Dictionary = known.get(id, {})
		if not trail.is_empty():
			out.append({"id": id, "name": Trails.name_of(trail), "clue": Trails.clue(trail, int(states[id]) - 1), "done": structures.opened.has(chest_key(id))})
	return out


## S12-6: where the trails somebody has begun go on: the next post of each, or its chest if this player has not had that.
func next_places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id: String in states:
		var trail: Dictionary = known.get(id, {})
		if trail.is_empty():
			continue
		var n := int(states[id])
		if n < (trail.stops as Array).size():
			out.append(Vector3(trail.stops[n].at) + Vector3(0.5, 0.5, 0.5))
		elif not structures.opened.has(chest_key(id)):
			out.append(Vector3(trail.chest) + Vector3(0.5, 2.5, 0.5))
	return out


## Shows the posts of trail `id` up to the first unread note, and the chest once all of them are read.
func _show(id: String) -> void:
	var trail: Dictionary = known.get(id, {})
	if trail.is_empty():
		return
	var stops: Array = trail.stops
	var count := mini(int(states.get(id, 0)), stops.size())
	for i in mini(count + 1, stops.size()):
		var key := note_key(id, i)
		if _posts.has(key):
			continue
		var at: Vector3i = stops[i].at
		var node := _make_post(Trails.color_of(trail))
		_posts[key] = {"at": at, "node": node}
		_columns[Vector2i(at.x, at.z)] = key
		structures.spots[key] = {"key": key, "type": "note", "center": Vector3.ZERO,
			"marker": {"title": "trail.title", "body": Trails.note(trail, i)}}
		add_child(node)
		_settle(key)
	if count == stops.size() and not structures.spots.has(chest_key(id)):
		var cell: Vector3i = trail.chest
		_make_mark(cell + Vector3i(0, 2, 0))
		for n in SETTLE:  # (the ground has been dug away)
			if _solid(cell) or _solid(cell + Vector3i.DOWN):
				break
			cell.y -= 1
		var s := Structure.new()
		s.id = "trail"
		s.size = Vector3i.ONE
		s.markers = [{"type": "chest", "id": "chest", "pos": Vector3i.ZERO, "loot": Trails.data().loot, "tool": Trails.data().tools[trail.tool]}]
		structures.add_placement(StructurePlacer._placement(id + "/trail", s, cell))


func _solid(cell: Vector3i) -> bool:
	return BuildingController.is_solid(building.block_at(cell))


## Stands the post of `key` on the ground as it is now (dug away or built on).
func _settle(key: String) -> void:
	var cell: Vector3i = _posts[key].at
	if _solid(cell):
		for n in SETTLE:
			cell.y += 1
			if not _solid(cell):
				break
	else:
		for n in SETTLE:
			if _solid(cell + Vector3i.DOWN):
				break
			cell.y -= 1
	(_posts[key].node as Node3D).position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	structures.spots[key].center = Vector3(cell) + Vector3(0.5, 0.95, 0.5)


## A weathered post with a paper pinned to it and a bright ribbon at the top.
static func _make_post(color: Color) -> Node3D:
	var root := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.33, 0.22)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.93, 0.88, 0.74)
	paper.emission_enabled = true
	paper.emission = paper.albedo_color
	paper.emission_energy_multiplier = 0.2
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = color
	cloth.emission_enabled = true  # (seen from a way off, also at dusk)
	cloth.emission = color
	cloth.emission_energy_multiplier = 0.35
	var parts: Array[Array] = [
		[Vector3(0.14, 1.5, 0.14), Vector3(0, 0.75, 0), Vector3.ZERO, wood],
		[Vector3(0.34, 0.42, 0.02), Vector3(0, 0.98, 0.085), Vector3(0, 0, 0.06), paper],
		[Vector3(0.34, 0.42, 0.02), Vector3(0, 0.98, -0.085), Vector3(0, 0, -0.05), paper],
		[Vector3(0.2, 0.1, 0.2), Vector3(0, 1.36, 0), Vector3.ZERO, cloth],
		[Vector3(0.09, 0.5, 0.02), Vector3(0.17, 1.14, 0.02), Vector3(0.1, 0, 0.35), cloth],
		[Vector3(0.09, 0.4, 0.02), Vector3(0.13, 1.17, -0.06), Vector3(-0.15, 0, 0.12), cloth],
		[Vector3(0.62, 0.09, 0.02), Vector3(-0.38, 1.4, 0), Vector3(0, 0.15, -0.12), cloth]]
	for p in parts:
		var box := StructureSync._box(p[0], p[3])
		box.position = p[1]
		box.rotation = p[2]
		root.add_child(box)
	return root


## A few pebbles laid in a cross on the ground at `cell`: here it is.
func _make_mark(cell: Vector3i) -> void:
	for n in SETTLE:
		if _solid(cell + Vector3i.DOWN):
			break
		cell.y -= 1
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0.03, 0.5)
	_marks[cell + Vector3i.DOWN] = root
	add_child(root)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.78, 0.76, 0.7)
	for at: Vector2 in [Vector2.ZERO, Vector2(0.25, 0.25), Vector2(-0.25, 0.25), Vector2(0.25, -0.25), Vector2(-0.25, -0.25)]:
		var pebble := StructureSync._box(Vector3(0.13, 0.05, 0.11), stone)
		pebble.position = Vector3(at.x, 0, at.y)
		pebble.rotation.y = at.angle()
		root.add_child(pebble)


# --- RPCs -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_trails() -> void:
	if is_host and not states.is_empty():
		_send(multiplayer.get_remote_sender_id(), &"trail_state", [states])


@rpc("any_peer", "call_remote", "reliable")
func req_read(id: Variant, i: Variant) -> void:
	if is_host and building != null:
		handle_read(multiplayer.get_remote_sender_id(), id, i)


@rpc("authority", "call_remote", "reliable")
func trail_state(d: Dictionary) -> void:
	load_saved(d)


@rpc("authority", "call_remote", "reliable")
func trail_read(id: String, count: int, player: String) -> void:
	_take_read(id, count, player)


func _others() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return (mm.players.keys() if mm != null and not transport.is_valid() else (bodies.call() as Dictionary).keys()).filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
