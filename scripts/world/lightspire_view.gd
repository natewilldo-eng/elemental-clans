class_name LightspireView
extends Node3D
## S22-1: how Lightspire looks and sounds beyond its blocks: a beam over every spire that burns (it can be seen from far off over the
## sea), light round its foot, golden motes in the bright districts and slow violet ones in the dark, a hum by the crystals, and a
## spire waking. Every peer makes its own.

## The player here can see the light of the first spire from afar, for the first time since they came.
signal noticed

const BEAM := preload("res://scripts/world/spire_beam.gdshader")
const BEAM_TALL := 190.0
## The beams are there within this many blocks, the rest within that.
const SEEN := 900.0
const NEAR := 240.0
const FLASH_SECONDS := 2.5
## From this far off the light is noticed.
const NOTICED := 430.0
const GOLD := Color(1.0, 0.86, 0.56)
const VIOLET := Color(0.56, 0.4, 0.86)
## S22-5: the beam of the great spire once it burns: out over the sea, to and fro, and what it falls on out there.
const REACH_LONG := 520.0
const REACH_TURN := 0.45
const REACH_SECONDS := 38.0
const BEYOND := 880.0

var sync: LightspireSync
var world_seed := 0
## Callable() -> float: the hour now.
var hour: Callable
## Where the player here stands in the light and in the dark of the island, 0 to 1 each (DayNight blends its look by it).
var amounts := Vector2.ZERO

var _beams: Array[MeshInstance3D] = []
var _lamps: Array[OmniLight3D] = []
var _hums: Array[AudioStreamPlayer3D] = []
var _power: Array[float] = []
var _flash: Array[float] = []
var _bright: CPUParticles3D
var _dark: CPUParticles3D
var _chime: AudioStreamPlayer3D
var _since := 1.0
var _noticed := false
var _reach: Node3D
var _reach_mat: ShaderMaterial
var _beyond: MeshInstance3D
var _beyond_mat: StandardMaterial3D
var _time := 0.0


func setup(p_sync: LightspireSync) -> void:
	sync = p_sync
	world_seed = sync.world_seed
	if not LightspireSync.exists():
		set_process(false)
		return
	for s: Dictionary in Lightspire.sites(world_seed):
		var great: bool = s.i == Lightspire.GREAT
		var mesh := CylinderMesh.new()
		mesh.top_radius = 5.0 if great else 2.6
		mesh.bottom_radius = 2.4 if great else 1.2
		mesh.height = BEAM_TALL
		mesh.radial_segments = 20
		mesh.rings = 1
		mesh.cap_top = false
		mesh.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = BEAM
		mesh.material = mat
		var beam := MeshInstance3D.new()
		beam.mesh = mesh
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tall := Lightspire.TALL_GREAT if great else Lightspire.TALL
		beam.position = Vector3(s.at.x + 0.5, float(s.level) + tall * 0.8 + BEAM_TALL * 0.5, s.at.y + 0.5)
		add_child(beam)
		_beams.append(beam)
		var lamp := OmniLight3D.new()
		lamp.light_color = GOLD
		lamp.omni_range = 40.0 if great else 26.0
		lamp.position = Vector3(s.at.x + 0.5, float(s.level) + 9.0, s.at.y + 0.5) + Vector3(s.way) * 5.0
		lamp.shadow_enabled = false
		add_child(lamp)
		_lamps.append(lamp)
		var hum := AudioStreamPlayer3D.new()
		hum.stream = _hum()
		hum.max_distance = 34.0
		hum.unit_size = 5.0
		hum.position = lamp.position
		add_child(hum)
		_hums.append(hum)
		_power.append(1.0 if Lightspire.lit.has(s.i) else 0.0)
		_flash.append(0.0)
	_make_reach()
	_bright = _motes(GOLD, 46, 0.35)
	_dark = _motes(VIOLET, 34, 0.12)
	_chime = AudioStreamPlayer3D.new()
	_chime.stream = _chord()
	_chime.max_distance = 260.0
	_chime.unit_size = 30.0
	add_child(_chime)
	sync.gathering.connect(func(i: int) -> void:
		_chime.global_position = _lamps[i].global_position
		_chime.play())
	sync.woke.connect(func(i: int) -> void: _flash[i] = 1.0)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _beams.is_empty():
		return
	var at := cam.global_position
	var night := GladeEffects.glow_at(float(hour.call())) if hour.is_valid() else 0.0
	for i in _beams.size():
		var goal := 1.0 if Lightspire.lit.has(i) else 0.0
		if sync.waking == i:
			goal = 0.14 if sync.held else 0.5 * (1.0 - clampf(sync.left / LightspireSync.WAKE_SECONDS, 0.0, 1.0))
		_power[i] = move_toward(_power[i], goal, delta * 0.8)
		_flash[i] = maxf(_flash[i] - delta / FLASH_SECONDS, 0.0)
		var far := Vector2(at.x - _beams[i].position.x, at.z - _beams[i].position.z).length()
		_beams[i].visible = _power[i] > 0.01 and far < SEEN
		if _beams[i].visible:
			(_beams[i].mesh as CylinderMesh).material.set_shader_parameter("strength", _power[i] * (0.3 + 0.7 * night) + _flash[i] * 2.0)
		_lamps[i].visible = _power[i] > 0.01 and far < NEAR
		_lamps[i].light_energy = _power[i] * (0.4 + 1.7 * night) + _flash[i] * 6.0
		var heard := _power[i] > 0.5 and at.distance_to(_hums[i].global_position) < 40.0
		if heard != _hums[i].playing:
			_hums[i].playing = heard
	_swing_reach(delta, at, night)
	_since += delta
	if _since >= 0.3:
		_since = 0.0
		var x := floori(at.x)
		var z := floori(at.z)
		var on := Lightspire.weight(world_seed, x, z)
		if not _noticed and on <= 0.0 and at.distance_to(_beams[0].position) < NOTICED and at.y > TerrainGenerator.height_at(world_seed, x, z):
			_noticed = true
			noticed.emit()
		var up := 1.0 - smoothstep(70.0, 110.0, at.y - TerrainGenerator.SEA_LEVEL)
		amounts = Vector2.ZERO if on <= 0.0 else Vector2(on * up, 0.0) if Lightspire.is_lit(world_seed, x, z) else Vector2(0.0, on * up)
	_bright.emitting = amounts.x > 0.4
	_dark.emitting = amounts.y > 0.4
	_bright.global_position = at
	_dark.global_position = at


