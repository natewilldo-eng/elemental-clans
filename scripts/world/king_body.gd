class_name KingBody
extends Node3D
## S14-3: the Hollow King as you see him: a giant of a man in black armour, a crown of iron thorns, a great shield and a mace of stone. The
## more light has got at him, the more his armour glows in its cracks; at the end it bursts, and a small thin man runs from it.
## show_act() says what he does (HollowKing.ACTS). Feet at the origin, facing -Z. Also his stone guards (guard()) and mirrors (mirror()).

const TALL := Vector3(1.55, 1.56, 1.55)
const SMALL := Vector3(0.86, 0.88, 0.86)
const LOOK := {"skin": Color(0.8, 0.74, 0.68), "hair": Color(0.62, 0.6, 0.57), "tunic": Color(0.46, 0.42, 0.38), "trousers": Color(0.34, 0.32, 0.31),
	"boots": Color(0.24, 0.2, 0.17), "eyes": Color(0.5, 0.56, 0.6), "figure": "man", "style": "short", "outfit": "shirt", "beard": "short"}
const PLATE := Color(0.25, 0.26, 0.32)
const EDGE := Color(0.56, 0.46, 0.28)
const CLOAK := Color(0.5, 0.1, 0.13)
const STONE := Color(0.47, 0.47, 0.5)
const IRON := Color(0.33, 0.34, 0.38)
const GLOW := Color(1.0, 0.78, 0.4)

var figure := PersonFigure.new()
var act := "sit"
var act_t := 0.0
var walking := false
## 0 none, 1 on his shield, 2 past it.
var lit := 0

var _armour: Array[Node3D] = []
var _cracks := StandardMaterial3D.new()
var _mace := Node3D.new()
var _shield := Node3D.new()
var _small := 0.0
var _arm := 0.5
var _guard := 1.0
var _bend := 0.0
var _tilt := 0.25
var _flung := -1.0


func _init() -> void:
	process_priority = 1  # (after the figure has moved its limbs)
	add_child(figure)
	figure.scale = TALL
	figure.build(LOOK)
	_cracks.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cracks.albedo_color = PLATE
	_wear(figure._upper, _breast())
	_wear(figure._upper, _cloak())
	_wear(figure._head, _helm())
	for side: float in [-1.0, 1.0]:
		_wear(figure._upper, _shoulder(side))
		_wear(figure._elbows[0 if side < 0.0 else 1], [
			SoftShape.shape(Vector3(0.15, 0.24, 0.16), Vector3(0, -0.13, 0), PLATE, Vector3.ZERO, SoftShape.CUSHION, 0.95, 0.8),
			SoftShape.shape(Vector3(0.17, 0.035, 0.18), Vector3(0, -0.02, 0), EDGE, Vector3.ZERO, SoftShape.DISC)])
		_wear(figure._knees[0 if side < 0.0 else 1], [
			SoftShape.shape(Vector3(0.18, 0.32, 0.2), Vector3(0, -0.17, -0.01), PLATE, Vector3.ZERO, SoftShape.CUSHION, 0.95, 0.85),
			SoftShape.shape(Vector3(0.15, 0.13, 0.1), Vector3(0, 0.0, -0.08), EDGE, Vector3.ZERO, SoftShape.BALL)])
	var veins := MeshInstance3D.new()
	veins.mesh = SoftShape.mesh(_veins())
	veins.material_override = _cracks
	var holder := Node3D.new()
	holder.add_child(veins)
	figure._upper.add_child(holder)
	_armour.append(holder)
	add_child(_mace)
	_mace.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.075, 1.5, 0.075), Vector3(0, 0.45, 0), Color(0.24, 0.17, 0.12), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.44, 0.5, 0.44), Vector3(0, 1.36, 0), STONE.darkened(0.25), Vector3.ZERO, SoftShape.BLOCK, 0.85, 0.85),
		SoftShape.shape(Vector3(0.5, 0.09, 0.5), Vector3(0, 1.2, 0), IRON, Vector3.ZERO, SoftShape.CUSHION),
		SoftShape.shape(Vector3(0.5, 0.09, 0.5), Vector3(0, 1.52, 0), IRON, Vector3.ZERO, SoftShape.CUSHION)]))
	add_child(_shield)
	_shield.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.98, 1.5, 0.1), Vector3(0, 0, 0), PLATE.lightened(0.05), Vector3.ZERO, Vector2(0.45, 0.5), 1.0, 0.45),
		SoftShape.shape(Vector3(1.04, 0.1, 0.13), Vector3(0, 0.6, 0), EDGE, Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.08, 1.36, 0.13), Vector3(0, 0, -0.01), EDGE, Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.34, 0.34, 0.16), Vector3(0, 0.16, -0.03), IRON, Vector3.ZERO, SoftShape.BALL)]))


