class_name WorldSave
extends RefCounted
## Versioned, crash-safe world saves.
##
## Envelope: {format_version, terrain_version, saved_unix, world: <WorldEditLog.to_dict()>, pets: [<pet dicts>],
##            structures: {treasure: {<chest key>: {first: <name>, by: [<player IDs>]}}}}
##
## terrain_version is the terrain version that made the ground under the saved edits. Edits are stored
## on top of generated terrain, so the world is always built with that same version (the game keeps
## TerrainGenerator.OLDEST_SUPPORTED..VERSION working). A save whose version this game cannot build is
## refused, not repaired.
##
## Write path: write .tmp -> verify it parses -> rotate current file to .bak -> rename .tmp into place.
## Load path: main file, then .bak if the main file is missing/corrupt.
## Saves from a NEWER game version, or from a different terrain version, are refused (never silently downgraded).
##
## To change the format: bump FORMAT_VERSION and add an `if v < N:` step in migrate().

const FORMAT_VERSION := 68
## Pets "live on" while the game is closed, but never more than this much.
const MAX_OFFLINE_CATCHUP_SECONDS := 86400.0


## `treasure`: who has emptied which structure chest (StructureSync.to_save).
static func build_envelope(log: WorldEditLog, pets: Array = [], treasure: Dictionary = {}) -> Dictionary:
	var pet_dicts: Array = []
	for p in pets:
		pet_dicts.append(p.to_dict() if p is PetStateMachine else p)
	return {
		"format_version": FORMAT_VERSION,
		"terrain_version": TerrainGenerator.version,  # the version the world is being played with
		"saved_unix": int(Time.get_unix_time_from_system()),
		"world": log.to_dict(),
		"pets": pet_dicts,
		"structures": {"treasure": treasure.duplicate(true)},
		"closed_catacombs": Catacombs.closed.keys(),  # city squares with no halls under them in this world (S5-36)
		"closed_mazes": Mazes.closed.keys(),  # hedge mazes that are not there (S7-9)
		"closed_caves": Caves.closed.keys(),  # nor these caves (S8-2)
		"closed_thrones": ThroneHalls.closed.keys(),  # nor these halls of the Hollow King (S14-3)
		"kept_woods": DeepLands.kept.keys(),  # where Underhaven stays as version 19 made it (S28-2)
		"closed_ways": DeepWays.closed.keys(),  # nor these ways down into Underhaven (S28-1)
	}


