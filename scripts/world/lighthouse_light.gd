class_name LighthouseLight
extends Node3D
## S5-11: the great lamp of a lighthouse that has been lit again: a warm glow in its lamp room and two long
## beams sweeping round over the sea and the land, from dusk to dawn. Only looks: that the dark mist keeps
## away from the headland is DarkMist's (LightChooser.beacons).

## How far from a lit lighthouse the mist keeps (blocks).
const CLEAR := 60.0
const LENGTH := 100.0
const TURN_SECONDS := 16.0

## Callable() -> float: the hour of day.
var hour: Callable
## S14-2: where the lamp is turned while somebody holds it or the Mist Captain is about (ShipView), or ZERO; and how bright it burns then.
var held := Vector3.ZERO
var power := 1.0
var _turning: Node3D
var _mat: ShaderMaterial
var _glow: OmniLight3D
var _spots: Array[SpotLight3D] = []
var _cones: Array[MeshInstance3D] = []


func _ready() -> void:
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.85, 0.55)
	_glow.omni_range = 16.0
	add_child(_glow)
	_turning = Node3D.new()
	add_child(_turning)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/world/lighthouse_beam.gdshader")
	var mesh := CylinderMesh.new()
	mesh.top_radius = 5.5
	mesh.bottom_radius = 0.35
	mesh.height = LENGTH
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = _mat
	for side: float in [1.0, -1.0]:
		var cone := MeshInstance3D.new()
		cone.mesh = mesh
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.basis = Basis(Vector3.FORWARD, side * PI / 2.0)  # its length along x
		cone.position = Vector3(side * LENGTH * 0.5, -1.0, 0)
		_turning.add_child(cone)
		_cones.append(cone)
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.88, 0.62)
		spot.spot_range = 70.0
		spot.spot_angle = 9.0
		spot.spot_attenuation = 0.6
		spot.basis = Basis.looking_at(Vector3(side, -0.22, 0))
		spot.shadow_enabled = false
		_turning.add_child(spot)
		_spots.append(spot)
	_process(0.0)


func _process(delta: float) -> void:
	var on := GladeEffects.glow_at(float(hour.call())) if hour.is_valid() else 0.0
	var one := held != Vector3.ZERO
	# (Who stands at the lamp must see past its beam: there it begins outside the windows, and is thinner.)
	var cam := get_viewport().get_camera_3d() if one else null
	var inside := cam != null and cam.global_position.distance_to(global_position) < 8.0
	if one:
		on = 1.0
		_turning.basis = Basis.looking_at(held) * Basis(Vector3.UP, PI / 2.0)  # (its beam lies along +x)
	else:
		if absf(_turning.basis.x.y) > 0.001:
			_turning.rotation = Vector3(0, _turning.rotation.y, 0)
		_turning.rotation.y = fposmod(_turning.rotation.y + delta * TAU / TURN_SECONDS, TAU)
	for i in _cones.size():
		_cones[i].visible = i == 0 or not one
		_cones[i].position = Vector3([1.0, -1.0][i] * (LENGTH * 0.5 + (9.0 if inside else 0.0)), 0.0 if one else -1.0, 0)
		_spots[i].position.x = [1.0, -1.0][i] * (6.5 if inside else 0.0)
		_spots[i].visible = _cones[i].visible
		_spots[i].basis = Basis.looking_at(Vector3([1.0, -1.0][i], 0.0 if one else -0.22, 0))
	_turning.visible = on > 0.01
	_mat.set_shader_parameter("strength", on * ((0.9 if inside else 2.4) * power if one else 1.0))
	_glow.light_energy = (0.5 + 2.0 * on) * (0.5 * power if one else 1.0)
	for s in _spots:
		s.light_energy = 5.0 * on * (power if one else 1.0)
