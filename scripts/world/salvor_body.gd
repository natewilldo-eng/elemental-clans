class_name SalvorBody
extends CrystalBody
## S24-3: the Salvor's things as you see them (Salvor): the iron crab as big as a house, with a furnace for a mouth, a stack on its back, two
## claws that could lift a boat, and the man himself under a dome of glass on top; his grapnels in the glass of the city; and his powder kegs.
## Only looks. What it is about to do can be seen: lamps go from sea green to gold, the furnace glows, the claw is raised.

const RUST := Color("#8a4630")
const IRON := Color("#3f444d")
const BRASS := Color("#b98a42")
const CANVAS := Color("#8d8560")
const FIRE := Color(1.0, 0.55, 0.2)
const SIZE := 1.5
const LAMP := Color(0.45, 1.0, 0.8)

var _hull := Node3D.new()
var _claws: Array[Node3D] = []
var _pincers: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _jaws: Array[Node3D] = []
var _plates: Array[Node3D] = []
var _man: Node3D
var _fire: MeshInstance3D
var _fire_light: OmniLight3D
var _lamps: Array[MeshInstance3D] = []
var _smoke: CPUParticles3D
var _steps := 0.0
var _last := Vector3.ZERO
var _claw_aim := Vector3.INF

static var _ball: SphereMesh


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, shape := SoftShape.BLOCK, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, shape, top, bottom)


static func _part(shapes: Array) -> MeshInstance3D:
	return GaleBody._part(shapes, GaleBody.metal())


static func _glow(color: Color, size: float) -> MeshInstance3D:
	return DeepPlacesView._glow(color, size)


## The Salvor from the feet up: broad, in a patched canvas diving suit with a brass collar, a grey beard, and a cap pushed back.
static func make_man() -> Node3D:
	var skin := Color("#c99a7c")
	var beard := Color("#a9a49a")
	var shapes: Array = [
		_s(Vector3(0.24, 0.75, 0.26), Vector3(-0.15, 0.38, 0), CANVAS.darkened(0.15), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.24, 0.75, 0.26), Vector3(0.15, 0.38, 0), CANVAS.darkened(0.15), Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.28, 0.18, 0.42), Vector3(-0.15, 0.09, -0.05), IRON), _s(Vector3(0.28, 0.18, 0.42), Vector3(0.15, 0.09, -0.05), IRON),
		_s(Vector3(0.72, 0.78, 0.5), Vector3(0, 1.03, 0), CANVAS, Vector3.ZERO, Vector2(0.6, 0.8), 0.95, 1.0), _s(Vector3(0.74, 0.1, 0.52), Vector3(0, 0.76, 0), Color("#3a2a1e"), Vector3.ZERO, Vector2(0.5, 0.8)),
		_s(Vector3(0.18, 0.16, 0.04), Vector3(0.17, 1.02, -0.25), RUST.lightened(0.2), Vector3(0, 0, 0.2)), _s(Vector3(0.15, 0.15, 0.04), Vector3(-0.2, 0.93, -0.25), Color("#5e6a70"), Vector3(0, 0, -0.3)),
		_s(Vector3(0.66, 0.16, 0.56), Vector3(0, 1.42, 0), BRASS, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.1, 0.1, 0.06), Vector3(0.18, 1.44, -0.24), BRASS.lightened(0.25)), _s(Vector3(0.1, 0.1, 0.06), Vector3(-0.18, 1.44, -0.24), BRASS.lightened(0.25)),
		_s(Vector3(0.38, 0.42, 0.38), Vector3(0, 1.68, 0), skin, Vector3.ZERO, Vector2(0.88, 0.92)), _s(Vector3(0.1, 0.1, 0.1), Vector3(0, 1.68, -0.2), skin.darkened(0.12)),
		_s(Vector3(0.38, 0.26, 0.26), Vector3(0, 1.54, -0.09), beard, Vector3.ZERO, Vector2(0.8, 0.9), 1.0, 0.7), _s(Vector3(0.24, 0.07, 0.08), Vector3(0, 1.62, -0.19), beard.lightened(0.1), Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.42, 0.13, 0.42), Vector3(0, 1.88, 0.05), Color("#2f3a4a"), Vector3(-0.2, 0, 0), Vector2(0.6, 0.9)), _s(Vector3(0.3, 0.04, 0.16), Vector3(0, 1.89, -0.2), Color("#20262f"), Vector3(0.25, 0, 0))]
	for side: float in [-1.0, 1.0]:
		shapes.append(_s(Vector3(0.055, 0.06, 0.04), Vector3(side * 0.085, 1.74, -0.18), Color("#1d1a1a")))
		shapes.append(_s(Vector3(0.12, 0.035, 0.05), Vector3(side * 0.09, 1.79, -0.18), beard, Vector3(0, 0, side * -0.3)))  # (he frowns)
		shapes.append(_s(Vector3(0.21, 0.52, 0.23), Vector3(side * 0.43, 1.12, -0.12), CANVAS.lightened(0.05), Vector3(0.7, 0, side * 0.2), SoftShape.PILL))
		shapes.append(_s(Vector3(0.18, 0.42, 0.18), Vector3(side * 0.4, 0.98, -0.38), CANVAS, Vector3(1.5, 0, 0), SoftShape.PILL))
		shapes.append(_s(Vector3(0.2, 0.2, 0.22), Vector3(side * 0.38, 0.98, -0.6), Color("#5a3b28")))
	var out := Node3D.new()
	out.add_child(GaleBody._part(shapes, HeldTool._material()))
	return out


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_hull.scale = Vector3.ONE * (SIZE if kind == Salvor.KIND else 1.0)
	add_child(_hull)
	match kind:
		Salvor.CLAMP:
			_build_clamp()
		Salvor.KEG:
			_build_keg()
		_:
			_build_crab()
	_last = position


