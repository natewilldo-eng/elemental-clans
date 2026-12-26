class_name Structure
extends RefCounted
## A hand-built structure (point of interest) loaded from data/structures/<id>.json:
##
##   size     [x, y, z] in blocks
##   palette  one character -> item id (data/items.json; the item's block_id is placed). "." is air.
##            "item@k" places the k-th block of the item's run (a stair, ladder or fence facing a way,
##            BlockLibrary.RUNS).
##   overlay  true: the structure stands over the natural ground instead of on a flattened site: "." keeps
##            what the terrain has there (water, a river bank) and "_" (always in the palette) carves air.
##            "water" is still water.
##   layers   layers[y][z] is a string of size.x characters, from the floor (y = 0) up
##   markers  [{type, id, pos: [x, y, z], ...}] spots the game uses: "note", "chest", "npc_spot",
##            "memory_stone", "inscription". Extra keys (loot, title, text, wall) belong to the marker's type.
##
## Structures are part of the generated world (StructurePlacer, TerrainGenerator): every block of the
## structure's box is its block or air, the same on every PC, and none of it is stored as edits.

const DIR := "res://data/structures"
## Marks a "_" cell while loading (never a block id).
const CARVE := -2

var id := ""
## data/strings.json key of the structure's name.
var name_key := ""
var size := Vector3i.ZERO
## Local position -> block id, for every non-air block.
var blocks: Dictionary = {}
var markers: Array[Dictionary] = []
## Built into the ground rather than standing on a flattened site: only its own cells change the
## terrain (air carves out), and the columns above and below it stay as they were (S4-8, the nook).
var embedded := false
## Stands over the natural ground (S4-11, the bridge ruin): only its blocks and its "_" cells change the
## terrain; everything else in its box is the terrain as generated.
var overlay := false
## Local positions an overlay structure carves to air ("_").
var carve: Dictionary = {}


## Loads data/structures/<id>.json. Returns null (with an error) if the file is unusable.
static func load_id(structure_id: String, registry: ItemRegistry) -> Structure:
	var data: Variant = JsonUtil.read_file("%s/%s.json" % [DIR, structure_id])
	if not data is Dictionary:
		push_error("Structure: cannot read %s" % structure_id)
		return null
	return from_dict(data, registry)


## Builds a structure from its JSON dictionary. Returns null if the shape is wrong (size, layers or
## palette); a character missing from the palette is an error too.
static func from_dict(d: Dictionary, registry: ItemRegistry) -> Structure:
	var s := Structure.new()
	s.id = str(d.get("id", ""))
	s.name_key = str(d.get("name", ""))
	var sz: Variant = d.get("size")
	var layers: Variant = d.get("layers")
	var palette: Variant = d.get("palette")
	if not (sz is Array and (sz as Array).size() == 3 and layers is Array and palette is Dictionary):
		push_error("Structure %s: needs size, layers and palette" % s.id)
		return null
	s.size = Vector3i(JsonUtil.int_or(sz[0], 0), JsonUtil.int_or(sz[1], 0), JsonUtil.int_or(sz[2], 0))
	var ids := {".": 0, "_": CARVE}
	for ch: Variant in palette:
		var block := _palette_block(str(palette[ch]), registry)
		if str(ch).length() != 1 or block < 0:
			push_error("Structure %s: palette entry '%s' -> '%s' is not a block" % [s.id, ch, palette[ch]])
			return null
		ids[str(ch)] = block
	if (layers as Array).size() != s.size.y:
		push_error("Structure %s: %d layers, size says %d" % [s.id, (layers as Array).size(), s.size.y])
		return null
	for y in range(s.size.y):
		var rows: Variant = layers[y]
		if not (rows is Array and (rows as Array).size() == s.size.z):
			push_error("Structure %s: layer %d needs %d rows" % [s.id, y, s.size.z])
			return null
		for z in range(s.size.z):
			var row := str(rows[z])
			if row.length() != s.size.x:
				push_error("Structure %s: layer %d row %d needs %d characters" % [s.id, y, z, s.size.x])
				return null
			for x in range(s.size.x):
				var ch := row[x]
				if not ids.has(ch):
					push_error("Structure %s: '%s' (layer %d row %d) is not in the palette" % [s.id, ch, y, z])
					return null
				if int(ids[ch]) == CARVE:
					s.carve[Vector3i(x, y, z)] = true
				elif int(ids[ch]) != 0:
					s.blocks[Vector3i(x, y, z)] = int(ids[ch])
	s.embedded = d.get("embedded", false) == true
	s.overlay = d.get("overlay", false) == true
	var marks: Variant = d.get("markers", [])
	if marks is Array:
		for m: Variant in marks:
			if m is Dictionary and m.get("pos") is Array and (m.pos as Array).size() == 3:
				var copy: Dictionary = (m as Dictionary).duplicate(true)
				copy["pos"] = Vector3i(JsonUtil.int_or(m.pos[0], 0), JsonUtil.int_or(m.pos[1], 0), JsonUtil.int_or(m.pos[2], 0))
				s.markers.append(copy)
	return s


