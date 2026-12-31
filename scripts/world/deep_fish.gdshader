shader_type spatial;
render_mode cull_disabled;
// S24-1: shoals round the dome of Bellhaven, and the great ray. Each swims its own ring round the node's middle: INSTANCE_CUSTOM is (where on
// the ring 0..1, how far out, how high, its beat). `beat`: how it moves: a tail that swings (0), or wings that rise and fall (1).
uniform float speed = 0.02;
uniform float wings = 0.0;
uniform float glow = 0.0;
void vertex() {
	float a = 6.2831853 * (INSTANCE_CUSTOM.x + TIME * speed);
	float out_there = INSTANCE_CUSTOM.y + sin(TIME * 0.31 + INSTANCE_CUSTOM.w * 9.0) * 1.2;
	vec3 at = vec3(cos(a) * out_there, INSTANCE_CUSTOM.z + sin(TIME * 0.4 + INSTANCE_CUSTOM.w * 6.28) * 0.9, sin(a) * out_there);
	float side = sign(speed);
	vec3 ahead = vec3(-sin(a), 0.0, cos(a)) * side;
	vec3 right = cross(ahead, vec3(0.0, 1.0, 0.0));
	vec3 v = VERTEX;
	float t = TIME * mix(9.0, 1.3, wings) + INSTANCE_CUSTOM.w * 6.28;
	v.x += (1.0 - wings) * sin(t + v.z * 5.0) * 0.09 * smoothstep(-0.2, 0.6, v.z);
	v.y += wings * sin(t - abs(v.x) * 0.35) * v.x * v.x * 0.045;
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = at + (right * v.x + vec3(0.0, 1.0, 0.0) * v.y - ahead * v.z);
	NORMAL = normalize(right * NORMAL.x + vec3(0.0, 1.0, 0.0) * NORMAL.y - ahead * NORMAL.z);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	EMISSION = COLOR.rgb * glow;
}
