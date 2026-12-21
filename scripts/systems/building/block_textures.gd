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
	LANTERN, CAT_BED_SIDE, CAT_BED_TOP,
	# Version 4 terrain (always add new rows at the end: existing tiles keep their pictures)
	BIRCH_SIDE, BIRCH_TOP, BIRCH_LEAVES, PINE_SIDE, PINE_NEEDLES, ELDER_SIDE, ELDER_TOP, ELDER_LEAVES,
	MOSS_TOP, MOSS_SIDE, FERN, GLOWCAP, BIRCH_SAPLING, PINE_SAPLING, ELDER_SAPLING,
	# Spike 3
	BED_TOP, BED_SIDE, BED_HEAD_TOP, SUNRISE_LANTERN,
	# Spike 4
	LADDER, TORCH, DOOR_BOTTOM, DOOR_TOP, DOOR_BOTTOM_MIRRORED,
	# Terrain version 5
	WATER,
	# Spike 4: the kiln
	KILN_SIDE, KILN_TOP,
	# Spike 4: the Highlands
	SNOW_TOP, SNOW_SIDE, SKYSTONE,
	# Spike 4: waterfalls
	WATERFALL,
	# Spike 4: paths and the old road
	PATH_TOP, ROAD,
	# Spike 4: enchanted groves
	SILVER_LEAVES }
