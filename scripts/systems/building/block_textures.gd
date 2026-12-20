class_name BlockTextures
extends RefCounted
## Block textures, generated in code (no image assets, nothing to license). Deterministic: the same
## atlas every run, on every PC.
##
## The atlas is a grid of TILE x TILE pixel tiles: one ROW per tile kind (see Tile), and VARIANTS
## columns per row with different random details. The block shader (block.gdshader) picks the column
## from each block's position, so a meadow doesn't look like one stamp repeated.
##
## Each tile wraps (its left edge matches its right, top matches bottom) so neighbouring blocks join
## without seams.

const TILE := 32
const VARIANTS := 3

## Rows of the atlas.
enum Tile { GRASS_TOP, GRASS_SIDE, DIRT, STONE, PLANKS, GLASS, LOG_SIDE, LOG_TOP, LEAVES, SAND, FLOWER,
	WORKBENCH_TOP, WORKBENCH_SIDE, SAPLING, STONE_BRICKS,
	LANTERN, CAT_BED_SIDE, CAT_BED_TOP }
const TILE_COUNT := 18

static var _atlas: ImageTexture


## The atlas as a mipmapped texture (cached).
static func atlas() -> ImageTexture:
	if _atlas == null:
		var img := make_image()
		img.generate_mipmaps()
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


## Atlas size in tiles, for VoxelBlockyModelCube.atlas_size_in_tiles.
static func atlas_size() -> Vector2i:
	return Vector2i(VARIANTS, TILE_COUNT)


## The whole atlas image (no mipmaps).
static func make_image() -> Image:
	var img := Image.create(TILE * VARIANTS, TILE * TILE_COUNT, false, Image.FORMAT_RGBA8)
	for row in range(TILE_COUNT):
		for v in range(VARIANTS):
			var tile := make_tile(row, v)
			img.blit_rect(tile, Rect2i(0, 0, TILE, TILE), Vector2i(v * TILE, row * TILE))
	return img


## One TILE x TILE tile of kind `kind` (a Tile value), variant `variant`.
static func make_tile(kind: int, variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + kind * 37 + variant * 7919
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	match kind:
		Tile.GRASS_TOP:
			_grass(img, rng)
		Tile.GRASS_SIDE:
			_dirt(img, rng)
			_grass_fringe(img, rng)
		Tile.DIRT:
			_dirt(img, rng)
		Tile.STONE:
			_stone(img, rng)
		Tile.PLANKS:
			_planks(img, rng)
		Tile.GLASS:
			_glass(img, rng)
		Tile.LOG_SIDE:
			_bark(img, rng)
		Tile.LOG_TOP:
			_rings(img, rng)
		Tile.LEAVES:
			_leaves(img, rng)
		Tile.SAND:
			_sand(img, rng)
		Tile.FLOWER:
			_flower(img, rng)
		Tile.WORKBENCH_TOP:
			_workbench_top(img, rng)
		Tile.WORKBENCH_SIDE:
			_workbench_side(img, rng)
		Tile.SAPLING:
			_sapling(img, rng)
		Tile.STONE_BRICKS:
			_stone_bricks(img, rng)
		Tile.LANTERN:
			_lantern(img, rng)
		Tile.CAT_BED_SIDE:
			_wicker(img, rng)
		Tile.CAT_BED_TOP:
			_cushion(img, rng)
	return img


# --- Materials --------------------------------------------------------------------------------

static func _grass(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.36, 0.62, 0.28)
	var big := _noise_grid(rng, 4)
	var fine := _noise_grid(rng, 8)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.16 + (_sample(fine, 8, x, y) - 0.5) * 0.08
			var c := _shade(base, n)
			var r := rng.randf()
			if r < 0.12:
				c = c.darkened(0.18)   # shadowed blades
			elif r < 0.19:
				c = c.lightened(0.14)  # sunlit tips
			elif r < 0.195:
				c = Color(0.86, 0.82, 0.45)  # a rare tiny flower speck
			img.set_pixel(x, y, c)


static func _dirt(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.47, 0.33, 0.21)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.14 + rng.randf_range(-0.04, 0.04)
			img.set_pixel(x, y, _shade(base, n))
	for i in range(22):  # pebbles and dark crumbs
		var p := Vector2i(rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1))
		var c := Color(0.6, 0.5, 0.4) if rng.randf() < 0.5 else Color(0.3, 0.2, 0.12)
		img.set_pixelv(p, c)
		if rng.randf() < 0.4:
			img.set_pixel((p.x + 1) % TILE, p.y, c.darkened(0.1))


