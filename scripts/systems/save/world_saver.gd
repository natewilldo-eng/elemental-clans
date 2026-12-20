class_name WorldSaver
extends Node
## HOST only. Saves the world with WorldSave every AUTOSAVE_SECONDS, when the game closes or leaves
## the world, and whenever save_now() is called (the Save button).
##
## What is saved (WorldSave envelope, format_version 4):
##   terrain_version the TerrainGenerator.VERSION the world was made with (checked on load)
##   world          the host's WorldEditLog (seed, seq and every edit)
##   pets           [the cat]: PetStateMachine.to_dict() plus "pos" [x, y, z] and "sitting" (both
##                  optional: a pet without them starts beside the spawn, not sitting), and "owner"
##                  (the name of the player who claimed it; optional, "" = nobody's) and "owner_id"
##                  (their player ID; "" = nobody's, or a Spike 2 claim known only by name)
##   structures     {opened_chests: [...]}: chests already emptied (from `opened_chests`)
##   host_inventory the host's own Inventory.to_dict() (carries its own format_version). Optional:
##                  saves without it load with the starter kit, so older saves stay valid.
## Guests' inventories are NOT saved: peer ids are random every session, so there is nothing yet to
## match a returning guest to.

## Emitted after every save attempt with WorldSave.save()'s result ({ok, error}).
signal saved(result: Dictionary)

const AUTOSAVE_SECONDS := 120.0
const WORLDS_DIR := "user://worlds"

var path: String
var building: BuildingController
## The host's own inventory (saved as host_inventory).
var inventory: Inventory
## Callable() -> Array of opened chest keys (StructureSync.opened_keys). Optional.
var opened_chests: Callable
## Callable() -> Array of pet dictionaries (PetSync.to_save). Optional.
var pets: Callable

var _done_on_exit := false


## Where world `world_name` is saved.
static func path_for(world_name: String) -> String:
	return "%s/%s.json" % [WORLDS_DIR, world_name.validate_filename()]


## True if a save (or its backup) exists for `world_name`.
static func has_save(world_name: String) -> bool:
	var p := path_for(world_name)
	return FileAccess.file_exists(p) or FileAccess.file_exists(p + ".bak")


## The envelope WorldSave writes for this world.
static func make_envelope(log: WorldEditLog, host_inventory: Inventory, chests: Array = [], pet_dicts: Array = []) -> Dictionary:
	var env := WorldSave.build_envelope(log, pet_dicts, chests)
	if host_inventory != null:
		env["host_inventory"] = host_inventory.to_dict()
	return env


## The world's cat from a loaded envelope, caught up on the time the game was closed:
## {machine: PetStateMachine, pos: Vector3 (if saved), sitting: bool, was_lost: bool, owner: String,
## owner_id: String},
## or {} if none.
static func pet_from(envelope: Dictionary, now_unix: float) -> Dictionary:
	var machines := WorldSave.restore_pets(envelope, now_unix)
	if machines.is_empty():
		return {}
	var d: Dictionary = (envelope.pets as Array).filter(func(p: Variant) -> bool: return p is Dictionary)[0]
	var out := {"machine": machines[0], "sitting": d.get("sitting") == true, "was_lost": d.get("state") == "lost",
		"owner": d.get("owner") if d.get("owner") is String else "",
		"owner_id": d.get("owner_id") if GameSettings.is_valid_id(d.get("owner_id")) else ""}
	var p: Variant = d.get("pos")
	if p is Array and (p as Array).size() == 3 and (p as Array).all(func(v: Variant) -> bool: return v is float or v is int):
		var v := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if v.is_finite():
			out["pos"] = v
	return out


## Opened chest keys from a loaded envelope ([] if none).
static func opened_chests_from(envelope: Dictionary) -> Array:
	var s: Variant = envelope.get("structures")
	var keys: Variant = s.get("opened_chests") if s is Dictionary else null
	return (keys as Array).filter(func(k: Variant) -> bool: return k is String) if keys is Array else []


## Restores the host's inventory from a loaded envelope, or null if the save has none.
static func inventory_from(envelope: Dictionary, registry: ItemRegistry) -> Inventory:
	var d: Variant = envelope.get("host_inventory")
	return Inventory.from_dict(d, registry) if d is Dictionary else null


func setup(p_path: String, p_building: BuildingController, p_inventory: Inventory) -> void:
	path = p_path
	building = p_building
	inventory = p_inventory


func _ready() -> void:
	var timer := Timer.new()
	timer.name = "Autosave"
	timer.wait_time = AUTOSAVE_SECONDS
	timer.timeout.connect(save_now)
	add_child(timer)
	timer.start()


## Saves now. Returns {ok, error}.
func save_now() -> Dictionary:
	var r := WorldSave.save(path, make_envelope(building.edit_log, inventory,
		opened_chests.call() if opened_chests.is_valid() else [], pets.call() if pets.is_valid() else []))
	if r.ok:
		print("WorldSaver: saved %s (seq %d)" % [path, building.edit_log.seq])
	else:
		push_warning("WorldSaver: could not save %s (%s)" % [path, r.error])
	saved.emit(r)
	return r


func _notification(what: int) -> void:
	# The window is closing (the game quits right after) or the world is being left.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not _done_on_exit and building != null:
			_done_on_exit = true
			save_now()
