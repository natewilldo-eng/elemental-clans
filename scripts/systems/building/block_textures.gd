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
const VARIANTS := 4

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
	SILVER_LEAVES,
	# Spike 5: the coast
	SEA_STONE, SHELL_SAND, BEACH_GRASS, DRIFTWOOD, DRIFTWOOD_ACROSS, DRIFTWOOD_END, SEA_GLASS, SEA_STONE_TOP,
	# Spike 5: Ruinwood
	CITY_STONE, MOSSY_CITY_STONE, CARVED_STONE, VINES,
	# Spike 5: the wilds
	TALL_GRASS, REEDS, BUSH, FALLEN_LOG, FALLEN_LOG_ACROSS, FLOWERING_VINES,
	BERRY_BUSH, RIPE_BERRY_BUSH, WATER_LILY,
	# Spike 5: the chest
	CHEST_FRONT, CHEST_SIDE, CHEST_TOP,
	# Spike 6: a bowl for pets
	BOWL_SIDE, BOWL_TOP, BOWL_FULL,
	# Spike 6: furniture
	FABRIC, BOOKS, RUG_RED, RUG_VIOLET, RUG_GREEN, LAMP, SIGN, PET_BED_TOP,
	# The hearth (S7-5)
	HEARTH_SIDE, HEARTH_TOP,
	# The tape player (S7-6)
	TAPE_FRONT, TAPE_CASE,
	# The waystone (S7-13)
	WAYSTONE,
	# Logs lying down (S7-19)
	LOG_LYING, BIRCH_LYING, PINE_LYING, ELDER_LYING,
	# Coal and iron (S8-12)
	COAL_ORE, IRON_ORE,
	# The flower of the sky islands (S8-13)
	CLOUDBELL,
	# Fields and crops, a tile for each stage in the order of their blocks (S9-4)
	FARMLAND, FARMLAND_WET, WHEAT_0, WHEAT_1, WHEAT_2, WHEAT_3, CARROTS_0, CARROTS_1, CARROTS_2, CARROTS_3, BEANS_0, BEANS_1, BEANS_2, BEANS_3,
	# The halves of a double chest (S19-1): no frame where they meet. LEFT and RIGHT as you stand before it; a top by where it goes on
	CHEST_FRONT_LEFT, CHEST_FRONT_RIGHT, CHEST_BACK_LEFT, CHEST_BACK_RIGHT, CHEST_TOP_X_ON, CHEST_TOP_X_BACK, CHEST_TOP_Z_ON, CHEST_TOP_Z_BACK,
	# Lightspire (S22-1): from SPIRESTONE on in the order of the blocks
	GLIMMER_TOP, GLIMMER_SIDE, SPIRESTONE, LIGHT_CRYSTAL, DARK_CRYSTAL, LIGHT_SHARDS, DARK_SHARDS, LIGHT_VEIN, DULL_VEIN, HEARTSTONE, HEARTSTONE_LIT, CRYSTAL_LAMP, SPIRE_BRICKS,
	# The pet post (S23-1)
	PET_POST,
	# Wind chimes and a weather vane (S23-4)
	WIND_CHIMES, WEATHER_VANE,
	# Doors and lifts that light moves (S22-6)
	LIGHT_DOOR, LIGHT_LIFT, LIGHT_LIFT_ON,
	# Bellhaven (S24-1), in the order of the blocks
	CORAL_RED, CORAL_GOLD, CORAL_VIOLET, PEARL_BRICKS, TIDE_GLASS, BRASS, PEARL_LAMP,
	# From Bellhaven, for home (S24-4)
	AQUARIUM, AIR_STONE,
	# Hoarfell (S25-1), in the order of the blocks
	BLUE_ICE, GLASS_ICE, FROST_STONE, ICE_RING,
	# From Hoarfell, for home (S25-5)
	BEACON_LAMP, WINCH, FROST_BRICKS,
	# Sandhallow (S27-1), the first four in the order of the blocks
	SANDSTONE, SAND_BRICKS, CARVED_SAND, SUN_TILE, PALM_SIDE, PALM_TOP, PALM_LEAVES, CACTUS_SIDE, CACTUS_TOP, DRY_BUSH, SUN_LAMP,
	# From Sandhallow, for home (S27-5)
	PAINTED_RED, PAINTED_GOLD, PAINTED_GREEN, PAINTED_BLUE, PAINTED_VIOLET, PAINTED_WHITE, SAND_COLUMN, PALM_SAPLING, CACTUS_FRUIT_SIDE, CACTUS_FRUIT_TOP, PALM_LYING,
	# Underhaven (S28-1)
	DEEP_STONE, DARK_LOAM, CRUST_TOP, CRUST_SIDE, STEM_SIDE, STEM_TOP, CAP_BLUE, CAP_VIOLET, CAP_AMBER, GILLS, THREADCAP, LIGHT_THREAD,
	# Its other countries (S28-2), in the order of the blocks
	RING_CRYSTAL, ROSE_CRYSTAL, EMBER_ROCK, ASH, EMBER_FLOW, MOONSILVER_ORE, SUNSTONE_ORE, CRACKED_CRUST,
	# The lampwrights' (S28-3), in the order of the blocks
	DEEP_BRICKS, CARVED_DEEP, DEEP_LAMP, DEEP_LAMP_LIT, DEEP_DOOR,
	# From Underhaven, for home (S28-5), the first six in the order of the blocks
	YOUNG_BLUE, YOUNG_VIOLET, YOUNG_AMBER, CRYSTAL_PANE, ROSE_PANE, MOON_LANTERN, TOADSTOOL_SIDE, SHROOM_TABLE_SIDE, TOADSTOOL_TOP }
const TILE_COUNT := 212
## Bark on its side -> the bark it is.
const LYING_OF := {Tile.LOG_LYING: Tile.LOG_SIDE, Tile.BIRCH_LYING: Tile.BIRCH_SIDE, Tile.PINE_LYING: Tile.PINE_SIDE, Tile.ELDER_LYING: Tile.ELDER_SIDE, Tile.PALM_LYING: Tile.PALM_SIDE}

## S5-1: tiles whose green parts take the colour of the biome they grow in (BiomeTint).
const TINTED: Array[int] = [Tile.GRASS_TOP, Tile.GRASS_SIDE, Tile.LEAVES, Tile.BIRCH_LEAVES, Tile.PINE_NEEDLES,
	Tile.ELDER_LEAVES, Tile.MOSS_TOP, Tile.MOSS_SIDE, Tile.TALL_GRASS, Tile.BUSH, Tile.BERRY_BUSH, Tile.RIPE_BERRY_BUSH]

static var _atlas: ImageTexture
static var _mask: ImageTexture
## The atlas as it was drawn. The mask is made from this: read back from the graphics card (ImageTexture.get_image) it can come back scrambled.
static var _drawn: Image


## The atlas as a mipmapped texture (cached).
static func atlas() -> ImageTexture:
	if _atlas == null:
		_drawn = make_image()
		var img := _drawn.duplicate() as Image
		img.generate_mipmaps()
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


