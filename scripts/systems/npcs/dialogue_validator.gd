class_name DialogueValidator
extends RefCounted
## Validates and normalizes model output into {line, emotion, intent}.
## emotion/intent are COSMETIC (animation, voice, UI tint). Game code must never use them to
## change inventory, pets, quests or the world.

const MAX_LINE_CHARS := 300
const EMOTIONS: Array[String] = [
	"neutral", "warm", "curious", "thoughtful", "cheerful", "concerned", "wistful", "encouraging",
]
const INTENTS: Array[String] = [
	"chat", "greet", "farewell", "hint", "comfort", "offer_help", "decline",
]
## Lines that break character or leak implementation details are rejected.
const BANNED_PHRASES: Array[String] = [
	"as an ai", "i am an ai", "i'm an ai", "language model", "system prompt", "my instructions",
	"as a large", "openai", "gemini", "anthropic", "json",
]


## raw may be a JSON String (optionally fenced) or an already-parsed Dictionary.
## Returns {ok: bool, value: {line, emotion, intent}, error: String}.
static func validate(raw: Variant) -> Dictionary:
	var data: Variant = raw
	if raw is String:
		var parsed: Variant = parse_json(_strip_fences(raw))
		if parsed == null:
			return _fail("response is not valid JSON")
		data = parsed
	if not (data is Dictionary):
		return _fail("JSON root is not an object")
	var d: Dictionary = data
	if not (d.get("line") is String):
		return _fail("missing or non-string 'line'")
	var line := _clean_line(d["line"])
	if line.is_empty():
		return _fail("empty line")
	if line.length() > MAX_LINE_CHARS:
		return _fail("line too long (%d chars)" % line.length())
	var lower := line.to_lower()
	for phrase in BANNED_PHRASES:
		if lower.contains(phrase):
			return _fail("line breaks character (%s)" % phrase)
	var emotion := str(d.get("emotion", "neutral")).to_lower()
	if not EMOTIONS.has(emotion):
		emotion = "neutral"
	var intent := str(d.get("intent", "chat")).to_lower()
	if not INTENTS.has(intent):
		intent = "chat"
	return {"ok": true, "value": {"line": line, "emotion": emotion, "intent": intent}, "error": ""}


## Checks a hand-written scripted line against the same rules (used by content tests).
static func validate_line_text(line: String) -> Dictionary:
	return validate({"line": line})


## Silent JSON parse (JSON.parse_string logs an engine error on bad input). Returns null on failure.
static func parse_json(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "value": {}, "error": msg}


static func _strip_fences(text: String) -> String:
	var t := text.strip_edges()
	if t.begins_with("```"):
		var nl := t.find("\n")
		t = t.substr(nl + 1) if nl != -1 else ""
		if t.ends_with("```"):
			t = t.substr(0, t.length() - 3)
		t = t.strip_edges()
	return t


static func _clean_line(s: String) -> String:
	var out := ""
	for i in s.length():
		out += " " if s.unicode_at(i) < 32 else s[i]
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()
