class_name NpcBody
extends Node3D
## How an NPC looks: a blocky figure built from boxes in code (boots, trousers, tunic, cloak, arms,
## head and hair) with a name tag above. Moved by NpcSync; this node only draws and animates.
## It has no collision: players and the cat walk through it.

## The colours of one NPC: {skin, hair, tunic, cloak, trousers, boots}.
const LOOKS := {
	"wren_ellory": {"skin": Color(0.94, 0.78, 0.64), "hair": Color(0.45, 0.25, 0.12), "tunic": Color(0.85, 0.72, 0.45),
		"cloak": Color(0.27, 0.45, 0.3), "trousers": Color(0.35, 0.3, 0.25), "boots": Color(0.25, 0.18, 0.12)},
}
const DEFAULT_LOOK := {"skin": Color(0.9, 0.75, 0.6), "hair": Color(0.3, 0.2, 0.1), "tunic": Color(0.6, 0.6, 0.7),
	"cloak": Color(0.35, 0.35, 0.5), "trousers": Color(0.3, 0.3, 0.3), "boots": Color(0.2, 0.15, 0.1)}
const TURN_SPEED := 6.0

## True while walking (legs and arms swing).
var walking := false
## The way it should face (flat); it turns towards it smoothly.
var facing := Vector3.BACK

var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _anim := 0.0


## Builds the figure for NPC `npc_id`, labelled `display_name` (and `role` under it). `own_look`: its colours, if
## they are not in LOOKS (villagers). Call before adding to the tree.
func setup(npc_id: String, display_name: String, own_look: Dictionary = {}, role: String = "") -> void:
	var look: Dictionary = own_look if not own_look.is_empty() else LOOKS.get(npc_id, DEFAULT_LOOK)
	var mats := {}
	for part: String in look:
		var m := StandardMaterial3D.new()
		m.albedo_color = look[part]
		mats[part] = m
	for x in [-0.11, 0.11]:
		var hip := Node3D.new()  # each leg swings about its top
		hip.position = Vector3(x, 0.8, 0)
		add_child(hip)
		hip.add_child(_box(Vector3(0.18, 0.7, 0.2), mats.trousers, Vector3(0, -0.35, 0)))
		hip.add_child(_box(Vector3(0.2, 0.12, 0.26), mats.boots, Vector3(0, -0.74, -0.03)))
		_legs.append(hip)
	add_child(_box(Vector3(0.46, 0.6, 0.26), mats.tunic, Vector3(0, 1.1, 0)))
	add_child(_box(Vector3(0.48, 0.08, 0.28), mats.trousers, Vector3(0, 0.84, 0)))  # belt
	add_child(_box(Vector3(0.5, 0.75, 0.06), mats.cloak, Vector3(0, 1.02, 0.16)))
	for x in [-0.3, 0.3]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(x, 1.36, 0)
		add_child(shoulder)
		shoulder.add_child(_box(Vector3(0.14, 0.58, 0.16), mats.tunic, Vector3(0, -0.27, 0)))
		shoulder.add_child(_box(Vector3(0.12, 0.1, 0.14), mats.skin, Vector3(0, -0.6, 0)))  # hand
		_arms.append(shoulder)
	var head := Node3D.new()
	head.position = Vector3(0, 1.6, 0)
	add_child(head)
	head.add_child(_box(Vector3(0.36, 0.36, 0.34), mats.skin, Vector3.ZERO))
	head.add_child(_box(Vector3(0.4, 0.12, 0.38), mats.hair, Vector3(0, 0.17, 0.02)))
	head.add_child(_box(Vector3(0.4, 0.3, 0.1), mats.hair, Vector3(0, 0.02, 0.16)))  # hair at the back
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.1, 0.1)
	for x in [-0.08, 0.08]:
		head.add_child(_box(Vector3(0.05, 0.05, 0.02), dark, Vector3(x, 0.02, -0.175)))  # eyes
	var tag := Label3D.new()
	tag.text = display_name if role == "" else "%s\n%s" % [display_name, role]
	tag.visibility_range_end = 24.0 if role != "" else 0.0
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, 2.15, 0)
	tag.pixel_size = 0.004
	tag.outline_size = 8
	tag.modulate = Color(1, 0.97, 0.85)
	add_child(tag)


func _process(delta: float) -> void:
	_anim += delta * 7.0
	for i in _legs.size():
		var swing := sin(_anim + i * PI) * 0.5 if walking else 0.0
		_legs[i].rotation.x = swing
		_arms[i].rotation.x = -swing * 0.8
	if facing.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), clampf(TURN_SPEED * delta, 0.0, 1.0))


static func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m
