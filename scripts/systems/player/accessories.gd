class_name Accessories
extends RefCounted
## S5-19: the things a player can wear (data/accessories.json): what there is, where each is worn and the boxes
## it is made of. They can only be won by finishing real-world tasks (RewardSync): they are not items, so they
## can never be found, crafted, traded or dropped. (S7-0: one with a "from" is no prize: it is given for something in the
## world, such as the Christmas sleigh.) Who owns what is in AccessoryStore.

const PATH := "res://data/accessories.json"
## One thing is worn in each.
const SLOTS: Array[String] = ["head", "face", "neck", "back", "badge", "belt"]
const BOX_NUMBERS := 9
## How a prize message names an accessory rather than an item: "wear:<id>".
const PRIZE_PREFIX := "wear:"
## How a pack is named among what somebody wears.
const PACK_PREFIX := "pack:"

static var _all: Dictionary = {}
static var _packs: Dictionary = {}
static var _gear: Dictionary = {}


## Every accessory: id -> {id, slot, boxes: [{on, size, at, color}]}, in the file's order.
static func all() -> Dictionary:
	if _all.is_empty():
		_all = read(JsonUtil.read_file(PATH))
	return _all


## Those that are won with tasks.
static func prizes() -> Array:
	return all().keys().filter(func(id: String) -> bool: return all()[id].from == "")


## S6-13: the packs that give room (items, not won), as they look on a back: item -> {id, slot, boxes}.
static func packs() -> Dictionary:
	if _packs.is_empty():
		_packs = read(JsonUtil.read_file(PATH), "packs")
	return _packs


## S16-1: what the people of the world wear for their trade ("gear"): never a player's.
static func gear() -> Dictionary:
	if _gear.is_empty():
		_gear = read(JsonUtil.read_file(PATH), "gear")
	return _gear


## Where accessory or gear `id` is worn ("" for a pack).
static func slot_of(id: String) -> String:
	return str(all().get(id, gear().get(id, {})).get("slot", ""))


## The boxes of accessory, gear or pack `id`.
static func boxes_of(id: String) -> Array:
	if gear().has(id):
		return gear()[id].boxes
	return (all().get(id, packs().get(id.trim_prefix(PACK_PREFIX) if id.begins_with(PACK_PREFIX) else "", {})) as Dictionary).get("boxes", [])


## `worn` as others see it, with the pack `bag` on (unless something else that was won is on the back).
static func with_pack(worn: Array[String], bag: Variant) -> Array[String]:
	if bag is String and packs().has(bag) and not worn.any(func(id: String) -> bool: return all().get(id, {}).get("slot") == "back"):
		worn.append(PACK_PREFIX + bag)
	return worn


## The usable accessories (or `list`: "packs") in `raw` (the file's content).
static func read(raw: Variant, list: String = "accessories") -> Dictionary:
	var out := {}
	if not raw is Dictionary or not raw.get(list) is Array:
		return out
	for a: Variant in raw[list]:
		if not a is Dictionary or not a.get("id") is String or not a.get("slot") in SLOTS or not a.get("boxes") is Array:
			continue
		var boxes: Array = []
		for b: Variant in a.boxes:
			if not b is Array or (b as Array).size() != BOX_NUMBERS + 1 or not b[0] in ["head", "body"]:
				continue
			var n: Array = (b as Array).slice(1)
			if n.all(func(v: Variant) -> bool: return v is float or v is int):
				boxes.append({"on": b[0], "size": Vector3(n[0], n[1], n[2]), "at": Vector3(n[3], n[4], n[5]), "color": Color(n[6], n[7], n[8])})
		if not boxes.is_empty():
			out[a.id] = {"id": a.id, "slot": a.slot, "boxes": boxes, "from": str(a.get("from", ""))}
	return out


static func name_of(id: String) -> String:
	return Strings.t("wear.%s" % id)


## The real accessories in `v`, each once.
static func clean(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for id: Variant in v:
			if id is String and all().has(id) and not out.has(id):
				out.append(id)
	return out


## What can be worn together of `v`: real accessories, the last one of each slot.
static func clean_worn(v: Variant) -> Array[String]:
	var by_slot := {}
	for id in clean(v):
		by_slot[all()[id].slot] = id
	var out: Array[String] = []
	for slot in SLOTS:
		if by_slot.has(slot):
			out.append(by_slot[slot])
	return out
