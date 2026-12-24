class_name JeepPaints
extends RefCounted
## S5-38: the colours a mended jeep can be painted (data/jeep_paints.json). Each is won by finishing real-world tasks
## (RewardSync) or by solving memory stones (MemorySync), and then stays that player's (AccessoryStore): paint is never used up. "" is the jeep's own green,
## which nobody has to win.

const PATH := "res://data/jeep_paints.json"
## How a prize message names a paint: "paint:<id>".
const PRIZE_PREFIX := "paint:"

static var _all: Dictionary = {}
static var _steps: Array[int] = []


## Every paint: id -> Color, in the file's order.
static func all() -> Dictionary:
	if _all.is_empty():
		_all = read(JsonUtil.read_file(PATH))
	return _all


## The usable paints in `raw` (the file's content).
static func read(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary and raw.get("paints") is Array:
		for p: Variant in raw.paints:
			if p is Dictionary and p.get("id") is String and p.id != "" and p.get("color") is String and Color.html_is_valid(p.color):
				out[p.id] = Color.html(p.color)
	return out


## How many memory stones have to be solved for each paint they win, smallest first.
static func verse_steps() -> Array[int]:
	if _steps.is_empty():
		var raw: Variant = JsonUtil.read_file(PATH)
		if raw is Dictionary and raw.get("verses") is Array:
			for n: Variant in raw.verses:
				if JsonUtil.int_or(n, 0) > 0:
					_steps.append(JsonUtil.int_or(n, 0))
		_steps.sort()
	return _steps


## How many paints solving `verses` memory stones is worth.
static func won_by_verses(verses: int) -> int:
	return verse_steps().filter(func(n: int) -> bool: return n <= verses).size()


## The colour of paint `id`, or `plain` if it is "" or not one.
static func color_of(id: String, plain: Color) -> Color:
	return all().get(id, plain)


static func name_of(id: String) -> String:
	return Strings.t("paint.%s" % (id if id != "" else "plain"))


## `v` if it is a paint, else "".
static func clean(v: Variant) -> String:
	return v if v is String and all().has(v) else ""


## The real paints in `v`, each once.
static func clean_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for id: Variant in v:
			if clean(id) != "" and not out.has(id):
				out.append(id)
	return out
