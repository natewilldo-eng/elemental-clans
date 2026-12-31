class_name FrostBody
extends CrystalBody
## S25-2: how the creatures of Hoarfell look (FrostFoes): the driftling, a heap of snow like any other until it opens its eyes, and the shearwing, a bird
## of ice splinters with a beak like shears. Their eyes go from pale blue to gold before they strike.

const SNOW := Color(0.93, 0.96, 1.0)
const SHADE := Color(0.72, 0.82, 0.93)
const ICE := Color(0.4, 0.68, 0.9)
const DEEP_ICE := Color(0.12, 0.27, 0.5)
const LOOK := Color(0.55, 0.9, 1.0)

var _body: Node3D
var _face: Node3D
var _paws: Array[Node3D] = []
var _wings: Array[Node3D] = []
var _shears: Array[Node3D] = []
var _awake := 0.0

static var _snow_skin: StandardMaterial3D
static var _ice_skin: StandardMaterial3D
static var _heap: ArrayMesh


static func skin(ice: bool) -> StandardMaterial3D:
	if _snow_skin == null:
		_snow_skin = StandardMaterial3D.new()
		_snow_skin.vertex_color_use_as_albedo = true
		_snow_skin.vertex_color_is_srgb = true
		_snow_skin.roughness = 0.95
		_ice_skin = _snow_skin.duplicate()
		_ice_skin.roughness = 0.12
		_ice_skin.metallic_specular = 0.9
		_ice_skin.emission_enabled = true
		_ice_skin.emission = Color(0.05, 0.14, 0.22)
	return _ice_skin if ice else _snow_skin


## A heap of snow: what a driftling looks like, and what much else on the mountain is.
static func heap() -> ArrayMesh:
	if _heap == null:
		_heap = SoftShape.mesh([_s(Vector3(1.7, 0.95, 1.6), Vector3(0, 0.12, 0), SNOW), _s(Vector3(1.0, 0.7, 1.0), Vector3(0.45, 0.08, 0.3), SNOW.lerp(SHADE, 0.2)),
			_s(Vector3(0.9, 0.55, 0.9), Vector3(-0.5, 0.06, -0.2), SNOW.lerp(SHADE, 0.3)), _s(Vector3(0.7, 0.5, 0.7), Vector3(-0.1, 0.42, 0.1), SNOW)])
	return _heap


static func color_of(of_kind: String) -> Color:
	return SNOW if of_kind == FrostFoes.DRIFTLING else ICE


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _part(shapes: Array, ice := false) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	out.material_override = skin(ice)
	return out


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	_eye_mat.albedo_color = LOOK
	_body = Node3D.new()
	add_child(_body)
	if kind == FrostFoes.DRIFTLING:
		_build_drift()
	else:
		_build_shear()


func _eyes(on: Node3D, at: Vector3, size: float) -> void:
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = _eye.mesh
		e.material_override = _eye_mat
		e.position = Vector3(at.x * side, at.y, at.z)
		e.scale = Vector3(1.0, 1.0, 0.6) * size
		e.rotation.z = side * 0.5
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		on.add_child(e)


func _build_drift() -> void:
	var hill := MeshInstance3D.new()
	hill.mesh = heap()
	hill.material_override = skin(false)
	_body.add_child(hill)
	_face = Node3D.new()
	_face.position = Vector3(0, 0.45, -0.52)
	_body.add_child(_face)
	_face.add_child(_part([_s(Vector3(1.05, 0.95, 0.7), Vector3(0, 0.0, 0.14), SNOW.lerp(SHADE, 0.15)), _s(Vector3(0.75, 0.4, 0.3), Vector3(0, -0.18, -0.16), Color(0.1, 0.16, 0.28)),
		_s(Vector3(0.38, 0.34, 0.2), Vector3(0.24, 0.17, -0.13), Color(0.14, 0.24, 0.42)), _s(Vector3(0.38, 0.34, 0.2), Vector3(-0.24, 0.17, -0.13), Color(0.14, 0.24, 0.42)),
		_s(Vector3(0.36, 0.16, 0.2), Vector3(0.25, 0.3, -0.14), SNOW, Vector3(0, 0, -0.45)), _s(Vector3(0.36, 0.16, 0.2), Vector3(-0.25, 0.3, -0.14), SNOW, Vector3(0, 0, 0.45))]))
	var teeth: Array = []
	for i in 6:
		var x := (i - 2.5) * 0.115
		teeth.append(_s(Vector3(0.08, 0.26, 0.08), Vector3(x, -0.08, -0.3 + absf(x) * 0.25), ICE.lightened(0.4), Vector3.ZERO, SoftShape.BALL, 1.0, 0.1))
		if i < 5:
			teeth.append(_s(Vector3(0.07, 0.2, 0.07), Vector3(x + 0.055, -0.3, -0.27 + absf(x) * 0.25), ICE.lightened(0.4), Vector3.ZERO, SoftShape.BALL, 0.1, 1.0))
	_face.add_child(_part(teeth, true))
	_eyes(_face, Vector3(0.23, 0.15, -0.22), 0.7)
	for side: float in [-1.0, 1.0]:
		var paw := Node3D.new()
		paw.position = Vector3(side * 0.72, 0.3, -0.35)
		_body.add_child(paw)
		paw.add_child(_part([_s(Vector3(0.5, 0.42, 0.62), Vector3(0, -0.05, -0.12), SNOW.lerp(SHADE, 0.25))]))
		var claws: Array = []
		for k in 3:
			claws.append(_s(Vector3(0.08, 0.08, 0.36), Vector3((k - 1) * 0.15, -0.1, -0.5), ICE, Vector3(0.25, 0, 0)))
		paw.add_child(_part(claws, true))
		_paws.append(paw)


