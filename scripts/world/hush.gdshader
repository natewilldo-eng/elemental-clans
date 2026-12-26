shader_type spatial;
// S13-1: the Hush (HeartView): a tall, bowed figure of mist without a face. Its shape is made here from a plain cylinder: UV.y goes
// from the top (0) to the hem (0.5). `lean`: which way it bows and how far; `fade`: how much of it there is.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec2 lean = vec2(0.0);
uniform float fade = 1.0;
uniform float thick = 1.0;
uniform float tall = 5.0;
uniform vec3 color : source_color = vec3(0.45, 0.49, 0.58);
varying float h;
varying float round_it;

float shape(float up) {
	// A long hem, sloping shoulders, and a drooping hood that runs into them.
	float hem = mix(1.9, 0.86, pow(smoothstep(0.0, 0.7, up), 0.8));
	float hood = mix(hem, 0.47, smoothstep(0.62, 0.84, up));
	return hood * sqrt(max(1.0 - pow(smoothstep(0.84, 1.0, up), 2.2), 0.0));
}

void vertex() {
	h = 1.0 - clamp(UV.y * 2.0, 0.0, 1.0);  // (a cylinder's side has the upper half of the picture)
	round_it = UV.x * TAU;
	vec2 dir = normalize(VERTEX.xz + vec2(0.0001));
	float folds = sin(round_it * 7.0 + h * 3.0 + TIME * 0.35) * 0.09 + sin(round_it * 3.0 - TIME * 0.5 + h * 5.0) * 0.12;
	float r = shape(h) * thick * (1.0 + folds * (1.0 - h));
	float bow = length(lean);
	VERTEX.xz = dir * r + vec2(sin(TIME * 0.4 + h * 2.0), cos(TIME * 0.33 + h * 2.3)) * 0.12 * h;
	VERTEX.y = h * tall;
	VERTEX.xz += lean * (h * h * 1.0 + smoothstep(0.7, 1.0, h) * 0.5);
	VERTEX.y -= bow * h * h * 0.75;
	NORMAL = normalize(vec3(dir.x, 0.25 * h, dir.y));
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float streaks = 0.75 + 0.25 * sin(round_it * 11.0 + sin(h * 9.0 - TIME * 0.6) * 1.4);
	float hem = smoothstep(0.0, 0.4, h);
	// The hollow of the hood is darker: that is all there is to see of it.
	vec3 c = mix(color * 0.55, color, streaks * (0.55 + 0.45 * h));
	ALBEDO = c * (0.75 + 0.25 * facing);
	ALPHA = clamp(fade * hem * streaks * pow(facing, 1.25) * 0.8, 0.0, 1.0);
}