## S5-1: where the biome colour applies, laid out as the atlas: white on the green pixels of TINTED
## tiles, black everywhere else (cached, mipmapped).
static func tint_mask() -> ImageTexture:
	if _mask == null:
		atlas()
		var src := _drawn
		var img := Image.create(TILE * VARIANTS, TILE * TILE_COUNT, false, Image.FORMAT_L8)
		for row: int in TINTED:
			for y in range(row * TILE, (row + 1) * TILE):
				for x in range(TILE * VARIANTS):
					var c := src.get_pixel(x, y)
					if c.g > c.r and c.g > c.b:
						img.set_pixel(x, y, Color.WHITE)
		img.generate_mipmaps()
		_mask = ImageTexture.create_from_image(img)
	return _mask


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
	if LYING_OF.has(kind):
		var lying := make_tile(LYING_OF[kind], variant)
		lying.rotate_90(CLOCKWISE)
		return lying
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + kind * 37 + variant * 7919
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	if CleanTiles.paint(img, kind, variant):  # S5-1: terrain and building blocks
		return img
	if kind >= Tile.WHEAT_0 and kind <= Tile.BEANS_3:
		_crop(img, rng, (kind - Tile.WHEAT_0) / 4, (kind - Tile.WHEAT_0) % 4)
		return img
	match kind:
		Tile.TIDE_GLASS:
			_tide_glass(img, rng)
		Tile.GLASS:
			_glass(img, rng)
		Tile.FLOWER:
			_flower(img, rng)
		Tile.WORKBENCH_TOP:
			_workbench_top(img, rng)
		Tile.WORKBENCH_SIDE:
			_workbench_side(img, rng)
		Tile.SAPLING:
			_sapling(img, rng)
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
		Tile.HEARTH_SIDE:
			_hearth_side(img, rng)
		Tile.HEARTH_TOP:
			_hearth_top(img, rng)
		Tile.TAPE_FRONT, Tile.TAPE_CASE:
			_tape_player(img, rng, kind == Tile.TAPE_FRONT)
		Tile.WAYSTONE:
			_waystone(img, rng)
		Tile.KILN_SIDE:
			_kiln(img, rng, false)
		Tile.KILN_TOP:
			_kiln(img, rng, true)
		Tile.FABRIC, Tile.BOOKS, Tile.LAMP, Tile.SIGN, Tile.PET_BED_TOP, Tile.PET_POST, Tile.WIND_CHIMES, Tile.WEATHER_VANE, Tile.LIGHT_DOOR, Tile.LIGHT_LIFT, Tile.LIGHT_LIFT_ON, Tile.AQUARIUM, Tile.AIR_STONE, Tile.BEACON_LAMP, Tile.WINCH:
			_furniture(img, rng, kind)
		Tile.RUG_RED:
			_rug(img, rng, Color(0.7, 0.24, 0.22))
		Tile.RUG_VIOLET:
			_rug(img, rng, Color(0.5, 0.38, 0.68))
		Tile.RUG_GREEN:
			_rug(img, rng, Color(0.33, 0.52, 0.3))
		Tile.BOWL_SIDE, Tile.BOWL_TOP, Tile.BOWL_FULL:
			_bowl(img, rng, kind)
		Tile.CHEST_FRONT, Tile.CHEST_SIDE, Tile.CHEST_TOP:
			_chest(img, rng, kind)
		Tile.CHEST_FRONT_LEFT:
			_chest(img, rng, Tile.CHEST_FRONT, Vector2i(1, 0))
		Tile.CHEST_FRONT_RIGHT:
			_chest(img, rng, Tile.CHEST_FRONT, Vector2i(-1, 0))
		Tile.CHEST_BACK_LEFT:  # (seen from behind)
			_chest(img, rng, Tile.CHEST_SIDE, Vector2i(-1, 0))
		Tile.CHEST_BACK_RIGHT:
			_chest(img, rng, Tile.CHEST_SIDE, Vector2i(1, 0))
		Tile.CHEST_TOP_X_ON:
			_chest(img, rng, Tile.CHEST_TOP, Vector2i(1, 0))
		Tile.CHEST_TOP_X_BACK:
			_chest(img, rng, Tile.CHEST_TOP, Vector2i(-1, 0))
		Tile.CHEST_TOP_Z_ON:
			_chest(img, rng, Tile.CHEST_TOP, Vector2i(0, 1))
		Tile.CHEST_TOP_Z_BACK:
			_chest(img, rng, Tile.CHEST_TOP, Vector2i(0, -1))
		Tile.WATERFALL:
			_waterfall(img, rng)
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
		Tile.FERN:
			_fern(img, rng)
		Tile.BEACH_GRASS:
			_beach_grass(img, rng)
		Tile.DRY_BUSH:
			_dry_bush(img, rng)
		Tile.PALM_SAPLING:
			_young_palm(img, rng)
		Tile.YOUNG_BLUE, Tile.YOUNG_VIOLET, Tile.YOUNG_AMBER:
			_young_shroom(img, rng, kind - Tile.YOUNG_BLUE)
		Tile.CRYSTAL_PANE, Tile.ROSE_PANE:
			_crystal_pane(img, rng, kind == Tile.ROSE_PANE)
		Tile.THREADCAP:
			_threadcaps(img, rng)
		Tile.LIGHT_THREAD:
			_light_thread(img, rng)
		Tile.VINES:
			_vines(img, rng)
		Tile.FLOWERING_VINES:
			_vines(img, rng)
			_blossoms(img, rng)
		Tile.TALL_GRASS:
			_tall_grass(img, rng)
		Tile.REEDS:
			_reeds(img, rng)
		Tile.BUSH:
			_bush(img, rng)
		Tile.BERRY_BUSH, Tile.RIPE_BERRY_BUSH:
			rng.seed = 61000 + variant * 7919  # the same bush, picked or not
			_bush(img, rng)
			_berries(img, rng, kind == Tile.RIPE_BERRY_BUSH)
		Tile.WATER_LILY:
			_lily(img, rng, variant)
		Tile.GLOWCAP:
			_glowcap(img, rng)
		Tile.CLOUDBELL:
			_cloudbell(img, rng)
		Tile.LIGHT_SHARDS:
			_shards(img, rng, Color(0.96, 0.82, 0.5), Color(1.0, 0.97, 0.82))
		Tile.DARK_SHARDS:
			_shards(img, rng, Color(0.25, 0.17, 0.37), Color(0.5, 0.38, 0.7))
		Tile.FARMLAND, Tile.FARMLAND_WET:
			_farmland(img, rng, kind == Tile.FARMLAND_WET)
		Tile.BIRCH_SAPLING:
			_young_tree(img, rng, Color(0.82, 0.8, 0.74), Color(0.47, 0.66, 0.29), "round")
		Tile.PINE_SAPLING:
			_young_tree(img, rng, Color(0.4, 0.26, 0.17), Color(0.16, 0.36, 0.25), "cone")
		Tile.ELDER_SAPLING:
			_young_tree(img, rng, Color(0.3, 0.28, 0.22), Color(0.18, 0.4, 0.21), "broad")
	return img


