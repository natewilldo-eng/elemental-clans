class_name SnowDrifts
extends MultiMeshInstance3D
## S15-5: snow drifts up against whatever is higher next to it, so that a snowy hill is a soft slope instead of stairs.
## Only looks: nobody walks on it, no block changes, and it melts with the rest of the snow. SnowCover knows how high the
## ground under the sky is in each column round the camera; this node says in which of them snow banks up (one instance
## for each column of the map, far below where there is none), and the shader gives each bank its shape.

const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
## Pieces along a block.
const PIECES := 4
const NONE := -1000.0
## Microseconds a frame for looking at columns.
const BUDGET_USEC := 400

## Callable(column: Vector2i) -> float: the height of the ground there (SnowCover.UNKNOWN: not known), and whether snow
## stays there (not on paths, fields and water).
var height: Callable
var snowy: Callable
var material: ShaderMaterial

var _waiting: Dictionary = {}  # columns to look at again
var _lies := PackedFloat32Array()  # the height each instance has now, or NONE


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://scripts/world/snow_drifts.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _grid()
	multimesh.instance_count = SnowCover.SIDE * SnowCover.SIDE
	_lies.resize(multimesh.instance_count)
	clear()


## One block's top: a flat grid from 0 to 1.
static func _grid() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for iz in PIECES + 1:
		for ix in PIECES + 1:
			verts.append(Vector3(ix, 0, iz) / PIECES)
			normals.append(Vector3.UP)
			if ix < PIECES and iz < PIECES:
				var a := iz * (PIECES + 1) + ix
				var c := a + PIECES + 1
				index.append_array([a, a + 1, c + 1, a, c + 1, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The height of the ground in column `c` if snow banks up there, or NONE.
func bank_at(c: Vector2i) -> float:
	var here: float = height.call(c)
	if here < TerrainGenerator.SEA_LEVEL + 0.6 or not snowy.call(c):
		return NONE
	for d in AROUND:
		if float(height.call(c + d)) > here + 0.05:
			return here
	return NONE


## The ground in column `c` is not what it was: neither, perhaps, are the banks round it.
func changed(c: Vector2i) -> void:
	_waiting[c] = true
	for d in AROUND:
		_waiting[c + d] = true


## Looks at columns that wait, for about `usec` microseconds (0: at all of them).
func work(known: Rect2i, usec := BUDGET_USEC) -> void:
	var start := Time.get_ticks_usec()
	for c: Vector2i in _waiting.keys():
		_waiting.erase(c)
		_put(c, known)
		if usec > 0 and Time.get_ticks_usec() - start >= usec:
			return


func _put(c: Vector2i, known: Rect2i) -> void:
	if not known.has_point(c):
		return
	var s := SnowCover.slot_of(c)
	var y := bank_at(c)
	if y == NONE and _lies[s] == NONE:
		return
	_lies[s] = y
	multimesh.set_instance_transform(s, Transform3D(Basis.IDENTITY, Vector3(c.x, y, c.y)))


## Nothing is known (any more) of what `slot` stands for.
func forget(slot: int) -> void:
	if _lies[slot] != NONE:
		_lies[slot] = NONE
		multimesh.set_instance_transform(slot, Transform3D(Basis.IDENTITY, Vector3(0, NONE, 0)))


func clear() -> void:
	_waiting.clear()
	_lies.fill(NONE)
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, NONE, 0)))


## How much snow lies, for a map of the columns in `known` seen from height `y`.
func show_snow(amount: float, known: Rect2i, y: float) -> void:
	visible = amount > 0.0
	material.set_shader_parameter("amount", amount)
	material.set_shader_parameter("snow_center", Vector2(known.get_center()))
	custom_aabb = AABB(Vector3(known.position.x, y - SnowCover.BELOW, known.position.y), Vector3(known.size.x, SnowCover.BELOW + SnowCover.ABOVE, known.size.y))
