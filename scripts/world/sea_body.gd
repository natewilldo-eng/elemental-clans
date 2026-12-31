class_name SeaBody
extends CrystalBody
## S24-2: how the creatures of the deep look (CrystalFight's lureling and clawback): a round dark fish, all mouth, with a lamp of its own
## before it, and a crab as broad as a table under a shell that turns every blow. The lamp goes from sea green to gold before one snaps.

const HIDE := Color(0.16, 0.2, 0.3)
const BELLY := Color(0.42, 0.48, 0.55)
const TOOTH := Color(0.93, 0.95, 0.88)
const LAMP := Color(0.45, 1.0, 0.8)
const SHELL := Color(0.62, 0.25, 0.24)
const LIMB := Color(0.78, 0.4, 0.3)

var _body: Node3D
var _jaw: Node3D
var _tail: Node3D
var _claws: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _light: OmniLight3D

static var _skin: StandardMaterial3D


static func color_of(of_kind: String) -> Color:
	return LAMP if of_kind == CrystalFight.LURELING else SHELL


static func _solid(shapes: Array) -> MeshInstance3D:
	if _skin == null:
		_skin = StandardMaterial3D.new()
		_skin.vertex_color_use_as_albedo = true
		_skin.vertex_color_is_srgb = true
		_skin.roughness = 0.45
		_skin.emission_enabled = true  # (it can be made out in the dark)
		_skin.emission = Color(0.03, 0.06, 0.08)
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	out.material_override = _skin
	return out


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_body = Node3D.new()
	add_child(_body)
	if kind == CrystalFight.LURELING:
		_build_fish()
	else:
		_build_crab()


func _build_fish() -> void:
	_body.position.y = CrystalFight.num(kind, "tall")
	_body.add_child(_solid([_s(Vector3(1.0, 1.0, 1.25), Vector3(0, 0.1, 0.12), HIDE), _s(Vector3(0.86, 0.6, 0.95), Vector3(0, -0.16, 0.1), BELLY),
		_s(Vector3(0.1, 0.55, 0.6), Vector3(0, 0.62, 0.25), HIDE.lightened(0.1), Vector3(0.5, 0, 0)), _s(Vector3(0.6, 0.08, 0.36), Vector3(0.58, 0.0, 0.25), HIDE.lightened(0.14), Vector3(0, -0.5, -0.4)),
		_s(Vector3(0.6, 0.08, 0.36), Vector3(-0.58, 0.0, 0.25), HIDE.lightened(0.14), Vector3(0, 0.5, 0.4)),
		_s(Vector3(0.2, 0.2, 0.12), Vector3(0.3, 0.36, -0.38), Color(0.95, 1.0, 0.86)), _s(Vector3(0.2, 0.2, 0.12), Vector3(-0.3, 0.36, -0.38), Color(0.95, 1.0, 0.86)),
		_s(Vector3(0.09, 0.09, 0.08), Vector3(0.3, 0.35, -0.44), Color(0.03, 0.03, 0.05)), _s(Vector3(0.09, 0.09, 0.08), Vector3(-0.3, 0.35, -0.44), Color(0.03, 0.03, 0.05))]))
	var upper: Array = []
	for i in 7:
		var a := (i - 3) * 0.32
		upper.append(_s(Vector3(0.06, 0.24, 0.06), Vector3(sin(a) * 0.42, 0.0, -0.18 - cos(a) * 0.38), TOOTH, Vector3.ZERO, SoftShape.BALL, 1.0, 0.2))
	_body.add_child(_solid(upper))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.2, 0.05)
	_body.add_child(_jaw)
	var lower: Array = [_s(Vector3(0.94, 0.26, 0.95), Vector3(0, -0.12, -0.22), HIDE.lightened(0.06)), _s(Vector3(0.74, 0.12, 0.74), Vector3(0, -0.02, -0.22), Color(0.45, 0.14, 0.2))]
	for i in 7:
		var a := (i - 3) * 0.34
		lower.append(_s(Vector3(0.06, 0.28, 0.06), Vector3(sin(a) * 0.42, 0.06, -0.24 - cos(a) * 0.38), TOOTH, Vector3.ZERO, SoftShape.BALL, 0.2, 1.0))
	_jaw.add_child(_solid(lower))
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.08, 0.7)
	_body.add_child(_tail)
	_tail.add_child(_solid([_s(Vector3(0.3, 0.36, 0.5), Vector3(0, 0, 0.1), HIDE), _s(Vector3(0.08, 0.75, 0.42), Vector3(0, 0.05, 0.46), HIDE.lightened(0.12))]))
	_body.add_child(_solid([_s(Vector3(0.05, 0.05, 0.6), Vector3(0, 0.78, -0.3), HIDE.lightened(0.2), Vector3(0.55, 0, 0)), _s(Vector3(0.045, 0.045, 0.45), Vector3(0, 0.93, -0.75), HIDE.lightened(0.2), Vector3(-0.2, 0, 0))]))
	_eye.reparent(_body, false)
	_eye.position = Vector3(0, 0.86, -1.0)
	_light = OmniLight3D.new()
	_light.omni_range = 7.0
	_light.light_energy = 1.3
	_light.light_color = LAMP
	_light.position = _eye.position
	_body.add_child(_light)


