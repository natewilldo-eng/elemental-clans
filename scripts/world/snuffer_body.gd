class_name SnufferBody
extends Node3D
## S13-2: the Snuffer as you see him: a person (PersonFigure), but taller and leaner than anyone, in a long black coat with an iron collar
## and a wide hat; the lanterns he has put out hang from his belt, and he carries the iron pole with the cap that puts out lamps. show_act()
## says what he does (Snuffer.ACTS). Its feet are at its origin and it faces -Z. Only looks.

const TALL := Vector3(1.16, 1.36, 1.16)
const LOOK := {"skin": Color(0.74, 0.68, 0.62), "hair": Color(0.1, 0.1, 0.12), "tunic": Color(0.1, 0.1, 0.13), "trousers": Color(0.09, 0.09, 0.11),
	"boots": Color(0.06, 0.06, 0.07), "eyes": Color(0.62, 0.72, 0.8), "figure": "man", "style": "short", "outfit": "shirt"}
const COAT := Color(0.085, 0.085, 0.11)
const LINING := Color(0.3, 0.07, 0.08)
const IRON := Color(0.3, 0.31, 0.34)
## The pole: how much of it is above the hand, and below.
const ABOVE := 1.5
const BELOW := 1.45
const HAND := Vector3(0.44, 1.46, -0.3)
## What each act makes of the pole: how far it leans forward and to the side (radians).
const UPRIGHT := Vector3(-0.06, 0, 0)

var figure := PersonFigure.new()
var act := "walk"
var act_t := 0.0
var walking := false
## He holds his free hand before his eyes.
var shields := false

var _pole := Node3D.new()
var _pieces: Array[Node3D] = []
var _glass: StandardMaterial3D
var _turn := UPRIGHT
var _arm := 0.0
var _low := 0.0
var _broken := 0.0
var _mat := StandardMaterial3D.new()


func _init() -> void:
	process_priority = 1  # (after the figure has moved its limbs)
	add_child(figure)
	figure.scale = TALL
	figure.build(LOOK)
	figure._upper.add_child(PersonFigure._part(_coat()))
	figure._head.add_child(PersonFigure._part(_hat()))
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.metallic = 0.45
	_mat.roughness = 0.45
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.2, 0.22, 0.25)
	_glass.emission = Color(1.0, 0.66, 0.28)
	_glass.emission_enabled = true
	_glass.emission_energy_multiplier = 0.0
	for i in 5:
		var a := [0.75, 1.75, -0.7, -1.7, 2.7][i] as float
		_lantern(Vector3(sin(a) * 0.31, 0.77 - 0.05 * (i % 2), -cos(a) * 0.24))
	add_child(_pole)
	_pole.position = HAND
	_make_pole()


