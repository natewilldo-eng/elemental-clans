class_name PetSync
extends Node
## The world's pets over the network (docs/EDIT_PROTOCOL.md). The HOST owns them: for each pet a
## PetBrain decides, its PetBody moves, and the result is sent out. Clients only draw them and ask to
## interact. Every pet has an ID ("p1", "p2", ...), a species (data/pets), a name, an owner (player
## ID, or none) and its own PetStateMachine, so each keeps the full recovery path: rest when hurt,
## find its way home when lost, spirit return. Never a permanent loss.
##
##   H -> C   pet_poses([[id, pos, yaw, pose, speed], ...])  POSE_HZ times a second, only the pets
##                                   within POSE_RANGE of that player (unreliable: the next one fixes a loss)
##   H -> C   pet_state(id, species, name, state, sitting, owner, wild, coat)  when a pet appears or changes, and
##                                   every pet to a player who joins. A new ID makes the pet appear.
##   H -> all pet_event(id, kind, player)   something to tell players ("lost", "claimed", ...);
##                                   `player` names who did it, or ""
##   C -> H   req_pet_interact(id, item)    E on a pet, holding `item` ("" or one of its species'
##                                   treats); the host checks the player is close and has the item
##   H -> C   pet_removed(id)             a wild creature faded out (nobody near its home)
##   C -> H   req_pet_command(id, command, arg)  from the Pets panel: follow, stay, home, rename, give,
##                                   accept, decline (see handle_command)
##   C -> H   req_pet_calm()              about once a second while the player stands near a patient
##                                   creature with nothing in hand (see handle_calm)
##   H -> C   pet_offer(id, from)         another player offers you their pet; answer with accept/decline
##   H -> C   pet_players([[peer, name], ...])  who is in the world (for giving a pet), on every join
##                                   and leave
##
## Claiming: give a pet nobody owns one of its treats and it becomes that player's, for good: treats
## from anyone else are enjoyed but change nothing. It follows its owner whenever they are in the
## world, and remembers them in the save by player ID (MultiplayerManager.players[..].id), so a player
## with the same name cannot take it, and renaming yourself keeps it. The owner's name is kept too,
## for showing whose pet it is. A Spike 2 save knows only the name: the first player to join with
## that name becomes the owner (see adopt_owner).
##
## Wild creatures (S3-6): WildSpawner places them from the seed, by biome. The host makes the ones
## whose home is within WILD_NEAR of a player and lets them fade out once every player is more than
## WILD_FAR away (they are part of the world, not saved). Their pet ID is their spot's key.
##
## Taming (S3-7): each species is won over its own way (PetSpecies.taming_method): a treat (food),
## standing still nearby with nothing in hand (patience), saying hello on different days (return), or
## games of fetch with a stick (fetch). PetTrust keeps the progress. A tamed creature becomes that
## player's pet: saved from then on, never lost, and its spot stays empty for good (tamed_keys). Each
## player looks after at most MAX_OWNED pets, names them (PetNames checks every name), tells them to
## follow, stay or go home, and can give one to another player who accepts it, or release it.
##
## Releasing (S5-31) never loses a pet: one from the wild lives where it was first met again, for anyone to win
## over, and gets its old name back when somebody does (freed). Biscuit, and any pet without a spot in the wild,
## waits in the starting meadow, nobody's.
##
## The world's first pet (Biscuit, made with every new world) is `first`; the single-pet properties
## below (cat, brain, state, owner_name, ...) are shortcuts to it, for the code from before there were
## many pets.
##
## Home: the cat bed placed most recently (data: block BlockLibrary.CAT_BED), else the spawn meadow.
## Saved with the world (WorldSaver `pets`): one dictionary per pet (see to_save).
## The world adds this node (named "PetSync") from its first frame and calls setup() later.

## Emitted on every peer with player-facing text (already translated) about a pet.
signal message(text: String)
## The local player tamed pet `id` and may name it (the Pets panel asks).
signal name_wanted(id: String)
## Another player offers the local player their pet `id`.
signal offer_received(id: String, from_name: String)
## HOST. S6-5, for PetCareSync: `peer` gave their or another's pet a treat; a game with a ball ended well.
signal treated(p: Pet, peer: int, item: String)
signal played(p: Pet, peer: int)

const POSE_HZ := 10.0
const POSES_AT_ONCE := 24  # (a message that has to be cut up is lost whole if one piece is)
## Pets further than this (blocks, along the ground) from a player send that player no poses.
const POSE_RANGE := 64.0
const INTERACT_REACH := 4.0
const HOST_REACH_SLACK := 1.5
## The species pets are when nothing says otherwise (Biscuit).
const DEFAULT_SPECIES := "cat"
## Longest owner name kept from a save.
const MAX_OWNER_NAME := 32
## Longest pet name (names are typed in from S3-7 on).
const MAX_PET_NAME := 24
## Most pets one world keeps (saves, spawns and clients all stop here).
const MAX_PETS := 128
## Wild creatures: made within WILD_NEAR of a player, faded out beyond WILD_FAR of every player,
## at most MAX_WILD at once, checked every WILD_CHECK_SECONDS.
const WILD_NEAR := 80.0
const WILD_FAR := 112.0
const MAX_WILD := 40
const WILD_CHECK_SECONDS := 1.0
## Most pets one player looks after.
const MAX_OWNED := 24
## S23-1: how many of them come along; the others live at home (PetYard).
const MAX_ACTIVE := 5
## Most names of released creatures remembered (the oldest is forgotten first; the creature itself is not).
const MAX_FREED := 512
## Patience: how near a player stands, and how little they may move between messages, to count.
const PATIENCE_RANGE := 6.0
const CALM_STILL := 0.4
## Fetch: how far past the creature the stick lands.
const FETCH_THROW := 7.0
## A pet further than this from its owner when they come back comes running to them.
const WELCOME_DISTANCE := 16.0
## ...a few seconds after they arrive, so their world has loaded and they see it.
const WELCOME_AFTER := 4.0
## So far above or below its person it does not look for the way itself.
const FAR_BELOW := 40.0
## Night creatures that love light gather by a lantern this near their home.
const LURE_RANGE := 14.0
## S3-14: cats curl up in cat beds. A free bed this near (blocks) when it has nothing to do: told to
## stay, or its person standing still (within STILL_MOVE) for STILL_SECONDS. It gets up when its person
## is further than BED_LEAVE_DISTANCE from the bed (unless told to stay), or calls it; after a call it
## does not look for a bed again for BED_CALLED_WAIT seconds.
const BED_REACH := 6.0
const BED_LEAVE_DISTANCE := 6.0
const STILL_SECONDS := 3.0
const STILL_MOVE := 0.6
const BED_LOOK_SECONDS := 0.5
const BED_CALLED_WAIT := 20.0
## S6-8: a pet house. While its person is within HOUSE_NEAR blocks of a player's bed (they are home), a pet settles in
## a free bed of its own up to HOUSE_PETS from that bed, instead of following them about indoors. It comes back
## when they go further than HOUSE_LEAVE, or call it; called, it stays with them until they next come home.
const HOUSE_NEAR := 16.0
const HOUSE_LEAVE := 22.0
const HOUSE_PETS := 26.0
const HOUSE_HIGH := 12


## One pet. On clients `brain` is null and the rest is what the host last sent.
class Pet:
	extends RefCounted
	var id := ""
	var species: PetSpecies
	var body: PetBody
	## HOST: its mind.
	var brain: PetBrain
	var pet_name := ""
	## Replicated: the state machine's state name and whether it was told to stay.
	var state := "following"
	var sitting := false
	## Replicated: the name of the player whose pet it is, or "" (nobody's yet).
	var owner_name := ""
	## HOST. The player ID of its owner, or "" (nobody's, or a Spike 2 claim known only by name).
	var owner_id := ""
	## HOST. Who it follows when its owner is not in the world (or it has none): the host at first,
	## then whoever last pressed E on it. If that player has gone too, it follows the nearest one.
	var leader_id := BuildingController.LOCAL_PLAYER_ID
	## HOST. Seconds until it next looks for a shore while in water (S4-6).
	var shore_left := 0.0
	## Until it next looks who is about; and the time it has not been seen to (nobody is near).
	var company_left := 0.0
	var owed := 0.0
	var calm := false  # it had nowhere to go when last asked
	## Wild: not anyone's, lives at brain.wild_home, not saved.
	var wild := false
	## The WildSpawner spot it came from ("" for pets that never were wild).
	var wild_key := ""
	## Which of its species' coats it wears (PetSpecies.coat); kept for good.
	var coat := 0
	## HOST. Who threw the stick it is fetching (0: none).
	var fetch_peer := 0
	## HOST. The stick landed in the water (S5-8).
	var fetch_wet := false
	## HOST. Its owner was away and it has been waiting for them.
	var waiting := false
	## HOST. Seconds since its owner came back (it greets them after WELCOME_AFTER).
	var back_for := 0.0
	## HOST. S3-14: the cat bed block it has chosen (Vector3i), or null; and its person keeping still.
	var bed: Variant = null
	var still_from: Variant = null
	var still_for := 0.0
	var bed_look_left := 0.0
	## HOST. S6-8: the players' bed (Vector3i) of the home it has settled at, or null; called away from there.
	var house: Variant = null
	var called_away := false
	## HOST. S6-5: how well it is looked after (null for wild creatures).
	var care: PetCare

	## HOST. S23-1: it lives at home (state "home") and is not taken along; and the pet post it lives at (Vector3i; null: there is none).
	var at_home := false
	var post: Variant = null

	func is_owned() -> bool:
		return owner_id != "" or owner_name != ""


