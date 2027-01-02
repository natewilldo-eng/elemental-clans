class_name ItemIcons
extends RefCounted
## Item pictures for the hotbar and inventory, drawn in code (no image assets, nothing to license).
##
## - Blocks are drawn as a small 3D box from their own block textures (BlockTextures, the same tiles
##   the world uses): the top lit brightest, the two sides shaded. Blocks smaller than a cell (the
##   lantern, the cat bed) are drawn at their own size.
## - Plants (wildflower, sapling) show their picture flat, as they look in the world.
## - Items that are not blocks (stick, catnip, clover, the elemental tools, the charms) have a small
##   drawing each.
##
## Pictures are cached: each is drawn once per run.
##   ItemIcons.icon_for("planks", registry)  -> Texture2D, or null for an unknown item

const SIZE := 48
## How bright each face of a block picture is.
const TOP_SHADE := 1.0
const LEFT_SHADE := 0.8
const RIGHT_SHADE := 0.62

static var _cache: Dictionary = {}


## The picture for `item`, or null if there is none (an unknown item).
static func icon_for(item: String, registry: ItemRegistry) -> Texture2D:
	if item == "" or registry == null or not registry.has_item(item):
		return null
	if not _cache.has(item):
		var img := image_for(item, registry)
		_cache[item] = ImageTexture.create_from_image(img) if img != null else null
	return _cache[item]


## The picture for `item` as a SIZE x SIZE image, or null if there is none.
static func image_for(item: String, registry: ItemRegistry) -> Image:
	var block := registry.block_id(item)
	if block > 0 and not Farming.is_crop(block):  # (seeds look like seeds, not like what comes up)
		if FestiveShapes.has(block):
			return _festive(block)
		var tiles := BlockLibrary.tiles_for(block)
		if block in BlockLibrary.PLANTS:
			return flat_tile(tiles[VoxelBlockyModel.SIDE_NEGATIVE_Z])
		if block >= BlockLibrary.PLANK_SLAB:  # S4-2 building blocks
			return _building_block(block, tiles)
		var size := Vector3.ONE
		if BlockLibrary.SMALL.has(block):
			size = (BlockLibrary.SMALL[block] as AABB).size
		return box_picture(tiles, size)
	match item:
		"stick":
			return _stick()
		"charcoal":
			return _charcoal()
		"coal":
			return _coal()
		"snowball":
			return _snowball()
		"iron_ingot":
			return _ingot()
		"moonsilver":
			return _ingot(Color(0.78, 0.88, 1.0))
		"sunstone":
			return _sunstone()
		"glow_thread":
			return _glow_thread()
		"baubles":
			return _baubles()
		"wood_pickaxe", "wood_axe", "wood_shovel", "stone_pickaxe", "stone_axe", "stone_shovel", "iron_pickaxe", "iron_axe", "iron_shovel", "skystone_pickaxe", "skystone_axe", "skystone_shovel", "moonsilver_pickaxe", "moonsilver_axe", "moonsilver_shovel", "sickle", "builders_hammer", "hoe":
			return _dig_tool(registry.dig_kind(item), HeldTool.head_color(item))
		"catnip":
			return _catnip()
		"watering_can":
			return _can()
		"bucket", "water_bucket":
			return _bucket(item == Bucket.FULL)
		"wheat_seeds":
			return _seeds(Color(0.86, 0.7, 0.36))
		"carrot_seeds":
			return _seeds(Color(0.72, 0.5, 0.32))
		"bean_seeds":
			return _seeds(Color(0.9, 0.86, 0.78))
		"wheat":
			return _wheat()
		"carrots":
			return _carrots()
		"beans":
			return _beans()
		"clover":
			return _clover()
		"cactus_fruit":
			return _cactus_fruit()
		"berries":
			return _berries()
		"pet_biscuit", "pet_brush", "play_ball":
			return _pet_thing(item)
		"rowboat":
			return _rowboat()
		"submarine":
			return _submarine()
		"sand_skiff":
			return _skiff()
		"sled":
			return _sled()
		"fishing_rod":
			return _rod()
		"brook_trout":
			return _fish(Color(0.62, 0.5, 0.3), Color(0.95, 0.72, 0.5), Color(0.85, 0.3, 0.25))
		"sea_bream":
			return _fish(Color(0.45, 0.6, 0.74), Color(0.9, 0.95, 0.98), Color(0.98, 0.78, 0.4))
		"moonfish":
			return _fish(Color(0.42, 0.4, 0.78), Color(0.93, 0.93, 1.0), Color(1.0, 0.96, 0.72))
		"breeze_fan":
			return _fan()
		"palm_fan":
			return _palm_fan()
		"hand_bell":
			return _hand_bell()
		"spyglass":
			return _spyglass()
		"storm_glass":
			return _storm_glass()
		"earth_staff":
			return _earth_staff()
		"grapple_hook":
			return _grapple_hook()
		"warm_coat":
			return _warm_coat()
		"diving_helmet":
			return _diving_helmet()
		"wind_sail":
			return _wind_sail()
		"light_blade", "wind_blade", "light_shield", "light_bow", "light_arrow", "crystal_armor":
			return _light_arms(item)
		"dawn_lens":
			return _lens()
		"travel_pack", "big_travel_pack":
			return _backpack(item == "big_travel_pack")
		"sprout_charm", "lamp_charm", "star_charm", "updraft_charm", "cloudbell_charm":
			return _charm(item)
	if PetCare.wear_slot(item) != "":
		return _pet_wear(item)
	if Meals.is_food(item):
		return _dish(Meals.look(item))
	if item == Tapes.BLANK or Tapes.is_tape(item):
		return _tape(Color(0.93, 0.92, 0.88) if item == Tapes.BLANK else Tapes.all()[item].color as Color)
	return _unknown()


## A block's picture: a box of `size` (in cells, at most 1) seen from above one corner, its faces
## textured with `tiles` (atlas rows by VoxelBlockyModel.SIDE_*).
static func box_picture(tiles: Array[int], size: Vector3) -> Image:
	var img := _blank()
	var w := 20.0 * size.x  # half the width of the top diamond
	var h := 11.0 * size.x  # half its height
	var v := 22.0 * size.y  # height of the sides
	var bottom := SIZE / 2.0 + (v + 2.0 * h) / 2.0
	var front := Vector2(SIZE / 2.0, bottom - v)  # front corner of the top face
	var left := front + Vector2(-w, -h)
	var right := front + Vector2(w, -h)
	var back := front + Vector2(0, -2.0 * h)
	var top := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_POSITIVE_Y], 0)
	var side_l := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_NEGATIVE_X], 0)
	var side_r := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_POSITIVE_Z], 0)
	_face(img, top, left, back - left, front - left, TOP_SHADE)
	_face(img, side_l, left, front - left, Vector2(0, v), LEFT_SHADE)
	_face(img, side_r, front, right - front, Vector2(0, v), RIGHT_SHADE)
	return img


## S6-8: a block made of several boxes (BlockLibrary.boxes), seen as box_picture does: from the front left, above.
static func boxes_picture(parts: Array[AABB], tiles: Array[int]) -> Image:
	var img := _blank()
	var a := Vector2(20, 11)    # one cell along x
	var b := Vector2(-20, 11)   # along z (towards you)
	var up := Vector2(0, -22)
	var origin := Vector2(SIZE / 2.0, SIZE / 2.0 - 11.0 + 11.0)
	var at := func(p: Vector3) -> Vector2: return origin + a * (p.x - 0.5) + b * (p.z - 0.5) + up * (p.y - 0.5)
	var order := parts.duplicate()
	order.sort_custom(func(p: AABB, q: AABB) -> bool:
		var pc := p.get_center()
		var qc := q.get_center()
		return pc.x + pc.z + pc.y * 1.5 < qc.x + qc.z + qc.y * 1.5)
	var top := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_POSITIVE_Y], 0)
	var left := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_POSITIVE_Z], 0)
	var right := BlockTextures.make_tile(tiles[VoxelBlockyModel.SIDE_POSITIVE_X], 0)
	for box: AABB in order:
		var s := box.size
		var o := box.position
		_face(img, _crop(top, o.x, o.z, s.x, s.z), at.call(o + Vector3(0, s.y, 0)), a * s.x, b * s.z, TOP_SHADE)
		_face(img, _crop(left, o.x, 1.0 - o.y - s.y, s.x, s.y), at.call(o + Vector3(0, s.y, s.z)), a * s.x, -up * s.y, LEFT_SHADE)
		_face(img, _crop(right, o.z, 1.0 - o.y - s.y, s.z, s.y), at.call(o + s), -b * s.z, -up * s.y, RIGHT_SHADE)
	return img


