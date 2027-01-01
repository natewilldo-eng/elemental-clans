class_name SkiffBody
extends SledBody
## S27-2: a sand skiff as you see and hear it: a low wooden hull on iron runners, with a mast, a boom and two sails of palm cloth. The sails belly when it
## goes and hang slack when it stands. It tips and hisses as a sled does, and throws up sand.

const SAND := Color(0.9, 0.76, 0.52)
const HULL := Color("#b07c46")
const DARK := Color("#6d4527")
const STEEL := Color("#6a7078")
const CLOTH := Color("#e9dcc0")
const STRIPE := Color("#c9603a")
const MAST := Vector3(0, 0, 0.12)

var _sails: Node3D
var _belly := 0.0

static var _skiff: ArrayMesh
static var _sail_mesh: ArrayMesh


func _ready() -> void:
	super()
	_sails = Node3D.new()
	_sails.position = MAST + Vector3(0, 0.75, 0)
	add_child(_sails)
	if _sail_mesh == null:
		_sail_mesh = sail_mesh()
	var m := MeshInstance3D.new()
	m.mesh = _sail_mesh
	var mat := _sled_mat.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	m.material_override = mat
	m.visibility_range_end = DRAW_DISTANCE
	_sails.add_child(m)


func _look() -> ArrayMesh:
	if _skiff == null:
		_skiff = PetShape.mesh(hull_shapes())
	return _skiff


func _powder_color() -> Color:
	return SAND


func _wide() -> float:
	return 1.15


## The hull, its runners, the mast and the boom, from the middle of the ground under it, front along -z.
static func hull_shapes() -> Array:
	var out := []
	for x: float in [-0.36, -0.12, 0.12, 0.36]:
		out.append(PetShape.box(Vector3(0.23, 0.06, 2.3), Vector3(x, 0.3, 0.05), HULL.lightened(0.08) if absf(x) < 0.2 else HULL))
	out.append(PetShape.box(Vector3(0.8, 0.06, 0.55), Vector3(0, 0.38, -1.25), HULL, Vector3(0.3, 0, 0)))
	out.append(PetShape.box(Vector3(0.5, 0.06, 0.4), Vector3(0, 0.52, -1.58), HULL.lightened(0.08), Vector3(0.5, 0, 0)))
	out.append(PetShape.box(Vector3(0.98, 0.26, 0.08), Vector3(0, 0.44, 1.18), DARK))
	for side: float in [-1.0, 1.0]:
		out.append(PetShape.box(Vector3(0.07, 0.2, 2.35), Vector3(side * 0.5, 0.42, 0.02), DARK))
		out.append(PetShape.box(Vector3(0.07, 0.2, 0.75), Vector3(side * 0.37, 0.5, -1.4), DARK, Vector3(0.28, -side * 0.38, 0)))
		out.append(PetShape.box(Vector3(0.09, 0.05, 2.7), Vector3(side * 0.56, 0.03, 0.0), STEEL))
		out.append(PetShape.box(Vector3(0.09, 0.05, 0.55), Vector3(side * 0.56, 0.15, -1.55), STEEL, Vector3(0.5, 0, 0)))
		for z: float in [-0.85, 0.75]:
			out.append(PetShape.box(Vector3(0.07, 0.3, 0.09), Vector3(side * 0.53, 0.17, z), DARK, Vector3(0, 0, side * 0.15)))
	for z: float in [-0.25, 0.68]:  # the thwarts one sits on
		out.append(PetShape.box(Vector3(0.9, 0.05, 0.3), Vector3(0, 0.41, z + 0.06), HULL.darkened(0.15)))
	out.append(PetShape.box(Vector3(0.1, 2.9, 0.1), MAST + Vector3(0, 1.7, 0), DARK))
	out.append(PetShape.box(Vector3(0.16, 0.12, 0.16), MAST + Vector3(0, 3.16, 0), Color("#d6a94c")))
	return out


## The great sail behind the mast and the small one before it; its foot is the boom, at the origin.
static func sail_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 8
	for sheet: Array in [[1.0, 1.5, 2.2, 0.35], [-1.0, 1.25, 1.75, 0.22]]:  # [which way along z, foot, height, belly]
		var at := func(u: float, v: float) -> Vector3:
			var along: float = u * (1.0 - v)
			return Vector3(sin(along * PI) * (1.0 - v) * sheet[3] + 0.02, 0.06 + v * sheet[2], sheet[0] * (0.07 + along * sheet[1]))
		for i in N:
			for k in N:
				var a: Vector3 = at.call(i / float(N), k / float(N))
				var b: Vector3 = at.call((i + 1) / float(N), k / float(N))
				var c: Vector3 = at.call(i / float(N), (k + 1) / float(N))
				var d: Vector3 = at.call((i + 1) / float(N), (k + 1) / float(N))
				var n := (c - a).cross(b - a).normalized()
				var color := STRIPE if k == 2 or k == 3 else CLOTH.darkened(0.04 * (k % 2))
				for v: Vector3 in [a, b, c, c, b, d]:
					st.set_normal(n if n.x > 0.0 else -n)
					st.set_color(color)
					st.add_vertex(v)
	return st.commit()


func show_at(at: Dictionary, delta: float, rowed: bool) -> void:
	super(at, delta, rowed)
	_age += delta
	var full := clampf(absf(float(at.speed)) / 7.0, 0.0, 1.0)
	_belly = lerpf(_belly, 0.25 + full + 0.06 * sin(_age * (3.0 + 9.0 * full)), 1.0 - exp(-4.0 * delta))
	_sails.scale.x = _belly
	_sails.rotation.y = lerpf(_sails.rotation.y, 0.32 * full + 0.12 * sin(_age * 0.9) * (1.0 - full), 1.0 - exp(-3.0 * delta))
