class_name ScriptedProvider
extends NPCDialogueProvider
## Offline provider: picks hand-written lines from npc["fallback_lines"][situation].
## Never fails and never repeats the same line twice in a row when alternatives exist.

const SAFE_DEFAULT := "The wind stirs, and for a moment there is only quiet."

var rng := RandomNumberGenerator.new()
var _last_index: Dictionary = {}


func get_line(npc: Dictionary, context: Dictionary, _player_text: String) -> Dictionary:
	var situation: String = DialogueContext.sanitize(context)["situation"]
	var bank: Dictionary = {}
	if npc.get("fallback_lines") is Dictionary:
		bank = npc["fallback_lines"]
	var lines: Array = bank.get(situation, [])
	if lines.is_empty():
		lines = bank.get("chat", [])
	var line := SAFE_DEFAULT
	if not lines.is_empty():
		var key := "%s/%s" % [str(npc.get("id", "")), situation]
		var idx := rng.randi_range(0, lines.size() - 1)
		if lines.size() > 1 and idx == int(_last_index.get(key, -1)):
			idx = (idx + 1) % lines.size()
		_last_index[key] = idx
		line = str(lines[idx])
	var intent := "chat"
	if situation == "greet" or situation == "farewell":
		intent = situation
	return {
		"ok": true,
		"line": line,
		"emotion": str(npc.get("default_emotion", "warm")),
		"intent": intent,
		"source": "scripted",
	}
