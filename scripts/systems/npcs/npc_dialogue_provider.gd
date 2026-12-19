class_name NPCDialogueProvider
extends RefCounted
## Interface for anything that can produce an NPC line. Gameplay code talks ONLY to this
## interface (usually through DialogueService), never to Gemini or HTTP directly.
##
## Call with:  var result: Dictionary = await provider.get_line(npc, context, player_text)
##
## Success: {ok: true, line, emotion, intent, source}
## Failure: {ok: false, error: String, retryable: bool}
##
## Providers return TEXT ONLY. They must never touch inventory, pets, quests or the world.


func get_line(_npc: Dictionary, _context: Dictionary, _player_text: String) -> Dictionary:
	push_error("NPCDialogueProvider.get_line() is not implemented")
	return fail("not implemented", false)


static func fail(error: String, retryable: bool) -> Dictionary:
	return {"ok": false, "error": error, "retryable": retryable}