static func _grass_fringe(img: Image, rng: RandomNumberGenerator) -> void:
	# Grass hangs over the top of the dirt, ragged; depth wraps so neighbours line up.
	var depth := _noise_grid(rng, 8)
	for x in range(TILE):
		var d := 4 + int(_sample(depth, 8, x, 0) * 6.0) + (1 if rng.randf() < 0.3 else 0)
		for y in range(d):
			var c := Color(0.36, 0.62, 0.28)
			c = _shade(c, rng.randf_range(-0.06, 0.06))
			if y == d - 1:
				c = c.darkened(0.25)  # shadow line at the edge
			img.set_pixel(x, y, c)


static func _stone(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.52, 0.51, 0.49)  # a touch warm: plain grey reads blue under a blue sky
	var big := _noise_grid(rng, 4)
	var fine := _noise_grid(rng, 8)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.16 + (_sample(fine, 8, x, y) - 0.5) * 0.08 + rng.randf_range(-0.03, 0.03)
			var c := _shade(base, n)
			if rng.randf() < 0.03:
				c = c.lightened(0.12)  # mineral flecks
			img.set_pixel(x, y, c)
	var cracked := {}
	for _crack in range(2):  # thin hairline cracks, each pixel darkened once
		var p := Vector2i(rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1))
		for _step in range(rng.randi_range(5, 9)):
			if not cracked.has(p):
				cracked[p] = true
				img.set_pixelv(p, img.get_pixelv(p).darkened(0.2))
			p = Vector2i(posmod(p.x + rng.randi_range(-1, 1), TILE), posmod(p.y + 1, TILE))  # always moves on


static func _planks(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.72, 0.55, 0.33)
	var board_h := 8  # four boards per tile
	for board in range(4):
		var tone := rng.randf_range(-0.07, 0.07)
		var seam_x := rng.randi_range(0, TILE - 1)
		var phase := rng.randf_range(0.0, TAU)
		for y in range(board * board_h, (board + 1) * board_h):
			for x in range(TILE):
				var grain := sin(float(x) / TILE * TAU * 2.0 + phase + float(y) * 1.7) * 0.05
				var c := _shade(base, tone + grain + rng.randf_range(-0.025, 0.025))
				if y == (board + 1) * board_h - 1:
					c = c.darkened(0.38)  # gap between boards
				elif x == seam_x:
					c = c.darkened(0.3)   # end of a board
				img.set_pixel(x, y, c)
		if rng.randf() < 0.7:  # nail heads near the seam
			var ny := board * board_h + 4
			img.set_pixel(posmod(seam_x - 2, TILE), ny, Color(0.25, 0.22, 0.2))
			img.set_pixel(posmod(seam_x + 2, TILE), ny, Color(0.25, 0.22, 0.2))


static func _glass(img: Image, rng: RandomNumberGenerator) -> void:
	var pane := Color(0.75, 0.9, 0.95, 0.22)
	var frame := Color(0.9, 0.96, 1.0, 0.75)
	for y in range(TILE):
		for x in range(TILE):
			var edge := x == 0 or y == 0 or x == TILE - 1 or y == TILE - 1
			img.set_pixel(x, y, frame if edge else pane)
	var start := rng.randi_range(4, 14)
	for i in range(2):  # diagonal glints
		for t in range(rng.randi_range(5, 9)):
			var x := start + i * 4 + t
			var y := TILE - 6 - t - i * 2
			if x > 0 and x < TILE - 1 and y > 0 and y < TILE - 1:
				img.set_pixel(x, y, Color(1, 1, 1, 0.55))


