class_name Meals
extends RefCounted
## S7-5: what eating does (data/foods.json). Pure functions; FoodSync is the host doing it. A dish helps for a while;
## everything that can be eaten also fills the stomach (S7-20, Hunger).

const PATH := "res://data/foods.json"
## What a dish can give for a while.
const EFFECTS: Array[String] = ["quick", "warm"]
const LONGEST := 1800.0
## A dish is left alone while this share of what it gives is still there.
const STILL_THERE := 0.8

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.parse(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"foods": {}}
	return _data


static func ids() -> Array:
	return (data().foods as Dictionary).keys()


static func is_food(item: String) -> bool:
	return (data().foods as Dictionary).has(item)


## True for whatever can be eaten: the dishes, and what is eaten just as it is (berries).
static func can_eat(item: String) -> bool:
	return is_food(item) or _raw().has(item)


## How much of a stomach (Hunger.FULL) `item` fills.
static func fill(item: String) -> float:
	return clampf(float(JsonUtil.int_or(_food(item).get("fill"), 0)), 0.0, Hunger.FULL)


static func _raw() -> Dictionary:
	var r: Variant = data().get("raw")
	return r if r is Dictionary else {}


## S7-22: how long eating `item` takes (seconds): a snack is soon gone.
static func eat_seconds(item: String) -> float:
	return 1.0 if fill(item) <= 10.0 else 1.7


## True for what is drunk, not chewed.
static func is_drink(item: String) -> bool:
	return look(item).in == "cup"


## Half hearts that `item` gives back at once.
static func hearts(item: String) -> int:
	return clampi(JsonUtil.int_or(_food(item).get("hearts"), 0), 0, Hearts.MAX)


## How many seconds of `effect` there are in `item`.
static func seconds(item: String, effect: String) -> float:
	return clampf(float(JsonUtil.int_or(_food(item).get(effect), 0)), 0.0, LONGEST)


## What is left (effect -> seconds) after eating `item` with `left` still there: the longer of the two, never the sum.
static func after(item: String, left: Dictionary) -> Dictionary:
	var out := left.duplicate()
	for effect in EFFECTS:
		var s := maxf(seconds(item, effect), float(left.get(effect, 0.0)))
		if s > 0.0:
			out[effect] = s
	return out


## True if eating `item` would do something for someone with `left` and `points` half hearts (hearts count only if `mortal`:
## not in a Peaceful world).
static func would_help(item: String, left: Dictionary, points: int, mortal: bool) -> bool:
	if mortal and hearts(item) > 0 and points < Hearts.MAX:
		return true
	return EFFECTS.any(func(e: String) -> bool: return seconds(item, e) > 0.0 and float(left.get(e, 0.0)) < seconds(item, e) * STILL_THERE)


## Walking and running go this many times as fast with `left`.
static func speed(left: Dictionary) -> float:
	return _number(data().get("quick"), 1.0, 1.5) if float(left.get("quick", 0.0)) > 0.0 else 1.0


## Hearts come back this many times as fast for someone who is warm.
static func warm_refill() -> float:
	return _number(_warm().get("refill"), 1.0, 5.0)


## The dark mist wears someone who is warm down at this many times its pace.
static func warm_mist() -> float:
	return _number(_warm().get("mist"), 0.0, 1.0)


## "Quick feet for 4 minutes, 1 heart back": what `item` does, for the player.
static func line(item: String) -> String:
	var parts := PackedStringArray()
	var f := fill(item)
	if f > 0.0:
		parts.append(Strings.t("meal.fill.little" if f <= 10.0 else "meal.fill.some" if f < 35.0 else "meal.fill.well"))
	for effect in EFFECTS:
		var s := seconds(item, effect)
		if s > 0.0:
			parts.append(Strings.t("meal.%s" % effect, {"minutes": roundi(s / 60.0)}))
	var h := hearts(item)
	if h > 0:
		parts.append(Strings.t("meal.half_heart" if h == 1 else "meal.heart" if h == 2 else "meal.hearts", {"hearts": h / 2}))
	return ", ".join(parts)


## How `item` is drawn: {in, color: Color, bits: Color or null}.
static func look(item: String) -> Dictionary:
	var l: Variant = _food(item).get("look")
	var d: Dictionary = l if l is Dictionary else {}
	return {"in": str(d.get("in", "bowl")), "color": _color(d.get("color"), Color(0.8, 0.6, 0.4)), "bits": _color(d.get("bits"), null)}


static func _food(item: String) -> Dictionary:
	var f: Variant = (data().foods as Dictionary).get(item, _raw().get(item))
	return f if f is Dictionary else {}


static func _warm() -> Dictionary:
	var w: Variant = data().get("warm")
	return w if w is Dictionary else {}


static func _number(v: Variant, least: float, most: float) -> float:
	return clampf(float(v), least, most) if v is float or v is int else 1.0


static func _color(v: Variant, other: Variant) -> Variant:
	return Color(float(v[0]), float(v[1]), float(v[2])) if v is Array and (v as Array).size() == 3 else other
