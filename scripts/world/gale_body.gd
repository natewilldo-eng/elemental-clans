class_name GaleBody
extends CrystalBody
## S23-4: the Stormwright's walking machine (GaleWalker) as you see it: a brass barrel on two heavy legs, with a great fan on its back, a rod
## for the lightning, a lamp in front that turns gold before it strikes, and the man himself on top, in his coat full of tools. Only looks.

const BRASS := Color("#b98a42")
const IRON := Color("#4b4c57")
const COPPER := Color("#a35a3a")
const COAT := Color("#5b4630")
const SIZE := 1.25

var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _torso := Node3D.new()
var _fan := Node3D.new()
var _rod := Node3D.new()
var _man: Node3D
var _tip: MeshInstance3D
var _ring: MeshInstance3D
var _plates: Array[Node3D] = []
var _steps := 0.0
var _last := Vector3.ZERO

static var _metal: StandardMaterial3D


static func metal() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.vertex_color_use_as_albedo = true
		_metal.vertex_color_is_srgb = true
		_metal.metallic = 0.35
		_metal.roughness = 0.42
	return _metal


static func _part(shapes: Array, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = SoftShape.mesh(shapes)
	m.material_override = mat
	return m


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, shape := SoftShape.BLOCK, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, shape, top, bottom)