## Result: {ok, envelope, error}.
static func migrate(env: Dictionary) -> Dictionary:
	var v := WorldEditLog.int_or(env.get("format_version"), 0)
	if v > FORMAT_VERSION:
		return {"ok": false, "envelope": {}, "error": "newer_version"}
	var data := env.duplicate(true)
	if v < 1:
		data["format_version"] = 1 # v0 -> v1: version stamp only
	if v < 2:
		# v1 -> v2: record the terrain version. Every v1 save was made by TerrainGenerator v1.
		data["terrain_version"] = 1
		data["format_version"] = 2
	if v < 3:
		# v2 -> v3: structure state (S2-5). Older worlds had no structures, so nothing was opened.
		data["structures"] = {"opened_chests": []}
		data["format_version"] = 3
	if v < 4:
		# v3 -> v4: pets are owned by player ID (S3-0). Older saves knew only the owner's name; "" means
		# "not known yet", and the first player to join with that name becomes the owner (PetSync).
		if data.get("pets") is Array:
			for p: Variant in data["pets"]:
				if p is Dictionary and not (p as Dictionary).has("owner_id"):
					p["owner_id"] = ""
		data["format_version"] = 4
	if v < 5:
		# v4 -> v5: guests' inventories, the time of day and sapling timers (S3-1). All optional:
		# older worlds had no guest inventories kept, start at the usual hour, and their saplings
		# start their wait again.
		data["guest_inventories"] = {}
		data["format_version"] = 5
	if v < 6:
		# v5 -> v6: many pets (S3-5). Each pet gets an ID, a species and a name; every older save had
		# only the cat, Biscuit ("" name = the species' default name).
		if data.get("pets") is Array:
			var n := 0
			for p: Variant in data["pets"]:
				if p is Dictionary:
					n += 1
					p["id"] = "p%d" % n
					p["species"] = "cat"
					p["name"] = ""
		data["format_version"] = 6
	if v < 7:
		# v6 -> v7: wild creatures (S3-6). A pet tamed from the wild keeps its spot's key so the spot stays
		# empty; older pets never were wild.
		if data.get("pets") is Array:
			for p: Variant in data["pets"]:
				if p is Dictionary and not (p as Dictionary).has("wild_key"):
					p["wild_key"] = ""
		data["format_version"] = 7
	if v < 8:
		# v7 -> v8: taming progress (S3-7) and a day count. Older worlds start both from nothing.
		if not data.get("pet_trust") is Dictionary:
			data["pet_trust"] = {}
		if data.get("time") is Dictionary and not (data["time"] as Dictionary).has("day"):
			data["time"]["day"] = 0
		data["format_version"] = 8
	if v < 9:
		# v8 -> v9: which verses each player has remembered at the memory stones (S3-10).
		if not data.get("memory") is Dictionary:
			data["memory"] = {}
		data["format_version"] = 9
	if v < 10:
		# v9 -> v10: the landmarks each player has found, for the compass bar (S4-14). Older worlds:
		# nothing found yet.
		if not data.get("discoveries") is Dictionary:
			data["discoveries"] = {}
		data["format_version"] = 10
	if v < 11:
		# v10 -> v11: hearts (S4-15). Older worlds are not Peaceful (they had no dangers before, and
		# can be made Peaceful only when new); nobody has slept in a bed to wake in yet.
		if not data.get("health") is Dictionary:
			data["health"] = {"peaceful": false, "beds": {}}
		data["format_version"] = 11
	if v < 12:
		# v11 -> v12: where each player left off (PlaceSync). Older worlds: everyone starts at the spawn.
		if not data.get("places") is Dictionary:
			data["places"] = {}
		data["format_version"] = 12
	if v < 13:
		# v12 -> v13: the jeep (S5-14). Older worlds: it still stands where it was abandoned (JeepRules.home).
		if not data.get("jeep") is Dictionary:
			data["jeep"] = {}
		data["format_version"] = 13
	if v < 14:
		# v13 -> v14: the light puzzles in the old cities (S5-11). Older worlds: nobody has touched one.
		if not data.get("puzzles") is Dictionary:
			data["puzzles"] = {}
		data["format_version"] = 14
	if v < 15:
		# v14 -> v15: several jeeps (S5-24). The one there was is the first; the others stand where they were abandoned.
		data["jeeps"] = [data.get("jeep", {})]
		data.erase("jeep")
		data["format_version"] = 15
	if v < 16:
		# v15 -> v16: what is in the players' chests (S5-27). Older worlds have none.
		if not data.get("storage") is Array:
			data["storage"] = []
		data["format_version"] = 16
	if v < 17:
		# v16 -> v17: every player gets every chest once (S5-30). Older worlds kept only which chests were empty,
		# not who had them, so those can be opened once more by everyone.
		# And the names of pets that were released (S5-31): none yet.
		data["structures"] = {"treasure": {}}
		data["freed"] = {}
		data["format_version"] = 17
	if v < 18:
		# v17 -> v18: people who came back to mended places (S5-32). Older worlds: nobody yet. What is mended
		# already is noticed as soon as the world opens.
		data["folk"] = {}
		data["format_version"] = 18
	if v < 19:
		# v18 -> v19: which city squares have no halls under them (S5-36). with_catacombs() works it out for a world
		# whose terrain has none yet.
		data["closed_catacombs"] = []
		data["format_version"] = 19
	if v < 20:
		# v19 -> v20: verses are learned by heart, a set at a time (S5-41). What was remembered before stays so.
		var by_player := {}
		if data.get("memory") is Dictionary:
			for pid: Variant in data["memory"]:
				if data["memory"][pid] is Array:
					by_player[pid] = {"known": data["memory"][pid], "learning": []}
		data["memory"] = by_player
		data["format_version"] = 20
	if v < 21:
		# v20 -> v21: the progress booklets (S6-1). Older worlds: begun as soon as the world opens, from what each
		# player has found, tamed and learned already.
		data["booklets"] = {}
		data["format_version"] = 21
	if v < 22:
		# v21 -> v22: scavenger trails (S6-4). Older worlds: nobody has begun one.
		data["trails"] = {}
		data["format_version"] = 22
	if v < 23:
		# v22 -> v23: how well each pet is looked after (S6-5, "care"). Older pets: well fed, and new friends (PetCare).
		data["format_version"] = 23
	if v < 24:
		# v23 -> v24: what is written on signs (S6-8). Older worlds have none.
		if not data.get("signs") is Array:
			data["signs"] = []
		data["format_version"] = 24
	if v < 25:
		# v24 -> v25: favors done for villages and the news they have heard (S6-9). Older worlds: none yet.
		if not data.get("villages") is Dictionary:
			data["villages"] = {}
		data["format_version"] = 25
	if v < 26:
		# v25 -> v26: Christmas (S6-10): presents, and what is put up in villages. Older worlds have none.
		if not data.get("christmas") is Dictionary:
			data["christmas"] = {}
		# And who has played here (S6-11): written down from now on.
		if not data.get("characters") is Dictionary:
			data["characters"] = {}
		data["format_version"] = 26
	if v < 27:
		# v26 -> v27: packs to wear (S6-13): an inventory may have a "bag" and more slots. Older worlds have none; the
		# number only keeps an older game from opening this world and losing what is in those slots.
		data["format_version"] = 27
	if v < 28:
		# v27 -> v28: a booklet knows what was mended before its player came (S6-17). Those begun earlier keep all they have.
		data["format_version"] = 28
	if v < 29:
		# v28 -> v29: how hard the dangers are (S6-22). Older worlds were Peaceful or as Normal is now.
		if data.get("health") is Dictionary:
			data.health["level"] = Difficulty.PEACEFUL if data.health.get("peaceful") is bool and data.health.peaceful else Difficulty.NORMAL
		data["format_version"] = 29
	if v < 30:
		# v29 -> v30: how many memory stones each player solved (S6-29). MemorySync works out the least it can have been.
		data["format_version"] = 30
	if v < 31:
		# v30 -> v31: the Christmas sleigh (S7-0), in "christmas". Older worlds have none yet: one comes down.
		# And the tapes in tape players (S7-6): none.
		if not data.get("tapes") is Array:
			data["tapes"] = []
		data["format_version"] = 31
	if v < 32:
		# v31 -> v32: hedge mazes that are not in this world (S7-9): use_terrain_of() works it out for older ground.
		# And the Lantern Walk (S7-10), in "christmas": older worlds have not begun it.
		if not data.get("closed_mazes") is Array:
			data["closed_mazes"] = []
		data["format_version"] = 32
	if v < 33:
		# v32 -> v33: waystones, their names and who tied a compass to them (S7-13). Older worlds have none.
		if not data.get("waystones") is Dictionary:
			data["waystones"] = {}
		data["format_version"] = 33
	if v < 34:
		# v33 -> v34: rowboats (S7-18). Older worlds have none.
		if not data.get("boats") is Array:
			data["boats"] = []
		data["format_version"] = 34
	if v < 35:
		# v34 -> v35: hunger (S7-20). In older worlds everybody has just eaten.
		if not data.get("hunger") is Dictionary:
			data["hunger"] = {}
		data["format_version"] = 35
	if v < 36:
		# v35 -> v36: what village people have swapped today (S8-1). Older worlds: nothing yet.
		if not data.get("trades") is Dictionary:
			data["trades"] = {}
		# And caves that are not in this world (S8-2): use_terrain_of() works it out for older ground.
		if not data.get("closed_caves") is Array:
			data["closed_caves"] = []
		data["format_version"] = 36
	if v < 37:
		# v36 -> v37: when each sky island's next Cloudbell grows (S8-13). Older worlds: the first is ready everywhere.
		if not data.get("cloudbells") is Dictionary:
			data["cloudbells"] = {}
		data["format_version"] = 37
	if v < 38:
		# v37 -> v38: how the villages grow (S9-5), inside "villages". Older worlds: nothing built or brought yet, which is what
		# VillageSync takes a missing part for.
		data["format_version"] = 38
	if v < 39:
		# v38 -> v39: The Last Small Light (S10-1). In older worlds the letter has not come yet.
		if not data.get("story") is Dictionary:
			data["story"] = {}
		data["format_version"] = 39
	if v < 40:
		# v39 -> v40: the lamps beyond the lane (S11-4), inside "story". Older worlds: StorySync finds none and adds them.
		data["format_version"] = 40
	if v < 41:
		# v40 -> v41: what players have heard of far places (S12-4). In older worlds nobody has been told of any.
		if not data.get("rumors") is Dictionary:
			data["rumors"] = {}
		data["format_version"] = 41
	if v < 42:
		# v41 -> v42: lamps the Snuffer has put out again (S13-3), inside "story". Older worlds: none, and StorySync counts the days from now.
		data["format_version"] = 42
	if v < 43:
		# v42 -> v43: when the Snuffer was last out in the valley (S13-4), inside "story". Older worlds: never yet.
		data["format_version"] = 43
	if v < 44:
		# v43 -> v44: when the Bell Thief was last out (S14-1). Older worlds: never yet.
		if not data.get("thief") is Dictionary:
			data["thief"] = {}
		data["format_version"] = 44
	if v < 45:
		# v44 -> v45: when the Mist Captain was last out (S14-2). Older worlds: never yet.
		if not data.get("ship") is Dictionary:
			data["ship"] = {}
		data["format_version"] = 45
	if v < 46:
		# v45 -> v46: when the Hollow King was last driven off (S14-3): never yet. And his halls that are not in this world:
		# use_terrain_of() works it out for older ground.
		if not data.get("king") is Dictionary:
			data["king"] = {}
		if not data.get("closed_thrones") is Array:
			data["closed_thrones"] = []
		data["format_version"] = 46
	if v < 47:
		# v46 -> v47: who lives in the towns players have brought back to life (S15-1): nobody yet.
		if not data.get("towns") is Dictionary:
			data["towns"] = {}
		data["format_version"] = 47
	if v < 48:
		# v47 -> v48: sleds (S15-4). Older worlds have none.
		if not data.get("sleds") is Array:
			data["sleds"] = []
		data["format_version"] = 48
	if v < 49:
		# v48 -> v49: the end of the story (S17-1): the iron door is not there yet, and nobody has beaten him behind it.
		if not data.get("ending") is Dictionary:
			data["ending"] = {}
		data["format_version"] = 49
	if v < 50:
		# v49 -> v50: sled runs and their times (S18-3). Older worlds have none.
		if not data.get("sled_runs") is Dictionary:
			data["sled_runs"] = {}
		data["format_version"] = 50
	if v < 51:
		# v50 -> v51: the halves of double chests are blocks of their own (S19-1), which older games do not know. Nothing to change.
		data["format_version"] = 51
	if v < 52:
		# v51 -> v52: the map (S20-2). Empty in older worlds: it is then drawn from the places that have been found (World).
		if not data.get("map") is Dictionary:
			data["map"] = {}
		data["format_version"] = 52
	if v < 53:
		# v52 -> v53: Larkfield and its planes (S20-3, S20-4). In older worlds they have yet to come.
		if not data.get("airfield") is Dictionary:
			data["airfield"] = {}
		if not data.get("planes") is Array:
			data["planes"] = []
		data["format_version"] = 53
	if v < 54:
		# v53 -> v54: which spires of Lightspire burn (S22-1): the first. Whether there is an island: use_terrain_of() works it out.
		if not data.get("lightspire") is Dictionary:
			data["lightspire"] = {}
		data["format_version"] = 54
	if v < 55:
		# v54 -> v55: pets that live at home (S23-1: `at_home` in each). In older worlds they all come along.
		data["format_version"] = 55
	if v < 56:
		# v55 -> v56: which wind towers of the Storm Isles turn (S23-3): none yet.
		if not data.get("storm") is Dictionary:
			data["storm"] = {}
		data["format_version"] = 56
	if v < 57:
		# v56 -> v57: small wind towers and what they are set to (S23-5), and wind sails (`sail` with a boat or a plane): none yet.
		if not data.get("wind_towers") is Array:
			data["wind_towers"] = []
		data["format_version"] = 57
	if v < 58:
		# v57 -> v58: the four places round Bellhaven (S24-2): no hammer of its bell is back yet.
		if not data.get("tides") is Dictionary:
			data["tides"] = {}
		data["format_version"] = 58
	if v < 59:
		# v58 -> v59: the Salvor (S24-3): not met yet.
		if not data.get("salvor") is Dictionary:
			data["salvor"] = {}
		data["format_version"] = 59
	if v < 60:
		# v59 -> v60: submarines (S24-4). Older worlds have none.
		if not data.get("subs") is Array:
			data["subs"] = []
		data["format_version"] = 60
	if v < 61:
		# v60 -> v61: the last fire of Hoarfell that everybody warmed themselves at (S25-1): none yet. Whether the mountain is there:
		# use_terrain_of() works it out.
		if not data.get("cold") is Dictionary:
			data["cold"] = {}
		data["format_version"] = 61
	if v < 62:
		# v61 -> v62: what there is to do on the way up Hoarfell (S25-2): nothing done yet.
		if not data.get("frost") is Dictionary:
			data["frost"] = {}
		data["format_version"] = 62
	if v < 63:
		# v62 -> v63: the Rimewarden (S25-3): not met yet.
		if not data.get("rime") is Dictionary:
			data["rime"] = {}
		data["format_version"] = 63
	if v < 64:
		# v63 -> v64: what there is to do in Sandhallow, and sand skiffs (S27-2): nothing done, and none.
		if not data.get("sand") is Dictionary:
			data["sand"] = {}
		if not data.get("skiffs") is Array:
			data["skiffs"] = []
		data["format_version"] = 64
	if v < 65:
		# v64 -> v65: Madam Gilt (S27-3): not met yet.
		if not data.get("gilt") is Dictionary:
			data["gilt"] = {}
		data["format_version"] = 65
	if v < 66:
		# v65 -> v66: the spring of Sandhallow (S27-4): dry.
		if not data.get("spring") is Dictionary:
			data["spring"] = {}
		data["format_version"] = 66
	if v < 67:
		# v66 -> v67: Underhaven (S28-1): use_terrain_of() finds out which ways down have room in this world.
		if not data.get("closed_ways") is Array:
			data["closed_ways"] = []
		data["format_version"] = 67
	if v < 68:
		# v67 -> v68: the other countries of Underhaven (S28-2): use_terrain_of() finds out where the woods have to stay.
		if not data.get("kept_woods") is Array:
			data["kept_woods"] = []
		if not data.get("deep_doors") is Array:  # (S28-3)
			data["deep_doors"] = []
		for key in ["glede", "great_lamps"]:  # (S28-4)
			if not data.get(key) is Dictionary:
				data[key] = {}
		data["format_version"] = 68
	# if v < 69: ...future migration steps go here, in order...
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


