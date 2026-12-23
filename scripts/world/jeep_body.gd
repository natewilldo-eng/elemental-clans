class_name JeepBody
extends Node3D
## S5-14: the jeep as you see and hear it, built from bevelled boxes (PetShape) in code: an old explorer's
## car, half overgrown and short of wheels, glass and lamps until each is put in (JeepRules.parts). Wheels
## turn with its speed, the lamps light the road at night while someone drives, and it hums softly. A
## plain box stands where it is, so players bump into it (JeepSync moves it on every peer).

const GREEN := Color("#5f7d5a")
const CREAM := Color("#e8dcc0")
const DARK := Color("#33302c")
const TYRE := Color("#2b2a29")
const WOOD := Color("#9a7448")
const GLASS := Color("#bfe3ea")
const MOSS := Color("#6e9a45")
const LAMP := Color("#ffe9ad")
const WHEEL_AT := [Vector3(-0.82, 0.34, -0.98), Vector3(0.82, 0.34, -0.98), Vector3(-0.82, 0.34, 0.98), Vector3(0.82, 0.34, 0.98)]
const WHEEL := 0.36
const DRAW_DISTANCE := 160.0
## Players collide with this layer (PlayerController); pets and the jeep's own driving do not use it.
const LAYER := 1 << 4
const MIX_RATE := 22050

var wheels: Array[Node3D] = []
var _frame: Node3D
var _lamps: MeshInstance3D
var _lamp_mat: StandardMaterial3D
var _beam: SpotLight3D
var _sound: AudioStreamPlayer3D
var _box: AnimatableBody3D
var _shown_parts: Variant = null
var _shown_paint := ""
var _spin := 0.0

static var _hum: AudioStreamWAV


## Which way it leans: turned by `yaw`, nose up by `pitch`, right side up by `roll`.
static func lean(yaw: float, pitch: float, roll: float) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


func _ready() -> void:
	top_level = true
	_box = AnimatableBody3D.new()
	_box.sync_to_physics = false
	_box.collision_layer = 0  # solid from the first show_at(): until then it is not anywhere
	_box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.7, 1.1, 2.9)
	shape.shape = b
	shape.position.y = 0.62
	_box.add_child(shape)
	add_child(_box)
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0, 0.85, -1.5)
	_beam.rotation.x = -0.12
	_beam.light_color = LAMP
	_beam.light_energy = 3.0
	_beam.spot_range = 24.0
	_beam.spot_angle = 34.0
	_beam.visible = false
	add_child(_beam)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = hum()
	_sound.unit_size = 5.0
	_sound.max_distance = 50.0
	_sound.volume_db = -14.0
	add_child(_sound)


## Shows what has been put in so far, and once it is mended its `paint` (S5-38: JeepPaints).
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
	_frame.add_child(_mesh(PetShape.mesh(_car(rules, parts, done, JeepPaints.color_of(paint, GREEN))), _paint(), true))
	var on := 4 if done else 2 + mini(_share(rules, parts, "log", 2), 2)
	for i in 4:
		if i >= on:  # stones stand where a wheel is missing
			_frame.add_child(_mesh(PetShape.mesh([PetShape.box(Vector3(0.34, 0.3, 0.4), Vector3(WHEEL_AT[i].x * 0.9, 0.12, WHEEL_AT[i].z), Color("#8d8b85"), Vector3(0, 0.3, 0))]), _paint()))
			continue
		var w := Node3D.new()
		w.position = WHEEL_AT[i]
		w.add_child(_mesh(PetShape.mesh(_wheel()), _paint()))
		_frame.add_child(w)
		wheels.append(w)
	if done or _share(rules, parts, "glass", 1) > 0:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(GLASS, 0.13)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.1
		_frame.add_child(_mesh(PetShape.mesh([PetShape.box(Vector3(1.36, 0.46, 0.03), Vector3(0, 1.33, -0.5), Color.WHITE, Vector3(-0.18, 0, 0))]), glass))
	_lamps = null
	if done or _share(rules, parts, "lantern", 1) > 0:
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.albedo_color = LAMP
		_lamp_mat.emission_enabled = true
		_lamp_mat.emission = LAMP
		_lamp_mat.emission_energy_multiplier = 0.2
		_lamps = _mesh(PetShape.mesh([PetShape.box(Vector3(0.24, 0.24, 0.08), Vector3(-0.5, 0.82, -1.5), LAMP), PetShape.box(Vector3(0.24, 0.24, 0.08), Vector3(0.5, 0.82, -1.5), LAMP)]), _lamp_mat)
		_frame.add_child(_lamps)


