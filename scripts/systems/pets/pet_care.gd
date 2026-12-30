class_name PetCare
extends RefCounted
## S6-5: how well a pet is looked after: three needs (food, company, a tidy coat), what it wears and how close it
## has grown to people. HOST only, pure logic: PetCareSync feeds it time and kindness and tells everyone.
##
## HARD RULE (with PetStateMachine): nothing here can hurt a pet or lose it.
##   * A need never falls under LOWEST, and one kind act always lifts it clear of WANTS.
##   * A pet nobody tends sees to itself: a need that has been low for SELF_CARE seconds goes back up to SELF_LEVEL.
##   * Only tick() moves the needs, and it is called only while the pet's person is in the world: time away
##     never counts. The bond only ever grows.

const PATH := "res://data/pet_care.json"
const NEEDS: Array[String] = ["food", "company", "coat"]
const SLOTS: Array[String] = ["neck", "head"]
const LOWEST := 0.15
## At or under this a pet shows that it would like some.
const WANTS := 0.35
## At or over this there is no more to do about it.
const PLENTY := 0.9
const SELF_CARE := 600.0
const SELF_LEVEL := 0.5
## What one stroke and one game give.
const STROKE := 0.3
const GAME := 0.45
## The bond: points for a whole need filled, and where each level begins.
const BOND_PER_NEED := 10.0
const LEVELS: Array[float] = [0.0, 10.0, 30.0, 70.0, 130.0]
const FRIEND := 1
const GOOD_FRIEND := 2   # brings you things it finds
const CLOSE_FRIEND := 3  # notices hidden things
const BEST_FRIEND := 4   # cheers up the pets around it
const MAX_BOND := 100000.0

var needs := {"food": 0.8, "company": 0.8, "coat": 0.8}
var bond := 0.0
## Slot -> the item id it wears there ("" none).
var worn := {"neck": "", "head": ""}
var _low_for := {"food": 0.0, "company": 0.0, "coat": 0.0}

static var _data: Dictionary = {}
static var _all_foods: Dictionary = {}


## data/pet_care.json.
static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		_data = d if d is Dictionary else {"minutes": {}, "foods": {}, "finds": {}, "wear": {}}
	return _data


## Time passes with its person in the world. `apart`: they are not near it. `wet`: how many times quicker its coat
## gets untidy (1 dry). `cheered`: a best friend is beside it, so it is never short of company.
func tick(delta: float, apart := false, wet := 1.0, cheered := false) -> void:
	if delta <= 0.0 or is_nan(delta):
		return
	var m: Dictionary = data().minutes
	_fall("food", delta / (60.0 * float(m.get("food", 60))))
	if cheered:
		needs.company = minf(needs.company + delta / 300.0, 1.0)
	else:
		_fall("company", delta / (60.0 * float(m.get("company_apart" if apart else "company", 60))))
	_fall("coat", delta * maxf(wet, 0.0) / (60.0 * float(m.get("coat", 60))))
	for n in NEEDS:
		_low_for[n] = _low_for[n] + delta if needs[n] <= WANTS else 0.0
		if _low_for[n] >= SELF_CARE:
			needs[n] = SELF_LEVEL
			_low_for[n] = 0.0


## S23-1: at home it is never short of anything: twenty pets are not twenty chores.
func settle() -> void:
	for n in NEEDS:
		needs[n] = maxf(needs[n], SELF_LEVEL)


func _fall(need: String, by: float) -> void:
	needs[need] = maxf(needs[need] - by, LOWEST)


## Somebody saw to `need`: it goes up by `amount` (and always clear of WANTS), and the bond grows by as much as was
## really needed, so doing it over and over is no use. Returns true if that made a new bond level.
func give(need: String, amount: float, liked := 1.0) -> bool:
	if not needs.has(need) or amount <= 0.0 or is_nan(amount):
		return false
	var before: float = needs[need]
	needs[need] = clampf(maxf(before + amount, WANTS + 0.15), LOWEST, 1.0)
	_low_for[need] = 0.0
	var was := level()
	bond = minf(bond + (needs[need] - before) * BOND_PER_NEED * liked, MAX_BOND)
	return level() > was


