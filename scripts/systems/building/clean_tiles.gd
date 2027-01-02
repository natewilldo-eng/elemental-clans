class_name CleanTiles
extends RefCounted
## S5-1: the terrain and building tiles in the clean style the family chose (S5-0): a few flat tones,
## crisp edges, little speckle. BlockTextures asks this first and draws the rest itself.
##
## Neighbouring blocks show different variants, so what touches a tile's edge comes from `shared`
## (seeded by the tile kind alone: the same in every variant) and only the middle from `own` (seeded
## by kind and variant). Any variant therefore meets any other without a seam.

const T := 32  # BlockTextures.TILE (not referenced here: the two scripts would load each other)

const GRASS := Color(0.38, 0.64, 0.29)
const DIRT := Color(0.49, 0.35, 0.225)
const STONE := Color(0.54, 0.53, 0.51)
const PLANK := Color(0.74, 0.57, 0.35)
const MOSS := Color(0.28, 0.47, 0.21)
const CITY := Color(0.65, 0.62, 0.55)
const SEA_STONE := Color(0.46, 0.475, 0.48)
const GLIMMER := Color(0.44, 0.62, 0.56)
const SPIRESTONE := Color(0.55, 0.53, 0.62)
const SNOW := Color(0.93, 0.95, 0.98)
const SANDSTONE := Color(0.83, 0.68, 0.44)


