// Textured voxel blocks. The mesher gives each face the UV of its tile in BlockTextures' atlas
// (column 0) and a vertex colour that carries ambient occlusion. This shader moves the UV to one of
// the tile's `variants` columns, chosen by an integer hash of the block's cell, so neighbouring
// blocks differ and every player sees exactly the same blocks.
// Opaque blocks must never write ALPHA (that would make them transparent: no shadows), so glass
// uses a copy compiled with SEE_THROUGH defined, and flowers one with CUTOUT (drawn from both sides).
shader_type spatial;
render_mode cull_back;

uniform sampler2D atlas : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform int variants = 3;
#ifdef GLOW
uniform float glow = 2.4;
#endif
#ifdef WATER
// S4-13: how much the water surface moves (GraphicsQuality: 0 on Low).
uniform float waves = 1.0;
#endif

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Step a little into the block this face belongs to, then take its cell.
	ivec3 cell = ivec3(floor(world_pos - world_normal * 0.01));
	uint h = (uint(cell.x) * 73856093u) ^ (uint(cell.y) * 19349663u) ^ (uint(cell.z) * 83492791u);
	h ^= h >> 13u;
	h *= 1274126177u;
	h ^= h >> 16u;
	float column = float(h % uint(variants));
#ifdef WATER
	column = 0.0; // one calm tile: neighbouring water cells that differ look like a checkerboard
#endif
	vec2 uv = UV + vec2(column / float(variants), 0.0);
	vec4 tex = texture(atlas, uv);
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.95;
#ifdef SEE_THROUGH
	ALPHA = tex.a; // glass only: BlockLibrary compiles a copy with SEE_THROUGH defined
#endif
#ifdef WATER
	// Still water (S4-4): a smooth, shiny surface. Compiled with SEE_THROUGH as well.
	// S4-13: gentle moving ripples on the top, and more of the sky (less of the bottom) at low angles.
	ROUGHNESS = 0.05;
	SPECULAR = 0.65;
	if (world_normal.y > 0.5) {
		float t = TIME * waves;
		vec2 p = world_pos.xz;
		float dx = cos(p.x * 1.3 + t * 1.1) * 0.6 + cos((p.x + p.y) * 2.3 - t * 1.7) * 0.4 + cos(p.x * 4.1 - p.y * 1.9 + t * 2.3) * 0.2;
		float dz = cos(p.y * 1.1 - t * 0.9) * 0.6 + cos((p.y - p.x) * 2.7 + t * 1.5) * 0.4 + cos(p.y * 3.7 + p.x * 2.1 - t * 2.1) * 0.2;
		vec3 n = normalize(vec3(-dx * 0.07 * waves, 1.0, -dz * 0.07 * waves));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		ALPHA = mix(tex.a, 1.0, pow(1.0 - facing, 3.0) * 0.7);
		// Light catching the tops of the ripples.
		float crest = sin(p.x * 1.3 + t * 1.1) * 0.6 + sin((p.x + p.y) * 2.3 - t * 1.7) * 0.4 + sin(p.y * 1.1 - t * 0.9) * 0.6;
		ALBEDO += vec3(0.06, 0.09, 0.11) * smoothstep(0.9, 1.5, crest) * waves;
	}
#endif
#ifdef CUTOUT
	// Flowers: pixels are either there or not. Alpha scissor keeps them in the opaque pipeline
	// (they still cast and receive shadows).
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
#ifdef GLOW
	// Glowing plants (glowcaps): their bright pixels give off a soft light of their own colour, which
	// shows most at night. Darker pixels (stems) do not glow.
	float bright = max(tex.r, max(tex.g, tex.b));
	EMISSION = tex.rgb * smoothstep(0.55, 0.85, bright) * glow;
#endif
}