## Result: {ok, envelope, log, dropped, used_backup, error}. error is "not_found", "corrupt",
## "newer_version", or "terrain_newer" / "terrain_older" when the save's `terrain_version` is outside
## `oldest`..`newest` (by default the versions this game can build).
static func load(path: String, newest: int = TerrainGenerator.VERSION, oldest: int = TerrainGenerator.OLDEST_SUPPORTED) -> Dictionary:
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
		var terrain_error := terrain_check(m["envelope"], newest, oldest)
		if terrain_error != "":
			return {"ok": false, "error": terrain_error} # refuse; never put these edits on other ground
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


## "" if `envelope` (already migrated) was made with a terrain version in `oldest`..`newest`, else
## "terrain_newer" or "terrain_older".
static func terrain_check(envelope: Dictionary, newest: int = TerrainGenerator.VERSION, oldest: int = TerrainGenerator.OLDEST_SUPPORTED) -> String:
	var saved := WorldEditLog.int_or(envelope.get("terrain_version"), -1)
	if saved > newest:
		return "terrain_newer"
	return "terrain_older" if saved < oldest else ""


## The terrain version a loaded, checked envelope was made with.
static func terrain_version_of(envelope: Dictionary) -> int:
	return WorldEditLog.int_or(envelope.get("terrain_version"), TerrainGenerator.VERSION)


