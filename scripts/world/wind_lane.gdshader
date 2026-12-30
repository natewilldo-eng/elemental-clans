shader_type spatial;
// S23-2: a river of wind: pale threads that run along it.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform float day = 1.0;
varying float how_far;

void vertex() {
	how_far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float lane = floor(UV.x * 9.0);
	float r = fract(sin(lane * 91.7) * 4375.5);
	float across = abs(fract(UV.x * 9.0) - 0.5) * 2.0;
	float s = fract(UV.y * (0.05 + 0.02 * r) - TIME * (0.75 + 0.3 * r) + r * 7.0);
	float thread = smoothstep(0.55, 0.0, across) * smoothstep(0.0, 0.5, s) * smoothstep(1.0, 0.85, s);
	ALBEDO = vec3(0.88, 0.96, 1.0) * mix(0.2, 1.0, day);
	ALPHA = thread * mix(0.34, 0.62, day) * smoothstep(1.0, 5.0, how_far) * (1.0 - smoothstep(150.0, 230.0, how_far));
}
