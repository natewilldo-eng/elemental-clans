class_name SnowTracks
extends MultiMeshInstance3D
## S18-2: tracks in the snow: boots, paws, sled runners and wheels leave marks behind them. Each peer lays them for whoever moves
## near its own camera. They fill slowly, quickly while it snows, and are gone when the snow melts. Only looks; never sent or saved.

enum {BOOT, PAWS, RUNNERS, WHEELS}
const COUNT := 5000
const WITHIN := 45.0
const LOOK_SECONDS := 0.06
## Seconds a track lasts while nothing falls on it, and how much faster it fills while it snows.
const LIFE := 1500.0
const SNOWING := 14.0
const JUMP := 3.0
## How far apart the marks of each kind are, and their size (across, along).
static var STRIDES: Array[float] = [0.62, 0.55, 0.45, 0.6]
static var SIZES: Array[Vector2] = [Vector2(0.17, 0.33), Vector2(0.34, 0.5), Vector2(0.72, 0.5), Vector2(1.5, 0.66)]

## Callable() -> Array of [key, kind, feet: Vector3]: whoever is on the ground now.
var movers: Callable
var camera: Callable
## Callable(cell) -> int, and Callable() -> float: how much snow lies (0..1); Callable() -> bool: it is snowing.
var block_at: Callable
var amount: Callable
var snowing: Callable
var material: ShaderMaterial
var laid := 0
var _clock := 0.0
var _since := 0.0
var _last: Dictionary = {}  # key -> [where it last left a mark, which foot, when it was last seen]


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://scripts/world/snow_tracks.gdshader")
	material.set_shader_parameter("life", LIFE)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	quad.subdivide_width = 1
	quad.subdivide_depth = 1
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -1000, 0)))
	visible = false


func _process(delta: float) -> void:
	var much: float = amount.call() if amount.is_valid() else 0.0
	_clock += delta * (SNOWING if snowing.is_valid() and snowing.call() else 1.0)
	_since += delta
	if laid > 0:
		material.set_shader_parameter("now", _clock)
		material.set_shader_parameter("amount", much)
	if _since >= LOOK_SECONDS:
		_since = 0.0
		look(much > 0.3)


## Lays a mark behind everybody who has gone far enough since their last. `lying`: snow lies on what is open to the sky.
func look(lying: bool) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null or not movers.is_valid():
		return
	custom_aabb = AABB(cam.global_position - Vector3.ONE * 80.0, Vector3.ONE * 160.0)
	for m: Array in movers.call():
		var at: Vector3 = m[2]
		if at.distance_squared_to(cam.global_position) > WITHIN * WITHIN:
			_last.erase(m[0])
			continue
		if not _last.has(m[0]):
			_last[m[0]] = [at, false, _clock]
			continue
		var l: Array = _last[m[0]]
		var way := Vector2(at.x - l[0].x, at.z - l[0].z)
		var gone := way.length()
		if gone < STRIDES[m[1]]:
			continue
		if gone < JUMP and Snowballs.snowy(block_at, Vector3i((at - Vector3(0, 0.3, 0)).floor()), lying):
			_lay(m[1], at, way / gone, l[1])
		l[0] = at
		l[1] = not l[1]


func _lay(kind: int, at: Vector3, way: Vector2, left: bool) -> void:
	var i := laid % COUNT
	laid += 1
	visible = true
	var along := Vector3(way.x, 0, way.y)
	var across := Vector3(-way.y, 0, way.x)
	var size := SIZES[kind]
	var spot := at - along * STRIDES[kind] * 0.5
	if kind == BOOT:
		spot += across * (0.11 if left else -0.11)
	multimesh.set_instance_transform(i, Transform3D(Basis(across * size.x, Vector3.UP, -along * size.y), spot))
	multimesh.set_instance_custom_data(i, Color(_clock, kind, 1.0 if int(block_at.call(Vector3i((at - Vector3(0, 0.3, 0)).floor()))) == TerrainGenerator.SNOW else 0.0))
