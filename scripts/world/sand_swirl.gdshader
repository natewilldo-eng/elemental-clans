shader_type spatial;
// S27-3: the sand of the Sink while it slides down into the jaws of the Borer: streaks that wind inwards. UV.x: round, UV.y: 0 in the middle, 1 at the rim. Only looks.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float fast = 1.0;
uniform float slid = 0.0;
uniform float light : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p, float wrap) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, wrap);
	float x1 = mod(i.x + 1.0, wrap);
	return mix(mix(hash(vec2(x0, i.y)), hash(vec2(x1, i.y)), f.x), mix(hash(vec2(x0, i.y + 1.0)), hash(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void fragment() {
	float round_it = UV.x + 0.35 * log(UV.y + 0.12);
	float streak = noise(vec2(round_it * 46.0, UV.y * 7.0 + slid), 46.0);
	float fine = noise(vec2(round_it * 120.0, UV.y * 16.0 + slid * 2.3), 120.0);
	float v = smoothstep(0.42, 0.8, streak * 0.65 + fine * 0.35);
	float ends = smoothstep(0.02, 0.14, UV.y) * (1.0 - smoothstep(0.72, 1.0, UV.y));
	ALBEDO = mix(vec3(0.5, 0.31, 0.13), vec3(0.96, 0.77, 0.45), v) * mix(0.3, 1.0, light);
	ALPHA = clamp((0.42 + 0.55 * v) * ends * strength, 0.0, 0.9);
}
