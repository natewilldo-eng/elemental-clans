class_name LookStyles
extends RefCounted
## S5-0: the look sheet. The same everyday blocks drawn three ways, so the family can choose the
## style before Spike 5 redraws the textures (S5-1):
##   "today"     - the textures as they are (BlockTextures)
##   "clean"     - flatter colour in a few tones, crisp edges, little speckle
##   "painterly" - soft shifts of hue, brush-like dabs, no hard pixel noise
## Only the tiles in STYLED change; every other tile stays as today. Generated in code (no assets).
## `/look clean|painterly|today` switches the running game (on this PC only); see apply().

const STYLES: Array[String] = ["today", "clean", "painterly"]
## The tiles the sheet redraws.
const STYLED: Array[int] = [BlockTextures.Tile.GRASS_TOP, BlockTextures.Tile.GRASS_SIDE, BlockTextures.Tile.DIRT,
	BlockTextures.Tile.STONE, BlockTextures.Tile.LOG_SIDE, BlockTextures.Tile.LOG_TOP, BlockTextures.Tile.LEAVES,
	BlockTextures.Tile.PLANKS]

const T := BlockTextures.TILE

static var _cache: Dictionary = {}  # style -> ImageTexture


## One tile of `kind` in `style` (any tile not in STYLED, or style "today": as today).
static func tile(style: String, kind: int, variant: int) -> Image:
	if style == "today" or not kind in STYLED:
		return BlockTextures.make_tile(kind, variant)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5000 + kind * 37 + variant * 7919 + (0 if style == "clean" else 100003)
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	if style == "clean":
		_clean(img, kind, rng)
	else:
		_painterly(img, kind, rng)
	return img


## The whole atlas in `style`, laid out exactly as BlockTextures.make_image().
static func make_image(style: String) -> Image:
	var img := Image.create(T * BlockTextures.VARIANTS, T * BlockTextures.TILE_COUNT, false, Image.FORMAT_RGBA8)
	for row in range(BlockTextures.TILE_COUNT):
		for v in range(BlockTextures.VARIANTS):
			img.blit_rect(tile(style, row, v), Rect2i(0, 0, T, T), Vector2i(v * T, row * T))
	return img


## The atlas texture for `style` (cached, mipmapped).
static func atlas(style: String) -> ImageTexture:
	if style == "today":
		return BlockTextures.atlas()
	if not _cache.has(style):
		var img := make_image(style)
		img.generate_mipmaps()
		_cache[style] = ImageTexture.create_from_image(img)
	return _cache[style]


## Draws the world in `style` from now on (this PC only: nothing is saved or sent). Returns false
## for an unknown style.
static func apply(style: String) -> bool:
	if not style in STYLES:
		return false
	var tex := atlas(style)
	for m: ShaderMaterial in BlockLibrary.last_materials:
		if is_instance_valid(m):
			m.set_shader_parameter("atlas", tex)
	return true


# --- Clean: few tones, crisp edges ----------------------------------------------------------------

static func _clean(img: Image, kind: int, rng: RandomNumberGenerator) -> void:
	match kind:
		BlockTextures.Tile.GRASS_TOP:
			_tones(img, rng, Color(0.4, 0.66, 0.3), 3, 0.045)
			for i in 10:  # a few tidy blades
				var x := rng.randi_range(0, T - 1)
				var y := rng.randi_range(0, T - 1)
				img.set_pixel(x, y, Color(0.5, 0.75, 0.36))
				img.set_pixel(x, (y + 1) % T, Color(0.45, 0.7, 0.33))
		BlockTextures.Tile.DIRT:
			_tones(img, rng, Color(0.5, 0.36, 0.23), 2, 0.05)
			_pebbles(img, rng, 6, Color(0.6, 0.48, 0.36))
		BlockTextures.Tile.GRASS_SIDE:
			_tones(img, rng, Color(0.5, 0.36, 0.23), 2, 0.05)
			_pebbles(img, rng, 4, Color(0.6, 0.48, 0.36))
			var edge := BlockTextures._noise_grid(rng, 4)
			for x in T:
				var d := 6 + int(BlockTextures._sample(edge, 4, x, 0) * 3.0)
				for y in d:
					img.set_pixel(x, y, Color(0.4, 0.66, 0.3) if y < d - 1 else Color(0.3, 0.52, 0.23))
		BlockTextures.Tile.STONE:
			_tones(img, rng, Color(0.55, 0.54, 0.52), 3, 0.06)
			_outline_cells(img, rng, 5, Color(0.42, 0.41, 0.4))
		BlockTextures.Tile.LOG_SIDE:
			var cols := BlockTextures._noise_grid(rng, 4)
			for y in T:
				for x in T:
					var v := BlockTextures._sample(cols, 4, x, 0)
					img.set_pixel(x, y, Color(0.36, 0.25, 0.15) if v < 0.42 else Color(0.44, 0.31, 0.19))
		BlockTextures.Tile.LOG_TOP:
			var c0 := Vector2(T / 2.0 - 0.5, T / 2.0 - 0.5)
			for y in T:
				for x in T:
					var d := Vector2(x, y).distance_to(c0)
					var c := Color(0.73, 0.58, 0.36) if int(d / 3.0) % 2 == 0 else Color(0.66, 0.51, 0.31)
					if d > T * 0.46:
						c = Color(0.4, 0.28, 0.17)
					img.set_pixel(x, y, c)
		BlockTextures.Tile.LEAVES:
			_tones(img, rng, Color(0.26, 0.5, 0.22), 3, 0.08)
			for i in 14:  # tidy leaf shapes: a light top-left, dark bottom-right
				var cx := rng.randi_range(0, T - 1)
				var cy := rng.randi_range(0, T - 1)
				for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var q := Vector2i(posmod(cx + d.x, T), posmod(cy + d.y, T))
					img.set_pixelv(q, Color(0.36, 0.62, 0.3) if d == Vector2i.ZERO else Color(0.3, 0.55, 0.25))
				img.set_pixel(posmod(cx + 2, T), posmod(cy + 2, T), Color(0.16, 0.33, 0.15))
		BlockTextures.Tile.PLANKS:
			for board in 4:
				var tone := 0.04 * float(board % 2)
				var seam := rng.randi_range(4, T - 4)
				for y in range(board * 8, board * 8 + 8):
					for x in T:
						var c := BlockTextures._shade(Color(0.74, 0.57, 0.35), tone)
						if y == board * 8 + 7:
							c = Color(0.46, 0.33, 0.2)
						elif x == seam and board % 2 == 1:
							c = Color(0.52, 0.38, 0.23)
						img.set_pixel(x, y, c)


