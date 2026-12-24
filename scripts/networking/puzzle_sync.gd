class_name PuzzleSync
extends Node3D
## S5-11: the light puzzles in Ruinwood's old city squares. A beam of light falls through the archway;
## standing mirrors can be turned (E or right click) until it reaches a carved stone, which brightens and
## unseals a chest. S7-11: the squares differ (data/light_puzzles.json), and some have prisms and several stones. Anyone can turn them, everybody sees the same, and a solved one stays solved (saved).
## Nothing ever depends on one.
##
##   C -> H   req_puzzles()               my world is ready
##   C -> H   req_turn(key, mirror)       turn that mirror one step; the host checks they stand by it
##   H -> C   puzzle_state(states)        {key: {steps: [..], solved}} of what changed (all of them on joining)
##
## A puzzle needs no blocks of its own: its structure has a "beam" marker (id, pos, dir, layouts: which list of
## data/light_puzzles.json it is from). Its key is "<place>/<beam's id>". A block put in the light's way stops it; taking that away lets it through again.

## On every peer, when a puzzle is solved while this peer is in the game.
signal solved(key: String)
## The local player asked to turn a mirror of a puzzle and could not ("solved" or "far").
signal refused(reason: String)

const REACH := 4.5
const HOST_REACH_SLACK := 1.5
const MAX_SAVED := 500
const LAYOUTS := "res://data/light_puzzles.json"

var is_host := true
var building: BuildingController
var player_for: Callable
## Optional (tests), as in the other syncs.
var transport: Callable
## key -> {beam: cell, dir, mirrors: Array[Vector3i], prisms, stones: the same, start: their steps} of the puzzles near someone.
var puzzles: Dictionary = {}
## key -> {steps: Array, solved: bool}, of every puzzle anyone has touched.
var states: Dictionary = {}

static var _layouts: Dictionary = {}

var _views: Dictionary = {}  # key -> {root, mirrors: Array[Node3D], beam: Node3D, marks: Array[StandardMaterial3D], glows: Array[OmniLight3D]}
var _cells: Dictionary = {}  # cells a beam may cross -> key


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	is_host = host_mode == 1
	building = p_building
	if is_host:
		load_saved(saved)
	else:
		_send(1, &"req_puzzles", [])
	if building != null:
		building.block_changed.connect(func(pos: Vector3i, _old: int, _new: int) -> void:
			if _cells.has(pos):
				_look(_cells[pos]))


## Brings the puzzle of structure `p`, if it has one, to life (on every peer, as someone comes near).
func add_placement(p: StructurePlacer.Placement) -> void:
	for step in steps_for(p):
		step.call()


## S7-7: what add_placement does, in steps to be taken one after another.
func steps_for(p: StructurePlacer.Placement) -> Array[Callable]:
	var out: Array[Callable] = []
	for b in p.structure.markers_of("beam"):
		var key := "%s/%s" % [p.id, b.id]
		if puzzles.has(key):
			continue
		var plan := layout_for(key, str(b.get("layouts", "")))
		if plan.is_empty():
			continue
		var y: int = b.pos.y
		var cells := func(list: Array) -> Array[Vector3i]:
			var found: Array[Vector3i] = []
			for c: Array in list:
				found.append(p.to_world(Vector3i(int(c[0]), y, int(c[1]))))
			return found
		var steps: Array = (plan.mirrors as Array).map(func(m: Array) -> int: return int(m[2]))
		var d: Array = b.get("dir", [0, 0, 1])
		puzzles[key] = {"beam": p.to_world(b.pos), "dir": Vector3i(int(d[0]), 0, int(d[2])), "mirrors": cells.call(plan.mirrors),
			"prisms": cells.call(plan.prisms), "stones": cells.call(plan.stones), "start": steps}
		for x in range(p.origin.x, p.origin.x + p.structure.size.x):
			for z in range(p.origin.z, p.origin.z + p.structure.size.z):
				_cells[Vector3i(x, p.to_world(b.pos).y, z)] = key
		out.append(_make_view.bind(key))
		out.append(_look.bind(key))
	return out


