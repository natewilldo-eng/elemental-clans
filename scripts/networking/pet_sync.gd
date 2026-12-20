class_name PetSync
extends Node
## The world's cat over the network (docs/EDIT_PROTOCOL.md). The HOST owns it: PetBrain decides,
## PetBody moves, and the result is sent out. Clients only draw it and ask to interact.
##
##   H -> C   pet_pose(pos, yaw, pose, speed)  POSE_HZ times a second (unreliable: the next one fixes a loss)
##   H -> C   pet_state(state, sitting, owner) whenever it changes, and to a player who joins
##   H -> all pet_event(kind, player)          something to tell players ("lost", "claimed", ...);
##                                            `player` names who did it, or ""
##   C -> H   req_pet_interact(item)           E on the cat, holding `item` ("" or one of its species' treats); the
##                                            host checks the player is close and has the item
##
## Claiming: give the cat a treat (catnip) and it becomes that player's cat, for good: treats from
## anyone else are enjoyed but change nothing. It follows its owner whenever they are in the world,
## and remembers them in the save by player ID (MultiplayerManager.players[..].id), so a player
## with the same name cannot take it, and renaming yourself keeps it. The name is kept too, for showing
## whose cat it is. A Spike 2 save knows only the name: the first player to join with that name
## becomes the owner (see adopt_owner).
##
## Home: the cat bed placed most recently (data: block BlockLibrary.CAT_BED), else the spawn meadow.
## Saved with the world (WorldSaver `pets`): the state machine's dictionary plus pos, sitting and
## owner.
## The world adds this node (named "PetSync") from its first frame and calls setup() later.

## Emitted on every peer with player-facing text (already translated) about the cat.
signal message(text: String)

const POSE_HZ := 10.0
const INTERACT_REACH := 4.0
const HOST_REACH_SLACK := 1.5
## Items that claim the cat when given to it (one is used up).
## The species pets are when nothing says otherwise (Biscuit).
const DEFAULT_SPECIES := "cat"
## Longest owner name kept from a save.
const MAX_OWNER_NAME := 32

var cat: PetBody
## What kind of animal the pet is (data/pets). Its treats are what E with an item gives it.
var species: PetSpecies
## HOST: the cat's mind. Null on clients.
var brain: PetBrain
var building: BuildingController
var is_host := true
## The cat's name as players see it.
var pet_name := ""
## HOST: Callable() -> Array of every player's position (Vector3).
var player_positions: Callable
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Where the cat rests when it has no bed: the spawn meadow.
var spawn_home := Vector3.ZERO
## Where a brand-new cat appears, from spawn_home (the world puts it in view of new players).
var new_cat_offset := Vector3(1.5, 0.5, 1.5)
## HOST. Who the cat follows when its owner is not in the world (or it has none): the host at first,
## then whoever last pressed E on it. If that player has gone too, it follows the nearest one.
var leader_id := BuildingController.LOCAL_PLAYER_ID
## Replicated: the state machine's state name and whether it was told to stay (clients read these).
var state := "following"
var sitting := false
## Replicated: the name of the player whose cat it is, or "" (nobody's yet).
var owner_name := ""
## HOST. The player ID of its owner, or "" (nobody's, or a Spike 2 claim known only by name).
var owner_id := ""

var _pose_left := 0.0
var _pending: Array = []  # [method, args] that arrived before setup()


