class_name Digging
extends RefCounted
## S4-3: how long breaking a block takes, from data/digging.json, and how much a held tool speeds it
## up (a pickaxe, axe or shovel: "dig" in data/items.json). Tools wear with use (S6-2, Inventory.wear). Pure data: the
## BlockInteractor times the hold, and BuildingController (host) checks nobody breaks faster.

## Tool kinds a dig tool can be.
const KINDS := ["pick", "axe", "shovel", "sickle", "hammer", "hoe", "can", "staff", "fan"]

var registry: ItemRegistry
## Seconds by hand and tool kind for blocks with no entry.
var default_seconds := 0.5
var default_kind := ""
## Item id -> [seconds by hand, tool kind].
var blocks: Dictionary = {}


static func load_file(p_registry: ItemRegistry, path: String = "res://data/digging.json") -> Digging:
	var d := Digging.new()
	d.registry = p_registry
	var data: Variant = JsonUtil.read_file(path)
	if not data is Dictionary:
		push_error("Digging: cannot read %s" % path)
		return d
	var def: Variant = data.get("default")
	if def is Array and def.size() == 2:
		d.default_seconds = maxf(float(def[0]), 0.0)
		d.default_kind = str(def[1]) if def[1] in KINDS else ""
	var list: Variant = data.get("blocks")
	if list is Dictionary:
		for item in list:
			var v: Variant = list[item]
			if v is Array and v.size() == 2 and (v[0] is float or v[0] is int):
				d.blocks[str(item)] = [maxf(float(v[0]), 0.0), str(v[1]) if v[1] in KINDS else ""]
	return d


## The item a block is listed under: its own item, or for the half of something two blocks big
## that has none (a bed's head, a door's upper half), the whole thing's item.
func item_of(block_id: int) -> String:
	if block_id == BlockLibrary.BED_HEAD:
		block_id = BlockLibrary.BED
	elif BlockLibrary.is_door_top(block_id):
		block_id = BlockLibrary.DOOR
	return registry.item_for_block(BlockLibrary.item_block(block_id))


## [seconds by hand, tool kind] for block `block_id`.
func entry(block_id: int) -> Array:
	return blocks.get(item_of(block_id), [default_seconds, default_kind])


## Seconds to break block `block_id` holding `tool_item` ("" or any item that is not the right tool:
## by hand).
func seconds_for(block_id: int, tool_item: String) -> float:
	var e := entry(block_id)
	var speed := 1.0
	if e[1] != "" and registry.dig_kind(tool_item) == e[1]:
		speed = maxf(registry.dig_speed(tool_item), 1.0)
	return float(e[0]) / speed


## Seconds to break block `block_id` with what is in slot `i` of `inv`, as worn and as enchanted as it is.
func slot_seconds(block_id: int, inv: Inventory, i: int) -> float:
	var item := inv.working_item(i) if inv != null else ""
	var secs := seconds_for(block_id, item)
	return secs / Enchantments.speed(inv.enchantments(i)) if fits(block_id, item) else secs


## True if `tool_item` is the right kind of tool for block `block_id`: breaking it wears the tool.
func fits(block_id: int, tool_item: String) -> bool:
	var kind := registry.dig_kind(tool_item)
	return kind != "" and entry(block_id)[1] == kind


## The shortest time anyone with inventory `inv` could break `block_id` in, with the best tool they
## carry (used when it is not known which slot they have picked).
func best_seconds(block_id: int, inv: Inventory) -> float:
	var best := seconds_for(block_id, "")
	if inv == null:
		return best
	for i in inv.slot_count():
		best = minf(best, slot_seconds(block_id, inv, i))
	return best