## Every pet in the world: ID -> Pet, oldest first.
var pets: Dictionary = {}
## S5-14 (JeepSync). HOST. Callable(id) -> Transform3D if that pet rides in the jeep, else null; and
## Callable(peer) -> bool: that player rides, so their other pets wait where they are.
var rides: Callable
var is_riding: Callable
## S24-1. Callable(peer) -> bool: they are down in the deep sea, where no pet can follow: it waits where it is (Bellhaven). Optional.
var out_of_reach: Callable
## S6-5 (PetCareSync). HOST. Callable(pet, peer) -> bool: takes off what it wears before it is released (false: no room).
var undress: Callable
var building: BuildingController
var is_host := true
## HOST: Callable() -> Array of every player's position (Vector3).
var player_positions: Callable
## HOST, optional (S15-7): Callable() -> Array of Vector3: where the people who live in the world stand. Pets keep out of them.
var people: Callable
var _people_left := 0.0
const PEOPLE_SECONDS := 0.2
const PEOPLE_NEAR := 3.0
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Where pets rest when there is no bed: the spawn meadow.
var spawn_home := Vector3.ZERO
## HOST. Set by the world to have wild creatures (off in tests unless set).
var wild_enabled := false
var world_seed := 0
## HOST. Spots whose creature was tamed: they stay empty.
var tamed_keys: Dictionary = {}
## HOST. Creatures that were released: their spot's key -> the name they had (saved as `freed`).
var freed: Dictionary = {}
## HOST. How far players have got winning wild creatures over (saved with the world).
var trust := PetTrust.new()
## HOST. Callable() -> int: the day count (DayClock.day), for "return" taming. 0 if unset.
var day_now: Callable
## HOST. Pet ID -> {to: peer, from: peer, owner_id}: pets offered to another player, not yet answered.
var offers: Dictionary = {}
## HOST. S6-8: every bed for pets and for players: Vector3i -> true.
var _pet_beds: Dictionary = {}
var _player_beds: Dictionary = {}
## HOST. S3-14: cat bed block (Vector3i) -> the ID of the pet lying in it (one pet per bed).
var bed_claims: Dictionary = {}
## Callable() -> String: the item the local player holds ("" for nothing), and Callable() -> Node3D:
## the local player's body. Used to tell the host when this player waits patiently (req_pet_calm).
var local_hand: Callable
var local_body: Callable
## Where a brand-new world's cat appears, from spawn_home (the world puts it in view of new players).
var new_cat_offset := Vector3(1.5, 0.5, 1.5)

# --- The first pet (Biscuit): shortcuts for single-pet code ---
var first: Pet:
	get:
		return pets.values()[0] if not pets.is_empty() else null
var cat: PetBody:
	get:
		return first.body if first != null else null
var brain: PetBrain:
	get:
		return first.brain if first != null else null
var species: PetSpecies:
	get:
		return first.species if first != null else PetSpecies.load_id(DEFAULT_SPECIES)
var pet_name: String:
	get:
		return first.pet_name if first != null else ""
var state: String:
	get:
		return first.state if first != null else "following"
var sitting: bool:
	get:
		return first.sitting if first != null else false
var owner_name: String:
	get:
		return first.owner_name if first != null else ""
	set(v):
		if first != null:
			first.owner_name = v
var owner_id: String:
	get:
		return first.owner_id if first != null else ""
	set(v):
		if first != null:
			first.owner_id = v
var leader_id: int:
	get:
		return first.leader_id if first != null else BuildingController.LOCAL_PLAYER_ID
	set(v):
		if first != null:
			first.leader_id = v

var _terrain: VoxelTerrain
var _is_set_up := false
var _next_number := 1
var _pose_left := 0.0
var _wild_check_left := 0.0
var _calm_at: Dictionary = {}  # HOST: peer -> {time, pos} of their last patience message
var _calm_left := 0.0
var _players_here: Array = []  # CLIENT: [[peer, name], ...] from pet_players
var _early_poses: Dictionary = {}  # CLIENT: pet ID -> its latest pose, for pets not made yet
var _lanterns: Dictionary = {}  # HOST: Vector3i -> true, every placed lantern (lures night creatures)
## HOST. S23-1: every pet post: Vector3i -> true.
var _posts: Dictionary = {}
var _species_by_biome: Dictionary = {}
var _known_spots: Dictionary = {}  # HOST. WildSpawner.spots_near's memory (looking again took 5 ms a player, every second)
## HOST. True in a real world: which wild creatures live in new land is worked out on a worker thread (S6-7: up to 40 ms at once
## while driving), so they come a moment later. Off (tests): at once.
var look_aside := false
var _wild_frame := -1
var _spots_task := -1
var _spots_found: Dictionary = {}  # the worker thread's until its task is done
var _pending: Array = []  # [method, args] that arrived before setup()
static var _species_cache: Dictionary = {}


## Creates the pets. `saved`: pet dictionaries from a save (WorldSaver.pets_from), one dictionary
## (WorldSaver.pet_from), or empty for a new world: its cat beside the spawn. `terrain` may be null
## (tests). `host_mode`: 1 host, 0 client, -1 from the peer. Clients make pets as the host sends them.
## HOST, S24-4. Callable(p: Pet, seconds) -> bool: it goes along with its person some other way, and has been moved. Optional (FinSync).
var along: Callable


func setup(p_building: BuildingController, p_spawn_home: Vector3, terrain: VoxelTerrain, host_mode: int = -1, saved: Variant = {}) -> void:
	building = p_building
	spawn_home = p_spawn_home
	_terrain = terrain
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	_is_set_up = true
	_list_looks()
	if is_host:
		var list: Array = []
		if saved is Array:
			list = (saved as Array).filter(func(d: Variant) -> bool: return d is Dictionary)
		elif saved is Dictionary and not (saved as Dictionary).is_empty():
			list = [saved]
		if list.is_empty():
			list = [{}]  # a new world: its cat
		for key in building.edit_log.chunk_keys():
			var edits: Dictionary = building.edit_log.chunk_edits(key)
			for pos: Vector3i in edits:
				_note_bed(pos, int(edits[pos]))
				if int(edits[pos]) in [BlockLibrary.LANTERN, BlockLibrary.SUNRISE_LANTERN]:
					_lanterns[pos] = true
		for d: Dictionary in list.slice(0, MAX_PETS):
			_add_host_pet(d)
		for p: Pet in pets.values():
			if p.wild_key != "":
				tamed_keys[p.wild_key] = true
		building.edit_applied.connect(_on_edit)
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_left.connect(func(id: int) -> void:
				_forget_peer(id)
				_send_players())
			mm.peer_joined.connect(func(id: int, _n: String) -> void:
				adopt_owner(id)
				_send_players()
				for p: Pet in pets.values():
					_send_state(id, p))
		adopt_owner(BuildingController.LOCAL_PLAYER_ID)  # the host is in the world from the start
	for p: Array in _pending:
		callv(p[0], p[1])
	_pending = []


## The species `species_id` (data/pets), or the cat for an unknown one. Loaded once.
static func species_for(species_id: String) -> PetSpecies:
	if _species_cache.is_empty():
		_species_cache = PetSpecies.load_all()
	return _species_cache.get(species_id, _species_cache.get(DEFAULT_SPECIES, PetSpecies.new()))


## HOST. A new pet of `species_id` at `pos`, nobody's yet, following the host. Returns it, or null when
## the world has MAX_PETS pets already (wild creatures do not count). (The /pets debug command.)
func spawn_pet(species_id: String, pos: Vector3, p_name: String = "") -> Pet:
	if not is_host or pet_count() >= MAX_PETS:
		return null
	var p := _add_host_pet({"species": species_id, "name": p_name})
	p.body.global_position = pos
	_sync_state(p, true)
	return p


func _physics_process(delta: float) -> void:
	if not is_host or not _is_set_up:
		return
	var players: Array = player_positions.call() if player_positions.is_valid() else []
	_pack_left -= delta
	_people_left -= delta
	if _people_left <= 0.0:
		_people_left = PEOPLE_SECONDS
		_look_for_people()
	var turns := CALM_TURNS
	for p: Pet in pets.values():
		p.company_left -= delta
		# S18-1: with nobody anywhere near (its land is not even loaded) it is seen to a few times a second only.
		p.owed += delta
		var here := p.body.global_position
		if (p.calm or p.body.is_held()) and p.owed < CALM_SECONDS and p.body.is_still():
			continue  # it stands, sits or lies there: it need not think sixty times a second
		if p.calm and p.owed < CALM_SECONDS * 3.0 and p.body.is_still():  # (S26-1: nor all of them in the same step)
			if turns <= 0:
				continue
			turns -= 1
		if p.owed < FAR_SECONDS and not players.is_empty() and players.all(func(at: Vector3) -> bool: return at.distance_squared_to(here) > FAR_AWAY * FAR_AWAY):
			continue
		var step := p.owed
		p.owed = 0.0
		if not p.wild and rides.is_valid() and rides.call(p.id) != null:
			p.waiting = false  # JeepSync keeps it in its seat
			continue
		if p.at_home:
			_home_step(p, players, step)
			continue
		if along.is_valid() and along.call(p, step):
			p.waiting = false  # it swims beside its person (FinSync)
			p.calm = false
			_sync_state(p)
			continue
		if owner_away(p) or (not p.wild and is_riding.is_valid() and is_riding.call(leader_peer_of(p))) or (not p.wild and out_of_reach.is_valid() and out_of_reach.call(leader_peer_of(p))):
			# Its owner is not in the world, or off in the jeep: it waits where it is (never lost) until they come back.
			p.waiting = true
			p.back_for = 0.0
			_water_step(p, null, step)
			_company_step(p)
			var stay := p.brain.decide(p.body.global_position, [], step, null)
			p.body.move_step(stay, step)
			p.calm = stay.target == null and stay.teleport == null and not stay.get("place") is Vector3
			_sync_state(p)
			continue
		var leader_peer := p.fetch_peer if p.fetch_peer != 0 else leader_peer_of(p)
		var leader_body: Node3D = player_for.call(leader_peer) if player_for.is_valid() else null
		if not p.wild and leader_body != null and not p.waiting and not p.brain.sitting and parted(leader_body.global_position, p.body.global_position):
			p.waiting = true  # S28-1: its person went down into Underhaven, or came up again: it comes after them
			p.back_for = 0.0
		if p.waiting and leader_body != null:
			p.back_for += step
			if p.back_for >= WELCOME_AFTER:  # their world has had time to load
				_welcome_back(p, leader_peer, leader_body)
		_bed_step(p, leader_body, step)
		_water_step(p, leader_body.global_position if leader_body != null else null, step)
		_company_step(p)
		var order := p.brain.decide(p.body.global_position, players, step,
			leader_body.global_position if leader_body != null else null)
		p.body.move_step(order, step)
		p.calm = order.target == null and order.teleport == null and not order.get("place") is Vector3
		_sync_state(p)
	if wild_enabled:
		_wild_check_left -= delta
		if _wild_check_left <= 0.0 and _wild_frame != Engine.get_process_frames():
			_wild_frame = Engine.get_process_frames()  # (a slow frame has several physics steps)
			_wild_check_left = WILD_CHECK_SECONDS
			update_wild(players)
	_pose_left -= delta
	if _pose_left <= 0.0:
		_pose_left = 1.0 / POSE_HZ
		for id in _clients():
			var near := poses_near(id)
			for from in range(0, near.size(), POSES_AT_ONCE):
				_send(id, &"pet_poses", [near.slice(from, from + POSES_AT_ONCE)])