## S6-10: a Christmas block, or its boxes, in their own colours, fitted to the picture.
static func _festive(block: int) -> Image:
	if block == FestiveShapes.STAR:
		var star := _blank()
		var points := PackedVector2Array()
		for i in 10:
			points.append(Vector2(24, 25) + Vector2.UP.rotated(TAU * i / 10.0) * (20.0 if i % 2 == 0 else 8.5))
		for i in range(0, 10, 2):  # (each point with the middle: _poly wants simple shapes)
			_poly(star, PackedVector2Array([points[i], points[(i + 1) % 10], Vector2(24, 25), points[(i + 9) % 10]]), FestiveShapes.GOLD)
		return star
	var shown := FestiveShapes.TREE + 7 if FestiveShapes.is_tree(block) else (block + 3 if FestiveShapes.hangs(block) else block)
	if FestiveShapes.hangs(block):  # flat, from the front
		var flat := _blank()
		for p: Array in FestiveShapes.parts(shown):
			var b: AABB = p[0]
			var from := Vector2i(3 + roundi(b.position.x * 42.0), 3 + roundi((1.0 - b.end.y) * 42.0))
			var size := Vector2i(maxi(roundi(b.size.x * 42.0), 1), maxi(roundi(b.size.y * 42.0), 1))
			flat.fill_rect(Rect2i(from, size), p[1])
		return flat
	var img := _blank()
	var k := 0.42 if FestiveShapes.is_tree(block) else (0.62 if block == FestiveShapes.SNOWMAN else 0.55 if FestiveShapes.is_flag(block) else 1.0)
	var a := Vector2(20, 11) * k
	var b := Vector2(-20, 11) * k
	var up := Vector2(0, -22) * k
	var floor_at := Vector2(SIZE / 2.0, SIZE - 11.0 * k - 5.0)
	var order := FestiveShapes.parts(shown)
	order.sort_custom(func(p: Array, q: Array) -> bool:
		var pc: Vector3 = (p[0] as AABB).get_center()
		var qc: Vector3 = (q[0] as AABB).get_center()
		return pc.x + pc.z + pc.y * 1.5 < qc.x + qc.z + qc.y * 1.5)
	for p: Array in order:
		var tile := Image.create(BlockTextures.TILE, BlockTextures.TILE, false, Image.FORMAT_RGBA8)
		tile.fill(p[1])
		var s: Vector3 = (p[0] as AABB).size
		var o: Vector3 = (p[0] as AABB).position
		var at := func(q: Vector3) -> Vector2: return floor_at + a * (q.x - 0.5) + b * (q.z - 0.5) + up * q.y
		_face(img, tile, at.call(o + Vector3(0, s.y, 0)), a * s.x, b * s.z, TOP_SHADE)
		_face(img, tile, at.call(o + Vector3(0, s.y, s.z)), a * s.x, -up * s.y, LEFT_SHADE)
		_face(img, tile, at.call(o + s), -b * s.z, -up * s.y, RIGHT_SHADE)
	return img


static func _baubles() -> Image:
	var img := _blank()
	for ball: Array in [[Vector2(15, 29), FestiveShapes.RED], [Vector2(33, 31), FestiveShapes.BLUE], [Vector2(24, 18), FestiveShapes.GOLD]]:
		_disc(img, ball[0], 9.0, (ball[1] as Color).darkened(0.25))
		_disc(img, ball[0], 7.8, ball[1])
		_disc(img, ball[0] + Vector2(-2.5, -2.5), 2.0, (ball[1] as Color).lightened(0.6))
		_disc(img, ball[0] + Vector2(0, -9.5), 1.8, Color(0.75, 0.72, 0.6))
	return img


## The part of `tile` from (x, y), w by h (all 0 to 1), stretched back to a whole tile.
static func _crop(tile: Image, x: float, y: float, w: float, h: float) -> Image:
	var n := BlockTextures.TILE
	var from := Vector2i(clampi(int(x * n), 0, n - 1), clampi(int(y * n), 0, n - 1))
	var out := tile.get_region(Rect2i(from, Vector2i(clampi(roundi(w * n), 1, n - from.x), clampi(roundi(h * n), 1, n - from.y))))
	out.resize(n, n, Image.INTERPOLATE_NEAREST)
	return out


## Atlas row `tile` as a flat picture, scaled up to SIZE.
static func flat_tile(tile: int) -> Image:
	var img := BlockTextures.make_tile(tile, 0)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
	return img


## Paints `tile` onto the parallelogram origin + a*u + b*v (u, v in 0..1), darkened by `shade`.
static func _face(img: Image, tile: Image, origin: Vector2, a: Vector2, b: Vector2, shade: float) -> void:
	var det := a.x * b.y - a.y * b.x
	if absf(det) < 0.001:
		return
	var t := BlockTextures.TILE
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5) - origin
			var u := (p.x * b.y - p.y * b.x) / det
			var v := (a.x * p.y - a.y * p.x) / det
			if u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
				continue
			var c := tile.get_pixel(mini(int(u * t), t - 1), mini(int(v * t), t - 1))
			if c.a <= 0.0:
				continue
			img.set_pixel(x, y, Color(c.r * shade, c.g * shade, c.b * shade, c.a))


# --- Drawn items ------------------------------------------------------------------------------

## S4-2: pictures for slabs, stairs, ladders, torches, fences, gates and doors.
static func _building_block(block: int, tiles: Array[int]) -> Image:
	if BlockLibrary.SLABS.has(block):
		return box_picture(tiles, Vector3(1, 0.5, 1))
	if BlockLibrary.STAIRS.has(BlockLibrary.run_start(block)):
		var img := box_picture(tiles, Vector3(1, 0.5, 1))
		var step := box_picture(tiles, Vector3(0.5, 1, 0.5))  # the higher half, at the back
		for y in SIZE:
			for x in SIZE:
				var c := step.get_pixel(x, y)
				var to := Vector2i(x + 5, y - 13)
				if c.a > 0.0 and to.x < SIZE and to.y >= 0:
					img.set_pixelv(to, c)
		return img
	match BlockLibrary.run_start(block):
		BlockLibrary.CHAIR, BlockLibrary.ARMCHAIR, BlockLibrary.TABLE, BlockLibrary.TOADSTOOL, BlockLibrary.SHROOM_TABLE, BlockLibrary.SKYSTONE_LAMP, BlockLibrary.SIGN, BlockLibrary.WAYSTONE, BlockLibrary.PET_POST, BlockLibrary.WIND_CHIMES, BlockLibrary.WEATHER_VANE, BlockLibrary.WIND_TOWER, BlockLibrary.BEACON_LAMP, BlockLibrary.WINCH, BlockLibrary.SAND_COLUMN, BlockLibrary.FOUNTAIN:
			return boxes_picture(BlockLibrary.boxes(BlockLibrary.run_start(block) + (3 if BlockLibrary.RUNS.has(BlockLibrary.run_start(block)) else 0)), tiles)
		BlockLibrary.HARBOUR_BELL:
			return _harbour_bell()
		BlockLibrary.AQUARIUM:
			return _aquarium()
		BlockLibrary.TAPE_PLAYER:
			return _tape_player()
		BlockLibrary.BOOKSHELF:
			return flat_tile(BlockTextures.Tile.BOOKS)
		BlockLibrary.PET_BED:
			return box_picture(tiles, Vector3(1, 0.3, 1))
		BlockLibrary.RUG_RED, BlockLibrary.RUG_VIOLET, BlockLibrary.RUG_GREEN:
			return box_picture(tiles, Vector3(1, 0.06, 1))
		BlockLibrary.PET_BOWL, BlockLibrary.PET_BOWL_FULL:
			return box_picture(tiles, Vector3(0.9, 0.4, 0.9))
		BlockLibrary.CHEST:
			return box_picture(tiles, Vector3(0.9, 0.85, 0.9))
		TerrainGenerator.DRIFTWOOD, TerrainGenerator.FALLEN_LOG:
			return box_picture(tiles, Vector3(1, 0.7, 1))
		TerrainGenerator.SEA_GLASS:
			return box_picture(tiles, Vector3(0.6, 0.35, 0.6))
		BlockLibrary.LADDER, BlockLibrary.TORCH, TerrainGenerator.VINES, TerrainGenerator.FLOWERING_VINES:
			return flat_tile(tiles[VoxelBlockyModel.SIDE_NEGATIVE_Z])
		BlockLibrary.DOOR:
			var door := _blank()
			for half in 2:
				var t := BlockTextures.make_tile(BlockTextures.Tile.DOOR_TOP if half == 0 else BlockTextures.Tile.DOOR_BOTTOM, 0)
				t.resize(22, 22, Image.INTERPOLATE_NEAREST)
				door.blit_rect(t, Rect2i(0, 0, 22, 22), Vector2i(13, 2 + half * 22))
			return door
		BlockLibrary.FENCE, BlockLibrary.GATE:
			return _fence(BlockLibrary.run_start(block) == BlockLibrary.GATE)
	return box_picture(tiles, Vector3.ONE)


## S7-6: a tape player from the front.
static func _tape_player() -> Image:
	var img := _blank()
	for l: Array in [[Vector2(11, 20), Vector2(11, 10)], [Vector2(11, 10), Vector2(37, 10)], [Vector2(37, 10), Vector2(37, 20)]]:
		_line(img, l[0], l[1], 1.8, Color(0.27, 0.24, 0.25))
	var front := BlockTextures.make_tile(BlockTextures.Tile.TAPE_FRONT, 0).get_region(Rect2i(2, 16, 28, 16))
	front.resize(42, 24, Image.INTERPOLATE_NEAREST)
	img.blit_rect(front, Rect2i(0, 0, 42, 24), Vector2i(3, 17))
	return img