func _build_clamp() -> void:
	_hull.add_child(_part([_s(Vector3(0.36, 1.3, 0.36), Vector3(0, 0.9, 0), IRON, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.7, 0.26, 0.7), Vector3(0, 0.5, 0), RUST, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.5, 0.5, 0.16), Vector3(0, 1.7, 0), IRON.lightened(0.15), Vector3(PI / 2, 0, 0) * 0.0, SoftShape.BALL)]))
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.y = TAU * i / 4.0
		arm.position.y = 0.55
		_hull.add_child(arm)
		arm.add_child(_part([_s(Vector3(0.24, 0.24, 0.85), Vector3(0, 0.1, -0.5), RUST, Vector3(0.35, 0, 0)), _s(Vector3(0.2, 0.75, 0.24), Vector3(0, -0.2, -0.95), IRON, Vector3(-0.25, 0, 0), SoftShape.BLOCK, 1.0, 0.25)]))
		_legs.append(arm)
	_eye.reparent(_hull, false)
	_eye.position = Vector3(0, 1.15, 0)
	_eye.scale = Vector3.ONE * 2.4
	_fire_light = _omni(LAMP, 9.0, 1.0)
	_fire_light.position.y = 1.3
	_hull.add_child(_fire_light)


func _build_keg() -> void:
	var shapes: Array = [_s(Vector3(0.8, 1.0, 0.8), Vector3(0, 0.5, 0), Color("#7a5232"), Vector3.ZERO, Vector2(0.35, 0.95))]
	for y: float in [0.18, 0.5, 0.82]:
		shapes.append(_s(Vector3(0.86, 0.08, 0.86), Vector3(0, y, 0), IRON, Vector3.ZERO, SoftShape.DISC))
	for i in 6:
		var a := TAU * i / 6.0
		shapes.append(_s(Vector3(0.12, 0.12, 0.24), Vector3(sin(a) * 0.48, 0.5, cos(a) * 0.48), RUST.lightened(0.15), Vector3(0, a, 0)))
	_hull.add_child(_part(shapes))
	_eye.reparent(_hull, false)
	_eye.position = Vector3(0, 1.1, 0)
	_fire_light = _omni(Color(1.0, 0.3, 0.2), 6.0, 0.8)
	_fire_light.position.y = 1.4
	_hull.add_child(_fire_light)


