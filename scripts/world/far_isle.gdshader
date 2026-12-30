shader_type spatial;
// S23-2: the Storm Isles from afar (StormView), fading into the haze.
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;
uniform vec3 haze : source_color = vec3(0.7, 0.8, 0.9);
uniform float hazy = 0.0;

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 1.0;
	FOG = vec4(haze, hazy);
}
