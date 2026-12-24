shader_type spatial;
// S7-10: the star over the first meadow, once three villages share one light.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float strength = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 a = abs(p);
	vec2 d = abs(vec2(p.x + p.y, p.x - p.y)) * 0.7071;
	// The ray that points down is longer, as in old pictures.
	float down = p.y > 0.0 ? 1.0 : 1.7;
	float rays = 0.010 / (a.x + 0.012) * max(0.0, 1.0 - a.y * down) + 0.010 / (a.y + 0.012) * max(0.0, 1.0 - a.x * 1.9);
	rays += 0.4 * (0.010 / (d.x + 0.012) * max(0.0, 1.0 - d.y * 2.8) + 0.010 / (d.y + 0.012) * max(0.0, 1.0 - d.x * 2.8));
	float glow = exp(-r * 7.0) * 1.3 + exp(-r * 30.0) * 3.0;
	float edge = smoothstep(1.0, 0.7, r);
	float beat = 0.93 + 0.07 * sin(TIME * 1.3);
	ALBEDO = mix(vec3(1.0, 0.82, 0.5), vec3(1.0, 0.97, 0.88), clamp(glow, 0.0, 1.0));
	ALPHA = clamp((rays * 0.7 + glow) * edge * strength * beat, 0.0, 1.0);
}
