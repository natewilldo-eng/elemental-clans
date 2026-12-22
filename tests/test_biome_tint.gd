extends "res://tests/base_test.gd"
## S5-1: clean tiles that meet without seams, and grass and leaves coloured by biome.

const T := BlockTextures.TILE
const SEED := 12345


func _far(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func test_ground_variants_meet_without_seams() -> void:
	# Any variant may stand beside any other: across the join the colour changes no more than one tone.
	for kind: int in [BlockTextures.Tile.GRASS_TOP, BlockTextures.Tile.SAND, BlockTextures.Tile.SNOW_TOP, BlockTextures.Tile.MOSS_TOP]:
		for a in BlockTextures.VARIANTS:
			for b in BlockTextures.VARIANTS:
				var left := BlockTextures.make_tile(kind, a)
				var right := BlockTextures.make_tile(kind, b)
				var jumps := 0
				for y in T:
					if _far(left.get_pixel(T - 1, y), right.get_pixel(0, y)) > 0.2:
						jumps += 1
				assert_eq(jumps, 0, "tile %d: variant %d beside %d" % [kind, a, b])


func test_every_clean_tile_is_solid() -> void:
	for kind in BlockTextures.TILE_COUNT:
		var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
		if CleanTiles.paint(img, kind, 2):
			assert_eq(img.detect_alpha(), Image.ALPHA_NONE, "tile %d has no holes" % kind)


func test_mask_covers_green_only() -> void:
	var mask := BlockTextures.tint_mask().get_image()
	assert_true(mask.get_pixel(4, BlockTextures.Tile.GRASS_TOP * T + 4).r > 0.9, "grass is tinted")
	assert_true(mask.get_pixel(4, BlockTextures.Tile.GRASS_SIDE * T + 1).r > 0.9, "so is the grass over a side")
	assert_true(mask.get_pixel(4, BlockTextures.Tile.GRASS_SIDE * T + 28).r < 0.1, "its dirt is not")
	assert_true(mask.get_pixel(4, BlockTextures.Tile.STONE * T + 4).r < 0.1, "stone is not")
	assert_true(mask.get_pixel(4, BlockTextures.Tile.STONE_BRICKS * T + 4).r < 0.1, "nor are bricks")


func test_tint_is_the_same_for_the_same_seed_and_place() -> void:
	var a := BiomeTint.new(SEED)
	var b := BiomeTint.new(SEED)
	for i in 40:
		assert_eq(a.at(i * 37 - 600, i * 53 - 900), b.at(i * 37 - 600, i * 53 - 900))


func test_biomes_have_their_own_green_and_blend() -> void:
	var tint := BiomeTint.new(SEED)
	var colors := BiomeTint.load_colors()
	assert_true(_far(colors["grove"], colors["meadow"]) > 0.2 and _far(colors["highlands"], colors["meadow"]) > 0.1)
	# Walking from spawn to the middle of the first grove and of the Highlands: no step is a jump.
	for goal: Vector2 in [TerrainGenerator.first_grove_center(SEED), TerrainGenerator.first_highlands_center(SEED)]:
		var last := tint.at(0, 0)
		var biggest := 0.0
		var steps := int(goal.length())
		for i in range(1, steps + 1):
			var p := goal * (float(i) / steps)
			var c := tint.at(int(p.x), int(p.y))
			biggest = maxf(biggest, _far(c, last))
			last = c
		assert_true(biggest < 0.15, "smooth all the way (biggest step %s)" % biggest)


func test_picture_and_map_line_up() -> void:
	var tint := BiomeTint.new(SEED)
	var img := tint.picture(Vector2i(-40, 80), 4, 8)
	var want := tint.at(-40 + 2 * 8, 80 + 3 * 8)
	assert_true(_far(img.get_pixel(2, 3) * 2.0, want) < 0.03, "pixel (2, 3), halved")
	# The map's middle is within half a move of the camera, on the same grid wherever it is.
	for x: float in [-1000.0, -65.0, 0.0, 63.0, 777.0]:
		var o := BiomeTintMap.origin_for(x, -x)
		assert_eq(posmod(o.x, BiomeTintMap.STEP), 0)
		assert_true(absf(o.x + BiomeTintMap.SIZE * BiomeTintMap.STEP / 2.0 - x) <= BiomeTintMap.MOVE / 2.0)
