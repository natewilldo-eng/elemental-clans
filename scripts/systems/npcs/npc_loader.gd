class_name NPCLoader
extends RefCounted
## Loads NPC definitions from data/npcs/*.json.

const REQUIRED_KEYS: Array[String] = ["id", "display_name", "persona_prompt", "fallback_lines"]


## Returns {} (and logs an error) if the file is missing, malformed, or lacks required keys.
static func load_npc(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("NPCLoader: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_error("NPCLoader: %s is not a JSON object" % path)
		return {}
	for key in REQUIRED_KEYS:
		if not parsed.has(key):
			push_error("NPCLoader: %s is missing '%s'" % [path, key])
			return {}
	return parsed


## Returns {npc_id: npc_dict} for every valid file in the folder.
static func load_all(dir_path: String = "res://data/npcs") -> Dictionary:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			var npc := load_npc(dir_path.path_join(file_name))
			if not npc.is_empty():
				out[str(npc["id"])] = npc
	return out
