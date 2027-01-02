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
const TOOL_HINTS := {"air": "ui.tool.hint_air", "light": "ui.tool.hint_light", "updraft": "ui.tool.hint_updraft", "bell": "ui.tool.hint_bell"}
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
var waystones: WaystoneSync
var wind_towers: WindTowers
var sea_things: SeaThings
var beacon_lamps: BeaconLamps
var light_works: LightWorks
var sails: SailSync
## Host only: grows planted saplings into trees.
var grower: SaplingGrower
## Host only: spreads grass, grows vines down and ripens berries (S5-6).
var plants: PlantGrower
## HOST. S8-13: the flowers of the sky islands.
var cloudbells: Cloudbells
var tree_faller: TreeFaller
## Notes and chests in structures (the watchtower).
var structures: StructureSync
## The world's cat (host-owned).
var pet_sync: PetSync
var pet_care: PetCareSync
var jeeps: JeepFleet
## S20-3: the old airfield; what of it is seen and done here; S20-4: its planes.
var airfield: AirfieldSync
var airfield_view: AirfieldView
## S20-5: the Sky Baron.
var baron: BaronSync
var baron_view: BaronView
var planes: PlaneFleet
var boats: BoatSync
var sleds: SledSync
var subs: SubSync
## S27-2: the sand skiffs.
var skiffs: SkiffSync
var fins: FinSync
var ride_sync: RideSync
## NPCs who live at structures, and talking to them.
var npc_sync: NpcSync
var _voxels: VoxelTool
var homecoming: Homecoming
## S15-1: old cities that come alive again.
var towns: TownSync
var villages: VillageSync
## S8-1: swapping things with village people.
var trades: TradeSync
var christmas: ChristmasSync
var sleigh: SleighSync
var sleigh_ride: SleighRide
var fishing: FishingSync
var sled_runs: SledRuns
var snowballs: SnowSync
var hand_view: HandView
## S7-10: carrying the villages' light from one to the next, at Christmas.
var lantern: LanternSync
## S13-1: the story's last scene, to try out.
var heart: HeartSync
## S17-1: the story's end: the way to that scene through the iron door, and the morning after.
var ending: EndingSync
var heart_view: HeartView
var raids: RaidSync
var raid_view: RaidView
## S14-1: the Bell Thief in the villages at night.
var thief: ThiefSync
var thief_view: ThiefView
## S14-2: the Mist Captain before the lighthouses at night.
var ship: ShipSync
var ship_view: ShipView
## S14-3: the Hollow King under the old cities.
var king: KingSync
var lightspire: LightspireSync
var lightspire_view: LightspireView
## S23-2: the Storm Isles.
var storm_winds: StormWinds
var storm_view: StormView
## S24-1: Bellhaven: the diving bell, and how it all looks (not there when headless).
var diving_bell: DivingBell
var deep_view: DeepView
var storm: StormSync
var tides: TideSync
var frost: FrostSync
var sand: SandSync
var sand_view: SandView
## S27-2: what there is to do there.
var dunes: DuneSync
var dune_view: DuneView
var frost_view: FrostView
## S27-3: Madam Gilt and her digging machine.
var gilt: GiltSync
var glede: GledeSync  # S28-4
var great_lamps: GreatLamps
var gilt_view: GiltView
var glede_view: GledeView
var spring: SpringSync
var spring_view: SpringView
## S28-1: the world under the world.
var under_view: UnderView
var deep_ground := DeepGround.new()  # S28-2
var way_back: WayBack
var deep_doors := DeepDoors.new()  # S28-3
var rime: RimeSync
var rime_view: RimeView
var salvor: SalvorSync
var salvor_view: SalvorView
var deep_places: DeepPlacesView
var storm_towers: StormTowersView
var wright: WrightSync
var _was_freed := false
var _was_calm := false
var kites_view: StormKitesView
var king_view: KingView
## The commands of the debug console.
var debug: WorldDebug
var tapes: TapeSync
## S10-1: The Last Small Light: the letter, the silent valley and its lamps; and how the silence looks and sounds.
var story: StorySync
var silence: SilenceView
var breeze: BreezeView
var breath: BreathWatch
var cold := ColdWatch.new()  # S25-1
var hoarfell_view: HoarfellView
var _hook_hints := 4
var _ride_hints := 3
var _was_warm := false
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
## S20-2: the map: what has been seen of the land (shared, saved), and its window.
var map_sync: MapSync
## S4-15: hearts (host decides), and the hearts on screen.
var health: HealthSync
var food: FoodSync
var meal_bar: MealBar
var hunger: HungerSync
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
var far_land: FarLand
var mist_watch: MistWatch
var shadows: ShadowSync
var shadow_view: ShadowView
var combat: CombatSync
var combat_view: CombatView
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
		return b == null or b.sleeping or (jeeps != null and (jeeps.is_riding(peer) or jeeps.is_afloat(peer)))
	add_child(chairs)
	fishing = FishingSync.new()  # S8-9
	fishing.name = "FishingSync"  # same path on every peer: its RPCs depend on it
	fishing.bodies = _player_bodies
	add_child(fishing)
	snowballs = SnowSync.new()  # S18-2
	snowballs.name = "SnowSync"  # same path on every peer: its RPCs depend on it
	snowballs.bodies = _player_bodies
	snowballs.snow_lies = _snow_lies
	add_child(snowballs)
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
	waystones = WaystoneSync.new()
	waystones.name = "WaystoneSync"  # same path on every peer: its RPCs depend on it
	waystones.player_for = edit_sync.player_for
	waystones.allow = storage.allow
	waystones.id_for = MultiplayerManager.id_of
	add_child(waystones)
	wind_towers = WindTowers.new()
	wind_towers.name = "WindTowers"  # same path on every peer: its RPCs depend on it
	wind_towers.player_for = edit_sync.player_for
	wind_towers.allow = storage.allow
	add_child(wind_towers)
	sea_things = SeaThings.new()
	sea_things.name = "SeaThings"  # same path on every peer: its RPCs depend on it
	sea_things.player_for = edit_sync.player_for
	sea_things.allow = storage.allow
	add_child(sea_things)
	sails = SailSync.new()
	sails.name = "SailSync"  # same path on every peer: its RPCs depend on it
	sails.player_for = edit_sync.player_for
	sails.allow = storage.allow
	add_child(sails)
	light_works = LightWorks.new()
	light_works.name = "LightWorks"
	add_child(light_works)
	map_sync = MapSync.new()
	map_sync.name = "MapSync"  # same path on every peer: its RPCs depend on it
	map_sync.id_for = MultiplayerManager.id_of
	map_sync.allow = storage.allow
	map_sync.bodies = _player_bodies
	add_child(map_sync)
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
	pet_sync.people = npc_sync.positions  # S15-7: nobody stands in anybody
	npc_sync.stands_at = _room_to_stand
	homecoming = Homecoming.new()
	homecoming.in_background = true
	homecoming.name = "Homecoming"
	add_child(homecoming)
	towns = TownSync.new()
	towns.in_background = true
	towns.name = "TownSync"  # same path on every peer: its RPCs depend on it
	add_child(towns)
	villages = VillageSync.new()
	villages.name = "VillageSync"  # same path on every peer: its RPCs depend on it
	villages.player_for = edit_sync.player_for
	villages.allow = storage.allow
	villages.signs = signs
	villages.in_the_way = _in_the_way
	add_child(villages)
	trades = TradeSync.new()
	trades.name = "TradeSync"  # same path on every peer: its RPCs depend on it
	trades.player_for = edit_sync.player_for
	trades.allow = storage.allow
	add_child(trades)
	christmas = ChristmasSync.new()
	christmas.name = "ChristmasSync"  # same path on every peer: its RPCs depend on it
	christmas.player_for = edit_sync.player_for
	christmas.allow = storage.allow
	add_child(christmas)
	sleigh = SleighSync.new()
	sleigh.name = "SleighSync"  # same path on every peer: its RPCs depend on it
	sleigh.allow = storage.allow
	add_child(sleigh)
	sleigh_ride = SleighRide.new()
	sleigh_ride.name = "SleighRide"  # same path on every peer: its RPCs depend on it
	add_child(sleigh_ride)
	raids = RaidSync.new()
	raids.name = "RaidSync"  # same path on every peer: its RPCs depend on it
	add_child(raids)
	thief = ThiefSync.new()
	thief.name = "ThiefSync"  # same path on every peer: its RPCs depend on it
	add_child(thief)
	ship = ShipSync.new()
	ship.name = "ShipSync"  # same path on every peer: its RPCs depend on it
	add_child(ship)
	lightspire = LightspireSync.new()
	lightspire.name = "LightspireSync"  # same path on every peer: its RPCs depend on it
	add_child(lightspire)
	combat = CombatSync.new()
	combat.name = "CombatSync"  # same path on every peer: its RPCs depend on it
	add_child(combat)
	storm = StormSync.new()
	storm.name = "StormSync"  # same path on every peer: its RPCs depend on it
	add_child(storm)
	tides = TideSync.new()
	tides.name = "TideSync"  # same path on every peer: its RPCs depend on it
	add_child(tides)
	frost = FrostSync.new()
	frost.name = "FrostSync"  # same path on every peer: its RPCs depend on it
	add_child(frost)
	sand = SandSync.new()
	sand.name = "SandSync"  # same path on every peer: its RPCs depend on it
	add_child(sand)
	dunes = DuneSync.new()
	dunes.name = "DuneSync"  # same path on every peer: its RPCs depend on it
	add_child(dunes)
	great_lamps = GreatLamps.new()
	great_lamps.name = "GreatLamps"  # same path on every peer: its RPCs depend on it
	add_child(great_lamps)
	glede = GledeSync.new()
	glede.name = "GledeSync"
	add_child(glede)
	gilt = GiltSync.new()
	gilt.name = "GiltSync"  # same path on every peer: its RPCs depend on it
	add_child(gilt)
	spring = SpringSync.new()
	spring.name = "SpringSync"  # same path on every peer: its RPCs depend on it
	add_child(spring)
	rime = RimeSync.new()
	rime.name = "RimeSync"  # same path on every peer: its RPCs depend on it
	add_child(rime)
	salvor = SalvorSync.new()
	salvor.name = "SalvorSync"  # same path on every peer: its RPCs depend on it
	add_child(salvor)
	wright = WrightSync.new()
	wright.name = "WrightSync"  # same path on every peer: its RPCs depend on it
	add_child(wright)
	king = KingSync.new()
	king.name = "KingSync"  # same path on every peer: its RPCs depend on it
	add_child(king)
	heart = HeartSync.new()
	heart.name = "HeartSync"  # same path on every peer: its RPCs depend on it
	add_child(heart)
	ending = EndingSync.new()
	ending.in_background = true
	ending.name = "EndingSync"  # same path on every peer: its RPCs depend on it
	add_child(ending)
	lantern = LanternSync.new()
	lantern.name = "LanternSync"  # same path on every peer: its RPCs depend on it
	lantern.allow = storage.allow
	add_child(lantern)
	tapes = TapeSync.new()
	tapes.name = "TapeSync"  # same path on every peer: its RPCs depend on it
	tapes.player_for = edit_sync.player_for
	tapes.allow = storage.allow
	add_child(tapes)
	story = StorySync.new()
	story.name = "StorySync"  # same path on every peer: its RPCs depend on it
	story.in_background = true
	story.bodies = _player_bodies
	add_child(story)
	airfield = AirfieldSync.new()
	airfield.name = "AirfieldSync"  # same path on every peer: its RPCs depend on it
	airfield.in_background = true
	airfield.bodies = _player_bodies
	add_child(airfield)
	baron = BaronSync.new()
	baron.name = "BaronSync"  # same path on every peer: its RPCs depend on it
	add_child(baron)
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
	sleep.occupied = npc_sync.sleeps_at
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
		raids.keepsake_given.connect(accessory_sync.tell)
		king.keepsake_given.connect(accessory_sync.tell)
		baron.keepsake_given.connect(accessory_sync.tell)
		combat.keepsake_given.connect(accessory_sync.tell)
		wright.keepsake_given.connect(accessory_sync.tell)
		salvor.keepsake_given.connect(accessory_sync.tell)
		rime.keepsake_given.connect(accessory_sync.tell)
		gilt.keepsake_given.connect(accessory_sync.tell)
		glede.keepsake_given.connect(accessory_sync.tell)
		memory.accessories = mm.accessories
		memory.paints_given.connect(accessory_sync.tell)
		accessory_sync.attach(mm.accessories, 1 if edit_sync.is_host else 0)
	# S5-11: a light block in a lighthouse's lamp lights it; chests sealed by a light puzzle.
	structures.light_data = BlockLightData.load_file(registry)
	structures.hour = func() -> float: return day_night.clock.hour if day_night != null else 12.0
	structures.unlocked = puzzles.is_solved
	structures.singing = puzzles.add_song
	structures.setup(world_seed, building, 1 if edit_sync.is_host else 0)
	storage.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("storage") if not save.is_empty() else null)
	chairs.setup(building, 1 if edit_sync.is_host else 0)
	giving.setup(building, 1 if edit_sync.is_host else 0)
	fishing.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	fishing.hour = func() -> float: return day_night.clock.hour
	fishing.raining = func() -> bool: return day_night.weather_amount(Weather.RAIN) > 0.3
	fishing.setup(building, 1 if edit_sync.is_host else 0)
	var fishing_view := FishingView.new()
	fishing_view.name = "FishingView"
	fishing_view.bodies = _player_bodies
	fishing_view.hand = func() -> HandView: return hand_view if is_instance_valid(hand_view) else null
	fishing_view.setup(fishing)
	add_child(fishing_view)
	snowballs.local_peer = fishing.local_peer
	snowballs.shadows = shadows
	snowballs.setup(building, 1 if edit_sync.is_host else 0)
	var ball_view := SnowballView.new()
	ball_view.name = "SnowballView"
	ball_view.name_of = func(peer: int) -> String: return str((MultiplayerManager.players.get(peer, {}) as Dictionary).get("name", Strings.t("give.someone")))
	ball_view.setup(snowballs)
	add_child(ball_view)
	building.hats_of = func(peer: int) -> Array:
		return MultiplayerManager.accessories.owned(MultiplayerManager.id_of(peer)) if MultiplayerManager.accessories != null else []
	signs.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("signs") if not save.is_empty() else null)
	waystones.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("waystones") if not save.is_empty() else null)
	sea_things.setup(building, 1 if edit_sync.is_host else 0)
	wind_towers.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("wind_towers") if not save.is_empty() else null)
	light_works.setup(building, 1 if edit_sync.is_host else 0)
	building.somebody_in = _somebody_in
	light_works.taken = _somebody_in
	if edit_sync.is_host:
		elements.light_used.connect(func(eye: Vector3) -> void: light_works.shine(eye))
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
		compass.load_rumors(save.envelope.get("rumors"))
	add_child(compass)
	map_sync.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	if not save.is_empty():
		if save.envelope.get("map") is Dictionary and not (save.envelope.map as Dictionary).is_empty():
			map_sync.load_saved(save.envelope.get("map"))
		else:  # (a world from before there was a map)
			var spots: Array = []
			for ids: Array in compass.found.values():
				for id: String in ids:
					var l := Landmarks.find(world_seed, compass.landmarks, id)
					if not l.is_empty():
						spots.append(l.center)
			map_sync.remember(spots)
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
	health.soft = func(peer: int) -> bool: return charms.carries(peer, CharmSync.CLOUD) or pet_sync.has_beside(peer, "nimbuck", 16.0) or rime.soft(peer) or gilt.soft(peer) or glede.soft(peer)
	add_child(food)
	hunger = HungerSync.new()  # S7-20
	hunger.name = "HungerSync"  # same path on every peer: its RPCs depend on it
	hunger.setup(health, 1 if edit_sync.is_host else 0)
	if not save.is_empty():
		hunger.load_saved(save.envelope.get("hunger"))
	hunger.player_for = func(peer: int) -> Node3D: return players.get_node_or_null(str(peer)) as Node3D
	health.fed = hunger.refill_of
	food.hunger = hunger
	add_child(hunger)
	places = PlaceSync.new()
	places.name = "PlaceSync"  # same path on every peer: its RPCs depend on it
	places.setup(1 if edit_sync.is_host else 0)
	places.player_for = func(peer: int) -> Node3D: return null if heart.is_inside(peer) else edit_sync.player_for.call(peer)  # (S13-1: nobody comes back into the hall)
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
	pet_care.dark_lamps = structures.dark_lamps
	pet_care.dark_things = func() -> Array: return shadows.wisps.values().filter(func(w: ShadowSync.Wisp) -> bool: return w.fading < 0.0).map(func(w: ShadowSync.Wisp) -> Vector3: return w.pos)
	pet_care.setup(pet_sync, building, 1 if edit_sync.is_host else 0)
	# S5-14, S5-24: the jeeps, waiting in the old cities.
	jeeps = JeepFleet.new()
	jeeps.name = "JeepFleet"  # same path on every peer: their RPCs depend on it
	jeeps.setup(building, world_seed, 1 if edit_sync.is_host else 0, save.envelope.get("jeeps") if not save.is_empty() else null)
	planes = PlaneFleet.new()
	planes.name = "PlaneFleet"  # same path on every peer: their RPCs depend on it
	planes.setup(building, world_seed, 1 if edit_sync.is_host else 0, save.envelope.get("planes") if not save.is_empty() else null)
	jeeps.others = planes
	planes.others = jeeps
	for fleet: JeepFleet in [jeeps, planes]:
		fleet.give(&"bodies", _player_bodies)
		fleet.give(&"player_for", edit_sync.player_for)
		fleet.give(&"pets", pet_sync)
		fleet.give(&"local_player", func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null)
		fleet.give(&"bystanders", npc_sync.positions)
		fleet.give(&"hour", func() -> float: return day_night.clock.hour if day_night != null else 12.0)
		fleet.give(&"has_paint", func(peer: int, id: String) -> bool:
			var game := get_node_or_null("/root/MultiplayerManager")
			return game != null and game.accessories != null and game.accessories.paints(game.id_of(peer)).has(id))
	pet_sync.rides = func(id: String) -> Variant:
		var seat: Variant = jeeps.pet_seat(id)
		if seat == null:
			seat = planes.pet_seat(id)
		if seat == null:
			seat = boats.pet_seat(id)
		if seat == null:
			seat = sleds.pet_seat(id)
		if seat == null:
			seat = skiffs.pet_seat(id)
		return seat if seat != null else subs.pet_seat(id)
	pet_sync.is_riding = func(peer: int) -> bool: return jeeps.is_riding(peer) or jeeps.is_afloat(peer) or heart.is_inside(peer)
	add_child(jeeps)
	add_child(planes)
	# S7-18: the players' rowboats.
	boats = BoatSync.new()
	boats.name = "BoatSync"  # same path on every peer: its RPCs depend on it
	boats.bodies = _player_bodies
	boats.player_for = edit_sync.player_for
	boats.pets = pet_sync
	boats.local_player = func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null
	boats.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.on_chair or jeeps.is_riding(peer) or planes.is_riding(peer) or sleds.is_riding(peer) or skiffs.is_riding(peer) or subs.is_riding(peer) or (sleigh_ride != null and sleigh_ride.is_riding(peer))
	boats.swell = func() -> float: return 1.0 + 2.0 * day_night.storm_amount if day_night != null else 1.0
	boats.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("boats") if not save.is_empty() else null)
	jeeps.boats = boats
	planes.boats = boats
	add_child(boats)
	sails.setup(building, boats, planes, 1 if edit_sync.is_host else 0)
	# S15-4: sleds.
	sleds = SledSync.new()
	sleds.name = "SledSync"  # same path on every peer: its RPCs depend on it
	sleds.bodies = _player_bodies
	sleds.player_for = edit_sync.player_for
	sleds.pets = pet_sync
	sleds.local_player = boats.local_player
	sleds.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.on_chair or jeeps.is_riding(peer) or planes.is_riding(peer) or boats.is_riding(peer) or subs.is_riding(peer) or skiffs.is_riding(peer) or (sleigh_ride != null and sleigh_ride.is_riding(peer))
	sleds.snow_lies = _snow_lies
	sleds.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("sleds") if not save.is_empty() else null)
	jeeps.sleds = sleds
	planes.sleds = sleds
	add_child(sleds)
	# S24-4: submarines.
	subs = SubSync.new()
	subs.name = "SubSync"  # same path on every peer: its RPCs depend on it
	subs.bodies = _player_bodies
	subs.player_for = edit_sync.player_for
	subs.pets = pet_sync
	subs.local_player = boats.local_player
	subs.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.on_chair or b.riding or jeeps.is_riding(peer) or planes.is_riding(peer) or boats.is_riding(peer) or sleds.is_riding(peer) or skiffs.is_riding(peer) or (sleigh_ride != null and sleigh_ride.is_riding(peer))
	subs.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("subs") if not save.is_empty() else null)
	# S27-2: sand skiffs.
	skiffs = SkiffSync.new()
	skiffs.name = "SkiffSync"  # same path on every peer: its RPCs depend on it
	skiffs.bodies = _player_bodies
	skiffs.player_for = edit_sync.player_for
	skiffs.pets = pet_sync
	skiffs.local_player = boats.local_player
	skiffs.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.on_chair or b.riding or jeeps.is_riding(peer) or planes.is_riding(peer) or boats.is_riding(peer) or sleds.is_riding(peer) or subs.is_riding(peer) or (sleigh_ride != null and sleigh_ride.is_riding(peer))
	skiffs.snow_lies = _snow_lies
	skiffs.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("skiffs") if not save.is_empty() else null)
	fins = FinSync.new()
	fins.name = "FinSync"  # same path on every peer: its RPCs depend on it
	fins.bodies = _player_bodies
	fins.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	fins.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.dazed or b.riding or pet_sync.is_riding.call(peer)
	fins.fighting = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b != null and combat.waves.get("spire") in [CombatSync.DEEP, CombatSync.SALVAGE] and Bellhaven.near(world_seed, b.global_position)
	add_child(fins)
	fins.setup(pet_sync, building.block_at, 1 if edit_sync.is_host else 0)
	ride_sync = RideSync.new()
	ride_sync.name = "RideSync"  # same path on every peer: its RPCs depend on it
	ride_sync.bodies = _player_bodies
	ride_sync.local_peer = fins.local_peer
	ride_sync.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return bool(fins.busy.call(peer)) or b.on_chair or b.hook != Vector3.ZERO or boats.is_riding(peer) or sleds.is_riding(peer) or skiffs.is_riding(peer) or subs.is_riding(peer) or planes.is_riding(peer) or (sleigh_ride != null and sleigh_ride.is_riding(peer)) \
			or pet_sync.out_of_reach.is_valid() and bool(pet_sync.out_of_reach.call(peer))
	ride_sync.fighting = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b != null and not combat.waves.is_empty() and combat.is_dark(b.global_position)
	add_child(ride_sync)
	ride_sync.setup(pet_sync, building.block_at, 1 if edit_sync.is_host else 0)
	if edit_sync.is_host:
		pet_sync.along = func(p: PetSync.Pet, seconds: float) -> bool: return ride_sync.along(p, seconds) or fins.along(p, seconds)
	jeeps.subs = subs
	planes.subs = subs
	add_child(subs)
	jeeps.skiffs = skiffs
	planes.skiffs = skiffs
	add_child(skiffs)
	sled_runs = SledRuns.new()  # S18-3
	sled_runs.name = "SledRuns"  # same path on every peer: its RPCs depend on it
	sled_runs.sleds = sleds
	sled_runs.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	sled_runs.id_for = MultiplayerManager.id_of
	sled_runs.name_for = func(peer: int) -> String: return str((MultiplayerManager.players.get(peer, {}) as Dictionary).get("name", Strings.t("give.someone")))
	sled_runs.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("sled_runs") if not save.is_empty() else null)
	add_child(sled_runs)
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
		grower.occupied = _in_the_way
		building.grow_sapling = grower.grow  # S15-6: a Sprout Charm does it at once
		plants = PlantGrower.new()
		plants.name = "PlantGrower"
		plants.tower_weather = wind_towers.weather_at
		plants.raining = func() -> bool: return day_night != null and Weather.amount(world_seed, Weather.RAIN, day_night.clock.day, day_night.clock.hour) > 0.3
		plants.players = _where_players_are
		plants.setup(building)
		add_child(plants)
		tree_faller = TreeFaller.new()  # S6-15, S7-19: a cut tree falls over
		tree_faller.name = "TreeFaller"
		tree_faller.players = _where_players_are
		tree_faller.occupied = _in_the_way
		tree_faller.setup(building, true)
		add_child(tree_faller)
	else:
		tree_faller = TreeFaller.new()  # (a guest only sees the trees fall)
		tree_faller.name = "TreeFaller"
		tree_faller.building = building
		tree_faller.set_process(false)
		add_child(tree_faller)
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
	day_night.local_weather = func() -> String: return wind_towers.weather_at((local_player as Node3D).global_position) if is_instance_valid(local_player) else ""
	day_night.highland_weight = func() -> float:
		if local_player == null:
			return 0.0
		var hp := local_player.global_position
		return TerrainGenerator.highland_weight(world_seed, floori(hp.x), floori(hp.z))
	day_night.in_halls = func() -> bool:  # S5-36, S8-2: the catacombs and the caves are dark at every hour
		var cam := get_viewport().get_camera_3d()
		if heart.here():
			return true
		if cam != null and DeepWays.gloom(world_seed, cam.global_position) > 0.5:
			return true
		return cam != null and not (Catacombs.at(world_seed, cam.global_position).is_empty() and Caves.at(world_seed, cam.global_position).is_empty() and ThroneHalls.at(world_seed, cam.global_position).is_empty())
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
	beacon_lamps = BeaconLamps.new()  # S25-5
	beacon_lamps.name = "BeaconLamps"
	add_child(beacon_lamps)
	beacon_lamps.setup(building, block_lights.chooser if block_lights != null else null, snow)
	_setup_mist()
	sleep.setup(building, day_night, 1 if edit_sync.is_host else 0)
	snowballs.npcs = npc_sync
	npc_sync.setup(world_seed, day_night, make_dialogue() if edit_sync.is_host else null, 1 if edit_sync.is_host else 0)
	villages.now = func() -> float: return day_night.clock.day + day_night.clock.hour / 24.0
	villages.places = homecoming.places
	villages.id_for = booklet._id_of
	villages.name_for = pet_sync._player_name
	if edit_sync.is_host and not save.is_empty():
		thief.load_saved(save.envelope.get("thief"))
		ship.load_saved(save.envelope.get("ship"))
		king.load_saved(save.envelope.get("king"))
		storm.receive(save.envelope.get("storm"), false)
		tides.receive(save.envelope.get("tides"), false)
		frost.receive(save.envelope.get("frost"), false)
		dunes.receive(save.envelope.get("sand"), false)
		rime.load_saved(save.envelope.get("rime"))
		gilt.load_saved(save.envelope.get("gilt"))
		glede.load_saved(save.envelope.get("glede"))
		great_lamps.load_saved(save.envelope.get("great_lamps"))
		spring.load_saved(save.envelope.get("spring"))
		salvor.load_saved(save.envelope.get("salvor"))
		cold.load_saved(save.envelope.get("cold"))
		deep_doors.load_saved(save.envelope.get("deep_doors"))
	villages.setup(world_seed, building, npc_sync, 1 if edit_sync.is_host else 0, save.envelope.get("villages") if not save.is_empty() else null)
	trades.towns = towns
	trades.setup(world_seed, building, villages, 1 if edit_sync.is_host else 0, save.envelope.get("trades") if not save.is_empty() else null)
	if edit_sync.is_host:
		cloudbells = Cloudbells.new()
		cloudbells.name = "Cloudbells"
		cloudbells.now = func() -> float: return day_night.clock.day + day_night.clock.hour / 24.0
		cloudbells.players = func() -> Array:
			return _player_bodies().values().filter(func(b: Variant) -> bool: return is_instance_valid(b)).map(func(b: Node3D) -> Vector3: return b.global_position)
		cloudbells.setup(building, save.envelope.get("cloudbells") if not save.is_empty() else null)
		cloudbells.picked.connect(func(peer: int, id: String) -> void: booklet.note(peer, "cloudbells", id))
		add_child(cloudbells)
	charms.bodies = _player_bodies
	charms.night = func() -> float: return maxf(block_lights.data.strength_at(day_night.clock.hour), day_night.underground) if block_lights != null else 0.0
	charms.companion = func(peer: int) -> bool: return pet_sync.has_beside(peer, "glintfawn", 14.0)
	charms.setup(building, dark_mist, 1 if edit_sync.is_host else 0)
	homecoming.more = spring.places
	homecoming.now = func() -> float: return day_night.clock.day + day_night.clock.hour / 24.0
	homecoming.setup(world_seed, structures, npc_sync, building, 1 if edit_sync.is_host else 0, save.envelope.get("folk") if not save.is_empty() else null)

	towns.now = homecoming.now
	towns.places = homecoming.places
	towns.waystones = waystones
	towns.gives_light = structures.light_data.gives_light
	towns.beds = func() -> Array: return health.beds.values()
	towns.setup(world_seed, building, npc_sync, 1 if edit_sync.is_host else 0, save.envelope.get("towns") if not save.is_empty() else null)
	_setup_story(save.envelope.get("story") if not save.is_empty() else null)
	_setup_ending(save.envelope.get("ending") if not save.is_empty() else null)
	_setup_airfield(save.envelope.get("airfield") if not save.is_empty() else null)
	booklet.setup(1 if edit_sync.is_host else 0)
	enchant.setup(building, booklet, world_seed, 1 if edit_sync.is_host else 0)
	_setup_characters(save)
	christmas.id_for = booklet._id_of
	christmas.name_for = pet_sync._player_name
	christmas.pack_of = func(id: String) -> Inventory:
		return building.inventories.get(BuildingController.LOCAL_PLAYER_ID) if booklet._id_of(BuildingController.LOCAL_PLAYER_ID) == id else edit_sync.guest_inventories.get(id)
	christmas.villages = villages
	villages.season_line = christmas.line_for
	if edit_sync.is_host:
		villages.compass = compass
	christmas.changed.connect(_on_christmas)
	christmas.snow_changed.connect(_on_snow)
	christmas.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("christmas") if not save.is_empty() else null)
	tapes.christmas = func() -> bool: return christmas.on
	tapes.setup(building, 1 if edit_sync.is_host else 0, save.envelope.get("tapes") if not save.is_empty() else null)
	sleigh.id_for = booklet._id_of
	sleigh.name_for = pet_sync._player_name
	sleigh.bodies = _player_bodies
	sleigh.season = func() -> int: return Christmas.year_of(christmas.today.call()) if christmas.on else 0
	sleigh.hour = func() -> float: return day_night.clock.hour
	sleigh.last_evening = func() -> bool:
		var today: Dictionary = christmas.today.call()
		return int(today.month) == 1 and int(today.day) == 5
	sleigh_ride.bodies = _player_bodies
	sleigh_ride.local_player = func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null
	sleigh_ride.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	sleigh_ride.hour = sleigh.hour
	sleigh_ride.day = func() -> int: return day_night.clock.day
	sleigh_ride.busy = func(peer: int) -> bool:
		var b := players.get_node_or_null(str(peer)) as PlayerController
		return b == null or b.sleeping or b.on_chair or jeeps.is_riding(peer) or jeeps.is_afloat(peer)
	sleigh_ride.setup(sleigh, 1 if edit_sync.is_host else 0)
	jeeps.sleigh = sleigh_ride
	planes.sleigh = sleigh_ride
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
		building.harvested.connect(func(peer: int, _item: String, _count: int) -> void:
			if peer != BuildingController.WORLD_ID:
				booklet.count(peer, "harvested"))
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
	debug = WorldDebug.new(self)
	debug.register(console)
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
		saver.rumors = func() -> Dictionary: return compass.rumors.duplicate(true)
		saver.health = health.to_save
		saver.hunger = hunger.to_save
		saver.places = places.to_save
		saver.jeeps = jeeps.to_save
		saver.planes = planes.to_save
		saver.settle = func() -> void: tree_faller.fall(0.0, true)
		saver.boats = boats.to_save
		saver.sleds = sleds.to_save
		saver.subs = subs.to_save
		saver.skiffs = skiffs.to_save
		saver.sled_runs = sled_runs.to_save
		saver.map = map_sync.to_save
		saver.puzzles = puzzles.to_save
		saver.trails = trails.to_save
		saver.storage = storage.to_save
		saver.signs = signs.to_save
		saver.waystones = waystones.to_save
		saver.wind_towers = wind_towers.to_save
		saver.tapes = tapes.to_save
		saver.story = story.to_save
		saver.airfield = airfield.to_save
		saver.villages = villages.to_save
		saver.thief = thief.to_save
		saver.ship = ship.to_save
		saver.king = king.to_save
		saver.lightspire = lightspire.to_save
		saver.storm = storm.to_save
		saver.tides = tides.to_save
		saver.frost = frost.to_save
		saver.dunes = dunes.to_save
		saver.rime = rime.to_save
		saver.gilt = gilt.to_save
		saver.glede = glede.to_save
		saver.great_lamps = great_lamps.to_save
		saver.spring = spring.to_save
		saver.salvor = salvor.to_save
		saver.cold = cold.to_save
		saver.deep_doors = deep_doors.to_save
		saver.ending = ending.to_save
		saver.towns = towns.to_save
		saver.trades = trades.to_save
		saver.cloudbells = cloudbells.to_save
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
	for n: Node in [wildlife, weather, light_shafts, place_sounds, music, tapes, mist_banks, silence, shadow_view, biome_tints, snow, far_land, get_node_or_null("WindSound")]:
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
		"grown": villages.grown_by(pid),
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