static func _bark(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.4, 0.29, 0.18)
	var cols := _noise_grid(rng, 8)
	for y in range(TILE):
		for x in range(TILE):
			# Vertical ridges: noise along x only, a little wobble along y.
			var ridge := _sample(cols, 8, x, int(y / 8.0))
			var n := (ridge - 0.5) * 0.18 + rng.randf_range(-0.03, 0.03)
			var c := _shade(base, n)
			if ridge < 0.25:
				c = c.darkened(0.25)  # deep furrows
			img.set_pixel(x, y, c)


static func _rings(img: Image, rng: RandomNumberGenerator) -> void:
	var wood := Color(0.7, 0.55, 0.34)
	var bark := Color(0.4, 0.29, 0.18)
	var c0 := Vector2(TILE / 2.0 - 0.5, TILE / 2.0 - 0.5) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	for y in range(TILE):
		for x in range(TILE):
			var d := Vector2(x, y).distance_to(c0)
			var c := wood
			if x == 0 or y == 0 or x == TILE - 1 or y == TILE - 1 or d > TILE * 0.48:
				c = _shade(bark, rng.randf_range(-0.04, 0.04))
			else:
				var ring := sin(d * 1.3 + rng.randf_range(-0.2, 0.2))
				c = _shade(wood, ring * 0.06 + rng.randf_range(-0.02, 0.02))
				if ring > 0.85:
					c = c.darkened(0.12)
			img.set_pixel(x, y, c)


static func _leaves(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.24, 0.47, 0.2)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.16
			var c := _shade(base, n)
			var r := rng.randf()
			if r < 0.22:
				c = c.darkened(0.32)   # gaps between leaves
			elif r < 0.34:
				c = c.lightened(0.16)  # leaves catching light
			img.set_pixel(x, y, c)


static func _sand(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.84, 0.77, 0.56)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.08 + rng.randf_range(-0.05, 0.05)
			img.set_pixel(x, y, _shade(base, n))


## A small wildflower on a transparent background (drawn on crossed quads, cut out by alpha).
static func _flower(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var stem := Color(0.3, 0.55, 0.22)
	var petals: Array[Color] = [Color(0.95, 0.85, 0.3), Color(0.92, 0.92, 0.98), Color(0.78, 0.55, 0.9), Color(0.95, 0.55, 0.5)]
	# Low tufts: stems only reach about a third of a block, heads are a round 5-pixel bloom.
	for f in range(3):  # a little cluster of three
		var sx := 8 + f * 7 + rng.randi_range(-1, 1)
		var head_y := rng.randi_range(19, 24)
		for y in range(head_y + 2, TILE):
			img.set_pixel(sx, y, stem)
		for i in range(2):  # two little leaves near the ground
			var ly := TILE - 2 - rng.randi_range(0, 4)
			var side := -1 if (i + f) % 2 == 0 else 1
			img.set_pixel(sx + side, ly, stem.lightened(0.12))
			img.set_pixel(sx + side * 2, ly - 1, stem.lightened(0.12))
		var petal := petals[rng.randi_range(0, petals.size() - 1)]
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if absi(dx) + absi(dy) <= 2 and not (absi(dx) == 2 and dy != 0) and not (absi(dy) == 2 and dx != 0):
					img.set_pixel(sx + dx, head_y + dy, petal.darkened(0.12) if absi(dx) + absi(dy) == 2 else petal)
		img.set_pixel(sx, head_y, Color(0.98, 0.78, 0.22))  # centre


## Planks with a dark frame and a few worn tool marks across the middle.
static func _workbench_top(img: Image, rng: RandomNumberGenerator) -> void:
	_planks(img, rng)
	var frame := Color(0.34, 0.23, 0.13)
	for i in range(TILE):
		for t in range(2):
			img.set_pixel(i, t, frame)
			img.set_pixel(i, TILE - 1 - t, frame)
			img.set_pixel(t, i, frame)
			img.set_pixel(TILE - 1 - t, i, frame)
	for i in range(5):  # scratches and saw cuts
		var y := rng.randi_range(6, TILE - 7)
		var x0 := rng.randi_range(5, 14)
		for x in range(x0, x0 + rng.randi_range(5, 12)):
			img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.25))
	# A little hammer: a dark head and a lighter handle.
	for x in range(19, 25):
		img.set_pixel(x, 9, Color(0.3, 0.3, 0.32))
		img.set_pixel(x, 10, Color(0.3, 0.3, 0.32))
	for y in range(11, 20):
		img.set_pixel(21, y, Color(0.62, 0.45, 0.25))