## Which way the beam points: out to the open sea, away from where everybody came from.
static func reach_way(p_seed: int) -> Vector3:
	var c := Lightspire.center(p_seed).normalized()
	return Vector3(c.x, 0.0, c.y)


func _make_reach() -> void:
	var s: Dictionary = Lightspire.sites(world_seed)[Lightspire.GREAT]
	_reach = Node3D.new()
	_reach.position = Vector3(s.at.x + 0.5, float(s.level) + Lightspire.TALL_GREAT - 5.0, s.at.y + 0.5)
	_reach.visible = false
	add_child(_reach)
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = 1.3
	mesh.top_radius = 11.0
	mesh.height = REACH_LONG
	mesh.radial_segments = 20
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	_reach_mat = ShaderMaterial.new()
	_reach_mat.shader = BEAM
	mesh.material = _reach_mat
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.rotation.x = -PI * 0.5 - 0.03  # (its foot at the spire, its end out along -Z and a little down)
	beam.position = Basis(Vector3.RIGHT, beam.rotation.x) * Vector3(0, REACH_LONG * 0.5, 0)
	_reach.add_child(beam)
	# Peaks on the horizon: only a shape, and gone when one comes nearer.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 44
	var tops := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / n
		var h := sin(PI * u) * (34.0 + 46.0 * TerrainGenerator.roll(world_seed ^ 0x6d1f, i, 1) * (1.0 if i % 3 == 0 else 0.45))
		tops.append(Vector2((u - 0.5) * 620.0, h))
	for i in n:
		var a := tops[i]
		var b := tops[i + 1]
		for p: Array in [[a.x, -8.0], [a.x, a.y], [b.x, b.y], [a.x, -8.0], [b.x, b.y], [b.x, -8.0]]:
			st.set_color(Color(1, 1, 1, clampf(float(p[1]) / 26.0, 0.0, 1.0)))
			st.add_vertex(Vector3(p[0], p[1], 0))
	_beyond = MeshInstance3D.new()
	_beyond.mesh = st.commit()
	_beyond_mat = StandardMaterial3D.new()
	_beyond_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beyond_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beyond_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beyond_mat.vertex_color_use_as_albedo = true
	_beyond_mat.disable_fog = true
	_beyond_mat.disable_receive_shadows = true
	_beyond.material_override = _beyond_mat
	_beyond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var way := reach_way(world_seed)
	var c := Lightspire.center(world_seed)
	_beyond.position = Vector3(c.x + way.x * BEYOND, TerrainGenerator.SEA_LEVEL + 1.0, c.y + way.z * BEYOND)
	_beyond.rotation.y = atan2(way.x, way.z)
	_beyond.visible = false
	add_child(_beyond)


