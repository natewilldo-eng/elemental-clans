class_name PersonFigure
extends Node3D
## A blocky person built from boxes in code: boots, trousers, tunic, arms, head and hair, in any colours. The
## people of the world (NpcBody) and the players (PlayerBody) are both one. Its feet are at its origin and it
## faces -Z. It only draws and moves its limbs.

## True while walking (legs and arms swing).
var walking := false
## True while sitting (legs forward).
var sitting := false
## True while hanging from a kite (arms up).
var arms_up := false
## How fast the legs go (1 at a walk).
var pace := 1.0

var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _head: Node3D
var _anim := 0.0
var _swing := 0.0


## Builds the figure in the colours of `look`: {skin, hair, tunic, trousers, boots} and, if it has one, a cloak.
## `wear`: the accessories it has on (S5-19: ids, see Accessories).
func build(look: Dictionary, wear: Array[String] = []) -> void:
	for c in get_children():
		c.free()
	_legs.clear()
	_arms.clear()
	var mats := {}
	for part: String in look:
		var m := StandardMaterial3D.new()
		m.albedo_color = look[part]
		mats[part] = m
	for x: float in [-0.11, 0.11]:
		var hip := Node3D.new()  # each leg swings about its top
		hip.position = Vector3(x, 0.8, 0)
		add_child(hip)
		hip.add_child(_box(Vector3(0.18, 0.7, 0.2), mats.trousers, Vector3(0, -0.35, 0)))
		hip.add_child(_box(Vector3(0.2, 0.12, 0.27), mats.boots, Vector3(0, -0.74, -0.025)))
		_legs.append(hip)
	add_child(_box(Vector3(0.46, 0.6, 0.26), mats.tunic, Vector3(0, 1.1, 0)))
	add_child(_box(Vector3(0.48, 0.08, 0.28), mats.trousers, Vector3(0, 0.84, 0)))  # belt
	if mats.has("cloak"):
		add_child(_box(Vector3(0.5, 0.75, 0.06), mats.cloak, Vector3(0, 1.02, 0.16)))
	for x: float in [-0.3, 0.3]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(x, 1.36, 0)
		add_child(shoulder)
		shoulder.add_child(_box(Vector3(0.14, 0.58, 0.16), mats.tunic, Vector3(0, -0.27, 0)))
		shoulder.add_child(_box(Vector3(0.12, 0.1, 0.14), mats.skin, Vector3(0, -0.6, 0)))  # hand
		_arms.append(shoulder)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.6, 0)
	add_child(_head)
	_head.add_child(_box(Vector3(0.36, 0.36, 0.34), mats.skin, Vector3.ZERO))
	_head.add_child(_box(Vector3(0.4, 0.12, 0.39), mats.hair, Vector3(0, 0.17, 0.015)))
	_head.add_child(_box(Vector3(0.4, 0.3, 0.1), mats.hair, Vector3(0, 0.02, 0.16)))  # hair at the back
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.1, 0.1)
	for x: float in [-0.08, 0.08]:
		_head.add_child(_box(Vector3(0.05, 0.05, 0.02), dark, Vector3(x, 0.02, -0.175)))  # eyes
	for id in wear:
		for b: Dictionary in Accessories.all().get(id, {}).get("boxes", []):
			var m := StandardMaterial3D.new()
			m.albedo_color = b.color
			(_head if b.on == "head" else self as Node3D).add_child(_box(b.size, m, b.at))


## Turns the head up or down (radians).
func look_up(pitch: float) -> void:
	if _head != null:
		_head.rotation.x = clampf(pitch, -0.9, 0.9)


func _process(delta: float) -> void:
	_anim += delta * 7.0 * pace
	_swing = move_toward(_swing, 0.5 if walking and not sitting else 0.0, delta * 4.0)  # (it settles, never snaps)
	for i in _legs.size():
		var swing := sin(_anim + i * PI) * _swing
		_legs[i].rotation.x = PI * 0.45 if sitting else swing
		_arms[i].rotation.x = PI * 0.95 if arms_up else (0.7 if sitting else -swing * 0.8)


## A floating name, `height` above the feet.
static func name_tag(text: String, height: float) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, height, 0)
	tag.pixel_size = 0.004
	tag.outline_size = 8
	tag.modulate = Color(1, 0.97, 0.85)
	return tag


static func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m