## Whether somebody can stand at `at` (feet), level with where they are: free, and something under it.
func _room_to_stand(at: Vector3) -> bool:
	if _voxels == null:
		_voxels = terrain.get_voxel_tool()
		_voxels.channel = VoxelBuffer.CHANNEL_TYPE
	var cell := Vector3i((at + Vector3(0, 0.6, 0)).floor())  # (they may stand on a slab)
	return BlockLibrary.walk_through(_voxels.get_voxel(cell)) and BlockLibrary.walk_through(_voxels.get_voxel(cell + Vector3i.UP)) \
		and not BlockLibrary.walk_through(_voxels.get_voxel(cell + Vector3i.DOWN))


func _where_players_are() -> Array:
	return _player_bodies().values().filter(func(b: Variant) -> bool: return is_instance_valid(b)).map(func(b: Node3D) -> Vector3: return b.global_position)


## HOST. Where no log of a falling tree may land (S7-19): players, pets, villagers and what drives or floats.
func _in_the_way() -> Array:
	var out: Array = npc_sync.positions()
	for b: Variant in _player_bodies().values():
		if is_instance_valid(b):
			out.append((b as Node3D).global_position)
	for p: PetSync.Pet in pet_sync.pets.values():
		if p.body != null:
			out.append(p.body.global_position)
	var wide: Array = (jeeps.jeeps + planes.jeeps).map(func(j: JeepSync) -> Vector3: return j.motion.pos)
	for b: BoatSync.Boat in boats.boats.values() + sleds.boats.values() + subs.boats.values() + skiffs.boats.values():
		wide.append(b.motion.pos)
	for at: Vector3 in wide:
		for x: float in [-1.2, 0.0, 1.2]:
			for z: float in [-1.2, 0.0, 1.2]:
				out.append(at + Vector3(x, 0, z))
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
	weather.snows = christmas.snows
	add_child(weather)
	weather_events = WeatherEventsView.new()
	weather_events.name = "WeatherEvents"
	weather_events.world_seed = world_seed
	weather_events.day_night = day_night
	weather_events.structures = structures
	weather_events.building = building
	weather_events.camera = wildlife.camera
	weather_events.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	weather_events.snows = christmas.snows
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
	breath = BreathWatch.new()  # S12-2
	breath.name = "BreathWatch"
	breath.setup(health, building.block_at, 1 if edit_sync.is_host else 0)
	breath.bodies = _player_bodies
	breath.air_at = func(head: Vector3) -> bool: return Bellhaven.has_air(world_seed, head) or salvor.has_air(head) or sea_things.has_air(head)
	breath.dry = func(peer: int) -> bool: return subs.is_riding(peer) or fins.holds(peer)
	breath.has_helmet = func(peer: int) -> bool:
		var inv: Inventory = building.inventories.get(peer) if edit_sync.is_host else null
		if not edit_sync.is_host and peer == breath.local_peer:
			inv = edit_sync.local_inventory
		return inv != null and inv.count(Breath.HELMET) > 0
	add_child(breath)
	_setup_cold()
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
func _slow_the_hungry() -> void:
	var me := local_player as PlayerController
	if me != null:
		me.hunger_slow = hunger.speed()


