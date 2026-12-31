class_name Difficulty
extends RefCounted
## S6-22: how hard the dangers of a world are: Peaceful (nothing hurts), Gentle, Normal or Bold. The numbers are in
## data/difficulty.json; HealthSync keeps the world's level, and whoever hosts may change it at any time (F2).

const PATH := "res://data/difficulty.json"
const PEACEFUL := "peaceful"
const NORMAL := "normal"
## In the order they are offered.
const LEVELS := [PEACEFUL, "gentle", NORMAL, "bold"]

static var _data: Dictionary = {}


static func _of(level: String) -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		_data = d.levels if d is Dictionary and d.get("levels") is Dictionary else {"normal": {}}
	return _data.get(level, {})


## `level` if there is such a one, else Normal.
static func clean(level: Variant) -> String:
	return level if level is String and level in LEVELS else NORMAL


static func name_of(level: String) -> String:
	return Strings.t("difficulty.%s" % clean(level))


## Half hearts a fall costs that would cost `points` at Normal: at least one, and never a full set.
static func fall_points(level: String, points: int) -> int:
	return clampi(ceili(points * float(_of(level).get("fall", 1.0))), 1, Hearts.MAX - 1) if points > 0 else 0


## Seconds in the dark mist for each half heart.
static func mist_seconds(level: String) -> float:
	return float(_of(level).get("mist_seconds", DarkMist.HURT_SECONDS))


## S12-2: seconds under water without any breath left for each half heart.
static func cold_seconds(level: String) -> float:
	return float(_of(level).get("cold_seconds", Cold.HURT_SECONDS))


static func air_seconds(level: String) -> float:
	return float(_of(level).get("air_seconds", Breath.HURT_SECONDS))


## S13-2: how hard the Snuffer makes it (Snuffer.hard).
static func snuffer(level: String) -> float:
	return float(_of(level).get("snuffer", 1.0))


## S13-3: after how many days without a visit he puts out a lamp of the valley again (0: never).
static func relapse_days(level: String) -> float:
	return float(_of(level).get("relapse_days", 7.0))


## S14-1: how many days there are between two visits of the Bell Thief to a village (0: never).
static func thief_days(level: String) -> float:
	return float(_of(level).get("thief_days", 3.0))


## The same for the Mist Captain before a lighthouse that burns (S14-2).
static func ship_days(level: String) -> float:
	return float(_of(level).get("ship_days", 3.0))


## How many days after he was driven off the Hollow King sits on his throne again (S14-3); 0: he never does.
static func king_days(level: String) -> float:
	return float(_of(level).get("king_days", 3.0))


## How many days after he was beaten the Sky Baron is back over Larkfield (S20-5); 0: he never fights.
static func baron_days(level: String) -> float:
	return float(_of(level).get("baron_days", 3.0))


## Every how many nights the Snuffer walks the silent valley (S13-4); 0: never.
static func raid_days(level: String) -> float:
	return float(_of(level).get("raid_days", 3.0))


## S22-2: the crystal creatures of Lightspire: {tough, fast, hard: times their numbers; waves: how many a spire is fought for (0: none)}.
static func crystal(level: String) -> Dictionary:
	var own: Dictionary = _of(level).get("crystal", {})
	return {"tough": float(own.get("tough", 1.0)), "fast": float(own.get("fast", 1.0)), "hard": float(own.get("hard", 1.0)), "waves": int(own.get("waves", 3))}


## How many times faster hearts come back.
static func refill(level: String) -> float:
	return float(_of(level).get("refill", 1.0))


## The gloomwisps' numbers that differ from ShadowRules' own.
static func wisps(level: String) -> Dictionary:
	return _of(level).get("wisps", {})


## What a new world begins with: this player's choice in the menu.
static func for_new_world() -> String:
	var chosen := GameSettings.get_string(GameSettings.DIFFICULTY_NEW_WORLDS)
	if chosen in LEVELS:
		return chosen
	return PEACEFUL if GameSettings.get_bool(GameSettings.PEACEFUL_NEW_WORLDS) else NORMAL  # (chosen before there were levels)


## A button to choose a level with; `chosen`(level) is called when one is.
static func button(now: String, chosen: Callable) -> OptionButton:
	var b := OptionButton.new()
	b.name = "Difficulty"
	b.tooltip_text = Strings.t("difficulty.tip")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for level: String in LEVELS:
		b.add_item(name_of(level))
	b.selected = LEVELS.find(clean(now))
	b.item_selected.connect(func(i: int) -> void: chosen.call(LEVELS[i]))
	return b
