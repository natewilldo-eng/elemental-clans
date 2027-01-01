class_name SandBody
extends CrystalBody
## S27-2: how the creatures of Sandhallow look (SandFoes). The delver: a ridge that runs through the sand, and then a great blunt beast with spades for paws and
## a starry snout. The shimmerhound: lean, with long ears, the colour of hot air; only the real one has a shadow on the ground under it, and leaves dust at
## night. The false ones waver.

const HIDE := Color("#9c7350")
const BELLY := Color("#d9b98c")
const NOSE := Color("#e08a7a")
const CLAW := Color("#efe2c4")
const COAT := Color("#e6bd7a")
const PALE := Color("#fbe9c2")
const UMBER := Color("#7a5632")
const SAND := Color("#e3c48d")
const LOOK := Color(0.45, 0.95, 0.85)

var _body: Node3D
var _ridge: Node3D
var _paws: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _tail: Node3D
var _head: Node3D
var _shadow: MeshInstance3D
var _skin: StandardMaterial3D
var _dust: CPUParticles3D
var _was := Vector3.INF
var _out := 0.0

static var _dark: GradientTexture2D


static func color_of(of_kind: String) -> Color:
	return SAND if of_kind == SandFoes.DELVER else PALE


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


func _part(shapes: Array) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	out.material_override = _skin
	if kind == SandFoes.SHIMMER:
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	_eye_mat.albedo_color = LOOK
	_skin = StandardMaterial3D.new()
	_skin.vertex_color_use_as_albedo = true
	_skin.vertex_color_is_srgb = true
	_skin.roughness = 0.9
	_body = Node3D.new()
	add_child(_body)
	_dust = CPUParticles3D.new()
	_dust.amount = 26
	_dust.lifetime = 0.7
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 0.5
	_dust.direction = Vector3.UP
	_dust.spread = 50.0
	_dust.initial_velocity_min = 1.2
	_dust.initial_velocity_max = 3.0
	_dust.gravity = Vector3(0, -7, 0)
	var grain := BoxMesh.new()
	grain.size = Vector3.ONE * 0.1
	_dust.mesh = grain
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SAND
	mat.roughness = 1.0
	_dust.material_override = mat
	_dust.emitting = false
	add_child(_dust)
	if kind == SandFoes.DELVER:
		_build_delver()
	else:
		_build_hound()


func _eyes(on: Node3D, at: Vector3, size: float) -> void:
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = _eye.mesh
		e.material_override = _eye_mat
		e.position = Vector3(at.x * side, at.y, at.z)
		e.scale = Vector3.ONE * size
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		on.add_child(e)


func _build_delver() -> void:
	_ridge = Node3D.new()
	add_child(_ridge)
	_ridge.add_child(_part([_s(Vector3(1.5, 0.75, 1.7), Vector3(0, 0.02, -0.2), SAND), _s(Vector3(1.2, 0.5, 1.6), Vector3(0.06, 0.0, 0.9), SAND.darkened(0.05)), _s(Vector3(0.85, 0.34, 1.5), Vector3(-0.06, 0.0, 2.0), SAND.darkened(0.03)),
		_s(Vector3(0.5, 0.4, 0.5), Vector3(0.45, 0.12, -0.55), SAND.lightened(0.08)), _s(Vector3(0.4, 0.36, 0.4), Vector3(-0.45, 0.12, -0.4), SAND.lightened(0.05))]))
	_body.add_child(_part([_s(Vector3(1.7, 1.35, 2.3), Vector3(0, 0.75, 0.15), HIDE), _s(Vector3(1.4, 0.95, 1.9), Vector3(0, 0.48, 0.0), BELLY), _s(Vector3(1.15, 1.0, 1.1), Vector3(0, 0.72, -0.95), HIDE.lightened(0.06)),
		_s(Vector3(0.6, 0.55, 0.7), Vector3(0, 0.62, -1.5), HIDE.lightened(0.14)), _s(Vector3(0.28, 0.2, 0.7), Vector3(0, 0.5, 1.45), NOSE, Vector3(-0.35, 0, 0))]))
	var snout: Array = [_s(Vector3(0.3, 0.3, 0.2), Vector3(0, 0.62, -1.82), NOSE)]
	for k in 9:
		var a := TAU * k / 9.0
		snout.append(_s(Vector3(0.1, 0.34, 0.1), Vector3(cos(a) * 0.24, 0.62 + sin(a) * 0.24, -1.86), NOSE.lightened(0.15), Vector3(0, 0, a - PI / 2.0)))
	_body.add_child(_part(snout))
	_body.add_child(_part([_s(Vector3(0.7, 0.16, 0.16), Vector3(0, 0.36, -1.42), UMBER), _s(Vector3(0.1, 0.24, 0.08), Vector3(0.1, 0.3, -1.5), CLAW), _s(Vector3(0.1, 0.24, 0.08), Vector3(-0.1, 0.3, -1.5), CLAW)]))
	_eyes(_body, Vector3(0.34, 0.98, -1.32), 0.5)
	for side: float in [-1.0, 1.0]:
		var paw := Node3D.new()
		paw.position = Vector3(side * 0.85, 0.6, -0.65)
		_body.add_child(paw)
		var shapes: Array = [_s(Vector3(0.45, 0.5, 0.75), Vector3(side * 0.12, 0, -0.1), HIDE), _s(Vector3(0.72, 0.24, 0.72), Vector3(side * 0.3, -0.12, -0.5), BELLY.darkened(0.1))]
		for k in 4:
			shapes.append(_s(Vector3(0.12, 0.13, 0.52), Vector3(side * (0.06 + 0.16 * k), -0.14, -0.95 + 0.05 * k), CLAW, Vector3(0.25, side * (0.1 - 0.14 * k), 0), SoftShape.BALL, 1.0, 1.0))
		paw.add_child(_part(shapes))
		_paws.append(paw)