## `levels` flat tones of `base`, `step` apart, in big soft-edged patches.
static func _tones(img: Image, rng: RandomNumberGenerator, base: Color, levels: int, step: float) -> void:
	var big := BlockTextures._noise_grid(rng, 4)
	for y in T:
		for x in T:
			var v := BlockTextures._sample(big, 4, x, y)
			var k := clampi(int(v * levels), 0, levels - 1)
			img.set_pixel(x, y, BlockTextures._shade(base, (k - (levels - 1) * 0.5) * step))


static func _pebbles(img: Image, rng: RandomNumberGenerator, n: int, c: Color) -> void:
	for i in n:
		var x := rng.randi_range(0, T - 1)
		var y := rng.randi_range(0, T - 1)
		img.set_pixel(x, y, c)
		img.set_pixel((x + 1) % T, y, c.darkened(0.15))


## Stone in a few large cells with a thin darker joint between them.
static func _outline_cells(img: Image, rng: RandomNumberGenerator, cells: int, joint: Color) -> void:
	var pts: Array[Vector2] = []
	for i in cells:
		pts.append(Vector2(rng.randf() * T, rng.randf() * T))
	for y in T:
		for x in T:
			var a := INF
			var b := INF
			for p: Vector2 in pts:
				for ox in [-T, 0, T]:
					for oy in [-T, 0, T]:
						var d := Vector2(x, y).distance_to(p + Vector2(ox, oy))
						if d < a:
							b = a
							a = d
						elif d < b:
							b = d
			if b - a < 1.2:
				img.set_pixel(x, y, joint)


# --- Painterly: soft hue shifts and brush dabs ----------------------------------------------------

