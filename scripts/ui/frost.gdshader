shader_type canvas_item;
// S25-1: frost that grows in from the edges of the view as one gets cold (ColdBar).

uniform float amount = 0.0;

vec2 spot(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

// The distance to the nearest border between cells: the veins of the ice.
float veins(vec2 p) {
	vec2 c = floor(p);
	float a = 9.0;
	float b = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 q = c + vec2(float(x), float(y));
			float d = distance(p, q + spot(q));
			if (d < a) {
				b = a;
				a = d;
			} else if (d < b) {
				b = d;
			}
		}
	}
	return b - a;
}

void fragment() {
	vec2 p = vec2(UV.x * 1.78, UV.y);
	float edge = min(min(UV.x, 1.0 - UV.x) * 1.78, min(UV.y, 1.0 - UV.y));
	float v = veins(p * 9.0) * 0.6 + veins(p * 23.0) * 0.4;
	float grown = smoothstep(0.34 * amount, 0.0, edge + v * 0.16);
	COLOR = vec4(mix(vec3(0.82, 0.92, 1.0), vec3(1.0), smoothstep(0.2, 0.0, v)), grown * (0.35 + 0.4 * smoothstep(0.25, 0.0, v)) * smoothstep(0.0, 0.25, amount));
}
