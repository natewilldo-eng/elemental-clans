class_name BlockLightData
extends RefCounted
## Which blocks give real light at night, and how much (S4-12), from data/lights.json:
##
##   pool            how many real lights there are (given to the light blocks nearest the camera)
##   update_seconds  how often they are handed out again
##   reach           blocks from the camera beyond which no light is given
##   dusk_from, dusk_full, dawn_from, dawn_gone   hours: lights fade in at dusk, out at dawn
##   lights          item id -> {range (blocks), energy, color [r, g, b], height (above the block's bottom)}
##
##   var data := BlockLightData.load_file(registry)
##   data.kinds[block_id]   {range, energy, color: Color, height}
##   data.strength_at(20.0) 1.0 (night), 0.0 by day

const PATH := "res://data/lights.json"

var pool := 12
var update_seconds := 0.25
var reach := 48.0
var dusk_from := 17.5
var dusk_full := 19.0
var dawn_from := 5.0
var dawn_gone := 6.5
## Block id -> {range: float, energy: float, color: Color, height: float}.
var kinds: Dictionary = {}


## Loads data/lights.json. Items it names that are not blocks are left out (with an error).
static func load_file(registry: ItemRegistry, path: String = PATH) -> BlockLightData:
	var d: Variant = JsonUtil.read_file(path)
	return from_dict(d if d is Dictionary else {}, registry)


static func from_dict(d: Dictionary, registry: ItemRegistry) -> BlockLightData:
	var out := BlockLightData.new()
	out.pool = clampi(JsonUtil.int_or(d.get("pool"), out.pool), 0, 64)
	out.update_seconds = maxf(0.05, _num(d.get("update_seconds"), out.update_seconds))
	out.reach = maxf(1.0, _num(d.get("reach"), out.reach))
	out.dusk_from = _num(d.get("dusk_from"), out.dusk_from)
	out.dusk_full = maxf(out.dusk_from + 0.01, _num(d.get("dusk_full"), out.dusk_full))
	out.dawn_from = _num(d.get("dawn_from"), out.dawn_from)
	out.dawn_gone = maxf(out.dawn_from + 0.01, _num(d.get("dawn_gone"), out.dawn_gone))
	var lights: Variant = d.get("lights", {})
	if lights is Dictionary:
		for item: Variant in lights:
			var block := registry.block_id(str(item))
			var l: Variant = lights[item]
			if block < 0 or not l is Dictionary:
				push_warning("BlockLightData: '%s' is not a block" % item)
				continue
			var c: Variant = l.get("color", [1, 1, 1])
			var color := Color(_num(c[0], 1.0), _num(c[1], 1.0), _num(c[2], 1.0)) if c is Array and (c as Array).size() == 3 else Color.WHITE
			var one := {"range": maxf(0.5, _num(l.get("range"), 6.0)), "energy": maxf(0.0, _num(l.get("energy"), 1.0)),
				"color": color, "height": _num(l.get("height"), 0.5)}
			for i: int in BlockLibrary.RUNS.get(block, 1):  # (whichever way it faces)
				if not FestiveShapes.is_tree(block) or i & int(Christmas.TRIMMINGS.string_lights):  # (S6-10: a tree with lights on)
					out.kinds[block + i] = one
	return out


## How strong lights are at hour `h`: 0 by day, rising from dusk_from to 1 at dusk_full, 1 all night,
## falling from dawn_from to 0 at dawn_gone.
func strength_at(h: float) -> float:
	if h >= dusk_from:
		return clampf((h - dusk_from) / (dusk_full - dusk_from), 0.0, 1.0)
	if h < dawn_from:
		return 1.0
	return clampf(1.0 - (h - dawn_from) / (dawn_gone - dawn_from), 0.0, 1.0)


## True if block `id` gives light.
func gives_light(id: int) -> bool:
	return kinds.has(id)


static func _num(v: Variant, fallback: float) -> float:
	return float(v) if v is float or v is int else fallback