## Tells every creature who stands near it.
func _look_for_people() -> void:
	var all: Array = people.call() if people.is_valid() else []
	for p: Pet in pets.values():
		if p.brain != null and p.body != null:
			var here := p.body.global_position
			p.brain.people = all.filter(func(at: Vector3) -> bool: return at.distance_squared_to(here) < PEOPLE_NEAR * PEOPLE_NEAR)


## Tells `p` about the other pets near by, so each keeps its own place and habits (PetBrain.company).
func _company_step(p: Pet) -> void:
	if p.company_left > 0.0:
		return
	p.company_left = COMPANY_SECONDS * randf_range(0.8, 1.2)  # (so that they do not all look about in the same step)
	p.brain.company = []
	if not p.brain.stands_at.is_valid():
		p.brain.stands_at = p.body.stands_at
	if p.wild:
		return
	var leader := leader_peer_of(p)
	var place := 0
	var following := 0
	if _pack_left <= 0.0:
		_pack_left = COMPANY_SECONDS
		_find_pack()
	var here := p.body.global_position
	for o: Array in _pack:
		var q: Pet = o[0]
		var together: bool = o[1] == leader and o[2] == p.at_home
		if q == p:
			place = following
		if together:
			following += 1
		if q != p and o[3] and here.distance_squared_to(o[4]) < 256.0:
			p.brain.company.append({"pos": o[4], "habit": q.brain.habit if together else ""})
	p.brain.side = TAU * place / maxf(following, 1.0) + 0.6
	p.brain.temperament = p.species.temperament


## S26-1: everybody's pets, as each of them needs to know of the others: [pet, its leader, at home, to be seen, where]. Found once for all
## of them: with fourteen pets and forty creatures it took up to 13 ms when each looked for itself.
var _pack: Array = []
var _pack_left := 0.0


func _find_pack() -> void:
	_pack.clear()
	for q: Pet in pets.values():
		if not q.wild and q.body != null:
			_pack.append([q, leader_peer_of(q), q.at_home, q.body.visible and q.brain != null and not (rides.is_valid() and rides.call(q.id) != null), q.body.global_position])


## Pets that are not wild.
func pet_count() -> int:
	return pets.values().filter(func(p: Pet) -> bool: return not p.wild).size()


## Wild creatures in the world now.
func wild_count() -> int:
	return pets.size() - pet_count()


## A pet looks about for the others this often; and one further than FAR_AWAY from everybody is seen to this often.
const COMPANY_SECONDS := 0.2
const CALM_SECONDS := 0.06
## How many of those that stand about think in one step; the others wait for the next one.
const CALM_TURNS := 6
const FAR_SECONDS := 0.2
const FAR_AWAY := 130.0


## HOST. Makes the wild creatures whose home is within WILD_NEAR of a player in `players` (positions)
## and fades out those more than WILD_FAR from every player. Returns [made, faded].
func update_wild(players: Array) -> Array:
	if not is_host:
		return [0, 0]
	var living := _living()
	var faded := 0
	for p: Pet in pets.values():
		if not p.wild:
			continue
		var home_at: Vector3 = p.brain.wild_home
		if players.all(func(at: Vector3) -> bool: return Vector2(at.x - home_at.x, at.z - home_at.z).length() > WILD_FAR or parted(at, home_at)):
			remove_pet(p.id)
			faded += 1
	for p: Pet in pets.values():
		if p.wild and p.species.drawn_to_light:
			p.brain.lure = lantern_near(p.brain.wild_home) if PetBody.night > 0.5 else null
	var made := 0
	if look_aside and not _regions_ready(players, living):
		return [0, faded]
	for at: Vector3 in players:
		for spot: Dictionary in WildSpawner.spots_near(world_seed, at, WILD_NEAR, living, _known_spots):
			if wild_count() >= MAX_WILD:
				return [made, faded]
			if not pets.has(spot.key) and not tamed_keys.has(spot.key) and not parted(at, spot.pos):
				if look_aside and made >= 1:  # one at a time: making a body takes a few milliseconds
					_wild_check_left = 0.0
					return [made, faded]
				_add_wild(spot)
				made += 1
	return [made, faded]


## True if every region near `players` is known. If not, has them worked out on a worker thread, to be ready by a later check.
func _regions_ready(players: Array, living: Dictionary) -> bool:
	if _spots_task >= 0:
		if not WorkerThreadPool.is_task_completed(_spots_task):
			return false
		_end_spots_task()
	var ask: Array[Vector2i] = []
	for at: Vector3 in players:
		for r in WildSpawner.unknown_near(at, WILD_NEAR, _known_spots):
			if not ask.has(r):
				ask.append(r)
	if ask.is_empty():
		return true
	if _known_spots.size() + ask.size() >= WildSpawner.MAX_KNOWN:
		_known_spots.clear()
		return false
	var into := {}
	_spots_found = into
	var s := world_seed
	_spots_task = WorkerThreadPool.add_task(func() -> void:
		for r in ask:
			into[r] = WildSpawner.spots_in_region(s, r.x, r.y, living), false, "wild creatures")
	return false


func _end_spots_task() -> void:
	if _spots_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_spots_task)
		_spots_task = -1
		_known_spots.merge(_spots_found)
		_spots_found = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_end_spots_task()  # (nothing may be left running when the game closes)


## HOST. Where creatures live has changed (the great spire burns, S22-5): look again.
func forget_spots() -> void:
	_end_spots_task()
	_known_spots.clear()


## A creature called `species` that follows `peer` and is near them (S22-5).
func has_beside(peer: int, species: String, reach: float) -> bool:
	var body: Node3D = player_for.call(peer) if player_for.is_valid() else null
	if body == null or not is_instance_valid(body):
		return false
	for p: Pet in pets.values():
		if not p.wild and p.species.id == species and leader_peer_of(p) == peer and p.body != null and p.body.global_position.distance_to(body.global_position) < reach:
			return true
	return false


## S28-5: whether anybody's pet of this `species` is within `reach` of `at`, not hidden away somewhere.
func tame_near(at: Vector3, species: String, reach: float) -> bool:
	for p: Pet in pets.values():
		if not p.wild and p.species.id == species and p.body != null and p.body.visible and p.body.global_position.distance_to(at) < reach:
			return true
	return false


## Which species live in which biome (WildSpawner.by_biome), worked out once.
func _living() -> Dictionary:
	if _species_by_biome.is_empty():
		var all := {}
		for id: String in PetSpecies.load_all():
			all[id] = species_for(id)
		_species_by_biome = WildSpawner.by_biome(all)
	return _species_by_biome


## HOST. Where a night creature living at `home` would gather: beside the nearest lantern within
## LURE_RANGE blocks, or null.
func lantern_near(home: Vector3) -> Variant:
	var best: Variant = null
	var best_d := LURE_RANGE
	for pos: Vector3i in _lanterns:
		var d := Vector3(pos).distance_to(home)
		if d < best_d:
			best_d = d
			best = Vector3(pos) + Vector3(0.5, 0.0, 0.5)
	return best


## Every pet that is not wild, one line each (id, name, species, owner, state), then how many wild
## creatures are about: the /pets debug command. At most `max_lines` pet lines.
func roster_text(max_lines: int = 20) -> String:
	var lines: Array[String] = []
	var tame := pets.values().filter(func(p: Pet) -> bool: return not p.wild)
	for p: Pet in tame.slice(0, max_lines):
		var state := PetsPanel.state_text(p.state, p.sitting)
		lines.append(Strings.t("debug.pets_line", {"id": p.id, "name": p.pet_name, "species": Strings.t(p.species.name_key),
			"owner": p.owner_name if p.owner_name != "" else Strings.t("debug.pets_nobody"), "state": state}))
	if tame.size() > max_lines:
		lines.append(Strings.t("debug.pets_more", {"count": tame.size() - max_lines}))
	lines.append(Strings.t("debug.pets", {"total": tame.size(), "wild": wild_count()}))
	return "\n".join(lines)


## HOST. Tames the nearest wild creature within `reach` blocks of `at` for player `peer`, as if they
## had won it over (the limit of MAX_OWNED still applies): the /tamepet debug command. Returns
## {result: "claimed", "full" or "none", pet: Pet or null}.
func tame_nearest(peer: int, at: Vector3, reach: float = 12.0) -> Dictionary:
	var best: Pet = null
	for p: Pet in pets.values():
		if p.wild and p.body.global_position.distance_to(at) <= reach and \
				(best == null or p.body.global_position.distance_to(at) < best.body.global_position.distance_to(at)):
			best = p
	if best == null:
		return {"result": "none", "pet": null}
	return {"result": _tame(best, peer), "pet": best}


## HOST. Takes pet `id` out of the world (a wild creature fading out; owned pets are never removed).
func remove_pet(id: String) -> void:
	var p: Pet = pets.get(id)
	if p == null or not p.wild:
		return
	pets.erase(id)
	p.body.queue_free()
	for c: Dictionary in p.brain.event.get_connections():  # (they hold on to it, and it to them: it would never be freed)
		p.brain.event.disconnect(c.callable)
	for peer in _clients():
		_send(peer, &"pet_removed", [id])


## HOST. [[id, pos, yaw, pose, speed], ...] for the pets within POSE_RANGE of player `peer` (none if
## they have no body yet).
func poses_near(peer: int) -> Array:
	var b: Node3D = player_for.call(peer) if player_for.is_valid() else null
	var out: Array = []
	if b == null:
		return out
	var at := Vector2(b.global_position.x, b.global_position.z)
	for p: Pet in pets.values():
		var pos := p.body.global_position
		if Vector2(pos.x, pos.z).distance_to(at) <= POSE_RANGE:
			out.append([p.id, pos, p.body.rotation.y, p.body.pose, Vector2(p.body.velocity.x, p.body.velocity.z).length()])
	return out


