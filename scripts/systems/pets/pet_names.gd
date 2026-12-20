class_name PetNames
extends RefCounted
## Checks a pet name a player typed (S3-7): short, simple letters, and family-friendly (the word
## list in data/name_filter.json). The host checks every name; a refused one is never shown to others.

const FILTER_PATH := "res://data/name_filter.json"
const MAX_LENGTH := 16
## Look-alike characters mapped before the word check.
const LOOK_ALIKES := {"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"}

static var _anywhere: Array = []
static var _whole: Array = []
static var _loaded := false
static var _allowed: RegEx


## The name tidied (spaces trimmed and squeezed), and "" if it is fine, or why not: "empty",
## "too_long", "bad_characters" or "not_kind". Returns {name, error}.
static func check(raw: String) -> Dictionary:
	var n := " ".join(raw.strip_edges().split(" ", false))
	if n == "":
		return {"name": n, "error": "empty"}
	if n.length() > MAX_LENGTH:
		return {"name": n, "error": "too_long"}
	if _allowed == null:
		_allowed = RegEx.create_from_string("^[\\p{L}][\\p{L}0-9 '\\-.!]*$")
	if _allowed.search(n) == null:
		return {"name": n, "error": "bad_characters"}
	if is_unkind(n):
		return {"name": n, "error": "not_kind"}
	return {"name": n, "error": ""}


## True if `text` has a word from the filter in it (see data/name_filter.json).
static func is_unkind(text: String) -> bool:
	_load()
	var words: Array = []
	var squashed := ""
	var word := ""
	for ch in text.to_lower():
		var c: String = LOOK_ALIKES.get(ch, ch)
		if c >= "a" and c <= "z":
			word += c
			squashed += c
		elif word != "":
			words.append(word)
			word = ""
	if word != "":
		words.append(word)
	for bad: String in _anywhere:
		if bad in squashed:
			return true
	for w: String in words:
		if w in _whole or w.trim_suffix("s") in _whole:
			return true
	return squashed in _whole


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var d: Variant = JsonUtil.read_file(FILTER_PATH)
	if d is Dictionary:
		_anywhere = (d.get("anywhere", []) as Array).filter(func(w: Variant) -> bool: return w is String and w != "")
		_whole = (d.get("whole_words", []) as Array).filter(func(w: Variant) -> bool: return w is String and w != "")