func _build_crab() -> void:
	_body.position.y = 0.75
	_body.add_child(_solid([_s(Vector3(1.9, 0.85, 1.4), Vector3(0, 0.2, 0.05), SHELL), _s(Vector3(1.6, 0.4, 1.15), Vector3(0, -0.08, 0.0), LIMB.lightened(0.2)),
		_s(Vector3(0.34, 0.26, 0.34), Vector3(0.45, 0.6, 0.1), SHELL.lightened(0.16)), _s(Vector3(0.28, 0.22, 0.28), Vector3(-0.35, 0.62, 0.25), SHELL.lightened(0.16)), _s(Vector3(0.22, 0.2, 0.22), Vector3(-0.05, 0.64, -0.12), SHELL.lightened(0.16)),
		_s(Vector3(0.08, 0.36, 0.08), Vector3(0.26, 0.46, -0.6), LIMB, Vector3(-0.3, 0, 0)), _s(Vector3(0.08, 0.36, 0.08), Vector3(-0.26, 0.46, -0.6), LIMB, Vector3(-0.3, 0, 0)),
		_s(Vector3(0.17, 0.17, 0.17), Vector3(-0.26, 0.66, -0.66), Color(0.06, 0.06, 0.09))]))
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.8, 0.0, -0.45)
		_body.add_child(arm)
		arm.add_child(_solid([_s(Vector3(0.24, 0.24, 0.6), Vector3(side * 0.12, 0, -0.2), LIMB, Vector3(0, -side * 0.5, 0)), _s(Vector3(0.52, 0.42, 0.66), Vector3(side * 0.1, 0.06, -0.72), SHELL.lightened(0.08)),
			_s(Vector3(0.16, 0.2, 0.55), Vector3(side * 0.26, 0.1, -1.12), LIMB.lightened(0.1), Vector3(0, side * 0.25, 0), SoftShape.BALL), _s(Vector3(0.14, 0.18, 0.5), Vector3(-side * 0.08, 0.06, -1.08), LIMB.lightened(0.1), Vector3(0, -side * 0.2, 0), SoftShape.BALL)]))
		_claws.append(arm)
		for i in 3:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.8, -0.05, -0.12 + 0.36 * i)
			_body.add_child(leg)
			leg.add_child(_solid([_s(Vector3(0.7, 0.15, 0.15), Vector3(side * 0.3, 0.1, 0), LIMB, Vector3(0, 0, side * 0.35)), _s(Vector3(0.13, 0.85, 0.13), Vector3(side * 0.68, -0.28, 0), LIMB, Vector3(0, 0, side * 0.22), SoftShape.BALL, 1.0, 0.4)]))
			_legs.append(leg)
	_eye.reparent(_body, false)
	_eye.position = Vector3(0.26, 0.66, -0.66)


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var ease := 1.0 - exp(-delta * 14.0)
	var calm := act in ["rest", "reel"]
	var glow := LAMP if act != "reel" else LAMP.darkened(0.7)
	_eye_mat.albedo_color = glow.lerp(WARNS, 1.0 if act == "go" else aim)
	if kind == CrystalFight.LURELING:
		_light.light_color = _eye_mat.albedo_color
		_light.light_energy = 0.3 if act == "reel" else 1.3 + aim * 1.4
		_body.position.y = CrystalFight.num(kind, "tall") + 0.12 * sin(_time * 1.8)
		_body.rotation.z = lerpf(_body.rotation.z, 1.1 if act == "reel" else 0.1 * sin(_time * 1.3), ease)
		_body.rotation.x = lerpf(_body.rotation.x, 0.25 * aim, ease)
		_body.position.z = lerpf(_body.position.z, 0.5 * aim, ease)
		var open := 0.75 * aim if act == "aim" else 0.95 * absf(cos(t * 14.0)) if act == "go" else 0.32 if calm else 0.14 + 0.06 * sin(_time * 2.0)
		_jaw.rotation.x = lerpf(_jaw.rotation.x, open, 1.0 - exp(-delta * 26.0))
		_tail.rotation.y = sin(_time * (22.0 if act == "go" else 6.0)) * (0.6 if act == "go" else 0.35)
		return
	_body.position.y = lerpf(_body.position.y, 0.5 if calm else 0.75, ease)
	_body.rotation.x = lerpf(_body.rotation.x, -0.5 if act == "reel" else 0.12 * aim, ease)
	for i in _claws.size():
		var up := 1.1 * aim if act == "aim" else -0.2 if act == "go" else -0.45 if calm else 0.25 + 0.12 * sin(_time * 2.0 + i * 2.0)
		_claws[i].rotation.x = lerpf(_claws[i].rotation.x, up, ease)
	for i in _legs.size():
		var walks := 1.0 if act in ["stalk", "go"] else 0.1
		_legs[i].rotation.y = sin(_time * (26.0 if act == "go" else 11.0) + i * 2.1) * 0.3 * walks
		_legs[i].rotation.z = maxf(cos(_time * 11.0 + i * 2.1), 0.0) * 0.15 * walks * (1.0 if i >= 3 else -1.0)
