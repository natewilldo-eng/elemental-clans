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
##   H -> C   pet_state(id, species, name, state, sitting, owner, wild)  when a pet appears or changes, and
##                                   every pet to a player who joins. A new ID makes the pet appear.
##   H -> all pet_event(id, kind, player)   something to tell players ("lost", "claimed", ...);
##                                   `player` names who did it, or ""
##   C -> H   req_pet_interact(id, item)    E on a pet, holding `item` ("" or one of its species'
##                                   treats); the host checks the player is close and has the item
##   H -> C   pet_removed(id)             a wild creature faded out (nobody near its home)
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
## WILD_FAR away (they are part of the world, not saved). Their pet ID is their spot's key. Given
## one of its treats, a wild creature becomes that player's pet: saved from then on, never lost, and
## its spot stays empty for good (tamed_keys).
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

const POSE_HZ := 10.0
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
const MAX_PETS := 64
## Wild creatures: made within WILD_NEAR of a player, faded out beyond WILD_FAR of every player,
## at most MAX_WILD at once, checked every WILD_CHECK_SECONDS.
const WILD_NEAR := 80.0
const WILD_FAR := 112.0
const MAX_WILD := 40
const WILD_CHECK_SECONDS := 1.0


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
	## Wild: not anyone's, lives at brain.wild_home, not saved.
	var wild := false
	## The WildSpawner spot it came from ("" for pets that never were wild).
	var wild_key := ""

	func is_owned() -> bool:
		return owner_id != "" or owner_name != ""


## Every pet in the world: ID -> Pet, oldest first.
var pets: Dictionary = {}
var building: BuildingController
var is_host := true
## HOST: Callable() -> Array of every player's position (Vector3).
var player_positions: Callable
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
var _species_by_biome: Dictionary = {}
var _pending: Array = []  # [method, args] that arrived before setup()
static var _species_cache: Dictionary = {}


## Creates the pets. `saved`: pet dictionaries from a save (WorldSaver.pets_from), one dictionary
## (WorldSaver.pet_from), or empty for a new world: its cat beside the spawn. `terrain` may be null
## (tests). `host_mode`: 1 host, 0 client, -1 from the peer. Clients make pets as the host sends them.
func setup(p_building: BuildingController, p_spawn_home: Vector3, terrain: VoxelTerrain, host_mode: int = -1, saved: Variant = {}) -> void:
	building = p_building
	spawn_home = p_spawn_home
	_terrain = terrain
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	_is_set_up = true
	if is_host:
		var list: Array = []
		if saved is Array:
			list = (saved as Array).filter(func(d: Variant) -> bool: return d is Dictionary)
		elif saved is Dictionary and not (saved as Dictionary).is_empty():
			list = [saved]
		if list.is_empty():
			list = [{}]  # a new world: its cat
		for d: Dictionary in list.slice(0, MAX_PETS):
			_add_host_pet(d)
		for p: Pet in pets.values():
			if p.wild_key != "":
				tamed_keys[p.wild_key] = true
		building.edit_applied.connect(_on_edit)
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void:
				adopt_owner(id)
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
	for p: Pet in pets.values():
		var leader_body: Node3D = player_for.call(leader_peer_of(p)) if player_for.is_valid() else null
		var order := p.brain.decide(p.body.global_position, players, delta,
			leader_body.global_position if leader_body != null else null)
		p.body.move_step(order, delta)
		_sync_state(p)
	if wild_enabled:
		_wild_check_left -= delta
		if _wild_check_left <= 0.0:
			_wild_check_left = WILD_CHECK_SECONDS
			update_wild(players)
	_pose_left -= delta
	if _pose_left <= 0.0:
		_pose_left = 1.0 / POSE_HZ
		for id in _clients():
			var near := poses_near(id)
			if not near.is_empty():
				_send(id, &"pet_poses", [near])


## Pets that are not wild.
func pet_count() -> int:
	return pets.values().filter(func(p: Pet) -> bool: return not p.wild).size()


## Wild creatures in the world now.
func wild_count() -> int:
	return pets.size() - pet_count()