## Creates the cat. `saved`: a pet dictionary from a save (WorldSaver.pet_from), or {} for a new cat
## beside the spawn. `terrain` may be null (tests). `host_mode`: 1 host, 0 client, -1 from the peer.
func setup(p_building: BuildingController, p_spawn_home: Vector3, terrain: VoxelTerrain, host_mode: int = -1, saved: Dictionary = {}) -> void:
	building = p_building
	spawn_home = p_spawn_home
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	species = PetSpecies.load_id(DEFAULT_SPECIES)  # S3-5 gives each pet its own species
	pet_name = Strings.t(species.default_name_key)
	cat = PetBody.new()
	cat.name = "Cat"
	cat.setup(is_host, terrain, species)
	add_child(cat)
	if is_host:
		var machine: PetStateMachine = saved.get("machine") if saved.get("machine") is PetStateMachine else PetStateMachine.new()
		brain = PetBrain.new(machine)
		brain.walk_speed = species.walk_speed
		brain.run_speed = species.run_speed
		brain.sitting = bool(saved.get("sitting", false))
		owner_name = str(saved.get("owner", "")).left(MAX_OWNER_NAME)
		owner_id = str(saved.get("owner_id", ""))
		brain.home = find_home()
		brain.event.connect(_on_brain_event)
		cat.landed.connect(func(h: float) -> void: brain.on_landed(h))
		cat.global_position = saved.get("pos") if saved.get("pos") is Vector3 else spawn_home + new_cat_offset
		if machine.state != PetStateMachine.State.LOST and saved.get("was_lost", false):
			cat.global_position = brain.home  # it came home while the game was closed
		building.edit_applied.connect(_on_edit)
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void:
				adopt_owner(id)
				_send_state(id))
		adopt_owner(BuildingController.LOCAL_PLAYER_ID)  # the host is in the world from the start
		_sync_state()
	for p: Array in _pending:
		callv(p[0], p[1])
	_pending = []


func _physics_process(delta: float) -> void:
	if not is_host or brain == null:
		return
	var players: Array = player_positions.call() if player_positions.is_valid() else []
	var leader_body: Node3D = player_for.call(leader_peer()) if player_for.is_valid() else null
	var order := brain.decide(cat.global_position, players, delta,
		leader_body.global_position if leader_body != null else null)
	cat.move_step(order, delta)
	_sync_state()
	_pose_left -= delta
	if _pose_left <= 0.0:
		_pose_left = 1.0 / POSE_HZ
		for id in _clients():
			_send(id, &"pet_pose", [cat.global_position, cat.rotation.y, cat.pose, Vector2(cat.velocity.x, cat.velocity.z).length()])


## The cat if the camera is pointing at it within INTERACT_REACH, else {}. `blocked` as in
## StructureSync.spot_in_view.
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	if cat == null or not cat.visible:
		return {}
	var center := cat.global_position + Vector3(0, 0.3, 0)
	var v := center - from
	var d := v.dot(forward)
	if d < 0.0 or d > INTERACT_REACH or (v - forward * d).length() > 0.7:
		return {}
	if blocked.is_valid() and blocked.call(from, center):
		return {}
	return {"type": "cat", "key": "cat", "distance": d}


## The local player pressed E on the cat, holding `held_item` (the selected hotbar item; a treat in
## one of its species' treats is given to the cat, anything else is ignored).
func request_interact(held_item: String = "") -> void:
	var item := held_item if held_item in species.treats else ""
	if is_host:
		handle_interact(BuildingController.LOCAL_PLAYER_ID, item)
	else:
		_send(1, &"req_pet_interact", [item])


## HOST. The peer the cat follows now: its owner if they are in the world, else leader_id.
func leader_peer() -> int:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and owner_id != "":
		var peer: int = mm.peer_with_id(owner_id)
		if peer != 0:
			return peer
	return leader_id


## HOST. `peer` joined (or the world started with them in it). If they own the cat, their current name
## is shown from now on. If the cat was claimed in Spike 2 (a name, no ID) and their name matches, it
## becomes theirs by ID. Returns true if anything changed.
func adopt_owner(peer: int) -> bool:
	var p_id := _player_id(peer)
	if p_id == "" or brain == null:
		return false
	var n := _player_name(peer)
	if owner_id == "" and owner_name != "" and n == owner_name:
		owner_id = p_id
	elif owner_id != p_id or n == owner_name:
		return false
	owner_name = n
	_sync_state(true)
	return true


