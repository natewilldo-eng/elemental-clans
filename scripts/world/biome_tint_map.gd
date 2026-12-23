class_name BiomeTintMap
extends Node
## S5-1: keeps a small map of BiomeTint around the camera in the block shader. The map is worked out
## on a worker thread and moved in big steps, always on the same grid, so nothing changes colour
## when it moves.

## Pixels across, and blocks between them: 768 blocks, well past the furthest view distance (128).
const SIZE := 96
const STEP := 8
## The map is remade when the camera is this far (blocks) from its middle.
const MOVE := 128

var tint: BiomeTint
## The block materials that show it (BlockLibrary.last_materials).
var materials: Array[ShaderMaterial] = []
## Callable() -> Camera3D or null.
var camera: Callable

var _origin := Vector2i.ZERO
var _ready_once := false
var _task := -1
var _made: Image
var _making := Vector2i.ZERO
var _texture: ImageTexture


func setup(world_seed: int, p_materials: Array[ShaderMaterial], p_camera: Callable) -> void:
	tint = BiomeTint.new(world_seed)
	materials = p_materials.duplicate()
	camera = p_camera


## The corner of the map to use for a camera at `x`, `z`: its middle is on a multiple of MOVE.
static func origin_for(x: float, z: float) -> Vector2i:
	var half := floori(SIZE * STEP / 2.0)
	return Vector2i(roundi(x / MOVE) * MOVE - half, roundi(z / MOVE) * MOVE - half)


func _process(_delta: float) -> void:
	if _task != -1:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_show(_making, _made)
		return
	var cam := camera.call() as Camera3D
	if cam == null:
		return
	var p := cam.global_position
	var middle := Vector2(_origin) + Vector2.ONE * (SIZE * STEP / 2.0)
	var off := (Vector2(p.x, p.z) - middle).abs()
	if _ready_once and maxf(off.x, off.y) < MOVE:
		return
	_making = origin_for(p.x, p.z)
	_task = WorkerThreadPool.add_task(func() -> void: _made = tint.picture(_making, SIZE, STEP))


func _show(origin: Vector2i, img: Image) -> void:
	_origin = origin
	if _texture == null:
		_texture = ImageTexture.create_from_image(img)
	else:
		_texture.update(img)
	_ready_once = true
	for m in materials:
		m.set_shader_parameter("tint_map", _texture)
		m.set_shader_parameter("tint_origin", Vector2(origin))
		m.set_shader_parameter("tint_scale", Vector2(STEP, SIZE))
		m.set_shader_parameter("tint_amount", 1.0)


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
