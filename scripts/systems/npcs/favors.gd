class_name Favors
extends RefCounted
## S6-9: the small favors the people of a village ask, one at a time, and how a village changes as it is helped
## (data/favors.json). Pure functions: which favor comes when follows from the seed and how many were done before, so
## every PC knows it from that number alone. Main thread only.

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file("res://data/favors.json")
		if d is Dictionary:
			_data = d
		else:
			push_error("Favors: cannot read data/favors.json")
	return _data


## Favor number `n` (from 0) of the village `p` (a Regions place): {who: which villager, item, count, words (how people say that), ask, thanks,
## gift: {item, count}}. Nobody asks twice in a row, nor the same thing.
static func favor(world_seed: int, p: Dictionary, n: int) -> Dictionary:
	var c: Vector2i = p.center
	var people := Villages.people_count(world_seed, c)
	var first := int(TerrainGenerator.roll(world_seed ^ 0xfa7012, c.x, c.y) * people)
	var who := (first + n) % people
	var list: Array = data().favors[Villages.work_of(p.biome, who)]
	var from := int(TerrainGenerator.roll(world_seed ^ (0xfa7013 + who * 7), c.x, c.y) * list.size())
	@warning_ignore("integer_division")
	var one: Dictionary = list[(from + n / people) % list.size()]
	var gifts: Array = data().gifts
	var gift: Dictionary = gifts[(int(TerrainGenerator.roll(world_seed ^ 0xfa7014, c.x, c.y) * gifts.size()) + n * 5) % gifts.size()]
	return {"who": who, "item": str(one.item), "count": int(one.count), "words": str(one.words), "ask": str(one.ask), "thanks": str(one.thanks),
		"gift": {"item": str(gift.item), "count": int(gift.count)}}


## How many of the stages of a village that has `points` are reached.
static func stage(points: int) -> int:
	return (data().stages as Array).filter(func(s: Dictionary) -> bool: return points >= int(s.at)).size()


## What stage `i` adds to a village's square: {cell from its middle (y 1 stands on the ground): block}. Kept off the
## ways people walk (tests/test_favors.gd).
static func decorations(i: int) -> Dictionary:
	var out := {}
	match str((data().stages as Array)[i].what):
		"sign":
			out[SIGN_AT] = BlockLibrary.SIGN + 3
		"flowers":
			for at: Vector2i in [Vector2i(3, -4), Vector2i(4, -4), Vector2i(4, -3), Vector2i(-4, 3), Vector2i(-4, 4), Vector2i(-3, 4)]:
				out[Vector3i(at.x, 0, at.y)] = TerrainGenerator.GRASS
				out[Vector3i(at.x, 1, at.y)] = TerrainGenerator.FLOWER
		"stall":
			for x: int in [-6, -3]:
				for z: int in [-4, -2]:
					for y in [1, 2]:
						out[Vector3i(x, y, z)] = BlockLibrary.FENCE
			for x in range(-6, -2):
				for z in range(-4, -1):
					out[Vector3i(x, 3, z)] = BlockLibrary.PLANK_SLAB
			for x: int in [-5, -4]:
				out[Vector3i(x, 1, -3)] = BlockLibrary.TABLE
			out[Vector3i(-5, 2, -3)] = BlockLibrary.RUG_RED
			out[Vector3i(-4, 2, -3)] = BlockLibrary.LANTERN
		"lamps":
			for at: Vector2i in [Vector2i(-6, -6), Vector2i(6, -6), Vector2i(6, 6), Vector2i(-6, 6)]:
				out[Vector3i(at.x, 1, at.y)] = BlockLibrary.SKYSTONE_LAMP
	return out


## Where the sign of thanks stands, from the middle.
const SIGN_AT := Vector3i(3, 1, 3)
