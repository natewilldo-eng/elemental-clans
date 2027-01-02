class_name DeepBody
extends CrystalBody
## S28-2: how the creatures of Underhaven look (DeepFoes): the duskhopper, a pale cave cricket with long feelers; the shardback, low and broad under a hill of
## crystal; the cinderling, a lump of rock with fire in its cracks.

const PALE := Color("#cfc4d8")
const DUSK := Color("#8d7fa6")
const HIDE := Color("#4b5068")
const SHARD_LIGHT := Color("#8fd8ff")
const SHARD_ROSE := Color("#f0a0cc")
const CRUST := Color("#3a2522")
const HEAT := Color("#ff8a30")
const LOOKS := {DeepFoes.HOPPER: Color(0.6, 1.0, 0.85), DeepFoes.SHARDBACK: Color(0.55, 0.85, 1.0), DeepFoes.CINDER: Color(1.0, 0.75, 0.3)}

var _body: Node3D
var _legs: Array[Node3D] = []
var _feelers: Node3D
var _was := Vector3.INF
static var _skins: Dictionary = {}


static func color_of(of_kind: String) -> Color:
	return PALE if of_kind == DeepFoes.HOPPER else SHARD_LIGHT if of_kind == DeepFoes.SHARDBACK else HEAT


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, shape := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, shape, top, bottom)


static func _skin(glows: bool) -> StandardMaterial3D:
	if not _skins.has(glows):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.3 if glows else 0.9
		if glows:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_skins[glows] = m
	return _skins[glows]


func _part(shapes: Array, glows := false) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	out.material_override = _skin(glows)
	return out


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	_body = Node3D.new()
	add_child(_body)
	match kind:
		DeepFoes.HOPPER:
			_build_hopper()
		DeepFoes.SHARDBACK:
			_build_shardback()
		_:
			_build_cinder()


func _eyes(at: Vector3, size: float) -> void:
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = _eye.mesh
		e.material_override = _eye_mat
		e.position = Vector3(at.x * side, at.y, at.z)
		e.scale = Vector3.ONE * size
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(e)


func _leg(at: Vector3, shapes: Array) -> void:
	var leg := Node3D.new()
	leg.position = at
	_body.add_child(leg)
	leg.add_child(_part(shapes))
	_legs.append(leg)


func _build_hopper() -> void:
	_body.add_child(_part([_s(Vector3(0.52, 0.5, 0.7), Vector3(0, 0.62, -0.1), PALE), _s(Vector3(0.48, 0.44, 0.95), Vector3(0, 0.56, 0.45), DUSK, Vector3(0.18, 0, 0)), _s(Vector3(0.42, 0.42, 0.42), Vector3(0, 0.66, -0.58), PALE.lightened(0.15)),
		_s(Vector3(0.53, 0.14, 0.2), Vector3(0, 0.74, 0.28), PALE.darkened(0.08)), _s(Vector3(0.48, 0.14, 0.2), Vector3(0, 0.66, 0.56), PALE.darkened(0.08))]))
	_eyes(Vector3(0.15, 0.72, -0.74), 0.55)
	for side: float in [-1.0, 1.0]:
		_leg(Vector3(side * 0.24, 0.6, 0.22), [_s(Vector3(0.2, 0.85, 0.26), Vector3(side * 0.08, 0.28, 0.24), PALE, Vector3(0.75, 0, 0)), _s(Vector3(0.08, 0.98, 0.09), Vector3(side * 0.12, 0.02, 0.62), DUSK, Vector3(-0.22, 0, 0)), _s(Vector3(0.1, 0.07, 0.3), Vector3(side * 0.12, -0.52, 0.66), DUSK)])
		for z: float in [-0.35, -0.05]:
			_leg(Vector3(side * 0.22, 0.5, z), [_s(Vector3(0.08, 0.52, 0.08), Vector3(side * 0.14, -0.16, 0), DUSK, Vector3(0, 0, side * 0.55)), _s(Vector3(0.1, 0.06, 0.18), Vector3(side * 0.27, -0.44, -0.04), DUSK)])
	_feelers = Node3D.new()
	_feelers.position = Vector3(0, 0.84, -0.7)
	_body.add_child(_feelers)
	_feelers.add_child(_part([_s(Vector3(0.03, 0.03, 1.1), Vector3(0.2, 0.25, -0.42), DUSK, Vector3(0.5, -0.3, 0)), _s(Vector3(0.03, 0.03, 1.1), Vector3(-0.2, 0.25, -0.42), DUSK, Vector3(0.5, 0.3, 0))]))
	_feelers.add_child(_part([_s(Vector3.ONE * 0.1, Vector3(0.36, 0.52, -0.9), LOOKS[kind]), _s(Vector3.ONE * 0.1, Vector3(-0.36, 0.52, -0.9), LOOKS[kind])], true))


