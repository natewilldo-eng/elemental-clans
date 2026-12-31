class_name DeepView
extends Node3D
## S24-1: how Bellhaven and its sea look: kelp and sea fans on the bed, shoals round the dome, a great ray, bubbles, the diving bell on its chain;
## and how dark and blue it is down there (`amounts`, for DayNight). Only looks: every peer makes it from the seed.

const NEAR := 190.0
const KELP := 620
const FANS := 420
const PATIENCE := 0.004  # seconds of planting a frame

var world_seed := 0
var camera: Callable
## Callable() -> {peer: Node3D}: the players' bodies.
var bodies: Callable
## How far the camera is down in the deep water (x) and in the dry air of the city (y), 0..1.
var amounts := Vector2.ZERO

var _made := false
var _planted := 0
var _kelp: MultiMesh
var _fans: MultiMesh
var _bells: Array[Node3D] = []
var _chain: MeshInstance3D
var _stuff := Node3D.new()

static var _bell_mesh: ArrayMesh


func setup(p_seed: int) -> void:
	world_seed = p_seed
	set_process(Bellhaven.exists())


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := cam.global_position
	var there := Bellhaven.near(world_seed, at, NEAR)
	var deep := 0.0
	var dry := 0.0
	if there and at.y < TerrainGenerator.SEA_LEVEL and Bellhaven.near(world_seed, at, Bellhaven.REACH):
		deep = smoothstep(TerrainGenerator.SEA_LEVEL - 1.0, TerrainGenerator.SEA_LEVEL - 16.0, at.y)
		dry = deep if Bellhaven.in_dome(world_seed, at) else 0.0
	amounts = Vector2(move_toward(amounts.x, deep, delta * 0.9), move_toward(amounts.y, dry, delta * 1.6))
	if there and not _made:
		_make()
	if not _made:
		return
	_stuff.visible = there
	if there:
		_plant()
		_hang_bells(at)


func _make() -> void:
	_made = true
	add_child(_stuff)
	_kelp = _field(_blades(), KELP, 0.0)
	_fans = _field(_fan(), FANS, 1.0)
	var c := Bellhaven.center(world_seed)
	var mid := Vector3(c.x + 0.5, Bellhaven.FLOOR, c.y + 0.5)
	_shoal(mid, 70, 38.0, 6.0, 14.0, 0.011, Color(0.95, 0.72, 0.3), 0.55)
	_shoal(mid, 60, 42.0, 7.0, 25.0, -0.013, Color(0.5, 0.8, 0.95), 0.45)
	_shoal(mid, 46, 58.0, 9.0, 12.0, 0.008, Color(0.9, 0.45, 0.42), 0.7)
	_shoal(mid, 34, 24.0, 6.0, 33.0, -0.017, Color(0.85, 0.9, 0.95), 0.5)
	_ray(mid)
	# The lamp that the city kept burning, at the top of its tower: it is what lights the streets.
	for at: Array in [[Vector3(0, 27, 0), 40.0, 2.2], [Vector3(0, 9, 14), 26.0, 0.7]]:
		var lamp := OmniLight3D.new()
		lamp.position = mid + (at[0] as Vector3)
		lamp.omni_range = at[1]
		lamp.light_energy = at[2]
		lamp.omni_attenuation = 0.7
		lamp.light_color = Color(1.0, 0.86, 0.64)
		lamp.light_specular = 0.2
		_stuff.add_child(lamp)
	_bubbles()
	_chain = MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.05
	rod.bottom_radius = 0.05
	rod.radial_segments = 6
	rod.rings = 1
	_chain.mesh = rod
	_chain.material_override = _plain(Color(0.42, 0.36, 0.28))
	_stuff.add_child(_chain)