## The nearest pet the camera is pointing at within INTERACT_REACH, else {}. `blocked` as in
## StructureSync.spot_in_view. {"type": "cat", "key": the pet's ID, "distance"}.
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	for p: Pet in pets.values():
		if not p.body.visible:
			continue
		var center := p.body.global_position + Vector3(0, 0.3 * p.species.size, 0)
		var v := center - from
		var d := v.dot(forward)
		if d < 0.0 or d > INTERACT_REACH or (v - forward * d).length() > 0.7 * maxf(p.species.size, 1.0):
			continue
		if not best.is_empty() and d >= float(best.distance):
			continue
		if blocked.is_valid() and blocked.call(from, center):
			continue
		best = {"type": "cat", "key": p.id, "distance": d}
	return best


## The pet with ID `id`, or null.
func pet(id: String) -> Pet:
	return pets.get(id)


## The local player pressed E on pet `id` (the first pet if ""), holding `held_item` (the selected
## hotbar item; one of its species' treats is given to it, a stick thrown for a fetch-loving one,
## anything else is ignored).
func request_interact(held_item: String = "", id: String = "") -> void:
	var p: Pet = pets.get(id) if id != "" else first
	if p == null:
		return
	var item := held_item if held_item in p.species.treats or held_item == "stick" and p.species.taming_method == "fetch" else ""
	if is_host:
		handle_interact(BuildingController.LOCAL_PLAYER_ID, item, p.id)
	else:
		_send(1, &"req_pet_interact", [p.id, item])


## HOST. The peer the first pet follows now (see leader_peer_of).
func leader_peer() -> int:
	return leader_peer_of(first) if first != null else BuildingController.LOCAL_PLAYER_ID


## HOST. Whether pet `p` has an owner (by player ID) who is not in the world now. Such a pet waits
## where it is instead of following someone else, so its owner finds it on coming back.
func owner_away(p: Pet) -> bool:
	if p.wild or p.owner_id == "":
		return false
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm != null and mm.peer_with_id(p.owner_id) == 0


## S28-1: one of them is down in Underhaven and the other is not. (Not simply high above: somebody in a plane is no reason to come.)
static func parted(a: Vector3, b: Vector3) -> bool:
	return (a.y < Underhaven.FROM) != (b.y < Underhaven.FROM) and absf(a.y - b.y) > FAR_BELOW


## HOST. Pet `p` waited for its owner, who is back (at `owner_body`): if they are far off, it comes
## running (appears beside them with the spirit glow) and says hello.
func _welcome_back(p: Pet, peer: int, owner_body: Node3D) -> void:
	p.waiting = false
	if p.brain.machine.state == PetStateMachine.State.LOST:
		return  # it is finding its way home and will turn up
	if p.body.global_position.distance_to(owner_body.global_position) > WELCOME_DISTANCE:
		p.body.global_position = owner_body.global_position + Vector3(1.5, 0.5, 1.0)
		p.body.set_down()
		p.body.spirit_glow()
	p.brain.sitting = false
	_sync_state(p, true)
	_event_to(peer, p, "welcome")


## A fall can hurt a pet, but not among the Storm Isles: the wind sets it down softly.
func _landed(p: Pet, height: float) -> void:
	var at := p.body.global_position
	if not StormIsles.under(world_seed, at):
		p.brain.on_landed(height)


## HOST. S23-2: `p` is beside its person at `at` (the wind brought it over).
func bring_beside(p: Pet, at: Vector3) -> void:
	p.body.global_position = at + Vector3(0.9, 0.3, 0.7)
	p.body.set_down()
	p.body.spirit_glow()
	p.calm = false


## HOST. The peer pet `p` follows now: its owner if they are in the world, else its leader_id.
func leader_peer_of(p: Pet) -> int:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and p.owner_id != "":
		var peer: int = mm.peer_with_id(p.owner_id)
		if peer != 0:
			return peer
	return p.leader_id


## HOST. `peer` joined (or the world started with them in it). For every pet they own, their current
## name is shown from now on. A pet claimed in Spike 2 (a name, no ID) whose owner's name matches
## becomes theirs by ID. Returns true if anything changed.
func adopt_owner(peer: int) -> bool:
	var p_id := _player_id(peer)
	if p_id == "" or not is_host:
		return false
	var n := _player_name(peer)
	var changed := false
	for p: Pet in pets.values():
		if p.owner_id == "" and p.owner_name != "" and n == p.owner_name:
			p.owner_id = p_id
		elif p.owner_id != p_id or n == p.owner_name:
			continue
		p.owner_name = n
		_sync_state(p, true)
		changed = true
	return changed


## HOST. `sender` pressed E on pet `id` (the first pet if ""), holding `item` ("" , one of its treats,
## or "stick"). Returns what happened ("stay", "follow", "comfort", "claimed", "treat" (already
## theirs), "visit", "thrown") or why not: "shy" (wild: this is not how it is won over), "full" (they
## have MAX_OWNED pets), "busy" (already fetching), "too_far", "away", "no_player", "no_item",
## "no_pet".
func handle_interact(sender: int, item: String = "", id: String = "") -> String:
	var p: Pet = pets.get(id) if id != "" else first
	if p == null or p.brain == null:
		return "no_pet"
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return "no_player"
	if not p.body.visible:
		return "away"
	if (body.global_position + Vector3(0, 1, 0)).distance_to(p.body.global_position) > INTERACT_REACH + HOST_REACH_SLACK:
		return "too_far"
	if p.wild:
		return _win_over(p, sender, item)
	if item in p.species.treats:
		return _give_treat(p, sender, item)
	if item != "":
		return "no_item"
	if p.brain.state_name() == "home":
		return handle_command(sender, p.id, "follow")  # (its own person asks it along)
	var what := p.brain.interact()
	if what == "follow":
		leave_bed(p, true)
	if what != "":
		p.leader_id = sender  # it follows whoever looked after it last
	_sync_state(p)
	if what != "":
		_event_all(p, what, _player_name(sender))
	return what if what != "" else "away"


## HOST. E on a wild creature: each species is won over its own way (PetSpecies.taming_method).
func _win_over(p: Pet, sender: int, item: String) -> String:
	var method := p.species.taming_method
	if method == "food" and item in p.species.treats:
		return _give_treat(p, sender, item)
	if method == "fetch" and item == "stick":
		return _throw_stick(p, sender)
	if item != "" and not (item in p.species.treats or item == "stick"):
		return "no_item"
	if method == "return" and item == "":
		var needed := taming_needs(p, sender)
		var before := trust.amount(p.wild_key, _trust_id(sender), method, needed)
		var days := trust.add_visit(p.wild_key, _trust_id(sender), day_now.call() if day_now.is_valid() else 0)
		if days >= needed:
			return _tame(p, sender)
		var again := is_equal_approx(before, trust.amount(p.wild_key, _trust_id(sender), method, needed))
		_event_to(sender, p, "visit_again" if again else "visit")
		return "visit"
	_event_to(sender, p, "shy" if method == "food" else "hint_" + method)
	return "shy"


## HOST. `sender` gives pet `p` a treat: it is used up and the pet is comforted. If it is nobody's
## yet it becomes theirs ("claimed", if they have room: else "full" and the treat is kept); a claimed
## pet stays its owner's for good ("treat").
func _give_treat(p: Pet, sender: int, item: String) -> String:
	var inv: Inventory = building.inventories.get(sender)
	if not item in p.species.treats or inv == null or inv.count(item) < 1:
		return "no_item"
	if not p.is_owned() and not has_room(sender):
		_event_to(sender, p, "full")
		return "full"
	inv.remove(item, 1)
	if item == Bucket.FULL:  # (S27-4: it drinks, and the bucket stays)
		inv.add(Bucket.EMPTY, 1)
	p.brain.machine.heal(PetBrain.COMFORT_HEAL)
	if not p.is_owned():
		var won := _tame(p, sender)
		treated.emit(p, sender, item)
		return won
	treated.emit(p, sender, item)
	_sync_state(p, true)
	_event_all(p, "treat", _player_name(sender))
	return "treat"


## HOST. Pet `p` becomes `sender`'s ("claimed"), if they have room ("full" if not). A wild creature
## becomes a pet: saved from now on, never lost, and its spot in the wild stays empty. The new owner
## is asked to name it.
func _tame(p: Pet, sender: int) -> String:
	if not has_room(sender):
		_event_to(sender, p, "full")
		return "full"
	var who := _player_name(sender)
	p.owner_name = who
	p.owner_id = _player_id(sender)
	p.leader_id = sender
	p.at_home = false
	p.brain.yard = null
	if p.wild:
		p.wild = false
		p.care = PetCare.new()
		p.brain.wild_home = null
		p.brain.stop_fetch()
		p.fetch_peer = 0
		tamed_keys[p.wild_key] = true
		trust.forget(p.wild_key)
		if freed.has(p.wild_key):
			p.pet_name = freed[p.wild_key]  # it remembers
			freed.erase(p.wild_key)
	var no_more := active_count(sender) > MAX_ACTIVE
	if no_more:
		_settle(p, sender)
	_sync_state(p, true)
	_event_all(p, "claimed", who)
	if no_more:
		_event_to(sender, p, "claimed_home")
	_event_to(sender, p, "name_it")
	return "claimed"


## HOST. `sender` throws a stick for fetch-loving creature `p`: it runs past where it stands, away from
## them, and brings it back (a "fetched" brain event; see _on_brain_event). The stick is not used up.
func _throw_stick(p: Pet, sender: int) -> String:
	var inv: Inventory = building.inventories.get(sender)
	if inv == null or inv.count("stick") < 1:
		return "no_item"
	if p.brain.is_fetching():
		return "busy"
	var thrower: Node3D = player_for.call(sender)
	var dir := p.body.global_position - thrower.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var to := p.body.global_position + dir * FETCH_THROW
	var wet: Variant = p.body.water_near(to) if p.species.swims else null
	p.fetch_wet = wet is Vector3
	p.brain.start_fetch(wet if wet is Vector3 else to, p.fetch_wet)
	p.fetch_peer = sender
	_event_to(sender, p, "thrown_wet" if p.fetch_wet else "thrown")
	return "thrown"


