class_name LightWeapons
extends RefCounted
## S22-2: the weapons of light (docs/LIGHTSPIRE.md): what they are called and the numbers they go by (data/combat.json). Pure functions.

const PATH := "res://data/combat.json"
const BLADE := "light_blade"
## S23-4: a light blade with storm glass in it: its strong swing throws a gust (CrystalFight.gust).
const WIND_BLADE := "wind_blade"
const SHIELD := "light_shield"
const BOW := "light_bow"
const ARROW := "light_arrow"
const ARMOR := "crystal_armor"
## What one can hold up to fight with.
const HELD: Array[String] = [BLADE, SHIELD, BOW, WIND_BLADE]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		_data = d if d is Dictionary else {}
	return _data


## One of the numbers: num("bow", "draw").
static func num(what: String, key: String) -> float:
	return float((data().get(what, {}) as Dictionary).get(key, 0.0))


static func is_blade(item: String) -> bool:
	return item == BLADE or item == WIND_BLADE


static func is_weapon(item: String) -> bool:
	return HELD.has(item)


## How far a bow is drawn after `seconds`, 0..1: quickly at first, then harder.
static func drawn(seconds: float) -> float:
	var u := clampf(seconds / maxf(num("bow", "draw"), 0.05), 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u)


static func arrow_speed(power: float) -> float:
	return lerpf(num("bow", "slow"), num("bow", "fast"), clampf(power, 0.0, 1.0))


static func arrow_damage(power: float) -> float:
	return lerpf(num("bow", "weak"), num("bow", "hard"), clampf(power, 0.0, 1.0))


## An arrow's velocity `delta` later.
static func fall(vel: Vector3, delta: float) -> Vector3:
	return vel + Vector3.DOWN * num("bow", "falls") * delta


## What comes through crystal armour of a blow of `points` half hearts. `kept`: what it has kept back so far of half hearts that were not
## whole. Returns [points, kept].
static func through_armor(points: int, kept: float) -> Array:
	var all := points * float(data().get("armor", 1.0)) + kept
	var whole := floori(all + 0.001)
	return [whole, all - whole]