## Draws `kind` into `img` if this style has it. Returns false (img untouched) if it does not.
static func paint(img: Image, kind: int, variant: int) -> bool:
	var shared := RandomNumberGenerator.new()
	shared.seed = 5000 + kind * 37
	var own := RandomNumberGenerator.new()
	own.seed = 5000 + kind * 37 + (variant + 1) * 7919
	match kind:
		BlockTextures.Tile.GRASS_TOP:
			_tones(img, shared, own, GRASS, 3, 0.045)
			_blades(img, own, 9, GRASS)
		BlockTextures.Tile.GRASS_SIDE:
			_dirt(img, shared, own)
			_fringe(img, shared, own, GRASS, 5, 6)
		BlockTextures.Tile.DIRT:
			_dirt(img, shared, own)
		BlockTextures.Tile.STONE:
			_stone(img, shared, own, STONE)
		BlockTextures.Tile.PLANKS:
			_planks(img, own)
		BlockTextures.Tile.STONE_BRICKS:
			_bricks(img, own)
		BlockTextures.Tile.LOG_SIDE:
			_bark(img, shared, own, Color(0.43, 0.31, 0.19), 0.055, true)
		BlockTextures.Tile.LOG_TOP:
			_rings(img, own, Color(0.72, 0.57, 0.36), Color(0.4, 0.28, 0.17))
		BlockTextures.Tile.LEAVES:
			_leaves(img, shared, own, Color(0.25, 0.48, 0.21))
		BlockTextures.Tile.SAND:
			_tones(img, shared, own, Color(0.84, 0.77, 0.56), 3, 0.025)
			_specks(img, own, 5, Color(0.92, 0.87, 0.7))
		BlockTextures.Tile.BIRCH_SIDE:
			_birch(img, shared, own)
		BlockTextures.Tile.BIRCH_TOP:
			_rings(img, own, Color(0.86, 0.79, 0.6), Color(0.86, 0.84, 0.78))
		BlockTextures.Tile.BIRCH_LEAVES:
			_leaves(img, shared, own, Color(0.45, 0.62, 0.27))
		BlockTextures.Tile.PINE_SIDE:
			_plates(img, shared, own)
		BlockTextures.Tile.PINE_NEEDLES:
			_needles(img, shared, own)
		BlockTextures.Tile.ELDER_SIDE:
			_bark(img, shared, own, Color(0.33, 0.31, 0.25), 0.06, false)
			_moss_patches(img, shared, own)
		BlockTextures.Tile.ELDER_TOP:
			_rings(img, own, Color(0.55, 0.43, 0.29), Color(0.33, 0.31, 0.25))
		BlockTextures.Tile.ELDER_LEAVES:
			_leaves(img, shared, own, Color(0.18, 0.4, 0.21))
		BlockTextures.Tile.MOSS_TOP:
			_tones(img, shared, own, MOSS, 3, 0.045)
			_specks(img, own, 9, Color(0.38, 0.58, 0.28))
		BlockTextures.Tile.MOSS_SIDE:
			_dirt(img, shared, own)
			_fringe(img, shared, own, MOSS, 5, 8)
		BlockTextures.Tile.SNOW_TOP:
			_tones(img, shared, own, SNOW, 3, 0.02)
		BlockTextures.Tile.SNOW_SIDE:
			_stone(img, shared, own, STONE)
			_fringe(img, shared, own, SNOW, 4, 5)
		BlockTextures.Tile.SKYSTONE:
			_skystone(img, shared, own)
		BlockTextures.Tile.COAL_ORE:
			_ore(img, shared, own, Color(0.13, 0.13, 0.15), Color(0.3, 0.31, 0.35))
		BlockTextures.Tile.IRON_ORE:
			_ore(img, shared, own, Color(0.72, 0.45, 0.3), Color(0.9, 0.68, 0.52))
		BlockTextures.Tile.GLIMMER_TOP:
			_tones(img, shared, own, GLIMMER, 3, 0.04)
			_blades(img, own, 7, GLIMMER)
			_specks(img, own, 3, Color(0.78, 0.92, 0.86))
		BlockTextures.Tile.GLIMMER_SIDE:
			_stone(img, shared, own, SPIRESTONE)
			_fringe(img, shared, own, GLIMMER, 4, 6)
		BlockTextures.Tile.SPIRESTONE:
			_stone(img, shared, own, SPIRESTONE)
		BlockTextures.Tile.LIGHT_CRYSTAL:
			_crystal(img, shared, own, Color(0.79, 0.66, 0.42), Color(1.0, 0.95, 0.76))
		BlockTextures.Tile.DARK_CRYSTAL:
			_crystal(img, shared, own, Color(0.24, 0.17, 0.35), Color(0.47, 0.35, 0.66))
		BlockTextures.Tile.LIGHT_VEIN:
			_vein(img, shared, own, Color(1.0, 0.93, 0.68), Color(0.82, 0.68, 0.45))
		BlockTextures.Tile.DULL_VEIN:
			_vein(img, shared, own, Color(0.3, 0.22, 0.43), Color(0.4, 0.34, 0.5))
		BlockTextures.Tile.HEARTSTONE:
			_heartstone(img, own, Color(0.27, 0.19, 0.4), Color(0.45, 0.34, 0.62))
		BlockTextures.Tile.HEARTSTONE_LIT:
			_heartstone(img, own, Color(0.98, 0.84, 0.52), Color(1.0, 0.97, 0.84))
		BlockTextures.Tile.CRYSTAL_LAMP:
			_crystal(img, shared, own, Color(0.96, 0.82, 0.54), Color(1.0, 0.97, 0.84))
			for y in T:
				for x in T:
					if y < 6 or y > T - 6 or x < 11 or x > 20:
						img.set_pixel(x, y, SPIRESTONE.darkened(0.25 if y in [5, T - 5] else 0.1))
		BlockTextures.Tile.SPIRE_BRICKS:
			_bricks(img, own)
			for y in T:
				for x in T:
					var v := img.get_pixel(x, y).get_luminance()
					img.set_pixel(x, y, Color(v * 1.07, v * 1.03, v * 1.22))
		BlockTextures.Tile.CORAL_RED, BlockTextures.Tile.CORAL_GOLD, BlockTextures.Tile.CORAL_VIOLET:
			var c: Color = [Color(0.86, 0.38, 0.38), Color(0.91, 0.68, 0.34), Color(0.59, 0.42, 0.76)][kind - BlockTextures.Tile.CORAL_RED]
			_tones(img, shared, own, c, 3, 0.05)
			_specks(img, own, 12, c.lightened(0.35))
			_specks(img, own, 6, c.darkened(0.2))
		BlockTextures.Tile.PEARL_BRICKS:
			_bricks(img, own)
			for y in T:
				for x in T:
					var v := img.get_pixel(x, y).get_luminance()
					img.set_pixel(x, y, Color(0.3 + v * 0.98, 0.32 + v * 0.98, 0.34 + v * 0.98))
		BlockTextures.Tile.BRASS:
			_tones(img, shared, own, Color(0.7, 0.54, 0.29), 3, 0.03)
			_specks(img, own, 7, Color(0.42, 0.62, 0.52))
			for i in T:
				for e: int in [0, T - 1]:
					img.set_pixel(i, e, Color(0.5, 0.37, 0.2))
					img.set_pixel(e, i, Color(0.5, 0.37, 0.2))
			for q: Vector2i in [Vector2i(3, 3), Vector2i(T - 5, 3), Vector2i(3, T - 5), Vector2i(T - 5, T - 5)]:
				img.fill_rect(Rect2i(q, Vector2i(2, 2)), Color(0.88, 0.75, 0.46))
		BlockTextures.Tile.MOON_LANTERN:
			for y in T:
				for x in T:
					var edge := mini(mini(x, y), mini(T - 1 - x, T - 1 - y))
					var near := 1.0 - clampf(Vector2(x - 15.5, y - 17.0).length() / 15.0, 0.0, 1.0)
					var col := Color(0.55, 0.74, 1.0).lerp(Color(0.95, 0.98, 1.0), near)
					if edge < 3 or y > 11 and y < 14 or absi(x - 16) < 1:
						col = Color(0.56, 0.62, 0.74).lightened(0.25 if edge == 1 else 0.06 * own.randf())
					img.set_pixel(x, y, col)
		BlockTextures.Tile.TOADSTOOL_SIDE, BlockTextures.Tile.SHROOM_TABLE_SIDE:
			_bark(img, shared, own, Color(0.9, 0.86, 0.78), 0.03, false)
			var from := 16 if kind == BlockTextures.Tile.TOADSTOOL_SIDE else 0
			for y in range(from, from + 8):
				for x in T:
					var low := y > from + 5
					var spot := not low and Vector2(fposmod(x + 3.0, 11.0) - 5.0, y - from - 3.0).length() < 1.9
					img.set_pixel(x, y, Color(0.96, 0.9, 0.8) if spot else Color(0.93, 0.82, 0.7) if low else Color(0.77, 0.24, 0.2).lightened(0.05 * own.randf()))
		BlockTextures.Tile.TOADSTOOL_TOP:
			_tones(img, shared, own, Color(0.78, 0.25, 0.21), 3, 0.03)
			for q: Vector3 in [Vector3(9, 10, 3.2), Vector3(21, 8, 2.4), Vector3(23, 20, 3.4), Vector3(12, 23, 2.6), Vector3(16, 15.5, 1.8)]:
				for y in T:
					for x in T:
						if Vector2(x - q.x, y - q.y).length() < q.z:
							img.set_pixel(x, y, Color(0.97, 0.92, 0.84))
		BlockTextures.Tile.PEARL_LAMP:
			var turn := own.randf() * TAU
			for y in T:
				for x in T:
					var edge := mini(mini(x, y), mini(T - 1 - x, T - 1 - y))
					var soft := 0.5 + 0.5 * sin(turn + x * 0.42 + y * 0.31 + sin(y * 0.5))
					img.set_pixel(x, y, Color(0.86, 0.97, 0.92).lerp(Color(0.68, 0.9, 0.86), soft) if edge > 4 else Color(0.66, 0.5, 0.28).darkened(0.3 if edge in [0, 4] else 0.0))
		BlockTextures.Tile.BLUE_ICE:
			_ice(img, shared, own, Color(0.6, 0.79, 0.91), Color(0.86, 0.95, 1.0), 0.05)
		BlockTextures.Tile.GLASS_ICE:
			_ice(img, shared, own, Color(0.17, 0.33, 0.47), Color(0.5, 0.72, 0.84), 0.035)
			for i in 12:  # a hard shine across it
				for w in 2:
					img.set_pixel(8 + i, 20 - i + w, Color(0.62, 0.82, 0.92))
		BlockTextures.Tile.FROST_STONE:
			_stone(img, shared, own, Color(0.44, 0.47, 0.54))
			_specks(img, own, 9, Color(0.84, 0.9, 0.96))
		BlockTextures.Tile.FROST_BRICKS:
			_bricks(img, own)
			for y in T:
				for x in T:
					var v := img.get_pixel(x, y).get_luminance()
					img.set_pixel(x, y, Color(v * 0.92, v * 1.03, v * 1.24))
			_specks(img, own, 5, Color(0.84, 0.9, 0.96))
		BlockTextures.Tile.ICE_RING:
			_stone(img, shared, own, Color(0.44, 0.47, 0.54))
			_specks(img, own, 6, Color(0.84, 0.9, 0.96))
			for y in T:
				for x in T:
					var ring := Vector2(x - 15.5, y - 18.0).length()
					if ring > 6.0 and ring < 9.6:
						img.set_pixel(x, y, Color(0.36, 0.2, 0.13) if ring < 6.9 or ring > 8.9 else Color(0.78, 0.46, 0.25) if x + y < 32 else Color(0.62, 0.35, 0.2))
			img.fill_rect(Rect2i(12, 5, 8, 7), Color(0.36, 0.2, 0.13))
			img.fill_rect(Rect2i(13, 6, 6, 5), Color(0.8, 0.5, 0.28))
		BlockTextures.Tile.SANDSTONE:
			for y in T:  # laid down in bands, the same in every variant so that they run on
				var band := 0.045 * sin(TAU * y / T * 2.0 + 0.6) + 0.03 * sin(TAU * y / T * 5.0)
				for x in T:
					var wave := 0.016 * sin(TAU * x / T + y * 0.4)
					img.set_pixel(x, y, _shade(SANDSTONE, snappedf(band + wave, 0.02)))
			_specks(img, own, 8, SANDSTONE.darkened(0.16))
		BlockTextures.Tile.SAND_BRICKS:
			_bricks(img, own)
			_sandy(img, 1.0)
		BlockTextures.Tile.CARVED_SAND:
			_carved(img, own)
			_sandy(img, 1.08)
		BlockTextures.Tile.SUN_TILE:
			for y in T:
				for x in T:
					var off := Vector2(x - 15.5, y - 15.5)
					var far := off.length()
					var ray := absf(wrapf(off.angle() * 8.0 / TAU, -0.5, 0.5))
					var c := Color(0.17, 0.45, 0.58).lerp(Color(0.23, 0.55, 0.66), 0.5 + 0.5 * sin(x * 0.5) * sin(y * 0.5))
					if far < 4.6 or far > 5.6 and far < 11.5 and ray < 0.3 * (1.0 - (far - 5.6) / 6.5):
						c = Color(0.95, 0.76, 0.36)
					if mini(mini(x, y), mini(T - 1 - x, T - 1 - y)) == 0:
						c = Color(0.72, 0.6, 0.42)
					img.set_pixel(x, y, c)
			_specks(img, own, 5, Color(0.34, 0.62, 0.7))
		BlockTextures.Tile.PALM_SIDE:
			_tones(img, shared, own, Color(0.6, 0.46, 0.3), 3, 0.035)
			for y in T:
				for x in T:
					var ring := posmod(y + int(1.6 * sin(TAU * x / T)), 8)
					if ring < 2:
						img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.3 if ring == 0 else 0.14))
					elif ring == 2:
						img.set_pixel(x, y, img.get_pixel(x, y).lightened(0.14))
		BlockTextures.Tile.PALM_TOP:
			_rings(img, own, Color(0.74, 0.6, 0.4), Color(0.5, 0.37, 0.24))
		BlockTextures.Tile.PALM_LEAVES:
			_needles(img, shared, own)
			for y in T:
				for x in T:
					var v := img.get_pixel(x, y).get_luminance()
					img.set_pixel(x, y, Color(0.12 + v * 1.0, 0.26 + v * 1.2, 0.08 + v * 0.55))
		BlockTextures.Tile.CACTUS_SIDE, BlockTextures.Tile.CACTUS_TOP:
			for y in T:
				for x in T:
					var far := Vector2(x - 15.5, y - 15.5).length()
					var rib := 0.5 + 0.5 * cos(TAU * x / 8.0) if kind == BlockTextures.Tile.CACTUS_SIDE else 0.5 + 0.5 * cos(Vector2(x - 15.5, y - 15.5).angle() * 8.0) * clampf(far / 10.0, 0.0, 1.0)
					img.set_pixel(x, y, Color(0.2, 0.4, 0.22).lerp(Color(0.44, 0.66, 0.38), snappedf(rib, 0.34)))
			for i in 12:  # spines, in pairs on the ribs
				var at := Vector2i((i % 4) * 8, int(i / 4.0) * 11 + 3 + (i % 2) * 5)
				at.y += own.randi_range(0, 4)
				img.set_pixel(at.x, at.y % T, Color(0.96, 0.94, 0.8))
				img.set_pixel(mini(at.x + 1, T - 1), (at.y + 1) % T, Color(0.9, 0.86, 0.7))
		BlockTextures.Tile.PAINTED_RED, BlockTextures.Tile.PAINTED_GOLD, BlockTextures.Tile.PAINTED_GREEN, BlockTextures.Tile.PAINTED_BLUE, BlockTextures.Tile.PAINTED_VIOLET, BlockTextures.Tile.PAINTED_WHITE:
			_painted(img, own, kind - BlockTextures.Tile.PAINTED_RED)
		BlockTextures.Tile.SAND_COLUMN:
			for y in T:
				for x in T:
					var flute := 0.5 + 0.5 * cos(TAU * x / 5.0 + 0.6)
					img.set_pixel(x, y, Color(0.88, 0.74, 0.5).darkened(snappedf(0.2 * (1.0 - flute), 0.05)))
			_specks(img, own, 6, Color(0.78, 0.63, 0.41))
		BlockTextures.Tile.CACTUS_FRUIT_SIDE, BlockTextures.Tile.CACTUS_FRUIT_TOP:
			var top := kind == BlockTextures.Tile.CACTUS_FRUIT_TOP
			paint(img, BlockTextures.Tile.CACTUS_TOP if top else BlockTextures.Tile.CACTUS_SIDE, variant)
			for y in T:
				for x in T:
					if not top and y < 6 or top and (Rect2i(6, 8, 6, 6).has_point(Vector2i(x, y)) or Rect2i(18, 6, 6, 6).has_point(Vector2i(x, y)) or Rect2i(14, 18, 6, 6).has_point(Vector2i(x, y))):
						img.set_pixel(x, y, Color(0.9, 0.3, 0.46).lerp(Color(0.98, 0.56, 0.5), 0.5 + 0.5 * sin(x * 1.1 + y * 0.9)) if (x * 5 + y * 3) % 11 > 0 else Color(1.0, 0.86, 0.6))
		BlockTextures.Tile.DEEP_STONE:
			_stone(img, shared, own, Color(0.3, 0.31, 0.38))
		BlockTextures.Tile.DARK_LOAM:
			_tones(img, shared, own, Color(0.25, 0.2, 0.22), 3, 0.028)
			_specks(img, own, 7, Color(0.36, 0.3, 0.32))
		BlockTextures.Tile.CRUST_TOP:
			_tones(img, shared, own, Color(0.43, 0.59, 0.57), 3, 0.04)
			_spots(img, own, 7, 2.6, Color(0.58, 0.82, 0.78))
			_specks(img, own, 5, Color(0.74, 0.95, 0.9))
		BlockTextures.Tile.CRUST_SIDE:
			_tones(img, shared, own, Color(0.25, 0.2, 0.22), 3, 0.028)
			_fringe(img, shared, own, Color(0.42, 0.56, 0.55), 3, 6)
		BlockTextures.Tile.STEM_SIDE:
			_bark(img, shared, own, Color(0.78, 0.74, 0.68), 0.03, false)
		BlockTextures.Tile.STEM_TOP:
			_tones(img, shared, own, Color(0.84, 0.8, 0.74), 2, 0.03)
		BlockTextures.Tile.CAP_BLUE, BlockTextures.Tile.CAP_VIOLET, BlockTextures.Tile.CAP_AMBER:
			var skins: Array[Color] = [Color(0.2, 0.47, 0.67), Color(0.5, 0.29, 0.68), Color(0.7, 0.41, 0.2)]
			var shines: Array[Color] = [Color(0.5, 0.86, 0.98), Color(0.82, 0.6, 0.98), Color(1.0, 0.78, 0.45)]
			_tones(img, shared, own, skins[kind - BlockTextures.Tile.CAP_BLUE], 3, 0.03)
			_spots(img, own, 3, 3.6, shines[kind - BlockTextures.Tile.CAP_BLUE])
		BlockTextures.Tile.GILLS:
			for y in T:
				for x in T:
					var fold := 0.5 + 0.5 * cos(TAU * x / 8.0)
					img.set_pixel(x, y, Color(0.46, 0.66, 0.64).lerp(Color(0.7, 0.93, 0.88), snappedf(fold, 0.25)))
			_specks(img, own, 5, Color(0.86, 1.0, 0.95))
		BlockTextures.Tile.DEEP_BRICKS:
			_deep_bricks(img, shared, own)
		BlockTextures.Tile.CARVED_DEEP:
			_deep_bricks(img, shared, own, true)
			for y in T:  # (a flame in a ring)
				for x in T:
					var p := Vector2(x - 15.5, y - 15.5)
					var ring := absf(p.length() - 11.0) < 1.2
					var flame := Vector2(p.x * (1.5 + maxf(0.0, -p.y) * 0.16), p.y * 0.8 - 1.0).length() < 5.2
					if ring or flame:
						img.set_pixel(x, y, Color(0.62, 0.65, 0.76) if flame else Color(0.24, 0.25, 0.32))
		BlockTextures.Tile.DEEP_LAMP, BlockTextures.Tile.DEEP_LAMP_LIT:
			var burns := kind == BlockTextures.Tile.DEEP_LAMP_LIT
			for y in T:
				for x in T:
					var edge := mini(mini(x, y), mini(T - 1 - x, T - 1 - y))
					var near := 1.0 - clampf(Vector2(x - 15.5, y - 17.0).length() / 15.0, 0.0, 1.0)
					var col := Color(1.0, 0.68, 0.3).lerp(Color(1.0, 0.97, 0.8), near) if burns else Color(0.09, 0.1, 0.15).lerp(Color(0.2, 0.22, 0.3), near)
					if edge < 4 or absi(x - 16) < 1 or absi(y - 16) < 1:
						col = Color(0.5, 0.44, 0.34).darkened(0.3 if edge in [0, 3] else 0.05 * own.randf())
					img.set_pixel(x, y, col)
		BlockTextures.Tile.DEEP_DOOR:
			for y in T:
				for x in T:
					var p := Vector2(x - 15.5, y - 15.5)
					var r := p.length()
					var col := Color(0.34, 0.36, 0.45).lightened(0.05 * own.randf())
					if absf(r - 13.0) < 1.1 or r < 12.0 and absf(fposmod(p.angle() + r * 0.07, TAU / 6.0) - TAU / 12.0) * r < 0.9:
						col = Color(0.55, 0.9, 1.0)
					elif r < 3.0:
						col = Color(0.86, 0.98, 1.0)
					elif r > 14.6:
						col = Color(0.24, 0.25, 0.32)
					img.set_pixel(x, y, col)
		BlockTextures.Tile.RING_CRYSTAL, BlockTextures.Tile.ROSE_CRYSTAL:
			var skin := Color(0.26, 0.54, 0.8) if kind == BlockTextures.Tile.RING_CRYSTAL else Color(0.72, 0.34, 0.58)
			var slant := 0.45 + own.randf_range(-0.02, 0.02)
			for y in T:
				for x in T:
					var face := fposmod(x + y * slant, 32.0) / 32.0  # (long facets, each with a bright edge)
					var col := skin.lightened(snappedf(0.06 + 0.3 * absf(face - 0.5), 0.05)) if face > 0.07 else skin.lightened(0.42)
					img.set_pixel(x, y, col)
			_specks(img, own, 2, skin.lightened(0.6))
		BlockTextures.Tile.EMBER_ROCK:
			_stone(img, shared, own, Color(0.34, 0.2, 0.18))
		BlockTextures.Tile.ASH:
			_tones(img, shared, own, Color(0.36, 0.33, 0.34), 3, 0.03)
			_specks(img, own, 5, Color(0.62, 0.36, 0.24))
		BlockTextures.Tile.EMBER_FLOW:
			for y in T:
				for x in T:
					var heat := 0.5 + 0.25 * sin(TAU * (x * 2 + 3.0 * sin(TAU * y / T)) / T) + 0.25 * sin(TAU * (y * 3 + 2.0 * sin(TAU * x / T)) / T)
					img.set_pixel(x, y, Color(0.72, 0.2, 0.06).lerp(Color(1.0, 0.74, 0.26), snappedf(heat, 0.2)))
			_specks(img, own, 6, Color(1.0, 0.92, 0.6))
		BlockTextures.Tile.MOONSILVER_ORE:
			_stone(img, shared, own, Color(0.3, 0.31, 0.38))
			_spots(img, own, 5, 3.0, Color(0.78, 0.88, 1.0))
		BlockTextures.Tile.SUNSTONE_ORE:
			_stone(img, shared, own, Color(0.34, 0.2, 0.18))
			_spots(img, own, 5, 3.0, Color(1.0, 0.76, 0.34))
		BlockTextures.Tile.CRACKED_CRUST:
			_tones(img, shared, own, Color(0.4, 0.52, 0.51), 3, 0.03)
			for arm in 5:
				var way := TAU * arm / 5.0 + own.randf_range(-0.3, 0.3)
				var at := Vector2(16, 16)
				for i in 15:
					way += own.randf_range(-0.35, 0.35)
					at += Vector2.from_angle(way)
					if Rect2(0, 0, T, T).has_point(at):
						img.set_pixelv(Vector2i(at), Color(0.1, 0.1, 0.13))
		BlockTextures.Tile.SUN_LAMP:
			var flame := Vector2(15.5 + own.randf_range(-2.0, 2.0), 17.0 + own.randf_range(-2.0, 2.0))
			for y in T:
				for x in T:
					var edge := mini(mini(x, y), mini(T - 1 - x, T - 1 - y))
					var near := 1.0 - clampf(Vector2(x - flame.x, y - flame.y).length() / 16.0, 0.0, 1.0)
					var c := Color(1.0, 0.72, 0.34).lerp(Color(1.0, 0.95, 0.7), near)
					if edge < 4 or absi(x - 16) < 2 and y < 12:
						c = Color(0.62, 0.42, 0.2).darkened(0.25 if edge in [0, 3] else 0.0)
					img.set_pixel(x, y, c)
		BlockTextures.Tile.PATH_TOP:
			_tones(img, shared, own, Color(0.61, 0.48, 0.33), 3, 0.025)
			_specks(img, own, 5, Color(0.68, 0.62, 0.52))
		BlockTextures.Tile.ROAD:
			_cobbles(img, shared, own)
		BlockTextures.Tile.SILVER_LEAVES:
			_leaves(img, shared, own, Color(0.7, 0.78, 0.74))
		BlockTextures.Tile.SEA_STONE:
			_sea_stone(img, shared, own)
		BlockTextures.Tile.CITY_STONE:
			_city(img, own)
		BlockTextures.Tile.MOSSY_CITY_STONE:
			_city(img, own)
			_moss_patches(img, shared, own)
		BlockTextures.Tile.CARVED_STONE:
			_carved(img, own)
		BlockTextures.Tile.SEA_STONE_TOP:
			_stone(img, shared, own, SEA_STONE)
			_specks(img, own, 4, SEA_STONE.lightened(0.16))
		BlockTextures.Tile.SHELL_SAND:
			_tones(img, shared, own, Color(0.85, 0.78, 0.58), 3, 0.025)
			_shells(img, own)
		BlockTextures.Tile.DRIFTWOOD, BlockTextures.Tile.DRIFTWOOD_ACROSS:
			shared.seed = 7321  # the same grain either way
			_bark(img, shared, own, Color(0.7, 0.63, 0.54), 0.045, false)
			if kind == BlockTextures.Tile.DRIFTWOOD:
				img.rotate_90(CLOCKWISE)
		BlockTextures.Tile.FALLEN_LOG, BlockTextures.Tile.FALLEN_LOG_ACROSS:
			shared.seed = 7322  # the same grain either way
			_bark(img, shared, own, Color(0.4, 0.31, 0.21), 0.05, false)
			_moss_patches(img, shared, own)
			if kind == BlockTextures.Tile.FALLEN_LOG:
				img.rotate_90(CLOCKWISE)
		BlockTextures.Tile.DRIFTWOOD_END:
			_rings(img, own, Color(0.74, 0.68, 0.59), Color(0.6, 0.55, 0.48))
		BlockTextures.Tile.SEA_GLASS:
			_tones(img, shared, own, Color(0.5, 0.82, 0.72), 3, 0.05)
			_specks(img, own, 6, Color(0.82, 0.97, 0.9))
		_:
			return false
	return true


