shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// S24-1: kelp and sea fans of Bellhaven's basin: they stand on the bed and lean to and fro, more the higher up. INSTANCE_CUSTOM.x: its beat.
uniform float sway = 1.0;
varying float up;
void vertex() {
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	up = VERTEX.y;
	float t = TIME * 0.7 + INSTANCE_CUSTOM.x * 6.28 + at.x * 0.05;
	float bend = up * up * tall * 0.13 * sway;
	vec3 push = vec3(sin(t + up * 3.0), 0.0, cos(t * 0.8 + up * 2.4)) * bend;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
}
void fragment() {
	ALBEDO = COLOR.rgb * mix(0.55, 1.15, up);
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
