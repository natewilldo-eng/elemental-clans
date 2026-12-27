shader_type spatial;
// S15-5: snow banked up in the corners of steps (SnowDrifts): each instance is one block's top, a flat grid from 0 to 1.
// How high the snow lies in it follows from how high the ground is in the eight columns round it (`snow_map`, as in
// block.gdshader). It takes the colour of the snow there.
uniform sampler2D snow_map : filter_nearest, repeat_enable;
uniform float amount = 0.0;
uniform vec2 snow_center;
uniform vec4 silent = vec4(0.0); // (SilenceView: no snow lies in there)
const float LEAN = 0.38; // a step of one block is filled to its top; against anything higher the snow only leans
const ivec2 AROUND[8] = {ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1), ivec2(-1, 0), ivec2(-1, -1), ivec2(0, -1), ivec2(1, -1)};
varying vec3 at;
varying float high;

// The height of the ground in column c (a quarter over: no snow stays there, and it is a block less).
float ground(ivec2 c) {
	float top = texelFetch(snow_map, c & ivec2(63), 0).r;
	return fract(top) == 0.25 || fract(top) == 0.75 ? top - 1.25 : top;
}

// How high the snow lies in the corner between neighbours a, b and c (`up`: how much higher each is): blocks that share a
// corner agree on it, so a slope is one smooth sheet. Beside anything lower there is none.
float corner(float a, float b, float c) {
	if (min(a, min(b, c)) < -0.05) {
		return 0.0;
	}
	vec3 up = vec3(a, b, c);
	up = mix(up, vec3(LEAN), step(1.05, up));
	return max(up.x, max(up.y, up.z));
}

// How high it lies at p in the block; `corners`: at (0, 0), (1, 0), (0, 1) and (1, 1).
float bank(vec2 p, vec4 corners) {
	return pow(mix(mix(corners.x, corners.y, p.x), mix(corners.z, corners.w, p.x), p.y), 1.25);
}

void vertex() {
	high = 0.0;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (MODEL_MATRIX[3].y > -500.0) { // (else there is no bank in it: SnowDrifts keeps it far below)
		vec2 off = abs(at.xz - snow_center);
		float there = amount * (1.0 - smoothstep(24.0, 30.0, max(off.x, off.y)));
		if (silent.w > 0.5) {
			there *= smoothstep(silent.z - 14.0, silent.z, distance(at.xz, silent.xy));
		}
		ivec2 cell = ivec2(floor(MODEL_MATRIX[3].xz + 0.5));
		float up[8];
		for (int i = 0; i < 8; i++) {
			float g = ground(cell + AROUND[i]);
			up[i] = g < -500.0 ? 0.0 : g - MODEL_MATRIX[3].y;
		}
		vec4 corners = vec4(corner(up[4], up[5], up[6]), corner(up[6], up[7], up[0]), corner(up[2], up[3], up[4]), corner(up[0], up[1], up[2]));
		vec2 p = VERTEX.xz;
		high = bank(p, corners) * there;
		vec2 a = max(p - 0.06, 0.0);
		vec2 b = min(p + 0.06, 1.0);
		vec2 slope = vec2(bank(vec2(b.x, p.y), corners) - bank(vec2(a.x, p.y), corners), bank(vec2(p.x, b.y), corners) - bank(vec2(p.x, a.y), corners)) / (b - a);
		NORMAL = normalize(vec3(-slope.x * there, 1.0, -slope.y * there));
		VERTEX.y += high;
		at.y += high;
	}
}

void fragment() {
	if (high < 0.015) {
		discard;
	}
	float grain = fract(sin(dot(floor(at * 16.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = vec3(0.66, 0.72, 0.82) * (0.93 + 0.07 * grain);
	ROUGHNESS = 0.95;
}