func _swing_reach(delta: float, at: Vector3, night: float) -> void:
	_time += delta
	var power := _power[Lightspire.GREAT] if Lightspire.lit.has(Lightspire.GREAT) else 0.0
	var way := reach_way(world_seed)
	var turn := sin(TAU * _time / REACH_SECONDS) * REACH_TURN
	_reach.visible = power > 0.01 and Vector2(at.x - _reach.position.x, at.z - _reach.position.z).length() < SEEN
	if _reach.visible:
		_reach.rotation.y = atan2(-way.x, -way.z) + turn
		_reach_mat.set_shader_parameter("strength", power * (0.28 + 0.62 * night) + _flash[Lightspire.GREAT] * 2.0)
	var far := Vector2(at.x - _beyond.position.x, at.z - _beyond.position.z).length()
	var clear := power * smoothstep(480.0, 760.0, far) * (1.0 - smoothstep(1050.0, 1300.0, far))
	_beyond.visible = clear > 0.01 and not StormIsles.exists()  # (S23-2: there they are: StormView)
	if _beyond.visible:
		var shines := 1.0 - smoothstep(0.0, 0.3, absf(turn))  # (brighter while the beam lies on it)
		_beyond_mat.albedo_color = Color(0.62, 0.66, 0.84).lerp(GOLD, 0.45 * shines) * lerpf(1.0, 0.35 + 0.4 * shines, night)
		_beyond_mat.albedo_color.a = clear * (0.4 + 0.3 * shines)


func _motes(color: Color, amount: int, rise: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16.0, 6.0, 16.0)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = rise * 0.5
	p.initial_velocity_max = rise * 1.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(color, 0.0))
	fade.set_color(1, Color(color, 0.0))
	fade.add_point(0.3, color)
	fade.add_point(0.7, color)
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = GladeEffects._dot_texture()
	quad.material = mat
	p.mesh = quad
	add_child(p)
	return p


static var _hum_sound: AudioStreamWAV
static var _chord_sound: AudioStreamWAV


## Glass singing very quietly: a few pure notes that swell against each other. It loops without a seam (whole numbers of waves).
static func _hum() -> AudioStreamWAV:
	if _hum_sound == null:
		var n := 4 * PlaceSounds.MIX_RATE
		var raw := PackedFloat32Array()
		raw.resize(n)
		for i in n:
			var t := float(i) / PlaceSounds.MIX_RATE
			raw[i] = 0.05 * (sin(TAU * 220.0 * t) + 0.7 * sin(TAU * 330.25 * t) * (0.6 + 0.4 * sin(TAU * 0.25 * t)) + 0.4 * sin(TAU * 440.5 * t) * (0.5 + 0.5 * sin(TAU * 0.5 * t + 1.0)))
		_hum_sound = PlaceSounds._loop(raw, n, 0)
	return _hum_sound


## A spire gathering light: notes climbing over one another for as long as it takes, and a bright chord that dies away.
static func _chord() -> AudioStreamWAV:
	if _chord_sound == null:
		var wake := LightspireSync.WAKE_SECONDS
		var n := int((wake + 4.0) * PlaceSounds.MIX_RATE)
		var raw := PackedFloat32Array()
		raw.resize(n)
		for i in n:
			var t := float(i) / PlaceSounds.MIX_RATE
			var v := 0.0
			for k in 5:
				var note: float = 220.0 * [1.0, 1.25, 1.5, 2.0, 2.5][k]
				var from := k * 1.1
				if t < wake and t > from:
					v += sin(TAU * note * t) * smoothstep(from, from + 1.0, t) * 0.05
				elif t >= wake:
					v += (sin(TAU * note * t) + 0.4 * sin(TAU * note * 2.0 * t)) * 0.1 * exp(-(t - wake) * 1.1)
			raw[i] = v
		_chord_sound = PlaceSounds._loop(raw, n, 0)
		_chord_sound.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return _chord_sound