## The puzzles of data/light_puzzles.json called `list`.
static func layouts(list: String) -> Array:
	if _layouts.is_empty():
		_layouts = JsonUtil.read_file(LAYOUTS)
	return _layouts.get(list, [])


## The one that `key` has: always the same, on every peer.
static func layout_for(key: String, list: String) -> Dictionary:
	var all := layouts(list)
	return all[posmod(key.hash(), all.size())] if not all.is_empty() else {}


## How the mirrors of `key` stand now, and whether it is solved.
func state_of(key: String) -> Dictionary:
	var s: Variant = states.get(key)
	var p: Dictionary = puzzles[key]
	if s is Dictionary and s.solved:
		# (Solved before S7-11, when every square had the same puzzle: it stays solved, whatever stands there now.)
		if (s.steps as Array).size() != (p.mirrors as Array).size() or not _shine(p, s.steps, func(_c: Vector3i) -> bool: return false).hit:
			s.steps = LightBeam.solution(p.beam, p.dir, p.mirrors, p.prisms, p.stones)
		return s
	if s is Dictionary and (s.steps as Array).size() == (p.mirrors as Array).size():
		return s
	return {"steps": (puzzles[key].start as Array).duplicate(), "solved": false}


func is_solved(key: String) -> bool:
	return states.has(key) and states[key].solved == true


static func _shine(p: Dictionary, steps: Array, blocked: Callable) -> Dictionary:
	var mirrors := {}
	for i in (p.mirrors as Array).size():
		mirrors[p.mirrors[i]] = steps[i]
	return LightBeam.shine(p.beam, p.dir, mirrors, p.prisms, p.stones, blocked)


## The way the light of `key` goes now (LightBeam.shine).
func light_of(key: String) -> Dictionary:
	return _shine(puzzles[key], state_of(key).steps, func(c: Vector3i) -> bool:
		return building != null and building.block_at(c) != TerrainGenerator.AIR)


## The mirror the camera points at, as a spot {type "mirror", key, index}, or {}.
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := REACH
	for key: String in puzzles:
		for i in (puzzles[key].mirrors as Array).size():
			var center := Vector3(puzzles[key].mirrors[i]) + Vector3(0.5, 0.9, 0.5)
			var v := center - from
			var d := v.dot(forward)
			if d < 0.0 or d > best_d or (v - forward * d).length() > 0.7:
				continue
			if blocked.is_valid() and blocked.call(from, center - forward * 0.1):
				continue
			best = {"type": "mirror", "key": key, "index": i, "solved": is_solved(key)}
			best_d = d
	return best


## The local player turns mirror `index` of `key`.
func request_turn(key: String, index: int) -> void:
	if is_host:
		var error := handle_turn(1, key, index)
		if error != "":
			refused.emit(error)
	elif is_solved(key):
		refused.emit("solved")
	else:
		_send(1, &"req_turn", [key, index])


## HOST. Turns a mirror for `sender`. Returns "" or why not.
func handle_turn(sender: int, key: Variant, index: Variant) -> String:
	if not key is String or not index is int or not puzzles.has(key) or index < 0 or index >= (puzzles[key].mirrors as Array).size():
		return "unknown"
	if is_solved(key):
		return "solved"
	var body: Variant = player_for.call(sender) if player_for.is_valid() else null
	var at := Vector3(puzzles[key].mirrors[index]) + Vector3(0.5, 0.9, 0.5)
	if not body is Node3D or ((body as Node3D).global_position + Vector3(0, 1, 0)).distance_to(at) > REACH + HOST_REACH_SLACK:
		return "far"
	var now := state_of(key).duplicate(true)
	now.steps[index] = posmod(int(now.steps[index]) + 1, 4)
	states[key] = now
	_look(key)
	_tell_all(key)
	return ""


## Draws `key` as it is now. On the host, light that reaches the stone solves it.
func _look(key: String) -> void:
	var light := light_of(key)
	if is_host and light.hit and not is_solved(key):
		var now := state_of(key).duplicate(true)
		now.solved = true
		states[key] = now
		_tell_all(key)
		_celebrate(key)
		solved.emit(key)
	_show(key, light)


func to_save() -> Dictionary:
	return states.duplicate(true)