static func _omni(color: Color, reach: float, energy: float) -> OmniLight3D:
	return DeepPlacesView._omni(color, reach, energy)


func _build_crab() -> void:
	var shapes: Array = [
		_s(Vector3(3.5, 1.5, 2.7), Vector3(0, 0.35, 0.1), RUST, Vector3.ZERO, Vector2(0.75, 0.85), 0.72, 1.0),  # its shell
		_s(Vector3(3.62, 0.24, 2.8), Vector3(0, -0.28, 0.1), IRON, Vector3.ZERO, Vector2(0.75, 0.8)),
		_s(Vector3(3.1, 0.6, 2.3), Vector3(0, -0.5, 0.05), IRON.darkened(0.2), Vector3.ZERO, Vector2(0.75, 0.8), 1.0, 0.8),
		_s(Vector3(0.5, 1.5, 0.5), Vector3(-0.9, 1.35, 0.75), IRON, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.66, 0.18, 0.66), Vector3(-0.9, 2.08, 0.75), BRASS, Vector3.ZERO, SoftShape.DISC),  # the stack
		_s(Vector3(1.1, 1.0, 1.0), Vector3(0.85, 1.05, 0.75), BRASS.darkened(0.15), Vector3.ZERO, Vector2(0.9, 0.5)),  # a boiler
		_s(Vector3(1.5, 0.34, 1.5), Vector3(0, 1.1, -0.35), BRASS, Vector3.ZERO, SoftShape.DISC),  # where he stands
		_s(Vector3(1.9, 1.05, 0.4), Vector3(0, 0.0, -1.32), IRON, Vector3.ZERO, Vector2(0.6, 0.7))]
	for i in 9:  # rivets along its rim
		var a := (i - 4) * 0.36
		shapes.append(_s(Vector3(0.14, 0.14, 0.14), Vector3(sin(a) * 1.78, 0.0, 0.1 - cos(a) * 1.4), BRASS, Vector3.ZERO, SoftShape.BALL))
	_hull.add_child(_part(shapes))
	_hull.position.y = 2.1
	for i in 5:  # plates that spring off as it breaks
		var a := (i - 2) * 0.75
		var plate := _part([_s(Vector3(1.0, 0.16, 1.05), Vector3(sin(a) * 1.05, 0.98 - 0.1 * absf(i - 2), 0.55 + cos(a) * 0.35), RUST.lightened(0.06 * (i % 2 + 1)), Vector3(0.25, 0, -sin(a) * 0.5), Vector2(0.4, 0.6))])
		_hull.add_child(plate)
		_plates.append(plate)
	# the furnace, and the two halves of its door
	_fire = _glow(FIRE, 0.62)
	_fire.scale = Vector3(1.0, 0.62, 0.35)
	_fire.position = Vector3(0, 0.0, -1.46)
	_hull.add_child(_fire)
	_fire_light = _omni(FIRE, 13.0, 0.0)
	_fire_light.position = Vector3(0, 0.0, -2.0)
	_hull.add_child(_fire_light)
	for side: float in [-1.0, 1.0]:
		var door := Node3D.new()
		door.position = Vector3(side * 0.72, 0, -1.55)
		_hull.add_child(door)
		var bars: Array = [_s(Vector3(0.72, 0.86, 0.16), Vector3(-side * 0.36, 0, 0), IRON.lightened(0.08), Vector3.ZERO, SoftShape.BLOCK)]
		for k in 3:
			bars.append(_s(Vector3(0.16, 0.24, 0.16), Vector3(-side * 0.68, -0.28 + 0.28 * k, -0.06), Color("#c9c4b4"), Vector3(0, 0, side * PI / 2), SoftShape.BLOCK, 0.2, 1.0))
		door.add_child(_part(bars))
		_jaws.append(door)
		# a lamp on a stalk
		_hull.add_child(_part([_s(Vector3(0.12, 0.8, 0.12), Vector3(side * 1.05, 1.0, -0.95), IRON, Vector3(0.2, 0, -side * 0.2), SoftShape.PILL), _s(Vector3(0.44, 0.44, 0.3), Vector3(side * 1.13, 1.42, -1.05), BRASS, Vector3.ZERO, SoftShape.BALL)]))
		var lamp := _glow(LAMP, 0.2)
		lamp.position = Vector3(side * 1.13, 1.42, -1.2)
		_hull.add_child(lamp)
		_lamps.append(lamp)
		# a claw
		var arm := Node3D.new()
		arm.position = Vector3(side * 1.75, 0.0, -0.75)
		_hull.add_child(arm)
		arm.add_child(_part([_s(Vector3(0.62, 0.62, 0.62), Vector3.ZERO, BRASS.darkened(0.1), Vector3.ZERO, SoftShape.BALL), _s(Vector3(0.42, 0.42, 1.2), Vector3(side * 0.2, 0.05, -0.55), IRON, Vector3(0, -side * 0.35, 0), SoftShape.BLOCK),
			_s(Vector3(0.95, 0.82, 1.15), Vector3(side * 0.3, 0.1, -1.55), RUST.lightened(0.08), Vector3.ZERO, Vector2(0.7, 0.8)), _s(Vector3(0.98, 0.16, 0.3), Vector3(side * 0.3, 0.1, -1.2), BRASS)]))
		for j: float in [-1.0, 1.0]:
			var pincer := Node3D.new()
			pincer.position = Vector3(side * 0.3 + j * 0.28, 0.1, -2.05)
			arm.add_child(pincer)
			pincer.add_child(_part([_s(Vector3(0.36, 0.5, 1.2), Vector3(j * 0.1, 0, -0.45), IRON.lightened(0.05), Vector3(0, j * 0.22, 0), SoftShape.BLOCK, 1.0, 1.0), _s(Vector3(0.24, 0.34, 0.55), Vector3(-j * 0.04, 0, -1.05), IRON, Vector3(0, j * 0.62, 0))]))
			_pincers.append(pincer)
		_claws.append(arm)
		for i in 4:  # and four legs
			var hip := Node3D.new()
			hip.position = Vector3(side * 1.5, -0.35, -0.55 + 0.55 * i)
			hip.rotation.y = side * (0.5 - 0.33 * i)
			_hull.add_child(hip)
			hip.add_child(_part([_s(Vector3(1.35, 0.32, 0.34), Vector3(side * 0.6, 0.28, 0), IRON.lightened(0.05), Vector3(0, 0, side * 0.42), SoftShape.BLOCK), _s(Vector3(0.38, 0.38, 0.38), Vector3(side * 1.18, 0.54, 0), BRASS.darkened(0.1), Vector3.ZERO, SoftShape.BALL)]))
			var shin := Node3D.new()
			shin.position = Vector3(side * 1.18, 0.54, 0)
			hip.add_child(shin)
			shin.add_child(_part([_s(Vector3(0.28, 1.75, 0.3), Vector3(side * 0.18, -0.82, 0), RUST, Vector3(0, 0, side * 0.2), SoftShape.BLOCK, 1.0, 0.35)]))
			_legs.append(hip)
			_feet.append(shin)
	_man = make_man()
	_man.position = Vector3(0, 1.15, -0.3)
	_man.scale = Vector3.ONE * 0.82
	_hull.add_child(_man)
	var glass := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 0.85
	dome.height = 2.0
	dome.radial_segments = 24
	dome.rings = 12
	glass.mesh = dome
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color = Color(0.7, 1.0, 0.95, 0.16)
	clear.roughness = 0.05
	clear.metallic_specular = 1.0
	glass.material_override = clear
	glass.position = Vector3(0, 1.98, -0.32)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hull.add_child(glass)
	var inside := _omni(Color(1.0, 0.85, 0.6), 3.0, 0.9)
	inside.position = Vector3(0, 2.7, -0.7)
	_hull.add_child(inside)
	_eye.visible = false
	_smoke = CPUParticles3D.new()
	_smoke.mesh = QuadMesh.new()
	var bubble := StandardMaterial3D.new()
	bubble.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bubble.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.albedo_color = Color(0.85, 1.0, 1.0, 0.7)
	bubble.albedo_texture = DeepPlacesView._bubble()
	_smoke.material_override = bubble
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.amount = 40
	_smoke.lifetime = 2.2
	_smoke.local_coords = false
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.3
	_smoke.direction = Vector3.UP
	_smoke.spread = 14.0
	_smoke.gravity = Vector3.ZERO
	_smoke.initial_velocity_min = 2.0
	_smoke.initial_velocity_max = 5.0
	_smoke.scale_amount_min = 0.12
	_smoke.scale_amount_max = 0.5
	_smoke.position = Vector3(-0.9, 2.2, 0.75)
	_hull.add_child(_smoke)