func _build_hound() -> void:
	_body.position.y = 0.0
	_body.add_child(_part([_s(Vector3(0.48, 0.58, 0.95), Vector3(0, 0.98, -0.25), COAT), _s(Vector3(0.38, 0.42, 0.9), Vector3(0, 0.98, 0.4), COAT.darkened(0.05)), _s(Vector3(0.34, 0.36, 0.7), Vector3(0, 0.82, -0.25), PALE),
		_s(Vector3(0.3, 0.72, 0.34), Vector3(0, 1.28, -0.66), COAT, Vector3(0.6, 0, 0)), _s(Vector3(0.16, 0.14, 1.3), Vector3(0, 1.24, 0.1), UMBER), _s(Vector3(0.12, 0.3, 0.2), Vector3(0, 1.5, -0.55), UMBER, Vector3(0.5, 0, 0))]))
	_head = Node3D.new()
	_head.position = Vector3(0, 1.58, -0.86)
	_body.add_child(_head)
	_head.add_child(_part([_s(Vector3(0.34, 0.34, 0.42), Vector3.ZERO, COAT), _s(Vector3(0.19, 0.17, 0.5), Vector3(0, -0.06, -0.36), PALE), _s(Vector3(0.1, 0.08, 0.09), Vector3(0, -0.01, -0.62), UMBER), _s(Vector3(0.14, 0.05, 0.36), Vector3(0, -0.14, -0.32), UMBER),
		_s(Vector3(0.15, 0.62, 0.1), Vector3(0.15, 0.36, 0.06), COAT.darkened(0.08), Vector3(0.3, 0, -0.3), SoftShape.BALL, 0.4, 1.0), _s(Vector3(0.15, 0.62, 0.1), Vector3(-0.15, 0.36, 0.06), COAT.darkened(0.08), Vector3(0.3, 0, 0.3), SoftShape.BALL, 0.4, 1.0)]))
	_eyes(_head, Vector3(0.12, 0.05, -0.18), 0.32)
	for z: float in [-0.5, 0.62]:
		for side: float in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.17, 0.95, z)
			_body.add_child(leg)
			leg.add_child(_part([_s(Vector3(0.2, 0.5, 0.26), Vector3(0, -0.14, 0), COAT), _s(Vector3(0.11, 0.56, 0.12), Vector3(0, -0.56, 0.05), COAT.darkened(0.08), Vector3(-0.12, 0, 0)), _s(Vector3(0.15, 0.1, 0.24), Vector3(0, -0.88, -0.04), UMBER)]))
			_legs.append(leg)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 1.08, 0.8)
	_body.add_child(_tail)
	_tail.add_child(_part([_s(Vector3(0.14, 0.14, 0.9), Vector3(0, 0.02, 0.4), COAT, Vector3(-0.2, 0, 0)), _s(Vector3(0.2, 0.2, 0.4), Vector3(0, 0.1, 0.85), PALE)]))
	if kind == SandFoes.SHIMMER:
		_skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_skin.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		return
	if _dark == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
		_dark = GradientTexture2D.new()
		_dark.gradient = ramp
		_dark.fill = GradientTexture2D.FILL_RADIAL
		_dark.fill_from = Vector2(0.5, 0.5)
		_dark.fill_to = Vector2(1.0, 0.5)
	_shadow = MeshInstance3D.new()
	var flat := PlaneMesh.new()
	flat.size = Vector2(1.5, 2.6)
	_shadow.mesh = flat
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.2, 0.1, 0.05, 1.0)
	mat.albedo_texture = _dark
	_shadow.material_override = mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position.y = 0.06
	add_child(_shadow)


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var ease := 1.0 - exp(-delta * 13.0)
	var fast := 0.0 if _was == Vector3.INF or delta <= 0.0 else _was.distance_to(position) / delta
	_was = position
	_eye_mat.albedo_color = (LOOK if act != "reel" else LOOK.darkened(0.6)).lerp(WARNS, 1.0 if act == "go" else aim)
	if kind == SandFoes.DELVER:
		_show_delver(act, t, aim, ease, delta)
		return
	visible = act != "melt"
	var run := sin(_time * 15.0)
	var goes := clampf(fast / 5.0, 0.0, 1.0)
	for i in _legs.size():
		var front := i < 2
		var to := (run if front else -run) * 0.75 * goes + (0.12 * (i % 2) * run * goes)
		if act == "go":
			to = -1.1 if front else 1.1
		elif act == "aim":
			to = -0.5 * aim if front else 0.35 * aim
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, -to, ease)
	_body.position.y = lerpf(_body.position.y, absf(run) * 0.1 * goes - 0.22 * aim + (0.25 if act == "go" else -0.35 if act == "reel" else 0.0), ease)
	_body.rotation.x = lerpf(_body.rotation.x, 0.18 * aim if act == "aim" else -0.12 if act == "go" else 0.0, ease)
	_body.rotation.z = lerpf(_body.rotation.z, 0.5 if act == "reel" else 0.0, ease)
	_head.rotation.x = lerpf(_head.rotation.x, 0.25 * aim if act == "aim" else 0.1 * sin(_time * 3.0), ease)
	_tail.rotation = Vector3(-0.35 * aim, 0.4 * sin(_time * 5.0), 0)
	if kind == SandFoes.SHIMMER:  # (hot air wavers)
		_skin.albedo_color.a = 0.86 + 0.1 * sin(_time * 5.0)
		_body.scale.x = 1.0 + 0.05 * sin(_time * 7.0)
		_body.position.x = 0.03 * sin(_time * 6.0)
		return
	_dust.emitting = goes > 0.3 and PetBody.night > 0.4
	_dust.position = Vector3(0, 0.1, 0.5)


