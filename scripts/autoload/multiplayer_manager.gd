extends Node
## Autoload "MultiplayerManager": hosting and joining LAN games over ENet, the `hello` handshake,
## and moving between the main menu and the world.
##
## Flow (see docs/EDIT_PROTOCOL.md):
##   Host:   host(port) -> world scene. Every client that says a valid `hello` gets `welcome`
##           (protocol version + world seed) and peer_joined fires.
##   Client: join(address, port) -> world scene right away (so the player spawner exists before
##           the host starts replicating) -> connected -> `hello` -> `welcome` -> world_seed_received.
## Anything that ends a session (failed connect, host left, rejected) returns to the main menu with
## a message from data/strings.json in `menu_message`.

## Bump when any RPC or replicated property changes meaning, or the terrain changes (see
## TERRAIN_VERSION). Mismatched peers are refused.
## 2: Spike 2 (landing_effect and DayNight RPCs, Sunlit Meadows terrain v2).
## 3: crafting and chest RPCs, terrain v3 (structures).
## 4: the pet cat (PetSync RPCs).
## 5: inventory slot moves (req_move_slot).
## 6: claiming the cat (req_pet_interact item, owner in pet_state, player in pet_event).
## 7: talking to NPCs (req_talk, npc_line).
## 8: memory stones (req_memory_answer, memory_result, memory_bloom).
## 9: elemental tools (req_use_tool, use_failed, air_push, air_gust, light_shone; synced Player.gliding).
## 10: player IDs (hello carries the player ID; pets are owned by ID).
## 11: `welcome` carries the world's terrain version (old worlds keep their terrain).
## 12: terrain v4 (the Ancient Grove, tree kinds) and its new blocks (ids 15-26).
## 13: many pets (pet_poses, and pet_state, pet_event and req_pet_interact carry the pet's ID).
## 14: wild creatures (pet_state carries `wild`; pet_removed).
## 15: taming and the Pets panel (pet_state carries `coat`; req_pet_command, req_pet_calm, pet_offer,
## pet_players).
## 16: verses on the memory stones (memory_result carries the charm; use_failed carries seconds;
## updraft).
## 17: the two-block bed (blocks 27 and 28) and sleeping (req_sleep, req_wake, sleep_refused, sleepers, morning).
## 18: chore rewards (req_reward, reward_result) and the Sunrise Lantern (block 29).
## 19: sleepers carries the rest before morning (S3-17); players sync `sleeping` (lying down).
## 20: building blocks (S4-2: blocks 30-66: slabs, stairs, ladders, torches, fences, gates, doors) and
## req_toggle (open or shut a door or gate).
## 21: doors hinged the other way (blocks 67-82, pairs open outward) and timed breaking (S4-3: the
## host refuses breaks that come too soon, "too_soon"; pickaxes, axes and shovels).
## 22: terrain version 5 (the water block, 83).
## 23: v5 lakes, rivers and shores (S4-5; v5 is still being built, so its ground changes) and the kiln
## (block 84).
## 35: the jeep (S5-14: req_jeep, req_jeep_use, req_jeep_drive, req_jeep_leave, jeep_state, jeep_pose, jeep_out, jeep_event).
## 36: new creatures (S5-8: a guest without their files could not draw them; pet_event fetch_gift, thrown_wet).
## 37: weather (S5-10: sync_hour also carries the day and the weather the host set).
## 38: the host's parent controls (S5-18: req_parent_state, parent_state, req_break_entry, break_entry_result,
## parent_prize; reward_result also says what the prize was).
## 39: terrain version 7 and the light puzzles (S5-11: req_puzzles, req_turn, puzzle_state).
## 40: how players look (hello carries `look`; players_shown), terrain version 8 (S5-12: villages), more memory
## stones and each player's progress (S5-23: memory_progress), several jeeps (S5-24: JeepFleet/Jeep0..3).
## 41: accessories (S5-19: players_shown carries what is worn; req_accessories, req_wear, accessories_owned).
## 42: players sync `held_still` (on a break); jeep_stands.
## 43: chests (S5-27: blocks 133-136; req_storage_open, req_storage_move, req_storage_send, req_storage_close,
## storage_now, storage_shut).
## 44: every player gets every treasure chest once (S5-30: chest_result says who found it first; chest_state is this
## player's own; chest_opened is gone).
## 45: people come back to mended places (S5-32: folk_here).
## 46: charms have powers (S5-33: lamps_now); going to other players (S5-35: TravelSync).
## 47: terrain version 9 and the catacombs (S5-36: welcome says which city squares have none);
## jeep paint (S5-38: req_jeep_paint; jeep_state and accessories_owned carry paint); a look is nine numbers (S5-40);
## learning verses (S5-41: req_memory_answer, memory_result and memory_progress carry more).
## 50: looks are ten numbers (S6-6).
## 51: caring for pets (S6-5: PetCareSync, blocks 137 and 138).
## 52: furniture (S6-8: blocks 139-164; SeatSync, SignSync).
## 54: Christmas (S6-10: ChristmasSync, blocks 173-202), and switching computers (S6-11: CharacterSync).
## 55: packs to wear (S6-13: req_bag; inventory_sync has a "bag" and more slots; players_shown carries it; chests are numbered from 54).
## 57: three pets in a jeep (S6-27: jeep_state); eating and the hearth (S7-5: FoodSync, block 203); memory_progress says how many stones were solved (S6-29).
## 58: the Christmas sleigh (S7-0: SleighSync); tape players (S7-6: TapeSync, blocks 204-207).
## 59: terrain version 10 and the hedge mazes (S7-9: welcome says which are not there); the Lantern Walk (S7-10: LanternSync); squares have different light puzzles (S7-11).
## 60: waystones (S7-13: WaystoneSync, block 208).
## 61: rowboats (S7-18: BoatSync).
## 62: trees tip over and their logs lie on the ground (S7-19: TreeFaller.tree_falls, blocks 209 to 216).
## 63: hunger (S7-20: HungerSync).
## 64: others see a player eating (S7-22: PlayerController.eating).
## 65: swapping with village people (S8-1: TradeSync), and terrain version 11 (S8-2: caves).
## 66: riding in the sleigh (S8-7: SleighRide), a creature of the caves and fishing (S8-8, S8-9).
## 67: terrain version 12: coal and iron in the rock (S8-12: Ores).
## 68: Cloudbells (S8-13: block 219).
## 69: waving, cheering, dancing, pointing (S9-3: PlayerController.emote).
## 70: fields and crops (S9-4: blocks 220-233, Farming).
## 72: slabs in the upper half of a cell (S9-7: blocks 234-238).
## 75: rumors (S12-4: CompassSync.compass_rumors), and diving (S12-3: PlayerController.diving).
## 76: the story's last scene, to try out (S13-1: HeartSync).
## 79: the Bell Thief (S14-1: ThiefSync), the hand bell (ElementSync.bell_rung).
## 80: the Mist Captain (S14-2: ShipSync).
## 81: the Hollow King (S14-3: KingSync), and his halls (terrain 13; closed ones in `welcome`).
## 82: restored towns (S15-1: TownSync), and their people swap.
## 84: sleds (S15-4: SledSync).
## 85: a Sprout Charm spent makes things grow (S15-6: CharmSync.sprouted).
## 87: snowballs (S18-2: SnowSync), and snowmen in other hats (blocks 239-246).
## 88: double chests (S19-1: StorageSync; blocks 249-256).
## 89: sorting chests (S20-1) and the map (S20-2: MapSync).
## 90: Lightspire (S22-1: LightspireSync; terrain version 14; blocks 257-268; `welcome` says which spires burn).
## 91: fighting there with weapons of light (S22-2: CombatSync; a player's `stance` and `armored`).
## 92: Lightspire's finale (S22-5). 93: pets that live at home (S23-1: a pet's state "home"; block 269).
## 94: the Storm Isles (S23-2: terrain version 15). 95: waking their towers (S23-3: StormSync; two more kinds of foes).
## 98: Bellhaven (S24-1: terrain version 16; a player's `helmeted`) and its four places (S24-2: TideSync; two more kinds of foes).
## 99: the Salvor (S24-3: SalvorSync; three more kinds of foes).
## 100: submarines (S24-4: SubSync; `boat_now` with a list of seats), bellfins and holding on to them, blocks 284-286.
## 101: Hoarfell (S25-1: terrain 17, blocks 287-291), the grappling hook (players sync `hook`).
## 102: what there is to do on Hoarfell (S25-2: FrostSync; two more kinds of foes, two more acts).
## 104: hearthbacks and riding them (S25-4: RideSync); winches for sleds and new blocks (S25-5).
## 105: Sandhallow (S27-1: terrain 18, blocks 302-310) and the palm fan.
## 106: the three places of Sandhallow, its creatures, and sand skiffs (S27-2).
## 109: blocks 311-328 (S27-5).
## 107: Madam Gilt (S27-3: GiltSync). 108: the spring (S27-4: SpringSync; `welcome` says when it runs), dunestilts and riding behind somebody.
## 110: Underhaven (S28-1: terrain 19, blocks 329-338, SpringSync's way down; `welcome` says which ways are not there).
const PROTOCOL_VERSION := 111
## The newest TerrainGenerator.VERSION this protocol version was made with. A game that cannot build a
## world's terrain would show different ground under the same edits, so a terrain change must also
## bump PROTOCOL_VERSION. A test checks this stays equal to TerrainGenerator.VERSION.
const TERRAIN_VERSION := 20
const DEFAULT_PORT := 7777
const DEFAULT_WORLD_SEED := 12345
const MAX_CLIENTS := 8
const MAX_NAME_LENGTH := 24
## A connected peer that has not sent `hello` within this time is disconnected.
const HELLO_TIMEOUT_SEC := 10.0
## Lets the `rejected` message reach the client before the host cuts the connection.
const REJECT_GRACE_SEC := 0.5
## A client that has not been welcomed by the host within this time gives up (ENet alone takes
## about 30 s to notice an address where nobody is hosting).
const CONNECT_TIMEOUT_SEC := 10.0
## Opening a world can keep a slow PC from answering for a while: nobody is dropped for being silent for less than this
## (ENet alone may give up after 5 s), and a long frame counts as no more than LONGEST_FRAME towards giving up.
const SILENT_MSEC := 25000
const SILENT_MOST_MSEC := 40000
const LONGEST_FRAME := 0.25

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const WORLD_SCENE := "res://scenes/world/world.tscn"