## HOST. `sender` pressed E on the cat, holding `item` ("" or one of its treats). Returns what happened
## ("stay", "follow", "comfort", "claimed", "treat" (already theirs)) or an error: "too_far",
## "away", "no_player", "no_item".
func handle_interact(sender: int, item: String = "") -> String:
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null or brain == null:
		return "no_player"
	if not cat.visible:
		return "away"
	if (body.global_position + Vector3(0, 1, 0)).distance_to(cat.global_position) > INTERACT_REACH + HOST_REACH_SLACK:
		return "too_far"
	if item != "":
		return _give_treat(sender, item)
	var what := brain.interact()
	if what != "":
		leader_id = sender  # it follows whoever looked after it last
	_sync_state()
	if what != "":
		_event_all(what, _player_name(sender))
	return what if what != "" else "away"


## HOST. `sender` gives the cat a treat: it is used up and the cat is comforted. If the cat is
## nobody's yet it becomes theirs ("claimed"); a claimed cat stays its owner's for good ("treat").
func _give_treat(sender: int, item: String) -> String:
	var inv: Inventory = building.inventories.get(sender)
	if not item in species.treats or inv == null or not inv.remove(item, 1):
		return "no_item"
	var who := _player_name(sender)
	var what := "treat"
	if owner_name == "" and owner_id == "":
		what = "claimed"
		owner_name = who
		owner_id = _player_id(sender)
		leader_id = sender
	brain.machine.heal(PetBrain.COMFORT_HEAL)
	_sync_state(true)
	_event_all(what, who)
	return what


## HOST. The cat's home: the bed nearest the spawn meadow, on top of it. (A newly placed bed becomes
## home at once, see _on_edit.)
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


## Where the cat lies on a bed at block `pos`.
static func bed_spot(pos: Vector3i) -> Vector3:
	return Vector3(pos) + Vector3(0.5, 0.3, 0.5)


## HOST. What the save keeps: [the state machine's dictionary + pos + sitting + owner + owner_id].
func to_save() -> Array:
	if brain == null:
		return []
	var d := brain.machine.to_dict()
	var p := cat.global_position
	d["pos"] = [p.x, p.y, p.z]
	d["sitting"] = brain.sitting
	d["owner"] = owner_name
	d["owner_id"] = owner_id
	return [d]


# --- RPCs ---

## H -> C.
@rpc("authority", "call_remote", "unreliable")
func pet_pose(pos: Vector3, yaw: float, pose: String, speed: float) -> void:
	if cat == null:
		return  # not set up yet; the next pose will do
	cat.show_pose(pos, yaw, pose, speed)


## H -> C.
@rpc("authority", "call_remote", "reliable")
func pet_state(p_state: String, p_sitting: bool, p_owner: String) -> void:
	if cat == null:
		_pending.append([&"pet_state", [p_state, p_sitting, p_owner]])
		return
	state = p_state
	sitting = p_sitting
	owner_name = p_owner


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func pet_event(kind: String, player: String) -> void:
	message.emit(event_text(kind, pet_name if pet_name != "" else Strings.t("pet.default_name"), player))


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_pet_interact(item: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender):
		handle_interact(sender, str(item) if item is String else "")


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
}


# --- Internals ---

func _on_brain_event(kind: String) -> void:
	_sync_state()
	_event_all(kind)


func _event_all(kind: String, player: String = "") -> void:
	for id in _clients():
		_send(id, &"pet_event", [kind, player])
	message.emit(event_text(kind, pet_name, player))


## HOST. Sends the state to every client if it changed (or `force`).
func _sync_state(force: bool = false) -> void:
	var s := brain.state_name()
	if s == state and brain.sitting == sitting and not force:
		return
	state = s
	sitting = brain.sitting
	for id in _clients():
		_send_state(id)


func _send_state(id: int) -> void:
	_send(id, &"pet_state", [state, sitting, owner_name])
	if cat != null:
		_send(id, &"pet_pose", [cat.global_position, cat.rotation.y, cat.pose, 0.0])


func _on_edit(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	if int(delta.id) == BlockLibrary.CAT_BED:
		brain.home = bed_spot(pos)  # the newest bed is home
	elif brain.home == bed_spot(pos):
		brain.home = find_home()  # its bed is gone: the next one, or the meadow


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
