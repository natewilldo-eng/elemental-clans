class_name MemoryChallenge
extends RefCounted
## One memory stone's content, from data/memory_challenges/<id>.json (see its comment). The
## phrase comes from data/strings.json; words in [brackets] are the ones to remember.
##
##   var c := MemoryChallenge.load_id("watchtower_stone")
##   c.parts()            [{text, blank}] in reading order
##   c.answers()          the bracketed words, in order
##   c.choices(7)         answers plus extra words, shuffled the same way for the same number
##   c.check(["light"])   true if every word matches (case and spaces don't matter)

const DIR := "res://data/memory_challenges"

var id := ""
var title_key := ""
var phrase_key := ""
var extra_key := ""


## The challenge `challenge_id`, or null if its file is missing or broken.
static func load_id(challenge_id: String) -> MemoryChallenge:
	if challenge_id == "" or not challenge_id.is_valid_filename():
		return null
	return from_dict(JsonUtil.read_file("%s/%s.json" % [DIR, challenge_id]))


## Builds a challenge from parsed JSON, or null if it lacks a title or a phrase with a blank.
static func from_dict(d: Variant) -> MemoryChallenge:
	if not d is Dictionary:
		return null
	var c := MemoryChallenge.new()
	c.id = str(d.get("id", ""))
	c.title_key = str(d.get("title", ""))
	c.phrase_key = str(d.get("phrase", ""))
	c.extra_key = str(d.get("extra_words", ""))
	if c.id == "" or not Strings.has(c.title_key) or not Strings.has(c.phrase_key) or c.answers().is_empty():
		return null
	return c


## The phrase as pieces: plain text {text, blank: false} and words to remember {text, blank: true}.
func parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rest := Strings.t(phrase_key)
	while true:
		var open := rest.find("[")
		var close := rest.find("]", open)
		if open < 0 or close < 0:
			break
		if open > 0:
			out.append({"text": rest.substr(0, open), "blank": false})
		out.append({"text": rest.substr(open + 1, close - open - 1).strip_edges(), "blank": true})
		rest = rest.substr(close + 1)
	if rest != "":
		out.append({"text": rest, "blank": false})
	return out


## The phrase as it reads, without brackets.
func full_text() -> String:
	var s := ""
	for p in parts():
		s += p.text
	return s


## The words to remember, in order.
func answers() -> Array[String]:
	var out: Array[String] = []
	for p in parts():
		if p.blank and p.text != "":
			out.append(p.text)
	return out


## The answers plus the extra words, each once, in an order fixed by `shuffle_seed`.
func choices(shuffle_seed: int) -> Array[String]:
	var out: Array[String] = []
	var words: Array = answers()
	if extra_key != "" and Strings.has(extra_key):
		words.append_array(Strings.t(extra_key).split(",", false))
	for w: String in words:
		w = w.strip_edges()
		if w != "" and not out.has(w):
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
	var want := answers()
	if not words is Array or words.size() != want.size():
		return false
	for i in want.size():
		if not words[i] is String or str(words[i]).strip_edges().to_lower() != want[i].to_lower():
			return false
	return true
