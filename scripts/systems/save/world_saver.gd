class_name WorldSaver
extends Node
## HOST only. Saves the world with WorldSave every AUTOSAVE_SECONDS, when the game closes or leaves
## the world, and whenever save_now() is called (the Save button).
##
## What is saved (WorldSave envelope, format_version 9):
##   terrain_version the TerrainGenerator.VERSION the world was made with (checked on load)
##   world          the host's WorldEditLog (seed, seq and every edit)
##   pets           one per pet, not wild creatures (PetSync.to_save): PetStateMachine.to_dict() plus
##                  "id" ("p1", ..., or a wild spot's key), "wild_key" (the spot a tamed creature came from, or ""),
##                  "coat" (which of its species' coats; 0 if missing), "species" (data/pets), "name" ("" = the species' default), "pos" [x, y, z] and "sitting" (both
##                  optional: a pet without them starts beside the spawn, not sitting), and "owner"
##                  (the name of the player who claimed it; optional, "" = nobody's) and "owner_id"
##                  (their player ID; "" = nobody's, or a Spike 2 claim known only by name)
##   structures     {treasure: {...}}: who has emptied which chest (from `treasure`)
##   host_inventory the host's own Inventory.to_dict() (carries its own format_version). Optional:
##                  saves without it load with the starter kit, so older saves stay valid.
##   guest_inventories {player ID: Inventory.to_dict()}: every guest who has played here (EditSync).
##                  A returning guest gets theirs back. Optional.
##   time           {hour, day}: the time of day and days gone by (DayNight; day from format 8). Optional: a world without it starts at the
##                  usual start hour.
##   pet_trust      PetTrust.to_dict(): how far players have got taming wild creatures (format 8)
##   freed          PetSync.freed: {wild spot: the name of the pet released there} (format 17)
##   folk           Homecoming.to_save(): {mended place: {since, here, lanterns}} (format 18)
##   memory         MemorySync.to_save(): {player ID: [verse IDs remembered]} (format 9)
##   trails         TrailSync.to_save(): {trail id: how many of its notes have been read} (format 22)
##   booklets       BookletSync.to_save(): {player ID: Booklet record} (format 21)
##   saplings       [[x, y, z, seconds_left], ...]: how long each planted sapling still has to grow
##                  (SaplingGrower). Optional: saplings not listed start their wait again.

## Emitted after every save attempt with WorldSave.save()'s result ({ok, error}).
signal saved(result: Dictionary)

const AUTOSAVE_SECONDS := 120.0
## A save being written on a worker thread (save_beside), or -1; how it went, and up to which edit it goes.
var _task := -1
var _beside: Dictionary = {}
var _beside_seq := 0
const WORLDS_DIR := "user://worlds"
## Most guest inventories read from a save (a family world never gets near this).
const MAX_GUEST_INVENTORIES := 64

var path: String
var building: BuildingController
## The host's own inventory (saved as host_inventory).
var inventory: Inventory
## Callable() -> Dictionary: who has emptied which chest (StructureSync.to_save). Optional.
var treasure: Callable
## Callable() -> Array of pet dictionaries (PetSync.to_save). Optional.
var pets: Callable
## Callable() -> Dictionary of guest inventories (EditSync.guest_inventories_to_save). Optional.
var guest_inventories: Callable
## Callable() -> float, the hour of day (DayNight). Optional.
var hour: Callable
## Returns the day count (DayClock.day), saved in "time" with the hour.
var day: Callable
## Returns PetTrust.to_dict() (S3-7), saved as "pet_trust".
var pet_trust: Callable
## Returns PetSync.freed (S5-31), saved as "freed".
var freed: Callable
## Returns MemorySync.to_save() (S3-10), saved as "memory".
var memory: Callable
## Callable() -> Array of sapling timers (SaplingGrower.to_save). Optional.
var saplings: Callable
## Returns CompassSync.to_save() (S4-14), saved as "discoveries".
var discoveries: Callable
## Returns CompassSync.rumors (S12-4), saved as "rumors".
var rumors: Callable
## Returns HealthSync.to_save() (S4-15), saved as "health".
var health: Callable
## Returns HungerSync.to_save() (S7-20), saved as "hunger".
var hunger: Callable
## Returns PlaceSync.to_save(), saved as "places".
var places: Callable