const TILE_COUNT := 52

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
		Tile.SUNRISE_LANTERN:
			_sunrise_lantern(img, rng)
		Tile.LADDER:
			_ladder(img, rng)
		Tile.TORCH:
			_torch(img, rng)
		Tile.DOOR_BOTTOM:
			_door(img, rng, false)
		Tile.DOOR_TOP:
			_door(img, rng, true)
		Tile.WATER:
			_water(img, rng)
		Tile.KILN_SIDE:
			_kiln(img, rng, false)
		Tile.KILN_TOP:
			_kiln(img, rng, true)
		Tile.SNOW_TOP:
			_snow(img, rng)
		Tile.SNOW_SIDE:
			_stone(img, rng)
			_snow_fringe(img, rng)
		Tile.SKYSTONE:
			_skystone(img, rng)
		Tile.WATERFALL:
			_waterfall(img, rng)
		Tile.PATH_TOP:
			_packed_dirt(img, rng)
		Tile.ROAD:
			_worn_stone(img, rng)
		Tile.SILVER_LEAVES:
			_leaves_of(img, rng, Color(0.7, 0.78, 0.74))
			_glints(img, rng)
		Tile.DOOR_BOTTOM_MIRRORED:  # the handle on the other side, for doors hinged the other way
			_door(img, rng, false)
			img.flip_x()
		Tile.CAT_BED_SIDE:
			_wicker(img, rng)
		Tile.CAT_BED_TOP:
			_cushion(img, rng)
		Tile.BED_TOP:
			_quilt(img, rng)
		Tile.BED_SIDE:
			_bed_side(img, rng)
		Tile.BED_HEAD_TOP:
			_pillow(img, rng)
		Tile.BIRCH_SIDE:
			_birch_bark(img, rng)
		Tile.BIRCH_TOP:
			_rings_of(img, rng, Color(0.86, 0.79, 0.6), Color(0.86, 0.84, 0.78))
		Tile.BIRCH_LEAVES:
			_leaves_of(img, rng, Color(0.45, 0.62, 0.27))
		Tile.PINE_SIDE:
			_pine_bark(img, rng)
		Tile.PINE_NEEDLES:
			_needles(img, rng)
		Tile.ELDER_SIDE:
			_elder_bark(img, rng)
		Tile.ELDER_TOP:
			_rings_of(img, rng, Color(0.55, 0.43, 0.29), Color(0.33, 0.31, 0.25))
		Tile.ELDER_LEAVES:
			_leaves_of(img, rng, Color(0.17, 0.38, 0.2))
		Tile.MOSS_TOP:
			_moss(img, rng)
		Tile.MOSS_SIDE:
			_dirt(img, rng)
			_moss_fringe(img, rng)
		Tile.FERN:
			_fern(img, rng)
		Tile.GLOWCAP:
			_glowcap(img, rng)
		Tile.BIRCH_SAPLING:
			_young_tree(img, rng, Color(0.82, 0.8, 0.74), Color(0.47, 0.66, 0.29), "round")
		Tile.PINE_SAPLING:
			_young_tree(img, rng, Color(0.4, 0.26, 0.17), Color(0.16, 0.36, 0.25), "cone")
		Tile.ELDER_SAPLING:
			_young_tree(img, rng, Color(0.3, 0.28, 0.22), Color(0.18, 0.4, 0.21), "broad")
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
	for _blade in range(46):  # S4-13: short blades, a lit tip over a shadow
		var bx := rng.randi_range(0, TILE - 1)
		var by := rng.randi_range(0, TILE - 1)
		img.set_pixel(bx, by, img.get_pixel(bx, by).lightened(0.16))
		img.set_pixel(bx, (by + 1) % TILE, img.get_pixel(bx, (by + 1) % TILE).lightened(0.06))
		img.set_pixel(bx, (by + 2) % TILE, img.get_pixel(bx, (by + 2) % TILE).darkened(0.16))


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
			if y == 0:
				c = c.lightened(0.12)  # S4-13: the lit top edge
			elif y == d - 1:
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
	for _chunk in range(3):  # S4-13: a few raised chunks, lit on top and shadowed below
		var cx := rng.randi_range(0, TILE - 1)
		var cy := rng.randi_range(0, TILE - 1)
		var rx := rng.randi_range(3, 5)
		var ry := rng.randi_range(2, 3)
		for dy in range(-ry, ry + 1):
			for dx in range(-rx, rx + 1):
				var e := pow(dx / float(rx), 2) + pow(dy / float(ry), 2)
				if e > 1.0:
					continue
				var q := Vector2i(posmod(cx + dx, TILE), posmod(cy + dy, TILE))
				var k := img.get_pixelv(q)
				if e > 0.45 and dy < 0:
					k = k.lightened(0.18)
				elif e > 0.45 and dy > 0:
					k = k.darkened(0.22)
				else:
					k = k.lightened(0.06)
				img.set_pixelv(q, k)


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
				elif y == board * board_h:
					c = c.lightened(0.08)  # S4-13: the board's top edge catches the light
				elif x == seam_x:
					c = c.darkened(0.3)   # end of a board
				img.set_pixel(x, y, c)
		if rng.randf() < 0.3:  # S4-13: a knot now and then
			var kx := posmod(seam_x + rng.randi_range(5, TILE - 5), TILE)
			var ky := board * board_h + 3
			for dx in range(-1, 2):
				img.set_pixel(posmod(kx + dx, TILE), ky, img.get_pixel(posmod(kx + dx, TILE), ky).darkened(0.22 if dx == 0 else 0.12))
			img.set_pixel(kx, ky + 1, img.get_pixel(kx, ky + 1).darkened(0.1))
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
	_leaf_clusters(img, rng)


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


## The Sunrise Lantern (S3-15): pale gold frame, rose-to-gold glass, a small sun in the middle.
static func _sunrise_lantern(img: Image, rng: RandomNumberGenerator) -> void:
	var frame := Color(0.83, 0.68, 0.36)
	for y in range(TILE):
		for x in range(TILE):
			var edge := x < 3 or x >= TILE - 3 or y < 3 or y >= TILE - 3
			if edge:
				img.set_pixel(x, y, frame.lightened(rng.randf_range(0.0, 0.1)))
				continue
			var d := Vector2(x - 15.5, y - 15.5).length()
			var glass := Color(1.0, 0.55, 0.55).lerp(Color(1.0, 0.82, 0.45), y / float(TILE))  # dawn sky
			if d < 5.0:
				glass = Color(1.0, 0.96, 0.75)  # the sun
			elif d < 9.0 and (x + y) % 4 == 0:
				glass = Color(1.0, 0.9, 0.6)  # its rays
			img.set_pixel(x, y, glass)


