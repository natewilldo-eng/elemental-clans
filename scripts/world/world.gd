extends Node3D
## Root of the playable world: a Voxel Tools blocky terrain generated from the world seed through
## TerrainGenerator, one Player per peer (spawned by PlayerSpawner), and block building. The same
## seed always produces the same terrain; player edits live in the BuildingController's
## WorldEditLog on top of it.
##
## Opened straight from the editor (no network) it is a single-player sandbox. As a client it
## waits for the host's `welcome` before building terrain, because the seed comes from the host.

## Seed used when playing offline. When hosting or joining, MultiplayerManager.world_seed wins.
@export var world_seed: int = 12345

const STARTER_KIT_PATH := "res://data/starter_kit.json"
## The AI key for NPC lines (git-ignored; see config/secrets.cfg.example).
const SECRETS_PATH := "res://config/secrets.cfg"
## Most AI lines the host asks for in one session (cost control); scripted lines after that.
const AI_LINES_PER_SESSION := 200
## What a tool does, shown when it is picked in the hotbar.
## S6-23: the item that shows hidden things, and how near one it grows warm (blocks).
const DAWN_LENS := "dawn_lens"
const WARM_REACH := 12.0
const TOOL_HINTS := {"air": "ui.tool.hint_air", "light": "ui.tool.hint_light", "updraft": "ui.tool.hint_updraft"}
## Message for each SleepSync refusal (others: ui.sleep.error.unknown).
const SLEEP_ERRORS := {"not_night": "ui.sleep.error.not_night", "taken": "ui.sleep.error.taken",
	"too_far": "ui.sleep.error.too_far"}

var registry: ItemRegistry
## The host's own inventory. Null on clients (the host owns inventories; see EditSync).
var inventory: Inventory
var building: BuildingController
var spawner: PlayerSpawner
var edit_sync: EditSync
## Crafting requests and answers (the host does every craft).
var craft_sync: CraftSync
var reward_sync: RewardSync
var accessory_sync: AccessorySync
var parent_sync: ParentSync
var puzzles: PuzzleSync
## S6-4: scavenger trails.
var trails: TrailSync
var _ai_transport: GeminiHttpTransport
var storage: StorageSync
var chairs: SeatSync
var giving: GiveSync
var signs: SignSync
## Host only: grows planted saplings into trees.
var grower: SaplingGrower
## Host only: spreads grass, grows vines down and ripens berries (S5-6).
var plants: PlantGrower
var tree_faller: TreeFaller
## Notes and chests in structures (the watchtower).
var structures: StructureSync
## The world's cat (host-owned).
var pet_sync: PetSync
var pet_care: PetCareSync
var jeeps: JeepFleet
## NPCs who live at structures, and talking to them.
var npc_sync: NpcSync
var homecoming: Homecoming
var villages: VillageSync
var christmas: ChristmasSync
var sleigh: SleighSync
## S7-10: carrying the villages' light from one to the next, at Christmas.
var lantern: LanternSync
var tapes: TapeSync
var characters: CharacterSync
var snow: SnowCover
## S5-33: what the memory stones' keepsakes do.
## S5-35: going to another player, or bringing them here.
var travel: TravelSync
var charms: CharmSync
var memory: MemorySync
## S6-1: the players' progress booklets.
var booklet: BookletSync
## S6-3: enchanting tools with what levels bring.
var enchant: EnchantSync
## S4-14: landmarks found and the roster, for the compass bar.
var compass: CompassSync
var compass_bar: CompassBar
## S4-15: hearts (host decides), and the hearts on screen.
var health: HealthSync
var food: FoodSync
var meal_bar: MealBar
## Where each player left off.
var places: PlaceSync
var hearts_bar: HeartsBar
## S4-15: the dark mist: its rules, the banks you see, and (host) what standing in it costs.
var dark_mist: DarkMist
var mist_banks: MistBanks
var wildlife: WildlifeView
var weather: WeatherView
## S6-24: storms, rainbows and falling stars.
var weather_events: WeatherEventsView
var light_shafts: LightShafts
var place_sounds: PlaceSounds
var music: MusicPlayer
var biome_tints: BiomeTintMap
var mist_watch: MistWatch
var shadows: ShadowSync
var shadow_view: ShadowView
## HOST: flowing water.
var water_flow: WaterFlow
var elements: ElementSync
var sleep: SleepSync
## Host of an online game only: saves the world (WorldSaver).
var saver: WorldSaver
## Day/night cycle; the host's clock is the one every peer follows.
var day_night: DayNight
## S4-12: real light at night from lanterns, torches and glowcaps (made when the terrain starts).
var block_lights: BlockLights
## Makes the terrain's chunks; told when the world closes (_exit_tree).
var generator: SeedVoxelGenerator
## True once the terrain is set up from a known seed.
var started := false
var local_player: CharacterBody3D = null
## HOST. True when nobody plays on this PC (S5-20): no player of its own, nothing drawn, a HostScreen instead.
var keeping := false

@onready var terrain: VoxelTerrain = $VoxelTerrain
@onready var players: Node3D = $Players


func _ready() -> void:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.is_online():
		world_seed = mm.world_seed
		keeping = mm.keeping

	players.child_entered_tree.connect(func(n: Node) -> void:
		n.ready.connect(_on_player_ready.bind(n), CONNECT_ONE_SHOT))

	# The spawner must exist from the first frame on clients: the host replicates players to it
	# as soon as the connection opens.
	spawner = PlayerSpawner.new()
	spawner.name = "PlayerSpawner"
	spawner.world_seed = world_seed
	spawner.spawn_path = NodePath("../Players")
	add_child(spawner)

	# Same for edits: deltas and our inventory may arrive right after `welcome`.
	edit_sync = EditSync.new()
	edit_sync.name = "EditSync"
	edit_sync.player_for = func(id: int) -> Node3D: return players.get_node_or_null(str(id))
	edit_sync.new_inventory = _starter_inventory
	add_child(edit_sync)
	craft_sync = CraftSync.new()
	craft_sync.name = "CraftSync"
	craft_sync.player_for = edit_sync.player_for
	add_child(craft_sync)
	shadows = ShadowSync.new()  # (set up in _setup_mist)
	shadows.name = "ShadowSync"  # same path on every peer: its RPCs depend on it
	add_child(shadows)
	reward_sync = RewardSync.new()
	reward_sync.name = "RewardSync"
	add_child(reward_sync)
	accessory_sync = AccessorySync.new()
	accessory_sync.name = "AccessorySync"
	add_child(accessory_sync)
	parent_sync = ParentSync.new()
	parent_sync.name = "ParentSync"
	add_child(parent_sync)
	structures = StructureSync.new()
	structures.in_background = true
	structures.name = "StructureSync"
	structures.player_for = edit_sync.player_for
	add_child(structures)
	puzzles = PuzzleSync.new()
	puzzles.name = "PuzzleSync"
	puzzles.player_for = edit_sync.player_for
	add_child(puzzles)
	trails = TrailSync.new()
	trails.name = "TrailSync"  # same path on every peer: its RPCs depend on it
	trails.in_background = true
	trails.bodies = _player_bodies
	add_child(trails)
	storage = StorageSync.new()
	storage.name = "StorageSync"  # same path on every peer: its RPCs depend on it
	storage.player_for = edit_sync.player_for
	storage.allow = func(peer: int) -> bool: return edit_sync.allow_rate(peer, Time.get_ticks_msec())
	add_child(storage)
	chairs = SeatSync.new()
	chairs.name = "SeatSync"  # same path on every peer: its RPCs depend on it
	chairs.player_for = edit_sync.player_for
	chairs.local_player = func() -> Variant: return local_player
	chairs.bodies = _player_bodies
	chairs.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or (jeeps != null and jeeps.is_riding(peer))
	add_child(chairs)
	giving = GiveSync.new()
	giving.name = "GiveSync"  # same path on every peer: its RPCs depend on it
	giving.player_for = edit_sync.player_for
	giving.bodies = _player_bodies
	add_child(giving)
	signs = SignSync.new()
	signs.name = "SignSync"  # same path on every peer: its RPCs depend on it
	signs.player_for = edit_sync.player_for
	signs.allow = storage.allow
	add_child(signs)
	pet_sync = PetSync.new()
	pet_sync.name = "PetSync"
	pet_sync.player_for = edit_sync.player_for
	pet_sync.player_positions = func() -> Array:
		return players.get_children().map(func(n: Node) -> Vector3: return (n as Node3D).global_position)
	add_child(pet_sync)
	pet_care = PetCareSync.new()
	pet_care.name = "PetCareSync"  # same path on every peer: its RPCs depend on it
	add_child(pet_care)
	npc_sync = NpcSync.new()
	npc_sync.name = "NpcSync"
	npc_sync.player_for = edit_sync.player_for
	npc_sync.pet_info = pet_sync.told_of
	add_child(npc_sync)
	homecoming = Homecoming.new()
	homecoming.name = "Homecoming"
	add_child(homecoming)
	villages = VillageSync.new()
	villages.name = "VillageSync"  # same path on every peer: its RPCs depend on it
	villages.player_for = edit_sync.player_for
	villages.allow = storage.allow
	villages.signs = signs
	add_child(villages)
	christmas = ChristmasSync.new()
	christmas.name = "ChristmasSync"  # same path on every peer: its RPCs depend on it
	christmas.player_for = edit_sync.player_for
	christmas.allow = storage.allow
	add_child(christmas)
	sleigh = SleighSync.new()
	sleigh.name = "SleighSync"  # same path on every peer: its RPCs depend on it
	sleigh.allow = storage.allow
	add_child(sleigh)
	lantern = LanternSync.new()
	lantern.name = "LanternSync"  # same path on every peer: its RPCs depend on it
	lantern.allow = storage.allow
	add_child(lantern)
	tapes = TapeSync.new()
	tapes.name = "TapeSync"  # same path on every peer: its RPCs depend on it
	tapes.player_for = edit_sync.player_for
	tapes.allow = storage.allow
	add_child(tapes)
	characters = CharacterSync.new()
	characters.name = "CharacterSync"  # same path on every peer: its RPCs depend on it
	add_child(characters)
	charms = CharmSync.new()
	charms.name = "CharmSync"
	add_child(charms)
	memory = MemorySync.new()
	memory.name = "MemorySync"
	memory.player_for = edit_sync.player_for
	add_child(memory)
	booklet = BookletSync.new()
	booklet.name = "BookletSync"  # same path on every peer: its RPCs depend on it
	add_child(booklet)
	enchant = EnchantSync.new()
	enchant.name = "EnchantSync"  # same path on every peer: its RPCs depend on it
	enchant.player_for = edit_sync.player_for
	enchant.allow = func(peer: int) -> bool: return edit_sync.allow_rate(peer, Time.get_ticks_msec())
	add_child(enchant)
	elements = ElementSync.new()
	elements.name = "ElementSync"
	elements.player_for = edit_sync.player_for
	elements.local_player = func() -> Node3D: return local_player
	add_child(elements)
	sleep = SleepSync.new()
	sleep.name = "SleepSync"  # same path on every peer: its RPCs depend on it
	sleep.player_for = edit_sync.player_for
	sleep.resting = _is_resting
	add_child(sleep)

	if multiplayer.is_server():
		_start(world_seed)
	elif mm.welcomed:
		_start(mm.world_seed)
	else:
		mm.world_seed_received.connect(_start, CONNECT_ONE_SHOT)
		_show_connecting(mm.join_address, mm.join_port)


