class_name MemoryChallenge
extends RefCounted
## One verse for the memory stones (S3-10), from data/verses/<id>.json:
##   {format_version, id, reference, translation, level (1..3), text (exactly as printed),
##    blanks: [words to remember, in reading order], extra_words: [wrong choices], charm (optional)}
## Each blank is found as a whole word in the text, after the one before it.
##
##   var c := MemoryChallenge.load_id("john_1_5")
##   c.parts()            [{text, blank}] in reading order
##   c.answers()          the words to remember, in order
##   c.choices(7)         answers plus extra words, shuffled the same way for the same number
##   c.check(["light"])   true if every word matches (case and spaces don't matter)
##   c.charm_item()       the keepsake for remembering it the first time

const DIR := "res://data/verses"
const LEVELS := [1, 2, 3]
## The keepsake a verse of each level gives, unless its file names its own "charm".
const LEVEL_CHARMS := {1: "sprout_charm", 2: "lamp_charm", 3: "star_charm"}

static var _all: Array = []

var id := ""
var reference := ""
var translation := ""
var level := 1
var text := ""
var charm := ""
var _blanks: Array[String] = []
var _extra: Array[String] = []
var _parts: Array[Dictionary] = []


## The verse `verse_id`, or null if its file is missing or broken.
static func load_id(verse_id: String) -> MemoryChallenge:
	if verse_id == "" or not verse_id.is_valid_filename():
		return null
	return from_dict(JsonUtil.read_file("%s/%s.json" % [DIR, verse_id]))


## Every usable verse, sorted by ID (loaded once).
static func all() -> Array:
	if _all.is_empty():
		var files := Array(DirAccess.get_files_at(DIR))
		files.sort()
		for f: String in files:
			if f.ends_with(".json"):
				var c := load_id(f.get_basename())
				if c != null:
					_all.append(c)
	return _all


## Builds a verse from parsed JSON, or null if a field is missing, the level is not 1..3, or a
## blank is not a whole word of the text (in order).
static func from_dict(d: Variant) -> MemoryChallenge:
	if not d is Dictionary:
		return null
	var c := MemoryChallenge.new()
	c.id = str(d.get("id", ""))
	c.reference = str(d.get("reference", ""))
	c.translation = str(d.get("translation", ""))
	c.level = JsonUtil.int_or(d.get("level"), 0)
	c.text = str(d.get("text", ""))
	c.charm = str(d.get("charm", ""))
	var blanks: Variant = d.get("blanks")
	var extra: Variant = d.get("extra_words", [])
	if c.id == "" or c.reference == "" or c.translation == "" or c.text.strip_edges() == "" \
			or not c.level in LEVELS or not blanks is Array or (blanks as Array).is_empty() or not extra is Array:
		return null
	for w: Variant in blanks:
		if not w is String or (w as String).strip_edges() == "":
			return null
		c._blanks.append((w as String).strip_edges())
	for w: Variant in extra:
		if w is String and (w as String).strip_edges() != "":
			c._extra.append((w as String).strip_edges())
	c._parts = _split(c.text, c._blanks)
	return c if not c._parts.is_empty() else null


## The text cut into plain pieces and the blank words, or [] if a blank cannot be found.
static func _split(full: String, blanks: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := 0
	for w in blanks:
		var i := _find_word(full, w, at)
		if i < 0:
			return [] as Array[Dictionary]
		if i > at:
			out.append({"text": full.substr(at, i - at), "blank": false})
		out.append({"text": w, "blank": true})
		at = i + w.length()
	if at < full.length():
		out.append({"text": full.substr(at), "blank": false})
	return out


## Where `word` first stands as a whole word in `s` at or after `from`, or -1.
static func _find_word(s: String, word: String, from: int) -> int:
	var i := s.find(word, from)
	while i >= 0:
		var before := s.substr(i - 1, 1) if i > 0 else " "
		var after := s.substr(i + word.length(), 1) if i + word.length() < s.length() else " "
		if not _is_letter(before) and not _is_letter(after):
			return i
		i = s.find(word, i + 1)
	return -1


static func _is_letter(ch: String) -> bool:
	return ch != "" and (ch.to_upper() != ch.to_lower() or ch == "’" or ch == "'")


## What the stone shows before you start: the reference and its level.
func title() -> String:
	return Strings.t("ui.memory.title", {"reference": reference, "level": level})


## The keepsake item for remembering this verse the first time.
func charm_item() -> String:
	return charm if charm != "" else str(LEVEL_CHARMS.get(level, ""))


## The verse as pieces: plain text {text, blank: false} and words to remember {text, blank: true}.
func parts() -> Array[Dictionary]:
	return _parts


## The verse as it reads.
func full_text() -> String:
	return text


## The words to remember, in order.
func answers() -> Array[String]:
	return _blanks.duplicate()


## The answers plus the extra words, each once, in an order fixed by `shuffle_seed`.
func choices(shuffle_seed: int) -> Array[String]:
	var out: Array[String] = []
	for w: String in _blanks + _extra:
		if not out.has(w):
			out.append(w)
	var rng := RandomNumberGenerator.new()
	rng.seed = shuffle_seed
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out


## True if `words` are the answers in order. Case and surrounding spaces are ignored.
func check(words: Variant) -> bool:
	if not words is Array or words.size() != _blanks.size():
		return false
	for i in _blanks.size():
		if not words[i] is String or str(words[i]).strip_edges().to_lower() != _blanks[i].to_lower():
			return false
	return true