## Returns JeepFleet.to_save() (S5-24), saved as "jeeps".
var jeeps: Callable
## Called before anything is saved, so that nothing is halfway (a falling tree, S7-19).
var settle: Callable
## Returns BoatSync.to_save() (S7-18), saved as "boats".
var boats: Callable
## Returns PlaneFleet.to_save() (S20-4), saved as "planes".
var planes: Callable
## Returns MapSync.to_save() (S20-2), saved as "map".
var map: Callable
## Returns SledRuns.to_save() (S18-3), saved as "sled_runs".
var sled_runs: Callable
## Returns SubSync.to_save() (S24-4), saved as "subs".
var subs: Callable
## Returns SkiffSync.to_save() (S27-2), saved as "skiffs".
var skiffs: Callable
## Returns DuneSync.to_save() (S27-2), saved as "sand".
var dunes: Callable
## Returns SledSync.to_save() (S15-4), saved as "sleds".
var sleds: Callable
## Returns PuzzleSync.to_save() (S5-11), saved as "puzzles".
var puzzles: Callable
## Returns TrailSync.to_save() (S6-4), saved as "trails".
var trails: Callable

## Returns Homecoming.to_save() (S5-32), saved as "folk".
var folk: Callable
## Returns StorageSync.to_save() (S5-27), saved as "storage".
var storage: Callable
## Returns SignSync.to_save() (S6-8), saved as "signs".
var signs: Callable
## Returns WaystoneSync.to_save() (S7-13), saved as "waystones".
var waystones: Callable
## Returns TapeSync.to_save() (S7-6), saved as "tapes".
var tapes: Callable
## Returns AirfieldSync.to_save() (S20-3), saved as "airfield".
var airfield: Callable
## Returns StorySync.to_save() (S10-1), saved as "story".
var story: Callable
## Returns ThiefSync.to_save() (S14-1), saved as "thief".
var thief: Callable
## Returns ShipSync.to_save() (S14-2), saved as "ship".
var ship: Callable
## Returns TownSync.to_save() (S15-1), saved as "towns".
var towns: Callable
## Returns KingSync.to_save() (S14-3), saved as "king".
var king: Callable
## Returns LightspireSync.to_save() (S22-1), saved as "lightspire".
var lightspire: Callable
## Returns WindTowers.to_save() (S23-5), saved as "wind_towers".
var wind_towers: Callable
## Returns TideSync.to_save() (S24-2), saved as "tides".
var tides: Callable
## Returns SpringSync.to_save() (S27-4), saved as "spring".
var spring: Callable
## Returns GledeSync.to_save() and GreatLamps.to_save() (S28-4), saved as "glede" and "great_lamps".
var glede: Callable
var great_lamps: Callable
## Returns GiltSync.to_save() (S27-3), saved as "gilt".
var gilt: Callable
## Returns RimeSync.to_save() (S25-3), saved as "rime".
var rime: Callable
## Returns FrostSync.to_save() (S25-2), saved as "frost".
var frost: Callable
## Returns DeepDoors.to_save() (S28-3), saved as "deep_doors".
var deep_doors: Callable
## Returns ColdWatch.to_save() (S25-1), saved as "cold".
var cold: Callable
## Returns SalvorSync.to_save() (S24-3), saved as "salvor".
var salvor: Callable
## Returns StormSync.to_save() (S23-3), saved as "storm".
var storm: Callable
## Returns EndingSync.to_save() (S17-1), saved as "ending".
var ending: Callable
## Returns VillageSync.to_save() (S6-9), saved as "villages".
var villages: Callable
## Returns TradeSync.to_save() (S8-1), saved as "trades".
var trades: Callable
## Returns Cloudbells.to_save() (S8-13), saved as "cloudbells".
var cloudbells: Callable
## Returns ChristmasSync.to_save() (S6-10), saved as "christmas".
var christmas: Callable
## Returns CharacterSync.to_save() (S6-11), saved as "characters".
var characters: Callable

## Returns BookletSync.to_save() (S6-1), saved as "booklets".
var booklets: Callable

var _done_on_exit := false


## Where world `world_name` is saved.
static func path_for(world_name: String) -> String:
	return "%s/%s.json" % [WORLDS_DIR, world_name.validate_filename()]


## True if a save (or its backup) exists for `world_name`.
static func has_save(world_name: String) -> bool:
	var p := path_for(world_name)
	return FileAccess.file_exists(p) or FileAccess.file_exists(p + ".bak")


## The envelope WorldSave writes for this world. `extras`: more top-level fields (guest_inventories,
## time, saplings), each optional.
static func make_envelope(log: WorldEditLog, host_inventory: Inventory, treasure_now: Dictionary = {}, pet_dicts: Array = [], extras: Dictionary = {}) -> Dictionary:
	var env := WorldSave.build_envelope(log, pet_dicts, treasure_now)
	env.merge(extras)
	if host_inventory != null:
		env["host_inventory"] = host_inventory.to_dict()
	return env


