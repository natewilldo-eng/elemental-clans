class_name SubBody
extends BoatBody
## S24-4: the submarine as you see and hear it: a hull of sea-green iron with bands of brass, a cabin of glass, two lamps that burn while
## somebody is in it, and a screw that turns with its speed. It noses down and up as it goes. All of it is made on each peer.

const PAINT := Color("#2f7f86")
const BELLY := Color("#e9dcc0")
const BRASS := Color("#c99a4e")
const HUM_SECONDS := 2.0

var _was := Vector3.INF
var _tip := 0.0
var _lean := 0.0
var _faced := 0.0
var _spin := 0.0
var _screw: Node3D
var _lamps: Array[SpotLight3D] = []
var _shine: StandardMaterial3D
var _trail: CPUParticles3D

static var _hull: ArrayMesh
static var _screw_mesh: ArrayMesh
static var _iron: StandardMaterial3D
static var _pane: StandardMaterial3D
static var _hum: AudioStreamWAV


func _ready() -> void:
	top_level = true
	if _hull == null:
		_hull = SoftShape.mesh(shapes())
		_screw_mesh = PetShape.mesh([PetShape.box(Vector3(0.16, 0.16, 0.24), Vector3.ZERO, BRASS), PetShape.box(Vector3(0.17, 0.95, 0.05), Vector3.ZERO, BRASS, Vector3(0, 0.5, 0)),
			PetShape.box(Vector3(0.95, 0.17, 0.05), Vector3.ZERO, BRASS, Vector3(0.5, 0, 0))])
		_iron = StandardMaterial3D.new()
		_iron.vertex_color_use_as_albedo = true
		_iron.vertex_color_is_srgb = true
		_iron.roughness = 0.45
		_iron.metallic = 0.25
		_pane = StandardMaterial3D.new()
		_pane.albedo_color = Color(0.75, 0.95, 1.0, 0.13)
		_pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pane.roughness = 0.08
		_pane.metallic_specular = 0.8
	add_child(_seen(_hull, _iron, Vector3.ZERO))
	var bubble := SphereMesh.new()
	bubble.radius = 0.5
	bubble.height = 1.0
	var glass := _seen(bubble, _pane, Vector3(0, 0.05, -0.7))
	glass.scale = Vector3(2.16, 2.2, 3.3)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	# Bands of brass: round the rim of the glass, over it, and round the screw.
	for one: Array in [[Vector3(0, -0.2, -0.7), Vector3.ZERO, Vector3(1.08, 1.0, 1.6), 0.05], [Vector3(0, 0.05, -0.62), Vector3(PI / 2, 0, 0), Vector3(1.09, 1.0, 1.11), 0.045],
			[Vector3(0, 0.0, 2.5), Vector3(PI / 2, 0, 0), Vector3(0.62, 1.6, 0.62), 0.07]]:
		var ring := TorusMesh.new()
		ring.inner_radius = 1.0 - float(one[3])
		ring.outer_radius = 1.0 + float(one[3])
		ring.rings = 40
		ring.ring_segments = 8
		var band := _seen(ring, null, one[0])
		var brass := StandardMaterial3D.new()
		brass.albedo_color = BRASS
		brass.roughness = 0.35
		brass.metallic = 0.5
		band.material_override = brass
		band.transform.basis = Basis.from_euler(one[1]) * Basis.from_scale(one[2])
		add_child(band)
	_screw = Node3D.new()
	_screw.position = Vector3(0, 0, 2.52)
	_screw.add_child(_seen(_screw_mesh, _iron, Vector3.ZERO))
	add_child(_screw)
	_shine = StandardMaterial3D.new()
	_shine.albedo_color = Color(1.0, 0.95, 0.78)
	_shine.emission_enabled = true
	_shine.emission = Color(1.0, 0.92, 0.7)
	for side: float in [-1.0, 1.0]:
		var bulb := SphereMesh.new()
		bulb.radius = 0.15
		bulb.height = 0.2
		var at := Vector3(side * 0.72, -0.62, -2.02)
		add_child(_seen(bulb, _shine, at + Vector3(0, 0, -0.1)))
		var lamp := SpotLight3D.new()
		lamp.position = at + Vector3(0, 0, -0.25)
		lamp.rotation = Vector3(-0.1, -side * 0.06, 0)
		lamp.spot_range = 30.0
		lamp.spot_angle = 34.0
		lamp.light_energy = 0.0
		lamp.light_color = Color(1.0, 0.93, 0.76)
		lamp.shadow_enabled = false
		add_child(lamp)
		_lamps.append(lamp)
	_box = AnimatableBody3D.new()
	_box.sync_to_physics = false
	_box.collision_layer = JeepBody.LAYER
	_box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.9, 1.9, 4.6)
	shape.shape = b
	_box.add_child(shape)
	add_child(_box)
	_sound = AudioStreamPlayer3D.new()
	_sound.max_distance = 40.0
	_sound.volume_db = -60.0
	_sound.stream = hum()
	add_child(_sound)
	_trail = CPUParticles3D.new()
	_trail.emitting = false
	_trail.amount = 40
	_trail.lifetime = 1.8
	_trail.local_coords = false
	_trail.position = Vector3(0, 0, 2.8)
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 0.4
	_trail.direction = Vector3(0, 0.3, 1)
	_trail.spread = 25.0
	_trail.initial_velocity_min = 0.6
	_trail.initial_velocity_max = 1.6
	_trail.gravity = Vector3(0, 1.4, 0)
	_trail.scale_amount_min = 0.4
	_trail.scale_amount_max = 1.3
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	drop.radial_segments = 8
	drop.rings = 4
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.85, 0.97, 1.0, 0.5)
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = pale
	_trail.mesh = drop
	add_child(_trail)
	_age = randf() * 10.0


