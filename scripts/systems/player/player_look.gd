class_name PlayerLook
extends RefCounted
## How a player looks: a boy or a girl, a hair style, an outfit (S5-40), and one colour each for skin, hair, eyes,
## top, trousers and boots, chosen in the main menu
## (CharacterPanel), kept in this player's settings, sent to the host in `hello` and from there to everyone.
## A look is a list of numbers, one per PARTS, each an index into that part's COLORS or CHOICES: small to send, and
## nothing a message holds can be anything but one of these.

# New parts go at the end: a look saved before there were any (the first OLD_PARTS) keeps what was chosen.
const PARTS: Array[String] = ["skin", "hair", "tunic", "trousers", "boots", "eyes", "figure", "style", "outfit", "beard"]
const OLD_PARTS := 5
## How long a look may be: as first saved, before there were beards (S6-6), and now.
const LENGTHS: Array[int] = [OLD_PARTS, 9, 10]
const LABELS := {"skin": "ui.look.skin", "hair": "ui.look.hair", "tunic": "ui.look.tunic", "trousers": "ui.look.trousers", "boots": "ui.look.boots",
	"eyes": "ui.look.eyes", "figure": "ui.look.figure", "style": "ui.look.style", "outfit": "ui.look.outfit", "beard": "ui.look.beard"}
## What the parts that are not colours can be (PersonFigure builds them; names: strings "ui.look.<part>.<choice>").
const CHOICES := {
	"figure": ["boy", "girl", "man", "woman"],
	"style": ["short", "tousled", "curly", "swept", "bob", "long", "ponytail", "braids", "bun", "side_bob"],
	"outfit": ["shirt", "tunic", "overalls", "jacket", "dress", "hoodie", "fluffy", "blouse"],
	"beard": ["none", "short", "moustache", "full", "greying"],
}
## What newcomers and the people of the world are given. In the menu, everybody may have any of them.
const SUITS := {
	"boy": {"style": [0, 1, 2, 3], "outfit": [0, 1, 2, 3], "beard": [0]},
	"girl": {"style": [2, 4, 5, 6, 7, 8], "outfit": [1, 2, 3, 4, 4], "beard": [0]},
	"man": {"style": [0, 1, 2, 3], "outfit": [0, 1, 2, 3, 5], "beard": [3, 0, 1, 2, 4]},
	"woman": {"style": [9, 2, 4, 5, 6, 8], "outfit": [7, 1, 2, 3, 4], "beard": [0]},
}
## Whole people to pick with one button, and change from there (S6-6): each part by its number.
const READY := {
	"snowman": {"skin": 1, "hair": 1, "tunic": 10, "trousers": 5, "boots": 2, "eyes": 0, "figure": 2, "style": 3, "outfit": 5, "beard": 4},
	"fluffy": {"skin": 0, "hair": 1, "tunic": 8, "trousers": 0, "boots": 1, "eyes": 4, "figure": 1, "style": 5, "outfit": 6, "beard": 0},
	"blouse": {"skin": 0, "hair": 10, "tunic": 11, "trousers": 5, "boots": 2, "eyes": 5, "figure": 3, "style": 9, "outfit": 7, "beard": 0},
}
const SETTING := "look"
# New colours go at the end of a list: a look is saved as places in it.
const COLORS := {
	"skin": [Color(0.98, 0.86, 0.75), Color(0.95, 0.78, 0.64), Color(0.88, 0.69, 0.52), Color(0.78, 0.57, 0.41), Color(0.65, 0.45, 0.31), Color(0.52, 0.35, 0.24), Color(0.4, 0.27, 0.19), Color(0.29, 0.19, 0.14)],
	"hair": [Color(0.12, 0.1, 0.1), Color(0.27, 0.17, 0.1), Color(0.45, 0.28, 0.14), Color(0.63, 0.43, 0.22), Color(0.88, 0.72, 0.42), Color(0.66, 0.27, 0.12), Color(0.8, 0.79, 0.76), Color(0.27, 0.42, 0.75), Color(0.85, 0.4, 0.62), Color(0.32, 0.6, 0.42), Color(0.5, 0.17, 0.1)],
	"tunic": [Color(0.78, 0.26, 0.24), Color(0.89, 0.52, 0.22), Color(0.92, 0.77, 0.3), Color(0.38, 0.6, 0.3), Color(0.2, 0.56, 0.55), Color(0.25, 0.45, 0.75), Color(0.48, 0.34, 0.68), Color(0.88, 0.5, 0.64), Color(0.93, 0.9, 0.82), Color(0.25, 0.26, 0.3), Color(0.6, 0.61, 0.64), Color(0.74, 0.08, 0.27)],
	"trousers": [Color(0.24, 0.3, 0.45), Color(0.36, 0.28, 0.2), Color(0.55, 0.46, 0.33), Color(0.28, 0.38, 0.25), Color(0.48, 0.48, 0.5), Color(0.17, 0.17, 0.2), Color(0.5, 0.2, 0.22), Color(0.42, 0.32, 0.5)],
	"boots": [Color(0.27, 0.18, 0.12), Color(0.45, 0.3, 0.17), Color(0.13, 0.12, 0.13), Color(0.55, 0.55, 0.56), Color(0.62, 0.22, 0.2), Color(0.22, 0.36, 0.58)],
	"eyes": [Color(0.33, 0.22, 0.14), Color(0.17, 0.12, 0.1), Color(0.52, 0.4, 0.2), Color(0.27, 0.5, 0.3), Color(0.24, 0.45, 0.72), Color(0.45, 0.5, 0.55), Color(0.5, 0.36, 0.66)],
}