## S7-6: a cassette with a label in `color`.
static func _tape(color: Color) -> Image:
	var img := _blank()
	var rect := func(a: Vector2, b: Vector2, c: Color) -> void:
		_poly(img, PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), c)
	rect.call(Vector2(4, 10), Vector2(44, 39), Color(0.12, 0.12, 0.14))
	rect.call(Vector2(5.5, 11.5), Vector2(42.5, 37.5), Color(0.33, 0.33, 0.37))
	rect.call(Vector2(8, 14), Vector2(40, 31), color)
	rect.call(Vector2(8, 14), Vector2(40, 17.5), color.lerp(Color.WHITE, 0.55))
	rect.call(Vector2(12, 20), Vector2(36, 28.5), Color(0.12, 0.12, 0.14))
	for x: float in [17.5, 30.5]:
		_disc(img, Vector2(x, 24.2), 3.4, Color(0.95, 0.94, 0.9))
		_disc(img, Vector2(x, 24.2), 1.4, Color(0.12, 0.12, 0.14))
	_poly(img, PackedVector2Array([Vector2(14, 33), Vector2(34, 33), Vector2(36.5, 37.5), Vector2(11.5, 37.5)]), Color(0.2, 0.2, 0.23))
	return img


static func _fence(gate: bool) -> Image:
	var img := _blank()
	var wood := Color(0.62, 0.46, 0.27)
	var dark := Color(0.4, 0.28, 0.15)
	for x in ([8.0, 40.0] if gate else [8.0, 24.0, 40.0]):
		_line(img, Vector2(x, 8), Vector2(x, 42), 3.2, dark)
		_line(img, Vector2(x, 8), Vector2(x, 42), 2.2, wood)
	for y in ([16.0, 26.0, 36.0] if gate else [16.0, 30.0]):
		_line(img, Vector2(6, y), Vector2(42, y), 2.4, dark)
		_line(img, Vector2(6, y), Vector2(42, y), 1.5, wood)
	if gate:
		_line(img, Vector2(9, 36), Vector2(39, 16), 1.6, wood)  # the brace
	return img


## S4-3: a pickaxe, axe or shovel on a wooden handle, with its head in the colour `head`.
static func _dig_tool(kind: String, head: Color) -> Image:
	var img := _blank()
	var edge := head.darkened(0.35)
	_line(img, Vector2(12, 40), Vector2(34, 14), 2.6, Color(0.3, 0.19, 0.1))  # the handle
	_line(img, Vector2(12, 40), Vector2(34, 14), 1.6, Color(0.55, 0.38, 0.2))
	match kind:
		"pick":
			_line(img, Vector2(18, 8), Vector2(42, 22), 3.6, edge)
			_line(img, Vector2(18, 8), Vector2(42, 22), 2.4, head)
		"axe":
			# A blade flaring out to one side of the handle's top, and a short back on the other.
			var t := Vector2(34, 14)
			var d := (t - Vector2(12, 40)).normalized()  # up the handle
			var n := Vector2(-d.y, d.x) * -1.0  # out to the blade side
			var blade := PackedVector2Array([t - d * 9.0, t - d * 1.0, t + d * 4.0 + n * 12.0, t - d * 5.5 + n * 14.0, t - d * 15.0 + n * 12.0])
			_poly(img, blade, edge)
			_poly(img, PackedVector2Array([t - d * 8.0 + n * 1.2, t - d * 2.0 + n * 1.2, t + d * 2.6 + n * 10.8, t - d * 5.5 + n * 12.6, t - d * 13.6 + n * 10.8]), head)
			_line(img, t + d * 3.4 + n * 11.8, t - d * 5.5 + n * 13.6, 0.7, head.lightened(0.4))  # the sharp edge
			_line(img, t - d * 5.5 + n * 13.6, t - d * 14.4 + n * 11.8, 0.7, head.lightened(0.4))
			_poly(img, PackedVector2Array([t - d * 7.0, t - d * 2.0, t - d * 3.0 - n * 4.0, t - d * 6.0 - n * 4.0]), edge)  # the back
			_line(img, t + d * 1.5, t - d * 9.0, 1.6, Color(0.3, 0.19, 0.1))  # the handle through the head
		"sickle":
			for wide: Array in [[3.0, edge], [1.7, head]]:
				for k in 8:
					var a := -0.2 - k * 0.36
					var b := a - 0.36
					_line(img, Vector2(25, 16) + Vector2(cos(a), sin(a)) * 11.0, Vector2(25, 16) + Vector2(cos(b), sin(b)) * 11.0, float(wide[0]) - k * 0.18, wide[1])
		"hoe":
			_line(img, Vector2(34, 14), Vector2(22, 6), 2.6, edge)
			_poly(img, PackedVector2Array([Vector2(25, 5), Vector2(20, 1), Vector2(5, 19), Vector2(10, 23.5)]), edge)
			_poly(img, PackedVector2Array([Vector2(23, 5.2), Vector2(20.2, 3), Vector2(7, 18.8), Vector2(10, 21.4)]), head)
			_line(img, Vector2(6.6, 19.2), Vector2(9.8, 22), 0.8, head.lightened(0.4))
		"hammer":
			_line(img, Vector2(26, 7), Vector2(42, 20), 6.0, edge)
			_line(img, Vector2(26, 7), Vector2(42, 20), 4.8, head)
			_line(img, Vector2(31, 11), Vector2(37, 16), 4.8, Color(0.62, 0.44, 0.25))
		_:
			_line(img, Vector2(32, 16), Vector2(40, 8), 5.0, edge)  # the spade
			_line(img, Vector2(32, 16), Vector2(40, 8), 3.6, head)
	return img


## S9-4: a little heap of seeds.
static func _seeds(c: Color) -> Image:
	var img := _blank()
	for p: Vector2 in [Vector2(14, 34), Vector2(24, 36), Vector2(34, 34), Vector2(19, 27), Vector2(29, 27), Vector2(24, 19)]:
		_oval(img, p, 5.6, 4.4, c.darkened(0.45))
		_oval(img, p + Vector2(-0.3, -0.4), 4.5, 3.4, c)
		_oval(img, p + Vector2(-1.4, -1.4), 1.5, 1.0, c.lightened(0.5))
	return img


static func _wheat() -> Image:
	var img := _blank()
	var gold := Color(0.93, 0.74, 0.32)
	for lean: float in [-10.0, 10.0, 0.0]:
		var top := Vector2(24 + lean, 8 + absf(lean) * 0.3)
		_line(img, Vector2(24 + lean * 0.1, 43), top, 1.2, gold.darkened(0.3))
		for i in 5:
			var at := top + (Vector2(24, 43) - top) * (i * 0.1)
			for side: float in [-2.4, 2.4]:
				_disc(img, at + Vector2(side, 0), 2.7, gold.darkened(0.35))
				_disc(img, at + Vector2(side, -0.4), 2.0, gold.lightened(0.1))
	_line(img, Vector2(19, 34), Vector2(29, 34), 1.8, Color(0.6, 0.3, 0.2))
	return img


## S27-5: one whole, and one cut open.
static func _cactus_fruit() -> Image:
	var img := _blank()
	for i in 10:
		_disc(img, Vector2(17, 15 + i * 1.6), 8.6 + sin(i * 0.34) * 1.8, Color(0.62, 0.14, 0.28))
	for i in 10:
		_disc(img, Vector2(17, 15 + i * 1.6), 7.6 + sin(i * 0.34) * 1.8, Color(0.9, 0.3, 0.46))
	for d: Vector2 in [Vector2(-5, -6), Vector2(0, -8), Vector2(5, -6)]:
		_line(img, Vector2(17, 9), Vector2(17, 9) + d, 1.5, Color(0.42, 0.66, 0.34))
	for at: Vector2 in [Vector2(12, 17), Vector2(20, 14), Vector2(15, 25), Vector2(22, 23)]:
		_disc(img, at, 0.9, Color(1.0, 0.86, 0.6))
	_disc(img, Vector2(31, 33), 11.0, Color(0.62, 0.14, 0.28))
	_disc(img, Vector2(31, 33), 9.8, Color(0.98, 0.7, 0.66))
	_disc(img, Vector2(31, 33), 7.4, Color(0.96, 0.38, 0.5))
	for i in 9:
		_disc(img, Vector2(31, 33) + Vector2.from_angle(i * 2.4) * (1.2 + 0.55 * i), 0.9, Color(0.25, 0.1, 0.14))
	return img


static func _carrots() -> Image:
	var img := _blank()
	for c: Array in [[Vector2(15, 17), Vector2(23, 43)], [Vector2(33, 16), Vector2(25, 43)]]:
		var top: Vector2 = c[0]
		for d: Vector2 in [Vector2(-5, -10), Vector2(0, -13), Vector2(5, -10)]:
			_line(img, top, top + d, 1.7, Color(0.33, 0.6, 0.26))
		for i in 24:
			_disc(img, top.lerp(c[1], i / 23.0), 5.8 * (1.0 - i / 25.0) + 0.9, Color(0.68, 0.3, 0.08))
		for i in 24:
			_disc(img, top.lerp(c[1], i / 23.0), 4.9 * (1.0 - i / 25.0) + 0.3, Color(0.96, 0.54, 0.17))
		for i in 3:
			var at := top.lerp(c[1], 0.12 + i * 0.22)
			_line(img, at + Vector2(-3 + i, 0), at + Vector2(0, 0.6), 0.6, Color(0.76, 0.36, 0.1))
	return img


static func _beans() -> Image:
	var img := _blank()
	var green := Color(0.52, 0.74, 0.32)
	for k in 3:
		var from := Vector2(9 + k * 7, 13 + k * 3)
		for wide: Array in [[3.9, green.darkened(0.4)], [2.9, green]]:
			for i in 26:
				var t := i / 25.0
				_disc(img, from + Vector2(t * 21.0, t * 19.0 + sin(t * PI) * 5.0), wide[0] as float * (0.55 + 0.45 * sin(t * PI)), wide[1])
		for t: float in [0.25, 0.5, 0.75]:
			_disc(img, from + Vector2(t * 21.0, t * 19.0 + sin(t * PI) * 5.0) + Vector2(-0.5, -0.6), 1.5, green.lightened(0.3))
	return img