## Host: a peer passed `hello` and is now in the game.
signal peer_joined(peer_id: int, display_name: String)
## Host: a peer that had joined disconnected. Clients: emitted for nobody (the host owns the list).
signal peer_left(peer_id: int)
## Client: the connection could not be made or was refused. `message` is ready to show.
signal connection_failed(message: String)
## Client: the host accepted our `hello`. The world uses the seed to build the terrain.
signal world_seed_received(world_seed: int)
## Client: the host disconnected.
signal host_left
## Every peer: who is in the game, or how someone looks, changed (`people`).
signal people_changed

## Seed every peer generates terrain from. The host sets it; clients receive it in `welcome`.
var world_seed: int = DEFAULT_WORLD_SEED
## The terrain version of the world being played (TerrainGenerator.use_version). The host takes it
## from the save (or the newest, for a new world); clients receive it in `welcome`.
var terrain_version: int = TerrainGenerator.VERSION
## Host: peer_id -> {"name": String, "id": String} for every peer that passed `hello` (the host
## itself is 1). "id" is the player ID (GameSettings.local_player_id() of their copy of the game).
var players: Dictionary = {}
## Host: true while this PC keeps the world open without a player of its own (S5-20): `players` holds only the
## guests then.
var keeping := false
## Our own display name, sent in `hello`.
var display_name: String = ""
## Host: who has won which accessories (S5-19), from accessories_path. Null while not hosting.
var accessories: AccessoryStore
var accessories_path := "user://accessories.json"
## Every peer: peer_id -> {name, look: Array[int] (PlayerLook), wear: Array[String] (Accessories)} of everyone in the game, from the host.
var people: Dictionary = {}
var _lan: LanGames
var _updates: UpdateServer
## HOST, set by the world. Callable(peer) -> String: the pack that player wears (S6-13).
var bag_of: Callable
## Our own player ID, sent in `hello` (GameSettings.local_player_id()).
var player_id: String = ""
## Shown by the main menu the next time it opens, then cleared.
var menu_message: String = ""
## Client: true once `welcome` arrived (world_seed is valid).
var welcomed := false
## Host: the saved world this game is saved to (user://worlds/<world_name>.json).
var world_name: String = "world"
## Host: WorldSave.load() result to start from (Continue), or {} for a new world. The world takes
## it once and clears it.
var loaded_save: Dictionary = {}
## Client: where we are connecting (for messages).
var join_address: String = ""
var join_port: int = 0