static func _painterly(img: Image, kind: int, rng: RandomNumberGenerator) -> void:
	match kind:
		BlockTextures.Tile.GRASS_TOP:
			_wash(img, rng, [Color(0.42, 0.64, 0.24), Color(0.27, 0.52, 0.3), Color(0.56, 0.68, 0.26)])
			_dabs(img, rng, 90, [Color(0.58, 0.77, 0.34), Color(0.22, 0.44, 0.2), Color(0.66, 0.74, 0.34)], 1.0, 2.4, 0.6)
		BlockTextures.Tile.DIRT:
			_wash(img, rng, [Color(0.5, 0.35, 0.22), Color(0.44, 0.32, 0.23), Color(0.55, 0.4, 0.25)])
			_dabs(img, rng, 30, [Color(0.6, 0.47, 0.33), Color(0.36, 0.25, 0.16)], 1.2, 1.2, 0.4)
		BlockTextures.Tile.GRASS_SIDE:
			_wash(img, rng, [Color(0.5, 0.35, 0.22), Color(0.44, 0.32, 0.23), Color(0.55, 0.4, 0.25)])
			_dabs(img, rng, 20, [Color(0.6, 0.47, 0.33), Color(0.36, 0.25, 0.16)], 1.2, 1.2, 0.4)
			var edge := BlockTextures._noise_grid(rng, 8)
			for x in T:
				var d := 5.0 + BlockTextures._sample(edge, 8, x, 0) * 5.0
				for y in int(ceil(d)) + 2:
					var a := clampf(d - y, 0.0, 1.0)  # a soft lower edge
					var g := Color(0.44, 0.66, 0.27).lerp(Color(0.3, 0.52, 0.24), y / d)
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(g, a))
		BlockTextures.Tile.STONE:
			_wash(img, rng, [Color(0.56, 0.53, 0.48), Color(0.44, 0.46, 0.5), Color(0.62, 0.58, 0.52)])
			_dabs(img, rng, 55, [Color(0.7, 0.67, 0.62), Color(0.36, 0.36, 0.39), Color(0.5, 0.47, 0.42)], 2.0, 1.4, 0.55)
			for i in 2:  # soft cracks
				var p := Vector2(rng.randf() * T, rng.randf() * T)
				for s in 10:
					_blend(img, Vector2i(int(p.x), int(p.y)), Color(0.36, 0.35, 0.36), 0.35)
					p += Vector2(rng.randf_range(-1.0, 1.0), 1.0)
		BlockTextures.Tile.LOG_SIDE:
			_wash(img, rng, [Color(0.42, 0.3, 0.19), Color(0.36, 0.27, 0.2), Color(0.47, 0.33, 0.2)])
			_dabs(img, rng, 45, [Color(0.3, 0.21, 0.13), Color(0.52, 0.38, 0.24)], 0.8, 3.0, 0.4)
		BlockTextures.Tile.LOG_TOP:
			var c0 := Vector2(T / 2.0 - 0.5, T / 2.0 - 0.5)
			for y in T:
				for x in T:
					var d := Vector2(x, y).distance_to(c0)
					var c := Color(0.74, 0.58, 0.36).lerp(Color(0.64, 0.48, 0.3), 0.5 + 0.5 * sin(d * 1.1))
					if d > T * 0.44:
						c = c.lerp(Color(0.4, 0.29, 0.18), clampf((d - T * 0.44) / 2.0, 0.0, 1.0))
					img.set_pixel(x, y, c)
			_dabs(img, rng, 12, [Color(0.78, 0.63, 0.4)], 1.5, 1.5, 0.25)
		BlockTextures.Tile.LEAVES:
			_wash(img, rng, [Color(0.25, 0.47, 0.2), Color(0.2, 0.42, 0.25), Color(0.32, 0.52, 0.2)])
			_dabs(img, rng, 60, [Color(0.18, 0.34, 0.15), Color(0.2, 0.38, 0.2)], 1.8, 1.8, 0.5)
			_dabs(img, rng, 45, [Color(0.4, 0.62, 0.28), Color(0.5, 0.68, 0.3)], 1.3, 1.3, 0.55)
		BlockTextures.Tile.PLANKS:
			_wash(img, rng, [Color(0.74, 0.56, 0.34), Color(0.7, 0.52, 0.33), Color(0.78, 0.6, 0.36)])
			for board in 4:
				for x in T:
					_blend(img, Vector2i(x, board * 8 + 7), Color(0.45, 0.32, 0.2), 0.7)
					_blend(img, Vector2i(x, board * 8), Color(0.85, 0.7, 0.48), 0.25)
			_dabs(img, rng, 40, [Color(0.62, 0.46, 0.28), Color(0.82, 0.65, 0.42)], 3.0, 0.6, 0.3)


## A smooth wash between `colors` by two scales of soft noise: the hue drifts, not just the light.
static func _wash(img: Image, rng: RandomNumberGenerator, colors: Array) -> void:
	var a := BlockTextures._noise_grid(rng, 3)
	var b := BlockTextures._noise_grid(rng, 6)
	for y in T:
		for x in T:
			var u := BlockTextures._sample(a, 3, x, y)
			var v := BlockTextures._sample(b, 6, x, y)
			var c: Color = (colors[0] as Color).lerp(colors[1], u).lerp(colors[2], v * 0.6)
			img.set_pixel(x, y, c)


## `n` soft oval dabs of the `colors`, `rx` by `ry` pixels, blended at up to `strength`.
static func _dabs(img: Image, rng: RandomNumberGenerator, n: int, colors: Array, rx: float, ry: float, strength: float) -> void:
	for i in n:
		var c: Color = colors[rng.randi() % colors.size()]
		var cx := rng.randf() * T
		var cy := rng.randf() * T
		var sx := rx * rng.randf_range(0.7, 1.3)
		var sy := ry * rng.randf_range(0.7, 1.3)
		for dy in range(-int(ceil(sy)), int(ceil(sy)) + 1):
			for dx in range(-int(ceil(sx)), int(ceil(sx)) + 1):
				var e := pow(dx / sx, 2) + pow(dy / sy, 2)
				if e <= 1.0:
					_blend(img, Vector2i(int(cx) + dx, int(cy) + dy), c, strength * (1.0 - e * 0.7))


static func _blend(img: Image, p: Vector2i, c: Color, a: float) -> void:
	var q := Vector2i(posmod(p.x, T), posmod(p.y, T))
	img.set_pixelv(q, img.get_pixelv(q).lerp(c, clampf(a, 0.0, 1.0)))