static func _can() -> Image:
	var img := _blank()
	var wood := Color(0.78, 0.6, 0.38)
	var iron := Color(0.42, 0.43, 0.47)
	_line(img, Vector2(18, 30), Vector2(6, 16), 2.4, wood.darkened(0.45))
	_line(img, Vector2(18, 30), Vector2(6, 16), 1.4, wood.darkened(0.12))
	_line(img, Vector2(2, 18), Vector2(9, 12), 2.0, iron)
	for wide: Array in [[1.9, wood.darkened(0.5)], [1.0, wood.darkened(0.15)]]:
		for i in 9:
			var a := PI + i * PI / 9.0
			var b := a + PI / 9.0
			_line(img, Vector2(29, 20) + Vector2(cos(a) * 10.0, sin(a) * 13.0), Vector2(29, 20) + Vector2(cos(b) * 10.0, sin(b) * 13.0), wide[0], wide[1])
	_poly(img, PackedVector2Array([Vector2(15, 19), Vector2(43, 19), Vector2(41, 42), Vector2(17, 42)]), wood.darkened(0.5))
	_poly(img, PackedVector2Array([Vector2(16.5, 20), Vector2(41.5, 20), Vector2(39.6, 40.6), Vector2(18.4, 40.6)]), wood)
	for x: float in [23.0, 29.0, 35.0]:
		_line(img, Vector2(x, 20), Vector2(x, 40), 0.5, wood.darkened(0.25))
	_line(img, Vector2(16.5, 25), Vector2(41.5, 25), 1.3, iron)
	_line(img, Vector2(18, 36), Vector2(40, 36), 1.3, iron)
	return img


static func _bucket(full: bool) -> Image:
	var img := _blank()
	var wood := Color(0.78, 0.6, 0.38)
	var iron := Color(0.42, 0.43, 0.47)
	for wide: Array in [[1.9, iron.darkened(0.5)], [1.0, iron.lightened(0.2)]]:
		for i in 9:
			var a := PI + i * PI / 9.0
			var b := a + PI / 9.0
			_line(img, Vector2(24, 18) + Vector2(cos(a) * 14.0, sin(a) * 13.0), Vector2(24, 18) + Vector2(cos(b) * 14.0, sin(b) * 13.0), wide[0], wide[1])
	_poly(img, PackedVector2Array([Vector2(8, 16), Vector2(40, 16), Vector2(35.5, 43), Vector2(12.5, 43)]), wood.darkened(0.5))
	_poly(img, PackedVector2Array([Vector2(9.6, 17.4), Vector2(38.4, 17.4), Vector2(34.3, 41.6), Vector2(13.7, 41.6)]), wood)
	_poly(img, PackedVector2Array([Vector2(10.6, 18.2), Vector2(37.4, 18.2), Vector2(36.6, 22.4), Vector2(11.4, 22.4)]), Color(0.36, 0.64, 0.9) if full else wood.darkened(0.6))
	if full:
		_line(img, Vector2(14, 19.6), Vector2(23, 19.6), 0.8, Color(0.8, 0.92, 1.0))
	for x: float in [18.5, 24.0, 29.5]:
		_line(img, Vector2(x, 23), Vector2(24 + (x - 24) * 0.85, 41), 0.5, wood.darkened(0.25))
	_line(img, Vector2(11.6, 27), Vector2(36.4, 27), 1.3, iron)
	_line(img, Vector2(13.4, 37), Vector2(34.6, 37), 1.3, iron)
	return img


static func _charcoal() -> Image:
	var img := _blank()
	_disc(img, Vector2(20, 28), 11.0, Color(0.12, 0.11, 0.11))
	_disc(img, Vector2(30, 22), 9.0, Color(0.17, 0.16, 0.15))
	_disc(img, Vector2(27, 31), 6.0, Color(0.22, 0.2, 0.19))
	_disc(img, Vector2(17, 24), 2.0, Color(0.36, 0.32, 0.3))  # a glint
	return img


## S8-12: a cut lump of coal, with lit facets.
static func _coal() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(9, 27), Vector2(16, 13), Vector2(29, 9), Vector2(40, 20), Vector2(37, 34), Vector2(22, 40)]), Color(0.07, 0.07, 0.09))
	_poly(img, PackedVector2Array([Vector2(11, 27), Vector2(17, 15), Vector2(24, 25), Vector2(22, 37)]), Color(0.17, 0.18, 0.21))
	_poly(img, PackedVector2Array([Vector2(18, 14), Vector2(29, 11), Vector2(37, 20), Vector2(25, 24)]), Color(0.36, 0.38, 0.44))
	_poly(img, PackedVector2Array([Vector2(26, 26), Vector2(38, 22), Vector2(35, 33), Vector2(24, 37)]), Color(0.12, 0.12, 0.15))
	return img


## S18-2.
static func _snowball() -> Image:
	var img := _blank()
	for ring: Array in [[15.0, Vector2(24, 26), Color(0.62, 0.7, 0.82)], [13.6, Vector2(23.4, 25), Color(0.84, 0.89, 0.95)], [10.0, Vector2(21.5, 22.5), Color(0.96, 0.98, 1.0)]]:
		var points := PackedVector2Array()
		for k in 20:
			points.append(ring[1] + Vector2.from_angle(TAU * k / 20.0) * float(ring[0]) * (1.0 + 0.04 * sin(k * 2.3)))
		_poly(img, points, ring[2])
	return img


## S8-12: a bar of iron.
## S28-2.
static func _sunstone() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(24, 6), Vector2(38, 17), Vector2(35, 34), Vector2(24, 42), Vector2(12, 33), Vector2(10, 17)]), Color(0.55, 0.26, 0.08))
	_poly(img, PackedVector2Array([Vector2(24, 9), Vector2(35.5, 18), Vector2(24, 23), Vector2(12.5, 18)]), Color(1.0, 0.88, 0.5))
	_poly(img, PackedVector2Array([Vector2(12, 20), Vector2(23, 25), Vector2(23.5, 39), Vector2(14, 32)]), Color(1.0, 0.68, 0.24))
	_poly(img, PackedVector2Array([Vector2(36, 20), Vector2(25, 25), Vector2(24.5, 39), Vector2(33, 33)]), Color(0.88, 0.48, 0.14))
	return img


static func _glow_thread() -> Image:
	var img := _blank()
	_line(img, Vector2(24, 6), Vector2(24, 42), 2.6, Color(0.45, 0.31, 0.17))
	_poly(img, PackedVector2Array([Vector2(13, 17), Vector2(35, 13), Vector2(36, 32), Vector2(14, 35)]), Color(0.2, 0.42, 0.62))
	for k in 6:
		_line(img, Vector2(14, 18.5 + k * 3), Vector2(35, 15 + k * 3), 0.9, Color(0.62, 0.9, 1.0))
	_line(img, Vector2(35, 30), Vector2(43, 41), 0.9, Color(0.75, 0.95, 1.0))
	return img


static func _ingot(tint := Color.WHITE) -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(4, 31), Vector2(12, 17), Vector2(37, 13), Vector2(44, 26), Vector2(36, 34), Vector2(9, 38)]), Color(0.27, 0.29, 0.33) * tint)
	_poly(img, PackedVector2Array([Vector2(13, 18.5), Vector2(36, 14.5), Vector2(38.5, 21), Vector2(12, 25.5)]), Color(0.9, 0.92, 0.95) * tint)
	_poly(img, PackedVector2Array([Vector2(11.5, 27), Vector2(38, 22.5), Vector2(35.5, 32.5), Vector2(10, 36.5)]), Color(0.68, 0.71, 0.76) * tint)
	_poly(img, PackedVector2Array([Vector2(39.5, 22), Vector2(42.5, 26), Vector2(37, 31.5)]), Color(0.5, 0.53, 0.58) * tint)
	return img


static func _stick() -> Image:
	var img := _blank()
	_line(img, Vector2(11, 39), Vector2(37, 9), 3.2, Color(0.3, 0.19, 0.1))
	_line(img, Vector2(11, 39), Vector2(37, 9), 2.0, Color(0.58, 0.4, 0.22))
	_line(img, Vector2(25, 23), Vector2(31, 25), 1.6, Color(0.5, 0.34, 0.18))  # a little side twig
	return img


static func _catnip() -> Image:
	var img := _blank()
	var stem := Color(0.3, 0.5, 0.22)
	_line(img, Vector2(24, 44), Vector2(24, 10), 1.4, stem)
	var leaf := Color(0.46, 0.72, 0.36)
	for i in 4:
		var y := 38.0 - i * 7.0
		var side := -1.0 if i % 2 == 0 else 1.0
		_line(img, Vector2(24, y), Vector2(24 + side * 9.0, y - 4.0), 3.0, leaf)
	for p: Vector2 in [Vector2(24, 9), Vector2(21, 12), Vector2(27, 12)]:
		_disc(img, p, 2.4, Color(0.78, 0.66, 0.92))  # small lavender flowers
	return img


