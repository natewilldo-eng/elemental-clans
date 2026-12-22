class_name DialogueContext
extends RefCounted
## Allow-lists and trims the context sent to a dialogue provider (privacy + token cost control).
## Anything not listed here is dropped.

const MAX_STR := 200
const MAX_SUMMARY := 600
const MAX_ITEMS := 5
const SITUATIONS: Array[String] = ["greet", "chat", "farewell"]


static func sanitize(ctx: Dictionary) -> Dictionary:
	var out := {}
	for key in ["location", "time_of_day", "quest_progress"]:
		if ctx.get(key) is String:
			out[key] = _clip(ctx[key], MAX_STR)
	var situation := str(ctx.get("situation", "chat"))
	out["situation"] = situation if SITUATIONS.has(situation) else "chat"
	if ctx.get("history_summary") is String:
		out["history_summary"] = _clip(ctx["history_summary"], MAX_SUMMARY)
	if ctx.get("recent_builds") is Array:
		var builds: Array[String] = []
		for b in ctx["recent_builds"]:
			if b is String and builds.size() < MAX_ITEMS:
				builds.append(_clip(b, 60))
		out["recent_builds"] = builds
	if ctx.get("pet") is Dictionary:
		var p: Dictionary = ctx["pet"]
		out["pet"] = {"whose": "the visitor you are talking to", "name": _clip(str(p.get("name", "")), 30), "state": _clip(str(p.get("state", "")), 20)}
	return out


static func _clip(s: String, max_chars: int) -> String:
	var t := s.strip_edges()
	return t if t.length() <= max_chars else t.substr(0, max_chars)
