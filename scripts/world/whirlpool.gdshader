shader_type spatial;
// S24-3: the Salvor's whirlpool: bands of foam that wind round a funnel, wide above and narrow below. Only looks.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float spin = 1.0;
uniform float bands = 5.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float wind = UV.x * bands + spin * (UV.y * 2.6) - spin * TIME * 1.5;
	float streak = pow(0.5 + 0.5 * sin(wind * TAU), 5.0);
	float rough = noise(vec2(UV.x * 40.0 - spin * TIME * 12.0, UV.y * 14.0)) * 0.7 + 0.3;
	float ends = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.7, 1.0, UV.y));
	ALBEDO = mix(vec3(0.35, 0.72, 0.8), vec3(0.93, 1.0, 1.0), streak * rough);
	ALPHA = clamp((0.07 + 0.75 * streak * rough) * ends * strength, 0.0, 0.85);
}
