class_name WaterfallEffects
extends Node3D
## Mist and sound at one waterfall (S4-8): soft white spray drifting up from the pool where the water
## lands, and a rushing sound that grows as you come close. Made in code (no files, nothing to
## license); every peer makes its own from TerrainGenerator.waterfalls(), so nothing is networked.

## The sound is full within this many blocks and fades out by SOUND_REACH.
const SOUND_NEAR := 8.0
const SOUND_REACH := 70.0
const MIX_RATE := 22050
const LOOP_SECONDS := 4.0

static var _stream: AudioStreamWAV

var mist: CPUParticles3D
var sound: AudioStreamPlayer3D


## Makes the effects for waterfall `f` (a TerrainGenerator.waterfalls() entry).
static func make(f: Dictionary) -> WaterfallEffects:
	var e := WaterfallEffects.new()
	e.name = "Waterfall"
	var lip: Vector2i = f.lip
	var dir: Vector2i = f.dir
	var across: Vector2i = f.across
	var top: int = f.top
	var bottom: int = f.bottom
	# The middle of where the water lands: the column out from the lip, at the pool's surface.
	var land := Vector3(lip.x + dir.x + 0.5, bottom + 1.0, lip.y + dir.y + 0.5)
	e.position = land
	e.mist = _make_mist(Vector3(absi(across.x), 0, absi(across.y)) * (TerrainGenerator.FALL_HALF_WIDTH + 0.5) + Vector3(0.6, 0.2, 0.6),
		Vector3(dir.x, 0, dir.y))
	e.add_child(e.mist)
	e.sound = AudioStreamPlayer3D.new()
	e.sound.stream = make_stream()
	e.sound.position = Vector3(0, (top - bottom) * 0.4, 0)
	e.sound.unit_size = SOUND_NEAR
	e.sound.max_distance = SOUND_REACH
	e.sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	e.sound.volume_db = -4.0
	e.sound.autoplay = true
	e.add_child(e.sound)
	return e


static func _make_mist(half_extents: Vector3, out: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 64
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = half_extents
	p.direction = (Vector3.UP * 1.4 + out).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, 0.15, 0)
	p.damping_min = 0.4
	p.damping_max = 0.8
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 0.2))
	fade.add_point(0.6, Color(1, 1, 1, 0.1))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	quad.material = mat
	p.mesh = quad
	return p


## A soft round puff (white, fading to clear at the edge).
static func _puff_texture() -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size / 2.0, y + 0.5 - size / 2.0).length() / (size / 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 2.5))
	return ImageTexture.create_from_image(img)


## The rushing water: bright noise, lightly low-passed, with a slow surge. Loops without a seam.
static func make_stream() -> AudioStreamWAV:
	if _stream != null:
		return _stream
	var rng := RandomNumberGenerator.new()
	rng.seed = 8787
	var n := int(LOOP_SECONDS * MIX_RATE)
	var fade := MIX_RATE / 2
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n + fade):
		var t := float(i) / MIX_RATE
		var surge := 0.8 + 0.12 * sin(TAU * t / LOOP_SECONDS * 3.0) + 0.08 * sin(TAU * t / LOOP_SECONDS * 7.0)
		lp = lerpf(rng.randf_range(-1.0, 1.0), lp, 0.55)
		lp2 = lerpf(rng.randf_range(-1.0, 1.0), lp2, 0.93)  # a deeper roar underneath
		raw[i] = (lp * 0.55 + lp2 * 1.6) * surge
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var s := raw[i]
		if i < fade:
			s = lerpf(raw[n + i], raw[i], float(i) / fade)
		data.encode_s16(i * 2, int(clampf(s * 0.7, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	_stream = wav
	return wav