## How many of `steps` steps of `item` are in.
static func _share(rules: JeepRules, parts: Dictionary, item: String, steps: int) -> int:
	var all := int(rules.parts.get(item, 0))
	return steps if all <= 0 else floori(float(int(parts.get(item, 0)) * steps) / all)


static func _car(rules: JeepRules, parts: Dictionary, done: bool, color: Color) -> Array:
	var paint := color if done else GREEN.lerp(Color("#7b6a4d"), 0.4)
	var out := [
		PetShape.box(Vector3(1.5, 0.22, 2.9), Vector3(0, 0.46, 0), DARK),                     # frame
		PetShape.box(Vector3(1.56, 0.36, 1.0), Vector3(0, 0.76, -0.98), paint),               # bonnet
		PetShape.box(Vector3(1.2, 0.1, 0.86), Vector3(0, 0.96, -0.96), paint.lightened(0.06)),
		PetShape.box(Vector3(0.8, 0.3, 0.06), Vector3(0, 0.76, -1.48), CREAM),                # grille
		PetShape.box(Vector3(1.7, 0.14, 0.14), Vector3(0, 0.44, -1.56), CREAM),               # bumpers
		PetShape.box(Vector3(1.7, 0.14, 0.14), Vector3(0, 0.44, 1.5), CREAM),
		PetShape.box(Vector3(1.46, 0.1, 1.1), Vector3(0, 0.56, 0.1), paint.darkened(0.25)),   # floor
		PetShape.box(Vector3(0.5, 0.16, 0.5), Vector3(-0.4, 0.7, 0.26), WOOD),                # seats
		PetShape.box(Vector3(0.5, 0.16, 0.5), Vector3(0.4, 0.7, 0.26), WOOD),
		PetShape.box(Vector3(0.5, 0.5, 0.12), Vector3(-0.4, 0.98, 0.54), WOOD, Vector3(0.12, 0, 0)),
		PetShape.box(Vector3(0.5, 0.5, 0.12), Vector3(0.4, 0.98, 0.54), WOOD, Vector3(0.12, 0, 0)),
		PetShape.box(Vector3(1.5, 0.12, 0.84), Vector3(0, 0.76, 1.04), WOOD.darkened(0.1)),   # the bed, where the pet rides
		PetShape.box(Vector3(1.5, 0.24, 0.08), Vector3(0, 0.92, 1.45), paint),
		PetShape.box(Vector3(0.06, 0.56, 0.06), Vector3(-0.7, 1.28, -0.52), DARK, Vector3(-0.18, 0, 0)),  # windscreen posts
		PetShape.box(Vector3(0.06, 0.56, 0.06), Vector3(0.7, 1.28, -0.52), DARK, Vector3(-0.18, 0, 0)),
		PetShape.box(Vector3(1.46, 0.06, 0.06), Vector3(0, 1.56, -0.57), DARK),
		PetShape.box(Vector3(0.05, 0.34, 0.05), Vector3(-0.4, 0.98, -0.34), DARK, Vector3(0.6, 0, 0)),    # steering column and wheel
		PetShape.box(Vector3(0.38, 0.38, 0.05), Vector3(-0.4, 1.12, -0.24), DARK, Vector3(-0.95, 0, 0))]
	for side: float in [-1.0, 1.0]:
		out.append(PetShape.box(Vector3(0.08, 0.24, 1.9), Vector3(side * 0.75, 0.74, 0.52), paint))        # sides
		for z: float in [-0.98, 0.98]:
			out.append(PetShape.box(Vector3(0.36, 0.1, 0.86), Vector3(side * 0.82, 0.77, z), paint.darkened(0.12)))  # mudguards
	if _share(rules, parts, "planks", 1) > 0 or done:
		for side: float in [-1.0, 1.0]:
			out.append(PetShape.box(Vector3(0.05, 0.16, 0.9), Vector3(side * 0.75, 0.95, 1.02), WOOD))
	if done:
		out.append(PetShape.box(Vector3(0.5, 0.22, 0.2), Vector3(-0.35, 0.96, 1.6), Color("#b5553c")))    # a bedroll at the back
	else:
		# Moss and grass have moved in.
		for m: Array in [[Vector3(0.7, 0.07, 0.5), Vector3(0.3, 1.0, -1.0)], [Vector3(0.4, 0.07, 0.5), Vector3(-0.45, 0.8, 0.3)],
				[Vector3(0.9, 0.08, 0.4), Vector3(-0.2, 0.83, 1.15)], [Vector3(0.3, 0.3, 0.07), Vector3(0.55, 0.7, -1.49)], [Vector3(0.4, 0.05, 0.12), Vector3(-0.3, 1.6, -0.57)]]:
			out.append(PetShape.box(m[0], m[1], MOSS))
	return out