## S7-5: something to eat (Meals.look): in a cup, in a bowl, on a plate, or a loaf.
static func _dish(look: Dictionary) -> Image:
	var img := _blank()
	var c: Color = look.color
	var clay := Color(0.74, 0.5, 0.36)
	var at := Vector2(24, 22)
	var wide := 15.0
	match str(look.in):
		"loaf":
			for x in range(13, 36, 2):
				_disc(img, Vector2(x, 28), 10.0, c.darkened(0.35))
			for x in range(13, 36, 2):
				_disc(img, Vector2(x, 27), 8.8, c)
			for x in [15.0, 24.0, 33.0]:
				_line(img, Vector2(x - 3, 27), Vector2(x + 3, 20), 1.5, c.lightened(0.4))
			return img
		"plate":
			_oval(img, Vector2(24, 32), 20.0, 8.0, Color(0.62, 0.7, 0.78))
			_oval(img, Vector2(24, 30.5), 19.0, 7.0, Color(0.88, 0.92, 0.95))
			_oval(img, Vector2(24, 28), 14.5, 7.5, c.darkened(0.3))
			at = Vector2(24, 24)
			wide = 14.0
		"cup":
			_disc(img, Vector2(37, 28), 6.5, clay.darkened(0.25))
			_disc(img, Vector2(37, 28), 3.6, Color(0, 0, 0, 0))
			_poly(img, PackedVector2Array([Vector2(12, 20), Vector2(36, 20), Vector2(33, 40), Vector2(15, 40)]), clay)
			_line(img, Vector2(20, 12), Vector2(22, 5), 1.0, Color(1, 1, 1, 0.7))
			_line(img, Vector2(28, 12), Vector2(26, 5), 1.0, Color(1, 1, 1, 0.7))
			at = Vector2(24, 20)
			wide = 12.0
		_:
			_poly(img, PackedVector2Array([Vector2(6, 22), Vector2(42, 22), Vector2(37, 34), Vector2(30, 40), Vector2(18, 40), Vector2(11, 34)]), clay)
			_line(img, Vector2(17, 40), Vector2(31, 40), 1.5, clay.darkened(0.3))
			at = Vector2(24, 22)
			wide = 18.0
	_oval(img, at, wide, wide * 0.42, clay.darkened(0.2) if look.in != "plate" else c.darkened(0.2))
	_oval(img, at, wide - 2.0, wide * 0.42 - 1.4, c)
	if look.bits is Color:
		for b: Vector2 in [Vector2(-0.45, -0.1), Vector2(0.05, 0.16), Vector2(0.48, -0.04), Vector2(0.02, -0.2)]:
			_disc(img, at + b * wide, 2.7, (look.bits as Color).darkened(0.15))
			_disc(img, at + b * wide - Vector2(0.4, 0.5), 1.9, look.bits)
	return img


static func _oval(img: Image, at: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 28:
		points.append(at + Vector2(cos(TAU * i / 28.0) * rx, sin(TAU * i / 28.0) * ry))
	_poly(img, points, color)


## A sprig of three-leaf clover with a pink-white flower head.
static func _berries() -> Image:
	var img := _blank()
	for b: Vector2 in [Vector2(17, 29), Vector2(31, 28), Vector2(24, 36)]:
		_line(img, b, Vector2(26, 11), 1.1, Color(0.3, 0.5, 0.22))
	for b: Vector2 in [Vector2(17, 29), Vector2(31, 28), Vector2(24, 36)]:
		_disc(img, b, 7.4, Color(0.5, 0.08, 0.12))
		_disc(img, b, 6.2, Color(0.8, 0.18, 0.2))
		_disc(img, b + Vector2(-2, -2), 1.7, Color(0.98, 0.7, 0.68))
	_disc(img, Vector2(31, 12), 4.5, Color(0.36, 0.62, 0.3))
	_disc(img, Vector2(36, 10), 3.0, Color(0.36, 0.62, 0.3))
	return img


static func _clover() -> Image:
	var img := _blank()
	_line(img, Vector2(22, 44), Vector2(25, 16), 1.6, Color(0.3, 0.5, 0.22))
	for a in [-90.0, 30.0, 150.0]:
		var c := Vector2(14, 28) + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * 5.0
		_disc(img, c, 5.2, Color(0.32, 0.6, 0.28))
		_disc(img, c, 3.4, Color(0.42, 0.72, 0.36))
	_line(img, Vector2(16, 30), Vector2(23, 34), 1.2, Color(0.3, 0.5, 0.22))
	for p: Vector2 in [Vector2(26, 13), Vector2(23, 11), Vector2(29, 11), Vector2(26, 9), Vector2(24, 15), Vector2(28, 15)]:
		_disc(img, p, 2.6, Color(0.93, 0.78, 0.85))
	_disc(img, Vector2(26, 12), 1.6, Color(0.98, 0.9, 0.94))
	return img


static func _fan() -> Image:
	var img := _blank()
	var hub := Vector2(24, 36)
	for i in 7:  # leaf blades spread above the handle
		var ang := deg_to_rad(-150.0 + i * 20.0)
		var tip := hub + Vector2(cos(ang), sin(ang)) * 24.0
		_line(img, hub, tip, 4.2, Color(0.28, 0.5, 0.26))
		_line(img, hub, tip, 2.8, Color(0.5, 0.76, 0.42) if i % 2 == 0 else Color(0.42, 0.68, 0.36))
	_line(img, hub, Vector2(24, 46), 2.0, Color(0.52, 0.36, 0.2))  # handle
	_disc(img, hub, 2.6, Color(0.4, 0.27, 0.14))
	return img


## S27-1: wider than the breeze fan, of palm leaves with pale ribs, bound with gold.
static func _palm_fan() -> Image:
	var img := _blank()
	var hub := Vector2(24, 35)
	for i in 9:
		var way := Vector2.from_angle(deg_to_rad(-170.0 + i * 20.0))
		var tip := hub + way * 27.0
		_line(img, hub + way * 4.0, tip, 4.6, Color(0.24, 0.42, 0.18))
		_line(img, hub + way * 4.0, tip, 3.2, Color(0.5, 0.72, 0.32) if i % 2 == 0 else Color(0.4, 0.62, 0.27))
		_line(img, hub, tip - way * 3.0, 0.9, Color(0.86, 0.84, 0.52))
	_line(img, hub, Vector2(24, 46), 2.4, Color(0.5, 0.35, 0.2))
	_disc(img, hub, 3.6, Color(0.6, 0.42, 0.16))
	_disc(img, hub, 2.4, Color(0.95, 0.76, 0.36))
	return img


static func _backpack(big: bool) -> Image:
	var img := _blank()
	var cloth := Color(0.33, 0.5, 0.6) if big else Color(0.74, 0.63, 0.38)
	var strap := Color(0.42, 0.3, 0.18)
	var top := 13.0 if big else 15.0
	_line(img, Vector2(19, top), Vector2(24, top - 6), 1.6, strap)  # the loop to hang it by
	_line(img, Vector2(29, top), Vector2(24, top - 6), 1.6, strap)
	if big:
		for x: float in [9.0, 39.0]:
			_line(img, Vector2(x, 28), Vector2(x, 37), 3.5, cloth.darkened(0.2))
		_line(img, Vector2(11, 11), Vector2(37, 11), 4.0, Color(0.8, 0.7, 0.45))  # a rolled blanket
		_line(img, Vector2(17, 8), Vector2(17, 14), 1.2, strap)
		_line(img, Vector2(31, 8), Vector2(31, 14), 1.2, strap)
	_line(img, Vector2(18, top + 8), Vector2(18, 37), 6.0, cloth.darkened(0.1))
	_line(img, Vector2(30, top + 8), Vector2(30, 37), 6.0, cloth.darkened(0.1))
	_line(img, Vector2(24, top + 8), Vector2(24, 37), 6.0, cloth.darkened(0.1))
	_line(img, Vector2(17, top + 6), Vector2(31, top + 6), 6.0, cloth.lightened(0.08))  # the flap
	_line(img, Vector2(24, top + 9), Vector2(24, top + 15), 1.6, strap)
	_disc(img, Vector2(24, top + 15), 2.2, Color(0.86, 0.72, 0.36))
	_line(img, Vector2(19, 37), Vector2(29, 37), 3.4, cloth.lightened(0.12))  # a pocket
	return img


## S15-4: from the side: a red board on curled runners.
static func _sled() -> Image:
	var img := _blank()
	var wood := Color("#8a5a34")
	_line(img, Vector2(8, 38), Vector2(36, 38), 2.6, wood)
	_line(img, Vector2(36, 38), Vector2(42, 33), 2.6, wood)
	_line(img, Vector2(42, 33), Vector2(41, 26), 2.6, wood)
	for x: float in [14.0, 23.0, 32.0]:
		_line(img, Vector2(x, 29), Vector2(x, 37), 2.0, wood.lightened(0.15))
	_line(img, Vector2(7, 27), Vector2(38, 27), 4.0, Color("#c63a30"))
	_line(img, Vector2(8, 25), Vector2(37, 25), 1.2, Color("#e86a5a"))
	_line(img, Vector2(39, 27), Vector2(30, 13), 1.2, Color("#e8d9b0"))  # its rope
	_line(img, Vector2(30, 13), Vector2(22, 20), 1.2, Color("#e8d9b0"))
	return img


static func _rowboat() -> Image:
	var img := _blank()
	_line(img, Vector2(33, 6), Vector2(13, 34), 1.4, Color("#c49a66"))  # an oar, leaning over it
	_line(img, Vector2(13, 34), Vector2(10, 38), 2.6, Color("#b0854f"))
	_line(img, Vector2(13, 33), Vector2(35, 33), 4.4, Color("#8a6038"))
	_line(img, Vector2(9, 28), Vector2(39, 28), 4.0, Color("#a5774a"))
	_line(img, Vector2(5, 23), Vector2(43, 23), 1.9, Color("#6d4527"))  # its rim
	_line(img, Vector2(43, 23), Vector2(38, 31), 1.9, Color("#6d4527"))
	_line(img, Vector2(6, 40), Vector2(42, 40), 1.4, Color(0.45, 0.72, 0.85))  # water
	return img


## S24-4: a bell in its frame; a tank with two fish.
static func _harbour_bell() -> Image:
	var img := _blank()
	_line(img, Vector2(9, 10), Vector2(9, 42), 3.0, Color("#8a6038"))
	_line(img, Vector2(39, 10), Vector2(39, 42), 3.0, Color("#8a6038"))
	_line(img, Vector2(5, 9), Vector2(43, 9), 3.0, Color("#a5774a"))
	_poly(img, PackedVector2Array([Vector2(20, 13), Vector2(28, 13), Vector2(31, 26), Vector2(35, 34), Vector2(13, 34), Vector2(17, 26)]), Color(0.78, 0.6, 0.3))
	_line(img, Vector2(13, 34), Vector2(35, 34), 1.8, Color(0.92, 0.78, 0.48))
	_line(img, Vector2(21, 16), Vector2(18, 28), 1.2, Color(0.95, 0.85, 0.6))
	_disc(img, Vector2(24, 38), 2.6, Color(0.5, 0.37, 0.2))
	return img


static func _aquarium() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(5, 9), Vector2(43, 9), Vector2(43, 41), Vector2(5, 41)]), Color(0.74, 0.57, 0.3))
	_poly(img, PackedVector2Array([Vector2(7, 13), Vector2(41, 13), Vector2(41, 37), Vector2(7, 37)]), Color(0.55, 0.84, 0.93))
	_poly(img, PackedVector2Array([Vector2(7, 32), Vector2(41, 32), Vector2(41, 37), Vector2(7, 37)]), Color(0.9, 0.82, 0.62))
	_line(img, Vector2(34, 33), Vector2(36, 20), 1.4, Color(0.32, 0.62, 0.34))
	_line(img, Vector2(31, 33), Vector2(30, 24), 1.4, Color(0.4, 0.7, 0.4))
	for f: Array in [[Vector2(18, 20), Color(0.95, 0.55, 0.2)], [Vector2(25, 27), Color(0.95, 0.8, 0.35)]]:
		var at: Vector2 = f[0]
		_oval(img, at, 5.0, 3.0, f[1])
		_poly(img, PackedVector2Array([at + Vector2(4, 0), at + Vector2(8, -3), at + Vector2(8, 3)]), f[1])
		_disc(img, at + Vector2(-2.6, -0.6), 0.8, Color(0.1, 0.1, 0.12))
	return img


