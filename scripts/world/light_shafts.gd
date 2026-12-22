class_name LightShafts
extends MultiMeshInstance3D
## S5-10: shafts of low sunlight under the trees of a wood at golden hour. Where they stand comes from
## the seed's trees (gone when the tree is felled); only looks, made by each peer, none at Low.

## Only this near, at most this many, and only where a tree has this many others round it (of 8).
const RADIUS := 44.0
const MOST := 140
const WOOD := 3
## However low the sun is, a shaft comes down at least this steeply (the light's downward part), or it
## would lie flat along the ground.
const FLATTEST := 0.6
const STRENGTH := 0.2
## Squares of trees worked out in one frame.
const LOOKS := 3

var world_seed := 0
var day_night: DayNight
## Callable() -> Camera3D or null.
var camera: Callable
var block_at: Callable
## Shafts for each tree (GraphicsQuality): 0 none.
var per_tree := 1

var _known: Dictionary = {}  # tree square -> Array of {top: Vector3, high, phase, width, trunk: Vector3i}
var _queue: Array[Vector2i] = []
var _since := 1.0
var _mat: ShaderMaterial


func setup(p_seed: int, p_day_night: DayNight) -> void:
	world_seed = p_seed
	day_night = p_day_night
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/world/light_shafts.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## How strong shafts are at hour `h`: golden hours only, morning and late afternoon.
static func golden(h: float) -> float:
	return maxf(smoothstep(6.0, 6.9, h) * (1.0 - smoothstep(8.3, 9.6, h)), smoothstep(15.4, 16.6, h) * (1.0 - smoothstep(17.9, 18.4, h)))


## The way the light comes down at hour `h`.
static func way(h: float) -> Vector3:
	var to_sun := DayClock.sun_direction(h)
	var flat := Vector2(to_sun.x, to_sun.z).normalized()
	var down := maxf(to_sun.y, FLATTEST)
	var out := sqrt(1.0 - down * down)
	return Vector3(-flat.x * out, -down, -flat.y * out)


## The shafts of tree square `cell` (TerrainGenerator.TREE_CELL): none unless it is in a wood.
static func in_cell(p_seed: int, cell: Vector2i) -> Array:
	var out: Array = []
	var trees: Array = []
	var t := TerrainGenerator.tree_in_cell(p_seed, cell.x, cell.y)
	if not t.is_empty():
		trees.append(t)
	if posmod(cell.x, 2) == 0 and posmod(cell.y, 2) == 0:
		var g := TerrainGenerator.giant_in_cell(p_seed, cell.x / 2, cell.y / 2)
		if not g.is_empty():
			trees.append(g)
	if trees.is_empty():
		return out
	var mid := cell * TerrainGenerator.TREE_CELL + Vector2i(4, 4)
	var near := 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and not TerrainGenerator.tree_in_cell(p_seed, cell.x + dx, cell.y + dz).is_empty():
				near += 1
	# (The grove's trees stand further apart, but its giants roof it over.)
	if near < WOOD and TerrainGenerator.grove_weight(p_seed, mid.x, mid.y) < 0.5:
		return out
	for tree: Dictionary in trees:
		var high := minf(float(tree.height) * 0.8, 9.0)
		var reach := float(tree.get("radius", 2)) + 0.8
		for i in 2:
			var a := TAU * TerrainGenerator.roll(p_seed ^ (0x11647 + i), int(tree.x), int(tree.z))
			var r := TerrainGenerator.roll(p_seed ^ (0x51af7 + i), int(tree.x), int(tree.z))
			out.append({"top": Vector3(tree.x + 0.5 + cos(a) * reach, int(tree.base) + high, tree.z + 0.5 + sin(a) * reach), "high": high + 0.6,
				"phase": r, "width": 1.1 + 1.5 * r, "nth": i, "trunk": Vector3i(tree.x, int(tree.base) + int(tree.height) - 2, tree.z)})
	return out


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null or day_night == null:
		return
	var h := day_night.clock.hour
	var now := golden(h) * (1.0 - day_night.rain_amount) * (1.0 - 0.5 * day_night.dark_mist_amount) if per_tree > 0 else 0.0
	visible = now > 0.005
	if not visible:
		return
	_mat.set_shader_parameter("strength", now * STRENGTH)
	_mat.set_shader_parameter("along", way(h))
	_mat.set_shader_parameter("color", day_night.clock.sample(h).sun_color)
	for i in mini(LOOKS, _queue.size()):
		var cell: Vector2i = _queue.pop_back()
		_known[cell] = in_cell(world_seed, cell)
	_since += delta
	if _since >= 0.5:
		_since = 0.0
		place(cam.global_position)


## Lays out the shafts around `at` and lists the squares still to look at. Returns how many show.
func place(at: Vector3) -> int:
	var size := TerrainGenerator.TREE_CELL
	var mid := Vector2i(floori(at.x / size), floori(at.z / size))
	var r := ceili(RADIUS / size)
	_queue.clear()
	for cell: Vector2i in _known.keys():
		if maxi(absi(cell.x - mid.x), absi(cell.y - mid.y)) > r + 2:
			_known.erase(cell)
	var n := 0
	for ring in range(r, -1, -1):  # far ones first in the queue: it is taken from the end
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var cell := mid + Vector2i(dx, dz)
				if not _known.has(cell):
					_queue.append(cell)
					continue
				for s: Dictionary in _known[cell]:
					if n >= MOST or s.nth >= per_tree or (s.top as Vector3).distance_squared_to(at) > RADIUS * RADIUS:
						continue
					if block_at.is_valid() and not BuildingController.is_solid(int(block_at.call(s.trunk))):
						continue  # felled
					multimesh.set_instance_transform(n, Transform3D(Basis.IDENTITY, s.top))
					multimesh.set_instance_custom_data(n, Color(s.phase, s.width, s.high, 0.0))
					n += 1
	multimesh.visible_instance_count = n
	multimesh.custom_aabb = AABB(at - Vector3.ONE * 70.0, Vector3.ONE * 140.0)
	return n