## What it would like now, the most wanted first.
func wants() -> Array[String]:
	var out: Array[String] = []
	out.assign(NEEDS.filter(func(n: String) -> bool: return needs[n] <= WANTS))
	out.sort_custom(func(a: String, b: String) -> bool: return needs[a] < needs[b])
	return out


func is_content() -> bool:
	return wants().is_empty()


## 0 (a new friend) to 4 (a best friend).
func level() -> int:
	var out := 0
	for i in LEVELS.size():
		if bond >= LEVELS[i]:
			out = i
	return out


## How much of its food `item` fills for a pet of `species` (0: it does not eat that).
static func food_value(species: PetSpecies, item: String) -> float:
	if is_favourite(species, item):
		return float(data().get("favourite", 0.7))
	return float((data().foods as Dictionary).get(item, 0.0))


static func is_favourite(species: PetSpecies, item: String) -> bool:
	return item != "" and item in favourites(species)


## What it loves best: its taming treats, or for one won over some other way its "favourite".
static func favourites(species: PetSpecies) -> Array[String]:
	if not species.treats.is_empty() or species.favourite == "":
		return species.treats
	return [species.favourite] as Array[String]


## True for food that may go in a bowl: anything some pet eats.
static func is_food(item: String) -> bool:
	if _all_foods.is_empty():
		for food: String in data().foods:
			_all_foods[food] = true
		for s: PetSpecies in PetSpecies.load_all().values():
			for food in favourites(s):
				_all_foods[food] = true
	return _all_foods.has(item)


## Where `item` is worn ("neck", "head"), or "" if a pet cannot wear it.
static func wear_slot(item: String) -> String:
	var w: Variant = (data().wear as Dictionary).get(item)
	return str(w.slot) if w is Dictionary and w.get("slot") in SLOTS else ""


## What everyone is told: [food, company, coat (0 to 5 each), what it wants most ("" nothing), bond level, neck, head].
func shown() -> Array:
	var want := wants()
	return [roundi(needs.food * 5.0), roundi(needs.company * 5.0), roundi(needs.coat * 5.0),
		want[0] if not want.is_empty() else "", level(), worn.neck, worn.head]


## A usable shown() from a message, or [] for anything else.
static func clean_shown(v: Variant) -> Array:
	if not v is Array or (v as Array).size() != 7:
		return []
	for i in [0, 1, 2]:
		if not v[i] is int or v[i] < 0 or v[i] > 5:
			return []
	if not v[3] is String or not (v[3] == "" or v[3] in NEEDS) or not v[4] is int or v[4] < 0 or v[4] > BEST_FRIEND:
		return []
	for i in 2:
		if not v[5 + i] is String or not (v[5 + i] == "" or wear_slot(v[5 + i]) == SLOTS[i]):
			return []
	return (v as Array).duplicate()


func to_dict() -> Dictionary:
	return {"food": snappedf(needs.food, 0.001), "company": snappedf(needs.company, 0.001), "coat": snappedf(needs.coat, 0.001),
		"bond": snappedf(bond, 0.01), "neck": worn.neck, "head": worn.head}


## Always a usable one: whatever is missing or odd is as for a new friend.
static func from_dict(v: Variant) -> PetCare:
	var c := PetCare.new()
	if not v is Dictionary:
		return c
	for n in NEEDS:
		c.needs[n] = clampf(_number(v.get(n), c.needs[n]), LOWEST, 1.0)
	c.bond = clampf(_number(v.get("bond"), 0.0), 0.0, MAX_BOND)
	for s in SLOTS:
		if v.get(s) is String and wear_slot(v[s]) == s:
			c.worn[s] = v[s]
	return c


static func _number(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback
