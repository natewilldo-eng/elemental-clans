class_name DawnView
extends Node3D
## S17-1: what of the story's end (EndingSync) is no blocks: the Snuffer's iron door, with a lantern over it for every lamp of the valley, which
## burns while that lamp does; and the lamp book on its stand in the square, once he has been beaten. Only looks and sounds.

const FAR := 56.0
const IRON := Color(0.1, 0.1, 0.13)
const EDGE := Color(0.24, 0.24, 0.28)
const RUST := Color(0.36, 0.2, 0.14)
const WOOD := Color(0.42, 0.29, 0.18)
const PAGE := Color(0.93, 0.88, 0.74)
const LEAF := Vector2(1.3, 3.0)
## The lanterns hang in an arch round this point over the door's foot, so far from it.
const ARCH := Vector3(0, 2.45, -0.12)
const ARCH_FAR := 1.95
const OPEN_TURN := 1.75

var sync: EndingSync

var _door: Node3D
var _leaves: Array[Node3D] = []
var _lanterns: Array[StandardMaterial3D] = []
var _ids: Array = []
var _now: Array[float] = []
var _light: OmniLight3D
var _within: OmniLight3D
var _stand: Node3D
var _look_in := 0.0
var _turned := 0.0


func setup(p_sync: EndingSync) -> void:
	sync = p_sync
	sync.changed.connect(func(what: String) -> void:
		if what == "open" and _door != null:
			BlockEffects.sound(self, _door.global_position + Vector3(0, 1.5, 0), HeartView.iron(), 5.0).pitch_scale = 0.55)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_look()
	if _door == null or not _door.visible:
		return
	_turned = move_toward(_turned, 1.0 if sync.open else 0.0, delta * 0.5)
	for i in 2:
		_leaves[i].rotation.y = (1.0 if i == 0 else -1.0) * OPEN_TURN * smoothstep(0.0, 1.0, _turned)
	var all := 0.0
	var time := Time.get_ticks_msec() * 0.001
	for i in _lanterns.size():
		_now[i] = move_toward(_now[i], 1.0 if sync.story.lit.has(_ids[i]) else 0.0, delta * 0.7)
		all += _now[i]
		_lanterns[i].emission_energy_multiplier = _now[i] * (2.0 + 0.25 * sin(time * 7.0 + i * 1.9))
		_lanterns[i].albedo_color = Color(0.13, 0.15, 0.19).lerp(Color(1.0, 0.78, 0.45), _now[i])
	_light.light_energy = 0.3 + all * 0.3
	_light.light_color = HeartView.COLD.lerp(HeartView.FLAME, clampf(all / 2.0, 0.0, 1.0))
	_within.light_energy = _turned * 1.4


## Twice a second: whether they are there, and near enough to be seen.
func _look() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or sync == null:
		return
	if _door == null and not sync.plan.is_empty():
		_make_door()
	if _door != null:
		_door.visible = cam.global_position.distance_to(_door.global_position) < FAR
	if _stand == null and sync.won and sync.book is Vector3i:
		_make_stand()
	if _stand != null:
		_stand.visible = cam.global_position.distance_to(_stand.global_position) < FAR * 1.5


func _make_door() -> void:
	_door = Node3D.new()
	add_child(_door)
	_door.global_position = sync.plan.door
	_turned = 1.0 if sync.open else 0.0
	# What is behind it: the dark, and the first steps down.
	_part(_door, [PetShape.box(Vector3(2.7, 3.05, 0.02), Vector3(0, 1.52, -0.02), Color(0.015, 0.015, 0.025)),
		PetShape.box(Vector3(2.5, 0.12, 0.05), Vector3(0, 0.06, -0.04), Color(0.2, 0.2, 0.22)),
		PetShape.box(Vector3(2.2, 0.1, 0.03), Vector3(0, 0.24, -0.035), Color(0.13, 0.13, 0.15)),
		PetShape.box(Vector3(1.9, 0.08, 0.03), Vector3(0, 0.4, -0.035), Color(0.08, 0.08, 0.1))])
	var frame: Array = [PetShape.box(Vector3(3.0, 0.2, 0.24), Vector3(0, 3.12, -0.1), EDGE)]
	for side: float in [-1.0, 1.0]:
		frame.append(PetShape.box(Vector3(0.2, 3.2, 0.24), Vector3(side * 1.42, 1.6, -0.1), EDGE))
		frame.append(PetShape.box(Vector3(0.34, 0.2, 0.32), Vector3(side * 1.42, 0.1, -0.1), EDGE))
	_part(_door, frame)
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		_door.add_child(hinge)
		hinge.position = Vector3(side * 1.31, 0, -0.14)
		_leaves.append(hinge)
		var mid := -side * LEAF.x * 0.5
		var parts: Array = [PetShape.box(Vector3(LEAF.x, LEAF.y, 0.1), Vector3(mid, LEAF.y * 0.5, 0), IRON)]
		for y: float in [0.35, 1.5, 2.65]:
			parts.append(PetShape.box(Vector3(LEAF.x, 0.16, 0.05), Vector3(mid, y, -0.07), EDGE))
			for k in 4:
				parts.append(PetShape.box(Vector3(0.07, 0.07, 0.05), Vector3(-side * (0.16 + k * 0.32), y, -0.1), RUST))
		parts.append(PetShape.box(Vector3(0.08, 0.5, 0.08), Vector3(-side * (LEAF.x - 0.16), 1.95, -0.12), RUST))
		_part(hinge, parts)
	_ids = StorySync.LAMPS + sync.story.standing_sites()
	for i in _ids.size():
		var a := PI * (0.02 + 0.96 * i / maxf(_ids.size() - 1, 1.0))
		var at := ARCH + Vector3(-cos(a) * ARCH_FAR, sin(a) * ARCH_FAR, 0)
		_part(_door, [PetShape.box(Vector3(0.05, 0.05, 0.3), at + Vector3(0, 0.26, 0.02), EDGE), PetShape.box(Vector3(0.24, 0.05, 0.24), at + Vector3(0, 0.17, -0.1), EDGE),
			PetShape.box(Vector3(0.24, 0.05, 0.24), at + Vector3(0, -0.15, -0.1), EDGE)])
		var glass := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.17, 0.28, 0.17)
		glass.mesh = box
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.68, 0.3)
		glass.material_override = mat
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_door.add_child(glass)
		glass.position = at + Vector3(0, 0.01, -0.1)
		_lanterns.append(mat)
		_now.append(1.0 if sync.story.lit.has(_ids[i]) else 0.0)
	_light = _lamp(_door, Vector3(0, 3.0, -1.6), 9.0)
	_within = _lamp(_door, Vector3(0, 1.0, -0.5), 4.0)


func _make_stand() -> void:
	_stand = Node3D.new()
	add_child(_stand)
	_stand.global_position = Vector3(sync.book) + Vector3(0.5, 0, 0.5)
	var tilt := Vector3(-0.42, 0, 0)  # (to whoever comes up the stair, from the north)
	_part(_stand, [PetShape.box(Vector3(0.62, 0.1, 0.5), Vector3(0, 0.05, 0), WOOD), PetShape.box(Vector3(0.16, 0.85, 0.16), Vector3(0, 0.5, 0), WOOD),
		PetShape.box(Vector3(0.86, 0.06, 0.62), Vector3(0, 0.97, 0), WOOD, tilt), PetShape.box(Vector3(0.74, 0.04, 0.5), Vector3(0, 1.02, 0), Color(0.45, 0.13, 0.12), tilt),
		PetShape.box(Vector3(0.33, 0.06, 0.45), Vector3(-0.172, 1.05, 0), PAGE, tilt), PetShape.box(Vector3(0.33, 0.06, 0.45), Vector3(0.172, 1.05, 0), PAGE, tilt),
		PetShape.box(Vector3(0.03, 0.075, 0.5), Vector3(0.03, 1.055, -0.02), Color(0.8, 0.12, 0.12), tilt)])


func _part(to: Node3D, boxes: Array) -> void:
	var m := MeshInstance3D.new()
	m.mesh = PetShape.mesh(boxes)
	m.material_override = PetAnimator._material()
	to.add_child(m)


static func _lamp(to: Node3D, at: Vector3, far: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = HeartView.FLAME
	l.omni_range = far
	l.light_energy = 0.0
	to.add_child(l)
	l.position = at
	return l