func _is_resting(peer: int) -> bool:
	var p := players.get_node_or_null(str(peer)) as PlayerController
	return p != null and p.held_still


## Snow lies on whatever is open to the sky.
func _snow_lies() -> bool:
	return christmas != null and christmas.snows and day_night != null and day_night.snow_lying() > 0.3


## S18-2: whoever leaves tracks: [key, SnowTracks' kind, where its feet are].
func _leave_tracks() -> Array:
	var out := []
	for b: Node in players.get_children():
		var p := b as PlayerController
		if p != null and not p.riding and not p.sleeping:
			out.append([p.name, SnowTracks.BOOT, p.global_position])
	for key: String in npc_sync.residents:
		out.append([key, SnowTracks.BOOT, (npc_sync.residents[key].body as Node3D).global_position])
	for id: String in pet_sync.pets:
		var pet: PetBody = pet_sync.pets[id].body
		if pet.is_visible_in_tree():
			out.append([id, SnowTracks.PAWS, pet.global_position])
	for id: int in sleds.boats:
		out.append([[id], SnowTracks.RUNNERS, sleds.boats[id].shown.pos])
	for id: int in skiffs.boats:
		out.append([[[id]], SnowTracks.RUNNERS, skiffs.boats[id].shown.pos])
	for j in jeeps.jeeps:
		out.append([j, SnowTracks.WHEELS, j.shown.pos])
	return out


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
		GameSettings.GUIDING_BREEZE:
			breeze.on = GameSettings.get_bool(key)
		GameSettings.COMFORT_VIEW, GameSettings.FIELD_OF_VIEW:
			if local_player != null:
				local_player.apply_view_settings()
			weather_events.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)