## HOST. S6-5: `sender` throws a ball for pet `p` (anybody's): it fetches it as a wild one does a stick. False if it is
## already after one, or not up to it.
func throw_ball(p: Pet, sender: int) -> bool:
	if p.wild or p.brain.is_fetching() or p.brain.machine.state != PetStateMachine.State.FOLLOWING:
		return false
	var thrower: Node3D = player_for.call(sender)
	leave_bed(p, true)
	p.brain.errand = null
	p.brain.start_fetch(_throw_to(p, thrower), false)
	p.fetch_peer = sender
	return true


## Where something thrown past `p` by `thrower` lands: on ground it can stand on, nearer if need be.
func _throw_to(p: Pet, thrower: Node3D) -> Vector3:
	var dir := (p.body.global_position - thrower.global_position) * Vector3(1, 0, 1)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	for turn: float in [0.0, 0.7, -0.7, 1.5, -1.5]:
		for far: float in [FETCH_THROW, 4.5, 2.5]:
			var to := p.body.global_position + dir.rotated(Vector3.UP, turn) * far
			if p.body.stands_at(to) and not p.body.water_at(to):
				return to
	return p.body.global_position


## HOST. `sender` (with nothing in hand, says their game) has been standing near patient creatures:
## every patience creature within PATIENCE_RANGE counts the time since their last message if they
## have hardly moved. `now`: seconds (tests pass it; else the clock). Returns the creatures tamed.
func handle_calm(sender: int, now: float = -1.0) -> int:
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		return 0
	if now < 0.0:
		now = Time.get_ticks_msec() / 1000.0
	var last: Dictionary = _calm_at.get(sender, {})
	if not last.is_empty() and now - float(last.time) < 0.5:
		return 0  # too often
	_calm_at[sender] = {"time": now, "pos": body.global_position}
	if last.is_empty() or body.global_position.distance_to(last.pos) > CALM_STILL:
		return 0  # just arrived, or moving: patience starts now
	var dt := now - float(last.time)
	var tamed := 0
	for p: Pet in pets.values():
		if not p.wild or p.species.taming_method != "patience":
			continue
		if body.global_position.distance_to(p.body.global_position) > PATIENCE_RANGE:
			continue
		var needed := taming_needs(p, sender)
		var before := trust.amount(p.wild_key, _trust_id(sender), "patience", needed)
		trust.add_calm(p.wild_key, _trust_id(sender), dt)
		var after := trust.amount(p.wild_key, _trust_id(sender), "patience", needed)
		if after >= 1.0:
			if _tame(p, sender) == "claimed":
				tamed += 1
		elif before < 0.5 and after >= 0.5:
			_event_to(sender, p, "patience_half")
	return tamed


## HOST. How many pets the player at `peer` looks after.
func owned_count(peer: int) -> int:
	return pets_of(peer).size()


## HOST. How many of them come along: all that do not live at home.
func active_count(peer: int) -> int:
	return pets_of(peer).filter(func(p: Pet) -> bool: return not p.at_home).size()


## HOST. The pets (not wild) the player at `peer` looks after.
func pets_of(peer: int) -> Array:
	var pid := _player_id(peer)
	var who := _player_name(peer)
	return pets.values().filter(func(p: Pet) -> bool:
		return not p.wild and (p.owner_id == pid if pid != "" else (who != "" and p.owner_name == who)))


## HOST. What a villager is told of the pets of the player at `peer`: {name, state} of the one nearest them, {} if none.
func told_of(peer: int) -> Dictionary:
	var body: Node3D = player_for.call(peer) if player_for.is_valid() else null
	var best: Pet = null
	var best_d := INF
	for p: Pet in pets_of(peer):
		var d := p.body.global_position.distance_to(body.global_position) if body != null and p.body != null else 0.0
		if d < best_d:
			best = p
			best_d = d
	return {"name": best.pet_name, "state": best.state} if best != null else {}


## HOST. Whether the player at `peer` may take on another pet: they have fewer than MAX_OWNED, and the world has room (a save keeps
## MAX_PETS: never one more, or it would be lost).
func has_room(peer: int) -> bool:
	return owned_count(peer) < MAX_OWNED and pet_count() < MAX_PETS


## HOST. S23-1: pet `p` lives at home from now on. It is put there; `sender` sent it (0: nobody did, its post is gone).
func _settle(p: Pet, sender: int) -> void:
	var body: Node3D = player_for.call(sender) if sender != 0 and player_for.is_valid() else null
	var others: Variant = null
	for q: Pet in pets.values():
		if q != p and q.at_home and q.owner_id == p.owner_id and q.owner_name == p.owner_name and q.post is Vector3i:
			others = q.post
	p.at_home = true
	p.waiting = false
	leave_bed(p)
	p.brain.sitting = false
	p.brain.stop_fetch()
	p.fetch_peer = 0
	p.brain.errand = null
	_live_at(p, PetYard.choose(_posts, body.global_position if body != null else null, others, p.brain.home))


## HOST. `p` goes to live at `post` (null: where pets go home). If it is far from there, it turns up there.
func _live_at(p: Pet, post: Variant) -> void:
	p.post = post
	var n := pets.values().filter(func(q: Pet) -> bool: return q != p and q.at_home and q.post == post).size()
	p.brain.yard = PetYard.place(post, n, building.block_at) if post is Vector3i else p.brain.home
	if p.body.global_position.distance_to(p.brain.yard) > PetYard.ROAM + 3.0:
		p.body.global_position = p.brain.yard
		p.body.velocity = Vector3.ZERO
		p.body.spirit_glow()
	p.calm = false


## HOST. One step of a pet that lives at home: day in, day out, whether its person is in the world or not.
func _home_step(p: Pet, players: Array, step: float) -> void:
	var person: Node3D = player_for.call(leader_peer_of(p)) if player_for.is_valid() and not owner_away(p) else null
	_home_bed_step(p, step)
	_water_step(p, p.brain.yard, step)
	_company_step(p)
	var order := p.brain.decide(p.body.global_position, players, step, person.global_position if person != null else null)
	p.body.move_step(order, step)
	p.calm = order.target == null and order.teleport == null and not order.get("place") is Vector3
	_sync_state(p)


## HOST. At night it looks for a bed of its own near its post, and gets up in the morning.
func _home_bed_step(p: Pet, delta: float) -> void:
	var tired := PetBody.night > 0.5 and p.brain.machine.state == PetStateMachine.State.FOLLOWING and not p.brain.is_fetching()
	if p.bed is Vector3i:
		if not tired or not suits(p.species, building.block_at(p.bed)):
			leave_bed(p)
		return
	p.bed_look_left -= delta
	if not tired or p.bed_look_left > 0.0:
		return
	p.bed_look_left = 5.0
	var best_d := PetYard.BEDS
	var best: Variant = null
	for cell: Vector3i in _pet_beds:
		var d := (p.brain.yard as Vector3).distance_to(Vector3(cell))
		if d < best_d and not bed_claims.has(cell) and suits(p.species, building.block_at(cell)):
			best_d = d
			best = cell
	if best is Vector3i:
		p.bed = best
		bed_claims[best] = p.id
		p.brain.bed_spot = bed_spot(best)


## HOST. Pet `p` comes along with `sender` again. If it is far off it comes running (turns up beside them).
func _come_along(p: Pet, sender: int) -> void:
	p.at_home = false
	p.post = null
	p.brain.yard = null
	p.brain.sitting = false
	p.leader_id = sender
	leave_bed(p, true)
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body != null and p.body.global_position.distance_to(body.global_position) > WELCOME_DISTANCE:
		p.body.global_position = body.global_position + Vector3(1.5, 0.5, 1.0)
		p.body.velocity = Vector3.ZERO
		p.body.spirit_glow()
	p.calm = false


## The local player asks the host to do `command` to pet `id` (see handle_command).
func request_command(id: String, command: String, arg: String = "") -> void:
	if is_host:
		handle_command(BuildingController.LOCAL_PLAYER_ID, id, command, arg)
	else:
		_send(1, &"req_pet_command", [id, command, arg])


## HOST. A command from the Pets panel. `command`:
##   follow / stay / home   for a pet of theirs (home: it lives at home from now on, S23-1; follow: it comes along, if fewer
##                          than MAX_ACTIVE do)
##   rename                 `arg` is the new name (PetNames: refused names are never shown to others)
##   give                   `arg` is the peer to offer it to (they must have room)
##   release                it is nobody's again (see release)
##   accept / decline       an offer made to them
## Returns what happened, or why not ("not_yours", "no_pet", "away", "empty", "too_long",
## "bad_characters", "not_kind", "no_player", "full", "no_offer", "bad_command").
func handle_command(sender: int, id: String, command: String, arg: String = "") -> String:
	var p: Pet = pets.get(id)
	if p == null or p.wild or p.brain == null:
		return "no_pet"
	if command == "accept" or command == "decline":
		return _answer_offer(sender, p, command == "accept")
	if not _owns(sender, p):
		_event_to(sender, p, "not_yours")
		return "not_yours"
	match command:
		"follow", "stay":
			if p.brain.machine.state != PetStateMachine.State.FOLLOWING:
				return "away"
			if p.at_home and command == "stay":
				return "home"
			if p.at_home and active_count(sender) >= MAX_ACTIVE:
				_event_to(sender, p, "full_along")
				return "full"
			p.brain.sitting = command == "stay"
			if command == "follow":
				_come_along(p, sender)  # called: it gets up
			_sync_state(p)
			_event_to(sender, p, command)
			return command
		"home":
			if p.brain.machine.state == PetStateMachine.State.LOST:
				return "away"  # it is coming home by itself
			if rides.is_valid() and rides.call(p.id) != null:
				_event_to(sender, p, "release_wait")
				return "away"
			_settle(p, sender)
			_sync_state(p, true)
			_event_to(sender, p, "went_home")
			return "home"
		"rename":
			var r := PetNames.check(arg)
			if r.error != "":
				_event_to(sender, p, "name_" + r.error)
				return r.error
			p.pet_name = r.name
			_sync_state(p, true)
			_event_to(sender, p, "renamed")
			return "renamed"
		"give":
			var to := int(arg) if arg.is_valid_int() else 0
			if to == sender or _player_id(to) == "" and _player_name(to) == "":
				return "no_player"
			if not has_room(to):
				_event_to(sender, p, "full_other", _player_name(to))
				return "full"
			offers[p.id] = {"to": to, "from": sender, "owner_id": p.owner_id}
			if to == BuildingController.LOCAL_PLAYER_ID and is_host:
				offer_received.emit(p.id, _player_name(sender))
			else:
				_send(to, &"pet_offer", [p.id, _player_name(sender)])
			_event_to(sender, p, "offered", _player_name(to))
			return "offered"
		"release":
			return release(p, sender)
	return "bad_command"