## A ladder (S4-2): two side rails and four rungs, see-through between them.
static func _ladder(img: Image, rng: RandomNumberGenerator) -> void:
	var wood := Color(0.58, 0.42, 0.25)
	for y in range(TILE):
		for x in range(TILE):
			var rail := (x >= 3 and x < 7) or (x >= TILE - 7 and x < TILE - 3)
			var rung := x >= 3 and x < TILE - 3 and (y % 8) >= 2 and (y % 8) < 5
			if rail or rung:
				var c := wood.darkened(0.25) if (rail and (x == 3 or x == TILE - 4)) or (rung and y % 8 == 4) else wood
				img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.08)))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))


## A torch (S4-2): a wooden stick with a bright flame at the top. Only the lower 0.625 of the tile
## shows (the torch is that tall), so the flame starts at row 12.
static func _torch(img: Image, rng: RandomNumberGenerator) -> void:
	for y in range(TILE):
		for x in range(TILE):
			var c: Color
			if y < 19:
				c = Color(1.0, 0.95, 0.7).lerp(Color(1.0, 0.62, 0.2), clampf((y - 12) / 7.0, 0.0, 1.0))  # the flame
			elif y < 21:
				c = Color(0.18, 0.14, 0.12)  # charcoal
			else:
				c = Color(0.5, 0.36, 0.2).darkened(0.15 if x % 8 < 2 else 0.0)  # the stick
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.05)))


## A wooden door (S4-2): upright boards in a frame. The upper half has a small window and the lower
## half a handle.
static func _door(img: Image, rng: RandomNumberGenerator, upper: bool) -> void:
	var wood := Color(0.6, 0.43, 0.26)
	var frame := Color(0.45, 0.31, 0.18)
	for y in range(TILE):
		for x in range(TILE):
			var edge := x < 3 or x >= TILE - 3 or (upper and y < 3) or (not upper and y >= TILE - 3)
			var c := frame if edge else wood.darkened(0.12 if x % 7 == 0 else 0.0)
			if upper and x >= 9 and x < TILE - 9 and y >= 7 and y < 19:
				c = Color(0.72, 0.86, 0.92) if x != 15 and x != 16 and y != 12 else frame  # a little window
			if not upper and x >= TILE - 9 and x < TILE - 6 and y >= 4 and y < 8:
				c = Color(0.25, 0.24, 0.26)  # the handle
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.06)))


## S4-5: the kiln: stone bricks with a glowing arched mouth on its sides, and a chimney hole on top.
static func _kiln(img: Image, rng: RandomNumberGenerator, top: bool) -> void:
	_stone_bricks(img, rng)
	var soot := Color(0.12, 0.1, 0.1)
	for y in range(TILE):
		for x in range(TILE):
			var d := Vector2(x - TILE / 2.0 + 0.5, y - TILE / 2.0 + 0.5)
			if top:
				if d.length() < 7.0:
					img.set_pixel(x, y, soot.lightened(rng.randf_range(0.0, 0.08)))
			else:
				# An arch: a half circle on top of a box, in the lower half of the face.
				var inside := (y >= 18 and y < TILE - 3 and absf(d.x) < 8.0) or (y < 18 and Vector2(d.x, y - 18).length() < 8.0 and y >= 10)
				if inside:
					var heat := clampf(float(y - 12) / 16.0, 0.0, 1.0)
					var c := soot.lerp(Color(1.0, 0.55, 0.15), heat * 0.85)
					img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.1)))


