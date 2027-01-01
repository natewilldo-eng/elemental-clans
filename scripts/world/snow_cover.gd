class_name SnowCover
extends Node
## S6-10: snow lying on whatever is open to the sky after it has snowed (Christmas.lying). Only looks: the block shader whitens the
## tops of blocks, so nothing anybody built changes, and it melts away.
##
## The shader must know what is under a roof. Near the camera this node keeps a map of how high the first thing under the
## sky is in each column (leaves, and small things such as posts, let snow through to the ground below them); further off
## everything above the sea is white. The map is kept up a little every frame, never for longer than BUDGET_USEC.

## Columns across (a power of two: the shader wraps round with it).
const SIDE := 64
const UNKNOWN := -1000.0
## Added to the height of a column where no snow stays (a path, a field, water), which is a block too high as well.
const BARE := 0.25
## Microseconds a frame for columns not looked at yet, and for looking at old ones again (land that has loaded since).
const BUDGET_USEC := 700
const AGAIN_USEC := 120
## How far above and below the camera there may be a roof or ground.
const ABOVE := 36
const BELOW := 44
const SECONDS_TO_LIE := 6.0
## Land that was not loaded yet is looked at again this often.
const NOT_THERE_SECONDS := 0.5
## How white it gets: a little of the ground shows through.
const COVER := 0.88

enum {THROUGH, ROOF, LOW_ROOF, WATER}

## The block materials that show it (BlockLibrary.last_materials).
var materials: Array[ShaderMaterial] = []
## Callable() -> Camera3D or null.
var camera: Callable
## The terrain's VoxelTool (tests: anything with get_voxel(cell) and is_area_editable(box)).
var tool: Object
## In the season; and Callable() -> how much lies now, 0..1 (none given: all of it).
var on := false
var lies: Callable
var amount := 0.0
## S25-5: Callable(column) -> bool: snow melts there, by a beacon lamp. Optional.
var warm: Callable

## S15-5: the snow banked up between blocks.
var drifts: SnowDrifts
var _tops := PackedFloat32Array()
var _texture: ImageTexture
var _corner := Vector2i(1 << 28, 0)
var _by_distance: Array[Vector2i] = []  # every column of the map, from its corner: the furthest from the camera first
var _waiting: Array[Vector2i] = []
var _again := 0
var _not_there: Array[Vector2i] = []  # columns whose land is not loaded yet: asked again soon
var _since_asked := 0.0
var _later: Array = []  # [column, seconds]: changed just now, looked at once the change is there
var _dirty := false
var _kinds := PackedByteArray()  # by block id


func setup(p_materials: Array[ShaderMaterial]) -> void:
	materials = p_materials.duplicate()
	_tops.resize(SIDE * SIDE)
	_tops.fill(UNKNOWN)
	for id in BlockLibrary.LAST_ID + 1:
		_kinds.append(kind_of(id))
	for z in SIDE:
		for x in SIDE:
			_by_distance.append(Vector2i(x, z))
	var mid := Vector2i.ONE * (SIDE / 2)
	_by_distance.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return mid.distance_squared_to(a) > mid.distance_squared_to(b))
	_texture = ImageTexture.create_from_image(_image())
	drifts = SnowDrifts.new()
	drifts.name = "SnowDrifts"
	drifts.material.set_shader_parameter("snow_map", _texture)
	drifts.height = ground
	drifts.snowy = func(c: Vector2i) -> bool: return not _is_bare(_tops[slot_of(c)])
	add_child(drifts)
	for m in materials:
		m.set_shader_parameter("snow_map", _texture)
		m.set_shader_parameter("snow_sea", float(TerrainGenerator.SEA_LEVEL) + 0.5)
		m.set_shader_parameter("snow_amount", 0.0)


## What block `id` is to falling snow.
static func kind_of(id: int) -> int:
	if BlockLibrary.is_water(id) or id == TerrainGenerator.PATH or Farming.is_farmland(id):  # (paths and fields are kept clear)
		return WATER
	if id == TerrainGenerator.AIR or BlockLibrary.is_leaves(id) or not BuildingController.is_solid(id):
		return THROUGH
	return ROOF if BlockLibrary.boxes(id).is_empty() or BlockLibrary.is_top_slab(id) else LOW_ROOF


static func slot_of(c: Vector2i) -> int:
	return posmod(c.y, SIDE) * SIDE + posmod(c.x, SIDE)


func _process(delta: float) -> void:
	var was := amount
	var much: float = 0.0 if not on else (lies.call() if lies.is_valid() else 1.0)
	amount = move_toward(amount, much, delta / SECONDS_TO_LIE)
	if was <= 0.0 and amount > 0.0:
		_corner = Vector2i(1 << 28, 0)  # (every column anew: much may have been built since the last snow)
	if amount != was:
		for m in materials:
			m.set_shader_parameter("snow_amount", amount * COVER)
	if amount <= 0.0:
		drifts.visible = false
		return
	if not _later.is_empty():
		for e: Array in _later:
			e[1] -= delta
			if e[1] <= 0.0:
				_waiting.append(e[0])
		_later = _later.filter(func(e: Array) -> bool: return e[1] > 0.0)
	_since_asked += delta
	if _since_asked >= NOT_THERE_SECONDS and not _not_there.is_empty():
		_since_asked = 0.0
		_waiting = _not_there + _waiting  # (after those that are waiting already)
		_not_there = []
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam != null and tool != null:
		look(cam.global_position)
		drifts.show_snow(amount, _known(), cam.global_position.y)