## Where its right claw is, from which the hook flies.
func claw() -> Vector3:
	return _claws[1].to_global(Vector3(0.3, 0.1, -2.2)) if _claws.size() > 1 else global_position


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var ease := 1.0 - exp(-delta * 10.0)
	match kind:
		Salvor.CLAMP:
			_show_clamp(act, t, ease)
		Salvor.KEG:
			var near := act == "aim"
			_eye_mat.albedo_color = Color(1.0, 0.95, 0.7) if near and fmod(t, 0.16) < 0.08 else Color(1.0, 0.25, 0.15)
			_fire_light.light_energy = 2.4 if near else 0.6 + 0.5 * sin(_time * 7.0)
			_hull.rotation = Vector3(0.25 * sin(_time * 1.7), _time * (9.0 if near else 0.9), 0.3 * sin(_time * 1.3))
			_hull.scale = Vector3.ONE * (1.0 + (0.12 * absf(sin(t * 26.0)) if near else 0.0))
		_:
			_show_crab(s, act, t, delta, ease)


func _show_clamp(act: String, t: float, ease: float) -> void:
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var loose := act == "rest"
	_eye_mat.albedo_color = LAMP.lerp(WARNS, aim) if not loose else LAMP.darkened(0.7)
	_eye.scale = Vector3.ONE * (2.6 + 0.8 * aim)
	_fire_light.light_color = LAMP.lerp(Color(1.0, 0.6, 0.25), aim)
	_fire_light.light_energy = 0.2 if loose else 1.0 + 3.0 * aim
	_hull.position = Vector3(sin(_time * 50.0), 0, cos(_time * 43.0)) * 0.05 * aim + Vector3(0, 0.45 if loose else 0.0, 0)
	_hull.rotation.z = lerpf(_hull.rotation.z, 0.35 * sin(_time * 3.0) if loose else 0.0, ease)
	for arm in _legs:
		arm.rotation.x = lerpf(arm.rotation.x, 0.55 if loose else -0.12 * aim, ease)


