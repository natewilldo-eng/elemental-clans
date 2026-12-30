class_name StormView
extends Node3D
## S23-2: how the Storm Isles look beyond their blocks: the isles from far off over the sea, the storm that goes round the Eye with its
## lightning, and the rivers of wind between them. Every peer makes its own; only looks.

const WALL := preload("res://scripts/world/storm_wall.gdshader")
const LANE := preload("res://scripts/world/wind_lane.gdshader")
const ISLE := preload("res://scripts/world/far_isle.gdshader")
## Seen from this far, clearly from that.
const SEEN := 1500.0
const CLEAR := 260.0
const NEAR := 420.0
const SIDES := 28
const LIGHTENS := Vector2(5.0, 14.0)
## The storm: how wide it is at which height over the landing isle's grass.
static var FUNNEL: Array[Vector2] = [Vector2(24, -46), Vector2(38, -26), Vector2(47, 0), Vector2(50, 24), Vector2(58, 44), Vector2(84, 58), Vector2(128, 66)]

var world_seed := 0
var camera: Callable
var environment: Environment
## Callable() -> float: 0 in the night, 1 by day.
var daylight: Callable
## Callable(AABB) -> bool: is the real land there drawn?
var is_drawn: Callable
## Callable(near: float): lightning, 0 to 1 near (flash and thunder: WeatherEventsView.strike).
var strike: Callable
## Callable() -> bool: has the player here been to the isles? (StormIsles.up_lane.)
var been: Callable
## No flashes (comfort view).
var comfort := false

var _isles: Array[MeshInstance3D] = []
var _boxes: Array[AABB] = []
var _mats: Array[ShaderMaterial] = []
var _storm: Array[MeshInstance3D] = []
var _storm_mats: Array[ShaderMaterial] = []
var _lanes: Node3D
var _up: MeshInstance3D
var _to_eye: Node3D
var _calm := -1.0
var _lane_mat: ShaderMaterial
var _bolt: MeshInstance3D
var _flash := 0.0
var _next := 4.0
var _look := 0.0
var _open := 0.0
var _middle := Vector3.ZERO


func setup(p_seed: int) -> void:
	world_seed = p_seed
	if not StormIsles.exists():
		set_process(false)
		return
	var c := StormIsles.center(world_seed)
	var all := StormIsles.isles(world_seed)
	_middle = Vector3(c.x, float(all[0].level), c.y)
	for one: Dictionary in all:
		var mat := ShaderMaterial.new()
		mat.shader = ISLE
		var m := MeshInstance3D.new()
		m.mesh = make_isle(world_seed, one)
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(one.at.x + 0.5, one.level, one.at.y + 0.5)
		add_child(m)
		_isles.append(m)
		_mats.append(mat)
		var r := float(one.radius) * 0.6
		_boxes.append(AABB(m.position - Vector3(r, 10.0, r), Vector3(r * 2.0, 14.0, r * 2.0)))
	for k in 2:
		var mat := ShaderMaterial.new()
		mat.shader = WALL
		mat.set_shader_parameter("turn", 0.5 if k == 0 else 0.3)
		mat.set_shader_parameter("thick", 1.25 if k == 0 else 0.8)
		mat.render_priority = -1 - k
		var m := MeshInstance3D.new()
		m.mesh = make_funnel(1.0 if k == 0 else 0.84)
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = _middle
		add_child(m)
		_storm.append(m)
		_storm_mats.append(mat)
	_lanes = Node3D.new()
	add_child(_lanes)
	_to_eye = Node3D.new()  # (S23-4: only once the Eye is open)
	_lanes.add_child(_to_eye)
	_lane_mat = ShaderMaterial.new()
	_lane_mat.shader = LANE
	for l: Dictionary in StormIsles.lanes(world_seed):
		var m := MeshInstance3D.new()
		m.mesh = make_lane(l.points)
		m.material_override = _lane_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_to_eye if l.has("eye") else _lanes).add_child(m)
	_up = MeshInstance3D.new()
	_up.mesh = make_lane(StormIsles.up_lane(world_seed).points)
	_up.material_override = _lane_mat
	_up.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_up)
	_bolt = MeshInstance3D.new()
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.93, 0.92, 1.0)
	white.disable_fog = true
	_bolt.material_override = white
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	add_child(_bolt)


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := cam.global_position
	var far := Vector2(at.x - _middle.x, at.z - _middle.z).length()
	visible = far < SEEN and at.y > -5.0
	if not visible:
		return
	var day: float = daylight.call() if daylight.is_valid() else 1.0
	var haze := environment.fog_light_color if environment != null else Color(0.7, 0.8, 0.9)
	var hazy := 0.86 * smoothstep(CLEAR * 0.4, 900.0, far)
	hazy = lerpf(hazy, 1.0, smoothstep(SEEN - 350.0, SEEN - 50.0, far))
	_look -= delta
	for i in _isles.size():
		_mats[i].set_shader_parameter("haze", haze)
		_mats[i].set_shader_parameter("hazy", hazy)
		if _look <= 0.0:
			_isles[i].visible = far > NEAR or not is_drawn.is_valid() or not is_drawn.call(_boxes[i])
	if _look <= 0.0:
		_look = 0.4
	_flash = maxf(0.0, _flash - delta * 2.6)
	# S23-4: the storm: whole, parted (the Eye is open), or over and gone.
	var calm := 1.0 if StormIsles.calm_on.has(StormIsles.EYE) else 0.0
	_calm = calm if _calm < 0.0 else move_toward(_calm, calm, delta / 9.0)
	_to_eye.visible = StormIsles.eye_open
	_open = move_toward(_open, 1.0 if StormIsles.eye_open else 0.0, delta / 6.0)
	for k in _storm_mats.size():
		_storm[k].visible = _calm < 1.0
		_storm_mats[k].set_shader_parameter("thick", (1.25 if k == 0 else 0.8) * (1.0 - _calm) * (1.0 - 0.45 * _open))
	for m in _storm_mats:
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("hazy", hazy * 0.92)
		m.set_shader_parameter("day", day)
		m.set_shader_parameter("flash", _flash * _flash * 1.4)
	_lanes.visible = far < NEAR
	_up.visible = far > StormIsles.FAR * 0.6 and been.is_valid() and been.call()
	_lane_mat.set_shader_parameter("day", day)
	_bolt.visible = _flash > 0.55 and not comfort
	_next -= delta if _calm < 0.5 else 0.0
	if _next <= 0.0:
		_next = randf_range(LIGHTENS.x, LIGHTENS.y)
		_lighten(far)