## S27-2.
static func _skiff() -> Image:
	var img := _blank()
	_line(img, Vector2(20, 6), Vector2(20, 34), 1.6, Color("#8a5a34"))
	_poly(img, PackedVector2Array([Vector2(22, 7), Vector2(41, 29), Vector2(22, 30)]), Color("#e9dcc0"))
	_poly(img, PackedVector2Array([Vector2(22, 15), Vector2(30, 17), Vector2(37, 25), Vector2(22, 24)]), Color("#c9603a"))
	_poly(img, PackedVector2Array([Vector2(17, 10), Vector2(17, 29), Vector2(7, 29)]), Color("#d9c8a2"))
	_poly(img, PackedVector2Array([Vector2(4, 33), Vector2(44, 33), Vector2(39, 38), Vector2(9, 38)]), Color("#b07c46"))
	_line(img, Vector2(8, 42), Vector2(38, 42), 1.6, Color("#6a7078"))
	_line(img, Vector2(38, 42), Vector2(44, 38), 1.6, Color("#6a7078"))
	_line(img, Vector2(13, 38), Vector2(13, 42), 1.2, Color("#6d4527"))
	_line(img, Vector2(34, 38), Vector2(34, 42), 1.2, Color("#6d4527"))
	return img


## S24-4.
static func _submarine() -> Image:
	var img := _blank()
	_line(img, Vector2(27, 10), Vector2(27, 18), 1.4, Color("#c99a4e"))  # its periscope
	_line(img, Vector2(27, 9), Vector2(23, 9), 1.4, Color("#c99a4e"))
	_line(img, Vector2(24, 18), Vector2(32, 18), 3.0, Color("#3b9199"))
	_oval(img, Vector2(26, 27), 15.0, 9.5, Color("#2f7f86"))
	_oval(img, Vector2(26, 32), 12.0, 4.0, Color("#e9dcc0"))
	_oval(img, Vector2(14, 25), 9.5, 8.5, Color("#c99a4e"))
	_oval(img, Vector2(13.5, 24.5), 8.0, 7.0, Color("#bfeaf2"))
	_line(img, Vector2(9, 22), Vector2(13, 19), 1.0, Color(1, 1, 1))
	_disc(img, Vector2(29, 26), 2.6, Color("#c99a4e"))
	_disc(img, Vector2(29, 26), 1.6, Color("#bfeaf2"))
	_disc(img, Vector2(36, 26), 2.6, Color("#c99a4e"))
	_disc(img, Vector2(36, 26), 1.6, Color("#bfeaf2"))
	_line(img, Vector2(43, 21), Vector2(43, 33), 1.6, Color("#c99a4e"))  # its screw
	return img


## S8-9: a rod with its line and float.
static func _rod() -> Image:
	var img := _blank()
	_line(img, Vector2(7, 42), Vector2(16, 30), 2.6, Color(0.82, 0.72, 0.52))
	_line(img, Vector2(16, 30), Vector2(38, 5), 1.3, Color(0.6, 0.42, 0.24))
	_disc(img, Vector2(19, 31), 3.4, Color(0.56, 0.57, 0.6))
	_line(img, Vector2(38, 5), Vector2(40, 32), 0.6, Color(0.93, 0.94, 0.96))
	_disc(img, Vector2(40, 35), 3.8, Color(0.96, 0.94, 0.89))
	_poly(img, PackedVector2Array([Vector2(36.2, 35), Vector2(37.5, 32), Vector2(40, 31), Vector2(42.5, 32), Vector2(43.8, 35)]), Color(0.85, 0.25, 0.18))
	return img


## S8-9: a fish: its back, its belly and its spots.
static func _fish(back: Color, belly: Color, spots: Color) -> Image:
	var img := _blank()
	var edge := back.darkened(0.45)
	_poly(img, PackedVector2Array([Vector2(32, 24), Vector2(45, 13), Vector2(42, 24), Vector2(45, 36)]), edge)
	_poly(img, PackedVector2Array([Vector2(33, 24), Vector2(43, 15.5), Vector2(40.5, 24), Vector2(43, 33.5)]), back)
	_poly(img, PackedVector2Array([Vector2(16, 15), Vector2(24, 8), Vector2(30, 17)]), edge)
	_oval(img, Vector2(20, 24), 17.0, 10.5, edge)
	_oval(img, Vector2(20, 24), 15.4, 9.0, back)
	_oval(img, Vector2(20, 28), 13.0, 4.8, belly)
	for at: Vector2 in [Vector2(20, 19), Vector2(26, 21), Vector2(31, 23), Vector2(23, 24)]:
		_disc(img, at, 1.5, spots)
	_line(img, Vector2(14, 18), Vector2(14, 30), 0.8, edge)
	_disc(img, Vector2(9, 21.5), 2.4, Color.WHITE)
	_disc(img, Vector2(8.6, 21.5), 1.3, Color(0.08, 0.08, 0.1))
	return img


static func _spyglass() -> Image:
	var img := _blank()
	var brass := Color(0.88, 0.69, 0.3)
	_line(img, Vector2(8, 40), Vector2(24, 24), 6.0, Color(0.35, 0.21, 0.14))
	_line(img, Vector2(24, 24), Vector2(33, 15), 4.6, brass)
	_line(img, Vector2(33, 15), Vector2(41, 7), 3.2, brass.lightened(0.15))
	for at: Array in [[Vector2(8, 40), 7.0], [Vector2(24, 24), 6.4], [Vector2(33, 15), 4.8], [Vector2(41, 7), 3.8]]:
		var side := Vector2(0.707, 0.707) * float(at[1])
		_line(img, (at[0] as Vector2) - side, (at[0] as Vector2) + side, 1.5, brass.darkened(0.25))
	_line(img, Vector2(12, 33), Vector2(21, 24), 0.9, Color(0.62, 0.42, 0.3))
	return img


## S23-4: glass that lightning has made: a jagged pale blue piece, forked inside.
static func _storm_glass() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(12, 40), Vector2(8, 24), Vector2(19, 6), Vector2(27, 14), Vector2(38, 9), Vector2(41, 27), Vector2(30, 43)]), Color(0.36, 0.56, 0.74))
	_poly(img, PackedVector2Array([Vector2(14, 37), Vector2(11, 25), Vector2(19, 11), Vector2(26, 18), Vector2(35, 14), Vector2(37, 26), Vector2(28, 39)]), Color(0.62, 0.84, 0.95))
	for way: Array in [[Vector2(20, 12), Vector2(23, 23)], [Vector2(23, 23), Vector2(19, 30)], [Vector2(19, 30), Vector2(25, 38)], [Vector2(23, 23), Vector2(33, 27)]]:
		_line(img, way[0], way[1], 1.4, Color(1, 1, 0.92))
	return img