func load_saved(d: Variant) -> void:
	if d is Dictionary:
		for key: Variant in d:
			_take(key, d[key])


func _take(key: Variant, s: Variant) -> bool:
	if not key is String or not s is Dictionary or not s.get("steps") is Array or not s.get("solved") is bool \
			or not Regions.is_place_key(key) or states.size() >= MAX_SAVED and not states.has(key):
		return false
	var steps: Array = []
	for v: Variant in (s.steps as Array).slice(0, 8):
		steps.append(posmod(JsonUtil.int_or(v, 0), 4))
	states[key] = {"steps": steps, "solved": s.solved}
	return true


# --- RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func req_puzzles() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and _is_joined(sender) and not states.is_empty():
		_send(sender, &"puzzle_state", [states])


@rpc("any_peer", "call_remote", "reliable")
func req_turn(key: Variant, index: Variant) -> void:
	if is_host and _is_joined(multiplayer.get_remote_sender_id()):
		handle_turn(multiplayer.get_remote_sender_id(), key, index)


@rpc("authority", "call_remote", "reliable")
func puzzle_state(new: Variant) -> void:
	if is_host or not new is Dictionary:
		return
	for key: Variant in new:
		var was: bool = key is String and is_solved(key)
		if _take(key, new[key]) and puzzles.has(key):
			_look(key)
			if is_solved(key) and not was:
				_celebrate(key)
				solved.emit(key)


# --- Internals ---

func _tell_all(key: String) -> void:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if transport.is_valid():
		transport.call(0, &"puzzle_state", [{key: states[key]}])
	elif mm != null:
		for id: int in mm.players:
			if id != 1:
				_send(id, &"puzzle_state", [{key: states[key]}])


func _is_joined(id: int) -> bool:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm != null and mm.players.has(id)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


func _make_view(key: String) -> void:
	var p: Dictionary = puzzles[key]
	var root := Node3D.new()
	add_child(root)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.45, 0.36, 0.2)
	bronze.metallic = 0.5
	bronze.roughness = 0.5
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.72, 0.85, 0.9)
	glass.metallic = 0.6
	glass.roughness = 0.12
	glass.emission_enabled = true
	glass.emission = Color(0.6, 0.75, 0.8)
	glass.emission_energy_multiplier = 0.25
	var stands: Array[Node3D] = []
	for c: Vector3i in p.mirrors:
		var foot := StructureSync._box(Vector3(0.5, 0.16, 0.5), bronze)
		foot.position = Vector3(c) + Vector3(0.5, 0.08, 0.5)
		root.add_child(foot)
		var post := StructureSync._box(Vector3(0.1, 0.4, 0.1), bronze)
		post.position = Vector3(c) + Vector3(0.5, 0.3, 0.5)
		root.add_child(post)
		var turn := Node3D.new()
		turn.position = Vector3(c) + Vector3(0.5, 0.95, 0.5)
		root.add_child(turn)
		turn.add_child(StructureSync._box(Vector3(0.86, 0.98, 0.06), bronze))
		turn.add_child(StructureSync._box(Vector3(0.74, 0.86, 0.08), glass))
		stands.append(turn)
	for c: Vector3i in p.prisms:
		root.add_child(_make_prism(c, bronze))
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.6, 0.57, 0.5)
	rock.roughness = 0.9
	var marks: Array[StandardMaterial3D] = []
	var glows: Array[OmniLight3D] = []
	for c: Vector3i in p.stones:
		_make_stone(c, rock, root, marks, glows)
	var beam := Node3D.new()
	root.add_child(beam)
	_views[key] = {"root": root, "mirrors": stands, "beam": beam, "marks": marks, "glows": glows}