## A round tyre from turned boxes, with a pale hub.
static func _wheel() -> Array:
	var out := []
	for i in 4:
		out.append(PetShape.box(Vector3(0.24, WHEEL * 2.0, WHEEL * 0.82), Vector3.ZERO, TYRE, Vector3(PI * i / 4.0, 0, 0)))
	out.append(PetShape.box(Vector3(0.28, 0.32, 0.32), Vector3.ZERO, CREAM))
	out.append(PetShape.box(Vector3(0.3, 0.1, 0.1), Vector3.ZERO, DARK, Vector3(0.785, 0, 0)))
	return out


static func _paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.9
	return m


static func _mesh(m: Mesh, mat: Material, shadow := false) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = m
	out.material_override = mat
	out.visibility_range_end = DRAW_DISTANCE
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Stands it as `at` says ({pos, yaw, pitch, roll, speed}).
func show_at(at: Dictionary, delta: float, driven: bool, hour: float) -> void:
	global_transform = Transform3D(lean(at.yaw, at.pitch, at.roll), at.pos)
	_box.collision_layer = LAYER
	_spin = fposmod(_spin - float(at.speed) * delta / WHEEL, TAU)
	for w in wheels:
		w.rotation.x = _spin
	var lit := driven and (hour >= 18.5 or hour < 6.5)
	_beam.visible = lit
	if _lamp_mat != null and _lamps != null:
		_lamp_mat.emission_energy_multiplier = 2.5 if lit else 0.2
	if driven != _sound.playing:
		if driven:
			_sound.play()
		else:
			_sound.stop()
	_sound.pitch_scale = 0.8 + absf(at.speed) * 0.07


## A soft, low, looping hum with a gentle tick to it. Made in code: nothing to license.
static func hum() -> AudioStreamWAV:
	if _hum != null:
		return _hum
	var n := MIX_RATE  # one second: every tone below fits it a whole number of times
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / MIX_RATE
		var beat := 0.75 + 0.25 * sin(TAU * 12.0 * t)
		var s := (sin(TAU * 60.0 * t) * 0.5 + sin(TAU * 120.0 * t + 0.6) * 0.25 + sin(TAU * 180.0 * t + 1.1) * 0.12 + sin(TAU * 36.0 * t) * 0.3) * beat
		data.encode_s16(i * 2, int(clampf(s * 0.6, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	_hum = wav
	return wav
