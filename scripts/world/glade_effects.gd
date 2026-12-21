class_name GladeEffects
extends Node3D
## The light of one enchanted grove (S4-10): a soft, pale glow that comes up at dusk and stays through
## the night, and fireflies drifting over the clearing after dark. Made in code (no files, nothing to
## license); every peer makes its own from Glades.glades(), so nothing is networked.

## The glow fades in between these hours in the evening, and out between these in the morning.
const DUSK_FROM := 17.5
const DUSK_FULL := 19.5
const DAWN_FROM := 5.0
const DAWN_GONE := 7.0
const GLOW_ENERGY := 0.9
const GLOW_RANGE := 15.0
## Neither shows from further than this (nobody would see them, and lights cost).
const DRAW_DISTANCE := 90.0

## Callable() -> float: the hour of day now (DayNight.clock.hour). Unset: always day.
var hour: Callable
var glow: OmniLight3D
var fireflies: CPUParticles3D
var _since := 1.0


## Makes the light for glade `g` (a Glades.glades() entry).
static func make(g: Dictionary) -> GladeEffects:
	var e := GladeEffects.new()
	e.name = "Glade_" + String(g.key)
	var c: Vector2i = g.center
	e.position = Vector3(c.x + 0.5, int(g.y) + 1.0, c.y + 0.5)
	e.glow = OmniLight3D.new()
	e.glow.position = Vector3(0, 3.0, 0)
	e.glow.light_color = Color(0.82, 0.93, 0.86)
	e.glow.omni_range = GLOW_RANGE
	e.glow.omni_attenuation = 1.4
	e.glow.light_energy = 0.0
	e.glow.shadow_enabled = false
	e.glow.distance_fade_enabled = true
	e.glow.distance_fade_begin = DRAW_DISTANCE - 20.0
	e.glow.distance_fade_length = 20.0
	e.glow.visible = false
	e.add_child(e.glow)
	e.fireflies = _make_fireflies()
	e.add_child(e.fireflies)
	return e


## How strong the glow is at `h` (0 by day, 1 at night).
static func glow_at(h: float) -> float:
	if h >= DUSK_FROM:
		return clampf((h - DUSK_FROM) / (DUSK_FULL - DUSK_FROM), 0.0, 1.0)
	if h < DAWN_FROM:
		return 1.0
	return clampf(1.0 - (h - DAWN_FROM) / (DAWN_GONE - DAWN_FROM), 0.0, 1.0)


## True if fireflies are out at `h` (after dusk, before dawn).
static func fireflies_at(h: float) -> bool:
	return h >= DUSK_FULL - 0.5 or h < DAWN_FROM + 0.5


func _process(delta: float) -> void:
	_since += delta
	if _since < 0.5:
		return
	_since = 0.0
	var h: float = hour.call() if hour.is_valid() else 12.0
	var g := glow_at(h)
	glow.light_energy = GLOW_ENERGY * g
	glow.visible = g > 0.01
	fireflies.emitting = fireflies_at(h)


static func _make_fireflies() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emitting = false
	p.position = Vector3(0, 1.4, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(Glades.CLEARING + 1.0, 1.2, Glades.CLEARING + 1.0)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.gravity = Vector3.ZERO
	p.damping_min = 0.05
	p.damping_max = 0.15
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	p.visibility_range_end = DRAW_DISTANCE
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Each one blinks: in, a soft glow, out.
	var blink := Gradient.new()
	blink.set_color(0, Color(0.85, 1.0, 0.45, 0.0))
	blink.set_color(1, Color(0.85, 1.0, 0.45, 0.0))
	blink.add_point(0.25, Color(0.9, 1.0, 0.5, 1.0))
	blink.add_point(0.5, Color(0.85, 1.0, 0.45, 0.25))
	blink.add_point(0.7, Color(0.9, 1.0, 0.5, 0.9))
	p.color_ramp = blink
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _dot_texture()
	quad.material = mat
	p.mesh = quad
	return p


static var _dot: ImageTexture


## A small round soft dot.
static func _dot_texture() -> ImageTexture:
	if _dot != null:
		return _dot
	var size := 16
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size / 2.0, y + 0.5 - size / 2.0).length() / (size / 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.5))
	_dot = ImageTexture.create_from_image(img)
	return _dot