func _build_shear() -> void:
	_body.position.y = CrystalFight.num(kind, "tall")
	_body.add_child(_part([_s(Vector3(0.44, 0.42, 1.05), Vector3(0, 0, 0.1), DEEP_ICE.lightened(0.12)), _s(Vector3(0.36, 0.36, 0.42), Vector3(0, 0.14, -0.48), ICE.lightened(0.25)), _s(Vector3(0.3, 0.24, 0.7), Vector3(0, -0.12, 0.0), SNOW),
		_s(Vector3(0.1, 0.34, 0.1), Vector3(0, 0.38, -0.34), DEEP_ICE, Vector3(0.7, 0, 0), SoftShape.BALL, 0.15, 1.0), _s(Vector3(0.09, 0.3, 0.09), Vector3(0, 0.34, -0.2), DEEP_ICE, Vector3(0.95, 0, 0), SoftShape.BALL, 0.15, 1.0),
		_s(Vector3(0.12, 0.05, 0.75), Vector3(0.12, 0.02, 0.85), DEEP_ICE, Vector3(0, 0.2, 0), SoftShape.BLOCK), _s(Vector3(0.12, 0.05, 0.75), Vector3(-0.12, 0.02, 0.85), DEEP_ICE, Vector3(0, -0.2, 0), SoftShape.BLOCK),
		_s(Vector3(0.12, 0.05, 0.9), Vector3(0, 0.04, 0.9), ICE, Vector3.ZERO, SoftShape.BLOCK)], true))
	_eyes(_body, Vector3(0.15, 0.2, -0.62), 0.55)
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.18, 0.1, -0.05)
		_body.add_child(wing)
		var quills: Array = [_s(Vector3(1.2, 0.1, 0.2), Vector3(side * 0.6, 0, -0.12), ICE.lightened(0.2), Vector3(0, side * 0.12, 0), SoftShape.PILL)]
		for k in 6:
			var long := 0.95 - 0.09 * absf(k - 3.0)
			quills.append(_s(Vector3(0.17, 0.035, long), Vector3(side * (0.25 + 0.2 * k), -0.01, long * 0.42), DEEP_ICE.lerp(ICE, k / 5.0), Vector3(0, side * (0.08 + 0.12 * k), 0), SoftShape.BLOCK, 1.0, 1.0))
		wing.add_child(_part(quills, true))
		_wings.append(wing)
		var blade := Node3D.new()
		blade.position = Vector3(0, 0.1, -0.64)
		_body.add_child(blade)
		blade.add_child(_part([_s(Vector3(0.07, 0.1, 0.62), Vector3(0, side * 0.03, -0.3), DEEP_ICE.darkened(0.3), Vector3.ZERO, SoftShape.BALL)], true))
		_shears.append(blade)


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var ease := 1.0 - exp(-delta * 13.0)
	_eye_mat.albedo_color = (LOOK if act != "reel" else LOOK.darkened(0.6)).lerp(WARNS, 1.0 if act in ["go", "cut"] else aim)
	if kind == FrostFoes.DRIFTLING:
		var up := 0.0 if act in ["lurk", "rise", "sink"] else 1.0
		_awake = up if first else move_toward(_awake, up, delta * 5.0)
		_face.visible = _awake > 0.02
		_face.position = Vector3(0, lerpf(0.0, 0.6, _awake), lerpf(-0.1, -0.5, _awake))
		_face.rotation.x = lerpf(_face.rotation.x, 0.45 * aim if act == "aim" else -0.35 if act == "reel" else 0.05 * sin(_time * 3.0), ease)
		var hop := absf(sin(_time * 7.0)) * 0.18 if act == "stalk" else 0.0
		_body.position.y = lerpf(_body.position.y, 0.22 * _awake + hop - 0.2 * aim, ease)
		_body.scale = Vector3(1.0 + 0.12 * aim, lerpf(_body.scale.y, 1.0 + 0.25 * _awake - 0.35 * aim + (0.1 * sin(_time * 2.5) if act == "stalk" else 0.0), ease), 1.0)
		for i in _paws.size():
			_paws[i].visible = _face.visible
			_paws[i].scale = Vector3.ONE * maxf(_awake, 0.05)
			_paws[i].rotation.x = lerpf(_paws[i].rotation.x, 0.9 if act == "go" else 0.4 * aim if act == "aim" else 0.5 * sin(_time * 7.0 + i * PI) if act == "stalk" else 0.0, ease)
		return
	var fast := 6.0 if act == "stalk" else 17.0 if act == "cut" else 4.0
	var fold := 0.95 if act == "go" else -0.55 * aim if act == "aim" else 0.0
	for i in _wings.size():
		var side := -1.0 if i == 0 else 1.0
		var beat := sin(_time * fast) * (0.1 if act == "go" else 0.25 if act == "reel" else 0.6)
		_wings[i].rotation.z = lerpf(_wings[i].rotation.z, side * (beat + 0.15), 1.0 - exp(-delta * 25.0))
		_wings[i].rotation.y = lerpf(_wings[i].rotation.y, -side * fold, ease)
	var open := absf(sin(t * 16.0)) * 0.55 if act == "cut" else 0.5 * aim if act == "aim" else 0.08
	for i in _shears.size():
		_shears[i].rotation.x = open * (-1.0 if i == 0 else 1.0)
	_body.rotation.x = lerpf(_body.rotation.x, 0.5 * aim if act == "aim" else -0.12 if act == "go" else 0.0, ease)
	_body.rotation.z = lerpf(_body.rotation.z, 0.9 if act == "reel" else 0.15 * sin(_time * 1.4), ease)
