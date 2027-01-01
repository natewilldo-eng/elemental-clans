class_name ThiefBody
extends Node3D
## S14-1: the Bell Thief as you see him: a person (PersonFigure), small, quick and pleased with himself, in a patched coat of all colours, a
## black mask and a cap with a magpie's feather, his sack over his shoulder: the more bells in it, the fuller. Feet at the origin, facing -Z.
## And his magpies (bird()). Only looks.

const LOOK := {"skin": Color(0.86, 0.68, 0.54), "hair": Color(0.55, 0.27, 0.12), "tunic": Color(0.42, 0.24, 0.42), "trousers": Color(0.2, 0.22, 0.3),
	"boots": Color(0.16, 0.12, 0.1), "eyes": Color(0.35, 0.6, 0.3), "figure": "man", "style": "short", "outfit": "shirt"}
const COAT := Color(0.42, 0.24, 0.42)
const PATCHES: Array[Color] = [Color(0.78, 0.55, 0.2), Color(0.28, 0.46, 0.44), Color(0.66, 0.26, 0.22), Color(0.34, 0.38, 0.6)]
const SACK := Color(0.6, 0.5, 0.36)
const BRASS := Color(0.86, 0.66, 0.27)

var figure := PersonFigure.new()
var reaching := false
var _sack: MeshInstance3D
var _full := 0.0


func _init() -> void:
	process_priority = 1  # (after the figure has moved its limbs)
	add_child(figure)
	figure.scale = Vector3(0.96, 1.02, 0.96)
	figure.build(LOOK)
	figure._upper.add_child(PersonFigure._part(_coat()))
	figure._head.add_child(PersonFigure._part(_cap()))
	_sack = PersonFigure._part([
		SoftShape.shape(Vector3(0.5, 0.56, 0.44), Vector3(0, -0.22, 0.12), SACK, Vector3.ZERO, Vector2(0.8, 1.0), 0.6, 1.0),
		SoftShape.shape(Vector3(0.14, 0.1, 0.14), Vector3(0, 0.1, 0.06), SACK.darkened(0.12), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.15, 0.035, 0.15), Vector3(0, 0.055, 0.06), PATCHES[2], Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.16, 0.15, 0.03), Vector3(0.05, -0.24, 0.33), PATCHES[1], Vector3(-0.1, 0, 0.2), SoftShape.BLOCK)])
	_sack.position = Vector3(0.05, 1.28, 0.2)
	figure._upper.add_child(_sack)


static func _coat() -> Array:
	var out: Array = [
		SoftShape.shape(Vector3(0.62, 0.5, 0.46), Vector3(0, 0.76, 0.03), COAT, Vector3.ZERO, Vector2(0.4, 0.85), 0.62, 1.0),
		SoftShape.shape(Vector3(0.44, 0.5, 0.29), Vector3(0, 1.14, 0.004), COAT, Vector3.ZERO, Vector2(0.6, 0.8), 1.0, 0.86),
		SoftShape.shape(Vector3(0.45, 0.055, 0.32), Vector3(0, 0.96, 0), Color(0.3, 0.2, 0.12), Vector3.ZERO, Vector2(0.5, 0.8)),
		SoftShape.shape(Vector3(0.07, 0.06, 0.03), Vector3(0, 0.96, -0.165), BRASS, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.3, 0.1, 0.27), Vector3(0, 1.4, 0), PATCHES[2], Vector3.ZERO, SoftShape.PILL),  # a kerchief
		SoftShape.shape(Vector3(0.13, 0.17, 0.035), Vector3(0.03, 1.31, -0.155), PATCHES[2], Vector3(0.1, 0, 0.3), SoftShape.PILL, 1.0, 0.3)]
	var at: Array[Vector3] = [Vector3(-0.17, 0.72, -0.215), Vector3(0.2, 0.64, -0.21), Vector3(0.13, 1.16, -0.145), Vector3(-0.12, 0.66, 0.245)]
	for i in 4:
		out.append(SoftShape.shape(Vector3(0.14, 0.14, 0.03), at[i], PATCHES[i], Vector3(0.12 if i != 2 else 0.0, 0, 0.25 * (i - 1.5)), SoftShape.BLOCK))
	return out


static func _cap() -> Array:
	var dark := Color(0.09, 0.08, 0.11)
	var out: Array = [
		SoftShape.shape(Vector3(0.44, 0.17, 0.44), Vector3(0.015, 0.165, 0.01), PATCHES[1].darkened(0.25), Vector3(-0.1, 0, -0.14), Vector2(0.8, 1.0)),
		SoftShape.shape(Vector3(0.3, 0.03, 0.2), Vector3(0, 0.115, -0.2), PATCHES[1].darkened(0.4), Vector3(0.16, 0, 0), SoftShape.DISC),
		SoftShape.shape(Vector3(0.05, 0.36, 0.02), Vector3(0.2, 0.32, 0.05), dark, Vector3(0.5, 0, -0.35), SoftShape.PILL, 0.4, 1.0),  # the feather
		SoftShape.shape(Vector3(0.04, 0.12, 0.026), Vector3(0.17, 0.22, 0.0), Color(0.95, 0.95, 0.97), Vector3(0.5, 0, -0.35), SoftShape.PILL)]
	for side: float in [-1.0, 1.0]:  # the mask: round the eyes, tied behind
		out.append(SoftShape.shape(Vector3(0.115, 0.028, 0.035), Vector3(side * 0.08, 0.05, -0.183), dark, Vector3(0, side * -0.25, side * 0.16), SoftShape.PILL))
		out.append(SoftShape.shape(Vector3(0.115, 0.03, 0.035), Vector3(side * 0.08, -0.052, -0.186), dark, Vector3(0, side * -0.25, side * -0.1), SoftShape.PILL))
		out.append(SoftShape.shape(Vector3(0.05, 0.11, 0.16), Vector3(side * 0.17, 0.0, -0.09), dark, Vector3(0, side * 0.2, 0), SoftShape.BLOCK))
		out.append(SoftShape.shape(Vector3(0.075, 0.02, 0.025), Vector3(side * 0.045, -0.115, -0.195), LOOK.hair, Vector3(0, 0, side * 0.45), SoftShape.PILL, 1.0, 0.4))  # a moustache that turns up
	out.append(SoftShape.shape(Vector3(0.04, 0.1, 0.035), Vector3(0, 0.0, -0.195), dark, Vector3.ZERO, SoftShape.BLOCK))
	return out