static func _coat() -> Array:
	var s := func(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
		return SoftShape.shape(size, at, color, turn, kind, top, bottom)
	var out: Array = [
		s.call(Vector3(0.84, 0.94, 0.7), Vector3(0, 0.55, 0.05), COAT, Vector3.ZERO, Vector2(0.3, 0.85), 0.52, 1.0),  # its skirts, nearly to the ground
		s.call(Vector3(0.5, 0.62, 0.31), Vector3(0, 1.12, 0.005), COAT, Vector3.ZERO, Vector2(0.6, 0.8), 1.0, 0.86),
		s.call(Vector3(0.66, 0.17, 0.36), Vector3(0, 1.355, 0.01), COAT.lightened(0.04), Vector3.ZERO, Vector2(0.7, 0.8)),  # a short cape on the shoulders
		s.call(Vector3(0.84, 0.3, 0.44), Vector3(0, 1.235, 0.03), COAT.lightened(0.03), Vector3.ZERO, Vector2(0.3, 0.8), 0.74, 1.0),
		s.call(Vector3(0.46, 0.05, 0.33), Vector3(0, 0.93, 0), Color(0.2, 0.15, 0.11), Vector3.ZERO, Vector2(0.5, 0.8)),  # belt
	]
	for side: float in [-1.0, 1.0]:  # where the coat falls open, red inside
		out.append(s.call(Vector3(0.035, 0.76, 0.05), Vector3(side * 0.07, 0.5, -0.265), LINING, Vector3(0.2, 0, side * 0.09), SoftShape.PILL))
	for i in 4:  # iron buttons
		out.append(s.call(Vector3.ONE * 0.034, Vector3(0, 0.98 + i * 0.05, -0.165), IRON.lightened(0.15)))
	# The collar: iron, high at the back, open in front.
	for i in 11:
		var a := lerpf(-2.1, 2.1, i / 10.0)
		var high := 0.06 + 0.24 * maxf(cos(a * 0.75), 0.0)
		out.append(s.call(Vector3(0.105, high, 0.028), Vector3(sin(a) * 0.235, 1.4 + high * 0.42, cos(a) * 0.215 + 0.02), IRON.darkened(0.2), Vector3(-0.12, a, 0), SoftShape.BLOCK))
	return out


## On the head: a wide flat hat, brows that come down hard, hollow cheeks.
static func _hat() -> Array:
	var out: Array = [
		SoftShape.shape(Vector3(0.74, 0.035, 0.74), Vector3(0, 0.125, 0.0), COAT.lightened(0.02), Vector3(-0.07, 0, 0), SoftShape.DISC),
		SoftShape.shape(Vector3(0.41, 0.24, 0.4), Vector3(0, 0.235, 0.01), COAT, Vector3(-0.07, 0, 0), Vector2(0.4, 1.0), 0.82, 1.0),
		SoftShape.shape(Vector3(0.425, 0.045, 0.415), Vector3(0, 0.155, 0.004), IRON, Vector3(-0.07, 0, 0), SoftShape.DISC)]
	for side: float in [-1.0, 1.0]:
		out.append(SoftShape.shape(Vector3(0.115, 0.026, 0.04), Vector3(side * 0.078, 0.052, -0.183), Color(0.07, 0.07, 0.08), Vector3(0, 0, side * 0.42), SoftShape.PILL))
		out.append(SoftShape.shape(Vector3(0.1, 0.03, 0.03), Vector3(side * 0.083, 0.022, -0.186), Color(0.5, 0.44, 0.42), Vector3(0, 0, side * 0.3), SoftShape.PILL))  # heavy lids
		out.append(SoftShape.shape(Vector3(0.028, 0.115, 0.03), Vector3(side * 0.05, -0.142, -0.182), Color(0.07, 0.07, 0.08), Vector3(0, 0, side * 0.42), SoftShape.PILL, 1.0, 0.4))  # a moustache that hangs down
		out.append(SoftShape.shape(Vector3(0.022, 0.07, 0.03), Vector3(side * 0.02, -0.106, -0.19), Color(0.07, 0.07, 0.08), Vector3(0, 0, side * 1.15), SoftShape.PILL))
	out.append(SoftShape.shape(Vector3(0.05, 0.13, 0.05), Vector3(0, -0.215, -0.15), Color(0.08, 0.08, 0.09), Vector3(0.25, 0, 0), SoftShape.PILL, 1.0, 0.35))  # a thin pointed beard
	return out


func _lantern(at: Vector3) -> void:
	var l := Node3D.new()
	figure._upper.add_child(l)
	l.position = at
	l.scale = Vector3.ONE / TALL * 1.15
	var frame := MeshInstance3D.new()
	frame.mesh = SoftShape.mesh([
		SoftShape.shape(Vector3(0.12, 0.022, 0.12), Vector3(0, -0.075, 0), IRON, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.12, 0.05, 0.12), Vector3(0, 0.085, 0), IRON, Vector3.ZERO, SoftShape.BLOCK, 0.4, 1.0),
		SoftShape.shape(Vector3(0.016, 0.07, 0.016), Vector3(0, 0.13, 0), IRON)])
	frame.material_override = _mat
	l.add_child(frame)
	var glass := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.085, 0.13, 0.085)
	b.material = _glass
	glass.mesh = b
	l.add_child(glass)


## In five pieces, which fly apart in the end.
func _make_pole() -> void:
	var long := (ABOVE + BELOW) / 5.0
	for i in 5:
		var piece := Node3D.new()
		_pole.add_child(piece)
		piece.position.y = -BELOW + long * (i + 0.5)
		var shapes: Array = [SoftShape.shape(Vector3(0.045, long + 0.02, 0.045), Vector3.ZERO, IRON.darkened(0.25), Vector3.ZERO, Vector2(0.3, 1.0))]
		if i in [1, 3]:
			shapes.append(SoftShape.shape(Vector3(0.075, 0.06, 0.075), Vector3(0, long * 0.4, 0), IRON.lightened(0.1), Vector3.ZERO, SoftShape.PILL))
		if i == 4:  # the cap: a bell on a hook, its mouth forward (down, once the pole is lowered)
			shapes.append(SoftShape.shape(Vector3(0.05, 0.2, 0.05), Vector3(0, long * 0.5, -0.07), IRON, Vector3(1.2, 0, 0), SoftShape.PILL))
			shapes.append(SoftShape.shape(Vector3(0.36, 0.34, 0.36), Vector3(0, long * 0.5, -0.27), IRON, Vector3(-PI / 2.0, 0, 0), Vector2(0.3, 1.0), 1.0, 0.25))
			shapes.append(SoftShape.shape(Vector3(0.39, 0.045, 0.39), Vector3(0, long * 0.5, -0.43), IRON.lightened(0.2), Vector3(PI / 2.0, 0, 0), SoftShape.DISC))
		var m := MeshInstance3D.new()
		m.mesh = SoftShape.mesh(shapes)
		m.material_override = _mat
		piece.add_child(m)
		_pieces.append(piece)


