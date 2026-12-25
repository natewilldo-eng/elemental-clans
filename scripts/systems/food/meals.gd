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


## S7-22, S8-6: what is heard and seen while eating `item`, and when: [seconds, "bite", "chew", "sip" or "swallow"]. Nobody chews
## like a clock, so they are not evenly apart; a snack is soon gone.
static func moments(item: String) -> Array:
	if is_drink(item):
		return [[0.25, "sip"], [0.7, "swallow"], [1.2, "sip"], [1.7, "swallow"]]
	if fill(item) <= 10.0:
		return [[0.15, "bite"], [0.56, "chew"], [0.98, "swallow"]]
	return [[0.2, "bite"], [0.68, "chew"], [1.04, "chew"], [1.52, "bite"], [2.02, "chew"], [2.44, "swallow"]]


## How long eating `item` takes (seconds).
static func eat_seconds(item: String) -> float:
	return moments(item).back()[0] + 0.22


## How far the hand nods up to the mouth `at` seconds into eating `item`, 0..1: well up for a bite or a sip, hardly for a chew.
static func nod(item: String, at: float) -> float:
	var up := 0.0
	for m: Array in moments(item):
		var far := (at - float(m[0])) / 0.13
		up = maxf(up, exp(-far * far) * (1.0 if m[1] == "bite" or m[1] == "sip" else 0.15))
	return up


## How much of `item` is left in the hand after `at` seconds, 1 to a third: each bite takes some.
static func left(item: String, at: float) -> float:
	var bites := moments(item).filter(func(m: Array) -> bool: return m[1] == "bite")
	var gone := bites.filter(func(m: Array) -> bool: return at >= float(m[0])).size()
	return 1.0 - 0.6 * gone / (bites.size() + 1.0)


## What it is like to bite on: "crisp" (a crust, leaves) or "soft".
static func feel(item: String) -> String:
	return "crisp" if str(_food(item).get("feel", "")) == "crisp" else "soft"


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
