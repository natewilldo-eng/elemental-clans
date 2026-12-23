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

## The most gaps in a round. A longer verse asked whole comes in pieces of a few words each.
const MOST_GAPS := 20
## S5-41: the share of the words that is gone in each step of learning a verse, and at most how many. (The
## first step has the gaps from the verse's file.)
const GONE := [0.0, 0.4, 0.6, 0.8, 1.0]
const GONE_MOST := [0, 10, 14, 18, 0]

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


## The loaded verse `verse_id`, or null.
static func find(verse_id: String) -> MemoryChallenge:
	for c: MemoryChallenge in all():
		if c.id == verse_id:
			return c
	return null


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


## S5-41: the same for step `step` of learning it (0 .. MemoryDrill.STEPS - 1): more words gone each time, the
## earlier ones among them, and in the last step every one of them.
func parts_at(step: int) -> Array[Dictionary]:
	if step <= 0:
		return _parts
	var units := _units()
	var gone := {}
	if step >= GONE.size() - 1:
		for i in units.size():
			gone[i] = true
		return _cut(units, gone, ceili(units.size() / float(MOST_GAPS)))
	var others: Array = []
	for i in units.size():
		if units[i].blank:
			gone[i] = true
		else:
			others.append(i)
	others.sort_custom(func(a: int, b: int) -> bool: return hash([id, a]) < hash([id, b]))
	var want := mini(ceili(units.size() * float(GONE[step])), int(GONE_MOST[step]))
	want = clampi(want, gone.size() + step, maxi(units.size() - 1, gone.size()))
	for i: int in others.slice(0, want - gone.size()):
		gone[i] = true
	return _cut(units, gone, 1)


## The words to fill in among `some_parts`, in order.
static func answers_in(some_parts: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for p in some_parts:
		if p.blank:
			out.append(p.text)
	return out


## Which of `words` are not the ones in `right` (their places). Case and spaces around them do not matter.
static func wrong_places(words: Array, right: Array[String]) -> Array[int]:
	var out: Array[int] = []
	for i in right.size():
		if i >= words.size() or not words[i] is String or str(words[i]).strip_edges().to_lower() != right[i].to_lower():
			out.append(i)
	return out


## The word buttons for filling the gaps `places` of `right`: those words and a few that are wrong there, in
## an order fixed by `shuffle_seed`.
func choices_for(places: Array[int], right: Array[String], shuffle_seed: int) -> Array[String]:
	var out: Array[String] = []
	for i in places:
		if not out.has(right[i]):
			out.append(right[i])
	var spare: Array[String] = []
	var in_pieces := false
	for w in right:
		in_pieces = in_pieces or (w.contains(" ") and not _blanks.has(w))
	if not in_pieces:  # (a single word would stand out among pieces)
		spare.append_array(_extra)
	for w in right:
		spare.append(w)
	var most := maxi(out.size() + 3, 5)
	for w in spare:
		if out.size() >= most:
			break
		if not out.has(w):
			out.append(w)
	_shuffle(out, shuffle_seed)
	return out


## Every word of the text in order: {from, to, blank (one of the file's)}.
func _units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := 0
	for p in _parts:
		var piece: String = p.text
		if p.blank:
			out.append({"from": at, "to": at + piece.length(), "blank": true})
		else:
			var start := -1
			for i in piece.length() + 1:
				var letter := i < piece.length() and _is_letter(piece[i])
				if letter and start < 0:
					start = i
				elif not letter and start >= 0:
					var to := i
					while start < to and piece[start] in ["’", "'"]:  # (quotation marks, not part of a word)
						start += 1
					while to > start and piece[to - 1] in ["’", "'"]:
						to -= 1
					if to > start:
						out.append({"from": at + start, "to": at + to, "blank": false})
					start = -1
		at += piece.length()
	return out


## The text with the units `gone` as gaps, `together` neighbours in each.
func _cut(units: Array[Dictionary], gone: Dictionary, together: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := 0
	var i := 0
	while i < units.size():
		if not gone.has(i):
			i += 1
			continue
		var last := mini(i + together, units.size()) - 1
		if units[i].from > at:
			out.append({"text": text.substr(at, units[i].from - at), "blank": false})
		out.append({"text": text.substr(units[i].from, units[last].to - units[i].from), "blank": true})
		at = units[last].to
		i = last + 1
	if at < text.length():
		out.append({"text": text.substr(at), "blank": false})
	return out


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
	_shuffle(out, shuffle_seed)
	return out


static func _shuffle(out: Array[String], shuffle_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shuffle_seed
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t


## True if `words` are the answers in order. Case and surrounding spaces are ignored.
func check(words: Variant) -> bool:
	return words is Array and words.size() == _blanks.size() and wrong_places(words, _blanks).is_empty()
