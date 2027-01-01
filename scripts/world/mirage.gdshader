shader_type spatial;
// S27-1: water that is not there: a pool of sky on the hot sand, that fades as one comes near.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float day = 1.0;
uniform vec3 sky : source_color = vec3(0.56, 0.78, 0.94);
varying float near;

void vertex() {
	near = length((NODE_POSITION_WORLD - CAMERA_POSITION_WORLD).xz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = length(p) + 0.05 * sin(atan(p.y, p.x) * 5.0 + 1.0) + 0.03 * sin(TIME * 2.3 + p.x * 9.0);
	float ripple = sin(p.y * 26.0 + TIME * 2.6 + sin(p.x * 7.0 + TIME) * 1.3);
	ALBEDO = mix(sky, vec3(1.0), 0.16 + 0.16 * ripple);
	ALPHA = smoothstep(1.0, 0.72, edge) * (0.72 + 0.1 * ripple) * smoothstep(15.0, 34.0, near) * (1.0 - smoothstep(130.0, 170.0, near)) * smoothstep(0.35, 0.8, day);
}
