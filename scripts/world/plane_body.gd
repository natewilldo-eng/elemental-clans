class_name PlaneBody
extends JeepBody
## S20-4: a letter plane as you see and hear it: two pairs of wings, two open seats and a shelf for pets behind them, made of bevelled boxes in
## code, as the jeep is. Until it is mended the propeller, half the upper wing and the canvas are missing, a bit less with every part put in.

const NOSE_Z := -2.15
const CANVAS := Color("#efe3c6")
const BRASS := Color("#c79a4b")
## The colour each of the six has of its own (PlaneSync.number), once it is mended.
static var COATS: Array[Color] = [Color("#b8452f"), Color("#2f6f9f"), Color("#d79a2b"), Color("#4f8a52"), Color("#7a5aa0"), Color("#d97b8f")]

var number := 0
var _propeller: Node3D
var _disc: MeshInstance3D
var _spinning := 0.0


func _ready() -> void:
	super()
	var shape := _box.get_child(0) as CollisionShape3D
	(shape.shape as BoxShape3D).size = Vector3(0.95, 1.15, 4.3)
	shape.position = Vector3(0, 0.95, 0.1)
	var wings := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(6.6, 0.14, 1.1)
	wings.shape = b
	wings.position = Vector3(0, 0.72, -0.95)
	_box.add_child(wings)
	_sound.unit_size = 8.0
	_sound.max_distance = 90.0


var _sails: Node3D


## S23-5: wind sails on the tips of the upper wing and at the tail, or none.
func set_sail(on: bool) -> void:
	if on == (_sails != null):
		return
	if not on:
		_sails.queue_free()
		_sails = null
		return
	var pale := Color("#cfe6ee")
	var blue := Color("#7fb4cf")
	var parts: Array = [PetShape.box(Vector3(0.05, 0.7, 0.8), Vector3(0, 2.05, 2.0), pale, Vector3(-0.35, 0, 0))]
	for side: float in [-1.0, 1.0]:
		parts.append(PetShape.box(Vector3(0.05, 0.85, 1.05), Vector3(side * 3.35, 2.35, -0.85), pale, Vector3(-0.3, 0, side * -0.2)))
		parts.append(PetShape.box(Vector3(0.06, 0.2, 1.08), Vector3(side * 3.35, 2.3, -0.85), blue, Vector3(-0.3, 0, side * -0.2)))
	_sails = _mesh(PetShape.mesh(parts), _paint(), true)
	add_child(_sails)


func show_mended(rules: JeepRules, parts: Dictionary, paint: String) -> void:
	if _shown_parts != null and _shown_parts == parts and _shown_paint == paint:
		return
	_shown_paint = paint
	_shown_parts = parts.duplicate()
	if _frame != null:
		_frame.free()
	wheels.clear()
	_frame = Node3D.new()
	add_child(_frame)
	var done := rules.is_mended(parts)
	var color := JeepPaints.color_of(paint, COATS[number % COATS.size()])
	_frame.add_child(_mesh(PetShape.mesh(_plane(rules, parts, done, color)), _paint(), true))
	for side: float in [-1.0, 1.0]:
		if not done and side > 0.0 and _share(rules, parts, "charcoal", 1) == 0:
			_frame.add_child(_mesh(PetShape.mesh([PetShape.box(Vector3(0.4, 0.34, 0.4), Vector3(0.75, 0.15, -0.9), Color("#8d8b85"), Vector3(0, 0.3, 0))]), _paint()))
			continue
		var w := Node3D.new()
		w.position = Vector3(side * 0.75, WHEEL, -0.9)
		w.add_child(_mesh(PetShape.mesh(_wheel()), _paint()))
		_frame.add_child(w)
		wheels.append(w)
	_propeller = Node3D.new()
	_propeller.position = Vector3(0, 1.12, NOSE_Z - 0.16)
	_frame.add_child(_propeller)
	_disc = null
	if done or _share(rules, parts, "iron_ingot", 1) > 0:
		_propeller.add_child(_mesh(PetShape.mesh([PetShape.box(Vector3(0.16, 1.9, 0.07), Vector3.ZERO, WOOD, Vector3(0, 0.25, 0)), PetShape.box(Vector3(0.26, 0.26, 0.2), Vector3(0, 0, -0.03), BRASS)]), _paint()))
		var round_disc := CylinderMesh.new()
		round_disc.top_radius = 0.95
		round_disc.bottom_radius = 0.95
		round_disc.height = 0.01
		var air := StandardMaterial3D.new()
		air.albedo_color = Color(0.95, 0.92, 0.85, 0.16)
		air.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		air.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_disc = _mesh(round_disc, air)
		_disc.rotation.x = PI / 2.0
		_disc.visible = false
		_propeller.add_child(_disc)
	_lamps = null


