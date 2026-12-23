// Haven's sky (S4-13). DayNight sets the colours for the hour (data/day_night.json); this draws them:
// a gradient from the horizon to the top, the sun and moon with a warm glow around the sun when it is
// low, stars at night, and slow clouds lit by the sun. Below the horizon it fades into the fog colour,
// so where the drawn land ends does not show as a band.
shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.25, 0.5, 0.83);
uniform vec3 sky_horizon : source_color = vec3(0.74, 0.85, 0.93);
uniform vec3 below : source_color = vec3(0.72, 0.8, 0.9);
uniform sampler2D stars : filter_linear;
uniform float stars_amount = 0.0;
// Clouds: a tiling noise texture, how much of the sky they cover, their colour and how far they have
// drifted (DayNight moves it, so every frame does not need TIME).
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform bool clouds_on = true;
uniform float cloud_cover = 0.45;
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.7, 0.75, 0.82);
uniform vec2 cloud_drift = vec2(0.0);
// The sun's glow: strongest when the sun is low (sunrise and sunset).
uniform vec3 glow_color : source_color = vec3(1.0, 0.6, 0.3);
uniform float glow_amount = 0.0;
// S6-24: a rainbow round `bow_dir` (away from the sun), and a falling star between two directions.
uniform vec3 bow_dir = vec3(0.0, -0.2, 1.0);
uniform float bow_amount = 0.0;
uniform vec3 streak_tail = vec3(0.0, 1.0, 0.0);
uniform vec3 streak_head = vec3(0.0, 1.0, 0.0);
uniform float streak_amount = 0.0;

vec3 disc(vec3 dir, vec3 light_dir, vec3 color, float energy, float size) {
	float c = dot(dir, light_dir);
	float edge = cos(size);
	float inside = smoothstep(edge - 0.0015, edge + 0.0005, c);
	return color * inside * (2.0 + energy * 4.0);
}

void sky() {
	vec3 dir = EYEDIR;
	float up = dir.y;
	// The sky: horizon colour low down, top colour high up (a soft curve, not a straight line).
	vec3 col = mix(sky_horizon, sky_top, pow(clamp(up, 0.0, 1.0), 0.55));
	// Below the horizon: the fog colour, so distant land melts into it.
	col = mix(col, below, smoothstep(0.02, -0.06, up));
	if (AT_CUBEMAP_PASS) {
		COLOR = col;
	} else {
		// Stars (drawn from a panorama; faded out near the horizon).
		if (stars_amount > 0.001 && up > 0.0) {
			vec3 s = texture(stars, SKY_COORDS).rgb;
			// Only where the sky is dark: stars do not show through a bright sunset.
			float dark = 1.0 - smoothstep(0.08, 0.35, dot(col, vec3(0.3, 0.5, 0.2)));
			col += s * stars_amount * 1.5 * dark * smoothstep(0.0, 0.25, up);
		}
		// The sun's warm glow, wide and low, and the sun and moon themselves.
		if (LIGHT0_ENABLED) {
			float toward = max(dot(dir, LIGHT0_DIRECTION), 0.0);
			float low = 1.0 - smoothstep(-0.1, 0.5, up);
			col += glow_color * glow_amount * (pow(toward, 6.0) * 0.7 + pow(toward, 40.0) * 0.6) * (0.4 + 0.6 * low);
			if (up > -0.02) col += disc(dir, LIGHT0_DIRECTION, LIGHT0_COLOR, LIGHT0_ENERGY, LIGHT0_SIZE * 0.5 + 0.02);
		}
		if (LIGHT1_ENABLED && up > -0.02) {
			col += disc(dir, LIGHT1_DIRECTION, vec3(0.85, 0.9, 1.0), 0.0, 0.03) * 0.6;
		}
		// Clouds: a layer high above, seen at an angle; thinner towards the horizon.
		if (clouds_on && up > 0.02) {
			vec2 uv = dir.xz / (up + 0.12) * 0.22 + cloud_drift;
			float n = texture(cloud_noise, uv).r * 0.7 + texture(cloud_noise, uv * 2.7 + cloud_drift * 0.6).r * 0.3;
			float c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
			c *= smoothstep(0.02, 0.22, up);
			vec3 lit = mix(cloud_shade, cloud_color, smoothstep(0.45, 0.95, n));
			col = mix(col, lit, c * 0.92);
		}
		if (bow_amount > 0.0 && up > -0.02) {
			float across = (acos(clamp(dot(dir, bow_dir), -1.0, 1.0)) - 0.70) / 0.085;  // 0 violet (inside) .. 1 red
			if (across > 0.0 && across < 1.0) {
				vec3 hue = clamp(abs(mod((1.0 - smoothstep(0.1, 0.9, across)) * 4.7 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
				float band = smoothstep(0.0, 0.25, across) * (1.0 - smoothstep(0.85, 1.0, across));
				col = mix(col, hue, band * bow_amount * 0.42 * smoothstep(-0.02, 0.12, up));
			}
		}
		if (streak_amount > 0.0) {
			vec3 along = streak_head - streak_tail;
			float t = clamp(dot(dir - streak_tail, along) / max(dot(along, along), 0.000001), 0.0, 1.0);
			float off = length(dir - streak_tail - along * t);
			col += vec3(0.85, 0.93, 1.0) * streak_amount * t * t * (1.0 - smoothstep(0.0012, 0.0045, off)) * 1.6;
		}
	}
	COLOR = col;
}