## The block a palette entry places: an item's block, or with "@k" the k-th of its run. -1 if none.
static func _palette_block(entry: String, registry: ItemRegistry) -> int:
	var parts := entry.split("@")
	if entry == "bed_head":
		return BlockLibrary.BED_HEAD  # (no item: the other half of a bed)
	if entry == "water":
		return TerrainGenerator.WATER  # (no item: a fountain's basin)
	if entry == "farmland_wet":
		return Farming.FARMLAND_WET  # (no item: made with a hoe)
	var block := registry.block_id(parts[0])
	if Farming.is_crop(block) and parts.size() == 2 and parts[1].is_valid_int():
		return block + clampi(parts[1].to_int(), 0, Farming.STAGES - 1)  # (how far it has grown)
	if block < 0 or parts.size() == 1:
		return block
	var k := parts[1].to_int() if parts[1].is_valid_int() else -1
	if parts.size() != 2 or k < 0 or k >= int(BlockLibrary.RUNS.get(block, 1)):
		return -1
	return block + k


## This structure turned a quarter turn (its x and z swapped, so it runs the other way), with
## everything that faces a way turned to match. Its id, name and markers come along.
func turned() -> Structure:
	var s := Structure.new()
	s.id = id
	s.name_key = name_key
	s.size = Vector3i(size.z, size.y, size.x)
	s.embedded = embedded
	s.overlay = overlay
	for p: Vector3i in blocks:
		s.blocks[Vector3i(p.z, p.y, p.x)] = turned_block(int(blocks[p]))
	for p: Vector3i in carve:
		s.carve[Vector3i(p.z, p.y, p.x)] = true
	for m in markers:
		var copy: Dictionary = m.duplicate(true)
		var pos: Vector3i = m.pos
		copy["pos"] = Vector3i(pos.z, pos.y, pos.x)
		if m.get("wall") is Array and (m.wall as Array).size() == 3:
			copy["wall"] = [m.wall[2], m.wall[1], m.wall[0]]
		if m.get("cells") is Array:
			copy["cells"] = (m.cells as Array).map(func(c: Variant) -> Variant:
				return [c[2], c[1], c[0]] if c is Array and (c as Array).size() == 3 else c)
		s.markers.append(copy)
	return s


## This structure seen in a mirror: x runs the other way (S5-4). Blocks and markers' places only.
func mirrored() -> Structure:
	var s := Structure.new()
	s.id = id
	s.name_key = name_key
	s.size = size
	s.embedded = embedded
	s.overlay = overlay
	for p: Vector3i in blocks:
		var b := int(blocks[p])
		var start := BlockLibrary.run_start(b)
		if int(BlockLibrary.RUNS.get(start, 1)) == 4 and b - start < 2:
			b = start + 1 - (b - start)  # what faced +x faces -x
		s.blocks[Vector3i(size.x - 1 - p.x, p.y, p.z)] = b
	for p: Vector3i in carve:
		s.carve[Vector3i(size.x - 1 - p.x, p.y, p.z)] = true
	for m in markers:
		var copy: Dictionary = m.duplicate(true)
		var pos: Vector3i = m.pos
		copy["pos"] = Vector3i(size.x - 1 - pos.x, pos.y, pos.z)
		s.markers.append(copy)
	return s


## Block `id` with its x and z swapped: a stair, ladder or door facing +x faces +z and so on; a fence
## or gate along x runs along z.
static func turned_block(id: int) -> int:
	var start := BlockLibrary.run_start(id)
	match int(BlockLibrary.RUNS.get(start, 1)):
		4:
			return start + ((id - start) ^ 2)  # +x <-> +z, -x <-> -z
		2:
			return start + 1 - (id - start)
	return id

## Block id at local position `p` (air outside the structure or where it has nothing).
func block_at(p: Vector3i) -> int:
	return int(blocks.get(p, 0))


## Markers of one type ("chest", "note", ...).
func markers_of(type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in markers:
		if m.get("type") == type:
			out.append(m)
	return out


## A short fingerprint of the blocks, so a test notices any change to the data (which changes worlds).
func fingerprint() -> String:
	var keys := blocks.keys()
	keys.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a.y < b.y or (a.y == b.y and (a.z < b.z or (a.z == b.z and a.x < b.x))))
	var parts := PackedStringArray()
	for k: Vector3i in keys:
		parts.append("%d,%d,%d:%d" % [k.x, k.y, k.z, blocks[k]])
	var carved := carve.keys()  # (none in older structures: their fingerprints stay the same)
	carved.sort()
	for k: Vector3i in carved:
		parts.append("%d,%d,%d:_" % [k.x, k.y, k.z])
	return ";".join(parts).md5_text().substr(0, 12)