func _lighten(far: float) -> void:
	_flash = 0.35 if comfort else 1.0
	_bolt.mesh = make_bolt(randf() * TAU)
	_bolt.position = _middle
	if far < NEAR and strike.is_valid():
		strike.call(clampf(1.0 - far / NEAR, 0.0, 0.7))


# --- Shapes -------------------------------------------------------------------------------------

## Isle `one` as a coarse shape round its middle: its top, the rock tapering down under it, and its tower.
static func make_isle(p_seed: int, one: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var id: int = one.id
	var rock := Color(0.36, 0.33, 0.42) if id == StormIsles.EYE else Color(0.47, 0.46, 0.49)
	var top := rock if id in [1, StormIsles.EYE] else Color(0.36, 0.55, 0.3)
	var rings: Array[Array] = [[0.0, -1.0, top], [0.93, -1.2, top], [0.93, -2.4, rock], [0.75, -5.0, rock.darkened(0.1)], [0.42, -9.0, rock.darkened(0.2)], [0.0, -11.0, rock.darkened(0.3)]]
	var at := func(ring: Array, k: int) -> Vector3:
		var a := TAU * k / SIDES
		var dir := Vector2.from_angle(a)
		var p := Vector2(dir.x * float(one.long), dir.y) * float(one.radius)
		var far := p.rotated(one.turn)
		var o := StormIsles.out_of(p_seed, one, one.at.x + far.x, one.at.y + far.y)
		far *= float(ring[0]) / maxf(o, 0.1)
		return Vector3(far.x, ring[1] * (1.0 + 0.2 * sin(a * 5.0) if ring[0] > 0.0 and ring[1] < -4.0 else 1.0), far.y)
	for i in rings.size() - 1:
		for k in SIDES:
			var quad: Array[Vector3] = [at.call(rings[i], k), at.call(rings[i], k + 1), at.call(rings[i + 1], k + 1), at.call(rings[i + 1], k)]
			for j: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(rings[i][2] if j < 2 else rings[i + 1][2])
				st.add_vertex(quad[j])
	if id != StormIsles.LANDING:
		var c := StormIsles.tower_spot(one) - (one.at as Vector2i)
		var eye := id == StormIsles.EYE
		_post(st, Vector3(c.x, -1.0, c.y), 5.0 if eye else 3.2, 1.6 if eye else 2.6, 26.0 if eye else 22.0, Color(0.27, 0.24, 0.33) if eye else Color(0.55, 0.53, 0.5))
		if not eye:
			var face := StormIsles.facing(one)
			var hub := Vector3(c.x + face.x * 5.0, 17.5, c.y + face.y * 5.0)
			var side := Vector3(-face.y, 0, face.x)
			for way: Vector3 in [side, -side, Vector3.UP, Vector3.DOWN]:
				var w := way.cross(Vector3(face.x, 0, face.y)) * 0.6
				for p: Vector3 in [hub - w, hub + w, hub + way * 8.5 + w, hub - w, hub + way * 8.5 + w, hub + way * 8.5 - w]:
					st.set_color(Color(0.62, 0.48, 0.3))
					st.add_vertex(p)
	st.index()
	st.generate_normals()
	return st.commit()


static func _post(st: SurfaceTool, at: Vector3, wide: float, narrow: float, tall: float, color: Color) -> void:
	for k in 8:
		var a := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0))
		var b := Vector3(cos(TAU * (k + 1) / 8.0), 0, sin(TAU * (k + 1) / 8.0))
		for p: Vector3 in [a * wide, a * narrow + Vector3.UP * tall, b * narrow + Vector3.UP * tall, a * wide, b * narrow + Vector3.UP * tall, b * wide,
				a * narrow + Vector3.UP * tall, Vector3.UP * (tall + narrow), b * narrow + Vector3.UP * tall]:
			st.set_color(color)
			st.add_vertex(at + p)


