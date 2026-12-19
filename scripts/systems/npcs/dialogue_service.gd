class_name DialogueService
extends RefCounted
## The one object gameplay code uses to get NPC lines.
## Order of operations: try `primary` (up to 1 + max_retries attempts, skipping retries for
## non-retryable errors) -> otherwise use `fallback` (ScriptedProvider). Always returns a line.
##
## Result keys (nothing else is ever returned, by design):
##   ok (always true), line, emotion, intent, source ("ai" | "scripted"), fallback_reason (String)
##
## Gameplay code must treat results as flavor text only. Never derive state changes from them.

var primary: NPCDialogueProvider = null
var fallback: NPCDialogueProvider = null
var max_retries: int = 1
## Cost control: max primary-provider attempts per session. -1 = unlimited.
var session_attempt_limit: int = -1

var _attempts_made: int = 0


func _init(p_primary: NPCDialogueProvider = null, p_fallback: NPCDialogueProvider = null) -> void:
	primary = p_primary
	fallback = p_fallback if p_fallback != null else ScriptedProvider.new()


func attempts_made() -> int:
	return _attempts_made


func request_line(npc: Dictionary, context: Dictionary, player_text: String = "") -> Dictionary:
	var reason := ""
	if primary == null:
		reason = "no primary provider"
	elif session_attempt_limit >= 0 and _attempts_made >= session_attempt_limit:
		reason = "session limit reached"
	else:
		for attempt in range(max_retries + 1):
			if session_attempt_limit >= 0 and _attempts_made >= session_attempt_limit:
				reason = "session limit reached"
				break
			_attempts_made += 1
			var r: Dictionary = await primary.get_line(npc, context, player_text)
			if r.get("ok", false):
				return _normalize(r, "ai", "")
			reason = str(r.get("error", "unknown error"))
			if not bool(r.get("retryable", true)):
				break
	var f: Dictionary = await fallback.get_line(npc, context, player_text)
	return _normalize(f, "scripted", reason)


static func _normalize(r: Dictionary, default_source: String, reason: String) -> Dictionary:
	return {
		"ok": true,
		"line": str(r.get("line", ScriptedProvider.SAFE_DEFAULT)),
		"emotion": str(r.get("emotion", "neutral")),
		"intent": str(r.get("intent", "chat")),
		"source": str(r.get("source", default_source)),
		"fallback_reason": reason,
	}
