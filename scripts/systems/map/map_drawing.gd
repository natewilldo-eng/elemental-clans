class_name MapDrawing
extends RefCounted
## S20-2: how the land looks on the parchment map (MapPanel): a tile at a time, from the seed (pure functions, made on a worker
## thread), and over it what players have built. Which parts of the world have been seen is a set of squares (`seen`: tile -> 64 bits,
## one for each CELL of it), kept by MapSync.

## Blocks a side of one tile, and of one square that is seen or not.
const TILE := 256
const CELL := 32
const CELLS := 8
## Blocks between the points the land is drawn from.
const STEP := 4
const SIDE := 64
## Heights this far apart get a line of ink between them.
const CONTOUR := 12.0
const PAPER := Color(0.93, 0.87, 0.73)
const INK := Color(0.33, 0.23, 0.14)
const GROUND := {"grass": Color(0.42, 0.56, 0.24), "stone": Color(0.55, 0.53, 0.5), "snow": Color(0.95, 0.96, 0.98), "sand": Color(0.88, 0.79, 0.55),
	"shallow": Color(0.5, 0.7, 0.75), "deep": Color(0.27, 0.48, 0.6), "glimmer": Color(0.5, 0.62, 0.6)}


# (Not a const Array: this runs on a worker thread, see AGENTS.md.)
static var _plants: Dictionary = _plant_set()


static func _plant_set() -> Dictionary:
	var out := {}
	for id: int in BlockLibrary.PLANTS:
		out[id] = true
	return out


static func tile_of(at: Vector2) -> Vector2i:
	return Vector2i((at / TILE).floor())