## S4-4: still water: see-through blue-green with soft lighter ripples.
static func _water(img: Image, rng: RandomNumberGenerator) -> void:
	var deep := Color(0.16, 0.4, 0.58, 0.7)
	for y in range(TILE):
		for x in range(TILE):
			# S4-13: calm, with only a faint grain: the moving ripples are drawn by the shader (a tile
			# with its own ripple bands repeats block after block and shows as stripes).
			var c := deep.lightened(rng.randf_range(0.0, 0.035))
			c.a = deep.a
			img.set_pixel(x, y, c)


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


## A patchwork quilt (the foot of the bed).
static func _quilt(img: Image, rng: RandomNumberGenerator) -> void:
	var patches := [Color(0.42, 0.52, 0.72), Color(0.86, 0.8, 0.66), Color(0.5, 0.64, 0.46), Color(0.74, 0.5, 0.5)]
	for y in range(TILE):
		for x in range(TILE):
			var c: Color = patches[(floori(x / 8.0) + floori(y / 8.0) * 3) % patches.size()]
			if x % 8 == 0 or y % 8 == 0:
				c = c.darkened(0.25)  # stitching between patches
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.03, 0.04)))


## The head of the bed: a soft pillow on a pale sheet (the same from every side, so the bed can
## face any way).
static func _pillow(img: Image, rng: RandomNumberGenerator) -> void:
	var sheet := Color(0.88, 0.87, 0.82)
	var pillow := Color(0.97, 0.96, 0.92)
	for y in range(TILE):
		for x in range(TILE):
			var d := maxf(absf(x - 15.5) / 12.0, absf(y - 15.5) / 9.0)
			var c := sheet
			if d < 1.0:
				c = pillow.darkened(0.12 * d * d)  # puffed up in the middle
			elif d < 1.1:
				c = sheet.darkened(0.18)  # the pillow's edge
			if x == 0 or y == 0 or x == TILE - 1 or y == TILE - 1:
				c = c.darkened(0.15)
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.02, 0.03)))


## The bed's side: the quilt hanging over a wooden frame.
static func _bed_side(img: Image, rng: RandomNumberGenerator) -> void:
	_planks(img, rng)
	for y in range(0, 12):
		for x in range(TILE):
			var c := Color(0.42, 0.52, 0.72) if floori(x / 8.0) % 2 == 0 else Color(0.86, 0.8, 0.66)
			if y == 11:
				c = c.darkened(0.3)  # the quilt's hem
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.03, 0.04)))


# --- Version 4 materials ------------------------------------------------------------------------

## Pale birch bark with short dark horizontal marks.
static func _birch_bark(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.86, 0.84, 0.78)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			img.set_pixel(x, y, _shade(base, (_sample(big, 4, x, y) - 0.5) * 0.08 + rng.randf_range(-0.03, 0.03)))
	for i in 9:
		var y := rng.randi_range(0, TILE - 1)
		var x0 := rng.randi_range(0, TILE - 1)
		var length := rng.randi_range(3, 7)
		var dark := Color(0.2, 0.19, 0.17) if rng.randf() < 0.7 else Color(0.45, 0.42, 0.37)
		for dx in length:
			img.set_pixel((x0 + dx) % TILE, y, dark)
			if rng.randf() < 0.3:
				img.set_pixel((x0 + dx) % TILE, (y + 1) % TILE, dark.lightened(0.25))


## Reddish-brown pine bark in plates with dark cracks between them.
static func _pine_bark(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.45, 0.28, 0.18)
	var plates := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var p := _sample(plates, 4, x, y)
			var c := _shade(base, (p - 0.5) * 0.14 + rng.randf_range(-0.03, 0.03))
			if (x + int(y / 6.0) * 3) % 8 == 0 or y % 6 == 0 and rng.randf() < 0.6:
				c = c.darkened(0.4)  # cracks between plates
			img.set_pixel(x, y, c)