func _show_delver(act: String, t: float, aim: float, ease: float, delta: float) -> void:
	scale = Vector3.ONE * (1.0 + _flash * 0.1)
	var up := act in ["go", "reel"]
	_out = move_toward(_out, 1.0 if up else 0.0, delta * (7.0 if up else 2.6))
	_body.visible = _out > 0.02
	_ridge.visible = not up and act != "sink" or _out < 0.4 and act != "sink"
	_ridge.position = Vector3(0, -0.05 + 0.28 * aim + 0.04 * sin(_time * 11.0), 0)
	_ridge.scale = Vector3(1.0 + 0.5 * aim, 1.0 + 0.6 * aim, 1.0 - 0.25 * aim)
	if act == "aim":
		_ridge.position += Vector3(sin(_time * 51.0), 0, sin(_time * 43.0)) * 0.05
	_dust.emitting = act in ["tunnel", "aim"]
	_dust.position = Vector3(0, 0.35, -0.5)
	var leap := sin(clampf(t / 0.5, 0.0, 1.0) * PI) * 1.5 if act == "go" else 0.0
	_body.position.y = lerpf(-1.9, 0.0, smoothstep(0.0, 1.0, _out)) + leap
	_body.rotation.x = lerpf(_body.rotation.x, 0.9 if act == "go" and t < 0.25 else 0.0, ease)
	_body.rotation.z = lerpf(_body.rotation.z, PI * 0.82 if act == "reel" else 0.0, 1.0 - exp(-delta * 6.0))  # (on its back)
	if act == "reel":
		_body.position.y += 1.25 * sin(clampf(absf(_body.rotation.z) / 2.6, 0.0, 1.0) * PI / 2.0)
	for i in _paws.size():
		_paws[i].rotation.x = lerpf(_paws[i].rotation.x, 0.5 * sin(_time * 9.0 + i * PI) if act == "reel" else -0.8 if act == "go" else 0.0, ease)
