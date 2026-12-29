shader_type spatial;
// S22-1: the light over a spire of Lightspire: bright at the crystal's point, lost in the sky, soft at its sides.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform float strength = 0.0;

void fragment() {
	float along = clamp(UV.y * 2.0, 0.0, 1.0);  // 1 at the foot (a cylinder's side is the top half of its UV)
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);
	ALBEDO = vec3(1.0, 0.87, 0.6);
	ALPHA = 0.3 * strength * edge * along * along;
}