## Every pet from a loaded envelope, caught up on the time the game was closed, as pet_from() gives
## each (plus "id", "species", "name" when saved). At most PetSync.MAX_PETS.
static func pets_from(envelope: Dictionary, now_unix: float) -> Array:
	var machines := WorldSave.restore_pets(envelope, now_unix)
	var dicts: Array = (envelope.pets as Array).filter(func(p: Variant) -> bool: return p is Dictionary) \
		if envelope.get("pets") is Array else []
	var out: Array = []
	for i in mini(machines.size(), PetSync.MAX_PETS):
		out.append(_pet_entry(dicts[i], machines[i]))
	return out


## The world's cat from a loaded envelope, caught up on the time the game was closed:
## {machine: PetStateMachine, pos: Vector3 (if saved), sitting: bool, was_lost: bool, owner: String,
## owner_id: String},
## or {} if none.
static func pet_from(envelope: Dictionary, now_unix: float) -> Dictionary:
	var all := pets_from(envelope, now_unix)
	return all[0] if not all.is_empty() else {}


static func _pet_entry(d: Dictionary, machine: PetStateMachine) -> Dictionary:
	var out := {"machine": machine, "sitting": d.get("sitting") == true, "was_lost": d.get("state") == "lost",
		"owner": d.get("owner") if d.get("owner") is String else "",
		"owner_id": d.get("owner_id") if GameSettings.is_valid_id(d.get("owner_id")) else ""}
	for field: String in ["id", "species", "name", "wild_key"]:
		if d.get(field) is String:
			out[field] = d[field]
	var coat: Variant = d.get("coat")
	if (coat is float or coat is int) and is_finite(float(coat)):
		out["coat"] = clampi(int(coat), 0, 64)
	var h: Variant = d.get("at_home")
	if h is Array and (h as Array).size() == 3 and (h as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and absf(float(v)) < 1.0e7):
		out["at_home"] = Vector3i(int(h[0]), int(h[1]), int(h[2]))
	if d.get("care") is Dictionary:
		out["care"] = d.care
	var p: Variant = d.get("pos")
	if p is Array and (p as Array).size() == 3 and (p as Array).all(func(v: Variant) -> bool: return v is float or v is int):
		var v := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if v.is_finite():
			out["pos"] = v
	return out


## Who has emptied which chest, from a loaded envelope ({} if nothing; StructureSync.load_saved checks it).
static func treasure_from(envelope: Dictionary) -> Dictionary:
	var s: Variant = envelope.get("structures")
	var t: Variant = s.get("treasure") if s is Dictionary else null
	return t if t is Dictionary else {}


## Guests' kept inventories from a loaded envelope: player ID -> Inventory ({} if none). Entries
## with an unusable ID or data are skipped; at most MAX_GUEST_INVENTORIES are read.
static func guest_inventories_from(envelope: Dictionary, registry: ItemRegistry) -> Dictionary:
	var out := {}
	var d: Variant = envelope.get("guest_inventories")
	if not d is Dictionary:
		return out
	for pid: Variant in d:
		if out.size() >= MAX_GUEST_INVENTORIES:
			break
		if GameSettings.is_valid_id(pid) and d[pid] is Dictionary:
			out[pid] = Inventory.from_dict(d[pid], registry)
	return out


## The saved hour of day (0..24), or -1.0 if the save has none.
## The saved day count (DayClock.day), or 0.
static func day_from(envelope: Dictionary) -> int:
	var t: Variant = envelope.get("time")
	var d: Variant = t.get("day") if t is Dictionary else null
	return clampi(int(d), 0, 1000000000) if (d is float or d is int) and is_finite(float(d)) else 0


static func hour_from(envelope: Dictionary) -> float:
	var t: Variant = envelope.get("time")
	var h: Variant = t.get("hour") if t is Dictionary else null
	if (h is float or h is int) and is_finite(float(h)):
		return DayClock.wrap_hour(float(h))
	return -1.0


## Saved sapling timers: [[x, y, z, seconds_left], ...] with only well-formed entries ([] if none).
static func saplings_from(envelope: Dictionary) -> Array:
	var s: Variant = envelope.get("saplings")
	if not s is Array:
		return []
	return (s as Array).filter(func(e: Variant) -> bool:
		return e is Array and (e as Array).size() == 4 \
			and (e as Array).all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(float(v))))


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
	timer.timeout.connect(save_beside)
	add_child(timer)
	timer.start()


## S6-25: saves without holding up the game (the autosave): everything is copied now, and written and checked on a
## worker thread. `saved` follows when it is done. One at a time: save_now() waits for it.
func save_beside() -> void:
	_finish()
	var env := _envelope().duplicate(true)
	var to := path
	var result := {}
	_beside = result
	_beside_seq = building.edit_log.seq
	_task = WorkerThreadPool.add_task(func() -> void: result.merge(WorldSave.save(to, env)), false, "saving the world")


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()


## Waits for a save that is being written, if there is one, and tells how it went.
func _finish() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_tell(_beside, _beside_seq)


