class_name Tapes
extends RefCounted
## S7-6: cassette tapes: which there are and what is on each (data/tapes.json). Playing them is TapeSync's.

const PATH := "res://data/tapes.json"
## An empty tape: it takes down the music that is heard, or a copy of another tape.
const BLANK := "blank_tape"

static var _all: Dictionary = {}


## Item -> {piece, color: Color}.
static func all() -> Dictionary:
	if _all.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if not d is Dictionary or not d.get("tapes") is Dictionary:
			push_error("Tapes: cannot read %s" % PATH)
			return _all
		for item: String in d.tapes:
			_all[item] = {"piece": str(d.tapes[item].piece), "color": Color(str(d.tapes[item].color))}
	return _all


static func is_tape(item: String) -> bool:
	return all().has(item)


## The piece of music on tape `item`, or "".
static func piece_of(item: String) -> String:
	return str(all()[item].piece) if is_tape(item) else ""


## The tape with `piece` on it, or "".
static func with(piece: String) -> String:
	for item: String in all():
		if all()[item].piece == piece:
			return item
	return ""


## What the music on tape `item` is called.
static func title(item: String) -> String:
	return Strings.t("music.%s" % piece_of(item))