# --- Building blocks of the style -----------------------------------------------------------------

## A cells x cells noise grid for BlockTextures._sample(). Row 0 and column 0 are the tile's edge, so
## they are `shared`.
static func _grid(shared: RandomNumberGenerator, own: RandomNumberGenerator, cells: int) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	for y in cells:
		for x in cells:
			g.append(shared.randf() if x == 0 or y == 0 else own.randf())
	return g


static func _at(g: PackedFloat32Array, cells: int, x: int, y: int) -> float:
	return BlockTextures._sample(g, cells, x, y)


static func _shade(c: Color, n: float) -> Color:
	return BlockTextures._shade(c, n)


## Big patches of `levels` flat tones of `base`, `step` apart.
static func _tones(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color, levels: int, step: float) -> void:
	var g := _grid(shared, own, 4)
	for y in T:
		for x in T:
			# Noise bunches up in the middle: stretch it so every tone is used.
			var v := clampf((_at(g, 4, x, y) - 0.5) * 1.5 + 0.5, 0.0, 0.999)
			img.set_pixel(x, y, _shade(base, (int(v * levels) - (levels - 1) * 0.5) * step))


## A few tidy blades of grass, away from the edges.
static func _blades(img: Image, own: RandomNumberGenerator, n: int, base: Color) -> void:
	for i in n:
		var x := own.randi_range(1, T - 2)
		var y := own.randi_range(1, T - 4)
		img.set_pixel(x, y, base.lightened(0.2))
		img.set_pixel(x, y + 1, base.lightened(0.12))
		img.set_pixel(x, y + 2, base.darkened(0.1))