## Builds the terrain from `p_seed`. Runs once, as soon as the seed is known.
func _start(p_seed: int) -> void:
	if started:
		return
	started = true
	world_seed = p_seed
	if has_node("Connecting"):
		$Connecting.queue_free()
	registry = ItemRegistry.load_file()
	var mm := get_node_or_null("/root/MultiplayerManager")
	var hosting: bool = mm != null and mm.is_online() and multiplayer.is_server()
	# Continue: the host starts from a saved world (WorldSaver documents what is in it).
	var save: Dictionary = {}
	if hosting:
		save = mm.loaded_save
		mm.loaded_save = {}
	if multiplayer.is_server():
		if not save.is_empty():
			inventory = WorldSaver.inventory_from(save.envelope, registry)
		if inventory == null:
			inventory = _starter_inventory()

	building = BuildingController.new()
	building.name = "BuildingController"
	building.setup(world_seed, registry, inventory, terrain)
	building.digging = Digging.load_file(registry)  # S4-3: breaking takes a moment; the host checks it
	building.edit_applied.connect(func(d: Dictionary) -> void:
		if int(d.get("by", -1)) != BuildingController.WORLD_ID:  # (not every leaf of a fading tree)
			print("edit #%d (%d,%d,%d) -> %d, edit_count=%d" % [d.seq, d.x, d.y, d.z, d.id, building.edit_log.edit_count()]))
	add_child(building)
	var effects := BlockEffects.new()
	effects.name = "BlockEffects"
	effects.attach(building)
	add_child(effects)
	if not save.is_empty():
		building.load_log(save.log)
		print("World: continuing %s (seq %d, %d edits%s)" % [mm.world_name, save.log.seq, save.log.edit_count(), ", from the backup" if save.used_backup else ""])
	# Clients draw terrain only once the host's edits are in, so no chunk is ever built without them.
	edit_sync.went_live.connect(_start_terrain, CONNECT_ONE_SHOT)
	edit_sync.snapshot_failed.connect(func(error: String) -> void:
		if mm != null:
			mm.return_to_menu(Strings.t("net.snapshot_failed", {"error": error})))
	if not save.is_empty():
		edit_sync.load_guest_inventories(WorldSaver.guest_inventories_from(save.envelope, registry))
	edit_sync.attach(building)
	if edit_sync.is_host:
		_start_terrain()
	craft_sync.attach(building, Crafter.load_file(registry), 1 if edit_sync.is_host else 0)
	reward_sync.attach(building, 1 if edit_sync.is_host else 0)
	# S5-19: what players have won to wear, by player ID, kept beside the worlds.
	if mm != null:
		accessory_sync.player_id_for = mm.id_of
		accessory_sync.show_everyone = func(_peer: int) -> void: mm.tell_people()
		if edit_sync.is_host:
			mm.bag_of = func(peer: int) -> String:
				var inv: Inventory = building.inventories.get(peer) if building != null else null
				return inv.bag if inv != null else ""
			edit_sync.bag_changed.connect(func(_peer: int) -> void: mm.tell_people())
		reward_sync.accessories = mm.accessories
		reward_sync.accessory_won.connect(accessory_sync.tell)
		sleigh.accessories = mm.accessories
		sleigh.keepsake_given.connect(accessory_sync.tell)
		lantern.accessories = mm.accessories
		lantern.keepsake_given.connect(accessory_sync.tell)
		memory.accessories = mm.accessories
		memory.paints_given.connect(accessory_sync.tell)
		accessory_sync.attach(mm.accessories, 1 if edit_sync.is_host else 0)
	# S5-11: a light block in a lighthouse's lamp lights it; chests sealed by a light puzzle.
	structures.light_data = BlockLightData.load_file(registry)
	structures.hour = func() -> float: return day_night.clock.hour if day_night != null else 12.0
	structures.unlocked = puzzles.is_solved
	structures.setup(world_seed, building, 1 if edit_sync.is_host else 0)
	storage.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("storage") if not save.is_empty() else null)
	chairs.setup(building, 1 if edit_sync.is_host else 0)
	giving.setup(building, 1 if edit_sync.is_host else 0)
	signs.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("signs") if not save.is_empty() else null)
	puzzles.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("puzzles") if not save.is_empty() else null)
	memory.setup(world_seed, building, 1 if edit_sync.is_host else 0, GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES), true)
	if not save.is_empty():
		structures.load_saved(WorldSaver.treasure_from(save.envelope))
	trails.setup(world_seed, building, structures, 1 if edit_sync.is_host else 0, save.envelope.get("trails") if not save.is_empty() else null)
	var saved_pets: Array = WorldSaver.pets_from(save.envelope, Time.get_unix_time_from_system()) if not save.is_empty() else []
	var meadow := Vector3(0.5, TerrainGenerator.height_at(world_seed, 0, 0) + 1, 0.5)
	# A new cat waits a few steps ahead of the spawn, towards the watchtower: in view from the start.
	var ahead := Basis(Vector3.UP, PlayerSpawner.spawn_yaw_for(world_seed, meadow)) * Vector3.FORWARD * 5.0
	pet_sync.new_cat_offset = Vector3(ahead.x, 1.0, ahead.z)
	pet_sync.world_seed = world_seed
	pet_sync.look_aside = true
	pet_sync.wild_enabled = edit_sync.is_host  # wild creatures live in the world (S3-6)
	if not save.is_empty():
		pet_sync.trust = PetTrust.from_dict(save.envelope.get("pet_trust"))  # taming progress (S3-7)
		pet_sync.load_freed(save.envelope.get("freed"))
		memory.load_saved(save.envelope.get("memory"))  # verses remembered (S3-10)
	# S4-14: the landmarks each player has found, and who is in the game, for the compass bar.
	compass = CompassSync.new()
	compass.name = "CompassSync"  # same path on every peer: its RPCs depend on it
	compass.setup(world_seed, 1 if edit_sync.is_host else 0)
	compass.player_for = edit_sync.player_for
	if not save.is_empty():
		compass.load_saved(save.envelope.get("discoveries"))
	add_child(compass)
	# S4-15: hearts. A new world is as hard as this player chose in the menu (S6-22); a saved one keeps its own.
	health = HealthSync.new()
	health.name = "HealthSync"  # same path on every peer: its RPCs depend on it
	health.level = Difficulty.for_new_world()
	if not save.is_empty():
		health.load_saved(save.envelope.get("health"))
	health.setup(1 if edit_sync.is_host else 0, health.level == Difficulty.PEACEFUL)
	health.resting = _is_resting
	health.bed_check = func(c: Vector3i) -> bool: return sleep.bed_foot(c) != null
	sleep.went_to_bed.connect(health.remember_bed)
	compass.home_for = health.wake_point
	add_child(health)
	food = FoodSync.new()
	food.name = "FoodSync"  # same path on every peer: its RPCs depend on it
	food.setup(building, health, 1 if edit_sync.is_host else 0)
	health.warm = food.is_warm
	add_child(food)
	places = PlaceSync.new()
	places.name = "PlaceSync"  # same path on every peer: its RPCs depend on it
	places.setup(1 if edit_sync.is_host else 0)
	places.player_for = edit_sync.player_for
	places.block_at = building.block_at
	places.min_y = building.edit_log.min_y
	places.max_y = building.edit_log.max_y
	if not save.is_empty():
		places.load_saved(save.envelope.get("places"))
	places.place_known.connect(func(at: Variant, yaw: float) -> void:
		var me := local_player as PlayerController
		if me != null and at is Vector3:
			me.respawn(at)  # hovers until the ground there has loaded
			me.rotation.y = yaw)
	add_child(places)
	pet_sync.setup(building, meadow, terrain, 1 if edit_sync.is_host else 0, saved_pets)
	pet_care.raining = func() -> bool: return day_night != null and Weather.amount(world_seed, Weather.RAIN, day_night.clock.day, day_night.clock.hour) > 0.3
	pet_care.hidden_things = structures.chests_left
	pet_care.setup(pet_sync, building, 1 if edit_sync.is_host else 0)
	# S5-14, S5-24: the jeeps, waiting in the old cities.
	jeeps = JeepFleet.new()
	jeeps.name = "JeepFleet"  # same path on every peer: their RPCs depend on it
	jeeps.setup(building, world_seed, 1 if edit_sync.is_host else 0, save.envelope.get("jeeps") if not save.is_empty() else null)
	jeeps.give(&"bodies", _player_bodies)
	jeeps.give(&"player_for", edit_sync.player_for)
	jeeps.give(&"pets", pet_sync)
	jeeps.give(&"local_player", func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null)
	jeeps.give(&"bystanders", npc_sync.positions)
	jeeps.give(&"hour", func() -> float: return day_night.clock.hour if day_night != null else 12.0)
	jeeps.give(&"has_paint", func(peer: int, id: String) -> bool:
		var game := get_node_or_null("/root/MultiplayerManager")
		return game != null and game.accessories != null and game.accessories.paints(game.id_of(peer)).has(id))
	pet_sync.rides = jeeps.pet_seat
	pet_sync.is_riding = jeeps.is_riding
	add_child(jeeps)
	# S5-35: going to another player, or bringing them here.
	travel = TravelSync.new()
	travel.name = "TravelSync"  # same path on every peer: its RPCs depend on it
	travel.setup(1 if edit_sync.is_host else 0)
	travel.player_for = edit_sync.player_for
	travel.block_at = building.block_at
	travel.safe_spot = places.safe_spot
	travel.jeeps = jeeps
	travel.resting = func(peer: int) -> bool: return _is_resting(peer) or health.daze_left.has(peer) or sleep.in_bed.has(peer)
	travel.go.connect(func(at: Vector3, yaw: float) -> void:
		var me := local_player as PlayerController
		if me != null:
			me.respawn(at)  # hovers until the ground there has loaded
			me.rotation.y = yaw)
	add_child(travel)
	elements.setup(building, structures, pet_sync, 1 if edit_sync.is_host else 0)
	if edit_sync.is_host:
		grower = SaplingGrower.new()
		grower.name = "SaplingGrower"
		grower.quick = func(peer: int) -> bool: return charms.carries(peer, CharmSync.SPROUT)
		grower.setup(building)  # after the save is loaded: saplings in it start growing again
		if not save.is_empty():
			grower.load_timers(WorldSaver.saplings_from(save.envelope))  # and keep their progress
		add_child(grower)
		plants = PlantGrower.new()
		plants.name = "PlantGrower"
		plants.setup(building)
		add_child(plants)
		tree_faller = TreeFaller.new()  # S6-15: what hangs over a cut trunk fades away
		tree_faller.name = "TreeFaller"
		tree_faller.players = func() -> Array:
			return _player_bodies().values().filter(func(b: Variant) -> bool: return is_instance_valid(b)).map(func(b: Node3D) -> Vector3: return b.global_position)
		tree_faller.setup(building, true)
		add_child(tree_faller)
	else:
		tree_faller = TreeFaller.new()  # (a guest only asks it which logs an axe brings down)
		tree_faller.name = "TreeFaller"
		tree_faller.building = building
		tree_faller.set_process(false)
		add_child(tree_faller)
	building.trunk_over = tree_faller.trunk_over
	if edit_sync.is_host:
		# Flowing water: water runs into places dug or opened next to it (as ordinary world edits).
		water_flow = WaterFlow.new()
		water_flow.name = "WaterFlow"
		water_flow.setup(building)
		add_child(water_flow)

	day_night = DayNight.new()
	day_night.name = "DayNight"  # same path on every peer: its RPCs depend on it
	var clock := DayClock.load_default()
	if not save.is_empty() and WorldSaver.hour_from(save.envelope) >= 0.0:
		clock.hour = WorldSaver.hour_from(save.envelope)  # Continue: the same time of day
		clock.day = WorldSaver.day_from(save.envelope)
	# S4-13: Haven's own sky (clouds, the sun's glow), redrawn a little each frame as it changes.
	var env: Environment = $WorldEnvironment.environment
	if env.sky != null:
		env.sky.sky_material = DayNight.make_sky_material()
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	day_night.setup(clock, $WorldEnvironment.environment, $Sun, edit_sync.is_host)
	day_night.world_seed = world_seed
	day_night.highland_weight = func() -> float:
		if local_player == null:
			return 0.0
		var hp := local_player.global_position
		return TerrainGenerator.highland_weight(world_seed, floori(hp.x), floori(hp.z))
	day_night.in_halls = func() -> bool:  # S5-36: the catacombs are dark at every hour
		var cam := get_viewport().get_camera_3d()
		return cam != null and not Catacombs.at(world_seed, cam.global_position).is_empty()
	day_night.grove_weight = func() -> float:
		if local_player == null:
			return 0.0
		var p := local_player.global_position
		return TerrainGenerator.grove_weight(world_seed, floori(p.x), floori(p.z))
	day_night.place_weights = func() -> Vector2:
		if local_player == null:
			return Vector2.ZERO
		var pp := local_player.global_position
		return Vector2(TerrainGenerator.coast_weight(world_seed, floori(pp.x), floori(pp.z)), TerrainGenerator.ruinwood_weight(world_seed, floori(pp.x), floori(pp.z)))
	pet_sync.day_now = func() -> int: return day_night.clock.day
	# S4-7: wind high up, for the local player.
	var wind := WindSound.new()
	wind.name = "WindSound"
	wind.player_position = func() -> Vector3:
		return local_player.global_position if local_player != null else Vector3.ZERO
	add_child(wind)
	# S4-8: mist and sound at each waterfall (worked out from the seed on every peer).
	for f: Dictionary in TerrainGenerator.waterfalls(world_seed):
		add_child(WaterfallEffects.make(f))
	# S4-10: the glow and fireflies of each enchanted grove.
	for g: Dictionary in Glades.glades(world_seed):
		var fx := GladeEffects.make(g)
		fx.hour = func() -> float: return day_night.clock.hour
		add_child(fx)
	# S5-2: places far from spawn wake as players come near them.
	if TerrainGenerator.version >= 6:
		var far := FarPlaces.new()
		far.name = "FarPlaces"
		far.world_seed = world_seed
		far.structures = structures
		far.puzzles = puzzles
		far.npcs = npc_sync
		far.villages = villages
		far.hour = func() -> float: return day_night.clock.hour
		far.bodies = _player_bodies
		add_child(far)
	if block_lights != null and get_node_or_null("FarPlaces") != null:
		(get_node("FarPlaces") as FarPlaces).lights = block_lights.chooser
	add_child(day_night)
	_setup_mist()
	sleep.setup(building, day_night, 1 if edit_sync.is_host else 0)
	npc_sync.setup(world_seed, day_night, make_dialogue() if edit_sync.is_host else null, 1 if edit_sync.is_host else 0)
	villages.now = func() -> float: return day_night.clock.day + day_night.clock.hour / 24.0
	villages.places = homecoming.places
	villages.id_for = booklet._id_of
	villages.name_for = pet_sync._player_name
	villages.setup(world_seed, building, npc_sync, 1 if edit_sync.is_host else 0, save.envelope.get("villages") if not save.is_empty() else null)
	charms.bodies = _player_bodies
	charms.night = func() -> float: return maxf(block_lights.data.strength_at(day_night.clock.hour), day_night.underground) if block_lights != null else 0.0
	charms.setup(building, dark_mist, 1 if edit_sync.is_host else 0)
	homecoming.now = func() -> float: return day_night.clock.day + day_night.clock.hour / 24.0
	homecoming.setup(world_seed, structures, npc_sync, building, 1 if edit_sync.is_host else 0, save.envelope.get("folk") if not save.is_empty() else null)

	booklet.setup(1 if edit_sync.is_host else 0)
	enchant.setup(building, booklet, world_seed, 1 if edit_sync.is_host else 0)
	_setup_characters(save)
	christmas.id_for = booklet._id_of
	christmas.name_for = pet_sync._player_name
	christmas.pack_of = func(id: String) -> Inventory:
		return building.inventories.get(BuildingController.LOCAL_PLAYER_ID) if booklet._id_of(BuildingController.LOCAL_PLAYER_ID) == id else edit_sync.guest_inventories.get(id)
	christmas.villages = villages
	villages.season_line = christmas.line_for
	christmas.changed.connect(_on_christmas)
	christmas.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("christmas") if not save.is_empty() else null)
	tapes.christmas = func() -> bool: return christmas.on
	tapes.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("tapes") if not save.is_empty() else null)
	sleigh.id_for = booklet._id_of
	sleigh.name_for = pet_sync._player_name
	sleigh.bodies = _player_bodies
	sleigh.season = func() -> int: return Christmas.year_of(christmas.today.call()) if christmas.on else 0
	var sleigh_saved: Variant = save.envelope.get("christmas") if not save.is_empty() else null
	sleigh.setup(building, 1 if edit_sync.is_host else 0, sleigh_saved.get("sleigh") if sleigh_saved is Dictionary else null)
	var sleigh_view := SleighView.new()
	sleigh_view.name = "SleighView"
	sleigh_view.setup(sleigh, func() -> DayClock: return day_night.clock)
	add_child(sleigh_view)
	_setup_lantern(sleigh_saved.get("lantern") if sleigh_saved is Dictionary else null)
	if edit_sync.is_host:
		if not save.is_empty():
			booklet.load_saved(save.envelope.get("booklets"))
		booklet.look = _known_of
		building.player_edited.connect(func(peer: int, _old: int, new: int) -> void:
			if peer != BuildingController.WORLD_ID:
				booklet.count(peer, "dug" if new == TerrainGenerator.AIR else "placed"))
		craft_sync.crafted.connect(func(peer: int, outputs: Dictionary) -> void:
			for item: String in outputs:
				booklet.note(peer, "made", item))
		villages.helped.connect(func(peer: int, id: String, _gift: Dictionary) -> void: booklet.note(peer, "favors", id))
		shadows.driven_off.connect(func(peer: int) -> void: booklet.count(peer, "wisps"))
	# S4-0: F3 frame counter and /fps (host and guest).
	var frames := FrameCounter.new()
	frames.name = "FrameCounter"
	frames.where = func() -> Dictionary:
		return {} if not is_instance_valid(local_player) else {"pos": local_player.global_position + Vector3(0, 0.05, 0),
			"forward": -local_player.global_basis.z, "seed": world_seed}
	add_child(frames)
	var console := DebugConsole.new()
	console.name = "DebugConsole"
	console.add_command("fps", frames.report)
	console.add_command("time", _debug_time)
	console.add_command("christmas", _debug_christmas)
	console.add_command("sleigh", _debug_sleigh)
	console.add_command("lantern", _debug_lantern)
	console.add_command("tower", _debug_tower)
	console.add_command("grove", _debug_grove)
	console.add_command("landmarks", _debug_landmarks)
	console.add_command("found", _debug_found)
	console.add_command("hearts", _debug_hearts)
	console.add_command("hurt", _debug_hurt)
	console.add_command("mist", _debug_mist)
	console.add_command("weather", _debug_weather)
	console.add_command("wildlife", func() -> String: return Strings.t("debug.wildlife", wildlife.showing()))
	console.add_command("shadow", _debug_shadow)
	console.add_command("shadows", _debug_shadows)
	console.add_command("flow", _debug_flow)
	console.add_command("graphics", func(args: PackedStringArray) -> String:
		if args.is_empty():
			return Strings.t("debug.graphics", {"level": Strings.t(GraphicsQuality.LABELS[GraphicsQuality.current()])})
		if not GraphicsQuality.LEVELS.has(args[0]):
			return Strings.t("debug.graphics.usage")
		GraphicsQuality.save(args[0])
		apply_graphics(args[0])
		return Strings.t("debug.graphics", {"level": Strings.t(GraphicsQuality.LABELS[args[0]])}))
	console.add_command("lights", func() -> String:
		if block_lights == null:
			return Strings.t("debug.lights.none")
		return Strings.t("debug.lights", {"known": block_lights.chooser.count, "lit": block_lights.lit_cells().size(),
			"pool": block_lights.data.pool, "strength": roundi(block_lights.data.strength_at(day_night.clock.hour) * 100.0)}))
	console.add_command("pet", _debug_pet)
	console.add_command("pets", _debug_pets)
	console.add_command("wild", _debug_wild)
	console.add_command("npc", _debug_npc)
	console.add_command("village", _debug_village)
	console.add_command("music", _debug_music)
	console.add_command("jeep", _debug_jeep)
	console.add_command("stones", _debug_stones)
	console.add_command("seq", func() -> String:
		return Strings.t("debug.seq", {"seq": building.edit_log.seq, "count": building.edit_log.edit_count()}))
	console.add_command("hash", func() -> String:
		return Strings.t("debug.hash", {"hash": building.edit_log.checksum(), "seq": building.edit_log.seq}))
	if OS.is_debug_build():
		console.add_command("dropnext", _debug_drop_next)
		console.add_command("drop", _debug_drop)
		console.add_command("grow", _debug_grow)
		console.add_command("bloom", _debug_bloom)
		console.add_command("rebuild", _debug_rebuild)
		console.add_command("spawnpet", _debug_spawnpet)
		console.add_command("tamepet", _debug_tamepet)
	add_child(console)

	# Only a hosted game saves. Opening world.tscn straight from the editor never overwrites a world.
	if hosting:
		saver = WorldSaver.new()
		saver.name = "WorldSaver"
		saver.setup(WorldSaver.path_for(mm.world_name), building, inventory)
		saver.treasure = structures.to_save
		saver.folk = homecoming.to_save
		saver.pets = pet_sync.to_save
		saver.guest_inventories = edit_sync.guest_inventories_to_save
		saver.hour = func() -> float: return day_night.clock.hour
		saver.day = func() -> int: return day_night.clock.day
		saver.freed = func() -> Dictionary: return pet_sync.freed.duplicate()
		saver.pet_trust = func() -> Dictionary: return pet_sync.trust.to_dict()
		saver.memory = memory.to_save
		saver.discoveries = compass.to_save
		saver.health = health.to_save
		saver.places = places.to_save
		saver.jeeps = jeeps.to_save
		saver.puzzles = puzzles.to_save
		saver.trails = trails.to_save
		saver.storage = storage.to_save
		saver.signs = signs.to_save
		saver.tapes = tapes.to_save
		saver.villages = villages.to_save
		saver.christmas = func() -> Dictionary: return christmas.to_save().merged({"sleigh": sleigh.to_save(), "lantern": lantern.to_save()})
		saver.characters = characters.to_save
		saver.booklets = booklet.to_save
		saver.saplings = grower.to_save
		add_child(saver)
		var panel := SavePanel.new()
		panel.name = "SavePanel"
		panel.setup(saver)
		add_child(panel)
		if not save.is_empty() and save.used_backup:
			panel.show_message(Strings.t("save.used_backup"), 12.0)  # important: stays up longer

	if keeping:
		_setup_keeping()
	if local_player != null:
		_setup_local_player()


## HOST, S5-20: nobody plays on this PC. Nothing of the world is drawn or heard; the host only works out what its
## guests need, and shows who they are.
func _setup_keeping() -> void:
	get_viewport().disable_3d = true
	Engine.max_fps = KEEPING_FPS
	for n: Node in [wildlife, weather, light_shafts, place_sounds, music, tapes, mist_banks, shadow_view, biome_tints, snow, get_node_or_null("WindSound")]:
		if n != null:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var rules := BreakTime.load_saved()
	parent_sync.host_plays = false
	parent_sync.attach(rules, reward_sync, 1)
	var screen := HostScreen.new()
	screen.name = "HostScreen"
	screen.setup(rules, parent_sync, load("res://scripts/ui/main_menu.gd").lan_addresses(IP.get_local_addresses()))
	screen.leave_pressed.connect(func() -> void: MultiplayerManager.return_to_menu())  # (the world is saved on the way out)
	add_child(screen)
	var parents := ParentWindow.new()
	parents.name = "ParentWindow"
	parents.mouse_free = true
	parents.setup(rules, parent_sync)
	add_child(parents)
	screen.parent_pressed.connect(parents.set_open.bind(true))
	if saver != null:
		screen.save_pressed.connect(func() -> void: saver.save_now())
		(get_node("SavePanel") as SavePanel).buttons = false  # the screen has its own
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## HOST, S6-1: what is known of the player at `peer` for their booklet: {Booklet set: keys}. Asked once a second, so
## places are looked up only while they are new.
func _known_of(peer: int, pid: String) -> Dictionary:
	var written: Array = booklet.records[pid].sets.places if booklet.records.has(pid) else []
	var out := {"places": [], "kinds": [], "mended": [], "mends": [], "friends": [],
		"verses": memory.remembered.get(pid, []), "chests": structures.keys_of(pid).filter(func(k: String) -> bool: return not k.begins_with(StructureSync.STAR_KEYS)),
		"trails": structures.keys_of(pid).filter(func(k: String) -> bool: return Trails.is_id(k.get_slice("/", 0))),
		"dawn": structures.keys_of(pid).filter(func(k: String) -> bool: return k.ends_with("/dawn")).map(func(k: String) -> String: return k.get_base_dir().get_file()),
		"puzzles": puzzles.states.keys().filter(puzzles.is_solved), "folk": homecoming.here.keys()}
	for id: Variant in compass.found.get(pid, []):
		if not written.has(id):
			var l := Landmarks.find(world_seed, compass.landmarks, str(id))
			if not l.is_empty():
				out.places.append(id)
				out.kinds.append(l.name_key)
	for p: PetSync.Pet in pet_sync.pets_of(peer):
		out.friends.append(p.species.id)
	var mended := homecoming.places()
	for key: String in mended:
		if mended[key].mended:
			out.mended.append(key)
			out.mends.append(Booklet.kind_of(mended[key].kind))
	for i in jeeps.jeeps.size():
		var j: JeepSync = jeeps.jeeps[i]
		if j.rules.missing(j.parts).is_empty():
			out.mended.append("jeep/%d" % i)
			out.mends.append("jeep")
	return out


## HOST. The land around guest `p` is loaded for them, so that pets and wild creatures have ground to walk on
## however far they are from the host's own player, if there is one (only its shape: nothing is drawn).
func _load_land_around(p: Node3D) -> void:
	var viewer := VoxelViewer.new()
	viewer.name = "HostViewer"
	viewer.view_distance = GUEST_VIEW
	viewer.requires_visuals = false
	viewer.requires_collisions = true
	p.add_child(viewer)


## S5-11: the dark mist keeps far from lighthouse `key` while its lamp burns.
func _beacon(key: String) -> void:
	if block_lights == null:
		return
	var lamp: Dictionary = structures.lamps[key]
	if lamp.lit:
		block_lights.chooser.beacons[lamp.cell] = Catacombs.LAMP_CLEAR if lamp.has("small") else LighthouseLight.CLEAR
	else:
		block_lights.chooser.beacons.erase(lamp.cell)


## S5-34: the same for a repaired building that says so ("clear": the watchtower with its lookout lit).
func _repair_beacon(key: String) -> void:
	var r: Dictionary = structures.repairs[key]
	var clear := JsonUtil.int_or(r.marker.get("clear"), 0)
	if block_lights == null or clear <= 0:
		return
	if r.done:
		block_lights.chooser.beacons[r.cell] = float(clear)
	else:
		block_lights.chooser.beacons.erase(r.cell)


## S4-13: sets the graphics quality (GraphicsQuality.LOW, MEDIUM or HIGH) on everything it reaches:
## shadows, the sky, water, lantern lights and (once the local player is in) the view distance.
## S4-15: the dark mist. Every peer draws it and slows its own player in it; the host wears hearts down.
func _setup_mist() -> void:
	dark_mist = DarkMist.new(world_seed)
	for key: String in structures.lamps:
		_beacon(key)
	structures.lamp_changed.connect(func(key: String, _lit: bool, _live: bool) -> void: _beacon(key))
	for key: String in structures.repairs:
		_repair_beacon(key)
	structures.repair_changed.connect(_repair_beacon)
	var chooser: LightChooser = block_lights.chooser if block_lights != null else null
	var ranges: Dictionary = block_lights.ranges() if block_lights != null else {}
	mist_banks = MistBanks.new()
	mist_banks.name = "MistBanks"
	mist_banks.setup(world_seed, dark_mist, day_night, health)
	mist_banks.lights = chooser
	mist_banks.ranges = ranges
	mist_banks.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	mist_banks.player = func() -> PlayerController: return local_player as PlayerController
	add_child(mist_banks)
	# S5-9: birds, fish, butterflies and crabs, worked out by each peer.
	wildlife = WildlifeView.new()
	wildlife.name = "Wildlife"
	wildlife.setup(world_seed)
	wildlife.clock = func() -> DayClock: return day_night.clock if day_night != null else null
	wildlife.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	wildlife.bodies = _player_bodies
	wildlife.block_at = building.block_at
	add_child(wildlife)
	# S5-10: rain, snow on the peaks, and fog banks.
	weather = WeatherView.new()
	weather.name = "Weather"
	weather.setup(world_seed, day_night)
	weather.camera = wildlife.camera
	weather.block_at = building.block_at
	weather.ignore = func() -> Array:
		return _player_bodies().values().filter(func(b: Variant) -> bool: return b is CollisionObject3D).map(func(b: CollisionObject3D) -> RID: return b.get_rid())
	weather.christmas = christmas.on
	add_child(weather)
	weather_events = WeatherEventsView.new()
	weather_events.name = "WeatherEvents"
	weather_events.world_seed = world_seed
	weather_events.day_night = day_night
	weather_events.structures = structures
	weather_events.building = building
	weather_events.camera = wildlife.camera
	weather_events.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	weather_events.christmas = christmas.on
	add_child(weather_events)
	# S5-10: shafts of light in the woods, and what each place sounds like.
	light_shafts = LightShafts.new()
	light_shafts.name = "LightShafts"
	light_shafts.setup(world_seed, day_night)
	light_shafts.camera = wildlife.camera
	light_shafts.block_at = building.block_at
	add_child(light_shafts)
	place_sounds = PlaceSounds.new()
	place_sounds.name = "PlaceSounds"
	place_sounds.setup(world_seed, day_night)
	place_sounds.player_position = func() -> Variant: return local_player.global_position if local_player != null else null
	add_child(place_sounds)
	music = MusicPlayer.new()
	music.name = "Music"
	music.christmas = christmas.on
	add_child(music)
	tapes.music = music
	if edit_sync.is_host:
		mist_watch = MistWatch.new()
		mist_watch.name = "MistWatch"
		mist_watch.mist = dark_mist
		mist_watch.health = health
		mist_watch.warm = food.is_warm
		mist_watch.lights = chooser
		mist_watch.ranges = ranges
		mist_watch.hour = func() -> float: return day_night.clock.hour
		mist_watch.bodies = _player_bodies
		add_child(mist_watch)
	# Shadow creatures: the host decides; every peer draws them.
	shadows.setup(world_seed, ShadowRules.load_file(), dark_mist, health, 1 if edit_sync.is_host else 0)
	shadows.lights = chooser
	shadows.ranges = ranges
	shadows.hour = func() -> float: return day_night.clock.hour
	shadows.bodies = _player_bodies
	shadows.player_for = edit_sync.player_for
	shadows.push_local = func(impulse: Vector3) -> void:
		var me := local_player as PlayerController
		if me != null:
			me.push(impulse)
	if edit_sync.is_host:
		elements.light_used.connect(func(eye: Vector3) -> void: shadows.lens_shone(eye))
	lantern.wisps_near = func(at: Vector3) -> int: return shadows.near_count(at, LanternWalk.WISP_NEAR)
	lantern.by_lamp = func(at: Vector3) -> bool: return DarkMist.light_clear(at, chooser, ranges, 1.0) <= 0.0
	shadow_view = ShadowView.new()
	shadow_view.name = "ShadowView"
	shadow_view.setup(shadows, func() -> Camera3D: return get_viewport().get_camera_3d())
	add_child(shadow_view)


## Player bodies by peer id (never pets).
## True while player `peer` is on a break (their screen says so: PlayerController.held_still).
func _is_resting(peer: int) -> bool:
	var p := players.get_node_or_null(str(peer)) as PlayerController
	return p != null and p.held_still


func _player_bodies() -> Dictionary:
	var out := {}
	for b: Node in players.get_children():
		if b is Node3D and str(b.name).is_valid_int():
			out[str(b.name).to_int()] = b
	return out


## S5-25: this player changed setting `key` in the world.
func _setting_changed(key: String) -> void:
	match key:
		GameSettings.MUSIC_VOLUME:
			music.volume = GameSettings.get_float(key, 0.0, 1.0)
		GameSettings.GRAPHICS_QUALITY:
			apply_graphics(GraphicsQuality.current())
		GameSettings.SHOW_MEMORY_STONES:
			memory.set_stones_visible(GameSettings.get_bool(key))
		GameSettings.COMFORT_VIEW, GameSettings.FIELD_OF_VIEW:
			if local_player != null:
				local_player.apply_view_settings()
			weather_events.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)


func apply_graphics(level: String) -> void:
	var env: Environment = $WorldEnvironment.environment
	var to := {"env": env, "sun": $Sun, "sky": env.sky, "water": BlockLibrary.last_water, "surf": BlockLibrary.last_surf, "shadow_atlas": true}
	if env.sky != null:
		to.sky_material = env.sky.sky_material
	if day_night != null:
		to.moon = day_night.get_node_or_null("Moon")
	if block_lights != null:
		to.lights = block_lights
	if wildlife != null:
		to.wildlife = wildlife
	if weather != null:
		to.weather = weather
	if light_shafts != null:
		to.shafts = light_shafts
	if local_player != null:
		to.viewer = local_player.get_node_or_null("VoxelViewer")
	GraphicsQuality.apply(level, to)

## Gives the terrain its mesher, generator (seed + edits) and bounds. Host: at once. Client: when
## EditSync has downloaded the world.
func _start_terrain() -> void:
	var mesher := VoxelMesherBlocky.new()
	mesher.library = BlockLibrary.build()
	# S5-1: grass and leaves take their biome's colour.
	biome_tints = BiomeTintMap.new()
	biome_tints.name = "BiomeTintMap"
	biome_tints.setup(world_seed, BlockLibrary.last_materials, func() -> Camera3D: return get_viewport().get_camera_3d())
	add_child(biome_tints)
	snow = SnowCover.new()  # S6-10
	snow.name = "SnowCover"
	snow.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	snow.tool = terrain.get_voxel_tool()
	snow.tool.channel = VoxelBuffer.CHANNEL_TYPE
	snow.setup(BlockLibrary.last_materials)
	snow.on = christmas.on
	building.block_changed.connect(func(cell: Vector3i, _old: int, _new: int) -> void: snow.changed(cell))
	add_child(snow)
	mesher.occlusion_enabled = true  # soft dark corners where blocks meet (vertex colour)
	mesher.occlusion_darkness = 0.7
	terrain.mesher = mesher
	terrain.mesh_block_size = 32  # S4-7: fewer, bigger chunks to draw (mountains have a lot of surface)
	generator = SeedVoxelGenerator.new(world_seed, building.overlay)
	# S4-12: lanterns, torches and glowcaps light up the night (the nearest few get a real light).
	block_lights = BlockLights.new()
	block_lights.name = "BlockLights"
	var light_data := BlockLightData.load_file(building.registry)
	generator.report_ids = light_data.kinds
	block_lights.setup(light_data, building, generator.take_found,
		func() -> float: return day_night.clock.hour if day_night != null else 12.0,
		func() -> Variant:
			var cam := get_viewport().get_camera_3d()
			return cam.global_position if cam != null else null)
	block_lights.underground = func() -> float: return day_night.underground if day_night != null else 0.0
	add_child(block_lights)
	for key: String in structures.lamps:
		_beacon(key)
	for key: String in structures.repairs:
		_repair_beacon(key)
	var far := get_node_or_null("FarPlaces") as FarPlaces
	if far != null:  # S5-12: no mist in the villages
		far.lights = block_lights.chooser
		block_lights.chooser.beacons.merge(far.keep_out)
	if mist_banks != null:  # a guest's terrain starts after the mist (once the world has arrived)
		mist_banks.lights = block_lights.chooser
		mist_banks.ranges = block_lights.ranges()
		shadows.lights = block_lights.chooser
		shadows.ranges = block_lights.ranges()
	terrain.generator = generator
	apply_graphics(GraphicsQuality.current())
	# Same world limits the host's WorldEditLog enforces for edits.
	var limits := building.edit_log
	var r := limits.max_horizontal
	terrain.bounds = AABB(
		Vector3(-r, limits.min_y, -r),
		Vector3(2 * r + 1, limits.max_y - limits.min_y + 1, 2 * r + 1))


