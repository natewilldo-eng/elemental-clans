class_name RopeLine
extends Node3D
## S25-1: the rope of a grappling hook and the hook at its end, from a player's hand to PlayerController.hook. One for each player, on every peer; only looks.

const STEPS := 14
const SIDES := 5
const THICK := 0.021
const ROPE := Color(0.78, 0.67, 0.46)

var player: PlayerController
## How long the rope is, if it hangs loose (the player here; the others' is always tight).
var length := 0.0
var _rope := MeshInstance3D.new()
var _mesh := ImmediateMesh.new()
var _hook := MeshInstance3D.new()
var _mat := StandardMaterial3D.new()


func _init(p: PlayerController) -> void:
	player = p
	name = "RopeLine"


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY  # (it would keep the player's place else)
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = ROPE
	_mat.roughness = 1.0
	_rope.mesh = _mesh
	add_child(_rope)
	_hook.mesh = SoftShape.mesh(claw(Vector3.ZERO))
	_hook.material_override = HeldTool._material()
	add_child(_hook)
	visible = false


## The three prongs and the shaft, the point at `at`, the shaft along +Y.
static func claw(at: Vector3) -> Array:
	var iron := HeldTool.IRON
	var out := [SoftShape.shape(Vector3(0.05, 0.3, 0.05), at + Vector3(0, 0.12, 0), iron, Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.1, 0.04, 0.1), at + Vector3(0, 0.28, 0), iron.darkened(0.3), Vector3.ZERO, SoftShape.DISC)]
	for i in 3:
		var a := TAU * i / 3.0
		var way := Vector3(cos(a), 0, sin(a))
		out.append(SoftShape.shape(Vector3(0.045, 0.2, 0.045), at + way * 0.08 + Vector3(0, -0.01, 0), iron, Vector3(way.z * 0.9, 0, -way.x * 0.9), SoftShape.PILL))
		out.append(SoftShape.shape(Vector3(0.04, 0.17, 0.04), at + way * 0.17 + Vector3(0, 0.08, 0), iron.lightened(0.15), Vector3(-way.z * 0.35, 0, way.x * 0.35), SoftShape.PILL))
	return out


## Where the rope leaves the hand.
func _hand() -> Vector3:
	if player.is_local() and player.sees_from_eyes():
		var cam := player.head.global_transform
		return cam * Vector3(0.27, -0.27, -0.5)
	return player.global_position + player.global_basis * Vector3(0.28, 1.45, -0.3)


func _process(_delta: float) -> void:
	visible = player.hook != Vector3.ZERO
	if not visible:
		return
	var from := _hand()
	var to := player.hook
	var way := to - from
	var far := way.length()
	if far < 0.05:
		return
	_hook.global_position = to
	_hook.global_basis = Basis(Quaternion(Vector3.UP, -way / far)) if way.normalized().dot(Vector3.UP) < 0.999 else Basis(Vector3.RIGHT, PI)
	var sag := sqrt(maxf(length * length - far * far, 0.0)) * 0.45 if length > far else 0.0
	sag = minf(sag, maxf(4.0, far * 0.3))
	var a := way.cross(Vector3.UP).normalized() if absf(way.normalized().y) < 0.99 else Vector3.RIGHT
	var b := a.cross(way).normalized()
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for i in STEPS:
		var p := _at(from, way, sag, float(i) / STEPS)
		var q := _at(from, way, sag, float(i + 1) / STEPS)
		for s in SIDES:
			var n := a * cos(TAU * s / SIDES) + b * sin(TAU * s / SIDES)
			var m := a * cos(TAU * (s + 1) / SIDES) + b * sin(TAU * (s + 1) / SIDES)
			for v: Array in [[p, n], [q, n], [q, m], [p, n], [q, m], [p, m]]:
				_mesh.surface_set_normal(v[1])
				_mesh.surface_add_vertex(v[0] + (v[1] as Vector3) * THICK)
	_mesh.surface_end()


static func _at(from: Vector3, way: Vector3, sag: float, t: float) -> Vector3:
	return from + way * t - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
