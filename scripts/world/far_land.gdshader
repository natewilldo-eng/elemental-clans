shader_type spatial;
// S8-4: the land beyond the loaded land (FarLand), fading into the colour of the sky at the horizon.
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled;

uniform float near = 64.0;
uniform float reach = 512.0;
uniform vec3 horizon : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 haze_color : source_color = vec3(0.7, 0.8, 0.9);
uniform float haze_density = 0.001;
uniform float snow = 0.0;
// S10-1: the silent valley (SilenceView): x, z, how far it reaches, 1 if there is one.
uniform vec4 silent = vec4(0.0);
// S20-3: the golden grass of the airfield, as in the block shader.
uniform vec4 golden = vec4(0.0);

// S22-3: which squares of 32 blocks near the camera have their real land (FarLand._find_holes).
uniform sampler2D drawn : filter_nearest, repeat_disable, hint_default_white;
uniform vec2 drawn_corner = vec2(0.0);

varying vec2 off;
varying vec3 up;
varying vec2 place;
varying vec3 there;
varying vec3 side;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = w.xz;
	there = w;
	side = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	off = w.xz - CAMERA_POSITION_WORLD.xz;
	// Under the real land where the two meet.
	VERTEX.y -= 4.0 * (1.0 - smoothstep(near + 8.0, near + 56.0, max(abs(off.x), abs(off.y))));
	up = NORMAL;
}

void fragment() {
	if (max(abs(off.x), abs(off.y)) < near - 20.0 && texture(drawn, (place - drawn_corner) / 512.0).r > 0.5) {
		discard;
	}
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	// S26-1: crowns are made of leaves and meadows are not all one green: block by block, lost again in the distance.
	float clear = 1.0 - smoothstep(150.0, 340.0, length(off));
	if (clear > 0.0) {
		bool crown = COLOR.a > 0.3 && COLOR.a < 0.5;
		vec3 at = crown ? floor(there - side * 0.02) : vec3(floor(place / 2.0), 0.0).xzy;
		float h = fract(sin(dot(at, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		if (crown) {
			c *= 1.0 + clear * (h * 0.5 - 0.2);
		} else if (COLOR.a > 0.5) {
			c *= 1.0 + clear * (h * 0.12 - 0.06);
		}
	}
	c = mix(c, vec3(0.66, 0.72, 0.82), snow * smoothstep(0.3, 0.8, up.y) * COLOR.a);
	if (golden.w > 0.0) {
		float ripe = golden.w * (1.0 - smoothstep(golden.z - 60.0, golden.z, distance(place, golden.xy))) * step(c.r, c.g);
		c = mix(c, dot(c, vec3(0.3, 0.59, 0.11)) * vec3(2.35, 1.5, 0.42), ripe * 0.85);
	}
	if (silent.w > 0.5) {
		float hushed = 1.0 - smoothstep(silent.z - 14.0, silent.z, distance(place, silent.xy));
		c = mix(c, mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), haze_color * 0.62, 0.55), hushed * 0.9);
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	float d = length(off);
	float haze = 1.0 - exp(-haze_density * d);
	float gone = smoothstep(reach * 0.35, reach * 0.98, d);
	FOG = vec4(mix(haze_color, horizon, gone), max(haze, gone));
}