func show_act(p_act: String, t: float, p_walking: bool, p_shields: bool) -> void:
	act = p_act
	act_t = t
	walking = p_walking
	shields = p_shields


## What is left of the pole stays behind, in `to`.
func leave_pole(to: Node3D) -> void:
	for p in _pieces:
		p.reparent(to)
	_pieces.clear()


## The lanterns he has put out burn again: 0..1.
func light_lanterns(amount: float) -> void:
	_glass.emission_energy_multiplier = amount * 2.6
	_glass.albedo_color = Color(0.2, 0.22, 0.25).lerp(Color(1.0, 0.75, 0.4), amount)


## How his pole is held: [turn, how far the right arm is out (radians)].
static func hold_of(p_act: String, t: float) -> Array:
	match p_act:
		"raise":  # up and back, then slowly down over the flame
			var up := smoothstep(0.0, 0.35, t)
			var down := smoothstep(0.35, 0.95, t)
			return [Vector3(lerpf(-0.06, 0.25, up) + lerpf(0.0, -1.74, down), 0, 0), lerpf(1.0, 1.55, up)]
		"press":  # held off
			return [Vector3(-0.75 + sin(t * 23.0) * 0.02, 0, sin(t * 17.0) * 0.02), 1.5]
		"swing":
			var back := smoothstep(0.0, 0.7, t)
			var through := smoothstep(0.7, 1.0, t)
			return [Vector3(-1.35 * back, lerpf(0.0, -1.7, back) + 3.2 * through, 0), 1.45]
		"reel":
			return [Vector3(0.45, 0, -0.5), 0.7]
		"charge":  # levelled at whoever it is
			return [Vector3(-1.25 + sin(t * 40.0) * 0.05, 0, 0), 1.5]
		"slam":  # the same as "strike", but quicker, and he stays bent over it
			return hold_of("strike", clampf(t / Snuffer.SLAM_FALLS, 0.0, 1.0) * 0.95)
		"strike":  # high over his head, and down on the floor
			var high := smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(0.88, 0.94, t))
			return [Vector3(-0.06 + 0.3 * high, 0, 0), lerpf(1.0, 2.6, high)]
	return [UPRIGHT, 1.0]


func _process(delta: float) -> void:
	figure.walking = walking
	figure.pace = 1.25 if act in ["run", "charge"] else 0.95
	var hold := hold_of(act, act_t)
	var soon := 1.0 - exp(-delta * (22.0 if act in ["swing", "strike", "slam", "charge"] else 9.0))
	_turn = _turn.lerp(hold[0], soon)
	_arm = lerpf(_arm, hold[1], soon)
	var whole := act not in ["broken", "run"]
	_low = move_toward(_low, 1.0 if act == "broken" else 0.0, delta * 2.2)
	figure._eyes.scale.y = minf(figure._eyes.scale.y, 0.62)  # (narrow)
	_pole.rotation = _turn
	var arms := figure._arms
	if arms.size() > 1:
		if whole:
			arms[1].rotation.x = _arm
			arms[1].rotation.z = 0.0
			figure._elbows[1].rotation.x = 0.05
			_pole.position = to_local(figure._elbows[1].to_global(Vector3(0, -0.6 - PersonFigure.ELBOW, 0)))  # in his hand
		if shields or act in ["reel", "broken"]:
			arms[0].rotation.x = 2.25
			arms[0].rotation.z = 0.5
			figure._elbows[0].rotation.x = 0.75
	# On his knees.
	figure.position.y = -0.52 * _low
	if _low > 0.0:
		for i in 2:
			figure._legs[i].rotation.x = lerpf(figure._legs[i].rotation.x, 0.12, _low)
			figure._knees[i].rotation.x = lerpf(figure._knees[i].rotation.x, -1.65, _low)
	figure.rotation.x = -0.16 * _low if act == "broken" else 0.2 if act == "reel" else 0.0
	if not whole:
		_broken += delta
		for i in _pieces.size():
			var way := Vector3(sin(i * 2.4), 0.0, cos(i * 2.4))
			var floor_y := -HAND.y + 0.06
			var y := (-BELOW + (ABOVE + BELOW) / 5.0 * (i + 0.5)) + _broken * 2.2 - 6.0 * _broken * _broken
			_pieces[i].position = Vector3(way.x * minf(_broken, 0.9) * 1.9, maxf(y, floor_y), way.z * minf(_broken, 0.9) * 1.9)
			if y > floor_y:
				_pieces[i].rotation = Vector3(_broken * (4.0 + i), 0, _broken * (3.0 - i))
			else:
				_pieces[i].rotation = Vector3(PI / 2.0, i * 1.3, 0)
