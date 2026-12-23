class_name SnowCover
extends Node
## S6-10: snow lying on whatever is open to the sky, in the Christmas season. Only looks: the block shader whitens the
## tops of blocks, so nothing anybody built changes, and it is gone when the season is.
##
## The shader must know what is under a roof. Near the camera this node keeps a map of how high the first thing under the
## sky is in each column (leaves let snow through to the ground below them); further off everything above the sea is white.

## Columns across (a power of two: the shader wraps round with it).
const SIDE := 64
const UNKNOWN := -1000.0
## Columns looked at in one frame: new ones, and old ones again (a new roof, land that has just loaded).
const NEW_COLUMNS := 48
const OLD_COLUMNS := 5
const HIGH := 70.0
const SECONDS_TO_LIE := 6.0
## How white it gets: a little of the ground shows through.
const COVER := 0.88

## The block materials that show it (BlockLibrary.last_materials).
var materials: Array[ShaderMaterial] = []
## Callable() -> Camera3D or null.
var camera: Callable
## Callable(cell: Vector3i) -> int: the block there now.
var block_at: Callable
## Callable() -> Array of RIDs snow falls past (players).
var ignore: Callable
var on := false
var amount := 0.0

var _tops := PackedFloat32Array()
var _texture: ImageTexture
var _corner := Vector2i(1 << 28, 0)
var _waiting: Array[Vector2i] = []
var _again := 0
var _dirty := false


func setup(p_materials: Array[ShaderMaterial]) -> void:
	materials = p_materials.duplicate()
	_tops.resize(SIDE * SIDE)
	_tops.fill(UNKNOWN)
	_texture = ImageTexture.create_from_image(_image())
	for m in materials:
		m.set_shader_parameter("snow_map", _texture)
		m.set_shader_parameter("snow_sea", float(TerrainGenerator.SEA_LEVEL) + 0.5)
		m.set_shader_parameter("snow_amount", 0.0)


static func slot_of(c: Vector2i) -> int:
	return posmod(c.y, SIDE) * SIDE + posmod(c.x, SIDE)


func _process(delta: float) -> void:
	var was := amount
	amount = move_toward(amount, 1.0 if on else 0.0, delta / SECONDS_TO_LIE)
	if amount != was:
		for m in materials:
			m.set_shader_parameter("snow_amount", amount * COVER)
	if amount <= 0.0:
		return
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam != null:
		look(cam.global_position, NEW_COLUMNS, OLD_COLUMNS)


## Keeps the map round `at`: up to `fresh` columns that are new, nearest first, and `again` of the others.
func look(at: Vector3, fresh: int, again: int) -> void:
	var half := SIDE / 2
	var corner := Vector2i(floori(at.x) - half, floori(at.z) - half)
	if corner != _corner:
		var old := Rect2i(_corner, Vector2i(SIDE, SIDE))
		for z in SIDE:
			for x in SIDE:
				var c := corner + Vector2i(x, z)
				if not old.has_point(c):
					_tops[slot_of(c)] = UNKNOWN  # (what was in this slot is far behind now)
					_waiting.append(c)
		_corner = corner
		var here := Rect2i(corner, Vector2i(SIDE, SIDE))
		_waiting = _waiting.filter(func(c: Vector2i) -> bool: return here.has_point(c))
		var mid := Vector2(at.x, at.z)
		_waiting.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return mid.distance_squared_to(a) > mid.distance_squared_to(b))
		for m in materials:
			m.set_shader_parameter("snow_center", Vector2(corner) + Vector2.ONE * half)
		_dirty = true
	for i in mini(fresh, _waiting.size()):
		_measure(_waiting.pop_back(), at.y)
	for i in again:
		_again = (_again + 1) % (SIDE * SIDE)
		_measure(_corner + Vector2i(_again % SIDE, _again / SIDE), at.y)
	if _dirty:
		_dirty = false
		_texture.update(_image())


## The block at `cell` has changed: what is open to the sky may have too.
func changed(cell: Vector3i) -> void:
	var c := Vector2i(cell.x, cell.z)
	if amount > 0.0 and Rect2i(_corner, Vector2i(SIDE, SIDE)).has_point(c):
		_waiting.append(c)


func _measure(c: Vector2i, y: float) -> void:
	var top := top_at(c, y)
	var s := slot_of(c)
	if not is_equal_approx(_tops[s], top):
		_tops[s] = top
		_dirty = true


## How high the first thing under the sky is in column `c`, for a camera at height `y`; UNKNOWN if there is nothing yet.
func top_at(c: Vector2i, y: float) -> float:
	var from := y + HIGH
	var space := (get_viewport() as Viewport).world_3d.direct_space_state
	var skip: Array[RID] = []
	if ignore.is_valid():
		skip.assign(ignore.call())
	for i in 14:
		var query := PhysicsRayQueryParameters3D.create(Vector3(c.x + 0.5, from, c.y + 0.5), Vector3(c.x + 0.5, y - HIGH, c.y + 0.5), 1)
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if not hit.has("position"):
			return UNKNOWN
		var h: float = (hit.position as Vector3).y
		var cell := Vector3i(c.x, ceili(h - 0.01) - 1, c.y)
		if BlockLibrary.is_leaves(int(block_at.call(cell))):
			from = cell.y - 0.01
			continue
		if BlockLibrary.is_water(int(block_at.call(Vector3i(c.x, floori(h + 0.05), c.y)))):
			return h + 1.0  # (the bottom of a pond stays as it is)
		return h
	return UNKNOWN


func _image() -> Image:
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, _tops.to_byte_array())