func apply_graphics(level: String) -> void:
	var env: Environment = $WorldEnvironment.environment
	var to := {"env": env, "sun": $Sun, "sky": env.sky, "water": BlockLibrary.last_water, "surf": BlockLibrary.last_surf, "shadow_atlas": true, "viewport": get_viewport()}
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
	var p := GraphicsQuality.apply(level, to)
	if far_land != null:
		far_land.near = float(p.view_distance)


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
	if DisplayServer.get_name() != "headless":  # S8-4: the hills beyond it (nobody would see them otherwise)
		far_land = FarLand.new()
		far_land.name = "FarLand"
		far_land.setup(world_seed)
		far_land.camera = biome_tints.camera
		far_land.environment = $WorldEnvironment.environment
		far_land.look = func() -> Array: return [day_night.horizon, snow.amount * SnowCover.COVER if snow != null else 0.0]
		add_child(far_land)
	snow = SnowCover.new()  # S6-10
	snow.name = "SnowCover"
	snow.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	snow.tool = terrain.get_voxel_tool()
	snow.tool.channel = VoxelBuffer.CHANNEL_TYPE
	snow.setup(BlockLibrary.last_materials)
	BlockLibrary.last_materials.append(snow.drifts.material)  # (SilenceView tells them all where no snow lies)
	snow.on = christmas.snows
	snow.lies = func() -> float: return day_night.snow_lying() if day_night != null else 0.0  # (made later than this)
	if beacon_lamps != null:  # (they may come before or after it)
		beacon_lamps.snow = snow
		snow.warm = beacon_lamps.melts
	building.block_changed.connect(func(cell: Vector3i, _old: int, _new: int) -> void: snow.changed(cell))
	add_child(snow)
	if DisplayServer.get_name() != "headless":
		var tracks := SnowTracks.new()  # S18-2
		tracks.name = "SnowTracks"
		tracks.camera = snow.camera
		tracks.movers = _leave_tracks
		tracks.amount = func() -> float: return snow.amount
		tracks.snowing = func() -> bool: return snow.on and day_night != null and day_night.weather_amount(Weather.RAIN) > 0.3
		tracks.block_at = func(cell: Vector3i) -> int: return building.block_at(cell)
		tracks.material.set_shader_parameter("snow_map", snow.drifts.material.get_shader_parameter("snow_map"))
		add_child(tracks)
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
	block_lights.underground = func() -> float: return maxf(maxf(day_night.underground, under_view.amount if under_view != null else 0.0), deep_view.amounts.x if deep_view != null else 0.0) if day_night != null else 0.0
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
		if silence != null:
			silence.lights = block_lights.chooser
		shadows.lights = block_lights.chooser
		shadows.ranges = block_lights.ranges()
	terrain.generator = generator
	var scout := LandScout.new()  # S22-3: land ahead of whoever flies or drives fast
	scout.name = "LandScout"
	scout.setup(func() -> Node3D: return local_player, generator, world_seed)
	add_child(scout)
	if far_land != null:
		far_land.is_drawn = terrain.is_area_meshed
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
	elif p is CharacterBody3D:
		p.block_at = func(cell: Vector3i) -> int: return building.block_at(cell) if started else TerrainGenerator.AIR  # (S12-3: splashes)
		if multiplayer.is_server():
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
	p.more_holds = func(eye: Vector3, way: Vector3) -> Dictionary: return gilt.hold_for(eye, way) if gilt.is_on() else rime.hold_for(eye, way)
	p.hold_at = func(key: Array) -> Variant: return gilt.holds_at(key) if key[0] is String and key[0] == "column" else rime.holds_at(key)
	p.hold_onto = func(key: Array, hands: Vector3) -> Variant: return null if key[0] is String and key[0] == "column" else rime.ledge_of(key, hands)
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
	hand_view = hand
	hand.setup(p, interactor)
	if combat_view != null:
		combat_view.interactor = interactor
		combat_view.player = p
		combat_view.hand = hand
		hand.rides_free = combat_view.rides_free
		interactor.danger = func() -> bool: return combat.danger(p.global_position)
	p.get_node("Head/Camera3D").add_child(hand)
	if shadow_view != null:
		shadow_view.eyes = func() -> Camera3D: return null if p.sees_own_face() else p.get_node("Head/Camera3D")
	var hotbar := Hotbar.new()
	hotbar.name = "Hotbar"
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
		compass_bar.planes_at = planes.found_places
		compass_bar.boats_at = boats.places_near
		compass_bar.sleds_at = sleds.places_near
		compass_bar.subs_at = subs.places_near
		compass_bar.skiffs_at = skiffs.places_near
		compass_bar.waystones = waystones
		compass_bar.towns = towns
		compass_bar.flag_at = func() -> Variant: return map_sync.flag
		compass_bar.lantern_to = func() -> Variant: return lantern.goal if lantern.carrier != 0 and lantern.carrier == lantern.local_peer else null
		compass_bar.story_to = func() -> Variant:  # (S13-4: first of all to the lamp he is after)
			var to: Variant = raids.goal(story.me.call()) if story.me.is_valid() else null
			if to == null and story.me.is_valid():
				to = thief.goal(story.me.call())
				if to == null:
					to = ship.goal(story.me.call())
				if to == null:
					to = king.goal(story.me.call())
				if to == null:
					to = baron.goal(story.me.call())
				if to == null:
					to = ship.wreck_goal(story.me.call())
			return to if to != null else story.goal()
		compass_bar.field_to = airfield.goal
		compass_bar.field_words = airfield.goal_words
		compass_bar.story_words = func() -> String: return "raid.compass" if story.me.is_valid() and raids.goal(story.me.call()) != null else "thief.compass" if story.me.is_valid() and thief.goal(story.me.call()) != null else "ship.compass" if story.me.is_valid() and ship.goal(story.me.call()) != null else "king.compass" if story.me.is_valid() and king.goal(story.me.call()) != null else "baron.compass" if story.me.is_valid() and baron.goal(story.me.call()) != null else "wreck.compass" if story.me.is_valid() and ship.wreck_goal(story.me.call()) != null else story.goal_words()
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
		var hunger_bar := HungerBar.new()
		hunger_bar.name = "HungerBar"
		hunger_bar.setup(hunger)
		add_child(hunger_bar)
		var breath_bar := BreathBar.new()
		breath_bar.name = "BreathBar"
		breath_bar.setup(breath)
		add_child(breath_bar)
		var cold_bar := ColdBar.new()
		cold_bar.name = "ColdBar"
		cold_bar.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
		cold_bar.setup(cold)
		add_child(cold_bar)
		hunger.changed.connect(_slow_the_hungry)
		health.hearts_changed.connect(func(_points: int, _cause: String) -> void: _slow_the_hungry())  # (or the world became Peaceful)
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
	_slow_the_hungry()
	p.landed.connect(health.report_fall)
	prompt.held_item = interactor.selected_item
	if way_back != null:
		way_back.held = interactor.selected_item
	p.view.changed.connect(func(mode: int) -> void: prompt.show_message(Strings.t(["view.eyes", "view.behind", "view.front"][mode])))
	prompt.tapes = tapes
	tapes.told.connect(func(text: String) -> void: prompt.show_message(text))
	if combat_view != null:
		combat_view.hint = prompt.show_message
	prompt.sleigh = sleigh
	sleigh.told.connect(func(text: String) -> void: prompt.show_message(text))
	prompt.lantern = lantern
	prompt.heart = heart
	prompt.ending = ending
	heart.told.connect(func(text: String) -> void: prompt.show_message(text))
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
	prompt.trades = trades
	var trade_panel := TradePanel.new()
	trade_panel.name = "TradePanel"
	trade_panel.setup(trades, registry, my_inventory)
	add_child(trade_panel)
	prompt.trade_chosen.connect(trade_panel.open_for)
	var growth_panel := GrowthPanel.new()
	growth_panel.name = "GrowthPanel"
	growth_panel.setup(villages, registry, my_inventory)
	add_child(growth_panel)
	prompt.board_chosen.connect(growth_panel.open_for)
	villages.news_told.connect(func(text: String) -> void: (get_node("BannerCard") as BannerCard).announce(text))
	prompt.pack = my_inventory
	villages.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(VillageSync.REFUSED[why])))
	var sign_panel := SignPanel.new()
	sign_panel.name = "SignPanel"
	sign_panel.setup(signs)
	add_child(sign_panel)
	prompt.sign_chosen.connect(sign_panel.write_on)
	var waystone_panel := WaystonePanel.new()
	waystone_panel.name = "WaystonePanel"
	waystone_panel.setup(waystones)
	add_child(waystone_panel)
	prompt.waystones = waystones
	prompt.vane_chosen.connect(func() -> void: prompt.show_message(read_vane()))
	prompt.wind_tower_chosen.connect(wind_towers.request_turn)
	prompt.bell_chosen.connect(sea_things.request_ring)
	prompt.deep_door_chosen.connect(deep_doors.request)
	wind_towers.turned.connect(func(cell: Vector3i, kind: String) -> void:
		if p.global_position.distance_to(Vector3(cell)) < 12.0:
			prompt.show_message(Strings.t("windtower.%s" % (kind if kind != "" else "free")))
			BlockEffects.sound(self, Vector3(cell) + Vector3.ONE * 0.5, WindChimes.tone(WindTowers.KINDS.find(kind)), -8.0))
	wind_towers.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(WindTowers.ERRORS[why])))
	sails.told.connect(func(what: String) -> void: prompt.show_message(Strings.t(SailSync.MESSAGES[what])))
	p.lift = func(at: Vector3) -> float:
		var top := light_works.lift_top(at)
		p.lift_speed = LightWorks.RISE
		if top == -INF and Input.is_action_pressed("jump"):  # S28-1: the warm air in the ways down (without Space one falls as ever)
			top = DeepWays.lift_top(world_seed, at)
			p.lift_speed = DeepWays.RISE
		return top
	prompt.waystone_chosen.connect(waystone_panel.open_at)
	prompt.heartstone_chosen.connect(lightspire.request_kindle)
	waystones.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(WaystoneSync.ERRORS[why])))
	interactor.furniture_used.connect(func(cell: Vector3i) -> void:
		if BlockLibrary.is_sign(building.block_at(cell)):
			sign_panel.write_on(cell)
		elif building.block_at(cell) == BlockLibrary.WAYSTONE:
			waystone_panel.open_at(cell)
		elif building.block_at(cell) == BlockLibrary.PET_POST:
			(get_node("PetsPanel") as PetsPanel).set_open(true)
		elif building.block_at(cell) == BlockLibrary.WEATHER_VANE:
			prompt.show_message(read_vane())
		elif building.block_at(cell) == TerrainGenerator.DEEP_DOOR:
			deep_doors.request(cell)
		elif building.block_at(cell) == BlockLibrary.HARBOUR_BELL:
			sea_things.request_ring(cell)
		elif BlockLibrary.run_start(building.block_at(cell)) == BlockLibrary.WINCH:
			sleds.request_winch(cell)
		elif building.block_at(cell) == BlockLibrary.WIND_TOWER:
			wind_towers.request_turn(cell)
		elif lightspire.spire_at(cell) >= 0:
			lightspire.request_kindle(cell)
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
	var banner := BannerCard.new()  # S11-1: big moments, one after another
	banner.name = "BannerCard"
	banner.covered = func() -> bool: return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or p.held_still
	add_child(banner)
	var pets_panel := PetsPanel.new()
	pets_panel.name = "PetsPanel"
	pets_panel.setup(pet_sync)
	pets_panel.care = pet_care
	prompt.pet_post_chosen.connect(func() -> void: pets_panel.set_open(true))
	add_child(pets_panel)
	var verses_panel := VersesPanel.new()
	verses_panel.name = "VersesPanel"
	verses_panel.setup(memory)
	add_child(verses_panel)
	var booklet_panel := BookletPanel.new()
	booklet_panel.name = "BookletPanel"
	booklet_panel.trails = trails
	booklet_panel.towns = towns
	booklet_panel.setup(booklet, registry, craft_sync.crafter)
	add_child(booklet_panel)
	booklet.badges_won.connect(func(ids: Array[String]) -> void:
		banner.announce(Strings.t("booklet.new_badge", {"badge": ", ".join(ids.map(BookletPanel.badge_name))})))
	booklet.level_reached.connect(func(level: int) -> void:
		banner.announce(Strings.t("booklet.new_level", {"level": level, "title": Booklet.title(level)})))
	booklet.changed.connect(screen.refresh)
	booklet.request()
	var emote_card := EmoteCard.new()
	emote_card.name = "EmoteCard"
	emote_card.player = func() -> Variant: return local_player
	add_child(emote_card)
	var travel_panel := TravelPanel.new()
	travel_panel.name = "TravelPanel"
	travel_panel.setup(travel, pet_sync.other_players)
	add_child(travel_panel)
	travel.message.connect(prompt.show_message)
	var map_panel := MapPanel.new()
	map_panel.name = "MapPanel"
	map_panel.setup(map_sync, compass_bar, func() -> Variant: return local_player)
	add_child(map_panel)
	var wardrobe := WardrobePanel.new()
	wardrobe.name = "WardrobePanel"
	wardrobe.setup(accessory_sync)
	wardrobe.jeep_beside = func() -> JeepSync:
		var car := jeeps.paintable(p.global_position)
		return car if car != null else planes.paintable(p.global_position)
	add_child(wardrobe)
	# S5-25: F2: this player's settings, which take effect at once, and the way back to the main menu.
	var settings := SettingsWindow.new()
	settings.name = "SettingsWindow"
	settings.blocked = func() -> bool: return p.held_still
	settings.changed.connect(_setting_changed)
	settings.guest = not edit_sync.is_host
	if edit_sync.is_host:
		settings.difficulty = func() -> String: return health.level
		settings.snow_always = func() -> Variant: return christmas.snow_always
		settings.snow_chosen.connect(christmas.set_snow_always)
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
	for panel: Node in [screen, map_panel, pets_panel, booklet_panel, verses_panel, wardrobe, travel_panel, settings]:
		tabs.add_panel(panel)
	add_child(tabs)
	var steps := FirstStepsCard.new()
	steps.name = "FirstStepsCard"
	steps.setup(booklet, my_inventory, p)
	add_child(steps)
	var goal_card := GoalCard.new()  # S11-1
	goal_card.name = "GoalCard"
	goal_card.goals = func() -> Dictionary: 
		var here := raids.goals_at(p.global_position)
		if here.is_empty():
			here = thief.goals_at(p.global_position)
		if here.is_empty():
			here = ship.goals_at(p.global_position)
		if here.is_empty():
			here = king.goals_at(p.global_position)
		if here.is_empty():
			here = wright.goals_at(p.global_position)
		if here.is_empty():
			here = salvor.goals_at(p.global_position)
		if here.is_empty():
			here = rime.goals_at(p.global_position)
		if here.is_empty():
			here = gilt.goals_at(p.global_position)
		if here.is_empty():
			here = glede.goals_at(p.global_position)
		if here.is_empty():
			here = great_lamps.goals_at(p.global_position)
		if here.is_empty():
			here = spring.goals_at(p.global_position)
		if here.is_empty():
			here = combat.goals_at(p.global_position)
		if here.is_empty():
			here = lightspire.goals_at(p.global_position)
		if here.is_empty():
			here = storm.goals_at(p.global_position)
		if here.is_empty():
			here = tides.goals_at(p.global_position)
		if here.is_empty():
			here = frost.goals_at(p.global_position)
		if here.is_empty():
			here = dunes.goals_at(p.global_position)
		if here.is_empty():
			here = baron.goals_at(p.global_position)
		if here.is_empty():
			here = ending.goals_at(p.global_position)
		if here.is_empty():
			here = story.goals_at(p.global_position)
		if here.is_empty():
			here = airfield.goals_at(p.global_position)
		if here.is_empty():
			here = PlaceGoals.at(p.global_position, structures, puzzles)
		return here if not here.is_empty() else towns.goals_at(p.global_position)
	add_child(goal_card)
	settings.changed.connect(func(key: String) -> void:
		if key == GameSettings.SHOW_FIRST_STEPS:
			steps.set_shown(GameSettings.get_bool(key)))
	memory.paint_won.connect(func(ids: Array[String]) -> void:
		if not (get_node("MemoryPanel") as MemoryPanel).is_open():  # (it says so itself)
			banner.announce(MemoryPanel.paint_text(ids)))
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
	interactor.may_eat = food.may_eat
	interactor.not_hungry.connect(func() -> void: prompt.show_message(Strings.t(FoodSync.ERRORS.full)))
	interactor.food_used.connect(food.request_eat)
	compass.rumored.connect(func(id: String) -> void:
		prompt.show_message(Strings.t("rumor.marked", {"name": Landmarks.name_of(world_seed, Landmarks.find(world_seed, compass.landmarks, id))})))
	breath.told.connect(func(what: String) -> void: prompt.show_message(Strings.t("breath.%s" % what)))
	cold.told.connect(func(what: String) -> void: prompt.show_message(Strings.t("cold.%s" % what)))
	p.hook_told.connect(func(what: String) -> void:
		if what != "holds" or _hook_hints > 0:
			_hook_hints -= 1 if what == "holds" else 0
			prompt.show_message(Strings.t("hook.%s" % what)))
	hunger.told.connect(func(what: String) -> void: prompt.show_message(Strings.t("hunger.%s" % what)))
	health.hearts_changed.connect(func(_points: int, cause: String) -> void:
		if cause == "hunger":
			prompt.show_message(Strings.t("hunger.hurts")))
	interactor.boat_used.connect(boats.request_launch)
	interactor.sail_used.connect(sails.request)
	interactor.sled_used.connect(sleds.request_launch)
	interactor.sub_used.connect(subs.request_launch)
	interactor.skiff_used.connect(skiffs.request_launch)
	interactor.rod_used.connect(fishing.use)
	interactor.may_scoop = snowballs.can_scoop
	interactor.snow_scooped.connect(snowballs.request_scoop)
	interactor.snow_thrown.connect(func(slot: int) -> void: snowballs.request_throw(slot, -camera.global_basis.z))
	snowballs.told.connect(func(text: String) -> void: prompt.show_message(text))
	food.ate.connect(func(item: String) -> void: prompt.show_message(Strings.t("meal.ate", {"dish": registry.display_name(item), "does": Meals.line(item)})))
	food.refused.connect(func(why: String) -> void: prompt.show_message(Strings.t(FoodSync.ERRORS[why])))
	thief_view.swing = func() -> void: interactor.tapped.emit()
	ship_view.swing = func() -> void: interactor.tapped.emit()
	king_view.swing = func() -> void: interactor.tapped.emit()
	p.looks_through = func() -> bool: return interactor.selected_item() == ShipSync.GLASS and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not ship_view.is_up() and not king_view.in_it()
	var glass := SpyglassView.new()
	glass.name = "SpyglassView"
	glass.player = p
	add_child(glass)
	interactor.tool_used.connect(func(item: String) -> void: elements.request_use(item, -camera.global_basis.z))
	p.can_glide = func() -> bool: return registry.tool_kind(interactor.selected_item()) == "air"
	interactor.selection_changed.connect(func(_i: int) -> void:
		var hint: String = "ui.tool.hint_fan" if interactor.selected_item() == PalmFan.ITEM else TOOL_HINTS.get(registry.tool_kind(interactor.selected_item()), "")
		if hint != "":
			prompt.show_message(Strings.t(hint))
		elif interactor.selected_item() == ShipSync.GLASS:
			prompt.show_message(Strings.t("ui.tool.hint_glass"))
		elif interactor.selected_item() == BoatSync.ITEM:
			prompt.show_message(Strings.t("boat.hint"))
		elif interactor.selected_item() == SailSync.ITEM:
			prompt.show_message(Strings.t("sail.hint"))
		elif interactor.selected_item() == EarthWork.ITEM:
			prompt.show_message(Strings.t("ui.tool.hint_earth"))
		elif interactor.selected_item() == SubSync.SUB:
			prompt.show_message(Strings.t("sub.hint"))
		elif interactor.selected_item() == SkiffSync.SKIFF:
			prompt.show_message(Strings.t("skiff.hint"))
		elif interactor.selected_item() == SledSync.SLED:
			prompt.show_message(Strings.t("sled.hint"))
		elif interactor.selected_item() == "run_start" or interactor.selected_item() == "run_finish":
			prompt.show_message(Strings.t("run.hint_start" if interactor.selected_item() == "run_start" else "run.hint_finish"))
		elif interactor.selected_item() == Snowballs.ITEM:
			prompt.show_message(Strings.t("snow.hint"))
		elif Meals.can_eat(interactor.selected_item()) and (Meals.is_food(interactor.selected_item()) or not health.peaceful):
			prompt.show_message(Strings.t("meal.hint_drink" if Meals.is_drink(interactor.selected_item()) else "meal.hint", {"dish": registry.display_name(interactor.selected_item()), "does": Meals.line(interactor.selected_item())}))
		elif my_inventory.uses_left(interactor.selected) == 0:
			prompt.show_message(Strings.t("tool.worn_out", {"tool": registry.display_name(interactor.selected_item())})))
	interactor.tool_worn_out.connect(func(item: String) -> void:
		prompt.show_message(Strings.t("tool.worn_out", {"tool": registry.display_name(item)})))
	interactor.pack_full.connect(func(item: String) -> void:
		prompt.show_message(Strings.t("dig.pack_full", {"item": registry.display_name(item)})))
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
	prompt.planes = planes
	prompt.boats = boats
	prompt.sleds = sleds
	prompt.subs = subs
	prompt.skiffs = skiffs
	prompt.fins = fins
	prompt.rides = ride_sync
	ride_sync.told.connect(func(what: String) -> void:
		if not what in ["on", "on_sand", "on_rock"] or _ride_hints > 0:
			_ride_hints -= 1 if what in ["on", "on_sand", "on_rock"] else 0
			prompt.show_message(Strings.t("ui.ride.%s" % what)))
	fins.told.connect(func(what: String) -> void: prompt.show_message(Strings.t("ui.fin.%s" % what)))
	prompt.runs = sled_runs
	sled_runs.told.connect(func(text: String) -> void: prompt.show_message(text))
	boats.message.connect(prompt.show_message)
	sleds.message.connect(prompt.show_message)
	subs.message.connect(prompt.show_message)
	skiffs.message.connect(prompt.show_message)
	fishing.told.connect(func(text: String) -> void: prompt.show_message(text))
	jeeps.message.connect(prompt.show_message)
	planes.message.connect(prompt.show_message)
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
			banner.announce(Strings.t(done), false))
	prompt.note_opened.connect(trails.read)
	prompt.note_opened.connect(story.opened)
	prompt.note_opened.connect(airfield.opened)
	story.told.connect(func(text: String) -> void: banner.announce(text, false))
	ending.told.connect(func(text: String) -> void: banner.announce(text, false))
	story.whispered.connect(func(text: String) -> void: prompt.show_message(text))
	story.me = func() -> Vector3: return p.global_position
	breeze.me = story.me
	airfield.me = story.me
	breeze.idle = func() -> bool: return not (p.digging or p.eating or p.sleeping or p.dazed)
	breeze.elsewhere = func(at: Vector3) -> Dictionary:
		return BreezeView.pick(at, compass.my_rumors, trails.next_places(), func(x: int, z: int) -> int: return TerrainGenerator.height_at(world_seed, x, z))
	breeze.under = func() -> bool: return day_night.underground > 0.5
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
		elif why in ["chest_top_full", "chest_bottom_full"]:  # S19-1: half of a double chest
			prompt.show_message(Strings.t("storage.full_top" if why == "chest_top_full" else "storage.full_bottom"))
		elif why == "present_full":
			prompt.show_message(Strings.t("christmas.present_full"))
		elif why == "village_board":
			prompt.show_message(Strings.t("growth.board_stays"))
		elif why == "tape_inside":
			prompt.show_message(Strings.t("tape.inside"))
		elif why == "no_pour":
			prompt.show_message(Strings.t("bucket.no_pour"))
		elif why == "needs_farmland":
			prompt.show_message(Strings.t("farm.needs_field"))
		elif why == "out_of_season":
			prompt.show_message(Strings.t("christmas.out_of_season"))
		elif Strings.has("refused.%s" % why):  # S11-1
			prompt.show_message(Strings.t("refused.%s" % why)))
	puzzles.solved.connect(func(key: String) -> void: banner.announce(Strings.t("song.solved" if puzzles.songs.has(key) else "puzzle.solved"), false))
	puzzles.refused.connect(func(why: String) -> void:
		if why == "solved":
			prompt.show_message(Strings.t("puzzle.already")))
	puzzles.heard.connect(func(_key: String, stone: int, right: int) -> void:
		if stone >= 0 and right < 0:
			prompt.show_message(Strings.t("song.again")))
	structures.repaired.connect(func(key: String) -> void:
		var done := str(structures.repairs[key].marker.get("done", ""))
		if Strings.has(done):
			banner.announce(Strings.t(done), false))
	homecoming.came_back.connect(func(text: String) -> void: banner.announce(text))
	towns.came.connect(func(text: String) -> void: banner.announce(text))
	structures.lamp_changed.connect(func(key: String, lit: bool, live: bool) -> void:
		if structures.lamps[key].marker.get("story", false):
			return  # (S10-1: StorySync says so)
		if lit and live and structures.lamps[key].has("small"):
			var dark := structures.lamps_dark(key.get_base_dir() + "/")
			banner.announce(Strings.t("catacombs.lamp", {"left": dark}) if dark > 0 else Strings.t("catacombs.all_lit"), false)
		elif lit and live:
			banner.announce(Strings.t("lighthouse.lit"), false))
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
			banner.announce(Strings.t("ui.break.reward_wear", {"item": Accessories.name_of(item.trim_prefix(Accessories.PRIZE_PREFIX))}))
			return
		if item.begins_with(JeepPaints.PRIZE_PREFIX):
			banner.announce(Strings.t("ui.break.reward_paint", {"item": JeepPaints.name_of(item.trim_prefix(JeepPaints.PRIZE_PREFIX))}))
			return
		banner.announce(Strings.t("ui.break.reward", {"count": count, "item": building.registry.display_name(item)})))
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
	if music != null:
		music.christmas = on


