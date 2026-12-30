class_name LightWorks
extends Node3D
## S22-6: doors and lifts that light moves, made of light crystal. The light of a Dawn Lens within REACH, or an arrow of light that strikes them,
## opens the doors and starts the lifts there, and shuts and stops them again. Doors that touch each other go together, so that a gate may be as
## big as one likes. A lift that runs holds up whoever is over it: Space goes up, letting go comes down gently. The HOST changes the blocks (world
## edits); every peer finds the lifts from them and carries its own player (PlayerController.lift).

const REACH := 6.0
## An arrow lights what is this near to where it ends.
const ARROW_REACH := 1.6
const MOST := 96
## How far up a lift carries.
const TALL := 32
const RISE := 6.0
const DRAWN := 60.0

static var SIDES: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]

var building: BuildingController
var is_host := true
## HOST. Callable(cell) -> bool: somebody is in it, so that a door there cannot shut. Optional.
var taken: Callable
## Every peer. Where each of them is: cell -> its block.
var cells: Dictionary = {}

var _beams: Dictionary = {}  # cell -> MeshInstance3D
var _since := 0.0
static var _light: StandardMaterial3D


static func is_part(id: int) -> bool:
	return id >= BlockLibrary.LIGHT_DOOR and id <= BlockLibrary.LIGHT_LIFT_ON


## What light turns block `id` into.
static func lit(id: int) -> int:
	match id:
		BlockLibrary.LIGHT_DOOR:
			return BlockLibrary.LIGHT_DOOR_OPEN
		BlockLibrary.LIGHT_DOOR_OPEN:
			return BlockLibrary.LIGHT_DOOR
		BlockLibrary.LIGHT_LIFT:
			return BlockLibrary.LIGHT_LIFT_ON
	return BlockLibrary.LIGHT_LIFT


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if is_part(int(edits[pos])):
				cells[pos] = int(edits[pos])
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if is_part(new):
			cells[cell] = new
		else:
			cells.erase(cell))


## HOST. Light shone at `at` as far as `reach`. Returns how many blocks changed.
func shine(at: Vector3, reach := REACH) -> int:
	if not is_host:
		return 0
	var done := {}
	var count := 0
	for start: Vector3i in cells.keys():
		if done.has(start) or (Vector3(start) + Vector3.ONE * 0.5).distance_to(at) > reach:
			continue
		var group := joined(start)
		for c in group:
			done[c] = true
		if cells[start] == BlockLibrary.LIGHT_DOOR_OPEN and taken.is_valid() and group.any(func(c: Vector3i) -> bool: return taken.call(c)):
			continue
		var to := lit(int(cells[start]))
		for c in group:
			if building.world_edit(c, to).ok:
				count += 1
	return count


## The doors (or lifts) that touch the one at `start`, itself too: those in the same state.
func joined(start: Vector3i) -> Array[Vector3i]:
	var id := int(cells.get(start, 0))
	var out: Array[Vector3i] = [start]
	var seen := {start: true}
	var i := 0
	while i < out.size() and out.size() < MOST:
		for side in SIDES:
			var c := out[i] + side
			if not seen.has(c) and int(cells.get(c, 0)) == id:
				seen[c] = true
				out.append(c)
		i += 1
	return out


## How high the lift under `at` carries (y), or -INF if there is none that runs.
func lift_top(at: Vector3) -> float:
	var c := Vector3i(at.floor())
	for i in TALL + 1:
		var id := int(cells.get(c, 0))
		if id == BlockLibrary.LIGHT_LIFT_ON:
			return _top_of(c)
		if i > 0 and not BlockLibrary.walk_through(building.block_at(c)) and id != BlockLibrary.LIGHT_DOOR_OPEN:
			return -INF
		c.y -= 1
	return -INF


## The top of the beam over the lift at `cell`: under the next ceiling.
func _top_of(cell: Vector3i) -> float:
	for i in range(1, TALL + 1):
		var over := cell + Vector3i(0, i, 0)
		if not BlockLibrary.walk_through(building.block_at(over)) and int(cells.get(over, 0)) != BlockLibrary.LIGHT_DOOR_OPEN:
			return float(over.y)
	return float(cell.y + TALL + 1)


func _process(delta: float) -> void:
	_since += delta
	if _since < 0.3 or (cells.is_empty() and _beams.is_empty()):
		return
	_since = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for c: Vector3i in _beams.keys():
		if int(cells.get(c, 0)) != BlockLibrary.LIGHT_LIFT_ON or Vector3(c).distance_to(cam.global_position) > DRAWN + 8.0:
			(_beams[c] as Node).queue_free()
			_beams.erase(c)
	for c: Vector3i in cells:
		if cells[c] == BlockLibrary.LIGHT_LIFT_ON and not _beams.has(c) and Vector3(c).distance_to(cam.global_position) < DRAWN:
			_beams[c] = _beam()
			add_child(_beams[c])
	for c: Vector3i in _beams:
		var b: MeshInstance3D = _beams[c]
		var tall := maxf(_top_of(c) - c.y - 1.0, 0.1)
		b.scale = Vector3(1.0, tall, 1.0)
		b.position = Vector3(c) + Vector3(0.5, 1.0 + tall * 0.5, 0.5)


static func _beam() -> MeshInstance3D:
	if _light == null:
		_light = StandardMaterial3D.new()
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_light.cull_mode = BaseMaterial3D.CULL_DISABLED
		_light.albedo_color = Color(1.0, 0.86, 0.55, 0.13)
	var out := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 1.0, 0.9)
	out.mesh = box
	out.material_override = _light
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
