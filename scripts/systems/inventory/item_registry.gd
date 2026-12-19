class_name ItemRegistry
extends RefCounted
## Item definitions loaded from data/items.json. Item ids are lowercase strings.
## Items with a "block_id" are placeable blocks (that id is what WorldEditLog stores).

var _items: Dictionary = {}


static func load_file(path: String = "res://data/items.json") -> ItemRegistry:
	var data: Variant = JsonUtil.read_file(path)
	if not (data is Dictionary):
		push_error("ItemRegistry: cannot read %s" % path)
		return ItemRegistry.new()
	return from_dict(data)


static func from_dict(d: Dictionary) -> ItemRegistry:
	var reg := ItemRegistry.new()
	var items: Variant = d.get("items")
	if items is Dictionary:
		for id in items:
			var def: Variant = items[id]
			if id is String and def is Dictionary:
				reg._items[id] = {
					"name": str(def.get("name", id)),
					"max_stack": clampi(JsonUtil.int_or(def.get("max_stack"), 64), 1, 9999),
					"block_id": JsonUtil.int_or(def.get("block_id"), -1),
				}
	return reg


func has_item(id: String) -> bool:
	return _items.has(id)


func item_ids() -> Array:
	return _items.keys()


func display_name(id: String) -> String:
	return _items[id]["name"] if _items.has(id) else id


func max_stack(id: String) -> int:
	return _items[id]["max_stack"] if _items.has(id) else 1


## Block id for a placeable item, or -1.
func block_id(id: String) -> int:
	return _items[id]["block_id"] if _items.has(id) else -1


## Item that drops/places for a block id, or "" if none.
func item_for_block(block_id_value: int) -> String:
	for id in _items:
		if _items[id]["block_id"] == block_id_value:
			return id
	return ""
