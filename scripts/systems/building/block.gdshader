// Textured voxel blocks. The mesher gives each face the UV of its tile in BlockTextures' atlas
// (column 0) and a vertex colour that carries ambient occlusion. This shader moves the UV to one of
// the tile's `variants` columns, chosen by an integer hash of the block's cell, so neighbouring
// blocks differ and every player sees exactly the same blocks.
// Opaque blocks must never write ALPHA (that would make them transparent: no shadows), so glass
// uses a copy compiled with SEE_THROUGH defined, and flowers one with CUTOUT (drawn from both sides).
shader_type spatial;
render_mode cull_back;

uniform sampler2D atlas : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform int variants = 4;
const float SHARPER = 0.6;
#ifdef TINT
// S5-1: grass, moss and leaves take their biome's colour. `tint_mask` says which pixels of the atlas,
// `tint_map` (BiomeTintMap) holds the colour by world x, z, halved so that 0.5 is "as painted".
uniform sampler2D tint_mask : filter_nearest_mipmap, repeat_disable;
uniform sampler2D tint_map : filter_linear, repeat_disable;
uniform vec2 tint_origin;
uniform vec2 tint_scale = vec2(8.0, 96.0); // blocks per pixel, pixels across
uniform float tint_amount = 0.0;
// S6-10: snow lying on what is open to the sky (SnowCover). `snow_map`: how high that is, by column, wrapped every 64 blocks.
uniform sampler2D snow_map : filter_nearest, repeat_enable;
uniform vec2 snow_center;
uniform float snow_sea = 0.0;
uniform float snow_amount = 0.0;
#endif
#ifdef GLOW
uniform float glow = 2.4;
#endif
#ifdef WATER
// S4-13: how much the water surface moves (GraphicsQuality: 0 on Low).
uniform float waves = 1.0;
#endif

#if defined(SWAY) || defined(RUSTLE)
// S7-15: what grows moves in the wind (BlockLibrary.set_wind). SWAY is how far, in blocks; plants (STANDING) bend from the
// root. It only looks at where a corner is in the world, so corners that touch stay together, in every chunk.
// Leaves are solid blocks, and moving those opens gaps along the trunk: their picture and light ripple instead (RUSTLE).
uniform float wind = 1.0;
#endif
#ifdef RUSTLE
uniform int leaf_rows[8]; // the leaf tiles' rows in the atlas
uniform int earth_rows[4]; // S15-5: those of the sides of grass, earth, rock and moss
#endif

#ifdef RUSTLE
// S7-19: a falling tree (TreeFallView, w = 1): each block looks as it did where it stood; xyz is where the shape's origin was.
// (Not a shader of its own: the game would stop to compile it when the first tree falls.)
uniform vec4 loose_at = vec4(0.0);
#endif

// S10-1: the silent valley (SilenceView): x, z, how far it reaches, 1 if there is one; and round each lamp lit there: x, z, how far the
// colour has come back. `hushed`: how grey, and how far inside (no snow lies there).
uniform vec4 silent = vec4(0.0);
uniform vec3 healed[8];
uniform int healed_count = 0;
varying vec2 hushed;
// S20-3: Larkfield's golden grass (AirfieldView): x, z, how far it reaches, how much of the gold is left.
uniform vec4 golden = vec4(0.0);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifdef RUSTLE
	if (loose_at.w > 0.5) {
		world_pos = VERTEX + loose_at.xyz;
		world_normal = NORMAL;
	}
#endif
	hushed = vec2(0.0);
	if (silent.w > 0.5) {
		hushed.y = 1.0 - smoothstep(silent.z - 14.0, silent.z, distance(world_pos.xz, silent.xy));
		hushed.x = hushed.y;
		if (hushed.x > 0.0) {
			for (int i = 0; i < healed_count; i++) {
				hushed.x *= healed[i].z > 0.0 ? smoothstep(healed[i].z - 5.0, healed[i].z, distance(world_pos.xz, healed[i].xy)) : 1.0;
			}
		}
	}
#ifdef SWAY
	vec3 p = world_pos;
	float gust = 0.65 + 0.35 * sin(TIME * 0.45 + p.x * 0.06 + p.z * 0.09);
	vec3 push = vec3(sin(TIME * 1.7 + p.x * 0.7 + p.z * 0.4 + p.y * 0.3), 0.0, 0.7 * sin(TIME * 1.3 + p.z * 0.8 - p.x * 0.3 + p.y * 0.4));
	push *= SWAY * gust * wind;
#ifdef STANDING
	push *= 1.0 - fract(UV.y * float(textureSize(atlas, 0).y) / 32.0);
#endif
#ifdef HANGING
	push -= world_normal * dot(push, world_normal); // along the wall it hangs on, never into it
#endif
	VERTEX += push;
#endif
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
	// S5-1: keep the whole sampled footprint inside this face's tile, or a thin line of the next tile in
	// the atlas shows along block edges. Never less than half a pixel of the tile at full size: closer to the edge the
	// sampler's rounding can still pick the neighbour (tan lines between stone blocks, seen close up).
	vec2 tiles = vec2(textureSize(atlas, 0)) / 32.0;
	vec2 in_tile = UV * tiles;
	vec2 spread = min(fwidth(in_tile) * 0.5 + 0.51 / 32.0, vec2(0.5));
	vec2 tile = floor(in_tile);
	vec2 inside_tile = in_tile - tile;
