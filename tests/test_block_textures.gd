extends "res://tests/base_test.gd"

## S2-2a: generated block textures. Same atlas on every PC, colours that match each block, variants
## that differ, and the right tile on each face.

const T := BlockTextures.TILE


func _average(img: Image) -> Color:
	var sum := Color(0, 0, 0, 0)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			sum += img.get_pixel(x, y)
	return sum / float(img.get_width() * img.get_height())


func test_atlas_has_one_row_per_tile_and_a_column_per_variant() -> void:
	var img := BlockTextures.make_image()
	assert_eq(img.get_size(), Vector2i(T * BlockTextures.VARIANTS, T * BlockTextures.TILE_COUNT))
	assert_eq(BlockTextures.atlas_size(), Vector2i(BlockTextures.VARIANTS, BlockTextures.TILE_COUNT))
	assert_true(BlockTextures.atlas().get_image().has_mipmaps(), "mipmaps keep distant blocks from shimmering")


func test_atlas_is_the_same_every_time() -> void:
	assert_eq(BlockTextures.make_image().get_data(), BlockTextures.make_image().get_data())


func test_variants_differ() -> void:
	for kind in range(BlockTextures.TILE_COUNT):
		var a := BlockTextures.make_tile(kind, 0).get_data()
		var b := BlockTextures.make_tile(kind, 1).get_data()
		assert_true(a != b, "tile %d variants 0 and 1 must differ" % kind)


func test_tiles_look_like_their_block() -> void:
	# A block's particles use BlockLibrary.COLORS, so its texture should average close to it.
	var pairs := {
		BlockTextures.Tile.GRASS_TOP: TerrainGenerator.GRASS,
		BlockTextures.Tile.DIRT: TerrainGenerator.DIRT,
		BlockTextures.Tile.STONE: TerrainGenerator.STONE,
		BlockTextures.Tile.PLANKS: BlockLibrary.PLANKS,
	}
	for kind: int in pairs:
		var avg := _average(BlockTextures.make_tile(kind, 0))
		var want: Color = BlockLibrary.COLORS[pairs[kind]]
		var diff := absf(avg.r - want.r) + absf(avg.g - want.g) + absf(avg.b - want.b)
		assert_true(diff < 0.18, "tile %d averages %s, block colour is %s" % [kind, avg, want])
		assert_near(avg.a, 1.0, 0.001, "solid blocks are fully opaque")


func test_glass_is_mostly_see_through_with_a_frame() -> void:
	var g := BlockTextures.make_tile(BlockTextures.Tile.GLASS, 0)
	assert_true(_average(g).a < 0.4)
	assert_true(g.get_pixel(0, 5).a > 0.6, "the frame is more solid")


func test_grass_side_has_grass_on_top_and_dirt_below() -> void:
	var side := BlockTextures.make_tile(BlockTextures.Tile.GRASS_SIDE, 0)
	var top_row := side.get_region(Rect2i(0, 0, T, 2))
	var bottom := side.get_region(Rect2i(0, T - 8, T, 8))
	assert_true(_average(top_row).g > _average(bottom).g + 0.15, "green at the top, brown below")


func test_each_face_gets_the_right_tile() -> void:
	var grass := BlockLibrary.tiles_for(TerrainGenerator.GRASS)
	assert_eq(grass[VoxelBlockyModel.SIDE_POSITIVE_Y], BlockTextures.Tile.GRASS_TOP)
	assert_eq(grass[VoxelBlockyModel.SIDE_NEGATIVE_Y], BlockTextures.Tile.DIRT)
	for side in [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]:
		assert_eq(grass[side], BlockTextures.Tile.GRASS_SIDE)
	assert_eq(BlockLibrary.tiles_for(BlockLibrary.GLASS), [5, 5, 5, 5, 5, 5])
	assert_eq(BlockLibrary.tiles_for(TerrainGenerator.STONE)[0], BlockTextures.Tile.STONE)


