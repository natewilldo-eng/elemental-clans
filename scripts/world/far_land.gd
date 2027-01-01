class_name FarLand
extends Node3D
## S8-4: the hills beyond the land that is loaded, in the haze: the ground every CELL blocks and the crowns of the trees,
## from the seed. Only looks, worked out on each peer, a tile at a time on a worker thread. What players built, ruins and
## villages are not in it: they come with the real land.

## Blocks a side of one tile, and between its corners.
const TILE := 128
const CELL := 8
## How far it reaches (blocks); it is lost in the haze before it ends.
const REACH := 512.0
## Tiles that are further than this past REACH are given up.
const KEEP := 160.0
const CHECK_SECONDS := 0.25
## The land close by comes first when a world opens.
const FIRST_WAIT := 6.0
const SHADER := preload("res://scripts/world/far_land.gdshader")

const GROUND := {"grass": Color(0.33, 0.52, 0.2), "stone": Color(0.5, 0.51, 0.52), "snow": Color(0.9, 0.93, 0.97), "sand": Color(0.86, 0.79, 0.58), "ice": Color(0.56, 0.74, 0.86), "sea": Color(0.16, 0.4, 0.62), "glimmer": Color(0.42, 0.58, 0.54),
	"light": Color(1.0, 0.9, 0.64), "dark": Color(0.3, 0.22, 0.43)}
const CROWNS := {"oak": Color(0.27, 0.45, 0.17), "birch": Color(0.42, 0.56, 0.2), "pine": Color(0.15, 0.33, 0.24), "elder": Color(0.2, 0.42, 0.27)}

var world_seed := 0
## Callable() -> Camera3D or null.
var camera: Callable
## How far the real land is loaded (blocks). Nearer than that this is drawn only where the real land is not there yet (S22-3).
var near := 64.0
## Callable(AABB) -> bool: whether the real land there is drawn.
var is_drawn: Callable
var environment: Environment
## The sky's colour at the horizon and how white the snow lies: Callable() -> [Color, float].
var look: Callable

var _tiles: Dictionary = {}  # Vector2i -> MeshInstance3D
var _task := -1
var _making := Vector2i.ZERO
var _made: Array = []
var _mat := ShaderMaterial.new()
var _since := CHECK_SECONDS - FIRST_WAIT
var _tint: BiomeTint
## Which squares of real land round the camera are drawn: a picture of HOLES x HOLES dots, one a square of HOLE blocks; and how
## high the ground of each square goes: Vector2i -> Vector2(lowest, highest).
const HOLES := 16
const HOLE := 32
var _drawn := Image.create(HOLES, HOLES, false, Image.FORMAT_R8)
var _drawn_picture := ImageTexture.create_from_image(_drawn)
var _spans: Dictionary = {}
var _look_again := 0.0
var _asking := -1
var _answers: Dictionary = {}


func setup(p_seed: int) -> void:
	world_seed = p_seed
	_tint = BiomeTint.new(p_seed)
	_mat.shader = SHADER
	add_child(_first_look())