## The storm: a funnel of cloud, `wide` times its size.
static func make_funnel(wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var rings: Array[Vector2] = []
	for i in FUNNEL.size() - 1:
		for j in 4:
			rings.append(FUNNEL[i].cubic_interpolate(FUNNEL[i + 1], FUNNEL[maxi(i - 1, 0)], FUNNEL[mini(i + 2, FUNNEL.size() - 1)], j / 4.0))
	rings.append(FUNNEL[FUNNEL.size() - 1])
	for i in rings.size() - 1:
		for k in n:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var ring := rings[i + c.x]
				var a := TAU * (k + c.y) / n
				st.set_uv(Vector2(float(k + c.y) / n, float(i + c.x) / (rings.size() - 1)))
				st.set_normal(Vector3(cos(a), 0.0, sin(a)))
				st.add_vertex(Vector3(cos(a) * ring.x * wide, ring.y, sin(a) * ring.x * wide))
	return st.commit()


## A tube along `points`, wider in its middle. UV.y counts blocks along it.
static func make_lane(points: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var rings: Array[PackedVector3Array] = []
	var far := PackedFloat32Array([0.0])
	for i in points.size():
		var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := way.cross(Vector3.UP).normalized()
		var up := side.cross(way)
		var r := 1.5 + 1.1 * sin(PI * i / (points.size() - 1.0))
		var ring := PackedVector3Array()
		for k in n + 1:
			var a := TAU * k / n
			ring.append(points[i] + (side * cos(a) + up * sin(a)) * r)
		rings.append(ring)
		if i > 0:
			far.append(far[i - 1] + points[i].distance_to(points[i - 1]))
	for i in points.size() - 1:
		for k in n:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				st.set_uv(Vector2(float(k + c.y) / n, far[i + c.x]))
				st.add_vertex(rings[i + c.x][k + c.y])
	return st.commit()


## A bolt down the side of the storm, at angle `a`: a crooked band, and a fork.
static func make_bolt(a: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-sin(a), 0, cos(a))
	var starts: Array[Vector3] = [out * 62.0 + Vector3.UP * 50.0]
	for fork in 2:
		var p := starts[fork]
		for i in (9 if fork == 0 else 5):
			var q := p + Vector3.DOWN * randf_range(8.0, 13.0) + side * randf_range(-8.0, 8.0) - out * randf_range(0.0, 1.5)
			var w := side * (0.55 if fork == 0 else 0.3)
			for v: Vector3 in [p - w, p + w, q + w, p - w, q + w, q - w]:
				st.add_vertex(v)
			p = q
			if fork == 0 and i == 3:
				starts.append(p)
	return st.commit()