# --- Materials --------------------------------------------------------------------------------

## S24-1: the old glass of Bellhaven: hardly a rim, a breath of green, and a long soft gleam.
static func _tide_glass(img: Image, rng: RandomNumberGenerator) -> void:
	var shift := rng.randi_range(-3, 3)
	for y in range(TILE):
		for x in range(TILE):
			var edge := x == 0 or y == 0 or x == TILE - 1 or y == TILE - 1
			var gleam := 0.16 if absi(x + y - TILE + shift) < 3 else 0.0
			img.set_pixel(x, y, Color(0.72, 0.95, 0.92, 0.6) if edge else Color(0.7, 0.94, 0.92, 0.1 + gleam))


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
	CleanTiles._planks(img, rng)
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
	CleanTiles._planks(img, rng)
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
	CleanTiles._bricks(img, rng)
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


## S7-5: the hearth from the side: a wide low opening in the stones, with logs burning in it.
static func _hearth_side(img: Image, rng: RandomNumberGenerator) -> void:
	_sooty_bricks(img, rng)
	for y in range(TILE):
		for x in range(TILE):
			var dx := absf(x - TILE / 2.0 + 0.5)
			if y < 4:  # the slab the pot stands on
				img.set_pixel(x, y, Color(0.36, 0.33, 0.31).lightened(rng.randf_range(0.0, 0.05)))
			elif y >= 11 and y < TILE - 3 and dx < 12.0:
				var c := Color(0.13, 0.1, 0.09)
				var flame := 9.0 + 5.0 * absf(sin(x * 0.75)) - dx * 0.45  # how high the fire is here
				var up := TILE - 6.0 - y
				if y >= TILE - 7:
					c = Color(0.38, 0.22, 0.12) if (x + y) % 7 != 0 else Color(0.95, 0.45, 0.12)
				elif up < flame:
					c = Color(1.0, 0.86, 0.42).lerp(Color(0.95, 0.4, 0.1), clampf(up / flame, 0.0, 1.0))
				img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.05)))


## Bricks too dark to glow (block.gdshader, GLOW: only bright pixels do).
static func _sooty_bricks(img: Image, rng: RandomNumberGenerator) -> void:
	CleanTiles._bricks(img, rng)
	for y in range(TILE):
		for x in range(TILE):
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, c * Color(0.78, 0.75, 0.73) if c.v < 0.68 else c * Color(0.5 / c.v, 0.49 / c.v, 0.48 / c.v))


## S7-5: the hearth from above: an iron pot of something good.
static func _hearth_top(img: Image, rng: RandomNumberGenerator) -> void:
	_sooty_bricks(img, rng)
	for y in range(TILE):
		for x in range(TILE):
			var d := Vector2(x - TILE / 2.0 + 0.5, y - TILE / 2.0 + 0.5).length()
			if d < 13.0:
				var c := Color(0.2, 0.2, 0.22)  # the pot's rim
				if d < 10.5:
					c = Color(0.6, 0.33, 0.15)
				if d >= 10.5 and x < TILE / 2 and y < TILE / 2:
					c = Color(0.36, 0.36, 0.39)
				img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.05)))
	for bit: Array in [[10, 12, Color(0.68, 0.45, 0.14)], [19, 10, Color(0.4, 0.56, 0.26)], [15, 18, Color(0.68, 0.6, 0.42)], [21, 18, Color(0.68, 0.45, 0.14)], [11, 20, Color(0.4, 0.56, 0.26)]]:
		for y in 3:
			for x in 3:
				img.set_pixel(int(bit[0]) + x, int(bit[1]) + y, bit[2])


## S7-6: a tape player: a red case with a cream rim; on its front two speakers, a little window with two reels, and keys.
## (The case fills the rows below y 16; its handle, above, is dark.)
static func _tape_player(img: Image, rng: RandomNumberGenerator, front: bool) -> void:
	var red := Color(0.7, 0.23, 0.2)
	var cream := Color(0.92, 0.85, 0.7)
	for y in range(TILE):
		for x in range(TILE):
			var c := red if y >= 16 else Color(0.27, 0.24, 0.25)
			if y == 16 or y == 17 or y == TILE - 1:
				c = cream
			if front and y >= 16:
				for middle: float in [7.5, 23.5]:
					var d := Vector2(x - middle, y - 24.5).length()
					if d < 4.7:
						c = cream if d > 3.7 else (Color(0.2, 0.18, 0.19) if d > 1.5 else Color(0.45, 0.42, 0.42))
				if x >= 12 and x <= 19 and y >= 20 and y <= 25:
					c = cream if (y == 22 or y == 23) and x in [13, 14, 17, 18] else Color(0.16, 0.17, 0.2)
				if y >= 28 and y <= 29 and x >= 12 and x <= 19 and x % 3 != 2:
					c = cream
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.05)))


## S7-13: a waystone: dark, weathered stone with a compass star let into it, which shines (block.gdshader, GLOW: only bright
## pixels do). The star is in the middle of the stone's face (BlockLibrary.boxes).
static func _waystone(img: Image, rng: RandomNumberGenerator) -> void:
	for y in range(TILE):
		for x in range(TILE):
			var c := Color(0.43, 0.46, 0.52)
			if y < 6 or y >= TILE - 4:
				c = Color(0.36, 0.39, 0.45)  # the top and the foot
			elif y == 6:
				c = Color(0.5, 0.53, 0.58)
			var dx := absf(x - 15.5)
			var dy := absf(y - 16.5)
			if dx * dy < 3.2 and dx + dy < 8.0:  # four points
				c = Color(0.45, 0.8, 0.98)
			elif dx * dy < 6.5 and dx + dy < 9.5:
				c = Color(0.27, 0.32, 0.4)  # cut into the stone
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.06)))


## S5-27: a chest: warm boards in a dark frame, a line where the lid closes, and a brass clasp on its front. (Its box
## fills the rows below y 14, its lid those from 5 to 14.)
## `on`: the side of the picture where the other half of a double chest goes on (S19-1).
static func _chest(img: Image, rng: RandomNumberGenerator, kind: int, on: Vector2i = Vector2i.ZERO) -> void:
	var wood := Color(0.67, 0.47, 0.27)
	var frame := Color(0.42, 0.28, 0.16)
	var brass := Color(0.86, 0.68, 0.32)
	for y in range(TILE):
		for x in range(TILE):
			var c := wood.darkened(0.16 if (y if kind == Tile.CHEST_TOP and on.y == 0 else x) % 8 == 0 else 0.0)
			var edge := (x < 4 and on.x >= 0) or (x >= TILE - 4 and on.x <= 0) or (y >= TILE - 3 and on.y <= 0)
			if kind == Tile.CHEST_TOP:
				edge = edge or (y < 4 and on.y >= 0)
			else:
				edge = edge or y < 7 or y == 14 or y == 15
				if y == 13:
					c = Color(0.16, 0.1, 0.06)  # the gap under the lid
					edge = false
			if edge:
				c = frame
			var bx := x - on.x * TILE / 2  # (a double chest has its clasp where the halves meet)
			if kind == Tile.CHEST_FRONT and bx >= 13 and bx < 19 and y >= 10 and y < 19:
				c = brass.darkened(0.35) if bx == 13 or bx == 18 or y == 18 or (y >= 14 and y < 17 and (bx == 15 or bx == 16)) else brass
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.05)))


