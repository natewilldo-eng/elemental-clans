class_name Enchantments
extends RefCounted
## S6-3: what tools can be enchanted with (data/enchantments.json). A tool's enchantments sit in its inventory slot as
## "ench": {id: rank}. Pure functions; EnchantSync does the enchanting.
##   swift        breaks its blocks faster
##   lasting      wears more slowly
##   mending      mends itself while it is carried
##   glowing      shines round whoever carries it, like a Lamp Charm (CharmSync)
##   everlasting  never wears out; cannot be chosen, only comes along now and then

const PATH := "res://data/enchantments.json"
const ROMAN := ["", " I", " II", " III", " IV", " V"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Enchantments: cannot read %s" % PATH)
	return _data


static func all() -> Dictionary:
	return data().enchantments


## The ones a player can choose, in the order of the data.
static func choices() -> Array[String]:
	var out: Array[String] = []
	for id: String in all():
		if not all()[id].get("gift", false):
			out.append(id)
	return out


## `d` with only enchantments and ranks that exist.
static func clean(d: Variant) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for id: String in all():
			var rank := clampi(JsonUtil.int_or(d.get(id), 0), 0, max_rank(id))
			if rank > 0:
				out[id] = rank
	return out


static func max_rank(id: String) -> int:
	return (all()[id].costs as Array).size() if all().has(id) else 0


## The points the next rank of `id` costs on a tool with `have`, or -1 if there is none, or it cannot be chosen.
static func next_cost(have: Dictionary, id: String) -> int:
	var rank := int(have.get(id, 0))
	return int(all()[id].costs[rank]) if id in choices() and rank < max_rank(id) else -1


## How much `id` does on a tool with `have` (0.0: not on it).
static func strength(have: Dictionary, id: String) -> float:
	return int(have.get(id, 0)) * float(all()[id].amount) if have.has(id) else 0.0


## How many times faster a tool with `have` breaks its blocks.
static func speed(have: Dictionary) -> float:
	return 1.0 + strength(have, "swift")


## How likely one use wears a tool with `have`.
static func wear_chance(have: Dictionary) -> float:
	return 0.0 if have.has("everlasting") else 1.0 / (1.0 + strength(have, "lasting"))


## How likely the gift comes along after `without` times of enchanting that did not bring it.
static func gift_chance(without: int, in_grove: bool) -> float:
	return minf(float(data().gift_chance) * (without + 1) * (2.0 if in_grove else 1.0), 1.0)


## "Swift II", "Glowing" (one with a single rank has no number).
static func name_of(id: String, rank: int) -> String:
	return _named("enchant.name.", id) + (str(ROMAN[clampi(rank, 0, ROMAN.size() - 1)]) if max_rank(id) > 1 else "")


static func what_it_does(id: String) -> String:
	return _named("enchant.does.", id)


## Everything on a tool with `have`, as one line.
static func line(have: Dictionary) -> String:
	return ", ".join(have.keys().map(func(id: String) -> String: return name_of(id, int(have[id]))))


static func _named(prefix: String, id: String) -> String:
	return Strings.t(prefix + id)