## HOST. `sender` lets their pet `p` go: "released" (back to its spot in the wild), "released_meadow" (no spot: it
## waits in the starting meadow), or "away" while it is hurt, lost or in a jeep.
func release(p: Pet, sender: int) -> String:
	if p.brain.machine.state != PetStateMachine.State.FOLLOWING or (rides.is_valid() and rides.call(p.id) != null):
		_event_to(sender, p, "release_wait")
		return "away"
	if undress.is_valid() and not undress.call(p, sender):
		return "no_room"  # (PetCareSync said so)
	offers.erase(p.id)
	leave_bed(p)
	var who := _player_name(sender)
	p.owner_id = ""
	p.owner_name = ""
	if WildSpawner.has_spot(world_seed, p.wild_key, p.species.id, _living()):
		freed.erase(p.wild_key)
		if freed.size() >= MAX_FREED:
			freed.erase(freed.keys()[0])
		freed[p.wild_key] = p.pet_name
		tamed_keys.erase(p.wild_key)
		trust.forget(p.wild_key)
		_event_all(p, "released", who)
		p.wild = true  # (update_wild makes it again at its spot, once somebody is near)
		remove_pet(p.id)
		return "released"
	_event_all(p, "released_meadow", who)
	p.leader_id = BuildingController.LOCAL_PLAYER_ID
	p.at_home = false
	p.post = null
	p.brain.yard = null
	p.waiting = false
	p.body.global_position = spawn_home + new_cat_offset
	p.body.velocity = Vector3.ZERO
	p.brain.sitting = true
	_sync_state(p, true)
	return "released_meadow"


## HOST. Takes a save's `freed`, skipping anything malformed.
func load_freed(d: Variant) -> void:
	freed = {}
	if d is Dictionary:
		for key: Variant in d:
			if key is String and WildSpawner.is_valid_key(key) and d[key] is String and freed.size() < MAX_FREED \
					and PetNames.check(d[key]).error == "":
				freed[key] = d[key]


func _answer_offer(sender: int, p: Pet, yes: bool) -> String:
	var offer: Dictionary = offers.get(p.id, {})
	if offer.is_empty() or int(offer.to) != sender or p.owner_id != offer.owner_id:
		return "no_offer"
	offers.erase(p.id)
	if not yes:
		_event_to(int(offer.from), p, "declined", _player_name(sender))
		return "declined"
	if not has_room(sender):
		_event_to(sender, p, "full")
		return "full"
	p.owner_id = _player_id(sender)
	p.owner_name = _player_name(sender)
	_come_along(p, sender)
	if active_count(sender) > MAX_ACTIVE:
		_settle(p, sender)
		_event_to(sender, p, "claimed_home")
	_sync_state(p, true)
	_event_all(p, "given", p.owner_name)
	return "given"


## HOST. Whether `peer` owns pet `p` (by player ID; by name for a test or Spike 2 player with none).
func _owns(peer: int, p: Pet) -> bool:
	var pid := _player_id(peer)
	if pid != "":
		return p.owner_id == pid
	return p.owner_name != "" and p.owner_name == _player_name(peer)


## HOST. How much winning wild creature `p` over takes (PetSpecies.taming_needs): a little less in an
## enchanted grove (S4-10, Glades.eased_needs), or anywhere for a player (`peer`) with a Star Charm (S5-33).
func taming_needs(p: Pet, peer: int = 0) -> float:
	var inv: Inventory = building.inventories.get(peer) if building != null else null
	if inv != null and inv.count(CharmSync.STAR) > 0:
		return Glades.eased_needs(p.species.taming_method, p.species.taming_needs)
	if p.body != null and Glades.inside(world_seed, p.body.global_position):
		return Glades.eased_needs(p.species.taming_method, p.species.taming_needs)
	return p.species.taming_needs


## HOST. A game of fetch ended: a good one (`good`) counts towards taming it.
func _on_fetch_done(p: Pet, good: bool) -> void:
	var peer := p.fetch_peer
	p.fetch_peer = 0
	if not p.wild:
		if good and peer != 0:
			played.emit(p, peer)
		return
	if not good or not p.wild or peer == 0 or player_for.is_valid() and player_for.call(peer) == null:
		return
	var inv: Inventory = building.inventories.get(peer)
	var gift := p.fetch_wet and p.species.gift != "" and inv != null and inv.add(p.species.gift, 1) == 0
	var games := trust.add_game(p.wild_key, _trust_id(peer))
	if games >= taming_needs(p, peer):
		_tame(p, peer)
	else:
		_event_to(peer, p, "fetch_gift" if gift else "fetch_good")


## Everyone in the world but the local player: [[peer, name], ...] (to give a pet to).
func other_players() -> Array:
	var out: Array = []
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			for peer: int in mm.players:
				if peer != BuildingController.LOCAL_PLAYER_ID:
					out.append([peer, _player_name(peer)])
		return out
	return _players_here.filter(func(e: Array) -> bool: return e[0] != multiplayer.get_unique_id())


## Whether pet `p` is the local player's (by name: clients know only that).
func is_mine(p: Pet) -> bool:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if p.wild or mm == null:
		return false
	if is_host:
		return _owns(BuildingController.LOCAL_PLAYER_ID, p)
	return p.owner_name != "" and p.owner_name == mm.display_name


func _send_players() -> void:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null:
		return
	var list: Array = []
	for peer: int in mm.players:
		list.append([peer, _player_name(peer)])
	for id in _clients():
		_send(id, &"pet_players", [list])


## HOST. `peer` left: offers to or from them lapse (the pet stays with its owner), and a creature
## fetching for them gives up.
func _forget_peer(peer: int) -> void:
	for id: String in offers.keys():
		if int(offers[id].to) == peer or int(offers[id].from) == peer:
			offers.erase(id)
	for p: Pet in pets.values():
		if p.fetch_peer == peer:
			p.fetch_peer = 0
			p.brain.stop_fetch()
	_calm_at.erase(peer)


## Every peer: about once a second, if the local player stands near a patient wild creature with
## nothing in hand, tells the host (it checks they really are near and still).
func _process(delta: float) -> void:
	_make_a_look()
	if not _is_set_up or not local_body.is_valid() or not local_hand.is_valid():
		return
	_calm_left -= delta
	if _calm_left > 0.0:
		return
	_calm_left = 1.0
	var me: Node3D = local_body.call()
	if me == null or str(local_hand.call()) != "":
		return
	for p: Pet in pets.values():
		if p.wild and p.species.taming_method == "patience" \
				and me.global_position.distance_to(p.body.global_position) <= PATIENCE_RANGE:
			if is_host:
				handle_calm(BuildingController.LOCAL_PLAYER_ID)
			else:
				_send(1, &"req_pet_calm", [])
			return


## The key PetTrust keeps a player's progress under: their player ID, or their name if they have none.
func _trust_id(peer: int) -> String:
	var pid := _player_id(peer)
	return pid if pid != "" else "name:" + _player_name(peer)


## HOST. S3-14, each step for pet `p` (its person: `leader_body`, or null): a cat with nothing to do
## picks a free cat bed near by; it gets up when its person walks off, when it is not well, or when
## the bed is broken. (Being called is leave_bed, from the command.)
func _bed_step(p: Pet, leader_body: Node3D, delta: float) -> void:
	if p.wild:
		return
	var leader: Variant = leader_body.global_position if leader_body != null else null
	if leader is Vector3:
		if p.still_from is Vector3 and (leader as Vector3).distance_to(p.still_from) <= STILL_MOVE:
			p.still_for += delta
		else:
			p.still_from = leader
			p.still_for = 0.0
	var well := p.brain.machine.state == PetStateMachine.State.FOLLOWING
	if p.bed is Vector3i:
		var walked_off: bool = not p.brain.sitting and (not leader is Vector3 \
			or (_house_near(leader, HOUSE_LEAVE) == null if p.house is Vector3i else _flat(leader, bed_spot(p.bed)) > BED_LEAVE_DISTANCE))
		if not well or walked_off or not suits(p.species, building.block_at(p.bed)):
			leave_bed(p)
		return
	p.bed_look_left -= delta
	var house: Variant = _house_near(leader, HOUSE_LEAVE if p.called_away else HOUSE_NEAR) if leader is Vector3 else null
	if house == null:
		p.called_away = false
	if not well or p.bed_look_left > 0.0:
		return
	if house is Vector3i and not p.brain.sitting and not p.called_away and not p.brain.is_fetching():
		var own: Variant = _bed_at_home(house, p)
		if own is Vector3i:
			p.house = house
			p.bed = own
			bed_claims[own] = p.id
			p.brain.bed_spot = bed_spot(own)
			return
		p.bed_look_left = 1.0  # (every bed there is taken)
	if not (p.brain.sitting or (leader is Vector3 and p.still_for >= STILL_SECONDS)):
		return
	p.bed_look_left = BED_LOOK_SECONDS
	var cell: Variant = free_bed_near(p.body.global_position, null if p.brain.sitting else leader, p.species)
	if cell is Vector3i:
		p.bed = cell
		bed_claims[cell] = p.id
		p.brain.bed_spot = bed_spot(cell)


## HOST. Pet `p` gets out of its bed (if it is in one). `called`: its person called it, so it does not
## look for a bed again for BED_CALLED_WAIT seconds.
func leave_bed(p: Pet, called: bool = false) -> void:
	if p.bed is Vector3i and bed_claims.get(p.bed) == p.id:
		bed_claims.erase(p.bed)
	p.bed = null
	p.house = null
	if called:
		p.called_away = true
	if p.brain != null:
		p.brain.bed_spot = null
	p.still_for = 0.0
	if called:
		p.bed_look_left = BED_CALLED_WAIT


