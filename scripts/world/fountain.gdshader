shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled, specular_disabled;
// S27-5: the drops of a fountain: up from its stem and down into the basin, all round. INSTANCE_CUSTOM: (when 0..1, which way 0..1, how far, size).
varying float seen;
void vertex() {
	float t = fract(INSTANCE_CUSTOM.x + TIME * 1.15);
	float way = INSTANCE_CUSTOM.y * 6.2832;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(cos(way), 0.0, sin(way)) * INSTANCE_CUSTOM.z * t;
	at.y += 0.88 + 1.55 * t - 2.0 * t * t;
	seen = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.93, 1.0, t));
	float s = INSTANCE_CUSTOM.w;
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]) * s, normalize(INV_VIEW_MATRIX[1]) * s, normalize(INV_VIEW_MATRIX[2]) * s, vec4(at, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = mix(vec3(0.95, 0.99, 1.0), vec3(0.42, 0.72, 0.92), smoothstep(0.1, 0.9, d));
	ALPHA = (1.0 - smoothstep(0.7, 1.0, d)) * 0.85 * seen;
}