## Gives the world in `save` (a successful load()) the catacombs if its terrain is version 8 (S5-36), the hedge mazes
## if it is 9 (S7-9), the caves if it is 10 (S8-2), coal and iron in the rock if it is 11 (S8-12), and the Hollow King's halls if it is 12 (S14-3), and Lightspire if it is 13 (S22-1; not where someone changed something on the spot), and the Storm Isles if it is 14 (S23-2; the same), and Bellhaven if it is 15 (S24-1; the same), and Hoarfell if it is 16 (S25-1; the same): those versions only add to the one before. Where someone has built or dug in the way, the land stays
## as it is. Sets TerrainGenerator.version, Catacombs.closed, Mazes.closed, Caves.closed and ThroneHalls.closed for the world. Returns false if its terrain cannot be built.
static func use_terrain_of(save: Dictionary) -> bool:
	var env: Dictionary = save.envelope
	var made_with := terrain_version_of(env)
	if made_with in [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]:
		var log: WorldEditLog = save.log
		var edits := {}
		for key: Variant in log.chunk_keys():
			edits.merge(log.chunk_edits(key))
		var changed := edits.keys()
		if made_with == 8 and TerrainGenerator.use_version(9):
			env["closed_catacombs"] = Catacombs.closed_by(log.world_seed, changed)
		if made_with <= 9 and TerrainGenerator.use_version(10):
			env["closed_mazes"] = Mazes.closed_by(log.world_seed, changed)
		if made_with <= 10 and TerrainGenerator.use_version(11):
			env["closed_caves"] = Caves.closed_by(log.world_seed, changed)
		# (12, S8-12: ore only where there was plain stone: nothing to keep clear of)
		Catacombs.close(env.get("closed_catacombs"))
		if made_with <= 12 and TerrainGenerator.use_version(13):
			env["closed_thrones"] = ThroneHalls.closed_by(log.world_seed, edits)
		if made_with <= 13:
			env["terrain_version"] = 13
			if Lightspire.may_rise(log.world_seed, changed) and TerrainGenerator.use_version(14):
				env["terrain_version"] = 14
				_clear_the_way(env, Lightspire.clear_of, log.world_seed)
		if terrain_version_of(env) == 14 and StormIsles.may_rise(log.world_seed, changed) and TerrainGenerator.use_version(15):
			env["terrain_version"] = 15
		if terrain_version_of(env) == 15 and TerrainGenerator.use_version(16):
			if Bellhaven.may_sink(log.world_seed, changed):
				env["terrain_version"] = 16
		if terrain_version_of(env) == 16 and TerrainGenerator.use_version(17):
			if Hoarfell.may_rise(log.world_seed, changed):
				env["terrain_version"] = 17
				_clear_the_way(env, Hoarfell.clear_of, log.world_seed)
		if terrain_version_of(env) == 17 and TerrainGenerator.use_version(18):
			if Sandhallow.may_rise(log.world_seed, changed):
				env["terrain_version"] = 18
				_clear_the_way(env, Sandhallow.clear_of, log.world_seed)
		if terrain_version_of(env) == 18 and TerrainGenerator.use_version(19):
			Mazes.close(env.get("closed_mazes"))
			Caves.close(env.get("closed_caves"))
			env["terrain_version"] = 19  # (nothing was down there before)
			env["closed_ways"] = DeepWays.closed_by(log.world_seed, changed)
		if terrain_version_of(env) == 19 and TerrainGenerator.use_version(20):
			env["terrain_version"] = 20
			env["kept_woods"] = DeepLands.kept_by(changed + _who_is_below(env))
	Lightspire.light((env.lightspire as Dictionary).get("lit") if env.get("lightspire") is Dictionary else null)
	Sandhallow.know([Sandhallow.WORD] if env.get("spring") is Dictionary and env.spring.get("runs") is bool and env.spring.runs else null)
	Catacombs.close(env.get("closed_catacombs"))
	Mazes.close(env.get("closed_mazes"))
	Caves.close(env.get("closed_caves"))
	ThroneHalls.close(env.get("closed_thrones"))
	DeepWays.close(env.get("closed_ways"))
	DeepLands.keep(env.get("kept_woods"))
	DeepWays.know([DeepWays.WORD] if Sandhallow.green and env.spring.get("below") is bool and env.spring.below else null)
	return TerrainGenerator.use_version(terrain_version_of(env))