## An empty bed of `count` plants of `mesh`.
func _field(mesh: Mesh, count: int, stiff: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var out := MultiMeshInstance3D.new()
	out.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/deep_kelp.gdshader")
	mat.set_shader_parameter("sway", 1.0 - 0.6 * stiff)
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := Bellhaven.center(world_seed)
	out.custom_aabb = AABB(Vector3(c.x - Bellhaven.REACH, Bellhaven.FLOOR - 12.0, c.y - Bellhaven.REACH), Vector3(Bellhaven.REACH * 2.0, 60.0, Bellhaven.REACH * 2.0))
	_stuff.add_child(out)
	return mm


## A few plants more, as long as there are any to come: asking for the bed under each takes a moment.
func _plant() -> void:
	var until := Time.get_ticks_usec() + int(PATIENCE * 1000000.0)
	var c := Bellhaven.center(world_seed)
	var built := Bellhaven.built(world_seed)
	while _planted < 5200 and Time.get_ticks_usec() < until and (_kelp.visible_instance_count < KELP or _fans.visible_instance_count < FANS):
		var k := _planted
		_planted += 1
		var out := 36.0 + 68.0 * sqrt(TerrainGenerator.roll(world_seed ^ 0x61, k, 1))
		var p := c + Vector2.from_angle(TAU * TerrainGenerator.roll(world_seed ^ 0x62, k, 2)) * out
		var cell := Vector2i(p.floor())
		var g := Bellhaven.garden(world_seed, p.x, p.y)
		var off := cell - Bellhaven.middle(world_seed)
		var r := TerrainGenerator.roll(world_seed ^ 0x63, k, 3)
		if built.has(cell) or mini(absi(off.x), absi(off.y)) < 4 and out < 66.0 or Bellhaven.weight(world_seed, cell.x, cell.y) < 0.35:
			continue
		var place := DeepPlaces.at_site(world_seed, p.x, p.y, 13.0)
		if place >= 0 and place != DeepPlaces.KELP:
			continue  # (S24-2: room for what is there)
		var kelp := g < -0.02 or absi(off.x) < 24 and off.y > 40  # (and the kelp forest is one)
		if not kelp and r > 0.6:
			continue
		var mm := _kelp if kelp else _fans
		var i := mm.visible_instance_count
		if i >= mm.instance_count:
			continue
		var y := float(TerrainGenerator.height_at(world_seed, cell.x, cell.y)) + 0.95
		var tall := (7.0 + 17.0 * r) if kelp else (0.7 + 1.5 * r)
		tall = minf(tall, TerrainGenerator.SEA_LEVEL - 2.0 - y)
		var wide := (1.0 + 0.5 * r) if kelp else tall * 1.1
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r * 40.0).scaled(Vector3(wide, tall, wide)), Vector3(p.x, y, p.y)))
		var hue := TerrainGenerator.roll(world_seed ^ 0x64, k, 4)
		mm.set_instance_color(i, (Color(0.3, 0.42, 0.14).lerp(Color(0.5, 0.52, 0.18), hue) if kelp else [Color(0.86, 0.4, 0.5), Color(0.95, 0.66, 0.35), Color(0.55, 0.5, 0.88), Color(0.4, 0.78, 0.72)][int(hue * 4.0) % 4]))
		mm.set_instance_custom_data(i, Color(r, 0, 0, 0))
		mm.visible_instance_count = i + 1


## Three long leaves on one root, each a strip that narrows to its tip. One block high; the instance makes it tall.
static func _blades() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 9
	for b in 3:
		var turn := Basis(Vector3.UP, TAU * b / 3.0)
		var root := turn * Vector3(0.22, 0, 0)
		var high := 1.0 - 0.17 * b
		for i in STEPS:
			var ys := [i / float(STEPS), (i + 1) / float(STEPS)]
			var q := PackedVector3Array()
			for y: float in ys:
				var w := (0.16 + 0.1 * sin(y * 26.0 + b)) * (1.0 - y * y * 0.75)
				for s: float in [-1.0, 1.0]:
					q.append(root + turn * Vector3(0.06 * sin(y * 13.0), 0, w * s) + Vector3(0, y * high, 0))
			for k: int in [0, 1, 2, 2, 1, 3]:
				st.set_normal(turn * Vector3.RIGHT)
				st.set_color(Color.WHITE)
				st.add_vertex(q[k])
	return st.commit()


## A sea fan: a stem and fingers in one plane, and another across it.
static func _fan() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 2:
		var turn := Basis(Vector3.UP, PI * 0.5 * b)
		for f in 7:
			var a := (f - 3) * 0.27
			var way := Vector3(sin(a), cos(a), 0)
			var side := Vector3(way.y, -way.x, 0) * 0.045
			var long := 0.95 - absf(f - 3) * 0.07
			for v: Vector3 in [Vector3.ZERO - side * 0.5, way * long * 0.7 - side * 1.6, way * long * 0.7 + side * 1.6, way * long * 0.7 - side * 1.6, way * long, way * long * 0.7 + side * 1.6]:
				st.set_normal(turn * Vector3.BACK)
				st.set_color(Color.WHITE)
				st.add_vertex(turn * v)
	return st.commit()


