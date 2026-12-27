class_name ItemRegistry
extends RefCounted
## Item definitions loaded from data/items.json. Item ids are lowercase strings.
## Items with a "block_id" are placeable blocks (that id is what WorldEditLog stores); items with a
## "tool" are elemental tools (ElementSync); items with "dig" ({kind, speed}) are pickaxes, axes and
## shovels that break their kind of block faster (S4-3, Digging); they wear out after "uses" blocks and are mended
## with what "mend" says (S6-2).

## Kinds of elemental tool an item can be ("tool" in data/items.json).
const TOOL_KINDS := ["air", "light", "updraft", "bell"]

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
					"bonus_drop": _bonus(def.get("bonus_drop")),
					"gives": str(def.get("gives", "")),
					"tool": str(def.get("tool", "")) if def.get("tool") in TOOL_KINDS else "",
					"dig_kind": _dig_kind(def.get("dig")),
					"dig_speed": _dig_speed(def.get("dig")),
					"uses": clampi(JsonUtil.int_or(def.get("uses"), 0), 0, 100000),
					"mend": _mend(def.get("mend")),
					"room": clampi(JsonUtil.int_or(def.get("room"), 0), 0, Inventory.MAX_ROOM),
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


## The elemental tool an item is ("air", "light" or "updraft"), or "" for an ordinary item.
func tool_kind(id: String) -> String:
	return _items[id]["tool"] if _items.has(id) else ""


## The kind of block this item breaks faster ("pick", "axe" or "shovel"), or "" (S4-3).
func dig_kind(id: String) -> String:
	return _items[id]["dig_kind"] if _items.has(id) else ""


## How many times faster this item breaks its kind of block (1.0 for anything else).
func dig_speed(id: String) -> float:
	return _items[id]["dig_speed"] if _items.has(id) else 1.0


## S6-2: how many blocks this tool breaks before it is worn out, or 0 if it does not wear.
func uses(id: String) -> int:
	return _items[id]["uses"] if _items.has(id) else 0


## S6-13: how many slots this pack adds while it is worn, or 0 if it is no pack.
func room(id: String) -> int:
	return _items[id]["room"] if _items.has(id) else 0


## What mending this tool takes: {item: count}.
func mend_cost(id: String) -> Dictionary:
	return _items[id]["mend"] if _items.has(id) else {}


static func _mend(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for item: Variant in v:
			if item is String and JsonUtil.int_or(v[item], 0) > 0:
				out[item] = JsonUtil.int_or(v[item], 0)
	return out


static func _dig_kind(v: Variant) -> String:
	return str(v.get("kind")) if v is Dictionary and v.get("kind") in Digging.KINDS else ""


static func _dig_speed(v: Variant) -> float:
	if v is Dictionary and (v.get("speed") is float or v.get("speed") is int) and _dig_kind(v) != "":
		return clampf(float(v.get("speed")), 1.0, 100.0)
	return 1.0


## S8-12: what breaking this item's block gives: the item itself, or what it says in `gives` (coal ore gives coal).
func drop_of(id: String) -> String:
	var other: String = _items[id]["gives"] if _items.has(id) else ""
	return other if _items.has(other) else id


## Extra item breaking this item's block may give: {item, chance (0-1)}, or {} if none.
func bonus_drop(id: String) -> Dictionary:
	return _items[id]["bonus_drop"] if _items.has(id) else {}


## Item that drops/places for a block id, or "" if none.
func item_for_block(block_id_value: int) -> String:
	for id in _items:
		if _items[id]["block_id"] == block_id_value:
			return id
	return ""


static func _bonus(v: Variant) -> Dictionary:
	if v is Dictionary and v.get("item") is String:
		var chance: Variant = v.get("chance", 1.0)
		if chance is float or chance is int:
			return {"item": v["item"], "chance": clampf(float(chance), 0.0, 1.0)}
	return {}