## S22-2: the weapons of light, and armour of the same crystal.
static func _light_arms(item: String) -> Image:
	var img := _blank()
	var gold := Color(0.88, 0.66, 0.28)
	var light := Color(1.0, 0.92, 0.66)
	var grip := Color(0.42, 0.28, 0.18)
	if item == "wind_blade":
		light = Color(0.66, 0.9, 1.0)
		gold = Color(0.72, 0.76, 0.84)
	match item:
		"light_blade", "wind_blade":
			_line(img, Vector2(6, 42), Vector2(14, 34), 2.6, grip)
			_line(img, Vector2(17, 31), Vector2(40, 8), 4.2, gold)
			_poly(img, PackedVector2Array([Vector2(38, 5), Vector2(44, 4), Vector2(43, 10)]), light)
			_line(img, Vector2(17, 31), Vector2(40, 8), 3.0, light)
			_line(img, Vector2(18, 29), Vector2(39, 8), 1.0, Color(1, 1, 0.95))
			_line(img, Vector2(9, 27), Vector2(21, 39), 2.2, gold)
		"light_shield":
			var rim := PackedVector2Array([Vector2(9, 7), Vector2(39, 7), Vector2(39, 25), Vector2(24, 43), Vector2(9, 25)])
			_poly(img, rim, gold)
			_poly(img, PackedVector2Array([Vector2(12, 10), Vector2(36, 10), Vector2(36, 24), Vector2(24, 38.5), Vector2(12, 24)]), light)
			_line(img, Vector2(24, 11), Vector2(24, 36), 1.6, gold)
			_line(img, Vector2(13, 19), Vector2(35, 19), 1.6, gold)
			_disc(img, Vector2(24, 19), 4.2, Color(1, 1, 0.95))
		"light_bow":
			var last := Vector2(13, 5)
			for k in 12:
				var a := lerpf(-1.0, 1.0, (k + 1) / 12.0)
				var to := Vector2(13 + 21 * (1.0 - a * a), 24 + 19 * a)
				_line(img, last, to, 2.3 if absf(a) < 0.3 else 1.8, grip if absf(a) < 0.2 else light)
				last = to
			_line(img, Vector2(13, 5), Vector2(13, 43), 0.6, Color(0.95, 0.9, 0.8))
			_disc(img, Vector2(13, 5), 2.0, gold)
			_disc(img, Vector2(13, 43), 2.0, gold)
		"light_arrow":
			for k in 3:
				var off := Vector2(-7, -7) + Vector2(7, 7) * k
				_line(img, Vector2(12, 36) + off, Vector2(32, 16) + off, 1.2, Color(0.72, 0.55, 0.34))
				_poly(img, PackedVector2Array([Vector2(29, 13) + off, Vector2(38, 10) + off, Vector2(35, 19) + off]), light)
				_line(img, Vector2(10, 34) + off, Vector2(15, 33) + off, 1.2, gold)
				_line(img, Vector2(14, 38) + off, Vector2(15, 33) + off, 1.2, gold)
		_:
			_poly(img, PackedVector2Array([Vector2(8, 11), Vector2(17, 7), Vector2(24, 13), Vector2(31, 7), Vector2(40, 11), Vector2(42, 20), Vector2(35, 21), Vector2(34, 41), Vector2(14, 41), Vector2(13, 21), Vector2(6, 20)]), gold)
			_poly(img, PackedVector2Array([Vector2(15, 14), Vector2(23, 18), Vector2(23, 38), Vector2(16, 38)]), light)
			_poly(img, PackedVector2Array([Vector2(33, 14), Vector2(25, 18), Vector2(25, 38), Vector2(32, 38)]), light.darkened(0.1))
			_disc(img, Vector2(24, 24), 3.2, Color(1, 1, 0.95))
	return img


## S22-6: a branch with a crystal in its fork, and earth round the foot.
static func _earth_staff() -> Image:
	var img := _blank()
	_line(img, Vector2(12, 42), Vector2(31, 17), 3.0, Color(0.45, 0.31, 0.18))
	_line(img, Vector2(31, 17), Vector2(29, 7), 2.2, Color(0.45, 0.31, 0.18))
	_line(img, Vector2(31, 17), Vector2(41, 15), 2.2, Color(0.45, 0.31, 0.18))
	_disc(img, Vector2(36, 9), 5.5, Color(0.93, 0.68, 0.3))
	_disc(img, Vector2(35, 8), 2.6, Color(1.0, 0.92, 0.66))
	_disc(img, Vector2(12, 42), 4.5, Color(0.42, 0.6, 0.3))
	return img


## S25-1: three prongs of iron on a coil of rope.
static func _grapple_hook() -> Image:
	var img := _blank()
	var iron := Color(0.72, 0.76, 0.82)
	var rope := Color(0.8, 0.67, 0.44)
	for r: float in [11.0, 7.5]:
		for i in 28:
			var a := TAU * i / 28.0
			var b := TAU * (i + 1) / 28.0
			_line(img, Vector2(17 + cos(a) * r, 32 + sin(a) * r), Vector2(17 + cos(b) * r, 32 + sin(b) * r), 2.4, rope if i % 3 != 0 else rope.darkened(0.25))
	_line(img, Vector2(20, 28), Vector2(32, 15), 2.4, rope)
	_line(img, Vector2(28, 19), Vector2(37, 10), 3.4, iron.darkened(0.15))
	for tip: Array in [[Vector2(25, 8), Vector2(24, 14)], [Vector2(40, 23), Vector2(34, 24)], [Vector2(43, 4), Vector2(43, 11)]]:
		_line(img, Vector2(37, 10), tip[0], 3.0, iron)
		_line(img, tip[0], tip[1], 2.6, iron.lightened(0.3))
	return img


## S25-1: a thick coat with a collar of pale wool.
static func _warm_coat() -> Image:
	var img := _blank()
	var cloth := Color(0.62, 0.29, 0.22)
	var wool := Color(0.94, 0.89, 0.79)
	_poly(img, PackedVector2Array([Vector2(14, 11), Vector2(34, 11), Vector2(44, 32), Vector2(37, 36), Vector2(34, 28), Vector2(35, 43), Vector2(13, 43), Vector2(14, 28), Vector2(11, 36), Vector2(4, 32)]), cloth)
	_line(img, Vector2(14, 42), Vector2(34, 42), 4.0, wool)
	_line(img, Vector2(5, 33), Vector2(11, 36), 4.0, wool)
	_line(img, Vector2(43, 33), Vector2(37, 36), 4.0, wool)
	_line(img, Vector2(24, 16), Vector2(24, 40), 1.4, cloth.darkened(0.4))
	for i in 7:
		_disc(img, Vector2(14.0 + i * 3.4, 11.0 + sin(PI * i / 6.0) * 4.0), 3.8, wool if i % 2 == 0 else wool.darkened(0.06))
	for y: float in [22.0, 29.0, 36.0]:
		_disc(img, Vector2(27, y), 1.5, Color(0.9, 0.75, 0.42))
	return img


static func _diving_helmet() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(8, 36), Vector2(40, 36), Vector2(43, 43), Vector2(5, 43)]), Color(0.5, 0.37, 0.2))
	_disc(img, Vector2(24, 21), 16.0, Color(0.74, 0.57, 0.3))
	_disc(img, Vector2(24, 22), 10.0, Color(0.48, 0.35, 0.19))
	_disc(img, Vector2(24, 22), 7.6, Color(0.55, 0.86, 0.9))
	_disc(img, Vector2(21, 19), 2.2, Color(0.92, 1.0, 1.0))
	return img


static func _wind_sail() -> Image:
	var img := _blank()
	_poly(img, PackedVector2Array([Vector2(12, 8), Vector2(38, 12), Vector2(43, 26), Vector2(36, 40), Vector2(12, 42), Vector2(20, 25)]), Color(0.5, 0.7, 0.81))
	_poly(img, PackedVector2Array([Vector2(14, 11), Vector2(36, 15), Vector2(40, 26), Vector2(34, 37), Vector2(15, 39), Vector2(22, 25)]), Color(0.85, 0.94, 0.97))
	_line(img, Vector2(10, 4), Vector2(10, 45), 2.0, Color(0.45, 0.31, 0.18))
	return img


static func _hand_bell() -> Image:
	var img := _blank()
	var brass := Color(0.88, 0.69, 0.3)
	_line(img, Vector2(24, 6), Vector2(24, 17), 3.2, Color(0.46, 0.3, 0.17))  # handle
	_disc(img, Vector2(24, 21), 6.5, brass)
	for y in range(20, 37):  # wider and wider to its rim
		var w := 6.5 + pow((y - 20) / 16.0, 1.6) * 7.0
		_line(img, Vector2(24 - w, y), Vector2(24 + w, y), 1.0, brass)
	_line(img, Vector2(10, 37), Vector2(38, 37), 2.0, brass.darkened(0.25))
	_disc(img, Vector2(24, 41), 3.2, brass.darkened(0.45))
	_line(img, Vector2(19, 22), Vector2(16, 33), 1.4, brass.lightened(0.55))  # a shine down its side
	return img


