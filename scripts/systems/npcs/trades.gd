class_name Trades
extends RefCounted
## S8-1: what the people of a village swap (data/trades.json). Pure functions: who offers what on which day follows from
## the seed, so only what has been taken today is ever sent. Main thread only.

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file("res://data/trades.json")
		if d is Dictionary:
			_data = d
		else:
			push_error("Trades: cannot read data/trades.json")
	return _data


## How often each offer is made in a day.
static func times() -> int:
	return int(data().times)


## What person `who` of the village `p` (a Regions place) offers on day `day`: [{want, want_count, give, give_count}]. `stall`: the
## village has a market stall, and so one offer more. `work`: what they do, for a newcomer (VillageGrowth).
static func offers(world_seed: int, p: Dictionary, who: int, day: int, stall: bool, work: String = "") -> Array[Dictionary]:
	var c: Vector2i = p.center
	var all: Array = data().offers[work if work != "" else Villages.work_of(p.biome, who)]
	var order: Array = range(all.size())
	var luck: Array = order.map(func(i: int) -> float: return TerrainGenerator.roll(world_seed ^ (0x7ade01 + i * 193 + who * 7919), c.x + day * 131, c.y - day * 17))
	order.sort_custom(func(a: int, b: int) -> bool: return luck[a] < luck[b])
	var out: Array[Dictionary] = []
	for i: int in order:
		if out.size() >= int(data().shown) + (1 if stall else 0):
			break
		var o: Array = all[i]
		out.append({"want": str(o[0]), "want_count": int(o[1]), "give": str(o[2]), "give_count": int(o[3])})
	return out