var _hello_timers: Dictionary = {}
var _connect_left := 0.0  # client: seconds until giving up; 0 while not connecting


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	add_child(GraphicsGuard.new())  # (here, as this is there in the menu and in a world)


func _process(delta: float) -> void:
	if _connect_left > 0.0:
		_connect_left -= minf(delta, LONGEST_FRAME)
		if _connect_left <= 0.0:
			_on_connection_failed()


## Gives `peer` time to answer (SILENT_MSEC).
func _be_patient_with(peer: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var p: ENetPacketPeer = enet.get_peer(peer) if enet != null else null
	if p != null:
		p.set_timeout(32, SILENT_MSEC, SILENT_MOST_MSEC)


## Closing the game says goodbye, so the others remove our player at once instead of after the
## ENet timeout.
func _exit_tree() -> void:
	leave()


## True while hosting or connected (or connecting) as a client.
func is_online() -> bool:
	return multiplayer.multiplayer_peer != null \
		and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


## Starts hosting on `port` and loads the world. `save` is a successful WorldSave.load() result to
## continue from (its seed wins over `p_seed`), or {} for a new world. `p_keeping`: without playing. Returns OK or the ENet error.
func host(port: int = DEFAULT_PORT, p_name: String = "", p_seed: int = DEFAULT_WORLD_SEED, save: Dictionary = {},
		p_keeping: bool = false) -> Error:
	leave()
	if not save.is_empty():
		p_seed = save.log.world_seed
	if save.is_empty():
		Catacombs.close([])
		Mazes.close([])
		Caves.close([])
		ThroneHalls.close([])
		Lightspire.light([])
		Sandhallow.know(null)
		DeepWays.close([])
		DeepWays.know(null)
		DeepLands.keep(null)
		TerrainGenerator.use_version(TerrainGenerator.VERSION)
	elif not WorldSave.use_terrain_of(save):
		return ERR_INVALID_DATA  # WorldSave.load() already refuses such saves
	terrain_version = TerrainGenerator.version
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	world_seed = p_seed
	display_name = clean_name(p_name)
	player_id = GameSettings.local_player_id()
	accessories = AccessoryStore.open(accessories_path)
	keeping = p_keeping
	players = {} if keeping else {1: {"name": display_name, "id": player_id, "look": PlayerLook.saved()}}
	tell_people()
	loaded_save = save
	_lan = LanGames.new()  # (answers copies on the home network that look for games: S5-25)
	_lan.name = "LanGames"
	var game_id := "%08x" % randi()
	_lan.about = func() -> Dictionary:
		return {"id": game_id, "name": display_name, "players": players.size(), "max": MAX_CLIENTS + (0 if keeping else 1), "port": port, "protocol": PROTOCOL_VERSION}
	add_child(_lan)
	_updates = UpdateServer.new()  # (hands the package to guests with an older one: S5-37)
	_updates.name = "UpdateServer"
	_updates.offer = GameUpdate.offer(PROTOCOL_VERSION)
	add_child(_updates)
	_updates.open(port)
	get_tree().change_scene_to_file.call_deferred(WORLD_SCENE)
	return OK


## Starts connecting to a host and loads the world, which waits for `welcome`. Returns OK or the
## ENet error (a bad address fails here; an unreachable host fails later via connection_failed).
func join(address: String, port: int = DEFAULT_PORT, p_name: String = "") -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	join_address = address
	join_port = port
	display_name = clean_name(p_name)
	player_id = GameSettings.local_player_id()
	_connect_left = CONNECT_TIMEOUT_SEC
	get_tree().change_scene_to_file.call_deferred(WORLD_SCENE)
	return OK


## Closes any connection and forgets the session. Safe to call when offline.
func leave() -> void:
	for t in _hello_timers.values():
		(t as Timer).queue_free()
	_hello_timers.clear()
	_connect_left = 0.0
	if is_online():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _lan != null:
		_lan.free()
		_lan = null
	if _updates != null:
		_updates.free()
		_updates = null
	players.clear()
	people.clear()
	keeping = false
	accessories = null
	welcomed = false


## Leaves the game and shows the main menu with `message` (may be empty).
func return_to_menu(message: String = "") -> void:
	leave()
	menu_message = message
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


## Trims a display name, caps its length, and falls back to the default when empty.
static func clean_name(raw: String) -> String:
	var n := raw.strip_edges().strip_escapes()
	if n.length() > MAX_NAME_LENGTH:
		n = n.substr(0, MAX_NAME_LENGTH).strip_edges()
	return n if not n.is_empty() else Strings.t("ui.default_player_name")


## Host-side check of a `hello`. `p_id` is the player ID it carries; `in_use` the IDs of the players
## already in the game. Returns {} to accept, or {"key", "params"} to refuse.
static func check_hello(protocol_version: Variant, p_id: Variant, in_use: Array) -> Dictionary:
	if not protocol_version is int or protocol_version != PROTOCOL_VERSION:
		return {"key": "net.version_mismatch",
			"params": {"yours": str(protocol_version), "host": str(PROTOCOL_VERSION)}}
	if not GameSettings.is_valid_id(p_id):
		return {"key": "net.bad_player_id", "params": {}}
	if p_id in in_use:
		return {"key": "net.same_player", "params": {}}
	return {}


## Host. The player ID of `peer`, or "" if unknown.
func id_of(peer: int) -> String:
	return str(players[peer].get("id", "")) if players.has(peer) else ""


## Host. The peer in the game whose player ID is `p_id`, or 0 if none.
func peer_with_id(p_id: String) -> int:
	if p_id == "":
		return 0
	for peer: int in players:
		if str(players[peer].get("id", "")) == p_id:
			return peer
	return 0


# --- RPCs (all reliable; see docs/EDIT_PROTOCOL.md) ---

## C -> H. First message after connecting.
@rpc("any_peer", "call_remote", "reliable")
func hello(protocol_version: Variant, who: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id):
		return  # duplicate hello
	_stop_hello_timer(id)
	# `who` is {"name", "id"}. (Its shape changed in protocol 10; an older game sends a plain name, and
	# the protocol check refuses it with a readable message before the shape matters.)
	var info: Dictionary = who if who is Dictionary else {}
	var p_id: Variant = info.get("id")
	_let_go_of_lost(p_id, id)
	var in_use: Array = players.values().map(func(p: Dictionary) -> String: return str(p.get("id", "")))
	if keeping:
		in_use.append(player_id)  # (what this PC's own player has in the world is kept for them)
	var refusal := check_hello(protocol_version, p_id, in_use)
	if not refusal.is_empty():
		print("MultiplayerManager: refused peer %d (%s)" % [id, refusal.key])
		rejected.rpc_id(id, refusal.key, refusal.params)
		get_tree().create_timer(REJECT_GRACE_SEC).timeout.connect(_kick.bind(id))
		return
	var n := clean_name(str(info.get("name")) if info.get("name") is String else "")
	players[id] = {"name": n, "id": p_id, "look": PlayerLook.clean(info.get("look"), p_id)}
	welcome.rpc_id(id, PROTOCOL_VERSION, world_seed, terrain_version, Catacombs.closed.keys() + Mazes.closed.keys() + Caves.closed.keys() + ThroneHalls.closed.keys() + Lightspire.words() + ([Sandhallow.WORD] if Sandhallow.green else []) + DeepWays.words() + DeepLands.words())
	print("MultiplayerManager: %s joined as peer %d" % [n, id])
	peer_joined.emit(id, n)
	tell_people()


## HOST. `p_id` says hello from peer `id`. If they are still in the game from the same PC, that game has crashed or
## lost its connection (which takes up to half a minute to notice): it is let go of, so they can come straight back.
func _let_go_of_lost(p_id: Variant, id: int) -> void:
	var old: int = peer_with_id(p_id) if p_id is String else 0
	if old > 1 and address_of(old) != "" and address_of(old) == address_of(id):
		print("MultiplayerManager: peer %d is back as peer %d" % [old, id])
		_kick(old)
		_on_peer_disconnected(old)  # (nothing happens if that already did)


## HOST. The network address of `peer`, or "".
func address_of(peer: int) -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var p: ENetPacketPeer = enet.get_peer(peer) if enet != null else null
	return p.get_remote_address() if p != null else ""


## HOST. Tells everyone in the game who is in it and how they look.
func tell_people() -> void:
	var all := {}
	for peer: int in players:
		all[peer] = [str(players[peer].name), players[peer].get("look", []),
			Array(accessories.worn(id_of(peer))) if accessories != null else [], str(bag_of.call(peer)) if bag_of.is_valid() else ""]
	take_people(all)
	for peer: int in players:
		if peer != 1 and multiplayer.get_peers().has(peer):
			players_shown.rpc_id(peer, all)


## Takes `all` ({peer: [name, look, worn accessories, worn pack]}) as who is in the game.
func take_people(all: Variant) -> void:
	people = {}
	if all is Dictionary:
		for peer: Variant in all:
			var p: Variant = all[peer]
			if peer is int and p is Array and (p as Array).size() >= 2 and p[0] is String:
				people[peer] = {"name": clean_name(p[0]), "look": PlayerLook.clean(p[1], str(peer)),
					"wear": Accessories.with_pack(Accessories.clean_worn(p[2] if (p as Array).size() > 2 else []), p[3] if (p as Array).size() > 3 else "")}
	people_changed.emit()


## H -> C. Who is in the game and how they look, when someone joins or leaves.
@rpc("authority", "call_remote", "reliable")
func players_shown(all: Variant) -> void:
	take_people(all)


## Client-side check of a `welcome`. Returns "" to go ahead, or the player-facing message.
static func check_welcome(host_protocol: Variant, p_terrain: Variant) -> String:
	if host_protocol != PROTOCOL_VERSION:
		return Strings.t("net.version_mismatch", {"yours": PROTOCOL_VERSION, "host": host_protocol})
	if not TerrainGenerator.supports(p_terrain):
		return Strings.t("net.terrain_unsupported")
	return ""


## H -> C. The host accepted our hello. `p_terrain` is the world's terrain version.
@rpc("authority", "call_remote", "reliable")
func welcome(host_protocol: int, p_seed: int, p_terrain: int, p_closed: Array = []) -> void:
	var problem := check_welcome(host_protocol, p_terrain)
	if problem != "":
		_fail(problem)
		return
	terrain_version = p_terrain
	Catacombs.close(p_closed)
	Mazes.close(p_closed)
	Caves.close(p_closed)
	ThroneHalls.close(p_closed)
	Lightspire.light(p_closed)
	Sandhallow.know(p_closed)
	DeepWays.close(p_closed)
	DeepWays.know(p_closed)
	DeepLands.keep(DeepLands.told(p_closed))
	TerrainGenerator.use_version(p_terrain)
	world_seed = p_seed
	welcomed = true
	_connect_left = 0.0
	world_seed_received.emit(p_seed)


## H -> C. The host refused us; it disconnects shortly after.
@rpc("authority", "call_remote", "reliable")
func rejected(key: String, params: Dictionary) -> void:
	# Our side reports the version we really run.
	if key == "net.version_mismatch":
		params["yours"] = PROTOCOL_VERSION
	_fail(Strings.t(key, params))


# --- Connection events ---

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		if id == 1:  # (guests hear of each other too, but are only connected to the host)
			_be_patient_with(1)
		return
	_be_patient_with(id)
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = HELLO_TIMEOUT_SEC
	timer.timeout.connect(func() -> void:
		print("MultiplayerManager: peer %d never said hello" % id)
		_kick(id))
	add_child(timer)
	timer.start()
	_hello_timers[id] = timer


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_stop_hello_timer(id)
	if players.erase(id):
		print("MultiplayerManager: peer %d left" % id)
		peer_left.emit(id)
		tell_people()


func _on_connected_to_server() -> void:
	hello.rpc_id(1, PROTOCOL_VERSION, {"name": display_name, "id": player_id, "look": PlayerLook.saved()})


func _on_connection_failed() -> void:
	_fail(Strings.t("net.connection_failed"))


func _on_server_disconnected() -> void:
	host_left.emit()
	# Deferred: we are inside the peer's own poll here.
	return_to_menu.call_deferred(Strings.t("net.host_left"))


func _fail(message: String) -> void:
	connection_failed.emit(message)
	return_to_menu.call_deferred(message)


func _kick(id: int) -> void:
	_stop_hello_timer(id)
	if multiplayer.is_server() and multiplayer.get_peers().has(id):
		# Through SceneMultiplayer (not the ENet peer) so replication forgets the peer right away
		# instead of sending to a half-closed connection.
		(multiplayer as SceneMultiplayer).disconnect_peer(id)


func _stop_hello_timer(id: int) -> void:
	if _hello_timers.has(id):
		(_hello_timers[id] as Timer).queue_free()
		_hello_timers.erase(id)