func _wear(on: Node3D, shapes: Array) -> void:
	var holder := Node3D.new()
	holder.add_child(PersonFigure._part(shapes))
	on.add_child(holder)
	_armour.append(holder)


static func _breast() -> Array:
	return [
		SoftShape.shape(Vector3(0.62, 0.52, 0.42), Vector3(0, 1.17, 0), PLATE, Vector3.ZERO, Vector2(0.6, 0.8), 1.0, 0.8),
		SoftShape.shape(Vector3(0.09, 0.44, 0.08), Vector3(0, 1.18, -0.2), PLATE.lightened(0.12), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.54, 0.07, 0.4), Vector3(0, 0.93, 0), EDGE, Vector3.ZERO, Vector2(0.4, 0.8)),
		SoftShape.shape(Vector3(0.6, 0.26, 0.42), Vector3(0, 0.8, 0), PLATE.darkened(0.15), Vector3.ZERO, Vector2(0.35, 0.8), 0.86, 1.0),
		SoftShape.shape(Vector3(0.32, 0.14, 0.3), Vector3(0, 1.44, 0.01), PLATE.lightened(0.05), Vector3.ZERO, SoftShape.DISC, 0.9, 1.0)]


static func _shoulder(side: float) -> Array:
	return [
		SoftShape.shape(Vector3(0.32, 0.24, 0.36), Vector3(side * 0.33, 1.38, 0), PLATE.lightened(0.04), Vector3(0, 0, side * -0.35), Vector2(0.8, 0.9), 0.7, 1.0),
		SoftShape.shape(Vector3(0.34, 0.05, 0.38), Vector3(side * 0.355, 1.29, 0), EDGE, Vector3(0, 0, side * -0.35), SoftShape.DISC),
		SoftShape.shape(Vector3(0.07, 0.24, 0.07), Vector3(side * 0.37, 1.53, 0), IRON, Vector3(0, 0, side * -0.4), SoftShape.PILL, 0.15, 1.0)]


static func _cloak() -> Array:
	var out: Array = [SoftShape.shape(Vector3(0.78, 1.16, 0.07), Vector3(0, 0.8, 0.26), CLOAK, Vector3(-0.09, 0, 0), Vector2(0.35, 0.6), 0.72, 1.0)]
	for i in 5:  # torn at its hem
		out.append(SoftShape.shape(Vector3(0.12, 0.2 + 0.06 * (i % 2), 0.05), Vector3(-0.3 + i * 0.15, 0.2, 0.315), CLOAK.darkened(0.15 * (i % 2)), Vector3(-0.09, 0, 0), SoftShape.PILL, 1.0, 0.2))
	return out