## How many there are to choose from for `part`.
static func options(part: String) -> int:
	return (CHOICES[part] as Array).size() if CHOICES.has(part) else (COLORS[part] as Array).size()


## `v` as a look. Anything that is not one (a missing or odd message, an old save) becomes the look that goes
## with player ID `p_id`: nobody is ever without one, and two newcomers seldom look the same.
static func clean(v: Variant, p_id: String) -> Array[int]:
	var own := for_id(p_id)
	if not v is Array or not (v as Array).size() in LENGTHS:
		return own
	var out: Array[int] = []
	for i in PARTS.size():
		var n: Variant = v[i] if i < (v as Array).size() else null
		out.append(n if n is int and n >= 0 and n < options(PARTS[i]) else own[i])
	return out


## The look a player has before they choose one.
static func for_id(p_id: String) -> Array[int]:
	var out: Array[int] = []
	var figure: String = CHOICES.figure[absi(hash(p_id + "figure")) % 2]
	for part in PARTS:
		var pick := absi(hash(p_id + part))
		if SUITS[figure].has(part):
			out.append(SUITS[figure][part][pick % (SUITS[figure][part] as Array).size()])
		else:
			# (Blue hair only if you ask for it; and what was added later changes nobody.)
			out.append(pick % int({"hair": 7, "tunic": 10, "figure": 2}.get(part, options(part))))
	return out


## `look` as a boy or a girl (`figure`: its number), in a hair style and outfit that suit, unless it has such already.
static func turned_into(look: Array[int], figure: int) -> Array[int]:
	var out := look.duplicate()
	out[PARTS.find("figure")] = figure
	var suits: Dictionary = SUITS[CHOICES.figure[figure]]
	for part: String in suits:
		var i := PARTS.find(part)
		if not (suits[part] as Array).has(out[i]):
			out[i] = suits[part][0]
	return out


## The person `id` of READY as a look.
static func ready_made(id: String) -> Array[int]:
	var out: Array[int] = []
	for part in PARTS:
		out.append(READY[id][part])
	return out


## The colours and choices of `look`, for PersonFigure.build().
static func colors(look: Array[int]) -> Dictionary:
	var out := {}
	for i in PARTS.size():
		out[PARTS[i]] = CHOICES[PARTS[i]][look[i]] if CHOICES.has(PARTS[i]) else COLORS[PARTS[i]][look[i]]
	return out


## This player's saved look.
static func saved() -> Array[int]:
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.path)
	return clean(cfg.get_value(GameSettings.SECTION, SETTING, []), GameSettings.local_player_id())


static func save(look: Array[int]) -> void:
	GameSettings.set_value(SETTING, Array(look))