func test_only_glass_material_is_see_through() -> void:
	var opaque := BlockLibrary.material(false)
	var glass := BlockLibrary.material(true)
	assert_false(opaque.shader.code.contains("#define SEE_THROUGH"), "opaque blocks keep their shadows")
	assert_true(glass.shader.code.contains("#define SEE_THROUGH"))
	assert_eq(opaque.get_shader_parameter("atlas"), BlockTextures.atlas())
	assert_eq(opaque.get_shader_parameter("variants"), BlockTextures.VARIANTS)


func test_library_still_has_one_model_per_block_id() -> void:
	var lib := BlockLibrary.build()
	assert_eq(lib.models.size(), BlockLibrary.block_ids().size())


func test_what_grows_moves_in_the_wind() -> void:
	for kind: int in [BlockLibrary.Kind.PLANT, BlockLibrary.Kind.VINE]:
		assert_true(BlockLibrary.material(kind).shader.code.contains("#define SWAY "), "kind %d moves" % kind)
	for kind: int in [BlockLibrary.Kind.OPAQUE, BlockLibrary.Kind.CUTOUT, BlockLibrary.Kind.GLOW, BlockLibrary.Kind.GLASS]:
		assert_false(BlockLibrary.material(kind).shader.code.contains("#define SWAY "), "kind %d stands still" % kind)
	var lib := BlockLibrary.build()
	var code := func(id: int) -> String: return ((lib.models[id] as VoxelBlockyModel).get_material_override(0) as ShaderMaterial).shader.code
	assert_true(code.call(TerrainGenerator.TALL_GRASS).contains("#define STANDING"), "grass bends from the root")
	assert_false(code.call(TerrainGenerator.LEAVES).contains("#define SWAY "), "solid blocks stay put, or gaps open beside the trunk")
	var rows := BlockLibrary.leaf_rows()
	assert_eq(rows.size(), 8, "as many as the shader takes")
	for id: int in BlockLibrary.block_ids():
		if id != TerrainGenerator.AIR:
			assert_eq(rows.has(BlockLibrary.tiles_for(id)[0]), BlockLibrary.is_leaves(id), "block %d: only leaves rustle" % id)
	assert_false(code.call(TerrainGenerator.WATER_LILY).contains("#define SWAY "), "lilies lie on the water")
	# The shader tells root from tip by where a corner is in its tile.
	var mesh := BlockLibrary.cross_mesh(BlockTextures.Tile.TALL_GRASS).surface_get_arrays(0)
	for i in range((mesh[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()):
		var along := fposmod(mesh[Mesh.ARRAY_TEX_UV][i].y * BlockTextures.atlas_size().y, 1.0)
		assert_near(1.0 - along, mesh[Mesh.ARRAY_VERTEX][i].y, 0.01)
	BlockLibrary.set_wind(2.0)
	for m in BlockLibrary.last_materials:
		assert_eq(m.get_shader_parameter("wind"), 2.0)
	assert_near(WeatherEventsView.wind_strength(0.0, 0.0), 1.0)
	assert_true(WeatherEventsView.wind_strength(1.0, 1.0) > 2.0, "storms blow harder")


func test_grove_blocks_and_saplings() -> void:
	var reg := ItemRegistry.load_file()
	for id: int in range(15, 27):
		assert_true(id in BlockLibrary.block_ids(), "block %d has a model" % id)
		assert_true(reg.item_for_block(id) != "", "block %d has an item" % id)
	for sapling: int in BlockLibrary.SAPLING_KINDS:
		assert_true(sapling in BlockLibrary.PLANTS, "saplings are plants")
	assert_true(TerrainGenerator.MOSS in BlockLibrary.SOIL, "plants can go on moss")
	for id: int in BlockLibrary.GLOWING:
		assert_true(id in BlockLibrary.PLANTS)
	var glow := BlockLibrary.material(BlockLibrary.Kind.GLOW)
	assert_true(glow.shader.code.contains("#define GLOW"), "glowcaps use the glowing material")
	assert_true(glow.shader.code.contains("#define CUTOUT"))
