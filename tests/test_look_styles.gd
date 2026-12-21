extends "res://tests/base_test.gd"
## S5-0: the look sheet's three styles.


func test_every_style_draws_full_tiles() -> void:
	for style in LookStyles.STYLES:
		for kind in LookStyles.STYLED:
			var img := LookStyles.tile(style, kind, 0)
			assert_eq(img.get_size(), Vector2i(BlockTextures.TILE, BlockTextures.TILE), "%s tile size" % style)
			assert_near(img.get_pixel(5, 9).a, 1.0, 0.001, "%s tile is opaque" % style)


func test_today_is_the_current_textures() -> void:
	var a := LookStyles.tile("today", BlockTextures.Tile.STONE, 1)
	var b := BlockTextures.make_tile(BlockTextures.Tile.STONE, 1)
	assert_eq(a.get_data(), b.get_data(), "today = BlockTextures")


func test_styles_differ_and_repeat() -> void:
	var g := BlockTextures.Tile.GRASS_TOP
	var clean := LookStyles.tile("clean", g, 0).get_data()
	var paint := LookStyles.tile("painterly", g, 0).get_data()
	assert_false(clean == paint, "clean and painterly differ")
	assert_false(clean == LookStyles.tile("today", g, 0).get_data(), "clean differs from today")
	assert_eq(paint, LookStyles.tile("painterly", g, 0).get_data(), "same style, same picture")


func test_unstyled_tiles_stay_as_today() -> void:
	var w := BlockTextures.Tile.WATER
	assert_eq(LookStyles.tile("painterly", w, 2).get_data(), BlockTextures.make_tile(w, 2).get_data(), "water unchanged")


func test_atlas_layout_matches() -> void:
	var img := LookStyles.make_image("clean")
	assert_eq(img.get_size(), BlockTextures.make_image().get_size(), "same atlas size")
	assert_false(LookStyles.apply("sepia"), "unknown style refused")