func _tell(r: Dictionary, seq: int) -> void:
	if r.ok:
		print("WorldSaver: saved %s (seq %d)" % [path, seq])
	else:
		push_warning("WorldSaver: could not save %s (%s)" % [path, r.error])
	saved.emit(r)


## Saves now. Returns {ok, error}.
func save_now() -> Dictionary:
	_finish()  # (never two at once, and the newest last)
	var r := WorldSave.save(path, _envelope())
	_tell(r, building.edit_log.seq)
	return r


## All there is to save, as it is now.
func _envelope() -> Dictionary:
	if settle.is_valid():
		settle.call()
	var extras := {}
	if guest_inventories.is_valid():
		extras["guest_inventories"] = guest_inventories.call()
	if hour.is_valid():
		extras["time"] = {"hour": hour.call(), "day": day.call() if day.is_valid() else 0}
	if pet_trust.is_valid():
		extras["pet_trust"] = pet_trust.call()
	if freed.is_valid():
		extras["freed"] = freed.call()
	if memory.is_valid():
		extras["memory"] = memory.call()
	if saplings.is_valid():
		extras["saplings"] = saplings.call()
	if discoveries.is_valid():
		extras["discoveries"] = discoveries.call()
	if rumors.is_valid():
		extras["rumors"] = rumors.call()
	if health.is_valid():
		extras["health"] = health.call()
	if hunger.is_valid():
		extras["hunger"] = hunger.call()
	if places.is_valid():
		extras["places"] = places.call()
	if jeeps.is_valid():
		extras["jeeps"] = jeeps.call()
	if boats.is_valid():
		extras["boats"] = boats.call()
	if planes.is_valid():
		extras["planes"] = planes.call()
	if map.is_valid():
		extras["map"] = map.call()
	if sled_runs.is_valid():
		extras["sled_runs"] = sled_runs.call()
	if skiffs.is_valid():
		extras["skiffs"] = skiffs.call()
	if dunes.is_valid():
		extras["sand"] = dunes.call()
	if subs.is_valid():
		extras["subs"] = subs.call()
	if sleds.is_valid():
		extras["sleds"] = sleds.call()
	if puzzles.is_valid():
		extras["puzzles"] = puzzles.call()
	if trails.is_valid():
		extras["trails"] = trails.call()
	if folk.is_valid():
		extras["folk"] = folk.call()
	if storage.is_valid():
		extras["storage"] = storage.call()
	if signs.is_valid():
		extras["signs"] = signs.call()
	if waystones.is_valid():
		extras["waystones"] = waystones.call()
	if tapes.is_valid():
		extras["tapes"] = tapes.call()
	if thief.is_valid():
		extras["thief"] = thief.call()
	if ship.is_valid():
		extras["ship"] = ship.call()
	if towns.is_valid():
		extras["towns"] = towns.call()
	if lightspire.is_valid():
		extras["lightspire"] = lightspire.call()
	if spring.is_valid():
		extras["spring"] = spring.call()
	if glede.is_valid():
		extras["glede"] = glede.call()
	if great_lamps.is_valid():
		extras["great_lamps"] = great_lamps.call()
	if gilt.is_valid():
		extras["gilt"] = gilt.call()
	if rime.is_valid():
		extras["rime"] = rime.call()
	if frost.is_valid():
		extras["frost"] = frost.call()
	if deep_doors.is_valid():
		extras["deep_doors"] = deep_doors.call()
	if cold.is_valid():
		extras["cold"] = cold.call()
	if salvor.is_valid():
		extras["salvor"] = salvor.call()
	if tides.is_valid():
		extras["tides"] = tides.call()
	if wind_towers.is_valid():
		extras["wind_towers"] = wind_towers.call()
	if storm.is_valid():
		extras["storm"] = storm.call()
	if king.is_valid():
		extras["king"] = king.call()
	if ending.is_valid():
		extras["ending"] = ending.call()
	if airfield.is_valid():
		extras["airfield"] = airfield.call()
	if story.is_valid():
		extras["story"] = story.call()
	if villages.is_valid():
		extras["villages"] = villages.call()
	if trades.is_valid():
		extras["trades"] = trades.call()
	if cloudbells.is_valid():
		extras["cloudbells"] = cloudbells.call()
	if christmas.is_valid():
		extras["christmas"] = christmas.call()
	if characters.is_valid():
		extras["characters"] = characters.call()
	if booklets.is_valid():
		extras["booklets"] = booklets.call()
	return make_envelope(building.edit_log, inventory,
		treasure.call() if treasure.is_valid() else {}, pets.call() if pets.is_valid() else [], extras)


func _notification(what: int) -> void:
	# The window is closing (the game quits right after) or the world is being left.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not _done_on_exit and building != null:
			_done_on_exit = true
			save_now()
	elif what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)  # (nothing may be left running when the game closes)
		_task = -1
