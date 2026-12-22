shader_type spatial;
// S5-11: a lighthouse's beam: bright at the lamp, fading along its length and soft at its sides.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform float strength = 0.0;

void fragment() {
	float along = clamp(UV.y * 2.0, 0.0, 1.0);  // 1 at the lamp, 0 at the far end (a cylinder's side is the top half of its UV)
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	ALBEDO = vec3(1.0, 0.86, 0.58);
	ALPHA = 0.24 * strength * edge * pow(along, 1.3);
}