static func _helm() -> Array:
	var out: Array = [
		SoftShape.shape(Vector3(0.43, 0.2, 0.44), Vector3(0, 0.15, 0.01), PLATE, Vector3.ZERO, Vector2(0.75, 1.0)),
		SoftShape.shape(Vector3(0.44, 0.34, 0.26), Vector3(0, -0.03, 0.12), PLATE, Vector3.ZERO, Vector2(0.6, 0.8)),
		SoftShape.shape(Vector3(0.045, 0.2, 0.05), Vector3(0, 0.02, -0.215), PLATE.lightened(0.1), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.45, 0.06, 0.46), Vector3(0, 0.15, 0.01), EDGE, Vector3.ZERO, SoftShape.DISC)]
	for side: float in [-1.0, 1.0]:
		out.append(SoftShape.shape(Vector3(0.07, 0.24, 0.17), Vector3(side * 0.18, -0.1, -0.09), PLATE, Vector3(0, 0, side * 0.1), SoftShape.CUSHION, 1.0, 0.6))
		out.append(SoftShape.shape(Vector3(0.12, 0.03, 0.04), Vector3(side * 0.078, 0.06, -0.19), Color(0.3, 0.28, 0.27), Vector3(0, 0, side * 0.4), SoftShape.PILL))  # brows
	return out + crown()


## Iron thorns in a ring, standing up from the brow.
static func crown() -> Array:
	var out: Array = []
	for i in 9:
		var a := TAU * i / 9.0 + PI
		var high := 0.27 if i == 0 else 0.2 if i % 2 == 0 else 0.13
		var at := Vector3(sin(a) * 0.205, 0.17 + high * 0.5, cos(a) * 0.205 + 0.01)
		out.append(SoftShape.shape(Vector3(0.06, high, 0.045), at, EDGE.lightened(0.22), Vector3(cos(a) * 0.2, 0, -sin(a) * 0.2), SoftShape.PILL, 0.1, 1.0))
	return out


static func _veins() -> Array:
	var out: Array = []
	for v: Array in [[-0.16, 1.24, 0.24, 0.5], [-0.09, 1.13, 0.2, -0.6], [0.13, 1.2, 0.26, -0.35], [0.19, 1.07, 0.16, 0.7], [0.04, 1.03, 0.2, 0.25], [-0.2, 1.05, 0.13, 0.2]]:
		for back: float in [-1.0, 1.0]:
			out.append(SoftShape.shape(Vector3(0.022, v[2], 0.035), Vector3(v[0], v[1], back * (0.205 - absf(v[0]) * 0.16)), Color.WHITE, Vector3(0, 0, v[3]), SoftShape.PILL))
	return out


## How whole his armour is (0 to 1): light shines out of its cracks.
func show_armour(left: float, time: float) -> void:
	var broken := clampf((1.0 - left) * 1.15, 0.0, 1.0)
	_cracks.albedo_color = PLATE.lerp(GLOW, clampf(broken * (0.9 + 0.1 * sin(time * 9.0)) + (0.35 if lit == 2 else 0.0), 0.0, 1.0))


func show_act(p_act: String, t: float, p_walking: bool, p_lit: int) -> void:
	act = p_act
	act_t = t
	walking = p_walking
	lit = p_lit


