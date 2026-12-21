class_name Structure
extends RefCounted
## A hand-built structure (point of interest) loaded from data/structures/<id>.json:
##
##   size     [x, y, z] in blocks
##   palette  one character -> item id (data/items.json; the item's block_id is placed). "." is air.
##   layers   layers[y][z] is a string of size.x characters, from the floor (y = 0) up
##   markers  [{type, id, pos: [x, y, z], ...}] spots the game uses: "note", "chest", "npc_spot",
##            "memory_stone", "inscription". Extra keys (loot, title, text, wall) belong to the marker's type.
##
## Structures are part of the generated world (StructurePlacer, TerrainGenerator): every block of the
## structure's box is its block or air, the same on every PC, and none of it is stored as edits.

const DIR := "res://data/structures"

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
	var ids := {".": 0}
	for ch: Variant in palette:
		var block := registry.block_id(str(palette[ch]))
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
				if int(ids[ch]) != 0:
					s.blocks[Vector3i(x, y, z)] = int(ids[ch])
	s.embedded = d.get("embedded", false) == true
	var marks: Variant = d.get("markers", [])
	if marks is Array:
		for m: Variant in marks:
			if m is Dictionary and m.get("pos") is Array and (m.pos as Array).size() == 3:
				var copy: Dictionary = (m as Dictionary).duplicate(true)
				copy["pos"] = Vector3i(JsonUtil.int_or(m.pos[0], 0), JsonUtil.int_or(m.pos[1], 0), JsonUtil.int_or(m.pos[2], 0))
				s.markers.append(copy)
	return s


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
	return ";".join(parts).md5_text().substr(0, 12)