## S6-8: a woven rug: a pale band near the edge, diamonds in the middle.
static func _rug(img: Image, rng: RandomNumberGenerator, dye: Color) -> void:
	var pale := Color(0.93, 0.87, 0.72)
	for y in range(TILE):
		for x in range(TILE):
			var edge := mini(mini(x, y), mini(TILE - 1 - x, TILE - 1 - y))
			var d := absi(x * 2 - (TILE - 1)) / 2 + absi(y * 2 - (TILE - 1)) / 2
			var c := dye
			if edge < 2:
				c = dye.darkened(0.3)
			elif edge == 4 or edge == 5 or d == 8 or d == 9:
				c = pale
			elif d < 5:
				c = dye.lightened(0.3)
			img.set_pixel(x, y, c.darkened(0.05 if (x + y) % 2 == 0 else 0.0).lightened(rng.randf_range(0.0, 0.03)))


## S6-8: the other furniture. Each picture is cropped to the box it is on, so what sits low on a block is low here.
static func _furniture(img: Image, rng: RandomNumberGenerator, kind: int) -> void:
	var books: Array[Color] = [Color(0.66, 0.24, 0.2), Color(0.24, 0.4, 0.58), Color(0.86, 0.72, 0.4), Color(0.3, 0.5, 0.32), Color(0.5, 0.34, 0.56), Color(0.78, 0.48, 0.24)]
	var heights: Array[int] = []
	var colors: Array[int] = []
	for i in 32:
		heights.append(rng.randi_range(0, 3))
		colors.append(rng.randi() % books.size())
	for y in range(TILE):
		for x in range(TILE):
			var c := Color(0.33, 0.5, 0.46)
			match kind:
				Tile.FABRIC:
					c = c.darkened(0.08 if (x + y * 2) % 4 == 0 else 0.0)
					if x % 16 == 8 and y % 16 == 8:
						c = c.darkened(0.3)  # a button
				Tile.BOOKS:
					var row := y % 10
					var n := x / 3
					c = Color(0.55, 0.38, 0.22)
					if x < 2 or x >= TILE - 2 or y >= 30 or row == 0:
						pass  # the case and its boards
					elif row <= heights[n + (y / 10) * 10]:
						c = Color(0.22, 0.15, 0.1)
					else:
						c = books[colors[n + (y / 10) * 10]].darkened(0.22 if x % 3 == 0 else 0.0)
						if row == 6:
							c = c.lightened(0.35)
				Tile.LAMP:
					c = Color(0.35, 0.38, 0.44)  # the stand
					if y < 14:
						c = Color(0.63, 0.79, 0.87) if x > 9 and x < 22 else Color(0.54, 0.72, 0.82)  # (S8-11: a soft light, not a glare)
						if y < 2 or y > 11:
							c = Color(0.35, 0.38, 0.44)
				Tile.SIGN:
					c = Color(0.79, 0.63, 0.4).darkened(0.07 if y % 8 == 7 else 0.0)
				Tile.PET_POST:  # wood below, a blue board with a paw, and a red roof
					c = Color(0.62, 0.45, 0.27).darkened(0.08 if x % 6 == 0 else 0.0)
					if y < 6:
						c = Color(0.74, 0.29, 0.24).darkened(0.15 if y % 3 == 2 else 0.0)
					elif y < 20:
						c = Color(0.33, 0.53, 0.72) if y > 6 and y < 19 and x > 7 and x < 24 else Color(0.5, 0.36, 0.21)
						for toe: Vector3 in [Vector3(16, 15.4, 2.6), Vector3(12.2, 12.4, 1.3), Vector3(14.6, 10.4, 1.3), Vector3(17.6, 10.4, 1.3), Vector3(20, 12.4, 1.3)]:
							if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(toe.x, toe.y)) < toe.z:
								c = Color(0.95, 0.94, 0.88)
				Tile.WIND_CHIMES:  # a wooden bar above, pipes of pale glass below
					c = Color(0.55, 0.38, 0.22) if y < 5 else Color(0.66, 0.84, 0.93).lightened(0.25 if x % 5 == 1 else 0.0)
				Tile.AQUARIUM:  # clear water behind glass, with brass above and below
					c = Color(0.55, 0.86, 0.95, 0.2 + 0.05 * sin(x * 0.4 + y * 0.7))
					if y < 3 or y > 28:
						c = Color(0.74, 0.57, 0.3).darkened(0.25 if y in [2, 29] else 0.0)
					elif y < 6:
						c = Color(0.85, 0.97, 1.0, 0.5)
					elif (x + y) % 32 in [9, 10, 15]:
						c = Color(0.95, 1.0, 1.0, 0.32)
				Tile.AIR_STONE:  # pale, full of little holes
					c = Color(0.7, 0.83, 0.83).darkened(rng.randf() * 0.06)
					if (x * 5 + y * 11) % 23 < 2 or (x * 7 + y * 3) % 29 == 0:
						c = Color(0.36, 0.52, 0.56)
				Tile.BEACON_LAMP:  # a flame behind ice, stone above and below
					c = Color(0.42, 0.46, 0.54).darkened(0.12 if y % 4 == 3 else 0.0)
					if y >= 8 and y < 24:
						var flame := Vector2(x - 15.5, (y - 17.0) * 0.8).length()
						c = Color(1.0, 0.97, 0.82) if flame < 3.5 else Color(1.0, 0.86, 0.5) if flame < 6.0 else Color(0.95, 0.8, 0.56).lerp(Color(0.8, 0.9, 0.95), clampf((flame - 6.0) / 5.0, 0.0, 1.0))
						if x in [6, 25] or y in [8, 23]:
							c = Color(0.3, 0.33, 0.4)
				Tile.WINCH:  # wood, with rope wound round the middle
					c = Color(0.46, 0.31, 0.18).darkened(0.12 if x % 7 == 0 else 0.0)
					if x > 5 and x < 26 and y > 7 and y < 23:
						c = Color(0.92, 0.78, 0.52).darkened(0.34 if (x + y / 9) % 3 == 0 else 0.0)
				Tile.LIGHT_DOOR:  # panes of light crystal in a brass frame, a sun in the middle
					var far := Vector2(x - 15.5, y - 15.5).length()
					c = Color(0.99, 0.88, 0.64).lightened(0.18 if (x + y) % 9 < 2 else 0.0)
					if x < 2 or y < 2 or x > 29 or y > 29 or (far > 7.0 and far < 9.0):
						c = Color(0.72, 0.52, 0.27)
					elif far <= 7.0:
						c = Color(1.0, 0.96, 0.8)
				Tile.LIGHT_LIFT, Tile.LIGHT_LIFT_ON:  # stone, with an arrow that glows when it runs
					var arrow := (absi(x - 16) <= y - 7 and y < 17) or (absi(x - 16) < 4 and y >= 17 and y < 26)
					c = Color(0.62, 0.58, 0.54).darkened(0.1 if x < 2 or y < 2 or x > 29 or y > 29 else 0.0)
					if arrow:
						c = Color(1.0, 0.92, 0.62) if kind == Tile.LIGHT_LIFT_ON else Color(0.42, 0.4, 0.4)
				Tile.WEATHER_VANE:  # brass, green in places
					c = Color(0.8, 0.61, 0.29).darkened(0.12 if (x + y) % 7 == 0 else 0.0)
					if y > 24:
						c = Color(0.35, 0.36, 0.4)
				Tile.PET_BED_TOP:
					c = Color(0.34, 0.48, 0.72).lightened(0.12 if Vector2(x - 15.5, y - 15.5).length() < 9.0 else 0.0)
					if mini(mini(x, y), mini(TILE - 1 - x, TILE - 1 - y)) < 4:
						c = Color(0.78, 0.62, 0.38).darkened(0.2 if (x + y) % 4 < 2 else 0.0)
					for toe: Vector3 in [Vector3(16, 19, 3.6), Vector3(11, 14, 1.8), Vector3(14.5, 11.5, 1.8), Vector3(18, 11.5, 1.8), Vector3(21.5, 14, 1.8)]:
						if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(toe.x, toe.y)) < toe.z:
							c = Color(0.93, 0.92, 0.86)
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.03)))


