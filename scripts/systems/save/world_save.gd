class_name WorldSave
extends RefCounted
## Versioned, crash-safe world saves.
##
## Envelope: {format_version, saved_unix, world: <WorldEditLog.to_dict()>, pets: [<pet dicts>]}
## Write path: write .tmp -> verify it parses -> rotate current file to .bak -> rename .tmp into place.
## Load path: main file, then .bak if the main file is missing/corrupt.
## Saves from a NEWER game version are refused (never silently downgraded).
##
## To change the format: bump FORMAT_VERSION and add an `if v < N:` step in migrate().

const FORMAT_VERSION := 1
## Pets "live on" while the game is closed, but never more than this much.
const MAX_OFFLINE_CATCHUP_SECONDS := 86400.0


static func build_envelope(log: WorldEditLog, pets: Array = []) -> Dictionary:
	var pet_dicts: Array = []
	for p in pets:
		pet_dicts.append(p.to_dict() if p is PetStateMachine else p)
	return {
		"format_version": FORMAT_VERSION,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"world": log.to_dict(),
		"pets": pet_dicts,
	}


## Result: {ok, envelope, error}.
static func migrate(env: Dictionary) -> Dictionary:
	var v := WorldEditLog.int_or(env.get("format_version"), 0)
	if v > FORMAT_VERSION:
		return {"ok": false, "envelope": {}, "error": "newer_version"}
	var data := env.duplicate(true)
	if v < 1:
		data["format_version"] = 1 # v0 -> v1: version stamp only
	# if v < 2: ...future migration steps go here, in order...
	return {"ok": true, "envelope": data, "error": ""}


## Result: {ok, error}.
static func save(path: String, envelope: Dictionary) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(_abs(path.get_base_dir()))
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "cannot_write (%d)" % FileAccess.get_open_error()}
	f.store_string(JSON.stringify(envelope))
	f.close()
	if not (_read_json(tmp) is Dictionary):
		DirAccess.remove_absolute(_abs(tmp))
		return {"ok": false, "error": "verify_failed"}
	var bak := path + ".bak"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(_abs(bak))
		DirAccess.rename_absolute(_abs(path), _abs(bak))
	var err := DirAccess.rename_absolute(_abs(tmp), _abs(path))
	if err != OK:
		return {"ok": false, "error": "rename_failed (%d)" % err}
	return {"ok": true, "error": ""}


## Result: {ok, envelope, log, dropped, used_backup, error}. error is "not_found", "corrupt" or "newer_version".
static func load(path: String) -> Dictionary:
	var any_exists := false
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		any_exists = true
		var data: Variant = _read_json(candidate)
		if not (data is Dictionary):
			continue
		var m := migrate(data)
		if not m["ok"]:
			return {"ok": false, "error": m["error"]} # refuse; do not fall back to an older backup
		var world: Variant = m["envelope"].get("world")
		if not (world is Dictionary):
			continue
		var r := WorldEditLog.from_dict(world)
		if not r["ok"]:
			return {"ok": false, "error": r["error"]}
		return {
			"ok": true, "envelope": m["envelope"], "log": r["log"], "dropped": r["dropped"],
			"used_backup": candidate != path, "error": "",
		}
	return {"ok": false, "error": "corrupt" if any_exists else "not_found"}


## Rebuilds pets from a loaded envelope and lets them "live" through the time the game was closed.
static func restore_pets(envelope: Dictionary, now_unix: float) -> Array[PetStateMachine]:
	var elapsed := now_unix - float(WorldEditLog.int_or(envelope.get("saved_unix"), int(now_unix)))
	elapsed = clampf(elapsed, 0.0, MAX_OFFLINE_CATCHUP_SECONDS) # clock skew can't rewind or overshoot
	var out: Array[PetStateMachine] = []
	if envelope.get("pets") is Array:
		for d in envelope["pets"]:
			if d is Dictionary:
				var pet := PetStateMachine.from_dict(d)
				pet.advance(elapsed, 10.0)
				out.append(pet)
	return out


static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


static func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK:
		return null
	return j.data