func _build_shardback() -> void:
	_body.add_child(_part([_s(Vector3(1.7, 1.0, 2.2), Vector3(0, 0.85, 0.15), HIDE), _s(Vector3(1.4, 0.7, 1.9), Vector3(0, 0.6, 0.1), HIDE.lightened(0.16)), _s(Vector3(0.9, 0.75, 0.95), Vector3(0, 0.75, -1.15), HIDE.lightened(0.08)),
		_s(Vector3(0.6, 0.42, 0.5), Vector3(0, 0.58, -1.6), HIDE.lightened(0.2)), _s(Vector3(0.3, 0.26, 0.9), Vector3(0, 0.62, 1.45), HIDE, Vector3(0.25, 0, 0))]))
	_eyes(Vector3(0.32, 0.9, -1.5), 0.5)
	var spikes: Array = []
	for i in 13:
		var a := TAU * i * 0.382
		var r := 0.2 + 0.62 * sqrt(i / 13.0)
		var tall := 1.15 - 0.55 * i / 13.0
		var at := Vector3(cos(a) * r * 0.85, 1.28 - 0.2 * r, sin(a) * r * 1.1 + 0.15)
		spikes.append(_s(Vector3(0.3, tall, 0.3), at + Vector3(at.x * 0.3, tall * 0.25, at.z * 0.22), SHARD_ROSE if i % 4 == 1 else SHARD_LIGHT.darkened(0.06 * (i % 3)), Vector3(at.z * 0.5, a, -at.x * 0.6), SoftShape.BLOCK, 0.15, 1.0))
	for side: float in [-1.0, 1.0]:  # (a brow of crystal, that it runs with)
		spikes.append(_s(Vector3(0.26, 0.8, 0.26), Vector3(side * 0.24, 1.05, -1.62), SHARD_LIGHT, Vector3(-1.0, 0, side * 0.2), SoftShape.BLOCK, 0.1, 1.0))
	_body.add_child(_part(spikes))
	for z: float in [-0.55, 0.8]:
		for side: float in [-1.0, 1.0]:
			_leg(Vector3(side * 0.62, 0.55, z), [_s(Vector3(0.44, 0.72, 0.5), Vector3(0, -0.18, 0), HIDE.darkened(0.1)), _s(Vector3(0.48, 0.2, 0.56), Vector3(0, -0.46, -0.06), HIDE.lightened(0.1))])


