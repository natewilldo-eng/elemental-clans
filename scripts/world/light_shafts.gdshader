shader_type spatial;
// S5-10: one shaft of light: a soft strip from under a tree's crown to the ground, along the sun's light
// and always turned to face you. INSTANCE_CUSTOM: phase (0..1), width, how high it starts above the ground.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec3 along = vec3(0.6, -0.7, 0.2);  // the way the light goes (never flatter than LightShafts.FLATTEST)
uniform vec3 color : source_color = vec3(1.0, 0.8, 0.5);
uniform float strength = 0.0;
varying float shade;

void vertex() {
	vec3 top = MODEL_MATRIX[3].xyz;
	float len = INSTANCE_CUSTOM.z / max(-along.y, 0.2);
	float v = 1.0 - UV.y;
	vec3 mid = top + along * len * 0.5;
	vec3 to_cam = CAMERA_POSITION_WORLD - mid;
	vec3 side = normalize(cross(along, to_cam) + vec3(0.0001, 0.0, 0.0));
	float wide = INSTANCE_CUSTOM.y * (0.75 + 0.5 * (1.0 - v));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(top + along * len * (1.0 - v) + side * (UV.x - 0.5) * wide, 1.0)).xyz;
	// It breathes a little, as leaves move; soft close up and far off.
	float breathe = 0.75 + 0.25 * sin(TIME * 0.5 + INSTANCE_CUSTOM.x * 40.0);
	float d = length(to_cam);
	shade = strength * breathe * smoothstep(3.0, 10.0, d) * (1.0 - smoothstep(30.0, 44.0, d));
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float a = across * across * (3.0 - 2.0 * across);
	a *= smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	ALBEDO = color;
	ALPHA = a * shade;
}