## Old elderwood bark: dark, deeply ridged, with patches of moss.
static func _elder_bark(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.33, 0.31, 0.25)
	var cols := _noise_grid(rng, 8)
	var moss := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var ridge := _sample(cols, 8, x, int(y / 10.0))
			var c := _shade(base, (ridge - 0.5) * 0.16 + rng.randf_range(-0.03, 0.03))
			if ridge < 0.3:
				c = c.darkened(0.35)
			if _sample(moss, 4, x, y) > 0.68 and rng.randf() < 0.8:
				c = Color(0.27, 0.42, 0.19).darkened(rng.randf_range(0.0, 0.25))
			img.set_pixel(x, y, c)


## Tree rings: `wood` inside, `bark` round the edge (as _rings, other colours).
static func _rings_of(img: Image, rng: RandomNumberGenerator, wood: Color, bark: Color) -> void:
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


## S4-13: small clumps of leaves, lit on the upper left and shadowed on the lower right, so the
## canopy reads as leaves rather than noise.
static func _leaf_clusters(img: Image, rng: RandomNumberGenerator) -> void:
	for _leaf in range(26):
		var cx := rng.randi_range(0, TILE - 1)
		var cy := rng.randi_range(0, TILE - 1)
		for d: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var q := Vector2i(posmod(cx + d.x, TILE), posmod(cy + d.y, TILE))
			var k := img.get_pixelv(q)
			k = k.lightened(0.2) if d.x + d.y < 0 else (k.darkened(0.18) if d.x + d.y > 0 else k.lightened(0.1))
			img.set_pixelv(q, k)

## Leaves of colour `base` (as _leaves).
static func _leaves_of(img: Image, rng: RandomNumberGenerator, base: Color) -> void:
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var c := _shade(base, (_sample(big, 4, x, y) - 0.5) * 0.16)
			var r := rng.randf()
			if r < 0.22:
				c = c.darkened(0.32)
			elif r < 0.34:
				c = c.lightened(0.16)
			img.set_pixel(x, y, c)
	_leaf_clusters(img, rng)


## Pine needles: dark blue-green with fine slanting streaks.
static func _needles(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.16, 0.34, 0.24)
	for y in range(TILE):
		for x in range(TILE):
			var c := _shade(base, rng.randf_range(-0.03, 0.03))
			if (x + y * 2) % 5 == 0:
				c = c.lightened(0.14)
			elif rng.randf() < 0.22:
				c = c.darkened(0.35)
			img.set_pixel(x, y, c)


## Soft grove moss with tiny lighter sprigs.
static func _moss(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.27, 0.45, 0.2)
	var big := _noise_grid(rng, 8)
	for y in range(TILE):
		for x in range(TILE):
			var c := _shade(base, (_sample(big, 8, x, y) - 0.5) * 0.14 + rng.randf_range(-0.02, 0.02))
			var r := rng.randf()
			if r < 0.06:
				c = c.lightened(0.22)
			elif r < 0.12:
				c = c.darkened(0.2)
			img.set_pixel(x, y, c)


## Moss hanging over the top edge of a dirt side.
static func _moss_fringe(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.27, 0.45, 0.2)
	for x in range(TILE):
		var depth := 4 + int(rng.randf() * 5.0)
		for y in range(depth):
			img.set_pixel(x, y, _shade(base, rng.randf_range(-0.06, 0.04)))