## HOST. The players' bed nearest `at` within `reach` blocks, or null.
func _house_near(at: Vector3, reach: float) -> Variant:
	var best: Variant = null
	for cell: Vector3i in _player_beds:
		var d := _flat(at, Vector3(cell) + Vector3(0.5, 0, 0.5))
		if d <= reach and absf(at.y - cell.y) <= HOUSE_HIGH:
			reach = d
			best = cell
	return best


## HOST. The free bed for `p` nearest to it at the home of the players' bed `house`, or null.
func _bed_at_home(house: Vector3i, p: Pet) -> Variant:
	var best: Variant = null
	var best_d := INF
	for cell: Vector3i in _pet_beds:
		if bed_claims.has(cell) or absi(cell.y - house.y) > HOUSE_HIGH or _flat(Vector3(cell), Vector3(house)) > HOUSE_PETS \
				or not suits(p.species, building.block_at(cell)):
			continue
		var d := p.body.global_position.distance_to(bed_spot(cell))
		if d < best_d:
			best_d = d
			best = cell
	return best


func _note_bed(pos: Vector3i, id: int) -> void:
	if id in [BlockLibrary.CAT_BED, BlockLibrary.PET_BED]:
		_pet_beds[pos] = true
	else:
		_pet_beds.erase(pos)
	if id == BlockLibrary.PET_POST:
		_posts[pos] = true
	else:
		_posts.erase(pos)
	if id == BlockLibrary.BED:
		_player_beds[pos] = true
	else:
		_player_beds.erase(pos)


## True if a pet of `species` (null: a cat) sleeps in block `id`: cats in cat beds, every kind in a pet bed (S6-8).
static func suits(species: PetSpecies, id: int) -> bool:
	return id == BlockLibrary.PET_BED or (id == BlockLibrary.CAT_BED and (species == null or species.sleeps_in_beds))


## HOST. The nearest cat bed within BED_REACH of `from` that no pet has chosen, or null. With
## `person` (a position), only beds within BED_LEAVE_DISTANCE of them, so the cat would stay in it.
## `species`: only beds that kind of pet sleeps in (null: a cat).
func free_bed_near(from: Vector3, person: Variant = null, species: PetSpecies = null) -> Variant:
	var best: Variant = null
	var best_d := INF
	var c := Vector3i(from.floor())
	var r := int(ceil(BED_REACH))
	for x in range(c.x - r, c.x + r + 1):
		for z in range(c.z - r, c.z + r + 1):
			for y in range(c.y - 3, c.y + 4):
				var cell := Vector3i(x, y, z)
				if bed_claims.has(cell) or not suits(species, building.edit_log.get_block(cell)):
					continue
				var spot := bed_spot(cell)
				var d := from.distance_to(spot)
				if d > BED_REACH or d >= best_d:
					continue
				if person is Vector3 and _flat(person, spot) > BED_LEAVE_DISTANCE - 1.0:
					continue
				best = cell
				best_d = d
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## HOST. Where pets go home: the bed nearest the spawn meadow, on top of it. (A newly placed bed
## becomes home at once, see _on_edit.)
func find_home() -> Vector3:
	var best := spawn_home
	var best_d := INF
	for pos: Vector3i in _pet_beds:
		var d := Vector3(pos).distance_to(spawn_home)
		if d < best_d:
			best_d = d
			best = bed_spot(pos)
	return best


## Where a pet lies on a bed at block `pos`.
static func bed_spot(pos: Vector3i) -> Vector3:
	return Vector3(pos) + Vector3(0.5, 0.3, 0.5)


## HOST. What the save keeps, one dictionary per pet (not wild creatures): the state machine's
## dictionary + id, species, name, pos, sitting, owner, owner_id, wild_key.
func to_save() -> Array:
	var out: Array = []
	if not is_host:
		return out
	for p: Pet in pets.values():
		if p.wild:
			continue  # part of the world: made again from the seed
		var d := p.brain.machine.to_dict()
		var pos := p.body.global_position
		d["id"] = p.id
		d["species"] = p.species.id
		d["name"] = p.pet_name
		d["pos"] = [pos.x, pos.y, pos.z]
		d["sitting"] = p.brain.sitting
		d["owner"] = p.owner_name
		d["owner_id"] = p.owner_id
		d["wild_key"] = p.wild_key
		if p.at_home:
			var post: Vector3i = p.post if p.post is Vector3i else Vector3i(0, -1, 0)
			d["at_home"] = [post.x, post.y, post.z]  # (y -1: there is no post)
		d["coat"] = p.coat
		if p.care != null:
			d["care"] = p.care.to_dict()
		out.append(d)
	return out


# --- RPCs ---

## H -> C.
@rpc("authority", "call_remote", "unreliable")
func pet_poses(list: Variant) -> void:
	if not list is Array:
		return
	if not _is_set_up:
		if _pending.size() < 512:
			_pending.append([&"pet_poses", [list]])  # after the pets they move (pet_state) are made
		return
	for e: Variant in list:
		if not (e is Array and (e as Array).size() == 5 and e[0] is String and e[1] is Vector3 and
				(e[2] is float or e[2] is int) and e[3] is String and (e[4] is float or e[4] is int)):
			continue
		if not (e[1] as Vector3).is_finite():
			continue
		var p: Pet = pets.get(e[0])
		if p != null:
			p.body.show_pose(e[1], float(e[2]), e[3], float(e[4]))
		elif _early_poses.size() < MAX_PETS + MAX_WILD and is_valid_pet_id(e[0]):
			# Poses travel unreliably and can overtake the pet_state that makes the pet: keep it.
			_early_poses[e[0]] = e


## H -> C. A new `id` makes the pet appear.
@rpc("authority", "call_remote", "reliable")
func pet_state(id: Variant, species_id: Variant, p_name: Variant, p_state: Variant, p_sitting: Variant, p_owner: Variant, p_wild: Variant = false, p_coat: Variant = 0) -> void:
	if not _is_set_up:
		_pending.append([&"pet_state", [id, species_id, p_name, p_state, p_sitting, p_owner, p_wild, p_coat]])
		return
	if not (id is String and species_id is String and p_name is String and p_state is String and
			p_sitting is bool and p_owner is String and p_wild is bool and p_coat is int) or not is_valid_pet_id(id):
		return
	var p: Pet = pets.get(id)
	if p == null:
		if pets.size() >= MAX_PETS + MAX_WILD:
			return
		p = Pet.new()
		p.id = id
		p.species = species_for(species_id)
		p.coat = clampi(p_coat, 0, p.species.coats.size() - 1)
		_make_body(p)
		p.body.visible = false  # hidden until its first pose says where it is
		var early: Variant = _early_poses.get(id)
		if early != null:
			_early_poses.erase(id)
			p.body.show_pose(early[1], float(early[2]), early[3], float(early[4]))
		pets[id] = p
	p.pet_name = (p_name as String).left(MAX_PET_NAME)
	p.state = p_state
	p.sitting = p_sitting
	p.owner_name = (p_owner as String).left(MAX_OWNER_NAME)
	p.wild = p_wild


## H -> C. A wild creature faded out.
@rpc("authority", "call_remote", "reliable")
func pet_removed(id: Variant) -> void:
	var p: Pet = pets.get(id) if id is String else null
	if p == null:
		return
	pets.erase(id)
	p.body.queue_free()


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func pet_event(id: Variant, kind: Variant, player: Variant) -> void:
	var p: Pet = pets.get(id) if id is String else null
	if p == null or not kind is String or not player is String:
		return
	_show_event(p, kind, player)


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_pet_interact(id: Variant, item: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender) and id is String and pets.has(id):
		handle_interact(sender, str(item) if item is String else "", id)


## C -> H. A Pets panel command (see handle_command).
@rpc("any_peer", "call_remote", "reliable")
func req_pet_command(id: Variant, command: Variant, arg: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender) and id is String and command is String and arg is String \
			and (arg as String).length() <= 64:
		handle_command(sender, id, command, arg)


## C -> H. The player is waiting patiently (see handle_calm).
@rpc("any_peer", "call_remote", "unreliable")
func req_pet_calm() -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender):
		handle_calm(sender)


## H -> C. Who is in the world.
@rpc("authority", "call_remote", "reliable")
func pet_players(list: Variant) -> void:
	if not list is Array:
		return
	_players_here = (list as Array).slice(0, 64).filter(func(e: Variant) -> bool:
		return e is Array and (e as Array).size() == 2 and e[0] is int and e[1] is String)


## H -> C. Another player offers you their pet.
@rpc("authority", "call_remote", "reliable")
func pet_offer(id: Variant, from_name: Variant) -> void:
	if id is String and from_name is String and pets.has(id):
		offer_received.emit(id, (from_name as String).left(MAX_OWNER_NAME))

## Text for a PetBrain event or interaction, or "" for none. `player`: who did it (for "claimed").
## A species may have its own wording: "<key>.<species>" (pet.claimed.cat) is used when it exists.
static func event_text(kind: String, p_name: String, player: String = "", species_id: String = "") -> String:
	var key: String = EVENT_KEYS.get(kind, "")
	if key != "" and species_id != "" and Strings.has(key + "." + species_id):
		key += "." + species_id
	return Strings.t(key, {"name": p_name, "player": player}) if key != "" else ""


