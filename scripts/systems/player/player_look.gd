class_name PlayerLook
extends RefCounted
## How a player looks: one colour each for skin, hair, top, trousers and boots, chosen in the main menu
## (CharacterPanel), kept in this player's settings, sent to the host in `hello` and from there to everyone.
## A look is a list of five numbers, one per PARTS, each an index into that part's COLORS: small to send, and
## nothing a message holds can be anything but one of these colours.

const PARTS: Array[String] = ["skin", "hair", "tunic", "trousers", "boots"]
const LABELS := {"skin": "ui.look.skin", "hair": "ui.look.hair", "tunic": "ui.look.tunic", "trousers": "ui.look.trousers", "boots": "ui.look.boots"}
const SETTING := "look"
# New colours go at the end of a list: a look is saved as places in it.
const COLORS := {
	"skin": [Color(0.98, 0.86, 0.75), Color(0.95, 0.78, 0.64), Color(0.88, 0.69, 0.52), Color(0.78, 0.57, 0.41), Color(0.65, 0.45, 0.31), Color(0.52, 0.35, 0.24), Color(0.4, 0.27, 0.19), Color(0.29, 0.19, 0.14)],
	"hair": [Color(0.12, 0.1, 0.1), Color(0.27, 0.17, 0.1), Color(0.45, 0.28, 0.14), Color(0.63, 0.43, 0.22), Color(0.88, 0.72, 0.42), Color(0.66, 0.27, 0.12), Color(0.8, 0.79, 0.76), Color(0.27, 0.42, 0.75), Color(0.85, 0.4, 0.62), Color(0.32, 0.6, 0.42)],
	"tunic": [Color(0.78, 0.26, 0.24), Color(0.89, 0.52, 0.22), Color(0.92, 0.77, 0.3), Color(0.38, 0.6, 0.3), Color(0.2, 0.56, 0.55), Color(0.25, 0.45, 0.75), Color(0.48, 0.34, 0.68), Color(0.88, 0.5, 0.64), Color(0.93, 0.9, 0.82), Color(0.25, 0.26, 0.3)],
	"trousers": [Color(0.24, 0.3, 0.45), Color(0.36, 0.28, 0.2), Color(0.55, 0.46, 0.33), Color(0.28, 0.38, 0.25), Color(0.48, 0.48, 0.5), Color(0.17, 0.17, 0.2), Color(0.5, 0.2, 0.22), Color(0.42, 0.32, 0.5)],
	"boots": [Color(0.27, 0.18, 0.12), Color(0.45, 0.3, 0.17), Color(0.13, 0.12, 0.13), Color(0.55, 0.55, 0.56), Color(0.62, 0.22, 0.2), Color(0.22, 0.36, 0.58)],
}


## `v` as a look. Anything that is not one (a missing or odd message, an old save) becomes the look that goes
## with player ID `p_id`: nobody is ever without one, and two newcomers seldom look the same.
static func clean(v: Variant, p_id: String) -> Array[int]:
	var own := for_id(p_id)
	if not v is Array or (v as Array).size() != PARTS.size():
		return own
	var out: Array[int] = []
	for i in PARTS.size():
		var n: Variant = v[i]
		out.append(n if n is int and n >= 0 and n < (COLORS[PARTS[i]] as Array).size() else own[i])
	return out


## The look a player has before they choose one.
static func for_id(p_id: String) -> Array[int]:
	var out: Array[int] = []
	for part in PARTS:
		var many: int = (COLORS[part] as Array).size() if part != "hair" else 7  # (blue hair only if you ask for it)
		out.append(absi(hash(p_id + part)) % many)
	return out


## The colours of `look`, for PersonFigure.build().
static func colors(look: Array[int]) -> Dictionary:
	var out := {}
	for i in PARTS.size():
		out[PARTS[i]] = COLORS[PARTS[i]][look[i]]
	return out


## This player's saved look.
static func saved() -> Array[int]:
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.path)
	return clean(cfg.get_value(GameSettings.SECTION, SETTING, []), GameSettings.local_player_id())


static func save(look: Array[int]) -> void:
	GameSettings.set_value(SETTING, Array(look))