static func _lens() -> Image:
	var img := _blank()
	var c := Vector2(21, 20)
	_line(img, Vector2(30, 29), Vector2(41, 41), 2.6, Color(0.5, 0.34, 0.18))  # handle
	_disc(img, c, 14.0, Color(0.85, 0.66, 0.26))  # golden rim
	_disc(img, c, 11.5, Color(0.8, 0.9, 1.0, 0.85))  # glass
	_disc(img, c + Vector2(-4, -4), 3.0, Color(1, 1, 1, 0.95))  # a glint of light
	return img


## A memory stone keepsake: a smooth round stone on a cord, with its sign in the middle.
static func _charm(item: String) -> Image:
	var img := _blank()
	var c := Vector2(24, 28)
	_line(img, Vector2(15, 6), c + Vector2(-6, -10), 1.2, Color(0.55, 0.4, 0.25))  # the cord
	_line(img, Vector2(33, 6), c + Vector2(6, -10), 1.2, Color(0.55, 0.4, 0.25))
	_line(img, Vector2(15, 6), Vector2(33, 6), 1.2, Color(0.55, 0.4, 0.25))
	_disc(img, c, 14.0, Color(0.42, 0.44, 0.46))  # the stone
	_disc(img, c, 12.0, Color(0.66, 0.68, 0.66))
	match item:
		"sprout_charm":  # two leaves on a stem
			_line(img, c + Vector2(0, 8), c + Vector2(0, -2), 1.4, Color(0.3, 0.55, 0.25))
			_disc(img, c + Vector2(-4, -3), 3.8, Color(0.45, 0.75, 0.35))
			_disc(img, c + Vector2(4, -5), 3.8, Color(0.55, 0.82, 0.4))
		"lamp_charm":  # a small flame
			_disc(img, c + Vector2(0, 3), 5.0, Color(0.98, 0.7, 0.25))
			_line(img, c + Vector2(0, 2), c + Vector2(0, -7), 2.4, Color(0.98, 0.7, 0.25))
			_disc(img, c + Vector2(0, 3), 2.6, Color(1.0, 0.95, 0.7))
		"star_charm":  # a four-pointed star
			_line(img, c + Vector2(0, -9), c + Vector2(0, 9), 1.6, Color(1.0, 0.92, 0.55))
			_line(img, c + Vector2(-9, 0), c + Vector2(9, 0), 1.6, Color(1.0, 0.92, 0.55))
			_disc(img, c, 3.2, Color(1.0, 0.97, 0.8))
		"cloudbell_charm":  # a pale bell
			_disc(img, c + Vector2(0, -3), 4.6, Color(0.86, 0.92, 1.0))
			_poly(img, PackedVector2Array([c + Vector2(-4.6, -3), c + Vector2(4.6, -3), c + Vector2(7.5, 6), c + Vector2(-7.5, 6)]), Color(0.86, 0.92, 1.0))
			_line(img, c + Vector2(-7, 6), c + Vector2(7, 6), 1.2, Color(0.6, 0.72, 0.95))
			_disc(img, c + Vector2(0, 8), 2.0, Color(1.0, 0.93, 0.6))
		"updraft_charm":  # streaks of wind rising
			for i in 3:
				var x := -6.0 + i * 6.0
				_line(img, c + Vector2(x, 8), c + Vector2(x, -6), 1.4, Color(0.65, 0.85, 1.0))
				_line(img, c + Vector2(x, -6), c + Vector2(x - 2.5, -3), 1.2, Color(0.65, 0.85, 1.0))
				_line(img, c + Vector2(x, -6), c + Vector2(x + 2.5, -3), 1.2, Color(0.65, 0.85, 1.0))
	return img


## S6-5: a biscuit shaped like a bone, a brush, a ball.
static func _pet_thing(item: String) -> Image:
	var img := _blank()
	match item:
		"pet_biscuit":
			for pass_n in 2:
				var c := Color(0.5, 0.31, 0.15) if pass_n == 0 else Color(0.84, 0.62, 0.35)
				var more := 1.4 if pass_n == 0 else 0.0
				_line(img, Vector2(15, 32), Vector2(33, 16), 4.4 + more, c)
				for at: Vector2 in [Vector2(11, 29), Vector2(17, 37), Vector2(31, 11), Vector2(37, 19)]:
					_disc(img, at, 5.4 + more, c)
		"pet_brush":
			_line(img, Vector2(10, 40), Vector2(22, 28), 3.4, Color(0.42, 0.27, 0.15))
			for i in 7:
				var at := Vector2(20, 24) + Vector2(2.6, -2.6) * i
				_line(img, at, at + Vector2(7, 7), 1.2, Color(0.93, 0.88, 0.72))
			_line(img, Vector2(20, 27), Vector2(37, 10), 4.4, Color(0.42, 0.27, 0.15))
			_line(img, Vector2(20, 27), Vector2(37, 10), 3.0, Color(0.66, 0.45, 0.26))
		_:
			_disc(img, Vector2(24, 24), 15.0, Color(0.55, 0.17, 0.14))
			_disc(img, Vector2(24, 24), 13.6, Color(0.88, 0.34, 0.26))
			_line(img, Vector2(12, 28), Vector2(36, 20), 2.6, Color(0.97, 0.9, 0.7))
			_disc(img, Vector2(19, 17), 2.6, Color(1.0, 0.75, 0.66))
	return img


## S6-5: something for a pet to wear, drawn from its own boxes (data/pet_care.json) seen from the front.
static func _pet_wear(item: String) -> Image:
	var img := _blank()
	var boxes: Array = (PetCare.data().wear[item].boxes as Array).duplicate()
	boxes.sort_custom(func(a: Array, b: Array) -> bool: return float(a[5]) - float(a[2]) / 2.0 > float(b[5]) - float(b[2]) / 2.0)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for b: Array in boxes:
		lo = lo.min(Vector2(b[3] - b[0] / 2.0, -b[4] - b[1] / 2.0))
		hi = hi.max(Vector2(b[3] + b[0] / 2.0, -b[4] + b[1] / 2.0))
	var grow := 38.0 / maxf(hi.x - lo.x, hi.y - lo.y)
	var middle := (lo + hi) / 2.0
	for b: Array in boxes:
		var from := (Vector2(b[3] - b[0] / 2.0, -b[4] - b[1] / 2.0) - middle) * grow + Vector2(24, 24)
		var to := (Vector2(b[3] + b[0] / 2.0, -b[4] + b[1] / 2.0) - middle) * grow + Vector2(24, 24)
		var c := Color(b[6], b[7], b[8])
		for y in range(maxi(int(from.y), 0), mini(ceili(to.y), SIZE)):
			for x in range(maxi(int(from.x), 0), mini(ceili(to.x), SIZE)):
				var rim := x <= int(from.x) or y >= ceili(to.y) - 1 or x >= ceili(to.x) - 1
				img.set_pixel(x, y, c.darkened(0.3) if rim else (c.lightened(0.12) if y <= int(from.y) + 1 else c))
	return img


## S6-5: a heart (company), for the bubble over a pet.
static func heart() -> Texture2D:
	if not _cache.has("*heart"):
		var img := _blank()
		_disc(img, Vector2(16, 18), 8.5, Color(0.92, 0.32, 0.4))
		_disc(img, Vector2(32, 18), 8.5, Color(0.92, 0.32, 0.4))
		_poly(img, PackedVector2Array([Vector2(8, 21), Vector2(40, 21), Vector2(24, 41)]), Color(0.92, 0.32, 0.4))
		_disc(img, Vector2(14, 15), 2.6, Color(1.0, 0.75, 0.78))
		_cache["*heart"] = ImageTexture.create_from_image(img)
	return _cache["*heart"]


static func _unknown() -> Image:
	var img := _blank()
	_disc(img, Vector2(24, 24), 12.0, Color(0.6, 0.6, 0.6))
	return img


static func _blank() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


## A filled circle, softened at its edge.
static func _disc(img: Image, center: Vector2, radius: float, color: Color) -> void:
	for y in range(maxi(0, int(center.y - radius - 1)), mini(SIZE, int(center.y + radius + 2))):
		for x in range(maxi(0, int(center.x - radius - 1)), mini(SIZE, int(center.x + radius + 2))):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center)
			var cover := clampf(radius + 0.5 - d, 0.0, 1.0)
			if cover > 0.0:
				_blend(img, x, y, color, cover)


## A thick line with round ends.
## Fills the polygon `points` (anti-aliased only by its outline being on whole pixels).
static func _poly(img: Image, points: PackedVector2Array, color: Color) -> void:
	var lo := points[0]
	var hi := points[0]
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	for y in range(maxi(0, floori(lo.y)), mini(img.get_height(), ceili(hi.y) + 1)):
		for x in range(maxi(0, floori(lo.x)), mini(img.get_width(), ceili(hi.x) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), points):
				_blend(img, x, y, color, 1.0)


static func _line(img: Image, a: Vector2, b: Vector2, half_width: float, color: Color) -> void:
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (half_width + 1)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (half_width + 1)
	for y in range(maxi(0, int(lo.y)), mini(SIZE, int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(SIZE, int(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			var cover := clampf(half_width + 0.5 - d, 0.0, 1.0)
			if cover > 0.0:
				_blend(img, x, y, color, cover)


static func _blend(img: Image, x: int, y: int, color: Color, cover: float) -> void:
	var under := img.get_pixel(x, y)
	var a := color.a * cover
	var out_a := a + under.a * (1.0 - a)
	if out_a <= 0.0:
		return
	var rgb := (Color(color.r, color.g, color.b) * a + Color(under.r, under.g, under.b) * under.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, out_a))