func _exit_tree() -> void:
	if keeping:
		get_viewport().disable_3d = false
		Engine.max_fps = 0
	if generator != null:
		generator.closing = true  # drop the chunks still queued, or leaving waits for all of them


func _on_player_ready(p: Node) -> void:
	if p is CharacterBody3D and p.is_local():
		local_player = p
		if started:
			_setup_local_player()
	elif multiplayer.is_server() and p is CharacterBody3D:
		_load_land_around(p)


## Spawn point, void limit and building tools for the player this peer controls.
func _setup_local_player() -> void:
	var p := local_player
	p.spawn_point = PlayerSpawner.spawn_point_for(world_seed, multiplayer.get_unique_id())
	p.spawn_yaw = PlayerSpawner.spawn_yaw_for(world_seed, p.spawn_point)  # facing the watchtower
	# Feet inside the lowest layer of blocks: out of the world. (Lower, someone could come to rest on its underside.)
	p.void_y = building.edit_log.min_y + 0.25
	apply_graphics(GraphicsQuality.current())  # S4-13: the view distance is the local player's
	p.block_at = building.block_at  # ladders (S4-2)
	p.respawn()  # hovers until the ground under it has loaded
	places.request()  # back where they left off, if they have been here before

	# Clients show and use the copy of their inventory the host keeps sending.
	var my_inventory: Inventory = inventory if multiplayer.is_server() else edit_sync.local_inventory
	var interactor := BlockInteractor.new()
	interactor.name = "BlockInteractor"
	interactor.setup(building, terrain, p.get_node("Head/Camera3D"), p, my_inventory)
	interactor.digging = building.digging
	p.add_child(interactor)
	var hand := HandView.new()  # S6-18
	hand.name = "HandView"
	hand.setup(p, interactor)
	p.get_node("Head/Camera3D").add_child(hand)
	var hotbar := Hotbar.new()
	hotbar.setup(interactor, my_inventory, registry)
	add_child(hotbar)
	var screen := InventoryScreen.new()
	screen.name = "InventoryScreen"
	screen.setup(my_inventory, registry, craft_sync, p)
	screen.enchant = enchant
	screen.points = func() -> int: return Booklet.points(booklet.mine)
	screen.move_requested.connect(edit_sync.request_move)
	screen.bag_requested.connect(edit_sync.request_bag)
	add_child(screen)
	interactor.workbench_used.connect(screen.open_crafting)
	var chest_screen := StorageScreen.new()  # (after the inventory screen: it hears the keys first)
	chest_screen.name = "StorageScreen"
	chest_screen.setup(storage, my_inventory, registry)
	add_child(chest_screen)
	interactor.chest_used.connect(storage.request_open)
	var prompt := InteractPrompt.new()
	prompt.name = "InteractPrompt"
	prompt.setup(structures, p.get_node("Head/Camera3D"), terrain, pet_sync, npc_sync, memory)
	if compass_bar == null:
		compass_bar = CompassBar.new()
		compass_bar.name = "CompassBar"
		var cam: Camera3D = p.get_node("Head/Camera3D")
		compass_bar.setup(compass, players, func() -> Camera3D: return cam if is_instance_valid(cam) else null)
		compass_bar.jeeps_at = jeeps.found_places
		compass_bar.sleigh_at = func() -> Variant: return sleigh.pos if sleigh.here and sleigh.found else null
		compass_bar.lantern_to = func() -> Variant: return lantern.goal if lantern.carrier != 0 and lantern.carrier == lantern.local_peer else null
		add_child(compass_bar)
	if hearts_bar == null:
		hearts_bar = HeartsBar.new()
		hearts_bar.name = "HeartsBar"
		hearts_bar.setup(health)
		add_child(hearts_bar)
		meal_bar = MealBar.new()
		meal_bar.name = "MealBar"
		meal_bar.setup(food)
		add_child(meal_bar)
		food.changed.connect(func() -> void:
			var me := local_player as PlayerController
			if me != null:
				me.meal_speed = Meals.speed(food.mine))
		health.fainted.connect(func() -> void:
			var me := local_player as PlayerController
			if me != null:
				me.dazed = true)
		health.woke.connect(func(at: Variant) -> void:
			var me := local_player as PlayerController
			if me != null:
				me.dazed = false
				me.respawn(at))
	p.landed.connect(health.report_fall)
	prompt.held_item = interactor.selected_item
	prompt.tapes = tapes
	tapes.told.connect(func(text: String) -> void: prompt.show_message(text))
	prompt.sleigh = sleigh
	sleigh.told.connect(func(text: String) -> void: prompt.show_message(text))
	prompt.lantern = lantern
	lantern.told.connect(func(text: String) -> void: prompt.show_message(text))
	prompt.care = pet_care
	prompt.chairs = chairs
	prompt.giving = giving
	prompt.held_slot = func() -> int: return interactor.selected
	prompt.name_of = func(peer: int) -> String: return str(MultiplayerManager.people.get(peer, {}).get("name", Strings.t("give.someone")))
	giving.gave.connect(prompt.show_given)
	giving.gave.connect(func(_peer: int, _item: String, _n: int, mine: bool) -> void:
		if mine:
			hand.swing_once())
	giving.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(GiveSync.ERRORS[why])))
	prompt.villages = villages
	prompt.pack = my_inventory
	villages.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(VillageSync.REFUSED[why])))
	var sign_panel := SignPanel.new()
	sign_panel.name = "SignPanel"
	sign_panel.setup(signs)
	add_child(sign_panel)
	prompt.sign_chosen.connect(sign_panel.write_on)
	interactor.furniture_used.connect(func(cell: Vector3i) -> void:
		if BlockLibrary.is_sign(building.block_at(cell)):
			sign_panel.write_on(cell)
		elif BlockLibrary.is_tape_player(building.block_at(cell)):
			tapes.request_use(cell, interactor.selected)
		else:
			chairs.request_sit(cell))
	var present_panel := PresentPanel.new()
	present_panel.name = "PresentPanel"
	present_panel.setup(christmas, registry, my_inventory, func() -> int: return interactor.selected)
	add_child(present_panel)
	var festive := func(cell: Vector3i) -> void:
		if FestiveShapes.is_present(building.block_at(cell)):
			christmas.request_look(cell)
		else:
			christmas.request_trim(cell, interactor.selected_item())
	interactor.festive_used.connect(festive)
	prompt.festive_chosen.connect(festive)
	christmas.told.connect(func(text: String) -> void: prompt.show_message(text))
	christmas.changed.connect(func(on: bool) -> void: prompt.show_message(Strings.t("christmas.begun" if on else "christmas.over")))
	signs.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(SignSync.ERRORS[why])))
	prompt.nothing_in_view.connect(func() -> void: screen.set_open(true))  # E opens the inventory (S3-12)
	add_child(prompt)
	var pets_panel := PetsPanel.new()
	pets_panel.name = "PetsPanel"
	pets_panel.setup(pet_sync)
	pets_panel.care = pet_care
	add_child(pets_panel)
	var verses_panel := VersesPanel.new()
	verses_panel.name = "VersesPanel"
	verses_panel.setup(memory)
	add_child(verses_panel)
	var booklet_panel := BookletPanel.new()
	booklet_panel.name = "BookletPanel"
	booklet_panel.trails = trails
	booklet_panel.setup(booklet, registry, craft_sync.crafter)
	add_child(booklet_panel)
	booklet.badges_won.connect(func(ids: Array[String]) -> void:
		prompt.show_message(Strings.t("booklet.new_badge", {"badge": ", ".join(ids.map(BookletPanel.badge_name))})))
	booklet.level_reached.connect(func(level: int) -> void:
		prompt.show_message(Strings.t("booklet.new_level", {"level": level, "title": Booklet.title(level)})))
	booklet.changed.connect(screen.refresh)
	booklet.request()
	var travel_panel := TravelPanel.new()
	travel_panel.name = "TravelPanel"
	travel_panel.setup(travel, pet_sync.other_players)
	add_child(travel_panel)
	travel.message.connect(prompt.show_message)
	var wardrobe := WardrobePanel.new()
	wardrobe.name = "WardrobePanel"
	wardrobe.setup(accessory_sync)
	wardrobe.jeep_beside = func() -> JeepSync: return jeeps.paintable(p.global_position)
	add_child(wardrobe)
	# S5-25: F2: this player's settings, which take effect at once, and the way back to the main menu.
	var settings := SettingsWindow.new()
	settings.name = "SettingsWindow"
	settings.blocked = func() -> bool: return p.held_still
	settings.changed.connect(_setting_changed)
	settings.guest = not edit_sync.is_host
	if edit_sync.is_host:
		settings.difficulty = func() -> String: return health.level
		settings.difficulty_chosen.connect(func(level: String) -> void:
			health.set_level(level)
			prompt.show_message(Strings.t("difficulty.changed", {"level": Difficulty.name_of(level)})))
	settings.switch_pressed.connect(func() -> void: (get_node("CharacterSwitch") as CharacterSwitch).set_open(true))
	characters.message.connect(prompt.show_message)
	settings.leave_pressed.connect(func() -> void: MultiplayerManager.return_to_menu())  # (a host's world is saved on the way out)
	add_child(settings)
	# S6-14: one menu for them all, and the first steps of a new player.
	var tabs := PanelTabs.new()
	tabs.name = "PanelTabs"
	for panel: Node in [screen, pets_panel, booklet_panel, verses_panel, wardrobe, travel_panel, settings]:
		tabs.add_panel(panel)
	add_child(tabs)
	var steps := FirstStepsCard.new()
	steps.name = "FirstStepsCard"
	steps.setup(booklet, my_inventory, p)
	add_child(steps)
	settings.changed.connect(func(key: String) -> void:
		if key == GameSettings.SHOW_FIRST_STEPS:
			steps.set_shown(GameSettings.get_bool(key)))
	memory.paint_won.connect(func(ids: Array[String]) -> void:
		prompt.show_message(Strings.t("memory.paint", {"item": ", ".join(ids.map(JeepPaints.name_of))})))
	memory.request_progress()  # (a guest's own list, from the host)
	if memory.is_host:
		memory.give_paints(BuildingController.LOCAL_PLAYER_ID)
	pet_sync.local_hand = interactor.selected_item
	pet_sync.local_body = func() -> Node3D: return p
	var speech := DialogueBox.new()
	speech.name = "DialogueBox"
	speech.setup(npc_sync)
	add_child(speech)
	# Elemental tools: right click uses one, holding the fan lets you glide.
	var camera: Camera3D = p.get_node("Head/Camera3D")
	interactor.pack_used.connect(func(slot: int) -> void:
		var why := InventoryScreen.why_not_bag(interactor.inventory, slot)
		var pack := interactor.selected_item()
		if why == "":
			edit_sync.request_bag(slot)
		prompt.show_message(Strings.t(why) if why != "" else Strings.t("ui.inventory.back_on", {"pack": registry.display_name(pack), "n": registry.room(pack)})))
	interactor.food_used.connect(food.request_eat)
	food.ate.connect(func(item: String) -> void: prompt.show_message(Strings.t("meal.ate", {"dish": registry.display_name(item), "does": Meals.line(item)})))
	food.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(FoodSync.ERRORS[why])))
	interactor.tool_used.connect(func(item: String) -> void: elements.request_use(item, -camera.global_basis.z))
	p.can_glide = func() -> bool: return registry.tool_kind(interactor.selected_item()) == "air"
	interactor.selection_changed.connect(func(_i: int) -> void:
		var hint: String = TOOL_HINTS.get(registry.tool_kind(interactor.selected_item()), "")
		if hint != "":
			prompt.show_message(Strings.t(hint))
		elif Meals.is_food(interactor.selected_item()):
			prompt.show_message(Strings.t("meal.hint", {"dish": registry.display_name(interactor.selected_item()), "does": Meals.line(interactor.selected_item())}))
		elif my_inventory.uses_left(interactor.selected) == 0:
			prompt.show_message(Strings.t("tool.worn_out", {"tool": registry.display_name(interactor.selected_item())})))
	interactor.tool_worn_out.connect(func(item: String) -> void:
		prompt.show_message(Strings.t("tool.worn_out", {"tool": registry.display_name(item)})))
	elements.pushed.connect(func(player: String) -> void: prompt.show_message(Strings.t("ui.tool.pushed", {"player": player})))
	# The Updraft Charm (S3-10): the host starts and ends each flight; a timer shows what is left.
	var flight_label := _make_flight_label()
	elements.updraft_changed.connect(func(peer: int, seconds: float) -> void:
		if peer != multiplayer.get_unique_id():
			return
		var was_on: bool = p.updraft_on
		p.set_updraft(seconds)
		if seconds > 0.0:
			prompt.show_message(Strings.t("ui.tool.updraft_on"))
		elif was_on:
			prompt.show_message(Strings.t("ui.tool.updraft_over")))
	elements.use_refused.connect(func(error: String, seconds: float) -> void:
		if error == "flying":
			prompt.show_message(Strings.t("ui.tool.updraft_flying"))
		elif error == "resting":
			prompt.show_message(Strings.t("ui.tool.updraft_resting", {"time": clock_text(seconds)})))
	var flight_timer := Timer.new()
	flight_timer.wait_time = 0.25
	flight_timer.autostart = true
	flight_timer.timeout.connect(func() -> void:
		flight_label.visible = p.updraft_on
		if p.updraft_on:
			flight_label.text = Strings.t("ui.tool.updraft_time", {"time": clock_text(p.updraft_left)}))
	add_child(flight_timer)
	# S6-23: the Dawn Lens grows warm in the hand where something hidden waits, once at each place.
	var warm_at := {}
	flight_timer.timeout.connect(func() -> void:
		if p.held == DAWN_LENS:
			var place := structures.hidden_near(p.global_position, WARM_REACH)
			if place != "" and not warm_at.has(place):
				warm_at[place] = true
				prompt.show_message(Strings.t("ui.tool.lens_warm")))
	structures.inscription_revealed.connect(func(key: String) -> void:
		if (structures.spots[key].center as Vector3).distance_to(p.global_position) < ElementSync.LIGHT_RANGE + 4.0:
			prompt.show_message(Strings.t("ui.tool.revealed_chest") if structures.spots[key].type == "chest" else Strings.t("ui.tool.revealed")))
	# Beds (S3-11, S3-17): E or a right click on a bed at night lies down; when everyone is in bed they
	# rest a few seconds (the veil darkens), then it is morning.
	prompt.jeep = jeeps
	jeeps.message.connect(prompt.show_message)
	if weather_events != null:
		weather_events.message.connect(prompt.show_message)
	prompt.sleep = sleep
	prompt.building = building
	var sleep_view := _make_sleep_view()
	var my_bed := {"cell": Vector3i.ZERO}
	var me := multiplayer.get_unique_id()
	sleep.sleepers_changed.connect(func(peers: Array, total: int, rest: float) -> void:
		if peers.has(me):
			if not p.sleeping:
				p.lie_down(sleep.lie_point(my_bed.cell), sleep.toward_feet(my_bed.cell))
			if rest > 0.0:
				sleep_view.text.text = Strings.t("ui.sleep.resting")
			else:
				sleep_view.text.text = Strings.t("ui.sleep.alone") if total <= 1 \
					else Strings.t("ui.sleep.waiting", {"asleep": peers.size(), "total": total})
		elif p.sleeping:
			p.stand_up()
		_fade_veil(sleep_view.veil, rest)
		sleep_view.layer.visible = p.sleeping)
	sleep.woke_up.connect(func() -> void:
		p.stand_up()
		_fade_veil(sleep_view.veil, 0.0)
		sleep_view.layer.visible = false
		prompt.show_message(Strings.t("ui.sleep.morning")))
	sleep.refused.connect(func(error: String) -> void:
		prompt.show_message(Strings.t(SLEEP_ERRORS.get(error, "ui.sleep.error.unknown"))))
	p.wants_to_get_up.connect(func() -> void:
		_fade_veil(sleep_view.veil, 0.0)
		sleep_view.layer.visible = false
		sleep.request_wake())
	prompt.bed_chosen.connect(func(cell: Vector3i) -> void: my_bed.cell = cell)
	interactor.bed_used.connect(prompt.use_bed)  # right click on a bed (S3-17)
	var stone_panel := MemoryPanel.new()
	stone_panel.name = "MemoryPanel"
	stone_panel.setup(memory)
	add_child(stone_panel)
	memory.bloomed.connect(func(_key: String, player: String) -> void:
		if not stone_panel.is_open():
			prompt.show_message(Strings.t("ui.memory.bloomed", {"player": player})))
	structures.rebuilt.connect(func(key: String) -> void:  # S4-11: a ruin finished, seen by everyone
		var done := str(structures.rebuilds[key].marker.get("done", ""))
		if Strings.has(done):
			prompt.show_message(Strings.t(done)))
	prompt.note_opened.connect(trails.read)
	trails.moved_on.connect(func(_id: String, player: String) -> void:
		if not prompt.is_reading():  # (whoever read it has it before them)
			prompt.show_message(Strings.t("trail.someone_read", {"player": player})))
	prompt.puzzles = puzzles
	prompt.chest_chosen.connect(storage.request_open)
	storage.shut.connect(func(why: String) -> void:
		if StorageSync.ERRORS.has(why):
			prompt.show_message(Strings.t(StorageSync.ERRORS[why])))
	building.edit_rejected.connect(func(why: String) -> void:
		if why == "chest_full":
			prompt.show_message(Strings.t("storage.full"))
		elif why == "present_full":
			prompt.show_message(Strings.t("christmas.present_full"))
		elif why == "tape_inside":
			prompt.show_message(Strings.t("tape.inside"))
		elif why == "out_of_season":
			prompt.show_message(Strings.t("christmas.out_of_season")))
	puzzles.solved.connect(func(_key: String) -> void: prompt.show_message(Strings.t("puzzle.solved")))
	puzzles.refused.connect(func(why: String) -> void:
		if why == "solved":
			prompt.show_message(Strings.t("puzzle.already")))
	structures.repaired.connect(func(key: String) -> void:
		var done := str(structures.repairs[key].marker.get("done", ""))
		if Strings.has(done):
			prompt.show_message(Strings.t(done)))
	homecoming.came_back.connect(func(text: String) -> void: prompt.show_message(text))
	structures.lamp_changed.connect(func(key: String, lit: bool, live: bool) -> void:
		if lit and live and structures.lamps[key].has("small"):
			var dark := structures.lamps_dark(key.get_base_dir() + "/")
			prompt.show_message(Strings.t("catacombs.lamp", {"left": dark}) if dark > 0 else Strings.t("catacombs.all_lit"))
		elif lit and live:
			prompt.show_message(Strings.t("lighthouse.lit")))
	# Break time (S3-15): optional, set by a parent in the main menu. Off: this does nothing.
	# S5-18: the host's settings hold for everyone in its world.
	var break_screen := BreakScreen.new()
	break_screen.name = "BreakScreen"
	var break_time := BreakTime.load_saved(GameSettings.local_player_id())
	break_screen.remote = parent_sync
	break_screen.setup(break_time, reward_sync, func() -> void:
		if saver != null:
			saver.save_now())
	break_screen.showing_changed.connect(func(on: bool) -> void: p.held_still = on)
	break_screen.reward_arrived.connect(func(item: String, count: int) -> void:
		if item.begins_with(Accessories.PRIZE_PREFIX):
			prompt.show_message(Strings.t("ui.break.reward_wear", {"item": Accessories.name_of(item.trim_prefix(Accessories.PRIZE_PREFIX))}))
			return
		if item.begins_with(JeepPaints.PRIZE_PREFIX):
			prompt.show_message(Strings.t("ui.break.reward_paint", {"item": JeepPaints.name_of(item.trim_prefix(JeepPaints.PRIZE_PREFIX))}))
			return
		prompt.show_message(Strings.t("ui.break.reward", {"count": count, "item": building.registry.display_name(item)})))
	break_screen.reward_problem.connect(prompt.show_message)
	add_child(break_screen)
	p.held_still = break_screen.is_showing()
	parent_sync.attach(break_time, reward_sync, 1 if edit_sync.is_host else 0)
	if edit_sync.is_host:
		var parents := ParentWindow.new()
		parents.name = "ParentWindow"
		parents.setup(break_time, parent_sync)
		parents.closed.connect(func() -> void:
			if break_screen.is_showing():
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
		add_child(parents)
		var save_panel := get_node_or_null("SavePanel") as SavePanel
		if save_panel != null:
			save_panel.parent_pressed.connect(parents.set_open.bind(true))


## /jeep says where the nearest one is; on the host in debug builds, `/jeep here` brings one (each time the next)
## and `/jeep mend` mends the nearest.
func _debug_jeep(args: PackedStringArray) -> String:
	var jeep := jeeps.nearest(local_player.global_position if local_player != null else Vector3.ZERO)
	if args.size() > 0 and jeep.is_host and OS.is_debug_build() and local_player != null:
		if args[0] == "here":
			var empty := jeeps.jeeps.filter(func(j: JeepSync) -> bool: return j.seats == [0, 0])
			if empty.is_empty():
				return Strings.t("jeep.full")
			empty.sort_custom(func(a: JeepSync, b: JeepSync) -> bool:  # the furthest away
				return a.motion.pos.distance_squared_to(local_player.global_position) > b.motion.pos.distance_squared_to(local_player.global_position))
			jeep = empty[0]
			jeep.motion.place(local_player.global_position - local_player.global_basis.z * 4.0 + Vector3(0, 1, 0), local_player.rotation.y)
		elif args[0] == "mend":
			jeep.parts = jeep.rules.parts.duplicate()
			jeep.found = true
			jeep._state_changed()
	var at: Vector3 = jeep.shown.pos
	return Strings.t("debug.jeep", {"x": floori(at.x), "y": floori(at.y), "z": floori(at.z), "missing": jeep.list_items(jeep.rules.missing(jeep.parts))})


## "m:ss" for `seconds` (rounded up).
static func clock_text(seconds: float) -> String:
	var s := maxi(ceili(seconds), 0)
	return "%d:%02d" % [s / 60, s % 60]


## A dim veil and a line of text while this player is in bed: {layer: CanvasLayer, text: Label}.
func _make_sleep_view() -> Dictionary:
	var layer := CanvasLayer.new()
	layer.name = "SleepView"
	layer.layer = 4
	layer.visible = false
	var veil := ColorRect.new()
	veil.color = Color(0.02, 0.03, 0.08, SLEEP_VEIL)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
	layer.add_child(label)
	add_child(layer)
	return {"layer": layer, "text": label, "veil": veil}


## S5-20: frames a second while nobody plays on this PC.
const KEEPING_FPS := 30
## HOST. Blocks loaded around each guest.
const GUEST_VIEW := 64


## How dark the sleep veil is while lying awake, and at the end of the rest before morning.
const SLEEP_VEIL := 0.3
const SLEEP_VEIL_DARK := 0.94


## Darkens the veil over `rest` seconds (everyone is in bed), or back to SLEEP_VEIL (0).
func _fade_veil(veil: ColorRect, rest: float) -> void:
	var t := create_tween()
	if rest > 0.0:
		t.tween_property(veil, "color:a", SLEEP_VEIL_DARK, rest)
	else:
		t.tween_property(veil, "color:a", SLEEP_VEIL, 0.4)


## The updraft timer at the top of the screen (hidden until a flight starts).
func _make_flight_label() -> Label:
	var layer := CanvasLayer.new()
	layer.name = "FlightTimer"
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.position.y = 18
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("outline_size", 4)
	label.visible = false
	layer.add_child(label)
	add_child(layer)
	return label


## Client: a message in the middle of the screen until the host answers.
func _show_connecting(address: String, port: int) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Connecting"
	var label := Label.new()
	label.text = Strings.t("ui.connecting", {"address": address, "port": port})
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.add_theme_font_size_override("font_size", 24)
	layer.add_child(label)
	add_child(layer)


## `/dropnext [peer_id]` (host, debug builds): the next edit is not sent to that client (default:
## the first one), which then detects the gap and resyncs.
func _debug_drop_next(args: PackedStringArray) -> String:
	if not edit_sync.is_host:
		return Strings.t("debug.host_only")
	var clients := edit_sync.clients()
	if clients.is_empty():
		return Strings.t("debug.no_clients")
	var id: int = clients[0]
	if args.size() > 0:
		if not args[0].is_valid_int() or not clients.has(args[0].to_int()):
			return Strings.t("debug.no_such_client", {"peer": args[0], "clients": ", ".join(clients.map(str))})
		id = args[0].to_int()
	edit_sync.drop_next(id)
	return Strings.t("debug.dropnext", {"peer": id})


## /time shows the time of day; /time HOUR (host only, 0-24, e.g. 18.5) sets it for everyone.
## S6-11: playing on as yourself from another computer.
func _setup_characters(save: Dictionary) -> void:
	characters.setup(1 if edit_sync.is_host else 0, save.envelope.get("characters") if not save.is_empty() else null)
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null:
		return
	if edit_sync.is_host:
		characters.players = func() -> Dictionary: return mm.players
		characters.own_id = mm.player_id
		characters.remembered = func() -> Dictionary:
			var out := christmas.people.duplicate()
			for t: Dictionary in villages.towns.values():
				out.merge(t.helpers, true)
			for p: PetSync.Pet in pet_sync.pets.values():
				if p.owner_id != "" and p.owner_name != "":
					out[p.owner_id] = p.owner_name
			return out
		mm.peer_joined.connect(func(_id: int, _n: String) -> void: characters.note_players())
		characters.note_players()
		characters.renounced.connect(func(id: String) -> void:
			if parent_sync.rules != null:
				parent_sync.rules.forget_person(id))
	else:
		characters.switched.connect(func(p_name: String) -> void:  # (deferred: this comes from the connection itself)
			mm.join.call_deferred(mm.join_address, mm.join_port, p_name))
	var switch := CharacterSwitch.new()
	switch.name = "CharacterSwitch"
	switch.setup(characters)
	switch.busy = func() -> bool: return travel != null and not travel.asking.is_empty()
	add_child(switch)


## S6-10: the season has begun or ended (or is known now): the snow, and what can be made.
func _on_christmas(on: bool) -> void:
	craft_sync.crafter.season = Christmas.NAME if on else ""
	if snow != null:
		snow.on = on
	if weather != null:
		weather.christmas = on
	if weather_events != null:
		weather_events.christmas = on
	if music != null:
		music.christmas = on


## S6-10. Host: /christmas on makes it Christmas now, /christmas auto goes by the calendar again.
func _debug_christmas(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		christmas.forced = args[0] == "on"
		christmas.tick()
	return Strings.t("debug.christmas", {"on": christmas.on})


## S7-10: the Lantern Walk; `saved`: from LanternSync.to_save(), or null.
func _setup_lantern(saved: Variant) -> void:
	lantern.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	lantern.awake = func() -> Dictionary: return villages.awake
	lantern.season = sleigh.season
	lantern.bodies = _player_bodies
	lantern.hour = func() -> float: return day_night.clock.hour
	lantern.name_for = func(peer: int) -> String: return str(compass.roster[peer].name) if compass != null and compass.roster.has(peer) else pet_sync._player_name(peer)
	lantern.id_for = booklet._id_of
	lantern.setup(building, 1 if edit_sync.is_host else 0, saved)
	var view := LanternView.new()
	view.name = "LanternView"
	view.setup(lantern, func() -> float: return DarkMist.night_amount(day_night.clock.hour))
	add_child(view)


## S7-10: /lantern says how the Lantern Walk stands. Host: /lantern done joins three villages at once.
func _debug_lantern(args: PackedStringArray) -> String:
	if args.size() > 0 and args[0] == "done":
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		for id: String in villages.awake.keys() + ["one", "two", "three"]:
			if lantern.joined.size() < LanternWalk.villages() and not lantern.joined.has(id):
				lantern.joined.append(id)
		lantern._tell_all()
	return Strings.t("debug.lantern", {"n": lantern.joined.size(), "who": lantern.carrier, "light": roundi(lantern.light * 100.0)})


## S7-0: /sleigh says where it is. Host: /sleigh new makes another one come down here.
func _debug_sleigh(args: PackedStringArray) -> String:
	if args.size() > 0 and args[0] == "new":
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		sleigh._clear()
		sleigh.tick(0.0)
	return Strings.t("debug.sleigh", {"at": Vector3i(sleigh.pos) if sleigh.here else "-"})


## S5-10: /weather tells you today's weather and the next rain. Host: /weather rain, fog, clear or auto.
func _debug_weather(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		if not args[0] in [Weather.RAIN, Weather.STORM, Weather.FOG, Weather.CLEAR, "auto"]:
			return Strings.t("debug.weather_usage")
		day_night.set_weather("" if args[0] == "auto" else args[0])
	var clock := day_night.clock
	var next := Weather.next(world_seed, Weather.RAIN, clock.day, clock.hour)
	return Strings.t("debug.weather", {"rain": roundi(day_night.weather_amount(Weather.RAIN) * 100.0), "fog": roundi(day_night.weather_amount(Weather.FOG) * 100.0),
		"days": int(next.get("day", clock.day)) - clock.day, "time": DayNight.format_hour(float(next.get("from", 0.0)))})


func _debug_time(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		if not args[0].is_valid_float():
			return Strings.t("debug.time_usage")
		day_night.set_hour(args[0].to_float())
	return Strings.t("debug.time", {"time": DayNight.format_hour(day_night.clock.hour)})


## /pet tells you how the cat is. Host, debug builds: /pet hurt (a bad fall), /pet lose (it wanders
## off), /pet home (a lost cat comes home now).
func _debug_pet(args: PackedStringArray) -> String:
	var cat := pet_sync.cat
	if cat == null or local_player == null:
		return Strings.t("debug.no_player")
	if args.size() > 0 and OS.is_debug_build():
		var brain := pet_sync.brain
		if brain == null:
			return Strings.t("debug.host_only")
		match args[0]:
			"hurt":
				brain.machine.apply_damage(brain.machine.max_health)
			"lose":
				brain.machine.mark_lost()
			"home":
				if brain.machine.state == PetStateMachine.State.LOST:
					brain.machine.tick(brain.machine.spirit_return_seconds)
			_:
				return Strings.t("debug.pet_usage")
	return Strings.t("debug.pet", {"name": pet_sync.pet_name, "state": pet_sync.state,
		"distance": roundi(cat.global_position.distance_to(local_player.global_position))})

## /pets: how many pets the world has and how many are near you. Host, debug builds: /pets spawn [N]
## [species] puts N (default 10, at most 20) new pets in a ring around you (they follow the host).
func _debug_pets(args: PackedStringArray) -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	var me := local_player.global_position
	if args.size() > 0 and args[0] == "spawn" and OS.is_debug_build():
		if not edit_sync.is_host:
			return Strings.t("debug.host_only")
		var n := clampi(args[1].to_int() if args.size() > 1 else 10, 1, 20)
		var sp := args[2] if args.size() > 2 else PetSync.DEFAULT_SPECIES
		var made := 0
		for i in n:
			var a := TAU * i / n
			if pet_sync.spawn_pet(sp, me + Vector3(cos(a) * 4.0, 1.0, sin(a) * 4.0), "%s %d" % [Strings.t(PetSync.species_for(sp).name_key), pet_sync.pets.size()]) != null:
				made += 1
		return Strings.t("debug.pets_spawned", {"count": made, "total": pet_sync.pets.size()})
	return pet_sync.roster_text()


## /spawnpet <species> [count] (debug builds, host): new pets of that kind around you, nobody's yet.
func _debug_spawnpet(args: PackedStringArray) -> String:
	if not edit_sync.is_host:
		return Strings.t("debug.host_only")
	var kinds: Array = PetSpecies.load_all().keys()
	kinds.sort()
	if args.is_empty() or not args[0] in kinds:
		return Strings.t("debug.spawnpet_usage", {"species": ", ".join(kinds)})
	return _debug_pets(PackedStringArray(["spawn", args[1] if args.size() > 1 else "1", args[0]]))


## /tamepet [name] (debug builds, host): the nearest wild creature (within 12 blocks) becomes yours.
func _debug_tamepet(args: PackedStringArray) -> String:
	if not edit_sync.is_host:
		return Strings.t("debug.host_only")
	if local_player == null:
		return Strings.t("debug.no_player")
	var r := pet_sync.tame_nearest(BuildingController.LOCAL_PLAYER_ID, local_player.global_position)
	if r.result == "none":
		return Strings.t("debug.tamepet_none")
	var p: PetSync.Pet = r.pet
	if r.result != "claimed":
		return Strings.t("pet.full", {"name": p.pet_name})
	if args.size() > 0:
		pet_sync.handle_command(BuildingController.LOCAL_PLAYER_ID, p.id, "rename", " ".join(args))
	return Strings.t("debug.tamepet", {"name": p.pet_name, "species": Strings.t(p.species.name_key), "id": p.id})


## /wild: how many wild creatures are about, and where the nearest one is.
func _debug_wild() -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	var me := local_player.global_position
	var best: PetSync.Pet = null
	var count := 0
	for p: PetSync.Pet in pet_sync.pets.values():
		if p.wild:
			count += 1
			if best == null or p.body.global_position.distance_to(me) < best.body.global_position.distance_to(me):
				best = p
	if best == null:
		return Strings.t("debug.wild_none")
	var spots := WildSpawner.spots_near(world_seed, me, PetSync.WILD_NEAR, WildSpawner.by_biome(PetSpecies.load_all())).size()
	var to := best.body.global_position - me
	return Strings.t("debug.wild", {"count": count, "spots": spots, "species": Strings.t(best.species.name_key),
		"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(compass_key(to))})


## HOST. Where NPC lines come from: the AI when config/secrets.cfg (or GEMINI_API_KEY) has a key,
## always falling back to each NPC's scripted lines. Every call goes through DialogueService.
func make_dialogue() -> DialogueService:
	_ai_transport = GeminiHttpTransport.new(self)  # (kept: a Callable alone does not keep it alive)
	var ai := GeminiProvider.from_config_file(SECRETS_PATH, Callable(_ai_transport, "send"))
	var service := DialogueService.new(ai if not ai.api_key.is_empty() else null)
	service.session_attempt_limit = AI_LINES_PER_SESSION
	print("World: NPC lines from %s" % ("the AI (scripted lines as fallback)" if service.primary != null else "scripted lines (no AI key)"))
	return service


## /npc says where each NPC is from you and where the last line came from (host: ai or scripted).
func _debug_npc() -> String:
	if local_player == null or npc_sync.residents.is_empty():
		return Strings.t("debug.no_player")
	var out: Array[String] = []
	for key: String in npc_sync.residents:
		var to: Vector3 = npc_sync.where(key).pos - local_player.global_position
		out.append(Strings.t("debug.npc", {"name": npc_sync.display_name(key), "distance": roundi(Vector2(to.x, to.z).length()),
			"direction": Strings.t(compass_key(to)), "source": npc_sync.last_source if npc_sync.last_source != "" else "-",
			"reason": npc_sync.last_fallback_reason}))
	return "\n".join(out)

## /music [next | off | 0-100]: what is playing; another piece now; how loud (S5-22).
func _debug_music(args: PackedStringArray) -> String:
	var a := args[0] if not args.is_empty() else ""
	if a == "next":
		music.next()
	elif a == "off" or a.is_valid_int():
		music.set_volume(0.0 if a == "off" else a.to_int() / 100.0)
	elif a != "":
		return "usage: /music [next | off | 0-100]"
	return "music %d%%, %s" % [roundi(music.volume * 100.0), music.playing if music.playing != "" else "quiet for %d s" % maxi(0, ceili(music.quiet))]


## /village [meadow|highlands|coast|ruinwood] [go]: the nearest village (of that kind); go (debug builds) puts
## you on its square.
func _debug_village(args: PackedStringArray) -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	var me := local_player.global_position
	var here := Vector2(me.x, me.z)
	var best := {}
	for v: Dictionary in Villages.near(world_seed, here, 3000.0):
		if (args.is_empty() or args[0] == "go" or args[0] == v.biome) and (best.is_empty() or here.distance_to(v.center) < here.distance_to(best.center)):
			best = v
	if best.is_empty():
		return Strings.t("debug.village.none")
	if args.has("go") and OS.is_debug_build():
		local_player.global_position = Vector3(best.center.x + 0.5, float(best.floor) + 2.0, best.center.y + 5.5)
		local_player.velocity = Vector3.ZERO
	return Strings.t("debug.village", {"name": VillagePeople.village_name(world_seed, best.center, best.biome), "x": best.center.x, "z": best.center.y,
		"distance": roundi(here.distance_to(best.center)), "direction": Strings.t(compass_key(Vector3(best.center.x - me.x, 0, best.center.y - me.z)))})


## /tower says where the watchtower is from you. /tower go (debug builds) puts you on its turret roof.
## `/bloom` (host, debug builds): every memory stone blooms as if its words were remembered.
func _debug_bloom() -> String:
	if not edit_sync.is_host:
		return Strings.t("debug.host_only")
	var count := 0
	for key: String in memory.spots:
		count += memory.bloom(key)
	return Strings.t("debug.bloom", {"count": count})


## `/landmarks`: where each S4-11 landmark is from you. `/landmarks go <id>` (debug builds) takes you there
## (ids: library, bridge_ruin, shrine).
func _debug_landmarks(args: PackedStringArray) -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	var out: PackedStringArray = []
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if not p.id in [StructurePlacer.LIBRARY, StructurePlacer.BRIDGE_RUIN, StructurePlacer.SHRINE, StructurePlacer.LIGHTHOUSE]:
			continue
		var name_text := Strings.t(p.structure.name_key)
		if args.size() == 2 and args[0] == "go" and args[1] == p.id and OS.is_debug_build():
			var top := p.origin.y + p.structure.size.y
			local_player.global_position = p.center() + Vector3(0, top - p.origin.y + 1, 0)
			local_player.velocity = Vector3.ZERO
			return Strings.t("debug.landmarks.go", {"name": name_text})
		var to := p.center() - local_player.global_position
		out.append(Strings.t("debug.landmarks.line", {"id": p.id, "name": name_text, "x": roundi(p.center().x), "z": roundi(p.center().z),
			"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(compass_key(to))}))
	if not args.is_empty() and args[0] == "go":
		return Strings.t("debug.landmarks.usage")
	return "\n".join(out) if not out.is_empty() else Strings.t("debug.landmarks.none")


## `/rebuild` (host, debug builds): places the missing blocks of every ruin (the old stone bridge), as
## players would, so the celebration and the note can be seen.
func _debug_rebuild() -> String:
	if not edit_sync.is_host:
		return Strings.t("debug.host_only")
	var count := 0
	for key: String in structures.rebuilds:
		for cell: Vector3i in structures.rebuilds[key].cells:
			if not BuildingController.is_solid(building.block_at(cell)) and building.world_edit(cell, BlockLibrary.STONE_BRICKS).ok:
				count += 1
	return Strings.t("debug.rebuild", {"count": count})

## `/stones on|off`: shows or hides memory stones for this player (saved in GameSettings).
func _debug_stones(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] in ["on", "off"]:
		var on := args[0] == "on"
		GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, on)
		memory.set_stones_visible(on)
	elif not args.is_empty():
		return Strings.t("debug.stones.usage")
	return Strings.t("debug.stones", {"state": Strings.t("debug.stones.shown" if memory.stones_visible else "debug.stones.hidden")})


func _debug_tower(args: PackedStringArray) -> String:
	var places := StructurePlacer.placements(world_seed)
	if places.is_empty() or local_player == null:
		return Strings.t("debug.no_player")
	var p: StructurePlacer.Placement = places[0]
	var name_text := Strings.t(p.structure.name_key)
	if args.size() > 0 and args[0] == "go" and OS.is_debug_build():
		local_player.global_position = Vector3(p.origin) + Vector3(4.5, p.structure.size.y - 0.5, 4.5)
		local_player.velocity = Vector3.ZERO
		return Strings.t("debug.tower_go", {"name": name_text})
	var to := p.center() - local_player.global_position
	return Strings.t("debug.tower", {"name": name_text, "x": p.origin.x, "z": p.origin.z, "y": p.origin.y,
		"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(compass_key(to))})


## /grove: where the Ancient Grove nearest the spawn is. /grove go (debug builds) takes you into it.
func _debug_grove(args: PackedStringArray) -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	if TerrainGenerator.version < 4:
		return Strings.t("debug.grove_none")
	var c := TerrainGenerator.first_grove_center(world_seed)
	var x := roundi(c.x)
	var z := roundi(c.y)
	if args.size() > 0 and args[0] == "go" and OS.is_debug_build():
		local_player.global_position = Vector3(x + 0.5, TerrainGenerator.height_at(world_seed, x, z) + 20.0, z + 0.5)
		local_player.velocity = Vector3.ZERO
		return Strings.t("debug.grove_go")
	var to := Vector3(x, 0, z) - local_player.global_position
	return Strings.t("debug.grove", {"x": x, "z": z, "distance": roundi(Vector2(to.x, to.z).length()),
		"direction": Strings.t(compass_key(to)), "here": roundi(day_night.grove_amount * 100.0)})


## "dir.n" ... "dir.nw" for a direction (north is -Z).
static func compass_key(v: Vector3) -> String:
	return CompassMath.direction_key(v)


## `/shadow` (host, debug builds): a gloomwisp comes out of the dark 8 blocks ahead of you.
func _debug_shadow(_args: PackedStringArray) -> String:
	if not (OS.is_debug_build() and edit_sync.is_host) or local_player == null:
		return Strings.t("debug.shadow.usage")
	if health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	var ahead := -local_player.global_transform.basis.z
	ahead.y = 0
	var at := local_player.global_position + ahead.normalized() * 8.0 + Vector3(0, 1.3, 0)
	shadows.spawn(at)
	return Strings.t("debug.shadow")


## `/flow` (host): what the flowing water is doing.
func _debug_flow(_args: PackedStringArray) -> String:
	if water_flow == null:
		return Strings.t("debug.flow.host_only")
	return Strings.t("debug.flow", {"made": water_flow.made, "waiting": water_flow.queue.size(), "budget": water_flow.budget})


## `/shadows`: how many gloomwisps are about.
func _debug_shadows(_args: PackedStringArray) -> String:
	return Strings.t("debug.shadows", {"count": shadows.shown.size()})


## `/mist`: how thick the dark mist is where you stand, and how far out you are.
func _debug_mist(_args: PackedStringArray) -> String:
	if dark_mist == null or local_player == null:
		return Strings.t("debug.no_player")
	var pos := local_player.global_position + Vector3(0, 0.5, 0)
	return Strings.t("debug.mist", {"here": roundi(dark_mist.density(pos, day_night.clock.hour, mist_banks.lights, mist_banks.ranges) * 100.0),
		"bank": roundi(dark_mist.bank_at(pos.x, pos.z) * 100.0), "night": roundi(DarkMist.night_amount(day_night.clock.hour) * 100.0),
		"far": roundi(DarkMist.far_amount(pos.x, pos.z) * 100.0)})


## `/hearts`: your hearts now.
func _debug_hearts(_args: PackedStringArray) -> String:
	if health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	return Strings.t("debug.hearts", {"points": health.points, "max": Hearts.MAX})


## `/hurt N` (host, debug builds): take N half hearts, to try the daze.
func _debug_hurt(args: PackedStringArray) -> String:
	if not (OS.is_debug_build() and edit_sync.is_host) or args.size() != 1 or not args[0].is_valid_int():
		return Strings.t("debug.hurt.usage")
	if health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	return Strings.t("debug.hurt", {"points": health.hurt(health.local_peer, args[0].to_int(), "debug")})


## `/found`: the landmarks you have found. `/found all` (host, debug builds): find every one now.
func _debug_found(args: PackedStringArray) -> String:
	if compass == null:
		return Strings.t("debug.no_player")
	var total := maxi(compass.landmarks.size(), compass.found_landmarks().size())  # (v6 has no end of places)
	if args.size() > 0 and args[0] == "all" and OS.is_debug_build() and edit_sync.is_host:
		for l: Dictionary in compass.landmarks:
			var c: Vector2 = l.center
			compass.check_player(compass.local_peer, Vector3(c.x, 0, c.y))
		return Strings.t("debug.found.all", {"total": total})
	var names: Array = compass.found_landmarks().map(func(l: Dictionary) -> String: return Landmarks.name_of(world_seed, l))
	if names.is_empty():
		return Strings.t("debug.found.none", {"total": total})
	return Strings.t("debug.found", {"count": names.size(), "total": total, "names": ", ".join(names)})


## /grow (host, debug builds): every planted sapling grows into a tree now.
func _debug_grow() -> String:
	if grower == null:
		return Strings.t("debug.host_only")
	var count := grower.grow_all() + plants.grow_all()
	return Strings.t("debug.grow", {"count": count, "waiting": grower.waiting.size()})


## /drop [blocks]: lifts your player up (default 20 blocks) to try a soft landing. Every player
## should see the dust where you land.
func _debug_drop(args: PackedStringArray) -> String:
	if local_player == null:
		return Strings.t("debug.no_player")
	var blocks := 20
	if args.size() > 0 and args[0].is_valid_int():
		blocks = clampi(args[0].to_int(), 1, 100)
	local_player.global_position += Vector3.UP * blocks
	local_player.velocity = Vector3.ZERO
	return Strings.t("debug.drop", {"blocks": blocks})


## A new inventory holding data/starter_kit.json. Every player (host and guests) starts with one.
func _starter_inventory() -> Inventory:
	var inv := Inventory.new(registry)
	var data: Variant = JsonUtil.read_file(STARTER_KIT_PATH)
	if data is Dictionary and data.get("items") is Dictionary:
		for item in data["items"]:
			inv.add(str(item), JsonUtil.int_or(data["items"][item], 0))
	return inv