func _known() -> Rect2i:
	return Rect2i(_corner, Vector2i(SIDE, SIDE))


static func _is_bare(top: float) -> bool:
	return fposmod(top, 0.5) == BARE


## How high the ground is in column `c`, or UNKNOWN.
func ground(c: Vector2i) -> float:
	if not _known().has_point(c):
		return UNKNOWN
	var top := _tops[slot_of(c)]
	return top - 1.0 - BARE if _is_bare(top) else top


## Keeps the map round `at`: columns that are new, nearest first, then some of the others again.
func look(at: Vector3) -> void:
	var corner := Vector2i(floori(at.x), floori(at.z)) - Vector2i.ONE * (SIDE / 2)
	if corner != _corner:
		_move_to(corner)
	var y := floori(at.y)
	var start := Time.get_ticks_usec()
	while not _waiting.is_empty() and Time.get_ticks_usec() - start < BUDGET_USEC:
		var c: Vector2i = _waiting.pop_back()
		if _is_there(c, y):
			_measure(c, y)
		elif Rect2i(_corner, Vector2i(SIDE, SIDE)).has_point(c):
			_not_there.append(c)
	start = Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < AGAIN_USEC:
		_again = (_again + 1) % (SIDE * SIDE)
		_measure(_corner + Vector2i(_again % SIDE, _again / SIDE), y)
	drifts.work(_known())
	if _dirty:
		_dirty = false
		_texture.update(_image())


func _move_to(corner: Vector2i) -> void:
	var step := corner - _corner
	_corner = corner
	for m in materials:
		m.set_shader_parameter("snow_center", Vector2(corner) + Vector2.ONE * (SIDE / 2))
	if absi(step.x) >= SIDE / 2 or absi(step.y) >= SIDE / 2:  # somewhere else altogether
		_waiting.clear()
		_not_there.clear()
		for c in _by_distance:
			_waiting.append(corner + c)
		_tops.fill(UNKNOWN)
		drifts.clear()
	else:  # a step: only the edges that came into reach
		for i in absi(step.x):
			var x := corner.x + (SIDE - 1 - i if step.x > 0 else i)
			for z in SIDE:
				_new_column(Vector2i(x, corner.y + z))
		for i in absi(step.y):
			var z := corner.y + (SIDE - 1 - i if step.y > 0 else i)
			for x in SIDE:
				_new_column(Vector2i(corner.x + x, z))
	_dirty = true


func _new_column(c: Vector2i) -> void:
	_tops[slot_of(c)] = UNKNOWN  # (what was in this slot is far behind now)
	drifts.forget(slot_of(c))
	_waiting.push_back(c)


## The block at `cell` has changed: what is open to the sky may have too.
func changed(cell: Vector3i) -> void:
	var c := Vector2i(cell.x, cell.z)
	if amount > 0.0 and Rect2i(_corner, Vector2i(SIDE, SIDE)).has_point(c):
		for seconds: float in [0.05, 1.0]:
			_later.append([c, seconds])


func _measure(c: Vector2i, y: int) -> void:
	if not Rect2i(_corner, Vector2i(SIDE, SIDE)).has_point(c):
		return  # (left behind while it waited)
	var top := top_at(c, y)
	if top != UNKNOWN and not _is_bare(top) and warm.is_valid() and bool(warm.call(c)):
		top += 1.0 + BARE
	var s := slot_of(c)
	if _tops[s] != top:
		_tops[s] = top
		_dirty = true
		drifts.changed(c)


func _is_there(c: Vector2i, y: int) -> bool:
	return tool.is_area_editable(AABB(Vector3(c.x, y - 8, c.y), Vector3(1, 16, 1)))


## How high the first thing under the sky is in column `c`, for a camera at height `y`; UNKNOWN if there is nothing (yet).
func top_at(c: Vector2i, y: int) -> float:
	if not _is_there(c, y):
		return UNKNOWN
	var cell := Vector3i(c.x, y + ABOVE, c.y)
	for i in ABOVE + BELOW:
		var id: int = tool.get_voxel(cell)
		if id != 0:
			match _kinds[id]:
				ROOF:
					return cell.y + 1.0
				LOW_ROOF:
					return cell.y + 0.5
				WATER:
					return cell.y + 2.0 + BARE  # (the bottom of a pond stays as it is)
		cell.y -= 1
	return UNKNOWN


func _image() -> Image:
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, _tops.to_byte_array())
