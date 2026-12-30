shader_type spatial;
// S23-2: the storm round the Eye of the Storm Isles: banks of cloud going round, lit from inside when it lightens.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec3 cloud : source_color = vec3(0.36, 0.38, 0.46);
uniform vec3 haze : source_color = vec3(0.7, 0.8, 0.9);
uniform float hazy = 0.0;
uniform float day = 1.0;
uniform float flash = 0.0;
uniform float turn = 0.05;
uniform float thick = 1.0;
varying float how_far;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p, float wrap) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(vec2(mod(i.x, wrap), i.y));
	float b = hash(vec2(mod(i.x + 1.0, wrap), i.y));
	float c = hash(vec2(mod(i.x, wrap), i.y + 1.0));
	float d = hash(vec2(mod(i.x + 1.0, wrap), i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	how_far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float around = UV.x + TIME * turn * 0.16;
	float shear = UV.y * 0.35;
	float n = noise(vec2((around + shear) * 14.0, UV.y * 7.0 - TIME * 0.05), 14.0) * 0.5
		+ noise(vec2((around + shear) * 40.0, UV.y * 17.0 + TIME * 0.1), 40.0) * 0.3
		+ noise(vec2((around + shear * 1.4) * 110.0, UV.y * 44.0 - TIME * 0.12), 110.0) * 0.2;
	float rim = smoothstep(0.0, 0.55, abs(dot(normalize(NORMAL), normalize(VIEW))));  // (soft at its sides)
	float ends = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.7, UV.y);
	vec3 c = cloud * (0.25 + 1.6 * n * n + 0.3 * n) * mix(0.16, 1.0, day);
	c += vec3(0.75, 0.72, 1.0) * flash * smoothstep(0.35, 0.9, n);
	ALBEDO = mix(c, haze, hazy);
	ALPHA = clamp(smoothstep(0.24, 0.6, n) * ends * thick, 0.0, 1.0) * rim * smoothstep(3.0, 30.0, how_far);
}