## A fern on a transparent background: fronds arching out from the middle.
static func _fern(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var green := Color(0.3, 0.54, 0.24)
	for f in 5:
		var angle := lerpf(-0.8, 0.8, f / 4.0) + rng.randf_range(-0.08, 0.08)
		var length := rng.randf_range(20.0, 27.0)
		for s in int(length):
			var t := s / length
			# Up and out, bending over towards the tip.
			var p := Vector2(16 + sin(angle) * s, 31 - cos(angle) * s * (1.0 - t * 0.3))
			var leaf := int((1.0 - t) * 4.0)
			for d in range(-leaf, leaf + 1):
				var q := Vector2i(p + Vector2(cos(angle), sin(angle)) * d)
				if q.x >= 0 and q.x < TILE and q.y >= 0 and q.y < TILE:
					img.set_pixelv(q, green.darkened(0.25) if d == 0 else green.lightened(rng.randf_range(0.0, 0.15)))


## Small glowing mushrooms on a transparent background: dull stems, pale caps that glow (GLOW).
static func _glowcap(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var stem := Color(0.5, 0.47, 0.4)
	var cap := Color(0.62, 0.95, 0.86)
	for m: Array in [[10, 22, 4], [20, 18, 5], [25, 26, 3]]:
		var cx: int = m[0]
		var top: int = m[1]
		var r: int = m[2]
		for y in range(top, TILE):
			img.set_pixel(cx, y, stem)
			img.set_pixel(cx + 1, y, stem.darkened(0.15))
		for dy in range(-r, 1):
			for dx in range(-r - 1, r + 2):
				if dx * dx + dy * dy * 3 <= r * r + 2:
					var p := Vector2i(cx + dx, top + dy)
					if p.x >= 0 and p.x < TILE and p.y >= 0:
						img.set_pixelv(p, Color(0.9, 1.0, 0.95) if rng.randf() < 0.15 else cap.darkened(rng.randf_range(0.0, 0.1)))


## A young tree on a transparent background: a `stem` with leaves of colour `leaf`, shaped "round"
## (a birch), "cone" (a pine) or "broad" (an elderwood).
static func _young_tree(img: Image, rng: RandomNumberGenerator, stem: Color, leaf: Color, shape: String) -> void:
	img.fill(Color(0, 0, 0, 0))
	var cx := 16
	var stem_top := 12 if shape == "round" else 8
	for y in range(stem_top, TILE):
		img.set_pixel(cx, y, stem)
		if shape == "broad" and y > 20:
			img.set_pixel(cx - 1, y, stem.darkened(0.15))
	match shape:
		"cone":
			for y in range(4, 26):
				var half := int((y - 4) / 3.0) + 1
				if y % 4 == 3:
					half = maxi(half - 1, 1)  # tiers
				for x in range(cx - half, cx + half + 1):
					if rng.randf() < 0.9:
						img.set_pixel(x, y, leaf.lightened(rng.randf_range(0.0, 0.12)) if x < cx else leaf.darkened(rng.randf_range(0.0, 0.2)))
		_:
			var clumps: Array[Vector2i] = [Vector2i(cx, 9), Vector2i(cx - 4, 13), Vector2i(cx + 4, 12)]
			var radius := 3
			if shape == "broad":
				clumps = [Vector2i(cx, 7), Vector2i(cx - 6, 11), Vector2i(cx + 6, 10), Vector2i(cx - 3, 5), Vector2i(cx + 3, 6)]
				radius = 4
			for clump in clumps:
				for dy in range(-radius, radius + 1):
					for dx in range(-radius, radius + 1):
						if dx * dx + dy * dy <= radius * radius - 1 and rng.randf() < 0.85:
							var p := clump + Vector2i(dx, dy)
							if p.x >= 0 and p.x < TILE and p.y >= 0 and p.y < TILE:
								img.set_pixelv(p, leaf.darkened(rng.randf_range(0.0, 0.25)) if dy > 0 else leaf.lightened(rng.randf_range(0.0, 0.15)))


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


## Snow: nearly white with a cool blue tint and soft drifts.
static func _snow(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.93, 0.95, 0.98)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.06 + rng.randf_range(-0.02, 0.02)
			var c := _shade(base, n)
			if rng.randf() < 0.02:
				c = Color(1, 1, 1)  # a sparkle
			img.set_pixel(x, y, c)


## Snow hanging over the top of a stone side, like the grass fringe.
static func _snow_fringe(img: Image, rng: RandomNumberGenerator) -> void:
	var depth := _noise_grid(rng, 8)
	for x in range(TILE):
		var d := 3 + int(_sample(depth, 8, x, 0) * 5.0) + (1 if rng.randf() < 0.3 else 0)
		for y in range(d):
			var c := _shade(Color(0.93, 0.95, 0.98), rng.randf_range(-0.03, 0.03))
			if y == d - 1:
				c = c.darkened(0.12)
			img.set_pixel(x, y, c)


## Skystone: pale stone threaded with sky-blue veins and a few bright specks.
static func _skystone(img: Image, rng: RandomNumberGenerator) -> void:
	_stone(img, rng)
	var vein := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var v := absf(_sample(vein, 4, x, y) - 0.5)
			var c := img.get_pixel(x, y).lightened(0.12)
			if v < 0.07:
				c = Color(0.45, 0.72, 0.95).lerp(Color(0.75, 0.9, 1.0), rng.randf())
			elif rng.randf() < 0.015:
				c = Color(0.85, 0.95, 1.0)
			img.set_pixel(x, y, c)


## Falling water: paler than still water, in long vertical streaks with flecks of white foam. Streaks
## run the full height so stacked blocks join into one curtain.
static func _waterfall(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.3, 0.55, 0.72, 0.7)
	var streak := PackedFloat32Array()
	streak.resize(TILE)
	for x in range(TILE):
		streak[x] = rng.randf()
	for y in range(TILE):
		for x in range(TILE):
			var s := streak[x] * 0.6 + streak[(x + 1) % TILE] * 0.2 + streak[(x + TILE - 1) % TILE] * 0.2
			var c := base.lightened(s * 0.35)
			if s > 0.72 and rng.randf() < 0.35:
				c = Color(0.9, 0.95, 1.0)  # foam
			c.a = base.a
			img.set_pixel(x, y, c)


## Packed dirt: a path's top, paler and smoother than dirt, with a few small pebbles.
static func _packed_dirt(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.6, 0.47, 0.32)
	var big := _noise_grid(rng, 4)
	for y in range(TILE):
		for x in range(TILE):
			var n := (_sample(big, 4, x, y) - 0.5) * 0.08 + rng.randf_range(-0.03, 0.03)
			var c := _shade(base, n)
			if rng.randf() < 0.025:
				c = Color(0.62, 0.6, 0.56)  # a pebble
			img.set_pixel(x, y, c)


## Worn stone: the old road's cobbles, rounded by long use, with dark joints and a little moss.
static func _worn_stone(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Color(0.6, 0.58, 0.54)
	var cells: Array[Vector2] = []
	for i in range(7):
		cells.append(Vector2(rng.randf_range(0, TILE), rng.randf_range(0, TILE)))
	var tone: Array[float] = []
	for i in range(cells.size()):
		tone.append(rng.randf_range(-0.07, 0.07))
	for y in range(TILE):
		for x in range(TILE):
			# The nearest and second-nearest cobble centre (wrapping, so tiles join up).
			var d1 := INF
			var d2 := INF
			var k := 0
			for i in range(cells.size()):
				var dv := Vector2(x, y) - cells[i]
				dv.x = fposmod(dv.x + TILE / 2.0, TILE) - TILE / 2.0
				dv.y = fposmod(dv.y + TILE / 2.0, TILE) - TILE / 2.0
				var d := dv.length()
				if d < d1:
					d2 = d1
					d1 = d
					k = i
				elif d < d2:
					d2 = d
			var c := _shade(base, tone[k] + rng.randf_range(-0.02, 0.02))
			if d2 - d1 < 1.2:
				c = c.darkened(0.3)  # the joint between two cobbles
				if rng.randf() < 0.3:
					c = Color(0.32, 0.45, 0.24)  # moss in the cracks
			img.set_pixel(x, y, c)


## A few pale glints on silver leaves (where the light catches them).
static func _glints(img: Image, rng: RandomNumberGenerator) -> void:
	for i in range(10):
		var x := rng.randi_range(0, TILE - 1)
		var y := rng.randi_range(0, TILE - 1)
		if img.get_pixel(x, y).a > 0.5:
			img.set_pixel(x, y, Color(0.93, 0.96, 0.92))