## S18-4: it snows from now on where it rained, or rains again.
func _on_snow(on: bool) -> void:
	if snow != null:
		snow.on = on
	if weather != null:
		weather.snows = on
	if weather_events != null:
		weather_events.snows = on


## S10-1: The Last Small Light; `saved`: from StorySync.to_save(), or null.
func _setup_story(saved: Variant) -> void:
	story.now = homecoming.now
	story.home = func() -> Variant: return health.wake_point(BuildingController.LOCAL_PLAYER_ID)
	story.found = func() -> Dictionary:
		var out := {}
		for who: String in compass.found:
			for id: Variant in compass.found[who]:
				out[id] = true
		return out
	story.relapse_days = func() -> float: return Difficulty.relapse_days(health.level)
	silence = SilenceView.new()
	silence.name = "SilenceView"
	story.setup(world_seed, building, structures, npc_sync, 1 if edit_sync.is_host else 0, saved)
	silence.setup(story, day_night)
	silence.place_sounds = place_sounds
	silence.wind = get_node("WindSound") as WindSound
	silence.weather = weather
	silence.music = music
	silence.wildlife = wildlife
	silence.far_land = far_land
	silence.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	silence.lights = block_lights.chooser if block_lights != null else null
	add_child(silence)
	breeze = BreezeView.new()  # S12-1
	breeze.name = "BreezeView"
	breeze.setup(story, building.block_at)
	_setup_heart()
	_setup_raids()
	_setup_thief()
	_setup_ship()
	_setup_king()
	_setup_lightspire()
	breeze.light = func() -> float: return DayClock.daylight(day_night.brightness)
	add_child(breeze)


## S20-3: Larkfield.
func _setup_airfield(saved: Variant) -> void:
	airfield.story = story
	airfield.planes = planes
	airfield.now = homecoming.now
	airfield.avoid = func() -> Array:  # (x, z, radius)
		var out: Array = []
		if not story.valley.is_empty():
			var c: Vector2 = story.valley.center
			out.append(Vector3(c.x, c.y, SilentValley.RADIUS + Airfield.RADIUS + 20.0))
		for at: Vector3 in jeeps.found_places() + health.beds.values().filter(func(b: Variant) -> bool: return b is Vector3):
			out.append(Vector3(at.x, at.z, Airfield.CLEAR))
		return out
	airfield.setup(world_seed, building, structures, npc_sync, 1 if edit_sync.is_host else 0, saved)
	airfield.told.connect(func(text: String) -> void: story.told.emit(text))
	airfield_view = AirfieldView.new()
	airfield_view.name = "AirfieldView"
	airfield_view.setup(airfield)
	airfield_view.far_land = far_land
	airfield_view.me = func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null
	airfield_view.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(airfield_view)
	airfield.posted.connect(airfield_view.letters_at)
	_setup_baron()