## What he does (BellChase.act), how far on it is, whether he runs, and how many bells are in his sack.
func show_act(act: String, t: float, running: bool, bells: int, delta: float) -> void:
	figure.walking = running or act == "leap"
	figure.pace = 1.7
	figure.arms_up = act == "leap" and t > 0.15 and t < 0.85
	_full = lerpf(_full, bells / 4.0, 1.0 - exp(-delta * 6.0))
	_sack.scale = Vector3.ONE * (0.55 + _full * 0.75)
	_sack.rotation.z = sin(Time.get_ticks_msec() * 0.012) * (0.14 if running else 0.03)
	figure.rotation.x = -0.28 if act in ["dash", "flee", "run"] else 0.35 if act == "caught" else 0.0
	figure.rotation.z = sin(t * 30.0) * 0.12 if act == "caught" else 0.0
	figure.position.y = -0.18 if act == "caught" else 0.0



## He reaches up to the bell he is unhooking.
func _process(_delta: float) -> void:
	if reaching and figure._arms.size() > 1:
		var pull := sin(Time.get_ticks_msec() * 0.02) * 0.12
		figure._arms[0].rotation.x = 2.5 + pull
		figure._arms[1].rotation.x = 2.5 - pull


## A magpie: {root, wings: [left, right]}. Faces -Z.
static func bird() -> Dictionary:
	var dark := Color(0.07, 0.08, 0.12)
	var white := Color(0.94, 0.95, 0.97)
	var blue := Color(0.1, 0.24, 0.42)
	var root := Node3D.new()
	root.add_child(PersonFigure._part([
		SoftShape.shape(Vector3(0.2, 0.19, 0.38), Vector3(0, 0, 0), dark),
		SoftShape.shape(Vector3(0.19, 0.15, 0.24), Vector3(0, -0.035, -0.02), white),
		SoftShape.shape(Vector3(0.15, 0.15, 0.16), Vector3(0, 0.07, -0.21), dark),
		SoftShape.shape(Vector3(0.04, 0.04, 0.13), Vector3(0, 0.06, -0.33), Color(0.2, 0.2, 0.22), Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.09, 0.025, 0.46), Vector3(0, 0.02, 0.38), blue, Vector3(0.12, 0, 0), SoftShape.DISC),
		SoftShape.shape(Vector3.ONE * 0.03, Vector3(0.062, 0.095, -0.25), Color(1.0, 0.75, 0.25)),
		SoftShape.shape(Vector3.ONE * 0.03, Vector3(-0.062, 0.095, -0.25), Color(1.0, 0.75, 0.25))]))
	var wings: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var w := Node3D.new()
		w.position = Vector3(side * 0.07, 0.05, 0)
		w.add_child(PersonFigure._part([
			SoftShape.shape(Vector3(0.3, 0.03, 0.22), Vector3(side * 0.15, 0, 0), blue, Vector3.ZERO, SoftShape.DISC),
			SoftShape.shape(Vector3(0.28, 0.026, 0.17), Vector3(side * 0.37, 0, 0.03), white, Vector3(0, side * -0.2, 0), SoftShape.DISC),
			SoftShape.shape(Vector3(0.12, 0.024, 0.16), Vector3(side * 0.5, 0, 0.06), dark, Vector3(0, side * -0.3, 0), SoftShape.DISC)]))
		root.add_child(w)
		wings.append(w)
	return {"root": root, "wings": wings}


## A brass bell of about 40 cm, its top at the origin.
static func bell() -> MeshInstance3D:
	return PersonFigure._part([
		SoftShape.shape(Vector3(0.05, 0.08, 0.05), Vector3(0, -0.03, 0), BRASS.darkened(0.3)),
		SoftShape.shape(Vector3(0.27, 0.27, 0.27), Vector3(0, -0.19, 0), BRASS, Vector3.ZERO, Vector2(0.6, 1.0), 0.6, 1.0),
		SoftShape.shape(Vector3(0.36, 0.07, 0.36), Vector3(0, -0.315, 0), BRASS.lightened(0.12), Vector3.ZERO, SoftShape.DISC, 0.8, 1.0),
		SoftShape.shape(Vector3(0.29, 0.025, 0.29), Vector3(0, -0.25, 0), BRASS.darkened(0.25), Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.075, 0.09, 0.075), Vector3(0, -0.365, 0), BRASS.darkened(0.45))])


## The arm a bell hangs from: out from a wall behind it (+Z), its end over the origin.
static func bracket() -> MeshInstance3D:
	var iron := Color(0.24, 0.24, 0.27)
	return PersonFigure._part([
		SoftShape.shape(Vector3(0.045, 0.045, 0.42), Vector3(0, 0.03, 0.17), iron, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.09, 0.28, 0.035), Vector3(0, -0.03, 0.365), iron, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.035, 0.035, 0.27), Vector3(0, -0.06, 0.26), iron, Vector3(-0.75, 0, 0), SoftShape.BLOCK)])
