class_name JeepRules
extends RefCounted
## S5-14: the jeep's numbers (data/jeep.json), what mending it takes, and where a world's one jeep stands
## at first: in the plaza of the nearest old city, or by the ruined library in worlds from before Ruinwood.

const PATH := "res://data/jeep.json"
const DEFAULTS := {"speed": 11.0, "road_speed": 14.0, "reverse_speed": 4.5, "accelerate": 6.0, "coast": 5.0,
	"brake": 18.0, "turn": 1.9, "wade": 0.35}
## Mending needs at least something, whatever the file says.
const DEFAULT_PARTS := {"planks": 8}

var numbers: Dictionary = DEFAULTS.duplicate()
## Item id -> how many mending it takes in all.
var parts: Dictionary = DEFAULT_PARTS.duplicate()


static func load_file(registry: ItemRegistry = null) -> JeepRules:
	return from_dict(JsonUtil.read_file(PATH), registry)


## Anything missing or unusable keeps its default. Parts not in `registry` (if given) are left out: they
## could never be found.
static func from_dict(raw: Variant, registry: ItemRegistry = null) -> JeepRules:
	var r := JeepRules.new()
	if not raw is Dictionary:
		return r
	for k: String in DEFAULTS:
		var v: Variant = raw.get(k)
		if (v is float or v is int) and float(v) > 0.0 and float(v) <= 40.0:
			r.numbers[k] = float(v)
	if raw.get("parts") is Dictionary:
		var found := {}
		for item: Variant in raw.parts:
			var n := JsonUtil.int_or(raw.parts[item], 0)
			if item is String and n > 0 and (registry == null or registry.has_item(item)):
				found[item] = n
		if not found.is_empty():
			r.parts = found
	return r


func num(key: String) -> float:
	return float(numbers[key])


## What is still to be put in, given what has been (`given`: item -> count): item -> count.
func missing(given: Dictionary) -> Dictionary:
	var out := {}
	for item: String in parts:
		var left := int(parts[item]) - int(given.get(item, 0))
		if left > 0:
			out[item] = left
	return out


func is_mended(given: Dictionary) -> bool:
	return missing(given).is_empty()


## Takes from `inv` whatever it has of the missing parts and adds it to `given`. Returns what was taken.
func put_in(given: Dictionary, inv: Inventory) -> Dictionary:
	var out := {}
	var need := missing(given)
	for item: String in need:
		var n := mini(int(need[item]), inv.count(item))
		if n > 0 and inv.remove(item, n):
			given[item] = int(given.get(item, 0)) + n
			out[item] = n
	return out


## `given` as read from a save or the network, with only real parts and never more than needed.
func clean_parts(d: Variant) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for item: String in parts:
			var n := clampi(JsonUtil.int_or(d.get(item), 0), 0, int(parts[item]))
			if n > 0:
				out[item] = n
	return out


## Where the jeep of world `world_seed` stands at first: {pos: Vector3 (the ground under its middle), yaw}.
## `motion` knows the blocks (JeepMotion).
static func home(world_seed: int, motion: JeepMotion) -> Dictionary:
	var c := _home_center(world_seed)
	# In the plaza, between the fountain and the south wall; else the nearest level spot around.
	var first := Vector2(c) + Vector2(0.0, 6.5)
	var spot := _spot_at(world_seed, motion, first, PI / 2.0)
	if not spot.is_empty():
		return spot
	for r in range(6, 60, 3):
		for i in 16:
			var a := TAU * i / 16.0
			for yaw: float in [0.0, PI / 2.0]:
				spot = _spot_at(world_seed, motion, Vector2(c) + Vector2(cos(a), sin(a)) * r, yaw)
				if not spot.is_empty():
					return spot
	var y := TerrainGenerator.height_at(world_seed, c.x, c.y) + 1.0
	return {"pos": Vector3(c.x + 0.5, y + 1.0, c.y + 0.5), "yaw": 0.0}  # (it settles onto whatever is there)


static func _home_center(world_seed: int) -> Vector2i:
	if TerrainGenerator.version >= 6:
		var around := Vector2(TerrainGenerator.first_ruinwood_center(world_seed))
		var best := {}
		for reach: float in [150.0, 500.0, 1200.0]:
			for h: Dictionary in Ruins.hearts_near(world_seed, around, reach):
				if best.is_empty() or Vector2(h.center).length() < Vector2(best.center).length():
					best = h
			if not best.is_empty():
				return best.center
	var far := Vector2i.ZERO
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		var c := p.center()
		var at := Vector2i(floori(c.x), floori(c.z))
		if p.id.contains("library"):
			return at
		if Vector2(at).length() > Vector2(far).length():
			far = at
	return far


## A level, dry, open place for it at `at` facing `yaw`, or {}.
static func _spot_at(world_seed: int, motion: JeepMotion, at: Vector2, yaw: float) -> Dictionary:
	var x := floori(at.x) + 0.5
	var z := floori(at.y) + 0.5
	for up in [1.0, 2.0]:  # (ground, or paving laid on it)
		var pos := Vector3(x, TerrainGenerator.height_at(world_seed, floori(x), floori(z)) + up, z)
		var g := motion.ground(pos, yaw)
		if g.ok and g.depth == 0 and g.level and absf(g.y - pos.y) < 0.01:
			return {"pos": pos, "yaw": yaw}
	return {}