## Planks with a thick top edge and dark gaps between two legs.
static func _workbench_side(img: Image, rng: RandomNumberGenerator) -> void:
	_planks(img, rng)
	var edge := Color(0.42, 0.29, 0.16)
	var gap := Color(0.16, 0.11, 0.07)
	for x in range(TILE):
		for y in range(5):
			img.set_pixel(x, y, edge if y < 4 else edge.darkened(0.3))
	for y in range(12, TILE):
		for x in range(6, TILE - 6):
			img.set_pixel(x, y, gap.lightened(rng.randf_range(0.0, 0.05)))
	for x in range(6, TILE - 6):  # a shelf between the legs
		img.set_pixel(x, 20, edge)
		img.set_pixel(x, 21, edge.darkened(0.2))


## A young tree on a transparent background: a thin stem with a few clumps of leaves.
static func _sapling(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var stem := Color(0.4, 0.29, 0.17)
	var cx := 16  # middle of the tile
	for y in range(10, TILE):
		img.set_pixel(cx, y, stem)
		if y > 24:
			img.set_pixel(cx - 1, y, stem.darkened(0.15))
	for x in range(cx - 4, cx):  # two small branches
		img.set_pixel(x, 18 - floori((cx - x) / 2.0), stem)
	for x in range(cx + 1, cx + 5):
		img.set_pixel(x, 14 - floori((x - cx) / 2.0), stem)
	var leaf := Color(0.3, 0.56, 0.24)
	for clump: Vector2i in [Vector2i(cx, 8), Vector2i(cx - 5, 14), Vector2i(cx + 5, 10), Vector2i(cx - 2, 4), Vector2i(cx + 3, 5)]:
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				if dx * dx + dy * dy <= 7 and rng.randf() < 0.85:
					var p := clump + Vector2i(dx, dy)
					if p.x >= 0 and p.x < TILE and p.y >= 0 and p.y < TILE:
						img.set_pixelv(p, leaf.darkened(rng.randf_range(0.0, 0.25)) if dy > 0 else leaf.lightened(rng.randf_range(0.0, 0.15)))


## Old dressed stone: four courses of offset bricks with sunken mortar, worn edges and a little moss.
static func _stone_bricks(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.56, 0.54, 0.5)
	var mortar := Color(0.36, 0.35, 0.32)
	var big := _noise_grid(rng, 4)
	var shades: Array[float] = []
	for i in range(16):
		shades.append(rng.randf_range(-0.06, 0.06))  # each brick a slightly different stone
	for y in range(TILE):
		var course := floori(y / 8.0)
		var offset := 8 if course % 2 == 1 else 0
		for x in range(TILE):
			var bx := posmod(x + offset, TILE)
			var brick := course * 2 + floori(bx / 16.0)
			if y % 8 == 7 or bx % 16 == 15:
				img.set_pixel(x, y, mortar.lightened(rng.randf_range(0.0, 0.06)))
				continue
			var n := (_sample(big, 4, x, y) - 0.5) * 0.12 + shades[brick] + rng.randf_range(-0.03, 0.03)
			var c := _shade(base, n)
			if y % 8 == 0 or bx % 16 == 0:
				c = c.lightened(0.06)  # a worn, lit top and left edge
			elif y % 8 == 6 or bx % 16 == 14:
				c = c.darkened(0.08)
			img.set_pixel(x, y, c)
	for i in range(rng.randi_range(4, 9)):  # moss in the mortar lines
		var y := floori(rng.randi_range(0, 3) * 8.0) + 7
		var x := rng.randi_range(0, TILE - 1)
		for dx in range(rng.randi_range(1, 4)):
			img.set_pixel((x + dx) % TILE, y, Color(0.3, 0.45, 0.22).darkened(rng.randf_range(0.0, 0.2)))


## A lantern pane: a dark iron frame round warm, glowing glass.
static func _lantern(img: Image, rng: RandomNumberGenerator) -> void:
	var iron := Color(0.2, 0.2, 0.22)
	for y in range(TILE):
		for x in range(TILE):
			var edge := x < 4 or x >= TILE - 4 or y < 4 or y >= TILE - 4
			var bar := x == 15 or x == 16 or y == 15 or y == 16
			if edge or bar:
				img.set_pixel(x, y, iron.lightened(rng.randf_range(0.0, 0.08)))
			else:
				var d := Vector2(x - 15.5, y - 15.5).length() / 16.0  # brightest in the middle
				img.set_pixel(x, y, Color(1.0, 0.86, 0.5).lerp(Color(0.95, 0.6, 0.25), d))


## Woven wicker: alternating over-under strands.
static func _wicker(img: Image, rng: RandomNumberGenerator) -> void:
	var light := Color(0.78, 0.62, 0.38)
	var dark := Color(0.55, 0.4, 0.22)
	for y in range(TILE):
		for x in range(TILE):
			var over := (floori(x / 4.0) + floori(y / 4.0)) % 2 == 0
			var c := light if over else dark
			if (over and y % 4 == 3) or (not over and x % 4 == 3):
				c = c.darkened(0.25)  # the gap between strands
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.04, 0.06)))