## `count` fish round `mid`, `out` blocks out (give or take `spread`), about `up` high. They go round in `1 / speed` seconds.
func _shoal(mid: Vector3, count: int, out: float, spread: float, up: float, speed: float, color: Color, size: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _fish(size)
	mm.instance_count = count
	for i in count:
		var r := TerrainGenerator.roll(world_seed ^ 0x71, i, count)
		var q := TerrainGenerator.roll(world_seed ^ 0x72, i, count)
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, color.lerp(Color.WHITE, 0.25 * q))
		mm.set_instance_custom_data(i, Color(pow(r, 1.5) * 0.24, out + (q - 0.5) * spread, up + (TerrainGenerator.roll(world_seed ^ 0x73, i, count) - 0.5) * 5.0, q))
	_swims(mm, mid, out + 14.0, speed, 0.0, 0.12)


func _swims(mm: MultiMesh, mid: Vector3, reach: float, speed: float, wings: float, glow: float) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.position = mid
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/deep_fish.gdshader")
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("wings", wings)
	mat.set_shader_parameter("glow", glow)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-reach, -4, -reach), Vector3(reach * 2.0, 60, reach * 2.0))
	_stuff.add_child(node)


static func _fish(size: float) -> ArrayMesh:
	return SoftShape.mesh([SoftShape.shape(Vector3(0.22, 0.4, 0.95) * size, Vector3.ZERO, Color.WHITE),
		SoftShape.shape(Vector3(0.06, 0.42, 0.3) * size, Vector3(0, 0, 0.58) * size, Color(0.8, 0.8, 0.85)),
		SoftShape.shape(Vector3(0.05, 0.26, 0.34) * size, Vector3(0, 0.22, 0.02) * size, Color(0.8, 0.8, 0.85)),
		SoftShape.shape(Vector3(0.25, 0.09, 0.09) * size, Vector3(0, 0.05, -0.3) * size, Color(0.08, 0.08, 0.1))])


## The great ray that goes round the dome, slowly, all day and all night.
func _ray(mid: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 10
	var back := func(u: float, v: float, over: float) -> Vector3:  # u across (-1..1), v from head to tail (0..1)
		var w := 6.2 * u
		var lead := -2.6 + 2.6 * pow(absf(u), 1.3)
		var trail := 2.6 - 1.5 * sin(absf(u) * PI) - 1.2 * absf(u)
		var thick := 0.55 * (1.0 - absf(u)) * sin(PI * clampf(v, 0.02, 0.98)) + 0.03
		return Vector3(w, thick * over, lerpf(lead, maxf(trail, lead + 0.05), v))
	for over: float in [1.0, -1.0]:
		var c := Color(0.2, 0.31, 0.42) if over > 0.0 else Color(0.86, 0.9, 0.92)
		for i in N * 2:
			for j in 4:
				var us := [i / float(N) - 1.0, (i + 1) / float(N) - 1.0]
				var q := [back.call(us[0], j / 4.0, over), back.call(us[1], j / 4.0, over), back.call(us[0], (j + 1) / 4.0, over), back.call(us[1], (j + 1) / 4.0, over)]
				for k: int in [0, 1, 2, 2, 1, 3]:
					st.set_color(c.lightened(0.35) if over > 0.0 and (i * 7 + j * 3) % 11 == 0 else c)
					st.set_normal(Vector3(0, over, 0))
					st.add_vertex(q[k])
	for v: Vector3 in [Vector3(-0.12, 0.05, 2.3), Vector3(0.12, 0.05, 2.3), Vector3(0, 0.05, 7.0)]:
		st.set_color(Color(0.2, 0.31, 0.42))
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(0.0, 45.0, 26.0, 0.3))
	_swims(mm, mid, 60.0, 0.0075, 1.0, 0.03)