## HOST. Makes the wild creatures whose home is within WILD_NEAR of a player in `players` (positions)
## and fades out those more than WILD_FAR from every player. Returns [made, faded].
func update_wild(players: Array) -> Array:
	if not is_host:
		return [0, 0]
	if _species_by_biome.is_empty():
		var all := {}
		for id: String in PetSpecies.load_all():
			all[id] = species_for(id)
		_species_by_biome = WildSpawner.by_biome(all)
	var faded := 0
	for p: Pet in pets.values():
		if not p.wild:
			continue
		var home_at: Vector3 = p.brain.wild_home
		if players.all(func(at: Vector3) -> bool: return Vector2(at.x - home_at.x, at.z - home_at.z).length() > WILD_FAR):
			remove_pet(p.id)
			faded += 1
	var made := 0
	for at: Vector3 in players:
		for spot: Dictionary in WildSpawner.spots_near(world_seed, at, WILD_NEAR, _species_by_biome):
			if wild_count() >= MAX_WILD:
				return [made, faded]
			if not pets.has(spot.key) and not tamed_keys.has(spot.key):
				_add_wild(spot)
				made += 1
	return [made, faded]


## HOST. Takes pet `id` out of the world (a wild creature fading out; owned pets are never removed).
func remove_pet(id: String) -> void:
	var p: Pet = pets.get(id)
	if p == null or not p.wild:
		return
	pets.erase(id)
	p.body.queue_free()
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
## hotbar item; one of its species' treats is given to it, anything else is ignored).
func request_interact(held_item: String = "", id: String = "") -> void:
	var p: Pet = pets.get(id) if id != "" else first
	if p == null:
		return
	var item := held_item if held_item in p.species.treats else ""
	if is_host:
		handle_interact(BuildingController.LOCAL_PLAYER_ID, item, p.id)
	else:
		_send(1, &"req_pet_interact", [p.id, item])


## HOST. The peer the first pet follows now (see leader_peer_of).
func leader_peer() -> int:
	return leader_peer_of(first) if first != null else BuildingController.LOCAL_PLAYER_ID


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


## HOST. `sender` pressed E on pet `id` (the first pet if ""), holding `item` ("" or one of its
## treats). Returns what happened ("stay", "follow", "comfort", "claimed", "treat" (already theirs))
## or "shy" (a wild creature, no treat), or an error: "too_far", "away", "no_player", "no_item",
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
	if item != "":
		return _give_treat(p, sender, item)
	if p.wild:
		_event_to(sender, p, "shy")  # it keeps its distance; a treat would help
		return "shy"
	var what := p.brain.interact()
	if what != "":
		p.leader_id = sender  # it follows whoever looked after it last
	_sync_state(p)
	if what != "":
		_event_all(p, what, _player_name(sender))
	return what if what != "" else "away"


## HOST. `sender` gives pet `p` a treat: it is used up and the pet is comforted. If it is nobody's
## yet it becomes theirs ("claimed"); a claimed pet stays its owner's for good ("treat").
func _give_treat(p: Pet, sender: int, item: String) -> String:
	var inv: Inventory = building.inventories.get(sender)
	if not item in p.species.treats or inv == null or not inv.remove(item, 1):
		return "no_item"
	var who := _player_name(sender)
	var what := "treat"
	if not p.is_owned():
		what = "claimed"
		p.owner_name = who
		p.owner_id = _player_id(sender)
		p.leader_id = sender
		if p.wild:
			# Tamed: a pet from now on (saved, never lost); its spot in the wild stays empty.
			p.wild = false
			p.brain.wild_home = null
			tamed_keys[p.wild_key] = true
	p.brain.machine.heal(PetBrain.COMFORT_HEAL)
	_sync_state(p, true)
	_event_all(p, what, who)
	return what


## HOST. Where pets go home: the bed nearest the spawn meadow, on top of it. (A newly placed bed
## becomes home at once, see _on_edit.)
func find_home() -> Vector3:
	var best := spawn_home
	var best_d := INF
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.CAT_BED:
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
		out.append(d)
	return out


# --- RPCs ---

## H -> C.
@rpc("authority", "call_remote", "unreliable")
func pet_poses(list: Variant) -> void:
	if not list is Array or not _is_set_up:
		return  # not set up yet; the next poses will do
	for e: Variant in list:
		if not (e is Array and (e as Array).size() == 5 and e[0] is String and e[1] is Vector3 and
				(e[2] is float or e[2] is int) and e[3] is String and (e[4] is float or e[4] is int)):
			continue
		var p: Pet = pets.get(e[0])
		if p != null and (e[1] as Vector3).is_finite():
			p.body.show_pose(e[1], float(e[2]), e[3], float(e[4]))