func _process(delta: float) -> void:
	var sits := act == "sit" or act == "rise" and act_t < HollowKing.RISE * 0.42
	figure.sitting = sits
	figure.walking = walking
	figure.pace = 1.7 if act == "flee" else 0.62
	var bare := act == "flee" or act == "fall" and act_t > HollowKing.FALL * 0.45
	if bare and _flung < 0.0:
		_flung = 0.0
	if _flung >= 0.0:
		_fling(delta)
	_small = move_toward(_small, 1.0 if bare else 0.0, delta * 2.4)
	figure.scale = TALL.lerp(SMALL, smoothstep(0.0, 1.0, _small))
	var arm := 0.75
	var bend := 0.0
	var tilt := 0.25  # the mace: over his shoulder; less than nothing: down before him
	var before := 1.0  # how far the shield is held before him
	match act:
		"raise":
			arm = lerpf(0.75, 2.9, smoothstep(0.0, 0.7, act_t / HollowKing.RAISE))
			bend = -0.14
			tilt = 0.9
		"stuck":
			arm = 0.95 + (sin(act_t * 17.0) * 0.07 if act_t > 0.6 else 0.0)
			bend = 0.42
			tilt = -1.95
			before = 0.0
		"reel":
			arm = 1.9 + sin(act_t * 9.0) * 0.3
			bend = -0.32
			before = 0.0
		"stamp":
			arm = 2.6 if act_t < HollowKing.WAVE_FROM else 0.9
			bend = -0.16 if act_t < HollowKing.WAVE_FROM else 0.3
			before = 0.3
			tilt = 0.6 if act_t < HollowKing.WAVE_FROM else -1.9
		"fall":
			arm = 0.4
			bend = 0.25 + sin(act_t * 21.0) * 0.05
			before = 0.0
		"laugh":
			arm = 2.5
			bend = -0.2 + sin(act_t * 13.0) * 0.05
			before = 0.2
		"sit", "rise":
			arm = 0.55
			before = 0.35
	var soon := 1.0 - exp(-delta * (26.0 if act in ["stuck", "stamp"] else 9.0))
	_arm = lerpf(_arm, arm, soon)
	_bend = lerpf(_bend, bend, soon)
	_tilt = lerpf(_tilt, tilt, soon)
	_guard = lerpf(_guard, before, 1.0 - exp(-delta * 7.0))
	figure.rotation.x = -_bend
	figure.position.y = 0.0 if not sits else -0.12
	if not bare:
		var arms := figure._arms
		arms[1].rotation.x = _arm
		arms[1].rotation.z = 0.0
		figure._elbows[1].rotation.x = 0.08
		arms[0].rotation.x = lerpf(0.25, 1.1, _guard)
		arms[0].rotation.z = lerpf(-0.45, 0.25, _guard)
		figure._elbows[0].rotation.x = lerpf(0.2, 0.7, _guard)
		var hand := to_local(figure._elbows[1].to_global(Vector3(0, -0.6 - PersonFigure.ELBOW, 0)))
		_mace.position = hand
		_mace.scale = Vector3.ONE * 1.15
		_shield.scale = Vector3.ONE * 1.15
		_mace.rotation = Vector3(_tilt, 0, 0)
		_shield.position = Vector3(lerpf(-1.08, -0.2, _guard), lerpf(1.05, 1.4, _guard), lerpf(-0.1, -0.95, _guard))
		_shield.rotation = Vector3(0, lerpf(1.2, 0.0, _guard), lerpf(0.15, 0.0, _guard))


## His armour flies off him in all directions, and lies about.
func _fling(delta: float) -> void:
	if _flung == 0.0:
		for i in _armour.size():
			_armour[i].reparent(get_parent())
			var a := i * 2.4
			_armour[i].set_meta("v", Vector3(sin(a) * 3.2, 3.0 + (i % 3), cos(a) * 3.2))
		for n: Node3D in [_mace, _shield]:
			n.reparent(get_parent())
			n.set_meta("v", Vector3(1.6 if n == _mace else -1.8, 2.2, -1.0))
			_armour.append(n)
	_flung += delta
	for i in _armour.size():
		var n := _armour[i]
		if not is_instance_valid(n) or not n.visible:
			continue
		var v: Vector3 = n.get_meta("v")
		n.position += v * delta
		n.rotation += Vector3(3.0 + i, 0, 2.0 - i * 0.7) * delta * (1.0 if _flung < 0.9 else 0.0)
		n.set_meta("v", v + Vector3(0, -11.0 * delta, 0))
		if _flung > 1.6:
			n.visible = false  # (what is left of it is dust)


## What has come off him goes with him.
func let_go() -> void:
	for n in _armour:
		if is_instance_valid(n) and not is_ancestor_of(n):
			n.queue_free()
	queue_free()


# --- His guards and the mirrors -------------------------------------------------------------------

