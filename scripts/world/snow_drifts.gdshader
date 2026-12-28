shader_type spatial;
// S15-5: snow banked up in the corners of steps (SnowDrifts): each instance is one block's top, a flat grid from 0 to 1.
// How high the snow lies in it follows from how high the ground is in the eight columns round it (`snow_map`, as in
// block.gdshader). It takes the colour of the snow there.
uniform float amount = 0.0;
uniform vec2 snow_center;
uniform vec4 silent = vec4(0.0); // (SilenceView: no snow lies in there)
#include "res://scripts/world/snow_shape.gdshaderinc"
varying vec3 at;
varying float high;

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
		vec4 corners = corners_of(cell, MODEL_MATRIX[3].y);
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