## H -> C. A new `id` makes the pet appear.
@rpc("authority", "call_remote", "reliable")
func pet_state(id: Variant, species_id: Variant, p_name: Variant, p_state: Variant, p_sitting: Variant, p_owner: Variant, p_wild: Variant = false) -> void:
	if not _is_set_up:
		_pending.append([&"pet_state", [id, species_id, p_name, p_state, p_sitting, p_owner, p_wild]])
		return
	if not (id is String and species_id is String and p_name is String and p_state is String and
			p_sitting is bool and p_owner is String and p_wild is bool) or not is_valid_pet_id(id):
		return
	var p: Pet = pets.get(id)
	if p == null:
		if pets.size() >= MAX_PETS + MAX_WILD:
			return
		p = Pet.new()
		p.id = id
		p.species = species_for(species_id)
		_make_body(p)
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
	message.emit(event_text(kind, p.pet_name, player))


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_pet_interact(id: Variant, item: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender) and id is String and pets.has(id):
		handle_interact(sender, str(item) if item is String else "", id)


## Text for a PetBrain event or interaction, or "" for none. `player`: who did it (for "claimed").
static func event_text(kind: String, p_name: String, player: String = "") -> String:
	var key: String = EVENT_KEYS.get(kind, "")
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
	var n: Variant = d.get("name")
	p.pet_name = (n as String).strip_edges().left(MAX_PET_NAME) if n is String and (n as String).strip_edges() != "" \
		else Strings.t(p.species.default_name_key)
	_make_body(p)
	var machine: PetStateMachine = d.get("machine") if d.get("machine") is PetStateMachine else PetStateMachine.new()
	p.brain = PetBrain.new(machine)
	p.brain.walk_speed = p.species.walk_speed
	p.brain.run_speed = p.species.run_speed
	p.brain.sitting = bool(d.get("sitting", false))
	p.owner_name = str(d.get("owner", "")).left(MAX_OWNER_NAME)
	p.owner_id = str(d.get("owner_id", ""))
	p.brain.home = find_home()
	p.brain.event.connect(_on_brain_event.bind(p))
	p.body.landed.connect(func(h: float) -> void: p.brain.on_landed(h))
	p.body.global_position = d.get("pos") if d.get("pos") is Vector3 else spawn_home + new_cat_offset
	if machine.state != PetStateMachine.State.LOST and d.get("was_lost", false):
		p.body.global_position = p.brain.home  # it came home while the game was closed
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
	_make_body(p)
	p.brain = PetBrain.new()
	p.brain.walk_speed = p.species.walk_speed
	p.brain.run_speed = p.species.run_speed
	p.brain.wild_home = spot.pos
	p.brain.home = find_home()
	p.brain.event.connect(_on_brain_event.bind(p))
	p.body.landed.connect(func(h: float) -> void: p.brain.on_landed(h))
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
	p.body.setup(is_host, _terrain, p.species)
	add_child(p.body)


func _on_brain_event(kind: String, p: Pet) -> void:
	_sync_state(p)
	# Players hear about their own pets and the world's first one, not every creature in the world.
	if p.is_owned() or p == first:
		_event_all(p, kind)


## Tells only player `peer` about pet `p` (`kind` as in EVENT_KEYS).
func _event_to(peer: int, p: Pet, kind: String) -> void:
	if peer == multiplayer.get_unique_id() or peer == BuildingController.LOCAL_PLAYER_ID and is_host:
		message.emit(event_text(kind, p.pet_name))
	else:
		_send(peer, &"pet_event", [p.id, kind, ""])


func _event_all(p: Pet, kind: String, player: String = "") -> void:
	for id in _clients():
		_send(id, &"pet_event", [p.id, kind, player])
	message.emit(event_text(kind, p.pet_name, player))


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
	_send(peer, &"pet_state", [p.id, p.species.id, p.pet_name, p.state, p.sitting, p.owner_name, p.wild])
	_send(peer, &"pet_poses", [[[p.id, p.body.global_position, p.body.rotation.y, p.body.pose, 0.0]]])


func _on_edit(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	for p: Pet in pets.values():
		if int(delta.id) == BlockLibrary.CAT_BED:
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
