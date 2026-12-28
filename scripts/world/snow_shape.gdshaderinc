// S15-5, S18-2: how high snow lies banked up (SnowDrifts, SnowTracks). `snow_map`: as in block.gdshader.
uniform sampler2D snow_map : filter_nearest, repeat_enable;
const float LEAN = 0.38; // a step of one block is filled to its top; against anything higher the snow only leans
const ivec2 AROUND[8] = {ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1), ivec2(-1, 0), ivec2(-1, -1), ivec2(0, -1), ivec2(1, -1)};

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

// How high it lies in the corners (0, 0), (1, 0), (0, 1) and (1, 1) of the block `cell`, whose ground is at `y`.
vec4 corners_of(ivec2 cell, float y) {
	float up[8];
	for (int i = 0; i < 8; i++) {
		float g = ground(cell + AROUND[i]);
		up[i] = g < -500.0 ? 0.0 : g - y;
	}
	return vec4(corner(up[4], up[5], up[6]), corner(up[6], up[7], up[0]), corner(up[2], up[3], up[4]), corner(up[0], up[1], up[2]));
}

// How high it lies at p in the block.
float bank(vec2 p, vec4 corners) {
	return pow(mix(mix(corners.x, corners.y, p.x), mix(corners.z, corners.w, p.x), p.y), 1.25);
}
