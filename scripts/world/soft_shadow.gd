class_name SoftShadow
extends MeshInstance3D
## S26-1: a soft dark spot on the ground under people and creatures, so that they stand on it instead of floating: at Low, where the sun casts
## no shadows, it is all there is; at the other levels it is fainter. Only looks. All of them share one mesh and one material.

const ALONE := 0.42
const WITH_SHADOWS := 0.2
const DRAW_DISTANCE := 42.0
const OVER := 0.025

static var _quad: QuadMesh
static var _mat: ShaderMaterial
static var _strength := ALONE


## A spot `wide` and `long` (metres) under a figure whose feet are at its origin.
static func under(wide: float, long: float) -> SoftShadow:
	var s := SoftShadow.new()
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.orientation = PlaneMesh.FACE_Y
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float strength = 0.42;
instance uniform float there = 1.0;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.02, 0.03, 0.05);
	ALPHA = strength * there * (1.0 - smoothstep(0.15, 1.0, d));
}"""
		_mat = ShaderMaterial.new()
		_mat.shader = shader
		_mat.render_priority = -1
		_mat.set_shader_parameter("strength", _strength)
		_quad.material = _mat
	s.mesh = _quad
	s.scale = Vector3(wide, 1.0, long)
	s.position.y = OVER
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visibility_range_end = DRAW_DISTANCE
	return s


## Told by GraphicsQuality whether the sun casts real shadows.
static func beside_shadows(real: bool) -> void:
	_strength = WITH_SHADOWS if real else ALONE
	if _mat != null:
		_mat.set_shader_parameter("strength", _strength)


## How much of it is to be seen: 1 with the feet on the ground, 0 in the air or the water.
func show_part(amount: float) -> void:
	visible = amount > 0.02
	if visible:
		set_instance_shader_parameter("there", amount)
