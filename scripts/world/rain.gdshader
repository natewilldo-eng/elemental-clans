shader_type spatial;
// S5-10: rain (or snow): each instance is one drop falling down its own column, over and over.
// The instance stands at x, 0, z. INSTANCE_CUSTOM: phase (0..1), where it lands (y), where it starts (y),
// 1 if it is snow. A landing (`splash`) is a flat ring on the ground just after the drop is down.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float amount = 0.0;
uniform float light = 1.0;
uniform bool splash = false;
varying float shade;
varying float snow;

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float ground = INSTANCE_CUSTOM.y;
	float high = INSTANCE_CUSTOM.z;
	snow = INSTANCE_CUSTOM.w;
	float drop = max(high - ground, 0.1);
	float speed = mix(17.0, 2.2, snow);
	float t = fract(TIME * speed / drop + phase);
	vec3 base = MODEL_MATRIX[3].xyz;
	// Fewer drops while it comes on and clears (each has its own share).
	float here = step(fract(phase * 7.31), amount) * step(ground, high - 0.05);
	if (splash) {
		float s = t * drop / speed / 0.28;  // the first moments after landing
		here *= step(s, 1.0) * (1.0 - snow);
		VERTEX *= 0.05 + 0.2 * s;
		VERTEX = base + VERTEX + vec3(0.0, ground + 0.14, 0.0);
		shade = 0.75 * (1.0 - s);
	} else {
		vec3 to_cam = CAMERA_POSITION_WORLD - base;
		vec2 side = normalize(vec2(to_cam.z, -to_cam.x) + vec2(0.0001));
		vec2 size = mix(vec2(1.0, 1.0), vec2(4.0, 0.1), snow);
		float y = high - t * drop;
		vec2 sway = snow * 0.35 * vec2(sin(TIME * 0.9 + phase * 40.0), cos(TIME * 0.7 + phase * 31.0));
		VERTEX = vec3(base.x + side.x * VERTEX.x * size.x + sway.x, max(y + VERTEX.y * size.y, ground), base.z + side.y * VERTEX.x * size.x + sway.y);
		// Not right in your face, and soft where it starts.
		shade = smoothstep(1.5, 4.5, length(to_cam.xz)) * smoothstep(0.0, 0.12, t) * mix(0.34, 0.85, snow);
	}
	if (here < 0.5) {
		VERTEX = vec3(base.x, -5000.0, base.z);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = shade;
	if (splash) {
		float d = length(UV - vec2(0.5)) * 2.0;
		a *= smoothstep(0.45, 0.8, d) * (1.0 - smoothstep(0.8, 1.0, d));
	} else {
		a *= mix(1.0 - abs(UV.x - 0.5) * 1.2, 1.0 - smoothstep(0.3, 0.5, length(UV - vec2(0.5))), snow);
	}
	ALBEDO = mix(vec3(0.72, 0.8, 0.88), vec3(0.95, 0.97, 1.0), snow) * light;
	ALPHA = a;
}