func _build_cinder() -> void:
	_body.add_child(_part([_s(Vector3(0.74, 0.66, 0.74), Vector3(0, 0.55, 0), CRUST), _s(Vector3(0.4, 0.34, 0.36), Vector3(0.2, 0.8, 0.16), CRUST.lightened(0.07)), _s(Vector3(0.36, 0.3, 0.4), Vector3(-0.24, 0.72, 0.12), CRUST.lightened(0.04)),
		_s(Vector3(0.16, 0.34, 0.16), Vector3(0.17, 0.98, -0.1), CRUST, Vector3(0.2, 0, -0.35), SoftShape.BLOCK, 0.2, 1.0), _s(Vector3(0.16, 0.34, 0.16), Vector3(-0.17, 0.98, -0.1), CRUST, Vector3(0.2, 0, 0.35), SoftShape.BLOCK, 0.2, 1.0)]))
	_body.add_child(_part([_s(Vector3(0.78, 0.07, 0.78), Vector3(0, 0.5, 0), HEAT, Vector3(0.25, 0, 0.2)), _s(Vector3(0.07, 0.68, 0.76), Vector3(0.12, 0.55, 0), HEAT.lightened(0.2), Vector3(0, 0.3, 0.3)), _s(Vector3(0.3, 0.09, 0.1), Vector3(0, 0.42, -0.36), HEAT.lightened(0.35))], true))
	_eyes(Vector3(0.15, 0.66, -0.33), 0.6)
	for side: float in [-1.0, 1.0]:
		_leg(Vector3(side * 0.2, 0.3, 0), [_s(Vector3(0.2, 0.34, 0.24), Vector3(0, -0.12, -0.02), CRUST)])
	var sparks := CPUParticles3D.new()
	sparks.amount = 14
	sparks.lifetime = 0.9
	sparks.local_coords = false
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.35
	sparks.gravity = Vector3(0, 1.6, 0)
	sparks.initial_velocity_max = 0.5
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * 0.05
	sparks.mesh = bit
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = HEAT.lightened(0.2)
	sparks.material_override = mat
	sparks.position.y = 0.6
	_body.add_child(sparks)


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var ease := 1.0 - exp(-delta * 13.0)
	var fast := 0.0 if _was == Vector3.INF or delta <= 0.0 else _was.distance_to(position) / delta
	_was = position
	var mine: Color = LOOKS[kind]
	_eye_mat.albedo_color = (mine if act != "reel" else mine.darkened(0.6)).lerp(WARNS if kind != DeepFoes.CINDER else Color.WHITE, 1.0 if act == "go" else aim)
	var goes := clampf(fast / 4.0, 0.0, 1.0)
	var u := clampf(t / maxf(CrystalFight.num(kind, "go_seconds"), 0.1), 0.0, 1.0) if act == "go" else 0.0
	var run := sin(_time * (11.0 if kind == DeepFoes.SHARDBACK else 19.0))
	for i in _legs.size():
		var to := (run if i % 2 == 0 else -run) * 0.55 * goes
		if kind == DeepFoes.HOPPER and i in [0, 3]:  # (its great hind legs)
			to = 0.45 * aim if act == "aim" else -0.9 * sin(u * PI) if act == "go" else 0.12 * run * goes
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, to, ease)
	var leap := 1.5 if kind == DeepFoes.HOPPER else 0.7 if kind == DeepFoes.CINDER else 0.0
	var hop := absf(run) * (0.16 if kind == DeepFoes.HOPPER else 0.1 if kind == DeepFoes.CINDER else 0.03) * goes
	_body.position.y = lerpf(_body.position.y, leap * 4.0 * u * (1.0 - u) if act == "go" else hop - 0.16 * aim, 1.0 - exp(-delta * 24.0))
	var head := 0.0
	if kind == DeepFoes.SHARDBACK:
		head = -0.14 * aim if act == "aim" else -0.2 if act == "go" else 0.16 * sin(_time * 6.0) if act == "reel" else 0.0
	elif act == "go":
		head = 0.45 * (1.0 - 2.0 * u)
	_body.rotation.x = lerpf(_body.rotation.x, head, ease)
	_body.rotation.z = lerpf(_body.rotation.z, (0.22 * sin(_time * 5.0) if kind == DeepFoes.SHARDBACK else 0.55) if act == "reel" else 0.02 * sin(_time * 55.0) * aim, ease)
	if _feelers != null:
		_feelers.rotation = Vector3(0.16 * sin(_time * 2.7) - 0.4 * aim, 0.2 * sin(_time * 1.9), 0)