## S28-2: where players and pets are in Underhaven (as cells): nobody shall wake in the rock or over a sea.
static func _who_is_below(env: Dictionary) -> Array:
	var out: Array = []
	for p: Variant in (env.places as Dictionary).values() if env.get("places") is Dictionary else []:
		_add_cell(out, p.get("pos") if p is Dictionary else null)
	for p: Variant in env.pets if env.get("pets") is Array else []:
		_add_cell(out, p.get("pos") if p is Dictionary else null)
	return out


static func _add_cell(out: Array, pos: Variant) -> void:
	if pos is Array and (pos as Array).size() == 3 and (pos as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(v)):
		out.append(Vector3i(floori(pos[0]), floori(pos[1]), floori(pos[2])))


## S22-1: boats, pets and players who were out at sea where Lightspire (or Hoarfell, S25-1) comes up are beside it now.
## `clear_of`: Callable(world_seed, at: Vector3) -> Vector3.
static func _clear_the_way(env: Dictionary, clear_of: Callable, world_seed: int) -> void:
	for field: String in ["boats", "subs", "sleds", "skiffs", "jeeps", "planes", "pets"]:
		if env.get(field) is Array:
			for e: Variant in env[field]:
				if e is Dictionary and _is_spot(e.get("pos"), 3):
					var at: Vector3 = clear_of.call(world_seed, Vector3(e.pos[0], e.pos[1], e.pos[2]))
					e["pos"] = [at.x, at.y, at.z]
	if env.get("places") is Dictionary:
		for pid: Variant in env.places:
			var c: Variant = env.places[pid]
			if _is_spot(c, 4):
				var at: Vector3 = clear_of.call(world_seed, Vector3(c[0], c[1], c[2]))
				env.places[pid] = [at.x, at.y, at.z, c[3]]


static func _is_spot(p: Variant, n: int) -> bool:
	return p is Array and (p as Array).size() == n and (p as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v)))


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
