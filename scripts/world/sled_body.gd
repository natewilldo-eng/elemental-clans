class_name SledBody
extends BoatBody
## S15-4: a sled as you see and hear it: a red board on wooden runners that curl up in front. It tips with the hill, which
## each peer works out from how it moves; at speed it throws up powder and hisses over the snow.

const PAINT := Color("#c63a30")
const RUNNER := Color("#8a5a34")
const POWDER_FROM := 4.0
const HISS_SECONDS := 2.0

var _tip := 0.0
var _was := Vector3.INF
var _powder: CPUParticles3D

static var _sled: ArrayMesh
static var _sled_mat: StandardMaterial3D
static var _hiss: AudioStreamWAV


func _ready() -> void:
	top_level = true
	if _sled_mat == null:
		_sled_mat = StandardMaterial3D.new()
		_sled_mat.vertex_color_use_as_albedo = true
		_sled_mat.vertex_color_is_srgb = true
		_sled_mat.roughness = 0.75
	var m := MeshInstance3D.new()
	m.mesh = _look()
	m.material_override = _sled_mat
	m.visibility_range_end = DRAW_DISTANCE
	add_child(m)
	_box = AnimatableBody3D.new()
	_box.sync_to_physics = false
	_box.collision_layer = JeepBody.LAYER
	_box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(_wide(), 0.3, 1.9 * _wide() / 0.75)
	shape.shape = b
	shape.position.y = 0.16
	_box.add_child(shape)
	add_child(_box)
	_sound = AudioStreamPlayer3D.new()
	_sound.max_distance = 35.0
	_sound.stream = hiss()
	add_child(_sound)
	_powder = CPUParticles3D.new()
	_powder.emitting = false
	_powder.amount = 36
	_powder.lifetime = 0.7
	_powder.local_coords = false
	_powder.position = Vector3(0, 0.08, 0.8)
	_powder.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_powder.emission_box_extents = Vector3(0.36, 0.02, 0.3)
	_powder.direction = Vector3(0, 1, 0.7)
	_powder.spread = 35.0
	_powder.initial_velocity_min = 1.0
	_powder.initial_velocity_max = 2.6
	_powder.gravity = Vector3(0, -5, 0)
	_powder.scale_amount_min = 0.5
	_powder.scale_amount_max = 1.3
	var puff := BoxMesh.new()
	puff.size = Vector3.ONE * 0.07
	var white := StandardMaterial3D.new()
	white.albedo_color = _powder_color()
	puff.material = white
	_powder.mesh = puff
	add_child(_powder)


## What differs for a sand skiff (S27-2).
func _look() -> ArrayMesh:
	if _sled == null:
		_sled = PetShape.mesh(boards())
	return _sled


func _powder_color() -> Color:
	return Color(0.93, 0.95, 0.99)


func _wide() -> float:
	return 0.75


## Its boxes, from the middle of the ground under it, front along -z.
static func boards() -> Array:
	var out := []
	for x: float in [-0.23, 0.0, 0.23]:
		out.append(PetShape.box(Vector3(0.21, 0.05, 1.6), Vector3(x, 0.27, 0.08), PAINT if x != 0.0 else PAINT.lightened(0.12)))
	for z: float in [-0.5, 0.1, 0.65]:
		out.append(PetShape.box(Vector3(0.66, 0.05, 0.1), Vector3(0, 0.225, z), RUNNER))
	for side: float in [-1.0, 1.0]:
		var x := side * 0.29
		out.append(PetShape.box(Vector3(0.06, 0.07, 1.6), Vector3(x, 0.035, 0.08), RUNNER))
		out.append(PetShape.box(Vector3(0.06, 0.07, 0.34), Vector3(x, 0.12, -0.84), RUNNER, Vector3(0.65, 0, 0)))
		out.append(PetShape.box(Vector3(0.06, 0.2, 0.07), Vector3(x, 0.3, -0.98), RUNNER, Vector3(0.2, 0, 0)))
		for z: float in [-0.5, 0.1, 0.65]:
			out.append(PetShape.box(Vector3(0.05, 0.17, 0.07), Vector3(x, 0.13, z), RUNNER.lightened(0.12)))
	out.append(PetShape.box(Vector3(0.66, 0.06, 0.07), Vector3(0, 0.39, -0.99), RUNNER.lightened(0.12)))
	return out


func show_at(at: Dictionary, delta: float, _rowed: bool) -> void:
	var here: Vector3 = at.pos
	var fast := clampf(absf(float(at.speed)) / SledMotion.MAX_SPEED, 0.0, 1.0)
	if _was != Vector3.INF and delta > 0.0:
		var gone := here - _was
		var along := Vector2(gone.x, gone.z).length()
		if along > 0.3 * delta:  # (standing still it stays as it lies)
			var rise := clampf(atan2(gone.y, along), -0.8, 0.8) * (signf(float(at.speed)) if at.speed != 0.0 else 1.0)
			_tip = lerpf(_tip, rise, clampf(7.0 * delta, 0.0, 1.0))
	_was = here
	global_transform = placed(at)
	_powder.emitting = absf(float(at.speed)) > POWDER_FROM
	if fast > 0.06:
		if not _sound.playing and _sound.is_inside_tree():
			_sound.play()
		_sound.volume_db = lerpf(-30.0, -13.0, sqrt(fast))
		_sound.pitch_scale = lerpf(0.75, 1.25, fast)
	elif _sound.playing:
		_sound.stop()


func placed(at: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, at.yaw) * Basis(Vector3.RIGHT, _tip), at.pos)


## Runners over snow: soft noise, looped without a seam. Made in code (nothing to license).
static func hiss() -> AudioStreamWAV:
	if _hiss == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1504
		var rate := WeatherView.MIX_RATE
		var n := int(HISS_SECONDS * rate)
		var fade := rate / 4
		var raw := PackedFloat32Array()
		raw.resize(n + fade)
		var soft := 0.0
		var deep := 0.0
		for i in n + fade:
			var white := rng.randf_range(-1.0, 1.0)
			soft = lerpf(white, soft, 0.6)
			deep = lerpf(white, deep, 0.96)
			raw[i] = (soft - deep) * 0.5
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var s := raw[i]
			if i < fade:
				s = lerpf(raw[n + i], raw[i], float(i) / fade)
			data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
		_hiss = AudioStreamWAV.new()
		_hiss.format = AudioStreamWAV.FORMAT_16_BITS
		_hiss.mix_rate = rate
		_hiss.data = data
		_hiss.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_hiss.loop_end = n
	return _hiss