## S6-5: a glazed blue bowl with a paw on its side, empty or full of food.
static func _bowl(img: Image, rng: RandomNumberGenerator, kind: int) -> void:
	var glaze := Color(0.33, 0.53, 0.72)
	for y in range(TILE):
		for x in range(TILE):
			var c := glaze
			if kind == Tile.BOWL_SIDE:
				c = glaze.lightened(0.25) if y < 7 else (glaze.darkened(0.2) if y > 26 else glaze)
				for toe: Vector3 in [Vector3(16, 20, 4.4), Vector3(10, 14, 2.2), Vector3(14, 11, 2.2), Vector3(18, 11, 2.2), Vector3(22, 14, 2.2)]:
					if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(toe.x, toe.y)) < toe.z:
						c = Color(0.95, 0.94, 0.88)
			else:
				var edge := mini(mini(x, y), mini(TILE - 1 - x, TILE - 1 - y))
				if edge < 5:
					c = glaze.lightened(0.25)
				elif kind == Tile.BOWL_TOP:
					c = glaze.darkened(0.45 if edge < 8 else 0.3)
				else:
					c = [Color(0.66, 0.42, 0.22), Color(0.76, 0.52, 0.29), Color(0.55, 0.34, 0.18)][(x / 4 * 7 + y / 4 * 5) % 3]
			img.set_pixel(x, y, c.lightened(rng.randf_range(0.0, 0.04)))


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
	CleanTiles._planks(img, rng)
	for y in range(0, 12):
		for x in range(TILE):
			var c := Color(0.42, 0.52, 0.72) if floori(x / 8.0) % 2 == 0 else Color(0.86, 0.8, 0.66)
			if y == 11:
				c = c.darkened(0.3)  # the quilt's hem
			img.set_pixel(x, y, c.lightened(rng.randf_range(-0.03, 0.04)))


# --- Version 4 materials ------------------------------------------------------------------------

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