static func _seen(m: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = m
	out.material_override = mat
	out.position = at
	out.visibility_range_end = DRAW_DISTANCE
	return out


## Everything on it that is not glass, about its middle, its nose along -z.
static func shapes() -> Array:
	var out := [
		SoftShape.shape(Vector3(2.14, 1.06, 3.34), Vector3(0, -0.68, -0.68), PAINT),                                  # the tub under the glass
		SoftShape.shape(Vector3(1.5, 0.5, 3.6), Vector3(0, -1.0, 0.1), BELLY),
		SoftShape.shape(Vector3(1.92, 1.9, 2.9), Vector3(0, -0.05, 1.5), PAINT),                                       # behind
		SoftShape.shape(Vector3(1.0, 0.62, 1.2), Vector3(0, 0.86, 1.3), PAINT.lightened(0.08), Vector3.ZERO, SoftShape.CUSHION),  # its tower
		SoftShape.shape(Vector3(1.06, 0.12, 1.26), Vector3(0, 1.16, 1.3), BRASS, Vector3.ZERO, SoftShape.CUSHION),
		SoftShape.shape(Vector3(0.1, 0.8, 0.1), Vector3(0.2, 1.5, 1.4), BRASS, Vector3.ZERO, SoftShape.PILL),          # periscope
		SoftShape.shape(Vector3(0.14, 0.14, 0.3), Vector3(0.2, 1.9, 1.32), BRASS, Vector3.ZERO, SoftShape.CUSHION),
		SoftShape.shape(Vector3(1.0, 0.26, 0.24), Vector3(0, -0.12, -1.42), Color("#6d4527"), Vector3(0.5, 0, 0), SoftShape.CUSHION),  # what the driver holds
		SoftShape.shape(Vector3(0.09, 1.15, 0.7), Vector3(0, 0.75, 2.3), PAINT.darkened(0.12), Vector3(-0.3, 0, 0), SoftShape.CUSHION)]
	for x: float in [-0.3, 0.0, 0.3]:  # dials
		out.append(SoftShape.shape(Vector3(0.19, 0.19, 0.05), Vector3(x, -0.03, -1.32), Color("#f4ecd4"), Vector3(-0.6, 0, 0)))
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.68, 0.42]:  # seats
			out.append(SoftShape.shape(Vector3(0.62, 0.16, 0.58), Vector3(side * 0.48, -0.42 if z < 0.0 else -0.34, z - 0.1), Color("#a8483c"), Vector3.ZERO, SoftShape.CUSHION))
			out.append(SoftShape.shape(Vector3(0.6, 0.62, 0.14), Vector3(side * 0.48, -0.12 if z < 0.0 else -0.04, z + 0.2), Color("#a8483c"), Vector3(0.14, 0, 0), SoftShape.CUSHION))
		out.append(SoftShape.shape(Vector3(0.95, 0.09, 0.6), Vector3(side * 1.1, -0.2, 1.75), PAINT.darkened(0.12), Vector3(0, side * 0.35, 0), SoftShape.CUSHION))  # fins
		out.append(SoftShape.shape(Vector3(0.36, 0.36, 0.34), Vector3(side * 0.72, -0.62, -1.95), BRASS))
		for z: float in [1.1, 1.75]:  # portholes
			out.append(SoftShape.shape(Vector3(0.12, 0.42, 0.42), Vector3(side * 0.9, 0.12, z), BRASS))
			out.append(SoftShape.shape(Vector3(0.14, 0.28, 0.28), Vector3(side * 0.92, 0.12, z), Color("#bfeaf2")))
	return out


