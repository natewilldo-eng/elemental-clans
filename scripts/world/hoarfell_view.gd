class_name HoarfellView
extends Node3D
## S25-1: Hoarfell as one sees and hears it: snow that drives past on the wind, the fires of the camps, the winds there and back, and the cold light.
## Only looks, on each peer.

const LANE := preload("res://scripts/world/wind_lane.gdshader")
const FLAKES := 700
## From so far away one begins to notice the mountain.
const FAR := 170.0

var world_seed := 0
var camera: Callable
var daylight: Callable
## How much of its cold light there is where the camera is (DayNight.frost).
var amount := 0.0
var _snow := GPUParticles3D.new()
var _wind := AudioStreamPlayer.new()
var _lanes: Array[MeshInstance3D] = []
var _lane_mat := ShaderMaterial.new()
var _fires := Node3D.new()


func setup(p_seed: int) -> void:
	world_seed = p_seed
	_snow.amount = FLAKES
	_snow.lifetime = 2.6
	_snow.preprocess = 2.0
	_snow.local_coords = false
	_snow.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(20, 9, 20)
	m.direction = Vector3(1, -0.25, 0.35)
	m.spread = 14.0
	m.initial_velocity_min = 5.0
	m.initial_velocity_max = 10.0
	m.gravity = Vector3(0, -1.6, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.4
	m.turbulence_noise_scale = 3.0
	m.scale_min = 0.5
	m.scale_max = 1.5
	_snow.process_material = m
	var flake := QuadMesh.new()
	flake.size = Vector2(0.05, 0.05)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.94, 0.97, 1.0, 0.85)
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	white.roughness = 1.0
	flake.material = white
	_snow.draw_pass_1 = flake
	_snow.emitting = false
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_snow)
	_wind.stream = WindSound.make_stream()
	_wind.volume_db = -60.0
	add_child(_wind)
	_lane_mat.shader = LANE
	for l: Dictionary in Hoarfell.lanes(world_seed):
		var way := MeshInstance3D.new()
		way.mesh = StormView.make_lane(l.points)
		way.material_override = _lane_mat
		way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(way)
		_lanes.append(way)
	add_child(_fires)
	for f: Vector3i in Hoarfell.fires(world_seed):
		_fires.add_child(_fire(Vector3(f) + Vector3(0.5, 1.0, 0.5)))


## Flames and sparks on a camp's hearth, and their light.
func _fire(at: Vector3) -> Node3D:
	var out := Node3D.new()
	out.position = at
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.66, 0.34)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.position.y = 0.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 60.0
	out.add_child(lamp)
	var flames := CPUParticles3D.new()
	flames.amount = 26
	flames.lifetime = 0.9
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.26
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.gravity = Vector3(0.5, 1.6, 0.2)
	flames.initial_velocity_min = 0.5
	flames.initial_velocity_max = 1.3
	flames.scale_amount_min = 0.6
	flames.scale_amount_max = 1.3
	var thin := Curve.new()
	thin.add_point(Vector2(0, 1))
	thin.add_point(Vector2(1, 0))
	flames.scale_amount_curve = thin
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1.0, 0.9, 0.5), Color(1.0, 0.5, 0.16), Color(0.7, 0.2, 0.1)])
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	flames.color_ramp = ramp
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.3
	ball.radial_segments = 6
	ball.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	ball.material = mat
	flames.mesh = ball
	flames.visibility_range_end = 90.0
	out.add_child(flames)
	return out


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := cam.global_position
	var far := Vector2(at.x, at.z).distance_to(Hoarfell.center(world_seed))
	var here := (1.0 - smoothstep(Hoarfell.REACH - 20.0, Hoarfell.REACH + 25.0, far)) * (1.0 - smoothstep(Hoarfell.TOP + 30.0, Hoarfell.TOP + 60.0, at.y))
	if Hoarfell.calm:  # (S25-3: the beacon burns)
		here *= 0.3
	amount = move_toward(amount, here, delta * 0.5)
	_snow.amount_ratio = 0.35 if Hoarfell.calm else 1.0
	_snow.emitting = amount > 0.2 and at.y > TerrainGenerator.SEA_LEVEL
	_snow.global_position = at + Vector3(-9, 3, -3)
	_wind.volume_db = lerpf(_wind.volume_db, lerpf(-50.0, -17.0, amount), 1.0 - exp(-delta * 2.0))
	if amount > 0.05 and not _wind.playing:
		_wind.play()
	elif amount <= 0.0 and _wind.playing:
		_wind.stop()
	_fires.visible = far < FAR
	for l in _lanes:
		l.visible = Bellhaven.freed and far < 520.0
	_lane_mat.set_shader_parameter("day", daylight.call() if daylight.is_valid() else 1.0)