## A guard of stone: {root, figure, eyes: the material that glows while it is awake}.
static func guard() -> Dictionary:
	var f := PersonFigure.new()
	f.build({"skin": STONE, "hair": STONE.darkened(0.2), "tunic": STONE.darkened(0.1), "trousers": STONE.darkened(0.2), "boots": STONE.darkened(0.3),
		"eyes": STONE.darkened(0.3), "figure": "man", "style": "short", "outfit": "shirt"})
	f.scale = Vector3(1.12, 1.1, 1.12)
	f.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.56, 0.5, 0.38), Vector3(0, 1.16, 0), STONE.lightened(0.05), Vector3.ZERO, SoftShape.CUSHION, 1.0, 0.85),
		SoftShape.shape(Vector3(0.5, 0.3, 0.36), Vector3(0, 0.82, 0), STONE.darkened(0.12), Vector3.ZERO, SoftShape.BLOCK, 0.9, 1.0),
		SoftShape.shape(Vector3(0.74, 0.15, 0.36), Vector3(0, 1.38, 0), STONE.darkened(0.05), Vector3.ZERO, SoftShape.CUSHION)]))
	f._head.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.46, 0.5, 0.47), Vector3(0, 0.0, 0.0), STONE, Vector3.ZERO, Vector2(0.7, 0.8), 0.9, 1.0),
		SoftShape.shape(Vector3(0.07, 0.18, 0.5), Vector3(0, 0.27, 0.02), STONE.darkened(0.15), Vector3.ZERO, SoftShape.CUSHION),
		SoftShape.shape(Vector3(0.36, 0.075, 0.06), Vector3(0, 0.03, -0.215), Color(0.08, 0.08, 0.09), Vector3.ZERO, SoftShape.PILL)]))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.08, 0.08, 0.09)
	var eyes := MeshInstance3D.new()
	eyes.mesh = SoftShape.mesh([SoftShape.shape(Vector3(0.07, 0.045, 0.03), Vector3(-0.08, 0.03, -0.24), Color.WHITE), SoftShape.shape(Vector3(0.07, 0.045, 0.03), Vector3(0.08, 0.03, -0.24), Color.WHITE)])
	eyes.material_override = glow
	f._head.add_child(eyes)
	return {"root": f, "eyes": glow}


## A great round mirror in a brass ring on a stand: {root, dish: what turns (its glass to -Z), glass: material}.
static func mirror() -> Dictionary:
	var root := Node3D.new()
	var brass := Color(0.72, 0.53, 0.24)
	root.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.85, 0.14, 0.85), Vector3(0, 0.07, 0), STONE.darkened(0.2), Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.12, 1.9, 0.12), Vector3(0, 1.0, 0), brass.darkened(0.2), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.24, 0.12, 0.24), Vector3(0, 1.93, 0), brass, Vector3.ZERO, SoftShape.BALL)]))
	var dish := Node3D.new()
	dish.position.y = HollowKing.MIRROR_UP
	root.add_child(dish)
	dish.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(1.5, 0.12, 1.5), Vector3(0, 0, 0.03), brass, Vector3(PI / 2.0, 0, 0), SoftShape.DISC),
		SoftShape.shape(Vector3(0.2, 0.2, 0.12), Vector3(0, 0.78, 0.03), brass.lightened(0.15), Vector3.ZERO, SoftShape.BALL),
		SoftShape.shape(Vector3(0.12, 0.24, 0.12), Vector3(0, -0.8, 0.03), brass, Vector3.ZERO, SoftShape.PILL)]))
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var m := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.66
	disc.bottom_radius = 0.66
	disc.height = 0.02
	disc.radial_segments = 28
	disc.material = glass
	m.mesh = disc
	m.rotation.x = PI / 2.0
	m.position.z = -0.045
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dish.add_child(m)
	return {"root": root, "dish": dish, "glass": glass}