## S28-1: `n` round spots, up to `wide` across their half, darker at their rims.
static func _spots(img: Image, own: RandomNumberGenerator, n: int, wide: float, c: Color) -> void:
	for i in n:
		var at := Vector2(own.randf_range(5.0, T - 6.0), own.randf_range(5.0, T - 6.0))
		var r := own.randf_range(wide * 0.45, wide)
		for y in range(floori(at.y - r), ceili(at.y + r) + 1):
			for x in range(floori(at.x - r), ceili(at.x + r) + 1):
				var d := Vector2(x, y).distance_to(at)
				if d <= r and Rect2i(0, 0, T, T).has_point(Vector2i(x, y)):
					img.set_pixel(x, y, c if d < r - 1.0 else c.darkened(0.22))


## Small two-pixel marks: a light one with its shadow beside it.
static func _specks(img: Image, own: RandomNumberGenerator, n: int, c: Color) -> void:
	for i in n:
		var x := own.randi_range(1, T - 3)
		var y := own.randi_range(1, T - 2)
		img.set_pixel(x, y, c)
		img.set_pixel(x + 1, y, c.darkened(0.12))


static func _dirt(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	_tones(img, shared, own, DIRT, 3, 0.035)
	for i in 4:  # small stones: lit above, shadowed below
		var x := own.randi_range(2, T - 5)
		var y := own.randi_range(13, T - 4)
		for d in 3:
			img.set_pixel(x + d, y, Color(0.62, 0.5, 0.38))
			img.set_pixel(x + d, y + 1, Color(0.38, 0.26, 0.16))


## `c` hanging over the top of a side, `least` to least + `more` pixels deep: a lit top, a darker lip
## and a shadow on what is below.
static func _fringe(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, c: Color, least: int, more: int) -> void:
	var g := _grid(shared, own, 8)
	for x in T:
		var d := least + int(_at(g, 8, x, 12) * more)
		for y in d:
			img.set_pixel(x, y, c.lightened(0.1) if y < 2 else (c if y < d - 1 else c.darkened(0.2)))
		img.set_pixel(x, d, img.get_pixel(x, d).darkened(0.22))


## The nearest two of `pts` to a pixel, wrapping: {k: index of the nearest, gap: how much further the
## second is (0 on the line between two cells)}.
static func _cell(pts: Array[Vector2], x: int, y: int) -> Dictionary:
	var a := INF
	var b := INF
	var k := 0
	for i in pts.size():
		var v := Vector2(x, y) - pts[i]
		v.x = fposmod(v.x + T / 2.0, T) - T / 2.0
		v.y = fposmod(v.y + T / 2.0, T) - T / 2.0
		var d := v.length()
		if d < a:
			b = a
			a = d
			k = i
		elif d < b:
			b = d
	return {"k": k, "gap": b - a}


## Cell middles: three `shared` ones along the edges, and `n` of the tile's `own` in the middle.
static func _cell_points(shared: RandomNumberGenerator, own: RandomNumberGenerator, n: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for p: Vector2 in [Vector2(1, 1), Vector2(T / 2.0, -1), Vector2(-1, T / 2.0)]:
		pts.append(p + Vector2(shared.randf_range(-3, 3), shared.randf_range(-3, 3)))
	var turn := own.randf() * TAU  # spread round the middle, so no two share a spot
	for i in n:
		var r := own.randf_range(5.5, 8.0)
		pts.append(Vector2(T / 2.0, T / 2.0) + Vector2.from_angle(turn + i * TAU / n) * r)
	return pts


## Natural stone: flat facets, with a crack between them here and there.
static func _stone(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color) -> void:
	var pts := _cell_points(shared, own, 3)
	var tone: Array[float] = []
	for i in pts.size():
		tone.append((shared if i < 3 else own).randf_range(-0.03, 0.03))
	var cracks := _grid(shared, own, 4)
	for y in T:
		for x in T:
			var c := _cell(pts, x, y)
			var px := _shade(base, tone[c.k])
			var gap: float = c.gap
			if _at(cracks, 4, x, y) > 0.52:
				if gap < 0.9:
					px = base.darkened(0.17)
				elif gap < 2.2:
					px = px.lightened(0.05)  # the worn edge of a facet
			img.set_pixel(x, y, px)


## The old road: rounded cobbles with dark joints and a little moss.
static func _cobbles(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	var base := Color(0.61, 0.59, 0.55)
	var pts := _cell_points(shared, own, 5)
	var tone: Array[float] = []
	for i in pts.size():
		tone.append((shared if i < 3 else own).randf_range(-0.05, 0.05))
	var moss := _grid(shared, own, 4)
	for y in T:
		for x in T:
			var c := _cell(pts, x, y)
			var px := _shade(base, tone[c.k])
			var gap: float = c.gap
			if gap < 1.4:
				px = MOSS if _at(moss, 4, x, y) > 0.6 else base.darkened(0.36)
			elif gap < 3.0:
				px = px.darkened(0.09)
			img.set_pixel(x, y, px)


## Pale stone with clean sky-blue veins.
## S28-3: long courses of dark blue stone with worn edges.
static func _deep_bricks(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, whole := false) -> void:
	_stone(img, shared, own, Color(0.36, 0.38, 0.47))
	for y in T:
		for x in T:
			var row := y / 8
			var joint := y % 8 == 0 or (x + row * 11) % 16 == 0
			if whole:
				joint = mini(mini(x, y), mini(T - 1 - x, T - 1 - y)) == 0
			if joint:
				img.set_pixel(x, y, Color(0.2, 0.21, 0.27))
			elif not whole and y % 8 == 1:
				img.set_pixel(x, y, img.get_pixel(x, y).lightened(0.12))


static func _skystone(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	_stone(img, shared, own, Color(0.66, 0.67, 0.68))
	var vein := _grid(shared, own, 4)
	for y in T:
		for x in T:
			var v := absf(_at(vein, 4, x, y) - 0.5)
			if v < 0.015:
				img.set_pixel(x, y, Color(0.78, 0.92, 1.0))
			elif v < 0.045:
				img.set_pixel(x, y, Color(0.47, 0.73, 0.95))


## S22-1: crystal: flat facets, each with its own tone, and bright edges where they meet.
static func _crystal(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color, edge: Color) -> void:
	var mid := Vector2(own.randf_range(11.0, 20.0), own.randf_range(11.0, 20.0))  # where the facets meet
	var rim: Array[Vector2] = [Vector2(0, 0), Vector2(shared.randf_range(11.0, 20.0), 0), Vector2(T, 0), Vector2(T, shared.randf_range(11.0, 20.0)), Vector2(T, T)]
	rim.append_array([Vector2(rim[1].x, T), Vector2(0, T), Vector2(0, rim[3].y)] as Array[Vector2])
	rim.remove_at(6)  # (six facets are enough)
	rim.remove_at(2)
	var tone: Array[float] = []
	for i in rim.size():
		tone.append([0.1, 0.03, -0.07, -0.1, -0.03, 0.06][i] + own.randf_range(-0.035, 0.035))  # (the light comes from the upper left)
	for y in T:
		for x in T:
			var p := Vector2(x + 0.5, y + 0.5) - mid
			for i in rim.size():
				var a := rim[i] - mid
				var b := rim[(i + 1) % rim.size()] - mid
				if a.cross(p) >= 0.0 and p.cross(b) >= 0.0:
					var near := minf(a.cross(p) / a.length(), p.cross(b) / b.length())
					var c := _shade(base, tone[i])
					img.set_pixel(x, y, c.lerp(edge, 0.75) if near < 0.5 else c.lerp(edge, 0.18) if near < 1.6 else c)
					break


## S27-1: what is drawn, in the colour of sandstone.
## S27-5: painted tiles, each colour on cream: a flower in the middle, and quarter rings at the corners that close with the tiles beside it.
static func _painted(img: Image, own: RandomNumberGenerator, which: int) -> void:
	var tones: Array[Color] = [Color(0.74, 0.27, 0.21), Color(0.87, 0.62, 0.2), Color(0.24, 0.52, 0.36), Color(0.15, 0.4, 0.64), Color(0.48, 0.32, 0.62), Color(0.62, 0.72, 0.74)]
	var tone := tones[which]
	var cream := Color(0.95, 0.91, 0.81)
	for y in T:
		for x in T:
			var p := Vector2(x - 15.5, y - 15.5)
			var far := p.length()
			var corner := Vector2(15.5 - absf(p.x), 15.5 - absf(p.y)).length()
			var petal := 7.4 + 3.4 * cos(p.angle() * 4.0)
			var c := cream
			if far < 2.4:
				c = Color(0.93, 0.74, 0.34) if which != 1 else Color(0.74, 0.27, 0.21)
			elif far < petal:
				c = tone if far < petal - 1.6 else tone.lightened(0.3)
			elif corner < 4.2 or corner > 6.2 and corner < 9.2:
				c = tone if corner > 2.0 else Color(0.93, 0.74, 0.34) if which != 1 else Color(0.74, 0.27, 0.21)
			if mini(mini(x, y), mini(T - 1 - x, T - 1 - y)) == 0:
				c = Color(0.76, 0.69, 0.56)
			img.set_pixel(x, y, c)
	_specks(img, own, 4, cream.darkened(0.06))


static func _sandy(img: Image, bright: float) -> void:
	for y in T:
		for x in T:
			var v := img.get_pixel(x, y).get_luminance() * bright
			img.set_pixel(x, y, Color(0.3 + v * 1.0, 0.18 + v * 0.97, 0.02 + v * 0.82))


## S25-1: ice: broad soft tones, with a few pale cracks that stay clear of the edge.
static func _ice(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color, crack: Color, step: float) -> void:
	_tones(img, shared, own, base, 3, step)
	for k in 3:
		var p := Vector2(own.randf_range(6.0, 26.0), own.randf_range(6.0, 26.0))
		var way := Vector2.from_angle(own.randf() * TAU)
		for i in 5 + own.randi() % 8:
			if p.x < 2.0 or p.y < 2.0 or p.x > T - 3.0 or p.y > T - 3.0:
				break
			img.set_pixel(int(p.x), int(p.y), base.lerp(crack, 0.75))
			way = way.rotated(own.randf_range(-0.5, 0.5))
			p += way


## S22-1: spirestone with a seam of crystal running through it.
static func _vein(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, bright: Color, rim: Color) -> void:
	_stone(img, shared, own, SPIRESTONE)
	var g := _grid(shared, own, 4)
	for y in T:
		for x in T:
			var v := absf(_at(g, 4, x, y) - 0.5)
			if v < 0.045:
				img.set_pixel(x, y, bright)
			elif v < 0.085:
				img.set_pixel(x, y, rim)


## S22-1: a framed stone with a star cut into it, that burns or does not.
static func _heartstone(img: Image, own: RandomNumberGenerator, star: Color, core: Color) -> void:
	for y in T:
		for x in T:
			var p := Vector2(absf(x - 15.5), absf(y - 15.5))
			var c := SPIRESTONE.darkened(0.12 + own.randf_range(-0.02, 0.02))
			if maxf(p.x, p.y) > 13.0:
				c = SPIRESTONE.lightened(0.12 if maxf(p.x, p.y) < 15.0 else 0.0)
			elif sqrt(p.x) + sqrt(p.y) < 3.45 or p.x + p.y < 6.5:  # (four points)
				c = core if p.length() < 3.6 else star
			elif sqrt(p.x) + sqrt(p.y) < 3.85:
				c = SPIRESTONE.darkened(0.4)
			img.set_pixel(x, y, c)


## S8-12: stone with lumps of ore in it, each with a lit facet and a dark edge. They keep off the tile's edges.
static func _ore(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, ore: Color, glint: Color) -> void:
	_stone(img, shared, own, STONE)
	var spots: Array[Vector2i] = [Vector2i(8, 8), Vector2i(22, 7), Vector2i(15, 16), Vector2i(7, 23), Vector2i(24, 22)]
	for spot in spots:
		var at := spot + Vector2i(own.randi_range(-2, 2), own.randi_range(-2, 2))
		var rx := own.randf_range(2.6, 4.2)
		var ry := own.randf_range(2.4, 3.8)
		for y in range(maxi(at.y - 5, 1), mini(at.y + 6, T - 1)):
			for x in range(maxi(at.x - 5, 1), mini(at.x + 6, T - 1)):
				var far := absf(x - at.x) / rx + absf(y - at.y) / ry  # (cut like a gem)
				if far <= 1.0:
					img.set_pixel(x, y, glint if x + y < at.x + at.y - 1 and far < 0.75 else ore)
				elif far <= 1.32:
					img.set_pixel(x, y, STONE.darkened(0.28))


## S5-4: old city stone: two courses of big, pale, worn blocks.
static func _city(img: Image, own: RandomNumberGenerator) -> void:
	for course in 2:
		var seam := 16 if course == 0 else 0
		var tones: Array[float] = [own.randf_range(-0.03, 0.03), own.randf_range(-0.03, 0.03)]
		for y in range(course * 16, course * 16 + 16):
			for x in T:
				var c := _shade(CITY, tones[0 if x < 16 else 1] if course == 0 else tones[0])
				var ly := y - course * 16
				var lx := posmod(x - seam, 16 if course == 0 else T)
				if ly == 15 or lx == 15 and course == 0 or lx == T - 1:
					c = CITY.darkened(0.3)
				elif ly == 0:
					c = c.lightened(0.12)
				elif ly == 14:
					c = c.darkened(0.1)
				img.set_pixel(x, y, c)
	_specks(img, own, 4, CITY.darkened(0.14))


## S5-4: carved stone: a sun in a square frame, cut into the old city's stone.
static func _carved(img: Image, own: RandomNumberGenerator) -> void:
	var tone := own.randf_range(-0.02, 0.02)
	for y in T:
		for x in T:
			var p := Vector2(x - 15.5, y - 15.5)
			var c := _shade(CITY.lightened(0.08), tone)
			var m := maxf(absf(p.x), absf(p.y))
			var d := p.length()
			var ray := absf(wrapf(p.angle(), -PI / 8.0, PI / 8.0)) * d < 1.1 and d > 6.5 and d < 11.0
			if m > 15.0 or (m > 12.0 and m < 13.1) or absf(d - 5.0) < 0.8 or ray:
				c = c.darkened(0.3)
			elif m > 14.0 or d < 4.2:
				c = c.lightened(0.1)
			img.set_pixel(x, y, c)
	_specks(img, own, 3, CITY.darkened(0.1))


## S5-3: sea stone: blue-grey slabs laid flat by the sea, a darker seam between each.
static func _sea_stone(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	var base := SEA_STONE
	var edge: Array[int] = [7, 15, 24, 32]  # the seams meet from tile to tile
	var wave := _grid(shared, own, 4)
	var tone: Array[float] = []
	for i in 4:
		tone.append(shared.randf_range(-0.035, 0.035))
	for y in T:
		for x in T:
			var yy := y + int((_at(wave, 4, x, y) - 0.5) * 5.0)
			var k := 0
			while k < 3 and yy >= edge[k]:
				k += 1
			var c := _shade(base, tone[k])
			if k < 3 and yy == edge[k] - 1:
				c = c.darkened(0.17)
			elif k > 0 and yy == edge[k - 1]:
				c = c.lightened(0.07)
			img.set_pixel(x, y, c)
	_specks(img, own, 3, base.lightened(0.16))


## S5-3: a few small shells, whole ones and bits.
static func _shells(img: Image, own: RandomNumberGenerator) -> void:
	var colors: Array[Color] = [Color(0.98, 0.95, 0.9), Color(0.95, 0.78, 0.7), Color(0.86, 0.72, 0.62)]
	for i in 4:
		var c := colors[own.randi_range(0, 2)]
		var at := Vector2i(own.randi_range(2, T - 7), own.randi_range(2, T - 6))
		for y in 3:  # a little fan
			for x in range(y, 5 - y):
				img.set_pixel(at.x + x, at.y + y, c.darkened(0.14) if x % 2 == 1 else c)
			img.set_pixel(at.x + 5 - y, at.y + y, Color(0.68, 0.6, 0.43))
	_specks(img, own, 5, Color(0.96, 0.92, 0.82))


static func _planks(img: Image, own: RandomNumberGenerator) -> void:
	for board in 4:
		var tone := own.randf_range(-0.025, 0.025)
		var seam := own.randi_range(6, T - 6)
		var streak := own.randi_range(2, 5)
		var from := own.randi_range(2, 14)
		var to := from + own.randi_range(6, 14)
		for y in 8:
			for x in T:
				var c := _shade(PLANK, tone)
				if y == 7:
					c = PLANK.darkened(0.36)  # the gap between boards
				elif x == seam and board % 2 == 1:
					c = PLANK.darkened(0.28)  # the end of a board
				elif y == 0:
					c = c.lightened(0.1)
				elif y == streak and x >= from and x < to:
					c = c.darkened(0.09)  # one line of grain
				img.set_pixel(x, board * 8 + y, c)


## Cut stone in even courses, each brick one tone, lit above and shadowed below.
static func _bricks(img: Image, own: RandomNumberGenerator) -> void:
	var base := Color(0.57, 0.55, 0.51)
	for course in 4:
		var tones: Array[float] = [own.randf_range(-0.04, 0.04), own.randf_range(-0.04, 0.04)]
		for y in 8:
			for x in T:
				var bx := posmod(x + (8 if course % 2 == 1 else 0), T)
				var c := _shade(base, tones[int(bx / 16.0)])
				if y == 7 or bx % 16 == 15:
					c = Color(0.39, 0.38, 0.35)
				elif y == 0 or bx % 16 == 0:
					c = c.lightened(0.1)
				elif y == 6 or bx % 16 == 14:
					c = c.darkened(0.08)
				img.set_pixel(x, course * 8 + y, c)
	for i in own.randi_range(1, 3):  # moss in a joint
		var x := own.randi_range(1, T - 7)
		var y := own.randi_range(0, 3) * 8 + 7
		for d in own.randi_range(3, 6):
			img.set_pixel(x + d, y, MOSS)


## Upright ribs of bark, the same in every variant so they run unbroken up a trunk; each variant has
## its own nicks, and now and then a knot.
static func _bark(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color, step: float, knots: bool) -> void:
	var tone: Array[int] = []
	while tone.size() < T:
		var level := shared.randi_range(0, 2)
		if not tone.is_empty() and level == tone[-1]:
			level = (level + 1) % 3
		for i in shared.randi_range(3, 5):
			tone.append(level)
	for y in T:
		for x in T:
			var c := _shade(base, (tone[x] - 1) * step)
			if tone[x] > tone[posmod(x - 1, T)]:
				c = c.lightened(0.07)  # the lit edge of a rib
			img.set_pixel(x, y, c)
	for i in 5:  # short nicks across a rib
		var x := own.randi_range(0, T - 4)
		var y := own.randi_range(1, T - 2)
		for d in 3:
			img.set_pixel(x + d, y, base.darkened(0.3))
	if knots and own.randf() < 0.5:
		var c0 := Vector2(own.randi_range(8, T - 9), own.randi_range(8, T - 9))
		for dy in range(-5, 6):
			for dx in range(-4, 5):
				var e := Vector2(dx / 4.0, dy / 5.0).length()
				if e <= 1.0:
					var ring := base.darkened(0.32) if e > 0.72 or e < 0.3 else base.lightened(0.08)
					img.set_pixel(int(c0.x) + dx, int(c0.y) + dy, ring)


static func _moss_patches(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	var g := _grid(shared, own, 4)
	for y in T:
		for x in T:
			var v := _at(g, 4, x, y)
			if v > 0.72:
				img.set_pixel(x, y, MOSS if v > 0.77 else MOSS.darkened(0.22))


## White birch bark with neat dark dashes.
static func _birch(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	_tones(img, shared, own, Color(0.87, 0.85, 0.79), 2, 0.035)
	for i in 6:
		var x := own.randi_range(0, T - 9)
		var y := own.randi_range(1, T - 3)
		var n := own.randi_range(4, 8)
		for d in n:
			img.set_pixel(x + d, y, Color(0.24, 0.23, 0.21))
			if d > 0 and d < n - 1 and i % 2 == 0:
				img.set_pixel(x + d, y + 1, Color(0.45, 0.43, 0.39))


## Pine bark: tall staggered plates with dark cracks between them.
static func _plates(img: Image, _shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	var base := Color(0.42, 0.3, 0.21)
	for column in 4:
		var start := (column * 11) % 16  # the same in every variant: cracks run on up the trunk
		for plate in 2:
			var tone := own.randf_range(-0.03, 0.03)
			for y in 16:
				for x in 8:
					var c := _shade(base, tone)
					if x == 7 or y == 15 and x > 1:
						c = base.darkened(0.32)
					elif x == 0:
						c = c.lightened(0.08)
					img.set_pixel(column * 8 + x, (plate * 16 + y + start) % T, c)


## Tree rings: bands of two tones of `wood`, `bark` round the edge.
static func _rings(img: Image, own: RandomNumberGenerator, wood: Color, bark: Color) -> void:
	var c0 := Vector2(T / 2.0 - 0.5, T / 2.0 - 0.5) + Vector2(own.randf_range(-1, 1), own.randf_range(-1, 1))
	for y in T:
		for x in T:
			var d := Vector2(x, y).distance_to(c0)
			var c := wood if int(d / 2.5) % 2 == 0 else wood.darkened(0.11)
			if d > T * 0.45:
				c = bark
			elif d > T * 0.41:
				c = wood.darkened(0.25)
			img.set_pixel(x, y, c)


## Leaves: dark gaps behind, then overlapping leaves in two tones, each with a lit edge.
static func _leaves(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator, base: Color) -> void:
	_tones(img, shared, own, base, 3, 0.05)
	var n := 34
	for i in n:
		# The first few sit on the edges and are the same in every variant.
		var rng := shared if i < 10 else own
		var p := Vector2i(rng.randi_range(5, T - 7), rng.randi_range(5, T - 7))
		if i < 10:
			p = Vector2i(rng.randi_range(-2, 1), rng.randi_range(0, T - 1))
			if i % 2 == 1:
				p = Vector2i(p.y, p.x)
		var c := base.lightened(0.12) if rng.randf() < 0.4 else base
		for dy in 4:
			for dx in 4:
				if (dx == 0 or dx == 3) and (dy == 0 or dy == 3):
					continue
				var q := Vector2i(posmod(p.x + dx, T), posmod(p.y + dy, T))
				var px := c
				if dy == 0 or dx == 0:
					px = c.lightened(0.12)
				elif dy == 3 or dx == 3:
					px = base.darkened(0.3)
				img.set_pixelv(q, px)


## Pine needles: neat slanting strokes over a dark ground.
static func _needles(img: Image, shared: RandomNumberGenerator, own: RandomNumberGenerator) -> void:
	var base := Color(0.17, 0.35, 0.25)
	_tones(img, shared, own, base.darkened(0.12), 2, 0.04)
	for i in 40:
		var rng := shared if i < 10 else own
		var p := Vector2i(rng.randi_range(3, T - 7), rng.randi_range(0, T - 7))
		if i < 10:
			p = Vector2i(rng.randi_range(-3, 0), rng.randi_range(0, T - 1))
			if i % 2 == 1:
				p = Vector2i(p.y, p.x)
		var c := base.lightened(0.16) if rng.randf() < 0.4 else base.lightened(0.05)
		for d in 5:
			img.set_pixel(posmod(p.x + int(d / 2.0), T), posmod(p.y + d, T), c if d < 4 else base.darkened(0.3))