## The Stormwright from the feet up, about as tall as a player: grey hair on end, goggles, a leather coat hung with tools.
static func make_man() -> Node3D:
	var skin := Color("#d9ab8a")
	var hair := Color("#c9c6bf")
	var shapes: Array = [
		_s(Vector3(0.17, 0.75, 0.2), Vector3(-0.12, 0.38, 0), Color("#3b3630"), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.17, 0.75, 0.2), Vector3(0.12, 0.38, 0), Color("#3b3630"), Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.2, 0.16, 0.32), Vector3(-0.12, 0.08, -0.05), Color("#231d19")), _s(Vector3(0.2, 0.16, 0.32), Vector3(0.12, 0.08, -0.05), Color("#231d19")),
		_s(Vector3(0.54, 0.7, 0.34), Vector3(0, 1.05, 0), COAT, Vector3.ZERO, Vector2(0.6, 0.8), 1.0, 0.9), _s(Vector3(0.62, 0.5, 0.42), Vector3(0, 0.66, 0.03), COAT.darkened(0.08), Vector3.ZERO, Vector2(0.35, 0.85), 0.8, 1.0),
		_s(Vector3(0.12, 0.6, 0.02), Vector3(0, 1.05, -0.17), Color("#d8c9a4")), _s(Vector3(0.58, 0.07, 0.38), Vector3(0, 0.84, 0), Color("#2d2119"), Vector3.ZERO, Vector2(0.5, 0.8)),
		_s(Vector3(0.62, 0.15, 0.37), Vector3(0, 1.34, 0.01), COAT.lightened(0.1), Vector3.ZERO, Vector2(0.7, 0.8)),
		_s(Vector3(0.34, 0.38, 0.35), Vector3(0, 1.6, 0), skin, Vector3.ZERO, Vector2(0.88, 0.92)), _s(Vector3(0.07, 0.09, 0.09), Vector3(0, 1.58, -0.19), skin.darkened(0.05)),
		_s(Vector3(0.36, 0.2, 0.34), Vector3(0, 1.73, 0.05), hair), _s(Vector3(0.26, 0.06, 0.07), Vector3(0, 1.5, -0.17), hair, Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.37, 0.06, 0.37), Vector3(0, 1.66, 0), Color("#2d2119"), Vector3.ZERO, Vector2(0.5, 0.9))]
	for i in 9:  # (on end)
		var a := TAU * i / 9.0
		shapes.append(_s(Vector3(0.09, 0.24, 0.09), Vector3(sin(a) * 0.15, 1.82, 0.06 + cos(a) * 0.12), hair.darkened(0.04 * (i % 3)), Vector3(cos(a) * 0.7, 0, -sin(a) * 0.7), SoftShape.PILL, 0.3, 1.0))
	for side: float in [-1.0, 1.0]:
		shapes.append(_s(Vector3(0.12, 0.12, 0.07), Vector3(side * 0.08, 1.65, -0.17), BRASS, Vector3(PI / 2, 0, 0), SoftShape.DISC))
		shapes.append(_s(Vector3(0.08, 0.08, 0.05), Vector3(side * 0.08, 1.65, -0.2), Color("#9fe0e8"), Vector3(PI / 2, 0, 0), SoftShape.DISC))
		shapes.append(_s(Vector3(0.15, 0.5, 0.17), Vector3(side * 0.33, 1.14, -0.13), COAT.lightened(0.05), Vector3(0.7, 0, side * 0.2), SoftShape.PILL))
		shapes.append(_s(Vector3(0.14, 0.42, 0.14), Vector3(side * 0.33, 0.98, -0.36), COAT, Vector3(1.5, 0, 0), SoftShape.PILL))
		shapes.append(_s(Vector3(0.15, 0.15, 0.17), Vector3(side * 0.33, 0.98, -0.56), Color("#8a6b45")))
	# what hangs from his belt
	shapes.append_array([_s(Vector3(0.05, 0.28, 0.05), Vector3(-0.27, 0.7, -0.17), Color("#9a9aa2")), _s(Vector3(0.12, 0.08, 0.05), Vector3(-0.27, 0.57, -0.17), Color("#9a9aa2")), _s(Vector3(0.05, 0.24, 0.05), Vector3(0.25, 0.71, -0.19), Color("#8f3d2c")),
		_s(Vector3(0.11, 0.1, 0.06), Vector3(0.25, 0.83, -0.19), IRON), _s(Vector3(0.16, 0.16, 0.05), Vector3(0.12, 0.72, -0.21), BRASS, Vector3(PI / 2, 0, 0), SoftShape.DISC)])
	var out := Node3D.new()
	out.add_child(_part(shapes, HeldTool._material()))
	return out


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	var all := Node3D.new()
	all.scale = Vector3.ONE * SIZE
	add_child(all)
	all.add_child(_torso)
	_torso.position.y = 1.35
	_torso.add_child(_part([_s(Vector3(1.35, 1.25, 1.25), Vector3(0, 0.55, 0), BRASS, Vector3.ZERO, Vector2(0.45, 0.9), 0.86, 0.9),
		_s(Vector3(1.42, 0.14, 1.32), Vector3(0, 0.2, 0), IRON, Vector3.ZERO, SoftShape.DISC), _s(Vector3(1.36, 0.14, 1.26), Vector3(0, 0.92, 0), IRON, Vector3.ZERO, SoftShape.DISC),
		_s(Vector3(1.5, 0.22, 0.5), Vector3(0, -0.08, 0), IRON), _s(Vector3(0.55, 0.55, 0.16), Vector3(0, 0.55, -0.6), IRON, Vector3(PI / 2, 0, 0) * 0.0, SoftShape.BALL),
		_s(Vector3(0.2, 0.7, 0.2), Vector3(0.42, 1.2, 0.35), COPPER, Vector3(0.15, 0, -0.2), SoftShape.PILL), _s(Vector3(0.2, 0.7, 0.2), Vector3(-0.42, 1.2, 0.35), COPPER, Vector3(0.15, 0, 0.2), SoftShape.PILL),
		_s(Vector3(0.95, 0.4, 0.12), Vector3(0, 1.22, -0.45), COPPER, Vector3(-0.2, 0, 0)), _s(Vector3(0.9, 0.7, 0.14), Vector3(0, 1.4, 0.45), COPPER.darkened(0.2))], metal()))
	for side: float in [-1.0, 1.0]:  # plates that spring off as it breaks, and its two fists
		for k in 2:
			var plate := _part([_s(Vector3(0.18, 0.62, 0.7), Vector3(side * 0.68, 0.28 + 0.55 * k, -0.08), COPPER if k == 0 else BRASS.lightened(0.1), Vector3(0, 0, side * (-0.12 if k == 0 else 0.12)))], metal())
			_torso.add_child(plate)
			_plates.append(plate)
		_torso.add_child(_part([_s(Vector3(0.42, 0.42, 0.42), Vector3(side * 0.88, 0.85, 0), IRON, Vector3.ZERO, SoftShape.BALL), _s(Vector3(0.22, 0.75, 0.22), Vector3(side * 1.02, 0.52, -0.16), COPPER, Vector3(0.45, 0, side * 0.12), SoftShape.PILL),
			_s(Vector3(0.44, 0.5, 0.44), Vector3(side * 1.06, 0.12, -0.42), BRASS.darkened(0.1), Vector3(0.6, 0, 0))], metal()))
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.42, 1.32, 0)
		all.add_child(hip)
		hip.add_child(_part([_s(Vector3(0.4, 0.85, 0.46), Vector3(0, -0.34, 0), BRASS.darkened(0.12), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.48, 0.3, 0.3), Vector3(0, -0.68, 0), IRON, Vector3(0, 0, PI / 2), SoftShape.DISC)], metal()))
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.68, 0)
		hip.add_child(knee)
		knee.add_child(_part([_s(Vector3(0.34, 0.62, 0.4), Vector3(0, -0.28, 0), COPPER), _s(Vector3(0.62, 0.24, 0.95), Vector3(0, -0.53, -0.12), IRON, Vector3.ZERO, Vector2(0.45, 0.6), 0.75, 1.0)], metal()))
		_legs.append(hip)
		_shins.append(knee)
	_fan.position = Vector3(0, 0.75, 0.78)
	_torso.add_child(_fan)
	var blades: Array = [_s(Vector3(0.3, 0.3, 0.3), Vector3.ZERO, IRON, Vector3.ZERO, SoftShape.BALL)]
	for i in 6:
		var a := TAU * i / 6.0
		blades.append(_s(Vector3(0.36, 0.95, 0.07), Vector3(-sin(a) * 0.6, cos(a) * 0.6, 0), Color("#d8d3c4") if i % 2 == 0 else COPPER, Vector3(0, 0.0, a), Vector2(0.5, 0.7), 1.0, 0.45))
	_fan.add_child(_part(blades, metal()))
	var hoop := TorusMesh.new()
	hoop.inner_radius = 1.08
	hoop.outer_radius = 1.2
	hoop.rings = 26
	hoop.ring_segments = 6
	var cage := MeshInstance3D.new()
	cage.mesh = hoop
	cage.rotation.x = PI / 2
	cage.position = _fan.position
	cage.material_override = StandardMaterial3D.new()
	(cage.material_override as StandardMaterial3D).albedo_color = IRON
	_torso.add_child(cage)
	_rod.position = Vector3(0.62, 1.05, 0.25)
	_torso.add_child(_rod)
	_rod.add_child(_part([_s(Vector3(0.12, 2.3, 0.12), Vector3(0, 1.15, 0), IRON, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.34, 0.1, 0.34), Vector3(0, 1.6, 0), COPPER, Vector3.ZERO, SoftShape.DISC),
		_s(Vector3(0.26, 0.1, 0.26), Vector3(0, 1.85, 0), COPPER, Vector3.ZERO, SoftShape.DISC)], metal()))
	_tip = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	_tip.mesh = ball
	StormBody._make_materials()
	_tip.material_override = StormBody._spark
	_tip.position.y = 2.4
	_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rod.add_child(_tip)
	_man = make_man()
	_man.position = Vector3(0, 0.62, 0.05)
	_torso.add_child(_man)
	remove_child(_eye)
	_torso.add_child(_eye)
	_eye.position = Vector3(0, 0.55, -0.7)
	_ring = CrystalBody.ring(GaleWalker.DRAWS)  # (lightning in here goes into the rod)
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(StormBody.SPARK, 0.7)
	_ring.position.y = 0.14
	_ring.visible = false
	add_child(_ring)
	_last = position


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var ease := 1.0 - exp(-delta * 10.0)
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	_steps += clampf(moved, 0.0, 0.6) * 2.1
	var swing := sin(_steps) * (0.55 if act in ["stalk", "go"] else 0.0)
	var low := 0.35 if act == "reel" else 0.22 if act == "rest" else 0.15 * clampf(t / 0.6, 0.0, 1.0) if act in ["aim", "jump"] and t < 0.65 else 0.0
	if act == "jump" and t >= 0.65:
		swing = 0.3
	for i in 2:
		var way := swing * (1.0 if i == 0 else -1.0)
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, way + low * 1.6, ease)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, -maxf(-way, 0.0) * 1.1 - low * 2.6, ease)
	_torso.position.y = lerpf(_torso.position.y, 1.35 - low * 0.8 + absf(sin(_steps)) * 0.07, ease)
	var lean := -0.35 if act == "go" else 0.22 * clampf(t, 0.0, 1.0) if act == "aim" else 0.42 if act == "reel" else 0.0
	_torso.rotation.x = lerpf(_torso.rotation.x, lean, ease)
	_torso.rotation.z = lerpf(_torso.rotation.z, sin(_time * 13.0) * 0.07 if act == "reel" else sin(_steps) * 0.06, ease)
	_fan.rotation.z += delta * (26.0 if act == "gale" else 1.0 if act in ["reel", "rest"] else 5.0)
	_rod.scale.y = lerpf(_rod.scale.y, 1.35 if act == "rod" else 0.42, 1.0 - exp(-delta * 7.0))
	_tip.scale = Vector3(1, 1.0 / maxf(_rod.scale.y, 0.2), 1) * (0.7 + (0.35 * t + 0.25 * sin(_time * 24.0) if act == "rod" else 0.0))
	_ring.visible = act == "rod"
	_man.rotation.x = 0.25 * sin(_time * 9.0) if act == "reel" else 0.0
	_man.position.y = 0.62 + (absf(sin(_time * 7.0)) * 0.05 if act in ["rod", "gale"] else 0.0)
	if act == "reel":
		_eye_mat.albedo_color = Color(0.25, 0.2, 0.2)
	elif act in ["gale", "rod", "jump"]:
		_eye_mat.albedo_color = WARNS
	for i in _plates.size():
		_plates[i].visible = float(s.whole) > 0.8 - 0.22 * i