## A mesh of no size that is always in view: the graphics driver readies the shader while the world opens, not in the
## middle of a step (240 ms).
func _first_look() -> MeshInstance3D:
	var flat := []
	flat.resize(Mesh.ARRAY_MAX)
	flat[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	flat[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	flat[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	flat[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var m := _instance(flat)
	m.custom_aabb = AABB(Vector3.ONE * -100000.0, Vector3.ONE * 200000.0)
	return m


func _instance(made: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := Vector2(cam.global_position.x, cam.global_position.z)
	if environment != null:
		visible = environment.fog_density * near < 2.4  # (not in a cave, nor in the dark mist)
		_mat.set_shader_parameter("haze_color", environment.fog_light_color)
		_mat.set_shader_parameter("haze_density", environment.fog_density)
	if look.is_valid():
		var now: Array = look.call()
		_mat.set_shader_parameter("horizon", now[0])
		_mat.set_shader_parameter("snow", now[1])
	_mat.set_shader_parameter("near", near)
	_look_again -= delta
	if _look_again <= 0.0 and is_drawn.is_valid():
		_look_again = 0.15
		_find_holes(at)
	_mat.set_shader_parameter("reach", REACH)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show(_making, _made)
		_since = CHECK_SECONDS
	_since += delta
	if _since < CHECK_SECONDS:
		return
	_since = 0.0
	for t: Vector2i in _tiles.keys():
		if _distance(t, at) > REACH + KEEP:
			(_tiles[t] as Node).queue_free()
			_tiles.erase(t)
	var next: Variant = _next(at)
	if next != null:
		_making = next
		_task = WorkerThreadPool.add_task(func() -> void: _made = build(world_seed, _making, _tint), false, "far land")


## Which squares round `at` have their real land.
func _find_holes(at: Vector2) -> void:
	var corner := Vector2i((at / HOLE).round()) - Vector2i.ONE * (HOLES >> 1)
	if _spans.size() > 2000:
		_spans.clear()
	var r := near + HOLE
	if _asking >= 0 and WorkerThreadPool.is_task_completed(_asking):
		WorkerThreadPool.wait_for_task_completion(_asking)
		_asking = -1
		_spans.merge(_answers)
	var ask: Array[Vector2i] = []
	for j in HOLES:
		for i in HOLES:
			var s := corner + Vector2i(i, j)
			var off := (Vector2(s) + Vector2(0.5, 0.5)) * HOLE - at
			if maxf(absf(off.x), absf(off.y)) > r:
				_drawn.set_pixel(i, j, Color.BLACK)
				continue
			if not _spans.has(s):
				var known := TerrainGenerator.known_height(world_seed, s.x * HOLE + 15, s.y * HOLE + 15) != null and TerrainGenerator.known_height(world_seed, s.x * HOLE + 30, s.y * HOLE + 30) != null
				if not known:  # (new ground is slow to ask about, unless the threads that make land have been there: S26-1, aside)
					ask.append(s)
					_drawn.set_pixel(i, j, Color.BLACK)
					continue
				_spans[s] = _span(world_seed, s)
			var span: Vector2 = _spans[s]
			var there: bool = is_drawn.call(AABB(Vector3(s.x * HOLE + 1, span.x, s.y * HOLE + 1), Vector3(HOLE - 2, span.y - span.x + 1.0, HOLE - 2)))
			_drawn.set_pixel(i, j, Color.WHITE if there else Color.BLACK)
	if _asking < 0 and not ask.is_empty():
		var into := {}
		_answers = into
		var p_seed := world_seed
		_asking = WorkerThreadPool.add_task(func() -> void:
			for s in ask.slice(0, 12):
				into[s] = _span(p_seed, s), false, "how high the land is")
	_drawn_picture.update(_drawn)
	_mat.set_shader_parameter("drawn", _drawn_picture)
	_mat.set_shader_parameter("drawn_corner", Vector2(corner * HOLE))


## The lowest and highest ground of square `s`, about.
static func _span(p_seed: int, s: Vector2i) -> Vector2:
	var out := Vector2(1e6, -1e6)
	for j in 3:
		for i in 3:
			var h := float(TerrainGenerator.height_at(p_seed, s.x * HOLE + i * 15, s.y * HOLE + j * 15))
			out = Vector2(minf(out.x, h), maxf(out.y, h))
	return out


## The nearest tile that is missing, or null.
func _next(at: Vector2) -> Variant:
	var mid := Vector2i((at / TILE).floor())
	var r := ceili(REACH / TILE)
	var best: Variant = null
	var least := REACH
	for z in range(mid.y - r, mid.y + r + 1):
		for x in range(mid.x - r, mid.x + r + 1):
			var t := Vector2i(x, z)
			var d := _distance(t, at)
			if d < least and not _tiles.has(t):
				least = d
				best = t
	return best


static func _distance(t: Vector2i, at: Vector2) -> float:
	var a := Vector2(t * TILE)
	return at.distance_to(at.clamp(a, a + Vector2.ONE * TILE))


func _show(t: Vector2i, made: Array) -> void:
	var m := _instance(made)
	m.position = Vector3(t.x * TILE, 0, t.y * TILE)
	add_child(m)
	_tiles[t] = m


func _exit_tree() -> void:
	if _asking >= 0:
		WorkerThreadPool.wait_for_task_completion(_asking)
		_asking = -1
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## The mesh arrays of tile `t`.
static func build(p_seed: int, t: Vector2i, tint: BiomeTint) -> Array:
	var side := TILE / CELL + 1
	var ground := PackedFloat32Array()  # (one more all round, for the slopes)
	for j in range(-1, side + 1):
		for i in range(-1, side + 1):
			ground.append(TerrainGenerator.height_at(p_seed, t.x * TILE + i * CELL, t.y * TILE + j * CELL))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	var wide := side + 2
	var sea := float(TerrainGenerator.SEA_LEVEL)
	for j in side:
		for i in side:
			var k := (j + 1) * wide + i + 1
			var h := ground[k]
			var slope := Vector3(ground[k - 1] - ground[k + 1], 2.0 * CELL, ground[k - wide] - ground[k + wide])
			var x := t.x * TILE + i * CELL
			var z := t.y * TILE + j * CELL
			var c: Color = GROUND.grass * tint.at(x, z)
			var steep := maxf(absf(slope.x), absf(slope.z)) / (2.0 * CELL)
			if h < sea:
				c = GROUND.sea
				slope = Vector3.UP
			elif h >= TerrainGenerator.SNOW_LINE:
				c = GROUND.snow
			elif Hoarfell.on(p_seed, x, z):
				c = GROUND.ice if steep > 1.2 else GROUND.snow
			elif Sandhallow.on(p_seed, x, z):
				c = GROUND.sand if not (Sandhallow.green and Sandhallow.is_lush(p_seed, x, z, h)) else GROUND.grass * tint.at(x, z)
			elif h >= TerrainGenerator.TREELINE or steep > 1.1:
				c = GROUND.stone
			elif h < sea + 3 and TerrainGenerator.coast_weight(p_seed, x, z) > 0.5:
				c = GROUND.sand
			elif Lightspire.on(p_seed, x, z):
				c = GROUND.glimmer
			c.a = 0.0 if h < sea else 1.0  # (no snow on the sea)
			verts.append(Vector3(i * CELL, maxf(h, sea) + 0.9, j * CELL))
			normals.append(slope.normalized())
			colors.append(c)
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			index.append_array(PackedInt32Array([a, a + 1, a + side, a + 1, a + side + 1, a + side]))
	var per := TILE / TerrainGenerator.TREE_CELL
	for j in per:
		for i in per:
			var tree := TerrainGenerator.tree_in_cell(p_seed, t.x * per + i, t.y * per + j)
			if tree.is_empty():
				continue
			_crown(tree, t, tint, verts, normals, colors, index)
	_spires(p_seed, t, verts, normals, colors, index)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = index
	return out


## S22-1: the spires of Lightspire that stand in tile `t`: three boxes, each smaller than the one under it.
static func _spires(p_seed: int, t: Vector2i, verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, index: PackedInt32Array) -> void:
	if TerrainGenerator.version < 14 or _distance(t, Lightspire.center(p_seed)) > Lightspire.RADIUS:
		return
	for s: Dictionary in Lightspire.sites(p_seed):
		var own := Rect2i(t * TILE, Vector2i.ONE * TILE)
		if not own.has_point(s.at):
			continue
		var c: Color = GROUND.light if Lightspire.lit.has(s.i) else GROUND.dark
		c.a = 0.0  # (no snow on them)
		var tall := Lightspire.TALL_GREAT if s.i == Lightspire.GREAT else Lightspire.TALL
		var half := 6.0 if s.i == Lightspire.GREAT else 3.0
		var at := Vector3(s.at.x - t.x * TILE + 0.5, s.level, s.at.y - t.y * TILE + 0.5)
		for k in 3:
			_box(at + Vector3(-half, tall * [0.0, 0.66, 0.85][k], -half), at + Vector3(half, tall * [0.66, 0.85, 1.0][k], half), c, verts, normals, colors, index)
			half *= 0.6


## A tree as two boxes of leaves, the smaller on top.
static func _crown(tree: Dictionary, t: Vector2i, tint: BiomeTint, verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, index: PackedInt32Array) -> void:
	var top := float(TerrainGenerator.tree_top(tree)) + 1.0
	var kind: String = tree.get("kind", "oak")
	var half := maxf(1.9, float(int(tree.get("radius", 2))) + 0.4)
	var tall := top - float(tree.base)
	var low := float(tree.base) + tall * (0.2 if kind in ["pine", "bent"] else 0.42)
	var at := Vector3(int(tree.x) - t.x * TILE + 0.5, 0, int(tree.z) - t.y * TILE + 0.5)
	var c: Color = (CROWNS.get(kind, CROWNS.oak) as Color) * tint.at(int(tree.x), int(tree.z))
	c.a = 0.4  # (a little snow)
	var waist := lerpf(low, top, 0.6)
	_box(at + Vector3(-half, low, -half), at + Vector3(half, waist, half), c, verts, normals, colors, index)
	half *= 0.6
	_box(at + Vector3(-half, waist, -half), at + Vector3(half, top, half), c.lightened(0.05), verts, normals, colors, index)


## A box from `a` to `b` without its underside.
static func _box(a: Vector3, b: Vector3, c: Color, verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, index: PackedInt32Array) -> void:
	for face: Array in [
			[Vector3.UP, Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)],
			[Vector3.LEFT, Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z)],
			[Vector3.RIGHT, Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z)],
			[Vector3.FORWARD, Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, a.y, a.z)],
			[Vector3.BACK, Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z)]]:
		var n := verts.size()
		for i in range(1, 5):
			verts.append(face[i])
			normals.append(face[0])
			colors.append(c)
		index.append_array(PackedInt32Array([n, n + 1, n + 2, n, n + 2, n + 3]))
