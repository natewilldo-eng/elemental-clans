class_name SoftShape
extends RefCounted
## S8-17: smooth, rounded shapes for people, built in code: anything from a ball to a cushion with soft corners, wider at
## one end than the other, and curved if need be. Many of them make one mesh, coloured by its vertices.
## A shape is stretched from a pattern that is worked out once for each kind, so the engine does nearly all the work.

## How round a shape is, up and down (x) and around (y): 1 is a circle, near 0 has corners.
const BALL := Vector2(1.0, 1.0)
const PILL := Vector2(0.6, 1.0)
const CUSHION := Vector2(0.65, 0.65)
const BLOCK := Vector2(0.4, 0.45)
const DISC := Vector2(0.35, 1.0)
## A turn that lays a shape's length across the face: its height goes to the side, and its `bend` lifts its ends.
const ACROSS := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
## How finely a shape is made, by how long it is: up to so many metres, so many parts around and so many rings.
static var _fine: Array[Vector3] = [Vector3(0.06, 6, 3), Vector3(0.13, 8, 4), Vector3(0.3, 12, 7), Vector3(INF, 26, 13), Vector3(INF, 16, 10)]
## How finely what is looked at closest is made (a shape's "detail"): the eyes.
const FINEST := 4
const SLIM := 0.25

## Far off (where this many metres are no more than a pixel) half of the parts around do.
const FAR_EDGE := 0.018

static var _patterns := {}  # what kind -> {points, normals, order, far}


## One shape for mesh(): `size` over all, middle, colour, turn (radians), how round, how wide its top and bottom are
## (1: all of `size`), and `bend`: how far its ends lean to +z, as a part of its depth.
static func shape(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := BALL, top := 1.0, bottom := 1.0, bend := 0.0) -> Dictionary:
	return {"size": size, "at": at, "color": color, "basis": Basis.from_euler(turn), "kind": kind, "top": top, "bottom": bottom, "bend": bend}


## A thin curved line across the front, `width` wide, `thick` high and `deep`: its ends `lift` higher than its middle.
static func curve(width: float, thick: float, deep: float, lift: float, at: Vector3, color: Color, turn := Vector3.ZERO) -> Dictionary:
	var s := shape(Vector3(deep, width, thick), at, color, Vector3.ZERO, BALL, 1.0, 1.0, lift / thick * 2.0)
	s.basis = Basis.from_euler(turn) * ACROSS
	return s


static func mesh(shapes: Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	var far := PackedInt32Array()
	for s: Dictionary in shapes:
		var size: Vector3 = s.size
		var long := maxf(size.x, maxf(size.y, size.z))
		var p := _pattern(s.kind, s.top, s.bottom, s.bend, s.get("detail", _detail(long, size)))
		var first := points.size()
		var half := size / 2.0
		var turn: Basis = s.basis
		points.append_array(Transform3D(turn * Basis.from_scale(half), s.at) * (p.points as PackedVector3Array))
		# (Their length does not matter: they are stored as directions.)
		normals.append_array(Transform3D(turn * Basis.from_scale(Vector3.ONE / half * long), Vector3.ZERO) * (p.normals as PackedVector3Array))
		var c := PackedColorArray()
		c.resize(points.size() - first)
		c.fill(s.color)
		colors.append_array(c)
		for i: int in p.order:
			order.append(first + i)
		for i: int in p.far:
			far.append(first + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {FAR_EDGE: far})
	return m


## How far in front (towards -z) of its own middle the surface of a shape of `size` and `kind` lies at x, y; 0 beside it.
static func front(size: Vector3, kind: Vector2, x: float, y: float) -> float:
	var up := pow(absf(y / size.y * 2.0), 2.0 / kind.x)
	if up >= 1.0:
		return 0.0
	var around := pow(1.0 - up, kind.x / kind.y) - pow(absf(x / size.x * 2.0), 2.0 / kind.y)
	return pow(around, kind.y / 2.0) * size.z / 2.0 if around > 0.0 else 0.0


static func _detail(long: float, size: Vector3) -> int:
	if long > _fine[2].x and size.x + size.y + size.z - long - minf(size.x, minf(size.y, size.z)) < SLIM:
		return FINEST  # (S26-1: an arm or a leg: no more than that is seen of it)
	var i := 0
	while long > _fine[i].x:
		i += 1
	return i


## A shape 2 wide, high and deep, about its middle.
static func _pattern(kind: Vector2, top: float, bottom: float, bend: float, detail: int) -> Dictionary:
	var key := [kind, top, bottom, snappedf(bend, 0.01), detail]
	if _patterns.has(key):
		return _patterns[key]
	var around := int(_fine[detail].y)
	var rings := int(_fine[detail].z)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for r in rings + 1:
		var a := PI * r / rings - PI / 2.0
		for i in around:
			var b := TAU * i / around
			var p := Vector3(_pow(cos(a), kind.x) * _pow(cos(b), kind.y), _pow(sin(a), kind.x), _pow(cos(a), kind.x) * _pow(sin(b), kind.y))
			var n := Vector3(_pow(cos(a), 2.0 - kind.x) * _pow(cos(b), 2.0 - kind.y), _pow(sin(a), 2.0 - kind.x), _pow(cos(a), 2.0 - kind.x) * _pow(sin(b), 2.0 - kind.y))
			if r == 0 or r == rings:
				p = Vector3(0, signf(sin(a)), 0)
				n = p
			var wide := lerpf(bottom, top, (p.y + 1.0) / 2.0)
			n = Vector3(n.x / wide, n.y - (top - bottom) / 2.0 / wide * (p.x * n.x + p.z * n.z), n.z / wide)
			p = Vector3(p.x * wide, p.y, p.z * wide + bend * p.y * p.y)
			n.y -= 2.0 * bend * p.y * n.z
			points.append(p)
			normals.append(n.normalized())
	var out := {"points": points, "normals": normals, "order": _order(around, rings, 1), "far": _order(around, rings, 2)}
	_patterns[key] = out
	return out


## The triangles between `rings` rings of `around` points, taking each `step`th point.
static func _order(around: int, rings: int, step: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in rings:
		for i in range(0, around, step):
			var here := r * around + i
			var next := r * around + (i + step) % around
			if r > 0:
				out.append_array([here, next, here + around])
			if r < rings - 1:
				out.append_array([next, next + around, here + around])
	return out


static func _pow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e) if absf(v) > 0.0001 else 0.0