## S7-11: a wedge of clear glass on a foot: one edge towards each side, a little rainbow in it.
static func _make_prism(c: Vector3i, bronze: Material) -> Node3D:
	var out := Node3D.new()
	out.position = Vector3(c) + Vector3(0.5, 0, 0.5)
	var foot := StructureSync._box(Vector3(0.6, 0.3, 0.6), bronze)
	foot.position.y = 0.15
	out.add_child(foot)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.45)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.emission_enabled = true
	glass.emission = Color(0.7, 0.85, 1.0)
	glass.emission_energy_multiplier = 0.35
	var block := StructureSync._box(Vector3(0.5, 1.05, 0.5), glass)
	block.position.y = 0.83
	block.rotation.y = PI / 4.0
	out.add_child(block)
	var hues: Array[Color] = [Color(0.95, 0.4, 0.4), Color(0.98, 0.85, 0.4), Color(0.45, 0.85, 0.5), Color(0.45, 0.6, 0.98)]
	for i in hues.size():
		var tint := StandardMaterial3D.new()
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.albedo_color = hues[i]
		var band := StructureSync._box(Vector3(0.24, 0.05, 0.24), tint)
		band.position.y = 0.55 + i * 0.05
		band.rotation.y = PI / 4.0
		out.add_child(band)
	var cap := StructureSync._box(Vector3(0.42, 0.06, 0.42), bronze)
	cap.position.y = 1.38
	cap.rotation.y = PI / 4.0
	out.add_child(cap)
	return out


static func _make_stone(c: Vector3i, rock: Material, root: Node3D, marks: Array[StandardMaterial3D], glows: Array[OmniLight3D]) -> void:
	var stone := StructureSync._box(Vector3(0.7, 1.5, 0.7), rock)
	stone.position = Vector3(c) + Vector3(0.5, 0.75, 0.5)
	root.add_child(stone)
	var mark := StandardMaterial3D.new()  # a carved sun on each face
	mark.albedo_color = Color(0.5, 0.47, 0.4)
	mark.emission_enabled = true
	mark.emission = Color(1.0, 0.82, 0.45)
	mark.emission_energy_multiplier = 0.0
	for k in 4:
		var face := Node3D.new()
		face.position = stone.position + Vector3(0, 0.2, 0)
		face.rotation.y = k * PI / 2.0
		root.add_child(face)
		for r in 4:
			var ray := StructureSync._box(Vector3(0.44, 0.06, 0.02), mark)
			ray.position = Vector3(0, 0, 0.352)
			ray.rotation.z = r * PI / 4.0
			face.add_child(ray)
	var glow := OmniLight3D.new()
	glow.position = stone.position + Vector3(0, 1.0, 0)
	glow.light_color = Color(1.0, 0.85, 0.5)
	glow.omni_range = 7.0
	glow.light_energy = 0.0
	root.add_child(glow)
	marks.append(mark)
	glows.append(glow)


## The yaw a mirror at `step` stands at: its glass faces z at 0, then a quarter of a half turn a step.
static func yaw_of(step: int) -> float:
	return posmod(step, 4) * PI / 4.0


func _show(key: String, light: Dictionary) -> void:
	var v: Dictionary = _views[key]
	var now := state_of(key)
	for i in (v.mirrors as Array).size():
		(v.mirrors[i] as Node3D).rotation.y = yaw_of(int(now.steps[i]))
	var done: bool = now.solved
	for i in (v.marks as Array).size():  # (one that has light while others wait shines a little)
		var has_light: bool = puzzles[key].stones[i] in light.lit
		(v.marks[i] as StandardMaterial3D).emission_energy_multiplier = 2.2 if done else 1.0 if has_light else 0.0
		(v.glows[i] as OmniLight3D).light_energy = 1.4 if done else 0.5 if has_light else 0.0
	for c in (v.beam as Node3D).get_children():
		c.queue_free()
	for line: Array in light.lines:
		var a := Vector3(line[0]) + Vector3(0.5, 0.95, 0.5)
		var b := Vector3(line[1]) + Vector3(0.5, 0.95, 0.5)
		if a.distance_to(b) < 0.1:
			continue
		for wide: float in [0.07, 0.22]:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_color = Color(1.0, 0.86, 0.5, 0.75 if wide < 0.1 else 0.22)
			var along := (b - a).abs()
			var ray := StructureSync._box(Vector3(maxf(along.x, wide), wide, maxf(along.z, wide)), mat)
			ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ray.position = (a + b) * 0.5
			(v.beam as Node3D).add_child(ray)


func _celebrate(key: String) -> void:
	for c: Vector3i in puzzles[key].stones:
		StructureSync.celebrate(self, Vector3(c) + Vector3(0.5, 1.2, 0.5))