func show_at(at: Dictionary, delta: float, rowed: bool) -> void:
	_age += delta
	var pos: Vector3 = at.pos
	var up := 0.0
	var turning := 0.0
	if _was != Vector3.INF and delta > 0.0:
		up = clampf((pos.y - _was.y) / delta, -6.0, 6.0)
		turning = clampf(angle_difference(_faced, at.yaw) / delta, -2.0, 2.0)
	_was = pos
	_faced = at.yaw
	_tip = lerpf(_tip, clampf(up * 0.07 * (1.0 if float(at.speed) >= 0.0 else -1.0), -0.35, 0.35), clampf(4.0 * delta, 0.0, 1.0))
	_lean = lerpf(_lean, turning * 0.09, clampf(4.0 * delta, 0.0, 1.0))
	global_transform = placed(at)
	var fast := clampf(absf(float(at.speed)) / SubMotion.AHEAD, 0.0, 1.0)
	_spin = fposmod(_spin + float(at.speed) * 2.6 * delta, TAU)
	_screw.rotation.z = _spin
	var works := maxf(fast, 0.18 if rowed else 0.0)
	_sound.volume_db = move_toward(_sound.volume_db, lerpf(-34.0, -15.0, works) if works > 0.0 else -60.0, delta * 40.0)
	_sound.pitch_scale = 0.75 + 0.5 * fast
	if _sound.is_inside_tree() and _sound.playing != (_sound.volume_db > -58.0):
		_sound.playing = not _sound.playing
	_trail.emitting = fast > 0.15
	_shine.emission_energy_multiplier = move_toward(_shine.emission_energy_multiplier, 2.2 if rowed else 0.0, delta * 4.0)
	for l in _lamps:
		l.light_energy = move_toward(l.light_energy, 5.0 if rowed else 0.0, delta * 8.0)
		l.visible = l.light_energy > 0.0


func placed(at: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, at.yaw) * Basis(Vector3.RIGHT, _tip + sin(_age * 0.8) * 0.008) * Basis(Vector3.BACK, _lean + sin(_age * 0.6 + 1.0) * 0.012)
	return Transform3D(basis, (at.pos as Vector3) + Vector3(0, sin(_age * 0.9) * 0.03, 0))


## Its engine, made in code (nothing to license): a low, even hum with a slow beat in it, which goes round without a seam.
static func hum() -> AudioStreamWAV:
	if _hum == null:
		var rate := 22050
		var n := int(rate * HUM_SECONDS)
		var data := PackedByteArray()
		data.resize(n * 2)
		for k in n:
			var t := float(k) / rate
			var beat := 0.8 + 0.2 * sin(TAU * 6.0 * t)
			var v := (sin(TAU * 58.0 * t) * 0.5 + sin(TAU * 87.0 * t) * 0.25 + sin(TAU * 116.0 * t + sin(TAU * 3.0 * t)) * 0.18 + sin(TAU * 232.0 * t) * 0.06) * beat
			data.encode_s16(k * 2, int(clampf(v, -1.0, 1.0) * 20000.0))
		_hum = AudioStreamWAV.new()
		_hum.format = AudioStreamWAV.FORMAT_16_BITS
		_hum.mix_rate = rate
		_hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_hum.loop_end = n
		_hum.data = data
	return _hum
