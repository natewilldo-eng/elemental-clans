shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// S18-2: a footprint, a paw print or the runners' mark in the snow (SnowTracks): each instance is a small flat grid from -0.5 to 0.5,
// laid over the snow as it is banked up there (snow_shape). INSTANCE_CUSTOM: when it was made, what it is
// (0 boot, 1 paws, 2 runners, 3 wheels), and 1 if it is in a block of snow, which does not melt.
#include "res://scripts/world/snow_shape.gdshaderinc"
uniform float amount = 0.0; // how much snow lies
uniform float now = 0.0;
uniform float life = 1500.0;
varying float left;
varying flat float kind;

void vertex() {
	kind = INSTANCE_CUSTOM.y;
	float age = now - INSTANCE_CUSTOM.x;
	left = (1.0 - smoothstep(life * 0.6, life, age)) * max(INSTANCE_CUSTOM.z, smoothstep(0.3, 0.7, amount));
	if (MODEL_MATRIX[3].y < -500.0 || left <= 0.0) {
		VERTEX = vec3(0.0);
		left = 0.0;
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		ivec2 cell = ivec2(floor(at.xz));
		if (amount > 0.0 && abs(ground(cell) - MODEL_MATRIX[3].y) < 0.6) {
			at.y = ground(cell) + bank(fract(at.xz), corners_of(cell, ground(cell))) * amount;
		}
		at.y += 0.022;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

float blob(vec2 p, vec2 at, vec2 size) {
	return 1.0 - smoothstep(0.75, 1.0, length((p - at) / size));
}

void fragment() {
	vec2 p = UV - 0.5;
	float in_it = 0.0;
	if (kind < 0.5) { // the sole and the heel of a boot; it points up the grid (-y)
		in_it = max(blob(p, vec2(0.0, -0.14), vec2(0.34, 0.31)), blob(p, vec2(0.0, 0.3), vec2(0.27, 0.17)));
	} else if (kind < 1.5) { // a pad and its toes, twice
		for (int i = 0; i < 2; i++) {
			vec2 q = p - vec2(i == 0 ? -0.24 : 0.24, i == 0 ? 0.2 : -0.2);
			in_it = max(in_it, max(blob(q, vec2(0.0, 0.07), vec2(0.13, 0.11)), max(blob(q, vec2(-0.1, -0.08), vec2(0.06)), max(blob(q, vec2(0.0, -0.12), vec2(0.06)), blob(q, vec2(0.1, -0.08), vec2(0.06))))));
		}
	} else if (kind < 2.5) {
		in_it = 1.0 - smoothstep(0.05, 0.085, abs(abs(p.x) - 0.4));
	} else {
		in_it = (1.0 - smoothstep(0.09, 0.12, abs(abs(p.x) - 0.38))) * (0.65 + 0.35 * step(0.5, fract(UV.y * 3.0)));
	}
	ALBEDO = vec3(0.36, 0.44, 0.58);
	ROUGHNESS = 1.0;
	ALPHA = in_it * left * 0.68;
}