func _bubbles() -> void:
	var from: Array[Vector4] = []
	for v: Vector3 in Bellhaven.bubbles(world_seed):
		for i in 26:
			from.append(Vector4(v.x, v.y, v.z, Bellhaven.STREAM_HIGH + 8.0))
	var down := Bellhaven.bell_down(world_seed)
	for i in 14:
		from.append(Vector4(down.x, down.y + 26.0, down.z, TerrainGenerator.SEA_LEVEL - down.y - 26.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = from.size()
	for i in from.size():
		var r := TerrainGenerator.roll(world_seed ^ 0x81, i, 1)
		var q := TerrainGenerator.roll(world_seed ^ 0x82, i, 2)
		var f := from[i]
		var w := Vector2.from_angle(q * TAU * 7.0) * r * 0.9
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(f.x + w.x, f.y, f.z + w.y)))
		mm.set_instance_custom_data(i, Color(r, (2.6 + q * 1.6) / f.w, f.w, 0.12 + 0.34 * q * q))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/deep_bubbles.gdshader")
	mat.render_priority = 1
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := Bellhaven.center(world_seed)
	node.custom_aabb = AABB(Vector3(c.x - Bellhaven.REACH, Bellhaven.FLOOR - 12.0, c.y - Bellhaven.REACH), Vector3(Bellhaven.REACH * 2.0, 70.0, Bellhaven.REACH * 2.0))
	_stuff.add_child(node)


static func _plain(c: Color) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_color = c
	out.roughness = 0.6
	return out


# --- The bell -----------------------------------------------------------------------------------

## A bell round everybody who is on the way in it; when nobody is, one hangs at the end of the chain that is nearer.
func _hang_bells(at: Vector3) -> void:
	var low := Bellhaven.bell_down(world_seed)
	var high := Bellhaven.bell_up(world_seed)
	var hang: Array[float] = []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for body: Variant in all.values():
		if is_instance_valid(body) and body is Node3D:
			var p := (body as Node3D).global_position
			if Vector2(p.x - low.x, p.z - low.z).length() < 0.5 and p.y > low.y + 0.1 and p.y < high.y - 0.1:
				var end := minf(p.y - low.y, high.y - p.y)
				hang.append(p.y + lerpf(1.75, 0.2, smoothstep(0.0, 2.5, end)))
	if hang.is_empty():
		hang.append((low.y if absf(at.y - low.y) < absf(at.y - high.y) else high.y) + 1.75)
	while _bells.size() < hang.size():
		var b := MeshInstance3D.new()
		b.mesh = bell_mesh()
		_stuff.add_child(b)
		_bells.append(b)
	for i in _bells.size():
		_bells[i].visible = i < hang.size()
		if i < hang.size():
			_bells[i].position = Vector3(low.x, hang[i], low.z)
	var top := high.y + 5.0
	var foot: float = hang.min() + 2.5
	(_chain.mesh as CylinderMesh).height = top - foot
	_chain.position = Vector3(low.x, (top + foot) * 0.5, low.z)


## The bell: brass, round, open below, with a ring to hang from and four panes. Its rim is at y 0.
static func bell_mesh() -> ArrayMesh:
	if _bell_mesh != null:
		return _bell_mesh
	var brass := Color(0.72, 0.55, 0.28)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := PackedVector2Array([Vector2(1.36, 0.0), Vector2(1.4, 0.12), Vector2(1.24, 0.2), Vector2(1.2, 1.1), Vector2(1.12, 1.6), Vector2(0.86, 2.05), Vector2(0.45, 2.3), Vector2(0.16, 2.36), Vector2(0.14, 2.6), Vector2(0.0, 2.62)])
	const ROUND := 24
	var glass := SurfaceTool.new()  # (wide panes that can be looked through: the way down is what there is to see)
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		for k in ROUND:
			var a := TAU * k / ROUND
			var b := TAU * (k + 1) / ROUND
			var slope := line[i + 1] - line[i]
			var pane := i in [2, 3] and k % 6 != 0
			var into := glass if pane else st
			for v: Array in [[i, a], [i + 1, a], [i, b], [i, b], [i + 1, a], [i + 1, b]]:
				var q := line[v[0]]
				var n := Vector3(cos(v[1]) * slope.y, -slope.x, sin(v[1]) * slope.y).normalized()
				into.set_normal(n)
				into.set_color(Color(0.7, 0.95, 0.95, 0.13) if pane else brass.darkened(0.25) if i in [0, 1] else brass)
				into.add_vertex(Vector3(cos(v[1]) * q.x, q.y, sin(v[1]) * q.x))
	_bell_mesh = glass.commit(st.commit())
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.35
	mat.roughness = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var clear := mat.duplicate() as StandardMaterial3D
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.roughness = 0.1
	_bell_mesh.surface_set_material(0, mat)
	_bell_mesh.surface_set_material(1, clear)
	return _bell_mesh