func _show_crab(s: Dictionary, act: String, t: float, delta: float, ease: float) -> void:
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	_steps += clampf(moved, 0.0, 0.7) * 1.5
	var walks := 1.0 if act in ["stalk", "go"] else 0.0
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	var open := act in ["rest", "reel"]
	for i in _legs.size():
		var side := -1.0 if i < 4 else 1.0
		var way := _steps + (i % 4) * PI * 0.5 + (0.0 if side < 0 else PI)
		_legs[i].rotation.y = lerpf(_legs[i].rotation.y, side * (0.5 - 0.33 * (i % 4)) + sin(way) * 0.32 * walks, ease)
		var lift := maxf(cos(way), 0.0) * 0.32 * walks + (0.55 if act == "jump" and t > 0.65 else 0.0)
		_legs[i].rotation.z = lerpf(_legs[i].rotation.z, side * (lift + (0.5 if act == "reel" else 0.24 if act == "rest" else 0.0)), ease)
		_feet[i].rotation.z = lerpf(_feet[i].rotation.z, side * (-0.5 if act == "reel" else 0.0), ease)
	var high := 1.15 if act == "reel" else 1.7 if act == "rest" else 1.5 if act == "jump" and t < 0.65 else 2.1 + 0.08 * sin(_steps * 2.0)
	_hull.position.y = lerpf(_hull.position.y, high, ease)
	_hull.rotation.x = lerpf(_hull.rotation.x, 0.2 * aim - (0.25 if act == "go" else 0.0) + (0.12 if act == "swallow" else 0.0), ease)
	_hull.rotation.z = lerpf(_hull.rotation.z, 0.14 * sin(_time * 5.0) if act == "reel" else 0.03 * sin(_steps), ease)
	# round and round in its whirlpool; and dizzy
	if act == "whirl":
		_hull.rotation.y += delta * 9.0 * smoothstep(0.0, 1.5, t)
	else:
		_hull.rotation.y = lerp_angle(_hull.rotation.y, 0.0, 1.0 - exp(-delta * 4.0))
	for i in _claws.size():
		var side := -1.0 if i == 0 else 1.0
		var up := 0.9 * aim if act == "aim" else -0.15 if act == "go" else -0.55 if open else 0.9 if act == "toss" else 0.2 + 0.1 * sin(_time * 1.6 + i * 2.0)
		var turn := 0.0
		if act == "whirl":
			turn = -side * 1.1
			up = 0.1
		elif act == "swallow":
			turn = -side * 0.75
			up = 0.3
		elif act == "hook" and i == 1:
			up = 0.0
			if _claw_aim.is_finite():
				var to := (_claw_aim - _claws[1].global_position).normalized() * global_basis.orthonormalized()
				up = asin(clampf(to.y, -1.0, 1.0))
				turn = atan2(-to.x, -to.z)
		_claws[i].rotation.x = lerpf(_claws[i].rotation.x, up, ease)
		_claws[i].rotation.y = lerpf(_claws[i].rotation.y, turn, ease)
	for i in _pincers.size():
		var j := -1.0 if i % 2 == 0 else 1.0
		var gap := 0.5 * aim if act == "aim" else 0.55 if act == "hook" and i > 1 else 0.05 if act == "go" else 0.22 + 0.14 * sin(_time * 2.2 + i)
		_pincers[i].rotation.y = lerpf(_pincers[i].rotation.y, -j * gap, ease)
	var fed := smoothstep(0.2, 0.9, t) if act == "swallow" else 0.0
	for i in _jaws.size():
		var side := -1.0 if i == 0 else 1.0
		_jaws[i].rotation.y = lerpf(_jaws[i].rotation.y, side * (1.9 * fed + (0.5 if act == "reel" else 0.0)), ease)
	_fire_light.light_energy = lerpf(_fire_light.light_energy, 5.0 * fed + 0.5 + 0.2 * sin(_time * 6.0), ease)
	_fire.scale = Vector3(1.0, 0.62, 0.35) * (1.0 + 0.25 * fed + 0.06 * sin(_time * 9.0))
	var light := LAMP if act in ["stalk", "rise", "sink"] else LAMP.darkened(0.75) if open else WARNS
	for l in _lamps:
		(l.material_override as StandardMaterial3D).albedo_color = light
	for i in _plates.size():
		_plates[i].visible = float(s.whole) > 0.85 - 0.18 * i
	_smoke.initial_velocity_max = 9.0 if act == "reel" else 5.0
	_man.rotation.y = lerp_angle(_man.rotation.y, 0.5 * sin(_time * 1.1), ease)
	_man.rotation.x = 0.22 * sin(_time * 10.0) if act == "reel" else 0.0
	_man.position.y = 1.15 + (absf(sin(_time * 8.0)) * 0.07 if act in ["toss", "whirl", "swallow"] else 0.0)
	if act != "hook":
		_claw_aim = Vector3.INF


## The hook will fly there.
func aims_at(at: Vector3) -> void:
	_claw_aim = at