static func _plane(rules: JeepRules, parts: Dictionary, done: bool, color: Color) -> Array:
	var paint := color if done else color.lerp(Color("#7b6a4d"), 0.55)
	var canvas := CANVAS if done else CANVAS.lerp(Color("#8d7f62"), 0.45)
	var trim := paint.darkened(0.2)
	var out := [
		PetShape.box(Vector3(0.86, 0.86, 1.1), Vector3(0, 1.1, -1.55), BRASS.darkened(0.25)),                 # engine
		PetShape.box(Vector3(0.7, 0.7, 0.2), Vector3(0, 1.1, NOSE_Z), DARK),
		PetShape.box(Vector3(0.94, 0.3, 3.0), Vector3(0, 0.72, 0.1), paint),                                  # hull: floor, sides
		PetShape.box(Vector3(0.12, 0.62, 2.7), Vector3(-0.42, 1.05, 0.0), paint),
		PetShape.box(Vector3(0.12, 0.62, 2.7), Vector3(0.42, 1.05, 0.0), paint),
		PetShape.box(Vector3(0.88, 0.2, 0.5), Vector3(0, 1.38, -0.95), paint),                                # in front of the pilot
		PetShape.box(Vector3(0.7, 0.44, 1.2), Vector3(0, 0.92, 1.9), paint, Vector3(0.1, 0, 0)),              # tail
		PetShape.box(Vector3(0.44, 0.3, 0.7), Vector3(0, 1.05, 2.6), paint),
		PetShape.box(Vector3(2.3, 0.08, 0.72), Vector3(0, 1.2, 2.6), canvas),                                 # tail wings
		PetShape.box(Vector3(0.09, 0.95, 0.72), Vector3(0, 1.65, 2.7), trim),
		PetShape.box(Vector3(0.09, 0.34, 0.12), Vector3(0, 0.45, 2.5), DARK, Vector3(0.4, 0, 0)),             # skid
		PetShape.box(Vector3(0.62, 0.12, 0.5), Vector3(0, 0.92, -0.3), WOOD),                                 # seats
		PetShape.box(Vector3(0.62, 0.5, 0.1), Vector3(0, 1.2, 0.0), WOOD),
		PetShape.box(Vector3(0.62, 0.12, 0.5), Vector3(0, 0.92, 0.66), WOOD),
		PetShape.box(Vector3(0.62, 0.5, 0.1), Vector3(0, 1.2, 0.98), WOOD),
		PetShape.box(Vector3(0.76, 0.1, 0.62), Vector3(0, 0.98, 1.45), WOOD.darkened(0.12)),                  # where pets ride
		PetShape.box(Vector3(6.6, 0.1, 1.1), Vector3(0, 0.72, -0.95), canvas),                                # lower wings
		PetShape.box(Vector3(1.7, 0.07, 0.07), Vector3(0, 0.4, -0.9), DARK)]                                  # axle
	for side: float in [-1.0, 1.0]:
		out.append(PetShape.box(Vector3(0.08, 0.5, 0.08), Vector3(side * 0.55, 0.58, -0.9), DARK, Vector3(0, 0, side * 0.5)))
		out.append(PetShape.box(Vector3(0.7, 0.12, 1.12), Vector3(side * 2.95, 0.72, -0.95), trim))
	# The upper wings: the left one is there from the start, the right one comes with the planks.
	var right_half := done or _share(rules, parts, "planks", 1) > 0
	for side: float in [-1.0, 1.0]:
		if side > 0.0 and not right_half:
			out.append(PetShape.box(Vector3(1.5, 0.08, 0.5), Vector3(2.2, 0.9, 0.1), WOOD, Vector3(0.1, 0.5, 0.25)))  # (what is left of it)
			continue
		out.append(PetShape.box(Vector3(3.3, 0.1, 1.1), Vector3(side * 1.65, 2.75, -1.35), canvas))
		out.append(PetShape.box(Vector3(0.7, 0.12, 1.12), Vector3(side * 2.95, 2.75, -1.35), trim))
	if right_half or done:
		for side: float in [-1.0, 1.0]:
			for x: float in [0.45, 2.5]:
				for z: float in [-0.35, 0.35]:
					out.append(PetShape.box(Vector3(0.06, 2.05, 0.08), Vector3(side * x, 1.74, -1.15 + z), WOOD.darkened(0.2), Vector3(0.18, 0, 0)))
	else:
		for z: float in [-0.35, 0.35]:
			out.append(PetShape.box(Vector3(0.06, 2.05, 0.08), Vector3(-2.5, 1.74, -1.15 + z), WOOD.darkened(0.2), Vector3(0.18, 0, 0)))
			out.append(PetShape.box(Vector3(0.06, 2.05, 0.08), Vector3(-0.45, 1.74, -1.15 + z), WOOD.darkened(0.2), Vector3(0.18, 0, 0)))
	if done or _share(rules, parts, "glass", 1) > 0:
		out.append(PetShape.box(Vector3(0.6, 0.26, 0.04), Vector3(0, 1.58, -0.8), GLASS, Vector3(-0.45, 0, 0)))
	if not done:
		for m: Array in [[Vector3(1.1, 0.08, 0.6), Vector3(-2.0, 0.8, -0.95)], [Vector3(0.6, 0.08, 0.5), Vector3(0.1, 1.5, -1.0)], [Vector3(0.8, 0.07, 0.4), Vector3(0.6, 1.26, 2.6)],
				[Vector3(0.5, 0.08, 0.5), Vector3(1.6, 0.8, -0.8)]]:
			out.append(PetShape.box(m[0], m[1], MOSS))
	return out


func show_at(at: Dictionary, delta: float, driven: bool, hour: float) -> void:
	super(at, delta, driven, hour)
	_beam.visible = false
	_sound.pitch_scale = 1.0 + absf(float(at.speed)) * 0.028
	_spinning = move_toward(_spinning, 1.0 if driven else 0.0, delta * 0.6)
	if _propeller != null:
		_propeller.rotation.z = fposmod(_propeller.rotation.z + _spinning * 34.0 * delta, TAU)
	if _disc != null:
		_disc.visible = _spinning > 0.5