## A soft cushion inside a wicker rim.
static func _cushion(img: Image, rng: RandomNumberGenerator) -> void:
	_wicker(img, rng)
	var cloth := Color(0.62, 0.3, 0.3)
	for y in range(5, TILE - 5):
		for x in range(5, TILE - 5):
			var d := Vector2(x - 15.5, y - 15.5).length() / 11.0
			var c := cloth.lightened(0.15 * (1.0 - d)).darkened(0.12 * d)
			if (x + y) % 6 == 0:
				c = c.darkened(0.06)  # a faint pattern in the cloth
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.03, 0.03)))


# --- Helpers ----------------------------------------------------------------------------------

## `c` made lighter (n > 0) or darker (n < 0) by about |n|.
static func _shade(c: Color, n: float) -> Color:
	return Color(clampf(c.r + n, 0, 1), clampf(c.g + n, 0, 1), clampf(c.b + n * 0.8, 0, 1), c.a)


## A cells x cells grid of random values for _sample().
static func _noise_grid(rng: RandomNumberGenerator, cells: int) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(cells * cells)
	for i in range(g.size()):
		g[i] = rng.randf()
	return g


## Smooth value noise in 0..1 at pixel (x, y), wrapping at the tile edge.
static func _sample(grid: PackedFloat32Array, cells: int, x: int, y: int) -> float:
	var fx := float(x) / TILE * cells
	var fy := float(y) / TILE * cells
	var x0 := int(floorf(fx)) % cells
	var y0 := int(floorf(fy)) % cells
	var x1 := (x0 + 1) % cells
	var y1 := (y0 + 1) % cells
	var tx := smoothstep(0.0, 1.0, fx - floorf(fx))
	var ty := smoothstep(0.0, 1.0, fy - floorf(fy))
	var top := lerpf(grid[y0 * cells + x0], grid[y0 * cells + x1], tx)
	var bottom := lerpf(grid[y1 * cells + x0], grid[y1 * cells + x1], tx)
	return lerpf(top, bottom, ty)
