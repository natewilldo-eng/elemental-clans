shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// S24-1: bubbles that rise from the vents and along the bell's chain. INSTANCE_CUSTOM: (where in its rise 0..1, how fast, how high it rises, size).
varying float seen;
void vertex() {
	float t = fract(INSTANCE_CUSTOM.x + TIME * INSTANCE_CUSTOM.y);
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y += t * INSTANCE_CUSTOM.z;
	at.x += sin(TIME * 1.7 + INSTANCE_CUSTOM.x * 40.0) * 0.25 * t;
	at.z += cos(TIME * 1.4 + INSTANCE_CUSTOM.x * 31.0) * 0.25 * t;
	seen = smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(0.85, 1.0, t));
	float s = INSTANCE_CUSTOM.w * (0.6 + 0.7 * t);
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]) * s, normalize(INV_VIEW_MATRIX[1]) * s, normalize(INV_VIEW_MATRIX[2]) * s, vec4(at, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float rim = smoothstep(0.62, 0.86, d) * (1.0 - smoothstep(0.9, 1.0, d));
	float glint = 1.0 - smoothstep(0.0, 0.2, length(UV - vec2(0.34, 0.32)));
	ALBEDO = vec3(0.7, 0.95, 1.0);
	ALPHA = (rim * 0.55 + glint * 0.8 + (1.0 - smoothstep(0.8, 1.0, d)) * 0.07) * seen;
}