## S5-3: a tuft of tall, dry beach grass on a transparent background, bent by the sea wind.
static func _beach_grass(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for b in 8:
		var root := 7.0 + b * 2.3 + rng.randf_range(-0.8, 0.8)
		var tall := rng.randf_range(13.0, 25.0)
		var lean := (root - 16.0) * 0.3 + rng.randf_range(0.0, 4.0)
		var c := Color(0.66, 0.7, 0.4).lerp(Color(0.86, 0.78, 0.5), rng.randf())
		for i in int(tall):
			var t := i / tall
			var x := int(root + lean * t * t)
			for w in 2:  # two pixels wide, or the tips break up at a distance
				if x + w >= 0 and x + w < TILE:
					img.set_pixel(x + w, TILE - 1 - i, c.darkened(0.22 * (1.0 - t) + 0.1 * w))


## S27-1: a small bush without a leaf on it: bare twigs that fork.
## S28-1: thin mushrooms on long stalks, each with a small bright cap.
static func _young_shroom(img: Image, rng: RandomNumberGenerator, which: int) -> void:
	img.fill(Color(0, 0, 0, 0))
	var skin: Color = [Color(0.24, 0.56, 0.8), Color(0.58, 0.34, 0.78), Color(0.84, 0.5, 0.22)][which]
	var shine: Color = [Color(0.62, 0.93, 1.0), Color(0.9, 0.72, 1.0), Color(1.0, 0.86, 0.55)][which]
	for m: Array in [[16, 15, 8], [8, 7, 4], [25, 9, 5]]:  # one grown a little, and two small ones by it: foot, how high, how wide
		var foot: int = int(m[0]) + rng.randi_range(-1, 1)
		var high: int = int(m[1]) + rng.randi_range(-1, 1)
		var wide: int = m[2]
		for y in high:
			for x in range(-1, 2 if wide > 5 else 1):
				_dot(img, Vector2i(foot + x, TILE - 1 - y), Color(0.86, 0.82, 0.76).darkened(0.08 * (x + 1)))
		for dy in wide:
			var half := roundi(wide * sqrt(1.0 - pow(float(dy) / wide, 2.0)))
			for dx in range(-half, half + 1):
				_dot(img, Vector2i(foot + dx, TILE - high - dy), shine if dy == 0 or (dx * 3 + dy * 5 + wide) % 13 == 0 else skin.lightened(0.02 * dy))


## S28-5: clear crystal in a frame of itself, with cuts across it that catch the light.
static func _crystal_pane(img: Image, rng: RandomNumberGenerator, rose: bool) -> void:
	var tone := Color(0.98, 0.66, 0.86) if rose else Color(0.58, 0.86, 1.0)
	var shift := rng.randi_range(-2, 2)
	for y in TILE:
		for x in TILE:
			var edge := mini(mini(x, y), mini(TILE - 1 - x, TILE - 1 - y))
			var cut := absi(x - y) < 1 or absi(x + y - TILE + 1) < 1 or absi(absi(x - 16) + absi(y - 16) - 10) < 1
			var facet := 0.3 if (x > y) == (x + y > TILE) else 0.2
			var c := Color(tone.r, tone.g, tone.b, facet)
			if absi(x + y - TILE - 9 + shift) < 2 and edge > 2:
				c = Color(1, 1, 1, 0.45)
			if cut:
				c = Color(tone.lightened(0.45), 0.7)
			if edge < 2:
				c = Color(tone.darkened(0.25 if edge == 0 else 0.0), 0.9)
			img.set_pixel(x, y, c)
	for i in 4:  # glints
		_dot(img, Vector2i(rng.randi_range(4, TILE - 5), rng.randi_range(4, TILE - 5)), Color(1, 1, 1, 0.8))


static func _threadcaps(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for i in 7:
		var foot := rng.randi_range(5, 26)
		var high := rng.randi_range(9, 24)
		var lean := rng.randf_range(-4.0, 4.0)
		var top := Vector2i.ZERO
		for k in high:
			var t := float(k) / high
			top = Vector2i(roundi(foot + lean * t * t), TILE - 1 - k)
			_dot(img, top, Color(0.34, 0.46, 0.5).lerp(Color(0.5, 0.7, 0.74), t))
		var wide := 1 + high / 9
		for dx in range(-wide, wide + 1):
			_dot(img, top + Vector2i(dx, 0), Color(0.55, 0.9, 1.0))
			if absi(dx) < wide:
				_dot(img, top + Vector2i(dx, -1), Color(0.8, 0.98, 1.0))
		_dot(img, top + Vector2i(0, -2), Color(0.9, 1.0, 1.0))


## S28-1: threads that hang down the whole cell, with beads of light on them.
static func _light_thread(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for x: int in [9, 16, 22]:
		for y in TILE:
			_dot(img, Vector2i(x, y), Color(0.24, 0.34, 0.42) if y % 2 == 0 else Color(0.3, 0.42, 0.5))
		for i in 4:
			var y := 2 + i * 8 + rng.randi_range(0, 4)
			_dot(img, Vector2i(x, y), Color(0.9, 1.0, 1.0))
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				_dot(img, Vector2i(x, y) + d, Color(0.5, 0.86, 1.0))


## S27-5: a short stem, and fronds that bend down on both sides.
static func _young_palm(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for y in range(15, TILE):
		for x in range(15, 18):
			img.set_pixel(x, y, Color(0.6, 0.46, 0.3).darkened(0.25 if y % 4 == 0 else 0.1 * (x - 15)))
	for f in 6:
		var side := -1.0 if f % 2 == 0 else 1.0
		var long := 13.0 - 1.5 * (f / 2) - rng.randf_range(0.0, 2.0)
		for i in 26:
			var k := i / 25.0
			var p := Vector2(16.0 + side * long * k, 15.0 - (10.0 - 3.0 * (2 - f / 2)) * sin(k * 2.6) + k * k * 5.0)
			var c := Color(0.32, 0.52, 0.2).lerp(Color(0.52, 0.7, 0.3), 1.0 - k * 0.6 if f < 4 else 0.3)
			for d in (3 if k < 0.75 else 2):
				_dot(img, Vector2i(p) + Vector2i(0, d), c.darkened(0.14 * d))


static func _dry_bush(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var ends: Array[Vector3] = []  # x, y, which way
	for b in 5:
		ends.append(Vector3(15.0 + b * 0.6, TILE - 1.0, -PI / 2.0 + (b - 2.0) * 0.42 + rng.randf_range(-0.1, 0.1)))
	for turn in 3:
		var next: Array[Vector3] = []
		for e in ends:
			var p := Vector2(e.x, e.y)
			var c := Color(0.52, 0.38, 0.22).lerp(Color(0.74, 0.58, 0.36), rng.randf())
			for i in rng.randi_range(6, 9):
				p += Vector2.from_angle(e.z)
				for w in (2 if turn < 2 else 1):
					if p.x + w >= 1 and p.x + w < TILE - 1 and p.y >= 1:
						img.set_pixel(int(p.x) + w, int(p.y), c.darkened(0.2 * w))
			next.append(Vector3(p.x, p.y, e.z + rng.randf_range(0.25, 0.6)))
			next.append(Vector3(p.x, p.y, e.z - rng.randf_range(0.25, 0.6)))
		ends = next


## S5-4: vines on a transparent background: strands running the height of the tile, so hanging blocks
## join, with paired leaves.
static func _vines(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for s: int in [4, 11, 18, 26]:
		var c := Color(0.27, 0.47, 0.2).lerp(Color(0.38, 0.56, 0.24), rng.randf())
		var swing := rng.randf_range(1.0, 2.2)
		var turn := float(rng.randi_range(0, 3))
		for y in TILE:
			var x := s + roundi(sin(TAU * y / TILE + turn) * swing)
			img.set_pixel(clampi(x, 0, TILE - 1), y, c.darkened(0.35))
			img.set_pixel(clampi(x + 1, 0, TILE - 1), y, c.darkened(0.25))
			if y % 5 == int(turn):
				for d: int in [-1, 1]:
					for k in 3:
						for w in 3 - k / 2:
							var p := Vector2i(x + d * (k + 1) + (1 if d > 0 else 0), posmod(y + k + w - 1, TILE))
							if p.x >= 0 and p.x < TILE:
								img.set_pixelv(p, c.lightened(0.12) if w == 0 else c)


## S5-5: small pale blossoms among the vines.
static func _blossoms(img: Image, rng: RandomNumberGenerator) -> void:
	var c: Color = [Color(0.96, 0.78, 0.86), Color(0.98, 0.95, 0.86), Color(0.78, 0.74, 0.96), Color(0.98, 0.84, 0.6)][rng.randi_range(0, 3)]
	for i in 7:
		var p := Vector2i(rng.randi_range(3, TILE - 4), rng.randi_range(3, TILE - 4))
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			img.set_pixelv(p + d, c if d.x == 0 or d.y == 0 else c.darkened(0.12))
		img.set_pixelv(p, Color(0.95, 0.78, 0.3))


## S5-5: a tuft of tall meadow grass, blades bending outward.
static func _tall_grass(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for b in 11:
		var root := 5.0 + b * 2.1 + rng.randf_range(-0.8, 0.8)
		var tall := rng.randf_range(11.0, 24.0)
		var lean := (root - 16.0) * 0.45 + rng.randf_range(-2.0, 2.0)
		var c := Color(0.42, 0.72, 0.32).lerp(Color(0.56, 0.86, 0.42), rng.randf())
		for i in int(tall):
			var t := i / tall
			var x := int(root + lean * t * t)
			for w in (2 if t < 0.8 else 1):
				if x + w >= 0 and x + w < TILE:
					img.set_pixel(x + w, TILE - 1 - i, c.darkened(0.18 * (1.0 - t) + 0.06 * w))


## S5-5: reeds: straight stems, some with a brown seed head, and a few long leaves.
static func _reeds(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for b in 7:
		var root := 4 + b * 4 + rng.randi_range(-1, 1)
		var tall := rng.randi_range(18, 30)
		var c := Color(0.42, 0.56, 0.28).lerp(Color(0.6, 0.66, 0.38), rng.randf())
		for i in tall:
			for w in 2:
				var x := clampi(root + w + (b - 3) * i / 45, 0, TILE - 1)
				img.set_pixel(x, TILE - 1 - i, c.darkened(0.25 * (1.0 - float(i) / tall) + 0.12 * w))
		if b % 2 == 0:
			for i in 7:
				for w in range(-1, 3):
					var hx := clampi(root + w + (b - 3) * tall / 45, 0, TILE - 1)
					img.set_pixel(hx, clampi(TILE - tall + i, 0, TILE - 1), Color(0.42, 0.27, 0.16).lightened(0.12 if w == 0 else 0.0))


## S5-5: a round leafy bush: overlapping clumps, lit from above.
static func _bush(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	for i in 34:
		var a := rng.randf_range(PI, TAU)
		var r := sqrt(rng.randf())
		var p := Vector2(16 + cos(a) * r * 11.0, 27 + sin(a) * r * 18.0)
		var c := Color(0.22, 0.44, 0.18).lerp(Color(0.38, 0.62, 0.27), clampf((30.0 - p.y) / 24.0 + rng.randf_range(-0.15, 0.15), 0.0, 1.0))
		for y in range(-3, 4):
			for x in range(-3, 4):
				var q := Vector2i(p) + Vector2i(x, y)
				if x * x + y * y <= 10 and q.x >= 0 and q.x < TILE and q.y >= 0 and q.y < TILE:
					img.set_pixelv(q, c.lightened(0.14) if y < -1 else (c.darkened(0.16) if y > 1 else c))


## S5-6: berries over a bush already painted: ripe red ones, or a few small green ones still growing.
static func _berries(img: Image, rng: RandomNumberGenerator, ripe: bool) -> void:
	for i in 9 if ripe else 5:
		var a := rng.randf_range(PI * 1.05, TAU - PI * 0.05)
		var r := sqrt(rng.randf()) * 0.85
		var p := Vector2i(16 + int(cos(a) * r * 11.0), 26 + int(sin(a) * r * 17.0))
		if not ripe:
			_dot(img, p, Color(0.56, 0.72, 0.34))
			continue
		var red := Color(0.78, 0.16, 0.2).lerp(Color(0.86, 0.28, 0.26), rng.randf())
		for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 0), Vector2i(0, 2)]:
			_dot(img, p + d, red.darkened(0.22) if d.y == 2 else red)
		_dot(img, p, red.lightened(0.45))


static func _dot(img: Image, p: Vector2i, c: Color) -> void:
	if p.x >= 0 and p.x < TILE and p.y >= 0 and p.y < TILE:
		img.set_pixelv(p, c)


## S5-6: a water lily from above: one or two round pads with a notch, some with a pale pink flower.
static func _lily(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	img.fill(Color(0, 0, 0, 0))
	var pads: Array[Vector3] = [Vector3(15, 16, 12)]  # x, y, radius
	if variant % 2 == 1:
		pads = [Vector3(11, 12, 9), Vector3(23, 23, 6.5)]
	for pad in pads:
		var notch := rng.randf_range(-PI, PI)
		var green := Color(0.24, 0.5, 0.27).lerp(Color(0.33, 0.58, 0.3), rng.randf())
		for y in TILE:
			for x in TILE:
				var d := Vector2(x + 0.5 - pad.x, y + 0.5 - pad.y)
				if d.length() > pad.z or (absf(angle_difference(d.angle(), notch)) < 0.24 and d.length() > 1.5):
					continue
				var c := green
				if d.length() > pad.z - 1.3:
					c = green.darkened(0.2)
				elif absf(sin(d.angle() * 4.0 - notch * 4.0)) < 0.13:
					c = green.lightened(0.14)  # veins
				img.set_pixel(x, y, c)
	if variant < 2:
		var at := Vector2(pads[0].x + 2.0, pads[0].y - 1.0)
		for y in TILE:
			for x in TILE:
				var d := Vector2(x + 0.5, y + 0.5) - at
				var petal := 4.2 + 1.5 * cos(d.angle() * 6.0)
				if d.length() < 1.6:
					img.set_pixel(x, y, Color(0.96, 0.82, 0.4))
				elif d.length() < petal:
					img.set_pixel(x, y, Color(0.97, 0.86, 0.91) if d.length() > 2.8 else Color(0.93, 0.7, 0.8))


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


## S22-1: a cluster of crystal points growing out of the ground, each with a lit side and a shaded one.
static func _shards(img: Image, rng: RandomNumberGenerator, base: Color, glint: Color) -> void:
	img.fill(Color(0, 0, 0, 0))
	for s: Array in [[9, 11, -0.28, 2.2], [23, 10, 0.3, 2.0], [16, 19, 0.04, 3.0], [12, 7, -0.1, 1.7], [21, 6, 0.12, 1.6]]:
		var high: float = s[1] + rng.randf_range(-1.5, 2.5)
		var lean: float = s[2]
		var wide: float = s[3]
		for i in int(high):
			var mid: float = s[0] + lean * i
			var half := wide * minf(1.0, (high - i) / (high * 0.4))
			for x in range(ceili(mid - half), floori(mid + half) + 1):
				if x >= 0 and x < TILE:
					img.set_pixel(x, TILE - 1 - i, glint if absf(x - mid) < 0.55 else base.lightened(0.14) if x < mid else base.darkened(0.16))


## S8-13: a tall arched stem with pale blue bells hanging from it, lit from inside (GLOW), over a few silvery leaves.
static func _cloudbell(img: Image, rng: RandomNumberGenerator) -> void:
	img.fill(Color(0, 0, 0, 0))
	var stem := Color(0.36, 0.5, 0.46)
	for leaf: Array in [[-1, 8], [1, 9], [-1, 5], [1, 4]]:
		for i in int(leaf[1]):
			var y := TILE - 1 - int(i * (1.3 if i < 5 else 0.7))
			for w in 2:
				img.set_pixel(16 + int(leaf[0]) * (i + 1), clampi(y + w, 0, TILE - 1), Color(0.44, 0.6, 0.54).lightened(rng.randf_range(0.0, 0.12)))
	var at := Vector2(16, TILE - 1)
	for i in 60:  # up, and over to one side
		var t := i / 59.0
		at = Vector2(15.5 - 3.0 * sin(t * PI) + 9.0 * t * t * t, 31.0 - 27.0 * sin(t * PI * 0.56))
		img.set_pixelv(Vector2i(at), stem)
		if t < 0.7:
			img.set_pixelv(Vector2i(at) + Vector2i(1, 0), stem.darkened(0.15))
	for i in 6:  # the short stalk of the bell on the other side
		img.set_pixel(9 + i, 8 if i < 3 else 9, stem)
	for bell: Array in [[25, 6, 6], [19, 5, 5], [9, 9, 6], [16, 14, 5]]:
		var h: int = bell[2]
		for dy in h + 1:
			var half := 1 if dy < 2 else (2 if dy < h else 3)
			for dx in range(-half, half + 1):
				if dy == h and absi(dx) % 2 == 0 and absi(dx) != 0:
					continue  # a scalloped hem
				var p := Vector2i(int(bell[0]) + dx, int(bell[1]) + dy)
				if p.x >= 0 and p.x < TILE:
					img.set_pixelv(p, Color(0.78, 0.87, 1.0) if absi(dx) == half else Color(0.94, 0.97, 1.0))
		img.set_pixel(int(bell[0]), int(bell[1]) + h, Color(1.0, 0.95, 0.7))


## S9-4: turned soil: four furrows, their ridges lit and their bottoms dark; wet soil is darker, with a few glints.
static func _farmland(img: Image, rng: RandomNumberGenerator, wet: bool) -> void:
	var soil := Color(0.34, 0.23, 0.15) if wet else Color(0.55, 0.4, 0.26)
	for y in TILE:
		var at := y % 8
		var light: float = [-0.09, -0.06, 0.0, 0.05, 0.07, 0.04, -0.01, -0.06][at]
		for x in TILE:
			var c := _shade(soil, light * (0.8 if wet else 1.0) + rng.randf_range(-0.018, 0.018))
			img.set_pixel(x, y, c)
	for i in 14:  # clods
		var p := Vector2i(rng.randi_range(0, TILE - 2), rng.randi_range(0, 3) * 8 + rng.randi_range(2, 5))
		img.set_pixelv(p, soil.lightened(0.14))
		img.set_pixelv(p + Vector2i(1, 0), soil.darkened(0.2))
	if wet:
		for i in 9:
			img.set_pixel(rng.randi_range(0, TILE - 1), rng.randi_range(0, 3) * 8, Color(0.42, 0.42, 0.47))


## S9-4: crop `crop` (0 wheat, 1 carrots, 2 beans) at `stage` 0 to 3 (ripe).
static func _crop(img: Image, rng: RandomNumberGenerator, crop: int, stage: int) -> void:
	img.fill(Color(0, 0, 0, 0))
	match crop:
		0:
			_wheat(img, rng, stage)
		1:
			_carrots(img, rng, stage)
		_:
			_beans(img, rng, stage)


static func _wheat(img: Image, rng: RandomNumberGenerator, stage: int) -> void:
	var green := Color(0.42, 0.68, 0.28)
	var stalk: Color = [green, green, green.lerp(Color(0.78, 0.72, 0.32), 0.45), Color(0.84, 0.66, 0.28)][stage]
	for b in 7:
		var root := 3 + b * 4 + rng.randi_range(0, 1)
		var tall: int = [6, 13, 21, 25][stage] + rng.randi_range(-2, 2)
		var lean := rng.randf_range(-2.0, 2.0) * tall / 26.0
		for i in tall:
			var t := float(i) / tall
			_dot(img, Vector2i(root + int(lean * t * t), TILE - 1 - i), stalk.darkened(0.25 * (1.0 - t)))
			if stage < 2 or i % 9 == 4:  # blades to the side
				_dot(img, Vector2i(root + int(lean * t * t) + (1 if (i / 3 + b) % 2 == 0 else -1), TILE - 1 - i), stalk.lightened(0.08))
		if stage >= 2:  # the ear: grains side by side, and a beard over them when ripe
			var top := TILE - 1 - tall
			var ear := Color(0.7, 0.74, 0.36) if stage == 2 else Color(0.95, 0.78, 0.36)
			for i in (5 if stage == 2 else 8):
				for w in [-1, 0, 1]:
					_dot(img, Vector2i(root + int(lean) + w, top + i), ear.darkened(0.2) if (i + w) % 2 == 0 else ear)
			if stage == 3:
				for w in [-1, 1]:
					_dot(img, Vector2i(root + int(lean) + w * 2, top - 1), ear)
					_dot(img, Vector2i(root + int(lean) + w * 2, top + 2), ear.lightened(0.15))


static func _carrots(img: Image, rng: RandomNumberGenerator, stage: int) -> void:
	var green := Color(0.34, 0.62, 0.26)
	for plant in 3:
		var root := 6 + plant * 10 + rng.randi_range(-1, 1)
		var ground := TILE - 1
		if stage == 3:  # the tops of the carrots stand out of the soil
			for y in 6:
				for x in range(-2 if y > 1 else -1, 3 if y > 1 else 2):
					_dot(img, Vector2i(root + x, ground - 5 + y), Color(0.95, 0.52, 0.16).darkened(0.14 if x > 0 else 0.0).lightened(0.15 if y == 2 and x < 0 else 0.0))
			ground -= 5
		for leaf in int([2, 4, 5, 6][stage]):  # feathery leaves, spread like a fan
			var tall: float = [5.0, 10.0, 15.0, 17.0][stage] * rng.randf_range(0.8, 1.1)
			var side: float = (leaf - (int([2, 4, 5, 6][stage]) - 1) / 2.0) * 0.32
			for i in int(tall):
				var t := i / tall
				var p := Vector2i(root + int(side * i * (0.6 + 0.5 * t)), ground - i)
				var c := green.darkened(0.22 * (1.0 - t))
				_dot(img, p, c)
				if i > 2 and i % 2 == 0:
					_dot(img, p + Vector2i(1, 0), c.lightened(0.15))
					_dot(img, p + Vector2i(-1, 1), c.lightened(0.08))


## Beans climb a stick: leaves in threes, white flowers, then long pods.
static func _beans(img: Image, rng: RandomNumberGenerator, stage: int) -> void:
	var green := Color(0.32, 0.58, 0.27)
	for plant in 2:
		var root := 9 + plant * 14 + rng.randi_range(-2, 1)
		var tall: int = [6, 14, 23, 25][stage] + rng.randi_range(-1, 2)
		if stage > 0:
			for i in 28:
				_dot(img, Vector2i(root, TILE - 1 - i), Color(0.6, 0.45, 0.28).darkened(0.12 * (i % 3)))
		for i in tall:
			var x := root + int(round(sin(i * 0.7) * 1.6))
			_dot(img, Vector2i(x, TILE - 1 - i), green.darkened(0.2))
			if i % 4 == 3:
				var side := -1 if (i / 4) % 2 == 0 else 1
				var mid := Vector2i(x + side * rng.randi_range(3, 4), TILE - 1 - i)
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						if absi(dx) + absi(dy) <= 2:
							_dot(img, mid + Vector2i(dx, dy), green.lightened(0.16) if dy < 0 else green)
				if stage == 2:
					_dot(img, mid + Vector2i(-side * 2, 1), Color(0.98, 0.96, 0.98))
					_dot(img, mid + Vector2i(-side * 2, 2), Color(0.93, 0.82, 0.92))
				if stage == 3:
					for k in 7:
						for w in 2:
							_dot(img, mid + Vector2i(-side * 2 + w, 1 + k), Color(0.66, 0.82, 0.4).darkened(0.18 * w).lightened(0.12 if k % 2 == 0 else 0.0))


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


