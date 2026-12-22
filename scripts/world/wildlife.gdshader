shader_type spatial;
// S5-9: wings, tails and legs move here, so each creature is one instance.
// INSTANCE_CUSTOM: phase (0..1), beats (radians a second), how wide (radians), wings folded (0..1).
render_mode cull_disabled;
uniform bool swims = false;

void vertex() {
	float w = sin(TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x * 6.2832) * INSTANCE_CUSTOM.z;
	if (swims) {
		VERTEX.x += w * max(VERTEX.z + 0.06, 0.0);
	} else {
		float out_by = max(abs(VERTEX.x) - 0.045, 0.0);
		if (out_by > 0.0) {
			float fold = INSTANCE_CUSTOM.w;
			VERTEX.y += out_by * sin(w);
			VERTEX.x = sign(VERTEX.x) * (0.045 + out_by * cos(w) * (1.0 - fold * 0.92));
			VERTEX.z += out_by * fold * 0.7;
		}
	}
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.9;
}