## S20-5: the evenings of the Sky Baron.
func _setup_baron() -> void:
	baron.is_host = edit_sync.is_host
	baron.local_peer = heart.local_peer
	baron.field = airfield
	baron.building = building
	baron.bodies = _player_bodies
	baron.now = villages.now
	baron.hardness = heart.hardness
	baron.baron_days = func() -> float: return Difficulty.baron_days(health.level)
	baron.busy = func() -> bool: return raids.raid != null or ship.fight != null or thief.chase != null or lantern.carrier != 0 or lantern.song != "" or not heart.inside.is_empty()
	baron.id_for = booklet._id_of
	baron.accessories = MultiplayerManager.accessories
	baron.told.connect(func(what: String) -> void:
		if what in ["dusk", "peaceful"] or story.me.is_valid() and not airfield.field.is_empty() and baron.center().distance_to(story.me.call()) < BaronSync.SEEN:
			story.told.emit(Strings.t("baron.told.%s" % what)))
	baron.prize.connect(func(cap: bool, full: bool) -> void:
		story.told.emit(Strings.t("baron.prize_cap" if cap else "baron.prize"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	baron_view = BaronView.new()
	baron_view.name = "BaronView"
	baron_view.setup(baron)
	baron_view.bodies = _player_bodies
	baron_view.swing = airfield_view.swing
	add_child(baron_view)


## S13-1: in the story's last scene there is nothing on the screen but the scene, and nothing in the player's hands but their light.
func _clear_view(cleared: bool) -> void:
	for path: String in ["Hotbar", "CompassBar", "GoalCard", "HeartsBar/Under", "MealBar", "HungerBar", "BreathBar", "ColdBar"]:
		var layer := get_node_or_null(path) as CanvasLayer
		if layer != null:
			layer.visible = not cleared
	var steps := get_node_or_null("FirstStepsCard") as FirstStepsCard
	if steps != null:
		steps.put_away = cleared
	if hand_view != null:
		hand_view.put_away = cleared
	var screen := get_node_or_null("InventoryScreen") as InventoryScreen
	if screen != null:
		screen._open_hint.modulate.a = 0.0 if cleared else 1.0


## S13-1: the story's last scene.
func _setup_heart() -> void:
	heart.is_host = edit_sync.is_host
	heart.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	heart.world_seed = world_seed
	heart.bodies = _player_bodies
	heart.block_at = building.block_at
	heart.hardness = func() -> float: return Difficulty.snuffer(health.level)
	heart.hurt = func(peer: int, points: int, least: int) -> void:
		if int(health.hearts.get(peer, 0)) - points >= least:
			health.hurt(peer, points, "snuffer")
	heart.knocked.connect(func(impulse: Vector3) -> void:
		var me := local_player as PlayerController
		if me != null:
			me.push(impulse))
	heart.friend_of = func(peer: int) -> Array:
		var body: Node3D = edit_sync.player_for.call(peer)
		for p: PetSync.Pet in pet_sync.pets.values():
			if not p.wild and p.owner_id != "" and not pet_sync.owner_away(p) and pet_sync.leader_peer_of(p) == peer and p.state == "following" \
					and body != null and p.body.global_position.distance_to(body.global_position) < 30.0:
				return [p.species.id, p.coat, p.pet_name]
		return []
	heart.mended = func() -> Array:
		var out: Array = []
		for id in story.lit:
			out.append(Strings.t("heart.answer.%s" % id.get_file()))
		var there := homecoming.places()
		for key: String in there:
			var kind := str(there[key].kind)
			if there[key].mended and Favors.data().news.has(kind) and not out.has(Favors.data().news[kind].place):
				out.append(Favors.data().news[kind].place)
		return out
	heart_view = HeartView.new()
	heart_view.name = "HeartView"
	heart_view.setup(heart)
	heart_view.species = PetSpecies.load_all()
	heart_view.bodies = _player_bodies
	heart_view.soft_dark = func() -> bool: return GameSettings.get_bool(GameSettings.SOFT_DARK)
	heart_view.music = music
	heart_view.place_sounds = place_sounds
	heart_view.wind = get_node("WindSound") as WindSound
	heart_view.weather = weather
	heart_view.wildlife = wildlife
	add_child(heart_view)
	heart.opened.connect(_clear_view)
	heart.go.connect(func(at: Vector3, yaw: float) -> void:
		var me := local_player as PlayerController
		if me != null:
			me.respawn(at)
			me.rotation.y = yaw)


## S17-1: the iron door, and the morning after. `saved`: from EndingSync.to_save(), or null.
func _setup_ending(saved: Variant) -> void:
	ending.is_host = edit_sync.is_host
	ending.local_peer = heart.local_peer
	ending.world_seed = world_seed
	ending.story = story
	ending.heart = heart
	ending.building = building
	ending.structures = structures
	ending.npcs = npc_sync
	ending.bodies = _player_bodies
	ending.now = homecoming.now
	ending.back_days = func() -> float: return Difficulty.king_days(health.level)
	ending.name_for = pet_sync._player_name
	ending.id_for = booklet._id_of
	ending.accessories = MultiplayerManager.accessories
	ending.keepsake_given.connect(accessory_sync.tell)
	ending.to_morning = func() -> void: day_night.set_hour(day_night.clock.wake_hour)
	ending.prize.connect(func(first: bool, full: bool) -> void:
		story.told.emit(Strings.t("ending.prize_belt" if first else "ending.prize" if ending.names.size() > 0 and ending.gathered else "ending.prize_again"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	ending.setup(saved)
	silence.ending = ending
	silence.away = heart.here
	var dawn := DawnView.new()
	dawn.name = "DawnView"
	dawn.setup(ending)
	add_child(dawn)


## S13-4: the Snuffer's walks through the silent valley.
func _setup_raids() -> void:
	raids.is_host = edit_sync.is_host
	raids.local_peer = heart.local_peer
	raids.story = story
	raids.building = building
	raids.bodies = _player_bodies
	raids.id_for = booklet._id_of
	raids.accessories = MultiplayerManager.accessories
	raids.hardness = heart.hardness
	raids.raid_days = func() -> float: return Difficulty.raid_days(health.level)
	raids.hurt = heart.hurt
	raids.has_light = func(peer: int) -> bool: return _carries_light(building.inventories.get(peer))
	raids.knocked.connect(func(impulse: Vector3) -> void: heart.knocked.emit(impulse))
	raids.told.connect(func(what: String) -> void: 
		if what != "out" or story.me.is_valid() and SilentValley.inside(Vector2(story.me.call().x, story.me.call().z), story.valley.get("center", Vector2.INF)) > 0.0:
			if what != "" and Strings.has("raid.told.%s" % what):
				story.told.emit(Strings.t("raid.told.%s" % what)))
	raids.prize.connect(func(first: bool, full: bool) -> void:
		story.told.emit(Strings.t("raid.prize_first" if first else "raid.prize"))
		if full:
			story.told.emit(Strings.t("raid.prize_full")))
	raid_view = RaidView.new()
	raid_view.name = "RaidView"
	raid_view.setup(raids)
	raid_view.bodies = _player_bodies
	raid_view.has_light = func() -> bool: return _carries_light(building.inventories.get(raids.local_peer) if raids.is_host else edit_sync.local_inventory)
	raid_view.busy = heart.here
	add_child(raid_view)


## S14-2: the Mist Captain's nights before the lighthouses whose lamps burn.
func _setup_ship() -> void:
	ship.is_host = edit_sync.is_host
	ship.local_peer = heart.local_peer
	ship.building = building
	ship.structures = structures
	ship.bodies = _player_bodies
	ship.now = villages.now
	ship.hardness = heart.hardness
	ship.ship_days = func() -> float: return Difficulty.ship_days(health.level)
	ship.busy = func() -> bool: return raids.raid != null or thief.chase != null or lantern.carrier != 0 or lantern.song != "" or not heart.inside.is_empty()
	ship.told.connect(func(what: String) -> void:
		var near: bool = what == "dusk" or story.me.is_valid() and structures.lamps.values().any(func(l: Dictionary) -> bool: return not l.has("small") and Vector3(l.cell).distance_to(story.me.call()) < ShipSync.SEEN)
		if near and what != "" and Strings.has("ship.told.%s" % what):
			story.told.emit(Strings.t("ship.told.%s" % what)))
	ship.prize.connect(func(glass: bool, full: bool) -> void:
		story.told.emit(Strings.t("ship.prize_glass" if glass else "ship.prize"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	ship_view = ShipView.new()
	ship_view.name = "ShipView"
	ship_view.setup(ship)
	ship_view.bodies = _player_bodies
	add_child(ship_view)


## S14-3: the Hollow King in his halls under the old cities.
func _setup_lightspire() -> void:
	lightspire.player_for = edit_sync.player_for
	lightspire.allow = storage.allow
	lightspire.local_peer = heart.local_peer
	if generator != null:
		lightspire.forget = generator.forget
	lightspire.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	health.camp_for = func(peer: int) -> Variant:
		var body: Variant = edit_sync.player_for.call(peer)
		if body is Node3D and is_instance_valid(body) and StormIsles.here(world_seed, (body as Node3D).global_position):
			return StormIsles.camp_spot(world_seed)
		if body is Node3D and is_instance_valid(body):  # S24-1
			var at := (body as Node3D).global_position
			var fire: Variant = cold.camp_for(peer, at)
			if fire != null:
				return fire
			if Sandhallow.near(world_seed, at):  # S27-1
				return Sandhallow.wake_spot(world_seed, at)
			if Bellhaven.deep_down(world_seed, at):
				return Bellhaven.square_spot(world_seed)
			if at.distance_to(Bellhaven.bell_up(world_seed)) < 40.0 and Bellhaven.exists():
				return Bellhaven.raft_spot(world_seed)
		return lightspire.camp_for(peer)
	lightspire.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.lightspire.%s" % what)))
	lightspire.gathering.connect(func(i: int) -> void:
		if story.me.is_valid() and health.level != Difficulty.PEACEFUL and (story.me.call() as Vector3).distance_to(Vector3(Lightspire.sites(world_seed)[i].heart)) < CombatSync.SEEN:
			if i != Lightspire.GREAT:
				story.told.emit(Strings.t("ui.combat.won")))
	lightspire.woke.connect(func(i: int) -> void:
		story.told.emit(Strings.t("ui.lightspire.woke" if i != Lightspire.GREAT else "ui.lightspire.great_woke"))
		if i == Lightspire.GREAT:
			pet_sync.forget_spots()  # (glintfawns live there now)
			story.told.emit(Strings.t("ui.lightspire.beyond")))
	if block_lights != null:
		lightspire.repainted.connect(func(cell: Vector3i, id: int) -> void: block_lights._on_block_changed(cell, 0, id))
	lightspire_view = LightspireView.new()
	lightspire_view.name = "LightspireView"
	lightspire_view.hour = func() -> float: return day_night.clock.hour
	add_child(lightspire_view)
	lightspire_view.setup(lightspire)
	lightspire_view.noticed.connect(func() -> void:
		if not compass.mine.has("lightspire"):
			story.told.emit(Strings.t("ui.lightspire.seen")))
	day_night.spire_weights = func() -> Vector2: return lightspire_view.amounts
	_setup_storm()
	_setup_deep()
	_setup_combat()


## S25-1: Hoarfell: who gets cold there, and how it looks.
func _setup_cold() -> void:
	cold.name = "ColdWatch"
	cold.bodies = _player_bodies
	cold.has_coat = func(peer: int) -> bool:
		var inv: Inventory = building.inventories.get(peer) if edit_sync.is_host else edit_sync.local_inventory if peer == cold.local_peer else null
		return inv != null and inv.count(Cold.COAT) > 0
	cold.ate_hot = func(peer: int) -> bool: return food.is_warm(peer) if edit_sync.is_host else food.mine.has("warm")
	cold.sheltered = func(peer: int) -> bool: return subs.is_riding(peer)
	cold.id_for = booklet._id_of
	cold.setup(building, health, world_seed, 1 if edit_sync.is_host else 0)
	add_child(cold)
	if not Hoarfell.exists() or DisplayServer.get_name() == "headless":
		return
	hoarfell_view = HoarfellView.new()
	hoarfell_view.name = "HoarfellView"
	hoarfell_view.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	hoarfell_view.daylight = func() -> float: return 1.0 - PetBody.night
	add_child(hoarfell_view)
	hoarfell_view.setup(world_seed)
	day_night.frost = func() -> float: return hoarfell_view.amount


## S23-2: the Storm Isles: the winds between them, and how they look.
func _setup_storm() -> void:
	storm_winds = StormWinds.new()
	storm_winds.name = "StormWinds"
	storm_winds.me = func() -> PlayerController: return local_player as PlayerController if is_instance_valid(local_player) else null
	storm_winds.open = func() -> bool: return Lightspire.lit.has(Lightspire.GREAT)
	storm_winds.been = func() -> bool: return compass != null and compass.mine.has("storm")
	storm_winds.bodies = _player_bodies
	storm_winds.pets = pet_sync
	storm_winds.setup(world_seed, edit_sync.is_host)
	storm_winds.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.storm.%s" % what)))
	add_child(storm_winds)
	if DisplayServer.get_name() == "headless":
		return
	storm_view = StormView.new()
	storm_view.name = "StormView"
	storm_view.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	storm_view.environment = $WorldEnvironment.environment
	storm_view.daylight = func() -> float: return 1.0 - PetBody.night
	storm_view.comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	storm_view.strike = func(near: float) -> void:
		if weather_events != null:
			weather_events.strike(near)
	storm_view.been = storm_winds.been
	storm_view.is_drawn = terrain.is_area_meshed
	add_child(storm_view)
	storm_view.setup(world_seed)


## S24-1: Bellhaven, under the sea.
func _setup_deep() -> void:
	if not Bellhaven.exists():
		return
	if water_flow != null:
		water_flow.keeps_dry = func(cell: Vector3i) -> bool: return Bellhaven.keeps_dry(world_seed, cell)
	if edit_sync.is_host:
		var before := building.keep_block
		building.keep_block = func(cell: Vector3i) -> String:
			var why: String = str(before.call(cell)) if before.is_valid() else ""
			return why if why != "" else "dome" if Bellhaven.is_shell(world_seed, cell, building.block_at(cell)) else "fire" if Hoarfell.is_fire(world_seed, cell) else ""
	pet_sync.out_of_reach = func(peer: int) -> bool:
		var body: Variant = edit_sync.player_for.call(peer)
		if not body is Node3D or not is_instance_valid(body):
			return false
		var at := (body as Node3D).global_position
		return DeepWays.on_the_way(world_seed, at) or (body is PlayerController and (body as PlayerController).hook != Vector3.ZERO) or Hoarfell.in_wind(world_seed, at) or Sandhallow.in_wind(world_seed, at) or Bellhaven.in_wind(world_seed, at) or Bellhaven.deep_down(world_seed, at) and not Bellhaven.in_dome(world_seed, at + Vector3.UP)
	diving_bell = DivingBell.new()
	diving_bell.name = "DivingBell"
	diving_bell.me = storm_winds.me
	diving_bell.setup(world_seed)
	diving_bell.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.deep.%s" % what)))
	add_child(diving_bell)
	if DisplayServer.get_name() == "headless":
		return
	deep_view = DeepView.new()
	deep_view.name = "DeepView"
	deep_view.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	deep_view.bodies = _player_bodies
	add_child(deep_view)
	deep_view.setup(world_seed)
	day_night.deep_weights = func() -> Vector2: return deep_view.amounts + Vector2(deep_places.gloom * deep_view.amounts.x if deep_places != null else 0.0, 0.0)


## S25-2: what there is to do on the way up Hoarfell, and what lives in its ice.
func _setup_frost(seconds: Callable) -> void:
	frost.combat = combat
	frost.bodies = _player_bodies
	frost.local_peer = heart.local_peer
	frost.allow = storage.allow
	frost.me = storm_winds.me
	frost.seconds = seconds
	frost.level = combat.level
	combat.frost = frost
	frost.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.frost.%s" % what)))
	frost.won_trial.connect(func(i: int) -> void:
		if story.me.is_valid() and Hoarfell.near(world_seed, story.me.call()):
			story.told.emit(Strings.t("ui.frost.won_%d" % i))
			if frost.won.size() == FrostTrials.COUNT:
				story.told.emit(Strings.t("ui.frost.all")))
	frost.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	rime.combat = combat
	rime.frost = frost
	rime.accessories = MultiplayerManager.accessories
	rime.bodies = _player_bodies
	rime.id_for = booklet._id_of
	rime.allow = storage.allow
	rime.me = storm_winds.me
	rime.local_peer = heart.local_peer
	combat.rime = rime
	rime.prize.connect(func(mantle: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.rime.prize_mantle" if mantle else "ui.rime.prize"))
		if full:
			story.told.emit(Strings.t("ui.frost.full")))
	rime.told.connect(func(what: String) -> void:
		if what == "lit" and story.me.is_valid() and Hoarfell.near(world_seed, story.me.call()):
			story.told.emit(Strings.t("ui.rime.lit"))
			if Sandhallow.exists():
				story.told.emit(Strings.t("ui.sand.wind")))
	rime.changed.connect(func() -> void:
		if _was_warm != rime.lit:
			_was_warm = rime.lit
			pet_sync.forget_spots())  # (S25-4: hearthbacks live there now)
	rime.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	if DisplayServer.get_name() == "headless":
		return
	frost_view = FrostView.new()
	frost_view.name = "FrostView"
	frost_view.me = storm_winds.me
	frost_view.bodies = _player_bodies
	frost_view.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(frost_view)
	frost_view.setup(frost)
	rime_view = RimeView.new()
	rime_view.name = "RimeView"
	rime_view.me = storm_winds.me
	rime_view.swing = frost_view.swing
	add_child(rime_view)
	rime_view.setup(rime)


## S28-1: Underhaven.
func _setup_under() -> void:
	deep_ground.name = "DeepGround"
	deep_ground.bodies = _player_bodies
	deep_ground.local_peer = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	deep_ground.setup(building, health, 1 if edit_sync.is_host else 0)
	deep_ground.creaked.connect(func(at: Vector3) -> void:
		if DisplayServer.get_name() != "headless":
			BlockEffects.sound(self, at, BlockSfx.pick("break", TerrainGenerator.STONE), -2.0).pitch_scale = 1.7)
	deep_ground.told.connect(func(_what: String) -> void: story.told.emit(Strings.t("ui.under.fire")))
	deep_ground.gives_light = structures.light_data.gives_light
	deep_ground.warded = func(at: Vector3) -> bool: return pet_sync.tame_near(at, "lanternewt", DeepGround.WARD)
	add_child(deep_ground)
	combat.deep = deep_ground
	deep_doors.name = "DeepDoors"
	deep_doors.player_for = edit_sync.player_for
	deep_doors.move = travel.move
	deep_doors.busy = func(peer: int) -> bool: return travel.resting.is_valid() and bool(travel.resting.call(peer)) or not combat.waves.is_empty() and combat.fight.stay and combat.fight.foes.size() > 0
	var kept_doors := deep_doors.to_save()
	deep_doors.setup(building, world_seed, 1 if edit_sync.is_host else 0, kept_doors)
	deep_doors.told.connect(func(what: String) -> void: story.told.emit(Strings.t(DeepDoors.MESSAGES[what])))
	deep_doors.used.connect(func(cell: Vector3i) -> void:
		if DisplayServer.get_name() != "headless":
			BlockEffects.sound(self, Vector3(cell) + Vector3.ONE * 0.5, WindChimes.tone(0), -6.0).pitch_scale = 0.5)
	add_child(deep_doors)
	_setup_great_lamps()
	if not Underhaven.exists() or DisplayServer.get_name() == "headless":
		return
	under_view = UnderView.new()
	under_view.name = "UnderView"
	under_view.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	under_view.me = storm_winds.me
	under_view.far_land = far_land
	under_view.arrived.connect(func() -> void:
		var banner := get_node_or_null("BannerCard") as BannerCard
		if banner != null:
			banner.announce(Strings.t("biome.underhaven"))
		story.told.emit(Strings.t("ui.under.arrived")))
	under_view.at_edge.connect(func(kind: String) -> void: story.told.emit(Strings.t("ui.under.%s" % kind)))
	under_view.country.connect(func(kind: String) -> void:
		var banner := get_node_or_null("BannerCard") as BannerCard
		if banner != null:
			banner.announce(Strings.t("ui.under.name_%s" % kind))
		story.told.emit(Strings.t("ui.under.%s" % kind)))
	add_child(under_view)
	under_view.setup(world_seed)
	way_back = WayBack.new()
	way_back.name = "WayBack"
	way_back.me = storm_winds.me
	add_child(way_back)
	way_back.setup(world_seed)
	var life := DeepLife.new()
	life.name = "DeepLife"
	life.me = storm_winds.me
	add_child(life)
	life.setup(world_seed, building)
	day_night.under_tint = func() -> Color: return under_view.tint
	day_night.under = func() -> float: return under_view.amount
	var lamps_view := GreatLampsView.new()
	lamps_view.name = "GreatLampsView"
	lamps_view.me = storm_winds.me
	lamps_view.bodies = _player_bodies
	lamps_view.quiet = func() -> bool: return not combat.waves.is_empty()
	lamps_view.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(lamps_view)
	lamps_view.setup(great_lamps)
	glede_view = GledeView.new()
	glede_view.name = "GledeView"
	glede_view.me = storm_winds.me
	glede_view.swing = lamps_view.swing
	glede_view.tell = func(text: String) -> void: story.told.emit(text)
	add_child(glede_view)
	glede_view.setup(glede)
	combat_view.glede = glede_view


## S28-4: the great lamps of Underhaven, and the man who takes them.
func _setup_great_lamps() -> void:
	great_lamps.bodies = _player_bodies
	great_lamps.allow = storage.allow
	great_lamps.local_peer = heart.local_peer
	great_lamps.compass = compass
	great_lamps.bright = func(at: Vector3) -> bool: return deep_ground.is_wild(at) == false and Underhaven.exists() and at.y < Underhaven.FROM
	great_lamps.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.lamps.%s" % what)))
	great_lamps.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	glede.combat = combat
	glede.lamps = great_lamps
	glede.accessories = MultiplayerManager.accessories
	glede.bodies = _player_bodies
	glede.id_for = booklet._id_of
	glede.allow = storage.allow
	glede.local_peer = heart.local_peer
	combat.glede = glede
	glede.prize.connect(func(cap: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.glede.prize_cap" if cap else "ui.glede.prize"))
		if full:
			story.told.emit(Strings.t("ui.frost.full")))
	glede.setup(building, world_seed, 1 if edit_sync.is_host else 0)


## S27-1: Sandhallow: its storms, and how it looks.
func _setup_sand() -> void:
	sand.bodies = _player_bodies
	sand.me = storm_winds.me
	sand.level = combat.level
	sand.daylight = func() -> float: return 1.0 - PetBody.night
	sand.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.sand.%s" % what)))
	sand.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	if not Sandhallow.exists():
		return
	dunes.combat = combat
	dunes.skiffs = skiffs
	dunes.bodies = _player_bodies
	dunes.local_peer = heart.local_peer
	dunes.allow = storage.allow
	dunes.me = storm_winds.me
	dunes.seconds = sand.now
	dunes.level = combat.level
	combat.dunes = dunes
	sand.kept = dunes.kept
	building.fanned = func(peer: int, cell: Vector3i) -> void:
		var b := players.get_node_or_null(str(peer if peer != BuildingController.LOCAL_PLAYER_ID else heart.local_peer)) as Node3D
		if b != null and not combat.fight.foes.is_empty():
			SandFoes.puff(combat.fight, Vector3(cell) + Vector3.ONE * 0.5, b.global_position)
	dunes.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.dune.%s" % what)))
	dunes.won_trial.connect(func(i: int) -> void:
		if story.me.is_valid() and Sandhallow.near(world_seed, story.me.call()):
			story.told.emit(Strings.t("ui.dune.won_%d" % i))
			if dunes.won.size() == SandTrials.COUNT:
				story.told.emit(Strings.t("ui.dune.all")))
	dunes.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	gilt.combat = combat
	gilt.dunes = dunes
	gilt.skiffs = skiffs
	gilt.accessories = MultiplayerManager.accessories
	gilt.bodies = _player_bodies
	gilt.id_for = booklet._id_of
	gilt.allow = storage.allow
	gilt.me = storm_winds.me
	gilt.local_peer = heart.local_peer
	combat.gilt = gilt
	gilt.prize.connect(func(goggles: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.gilt.prize_goggles" if goggles else "ui.gilt.prize"))
		if full:
			story.told.emit(Strings.t("ui.frost.full")))
	gilt.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	spring.gilt = gilt
	spring.bodies = _player_bodies
	spring.allow = storage.allow
	spring.local_peer = heart.local_peer
	if generator != null:
		spring.forget = generator.forget
	spring.told.connect(func(what: String) -> void:
		if story.me.is_valid() and Sandhallow.near(world_seed, story.me.call()):
			story.told.emit(Strings.t("ui.spring.%s" % what))
			if what == "runs":
				story.told.emit(Strings.t("ui.spring.calm")))
	spring.opened.connect(pet_sync.forget_spots)  # (dunestilts live there now)
	spring.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	for p in Sandhallow.hidden(world_seed):
		structures.add_placement(p)
	if DisplayServer.get_name() == "headless":
		return
	sand_view = SandView.new()
	sand_view.name = "SandView"
	sand_view.camera = func() -> Camera3D: return get_viewport().get_camera_3d()
	sand_view.daylight = sand.daylight
	sand_view.sync = sand
	add_child(sand_view)
	sand_view.setup(world_seed)
	dune_view = DuneView.new()
	dune_view.name = "DuneView"
	dune_view.me = storm_winds.me
	dune_view.bodies = _player_bodies
	dune_view.holds = func() -> String: return _held_by_me()
	dune_view.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(dune_view)
	dune_view.setup(dunes)
	gilt_view = GiltView.new()
	gilt_view.name = "GiltView"
	gilt_view.me = storm_winds.me
	gilt_view.swing = dune_view.swing
	gilt_view.daylight = sand.daylight
	gilt_view.fights = combat_view
	add_child(gilt_view)
	gilt_view.setup(gilt)
	spring_view = SpringView.new()
	spring_view.name = "SpringView"
	spring_view.me = storm_winds.me
	spring_view.swing = dune_view.swing
	spring_view.quiet = gilt.is_on
	add_child(spring_view)
	spring_view.setup(spring)
	day_night.sand = func() -> Vector2: return sand_view.amounts


## S24-2: the four places round Bellhaven, and the hammers of its bell.
func _setup_tides(seconds: Callable) -> void:
	tides.combat = combat
	tides.bodies = _player_bodies
	tides.local_peer = heart.local_peer
	tides.allow = storage.allow
	tides.me = storm_winds.me
	tides.seconds = seconds
	combat.tides = tides
	var down := func() -> bool: return story.me.is_valid() and Bellhaven.deep_down(world_seed, story.me.call())
	tides.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.tide.%s" % what)))
	tides.won_place.connect(func(i: int) -> void:
		if down.call():
			story.told.emit(Strings.t("ui.tide.won_%d" % i))
			if tides.won.size() == DeepPlaces.COUNT:
				story.told.emit(Strings.t("ui.tide.all")))
	tides.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	salvor.combat = combat
	salvor.accessories = MultiplayerManager.accessories
	salvor.bodies = _player_bodies
	salvor.id_for = booklet._id_of
	salvor.local_peer = heart.local_peer
	combat.salvor = salvor
	tides.salvor = salvor
	salvor.prize.connect(func(helm: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.salvor.prize_helm" if helm else "ui.salvor.prize"))
		if full:
			story.told.emit(Strings.t("ui.tide.full"))
		if Hoarfell.exists():
			story.told.emit(Strings.t("ui.hoarfell.wind")))
	salvor.changed.connect(func() -> void:
		if _was_freed != salvor.beaten:
			_was_freed = salvor.beaten
			pet_sync.forget_spots())  # (S24-4: bellfins live there now)
	salvor.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	if DisplayServer.get_name() == "headless":
		return
	deep_places = DeepPlacesView.new()
	deep_places.name = "DeepPlacesView"
	deep_places.setup(tides)
	deep_places.me = storm_winds.me
	deep_places.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(deep_places)
	salvor_view = SalvorView.new()
	salvor_view.name = "SalvorView"
	salvor_view.me = storm_winds.me
	salvor_view.setup(salvor)
	add_child(salvor_view)


## S22-2: the crystal creatures there, and the weapons of light.
func _setup_combat() -> void:
	combat.local_peer = heart.local_peer
	combat.bodies = _player_bodies
	combat.level = func() -> String: return health.level
	combat.hurt = func(peer: int, points: int) -> void: health.hurt(peer, points, "crystal")
	combat.out_of_it = func(peer: int) -> bool: return subs.is_riding(peer) or health.daze_left.has(peer) or health.is_resting(peer) or heart.inside.has(peer)
	combat.other = shadows.arrow_strikes
	combat.arrow_ended.connect(func(at: Vector3) -> void: light_works.shine(at, LightWorks.ARROW_REACH))
	combat.id_for = booklet._id_of
	combat.accessories = MultiplayerManager.accessories
	combat.prize.connect(func(circlet: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.combat.prize_circlet" if circlet else "ui.combat.prize"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	combat.setup(building, world_seed, lightspire, 1 if edit_sync.is_host else 0)
	combat.knocked.connect(func(impulse: Vector3, _hurts: int) -> void: heart.knocked.emit(impulse))
	combat.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.combat.%s" % what)))
	combat_view = CombatView.new()
	combat_view.name = "CombatView"
	combat_view.setup(combat)
	combat_view.say = func(text: String) -> void: story.told.emit(text)
	combat_view.rides_free = func() -> bool: return gilt.is_on() and skiffs.is_riding(heart.local_peer)  # (S27-3: shooting from a sand skiff)
	add_child(combat_view)
	_setup_towers()


## S23-3: the wind towers of the Storm Isles.
func _setup_towers() -> void:
	storm.combat = combat
	storm.bodies = _player_bodies
	storm.local_peer = heart.local_peer
	storm.allow = storage.allow
	combat.storm = storm
	wright.storm = storm
	wright.combat = combat
	wright.planes = planes
	wright.building = building
	wright.accessories = MultiplayerManager.accessories
	wright.bodies = _player_bodies
	wright.id_for = booklet._id_of
	wright.local_peer = heart.local_peer
	wright.is_host = edit_sync.is_host
	storm.wright = wright
	combat.wright = wright
	wright.told.connect(func(what: String) -> void:
		if what == "beaten":
			story.told.emit(Strings.t("ui.storm.over")))
	wright.prize.connect(func(cloak: bool, full: bool) -> void:
		story.told.emit(Strings.t("ui.storm.prize_cloak" if cloak else "ui.storm.prize"))
		if full:
			story.told.emit(Strings.t("ui.storm.full")))
	storm.changed.connect(func() -> void:
		if _was_calm != storm.calm:
			_was_calm = storm.calm
			pet_sync.forget_spots())  # (S23-4: nimbucks live there now)
	storm.told.connect(func(what: String) -> void: story.told.emit(Strings.t("ui.storm.%s" % what)))
	storm.woke.connect(func(i: int) -> void:
		combat._on_woke(i)
		if story.me.is_valid() and StormIsles.here(world_seed, story.me.call()):
			story.told.emit(Strings.t("ui.storm.woke_%d" % i))
			if storm.turning.size() == StormTowers.TOWERS.size():
				story.told.emit(Strings.t("ui.storm.all")))
	storm.setup(building, world_seed, 1 if edit_sync.is_host else 0)
	var seconds := func() -> float:  # (nights pass faster; the wind keeps its beat)
		var clock := day_night.clock
		return clock.hour / 24.0 * clock.day_length_seconds / (clock.night_speed if clock.is_night(clock.hour) else 1.0)
	storm_winds.gale = func(at: Vector3) -> Vector3:
		if StormTowers.isle_of(world_seed, at) != StormTowers.BELLOWS or storm.turning.has(StormTowers.BELLOWS):
			return Vector3.ZERO
		var g := StormTowers.gust(seconds.call())
		if g < 0.05 or StormTowers.in_lee(world_seed, at, func(c: Vector3i) -> bool: return BuildingController.is_solid(building.block_at(c))):
			return Vector3.ZERO
		return StormTowers.wind_way(world_seed) * g * StormTowers.GUST
	_setup_tides(seconds)
	_setup_frost(seconds)
	_setup_sand()
	_setup_under()
	if DisplayServer.get_name() == "headless":
		return
	storm_towers = StormTowersView.new()
	storm_towers.name = "StormTowersView"
	storm_towers.setup(storm)
	storm_towers.me = storm_winds.me
	storm_towers.seconds = seconds
	storm_towers.strike = storm_view.strike
	storm_towers.swing = func() -> void:
		if hand_view != null:
			hand_view.swing_once()
	add_child(storm_towers)
	kites_view = StormKitesView.new()
	kites_view.name = "StormKitesView"
	kites_view.setup(wright)
	kites_view.me = storm_winds.me
	kites_view.swing = storm_towers.swing
	kites_view.kept = func() -> bool: return _is_resting(heart.local_peer)
	add_child(kites_view)
	var murals := StormMurals.new()
	murals.name = "StormMurals"
	murals.me = storm_winds.me
	murals.hour = func() -> float: return day_night.clock.hour
	murals.tell = func(text: String) -> void: story.told.emit(text)
	murals.setup(world_seed)
	add_child(murals)
	var chimes := WindChimes.new()
	chimes.name = "WindChimes"
	chimes.setup(building, func() -> float: return Weather.amount(world_seed, "rain", day_night.clock.day, day_night.clock.hour))
	add_child(chimes)


## S22-6: whether a player, a pet or a villager is in `cell`.
func _somebody_in(cell: Vector3i) -> bool:
	var box := AABB(Vector3(cell), Vector3.ONE).grow(0.3)
	var all: Array = _player_bodies().values().filter(func(b: Variant) -> bool: return b is Node3D and is_instance_valid(b)).map(func(b: Node3D) -> Vector3: return b.global_position)
	all.append_array(npc_sync.positions())
	for pet: PetSync.Pet in pet_sync.pets.values():
		if pet.body != null and pet.body.is_inside_tree():
			all.append(pet.body.global_position)
	return all.any(func(at: Vector3) -> bool: return box.has_point(at + Vector3(0, 0.1, 0)) or box.has_point(at + Vector3(0, 1.2, 0)))


## S23-4: what a weather vane says: what the sky will do next.
func read_vane() -> String:
	var made := wind_towers.weather_at((local_player as Node3D).global_position) if local_player != null else ""
	if made != "":
		return Strings.t("ui.vane.tower")
	var clock := day_night.clock
	var best := ""
	var least := 99999.0
	for kind: String in ["rain", "fog"]:
		var n := Weather.next(world_seed, kind, clock.day, clock.hour)
		var away := 99999.0 if n.is_empty() else (int(n.day) - clock.day) * 24.0 + float(n.from) - clock.hour
		if away < least:
			least = away
			best = kind
	if best == "":
		return Strings.t("ui.vane.clear")
	var until := "now" if least <= 0.0 else "soon" if least < 4.0 else "today" if clock.hour + least < 24.0 else "tomorrow" if clock.hour + least < 48.0 else "later"
	return Strings.t("ui.vane.%s" % until, {"what": Strings.t("ui.vane.%s" % best), "n": floori((clock.hour + least) / 24.0)})


func _setup_king() -> void:
	king.is_host = edit_sync.is_host
	king.local_peer = heart.local_peer
	king.world_seed = world_seed
	king.building = building
	king.structures = structures
	king.bodies = _player_bodies
	king.now = villages.now
	king.hardness = heart.hardness
	king.king_days = func() -> float: return Difficulty.king_days(health.level)
	king.hurt = heart.hurt
	king.id_for = booklet._id_of
	king.accessories = MultiplayerManager.accessories
	king.knocked.connect(func(impulse: Vector3) -> void: heart.knocked.emit(impulse))
	king.go.connect(func(at: Vector3, yaw: float) -> void: heart.go.emit(at, yaw))
	king.told.connect(func(what: String) -> void: story.told.emit(Strings.t("king.told.%s" % what)))
	king.prize.connect(func(crown: bool, full: bool) -> void:
		story.told.emit(Strings.t("king.prize_crown" if crown else "king.prize"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	king_view = KingView.new()
	king_view.name = "KingView"
	king_view.setup(king)
	king_view.bodies = _player_bodies
	add_child(king_view)


## S14-1: the Bell Thief's nights in the villages, and the bells there.
func _setup_thief() -> void:
	thief.is_host = edit_sync.is_host
	thief.local_peer = heart.local_peer
	thief.building = building
	thief.awake = func() -> Dictionary: return villages.awake.merged(towns.with_bells())
	thief.bodies = _player_bodies
	thief.now = villages.now
	thief.hardness = heart.hardness
	thief.thief_days = func() -> float: return Difficulty.thief_days(health.level)
	thief.busy = func() -> bool: return raids.raid != null or ship.fight != null or lantern.carrier != 0 or lantern.song != "" or not heart.inside.is_empty()
	thief.pushed.connect(func(impulse: Vector3) -> void: heart.knocked.emit(impulse))
	thief.told.connect(func(what: String) -> void:
		var near: bool = what == "dusk" or story.me.is_valid() and thief.awake.call().values().any(func(v: Dictionary) -> bool: return Vector3(v.origin).distance_to(story.me.call()) < ThiefSync.SEEN)
		if near and what != "" and Strings.has("thief.told.%s" % what):
			story.told.emit(Strings.t("thief.told.%s" % what)))
	thief.prize.connect(func(bell: bool, full: bool) -> void:
		story.told.emit(Strings.t("thief.prize_bell" if bell else "thief.prize"))
		if full:
			story.told.emit(Strings.t("thief.prize_full")))
	thief_view = ThiefView.new()
	thief_view.name = "ThiefView"
	thief_view.setup(thief)
	thief_view.bodies = _player_bodies
	thief_view.block_at = building.block_at
	add_child(thief_view)
	elements.rang.connect(func(at: Vector3) -> void: thief_view.chime(at, 1.6, 0.0))


## Whether something in `inv` gives light: a torch, a lantern, a lamp of any kind.
func _carries_light(inv: Inventory) -> bool:
	if inv == null:
		return false
	for i in inv.slot_count():
		var id := building.registry.block_id(str(inv.slot(i).get("item", "")))
		if id >= 0 and structures.light_data != null and structures.light_data.gives_light(id):
			return true
	return inv.count(CharmSync.LAMP) > 0 or CharmSync.glows(inv)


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
	var choir := VillageChoir.new()  # S8-5
	choir.name = "VillageChoir"
	choir.setup(lantern, npc_sync)
	choir.volume = func() -> float: return music.volume if music != null else 0.0
	tapes.others_play = choir.heard_here
	add_child(choir)


## HOST. Where NPC lines come from: the AI when config/secrets.cfg (or GEMINI_API_KEY) has a key,
## always falling back to each NPC's scripted lines. Every call goes through DialogueService.
func make_dialogue() -> DialogueService:
	_ai_transport = GeminiHttpTransport.new(self)  # (kept: a Callable alone does not keep it alive)
	var ai := GeminiProvider.from_config_file(SECRETS_PATH, Callable(_ai_transport, "send"))
	var service := DialogueService.new(ai if not ai.api_key.is_empty() else null)
	service.session_attempt_limit = AI_LINES_PER_SESSION
	print("World: NPC lines from %s" % ("the AI (scripted lines as fallback)" if service.primary != null else "scripted lines (no AI key)"))
	return service


## A new inventory holding data/starter_kit.json. Every player (host and guests) starts with one.
func _starter_inventory() -> Inventory:
	var inv := Inventory.new(registry)
	var data: Variant = JsonUtil.read_file(STARTER_KIT_PATH)
	if data is Dictionary and data.get("items") is Dictionary:
		for item in data["items"]:
			inv.add(str(item), JsonUtil.int_or(data["items"][item], 0))
	return inv


## S27-2: what the player here holds, or "".
func _held_by_me() -> String:
	var b := local_player.get_node_or_null("BlockInteractor") as BlockInteractor if is_instance_valid(local_player) else null
	return b.selected_item() if b != null else ""