#ifdef RUSTLE
	float ripple = 0.0;
	int row = int(tile.y);
	for (int i = 0; i < 8; i++) {
		if (leaf_rows[i] == row) {
			vec3 q = world_pos;
			float gust = 0.65 + 0.35 * sin(TIME * 0.45 + q.x * 0.06 + q.z * 0.09);
			vec2 push = vec2(sin(TIME * 1.7 + q.x * 0.9 + q.z * 0.6 + q.y * 0.5), 0.6 * sin(TIME * 1.3 + q.z * 1.1 - q.x * 0.5 + q.y * 0.8));
			inside_tile = fract(inside_tile + push * gust * wind * 1.4 / 32.0);
			ripple = sin(TIME * 1.1 + q.x * 0.35 + q.z * 0.5 + q.y * 0.4) * gust * min(wind, 2.0) * 0.05;
			break;
		}
	}
#endif
	vec2 uv = (tile + clamp(inside_tile, spread, 1.0 - spread)) / tiles + vec2(column / float(variants), 0.0);
	// The variant jumps from one block to the next, so `uv` has no true slope at block edges: taken from
	// it, the mip level there is far too blurred (a tan line, the average of the whole atlas).
	// Scaled down for a slightly sharper mip level: the pixel tiles look soft otherwise (Direct3D 12 most of all).
	vec2 dx = dFdx(UV) * SHARPER;
	vec2 dy = dFdy(UV) * SHARPER;
	vec4 tex = textureGrad(atlas, uv, dx, dy);
	ALBEDO = tex.rgb * COLOR.rgb;
#ifdef RUSTLE
	ALBEDO *= 1.0 + ripple;
#endif
#ifdef TINT
	vec2 at = ((world_pos.xz - tint_origin) / tint_scale.x + 0.5) / tint_scale.y;
	ALBEDO *= mix(vec3(1.0), texture(tint_map, at).rgb * 2.0, textureGrad(tint_mask, uv, dx, dy).r * tint_amount);
	if (golden.w > 0.0) {
		float ripe = golden.w * (1.0 - smoothstep(golden.z - 60.0, golden.z, distance(world_pos.xz, golden.xy))) * textureGrad(tint_mask, uv, dx, dy).r;
		ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.3, 0.59, 0.11)) * vec3(2.35, 1.5, 0.42), ripe * 0.85);
	}
	if (snow_amount > 0.0 && world_normal.y > -0.1) {
		vec3 inside = world_pos - world_normal * 0.01;
		vec2 off = abs(world_pos.xz - snow_center);
		float near = 1.0 - smoothstep(25.0, 31.0, max(off.x, off.y));
		float top = texelFetch(snow_map, ivec2(floor(inside.xz)) & ivec2(63), 0).r;
		float grain = fract(sin(dot(floor(world_pos * 16.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float cover;
		if (world_normal.y > 0.5) {
			cover = mix(step(snow_sea, world_pos.y), step(top - 0.2, world_pos.y), near);
		} else {
#ifdef STANDING
			// S7-16: snow lies on plants: a cap where nothing of the plant is right above, and a dusting lower down.
			float up = fract(in_tile.y);
			float over = up < 0.1 ? 0.0 : textureGrad(atlas, uv - vec2(0.0, (2.5 + grain) / 32.0 / tiles.y), dx, dy).a;
			cover = max(1.0 - step(0.5, over), 0.3 * step(0.6, grain)) * step(top - 0.2, world_pos.y) * step(snow_sea, world_pos.y) * near;
			cover = mix(cover, 0.55 * step(snow_sea, world_pos.y), 1.0 - near); // far off: simply paler
#elif defined(CUTOUT)
			cover = 0.0;
#else
			// A rim over the edge of the topmost block.
			float edge = 0.8 + 0.1 * fract(sin(dot(floor((inside.xz + inside.zx) * 8.0), vec2(12.9898, 78.233))) * 43758.5453);
			cover = step(top - 0.02, ceil(inside.y)) * step(edge, fract(inside.y)) * step(snow_sea, inside.y) * near;
#ifdef RUSTLE
			// S15-5: further off than SnowDrifts lays its banks, the steps of a hill are mostly white.
			float far = smoothstep(22.0, 30.0, max(off.x, off.y));
			if (far > 0.0 && (row == earth_rows[0] || row == earth_rows[1] || row == earth_rows[2] || row == earth_rows[3])) {
				cover = max(cover, 0.8 * far * step(snow_sea, inside.y));
			}
#endif
#endif
		}
		ALBEDO = mix(ALBEDO, vec3(0.66, 0.72, 0.82) * (0.93 + 0.07 * grain) * COLOR.rgb, cover * snow_amount * (1.0 - hushed.y));
	}
#endif
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))) * vec3(0.86, 0.9, 0.95), hushed.x * 0.93);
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
#ifdef SURF
		// S5-3: the sea breaking on a beach: a lace of foam that swells and draws back.
		vec2 q = p + vec2(sin(p.y * 0.9 + t * 0.5), sin(p.x * 0.8 - t * 0.45)) * 0.45;
		float lace = abs(sin(q.x * 3.1 + sin(q.y * 2.3)) + sin(q.y * 3.4 + sin(q.x * 1.9 + 1.0)));
		float swell = 0.62 + 0.3 * sin(t * 0.8 + (p.x + p.y) * 0.12);
		float foam = 1.0 - smoothstep(swell * 0.75, swell, lace);
		ALBEDO = mix(ALBEDO, vec3(0.95, 0.98, 1.0), foam * 0.7);
		ALPHA = mix(ALPHA, 0.9, foam);
		ROUGHNESS = mix(ROUGHNESS, 0.8, foam);
#endif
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
	EMISSION = tex.rgb * smoothstep(0.55, 0.85, bright) * glow * (1.0 - 0.8 * hushed.x);
#endif
}