const EVENT_KEYS := {
	"injured": "pet.injured",
	"lost": "pet.lost",
	"spirit_return": "pet.spirit_return",
	"recovering": "pet.recovering",
	"recovered": "pet.recovered",
	"stay": "pet.stay",
	"follow": "pet.follow",
	"comfort": "pet.comfort",
	"claimed": "pet.claimed",
	"treat": "pet.treat",
	"shy": "pet.shy",
	"hint_patience": "pet.hint_patience",
	"hint_return": "pet.hint_return",
	"hint_fetch": "pet.hint_fetch",
	"visit": "pet.visit",
	"visit_again": "pet.visit_again",
	"patience_half": "pet.patience_half",
	"thrown": "pet.thrown",
	"fetch_good": "pet.fetch_good",
	"fetch_gift": "pet.fetch_gift",
	"thrown_wet": "pet.thrown_wet",
	"full": "pet.full",
	"full_along": "pet.full_along",
	"claimed_home": "pet.claimed_home",
	"full_other": "pet.full_other",
	"not_yours": "pet.not_yours",
	"went_home": "pet.went_home",
	"renamed": "pet.renamed",
	"name_empty": "pet.name.empty",
	"name_too_long": "pet.name.too_long",
	"name_bad_characters": "pet.name.bad_characters",
	"name_not_kind": "pet.name.not_kind",
	"released": "pet.released",
	"released_meadow": "pet.released_meadow",
	"release_wait": "pet.release_wait",
	"offered": "pet.offered",
	"given": "pet.given",
	"declined": "pet.declined",
	"welcome": "pet.welcome",
}


# --- Internals ---

## HOST. Adds a pet from a saved dictionary ({} for a new cat beside the spawn).
func _add_host_pet(d: Dictionary) -> Pet:
	var p := Pet.new()
	var saved_id: Variant = d.get("id")
	p.id = saved_id if saved_id is String and is_valid_pet_id(saved_id) and not pets.has(saved_id) else _new_id()
	if p.id.begins_with("p"):
		_next_number = maxi(_next_number, int(p.id.substr(1)) + 1)
	var wk: Variant = d.get("wild_key")
	if wk is String and WildSpawner.is_valid_key(wk):
		p.wild_key = wk
	var sp: Variant = d.get("species")
	p.species = species_for(sp if sp is String else DEFAULT_SPECIES)
	var c: Variant = d.get("coat")
	p.coat = clampi(int(c), 0, p.species.coats.size() - 1) if c is float or c is int else 0
	var n: Variant = d.get("name")
	p.pet_name = (n as String).strip_edges().left(MAX_PET_NAME) if n is String and (n as String).strip_edges() != "" \
		else Strings.t(p.species.default_name_key)
	_make_body(p)
	var machine: PetStateMachine = d.get("machine") if d.get("machine") is PetStateMachine else PetStateMachine.new()
	p.brain = PetBrain.new(machine)
	p.brain.walk_speed = p.species.walk_speed
	p.brain.run_speed = p.species.run_speed
	p.brain.follow_style = p.species.follow_style
	p.brain.swims = p.species.swims
	p.brain.sitting = bool(d.get("sitting", false))
	p.care = PetCare.from_dict(d.get("care"))
	p.owner_name = str(d.get("owner", "")).left(MAX_OWNER_NAME)
	p.owner_id = str(d.get("owner_id", ""))
	p.brain.home = find_home()
	p.brain.event.connect(_on_brain_event.bind(p))
	p.body.landed.connect(func(h: float) -> void: _landed(p, h))
	p.body.global_position = d.get("pos") if d.get("pos") is Vector3 else spawn_home + new_cat_offset
	if machine.state != PetStateMachine.State.LOST and d.get("was_lost", false):
		p.body.global_position = p.brain.home  # it came home while the game was closed
	if d.get("at_home") is Vector3i and p.is_owned():
		p.at_home = true
		p.brain.sitting = false
		_live_at(p, d.at_home if _posts.has(d.at_home) else PetYard.choose(_posts, null, null, p.brain.home))
	p.state = p.brain.state_name()
	p.sitting = p.brain.sitting
	pets[p.id] = p
	return p


## HOST. A wild creature at WildSpawner `spot`, named after its species until someone tames it.
func _add_wild(spot: Dictionary) -> Pet:
	var p := Pet.new()
	p.id = spot.key
	p.wild = true
	p.wild_key = spot.key
	p.species = species_for(spot.species)
	p.pet_name = Strings.t(p.species.name_key)
	p.coat = int(spot.get("coat_roll", 0)) % maxi(p.species.coats.size(), 1)
	_make_body(p)
	p.brain = PetBrain.new()
	p.brain.walk_speed = p.species.walk_speed
	p.brain.run_speed = p.species.run_speed
	p.brain.follow_style = p.species.follow_style
	p.brain.swims = p.species.swims
	p.brain.wild_home = spot.pos
	p.brain.home = find_home()
	p.brain.event.connect(_on_brain_event.bind(p))
	p.body.landed.connect(func(h: float) -> void: _landed(p, h))
	p.body.global_position = spot.pos
	pets[p.id] = p
	_sync_state(p, true)
	return p


## "p" followed by a number (the IDs the host gives pets), or a wild spot's key (WildSpawner).
static func is_valid_pet_id(id: String) -> bool:
	if WildSpawner.is_valid_key(id):
		return true
	return id.length() >= 2 and id.length() <= 8 and id.begins_with("p") and id.substr(1).is_valid_int() \
		and int(id.substr(1)) > 0


func _new_id() -> String:
	while pets.has("p%d" % _next_number):
		_next_number += 1
	_next_number += 1
	return "p%d" % (_next_number - 1)


func _make_body(p: Pet) -> void:
	p.body = PetBody.new()
	p.body.name = "Pet_" + p.id
	p.body.setup(is_host, _terrain, p.species, p.coat)
	add_child(p.body)


## Every look there is, made one a frame while the world opens and kept as long as it is: a creature that walks into view
## is then a few nodes, not a dozen new meshes (S6-7).
var _looks: Array[PetShape.Look] = []
var _looks_left: Array = []  # [species, coat] still to make


func _list_looks() -> void:
	_looks_left.clear()
	if _species_cache.is_empty():
		species_for(DEFAULT_SPECIES)
	for s: PetSpecies in _species_cache.values():
		for coat in maxi(s.coats.size(), 1):
			_looks_left.append([s, coat])


func _make_a_look() -> void:
	if _looks_left.is_empty():
		return
	var next: Array = _looks_left.pop_back()
	_looks.append(PetShape.look(next[0], next[1]))


func _on_brain_event(kind: String, p: Pet) -> void:
	if kind == "fetched" or kind == "fetch_gave_up":
		_on_fetch_done(p, kind == "fetched")
		return
	_sync_state(p)
	# Players hear about their own pets and the world's first one, not every creature in the world.
	if p.is_owned() or p == first:
		_event_all(p, kind)


## Tells only player `peer` about pet `p` (`kind` as in EVENT_KEYS; "name_it" asks them to name it).
func _event_to(peer: int, p: Pet, kind: String, player: String = "") -> void:
	if peer == multiplayer.get_unique_id() or peer == BuildingController.LOCAL_PLAYER_ID and is_host:
		_show_event(p, kind, player)
	else:
		_send(peer, &"pet_event", [p.id, kind, player])


## What makes a pet show it is pleased (PetBody.be_happy), on every peer that hears of it.
const HAPPY_EVENTS := ["treat", "claimed", "follow", "recovered", "fetch_good", "fetch_gift", "visit"]


func _show_event(p: Pet, kind: String, player: String) -> void:
	if kind in HAPPY_EVENTS and p.body != null:
		p.body.be_happy()
	if kind.begins_with("released") and p.body != null and p.body.visible and p.body.is_inside_tree():
		StructureSync.celebrate(p.body.get_parent(), p.body.global_position)  # (a friendly goodbye)
	if kind == "name_it":
		name_wanted.emit(p.id)
	else:
		message.emit(event_text(kind, p.pet_name, player, p.species.id))


func _event_all(p: Pet, kind: String, player: String = "") -> void:
	for id in _clients():
		_send(id, &"pet_event", [p.id, kind, player])
	_show_event(p, kind, player)


## HOST. Sends pet `p`'s state to every client if it changed (or `force`).
func _sync_state(p: Pet, force: bool = false) -> void:
	var s := p.brain.state_name()
	if s == p.state and p.brain.sitting == p.sitting and not force:
		return
	p.state = s
	p.sitting = p.brain.sitting
	for id in _clients():
		_send_state(id, p)


func _send_state(peer: int, p: Pet) -> void:
	_send(peer, &"pet_state", [p.id, p.species.id, p.pet_name, p.state, p.sitting, p.owner_name, p.wild, p.coat])
	_send(peer, &"pet_poses", [[[p.id, p.body.global_position, p.body.rotation.y, p.body.pose, 0.0]]])


func _on_edit(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	if int(delta.id) in [BlockLibrary.LANTERN, BlockLibrary.SUNRISE_LANTERN]:
		_lanterns[pos] = true
	else:
		_lanterns.erase(pos)
	var had_post := _posts.has(pos)
	_note_bed(pos, int(delta.id))
	if had_post != _posts.has(pos):  # those without a post move in; those whose post is gone go to another
		for p: Pet in pets.values():
			if p.at_home and (p.post == pos or p.post == null):
				_live_at(p, PetYard.choose(_posts, null, null, p.brain.yard))
	for p: Pet in pets.values():
		if int(delta.id) in [BlockLibrary.CAT_BED, BlockLibrary.PET_BED]:
			p.brain.home = bed_spot(pos)  # the newest bed is home
		elif p.brain.home == bed_spot(pos):
			p.brain.home = find_home()  # its bed is gone: the next one, or the meadow


## A player's ID as MultiplayerManager knows it, or "" (in tests: none unless set).
func _player_id(id: int) -> String:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(id):
		var v: Variant = mm.players[id].get("id", "")
		return v if GameSettings.is_valid_id(v) else ""
	return ""


## A player's name as MultiplayerManager knows it, or "" (in tests: none).
func _player_name(id: int) -> String:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(id):
		return str(mm.players[id].get("name", "")).left(MAX_OWNER_NAME)
	return ""


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	var out: Array = []
	if mm != null:
		for id: int in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	return out


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


## HOST, S4-6: tells pet `p`'s brain whether it is in water and, about once a second while it is, a
## dry spot to swim to (the shore nearest `toward`, its person, if given).
func _water_step(p: Pet, toward: Variant, delta: float) -> void:
	if not p.brain.water_at.is_valid():
		p.brain.water_at = p.body.water_at
	p.brain.in_water = p.body.in_water()
	if not p.brain.in_water:
		p.brain.shore = null
		p.shore_left = 0.0
		return
	p.shore_left -= delta
	if p.shore_left <= 0.0:
		p.shore_left = 1.0
		p.brain.shore = p.body.shore_toward(toward)