## The square (CELL blocks a side) that `at` is in.
static func cell_of(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


static func has_seen(seen: Dictionary, cell: Vector2i) -> bool:
	var t := Vector2i((Vector2(cell) / CELLS).floor())
	var c := cell - t * CELLS
	return (int(seen.get(t, 0)) >> (c.y * CELLS + c.x)) & 1 == 1


## Marks all squares whose middle is within `radius` of `at` as seen. Returns the tiles that changed.
static func see(seen: Dictionary, at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var from := cell_of(at - Vector2.ONE * radius)
	var to := cell_of(at + Vector2.ONE * radius)
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var middle := (Vector2(x, z) + Vector2.ONE * 0.5) * CELL
			if middle.distance_to(at) > radius or has_seen(seen, Vector2i(x, z)):
				continue
			var t := Vector2i((Vector2(x, z) / CELLS).floor())
			var c := Vector2i(x, z) - t * CELLS
			seen[t] = int(seen.get(t, 0)) | (1 << (c.y * CELLS + c.x))
			if not out.has(t):
				out.append(t)
	return out


## The land of tile `t`: SIDE x SIDE, with one pixel more all round (so that tiles meet without a seam).
static func land(world_seed: int, t: Vector2i, tint: BiomeTint) -> Image:
	var wide := SIDE + 4
	var h := PackedFloat32Array()
	h.resize(wide * wide)
	for j in wide:
		for i in wide:
			h[j * wide + i] = TerrainGenerator.height_at(world_seed, t.x * TILE + (i - 2) * STEP, t.y * TILE + (j - 2) * STEP)
	var sea := float(TerrainGenerator.SEA_LEVEL)
	var img := Image.create(SIDE + 2, SIDE + 2, false, Image.FORMAT_RGBA8)
	for j in SIDE + 2:
		for i in SIDE + 2:
			var k := (j + 1) * wide + i + 1
			var here := h[k]
			var x := t.x * TILE + (i - 1) * STEP
			var z := t.y * TILE + (j - 1) * STEP
			var c: Color
			var wet := here < sea
			if wet:
				c = (GROUND.shallow as Color).lerp(GROUND.deep, clampf((sea - here) / 10.0, 0.0, 1.0))
			else:
				var steep := maxf(absf(h[k - 1] - h[k + 1]), absf(h[k - wide] - h[k + wide])) / (2.0 * STEP)
				c = GROUND.grass
				if here >= TerrainGenerator.SNOW_LINE:
					c = GROUND.snow
				elif Hoarfell.on(world_seed, x, z):
					c = GROUND.stone if steep > 1.6 else GROUND.snow
				elif Sandhallow.on(world_seed, x, z):
					c = GROUND.sand
				elif here >= TerrainGenerator.TREELINE or steep > 1.1:
					c = GROUND.stone
				elif here < sea + 3 and TerrainGenerator.coast_weight(world_seed, x, z) > 0.5:
					c = GROUND.sand
				elif Lightspire.on(world_seed, x, z):
					c = GROUND.glimmer
				else:
					c *= tint.at(x, z)
				var light := clampf((h[k + 1] - h[k - 1] + h[k + wide] - h[k - wide]) / (4.0 * STEP), -1.0, 1.0)  # (the sun stands in the north-west)
				c = c.darkened(light * 0.35) if light > 0.0 else c.lightened(-light * 0.3)
				if floorf(here / CONTOUR) > floorf(minf(h[k + 1], h[k + wide]) / CONTOUR):
					c = c.lerp(INK, 0.22)
			var isle := StormIsles.at(world_seed, x, z)
			if not isle.is_empty():  # S23-2: over whatever lies under it, with its shadow at the rim
				c = GROUND.stone if isle.id in [1, StormIsles.EYE] else GROUND.grass
				if StormIsles.out_of(world_seed, isle, x, z) > 0.84:
					c = c.lerp(INK, 0.55)
			for n: int in [k - 1, k + 1, k - wide, k + wide]:
				if (h[n] < sea) != wet:
					c = c.lerp(INK, 0.3)
					break
			c = c.lerp(PAPER, 0.3)
			c.a = 1.0
			img.set_pixel(i, j, c)
	var per := TILE / TerrainGenerator.TREE_CELL
	for j in range(-1, per + 1):  # (the neighbours' trees too: some reach into the pixels past the edge)
		for i in range(-1, per + 1):
			var tree := TerrainGenerator.tree_in_cell(world_seed, t.x * per + i, t.y * per + j)
			if tree.is_empty():
				continue
			var crown := ((FarLand.CROWNS.get(tree.get("kind", "oak"), FarLand.CROWNS.oak) as Color) * tint.at(int(tree.x), int(tree.z))).lerp(PAPER, 0.15)
			crown.a = 1.0
			var p := Vector2i(floori(float(int(tree.x) - t.x * TILE) / STEP) + 1, floori(float(int(tree.z) - t.y * TILE) / STEP) + 1)
			if Rect2i(0, 0, SIDE + 2, SIDE + 2).has_point(p):
				img.set_pixelv(p, crown)
	return img


## `img` (land) with everything nobody has seen left as bare paper, fading out along a ragged edge.
static func veiled(img: Image, t: Vector2i, seen: Dictionary) -> Image:
	var out := img.duplicate() as Image
	if int(seen.get(t, 0)) == -1 and [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)].all(
			func(d: Vector2i) -> bool: return int(seen.get(t + d, 0)) == -1):
		return out
	var known := PackedFloat32Array()  # the squares of this tile, and two more all round
	var wide := CELLS + 4
	for j in wide:
		for i in wide:
			known.append(1.0 if has_seen(seen, t * CELLS + Vector2i(i - 2, j - 2)) else 0.0)
	for j in SIDE + 2:
		for i in SIDE + 2:
			var at := Vector2(i - 0.5, j - 0.5) * STEP / CELL + Vector2.ONE * 1.5
			var a := Vector2i(at.floor())
			var f := at - Vector2(a)
			var k := a.y * wide + a.x
			var much := lerpf(lerpf(known[k], known[k + 1], f.x), lerpf(known[k + wide], known[k + wide + 1], f.x), f.y)
			var rough := TerrainGenerator.roll(77, t.x * SIDE + i, t.y * SIDE + j) * 0.12
			var c := out.get_pixel(i, j)
			c.a = smoothstep(0.42, 0.62, much + rough - 0.06)
			out.set_pixel(i, j, c)
	return out


## What players have built, seen from above: tile -> Image (TILE x TILE, clear where nothing was, or nobody has been).
## `edits`: cell -> block id.
static func built(world_seed: int, edits: Dictionary, seen: Dictionary) -> Dictionary:
	var top := {}  # column -> the highest block
	for cell: Vector3i in edits:
		var id := int(edits[cell])
		if id == TerrainGenerator.AIR or BlockLibrary.is_water(id) or _plants.has(id) or not BlockLibrary.COLORS.has(id):
			continue
		var column := Vector2i(cell.x, cell.z)
		if not has_seen(seen, cell_of(Vector2(column))):
			continue
		if not top.has(column) or (top[column] as Vector2i).x < cell.y:
			top[column] = Vector2i(cell.y, id)
	var out := {}
	for column: Vector2i in top:
		var t: Vector2i = top[column]
		if t.x < TerrainGenerator.height_at(world_seed, column.x, column.y):
			continue  # (under the ground)
		var tile := tile_of(Vector2(column))
		if not out.has(tile):
			out[tile] = Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		var c: Color = BlockLibrary.COLORS[t.y]
		c = c.lerp(PAPER, 0.12)
		c.a = 1.0
		var east: Variant = top.get(column + Vector2i(1, 0))
		var south: Variant = top.get(column + Vector2i(0, 1))
		if east == null or south == null or absi((east as Vector2i).x - t.x) > 2 or absi((south as Vector2i).x - t.x) > 2:
			c = c.lerp(INK, 0.45)  # an outline
		(out[tile] as Image).set_pixelv(column - tile * TILE, c)
	return out
