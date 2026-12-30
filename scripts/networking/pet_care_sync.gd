class_name PetCareSync
extends Node
## S6-5: caring for pets over the network. The HOST keeps each pet's PetCare (PetSync.Pet.care, saved with the pet),
## lets time pass for it while its person is in the world, and does what players ask: feed it, brush it, stroke it,
## throw a ball for it, dress it. Anybody may be kind to any pet; only its own person dresses it.
##
##   C -> H   req_pet_care(id, what, item)   what: feed, brush, stroke, ball, dress, undress (item: the slot)
##   C -> H   req_fill_bowl(x, y, z, item)   put the food held into the bowl there
##   C -> H   req_pet_cares()                a guest who is ready asks for everything at once
##   H -> C   pet_care(id, shown)            how it is (PetCare.shown), when that changes
##   H -> C   care_event(id, kind, player, item)  something to say and show ("fed", "brushed", ...)
##   H -> C   ball_thrown(id, from, to)      draws the ball
##
## A closer pet does more, while it wants for nothing: a good friend brings things it finds, a close friend notices
## chests nobody of yours has opened, a best friend keeps the pets around it cheerful.

const CHECK_SECONDS := 1.0
const NEAR := 12.0
## A hungry pet eats from a full bowl within this many blocks, and starts for it at this much food.
const BOWL_REACH := 10.0
const BOWL_AT := 0.5
const BOWL_FOOD := 0.6
const EAT_WITHIN := 1.0
const BOWL_AGAIN := 45.0
const FIND_EVERY := Vector2(480.0, 900.0)
const NOTICE_REACH := 26.0
const NOTICE_EVERY := 90.0
const CHEER_REACH := 6.0
const STROKE_GAP := 0.6
## S11-5: what some creatures can do, whoever's they are and however new the friendship. A wild dog growls when a gloomwisp
## is this near it, and follows a scent to chests this far off; a duskwing takes a flame to a dark lamp this far off.
const GROWL_REACH := 24.0
const GROWL_AGAIN := 45.0
const SCENT_REACH := 44.0
const SCENT_RUN := 9.0
const FLAME_REACH := 28.0
const FLAME_AT := 4.0
const FLAME_FOR := 11.0
const FLAME := "torch"
const EVENTS: Array[String] = ["fed", "fed_favourite", "not_hungry", "brushed", "tidy", "stroked", "ball", "played", "dressed", "undressed", "no_room",
	"not_yours", "found", "noticed", "closer", "ate", "busy", "growl", "scent", "flame", "flame_set", "flame_none", "flame_lost"]
const HAPPY: Array[String] = ["fed", "fed_favourite", "brushed", "stroked", "played", "dressed", "found", "closer", "ate", "scent", "flame_set"]

var pets: PetSync
var building: BuildingController
var is_host := true
## Optional Callable(peer_id, method, args) used instead of RPCs (tests).
var transport: Callable
## HOST. Callable() -> bool: it is raining.
var raining: Callable
## HOST. Callable(peer) -> Array of {key, at: Vector3}: what that player has not found yet.
var hidden_things: Callable
## S11-5. HOST. Callable() -> Array of Vector3: the gloomwisps about; and Callable() -> Array of Vector3i: the lamps that are dark.
var dark_things: Callable
var dark_lamps: Callable
## Pet ID -> PetCare.shown(), on every peer.
var shown: Dictionary = {}
## HOST. Every bowl with food in it: Vector3i -> true.
var bowls: Dictionary = {}

var _left := CHECK_SECONDS
var _find_left: Dictionary = {}    # HOST: pet ID -> seconds
var _notice_left: Dictionary = {}  # HOST: pet ID -> seconds
var _noticed: Dictionary = {}      # HOST: pet ID + key -> true
var _growl_left: Dictionary = {}   # HOST: pet ID -> seconds
var _scents: Dictionary = {}       # HOST: pet ID -> true: its errand is a scent, not a bowl
var _flames: Dictionary = {}       # HOST: pet ID -> {lamp: Vector3i, peer, left}
var _errand_left: Dictionary = {}  # HOST: pet ID -> seconds until it may try a bowl again
var _stroked_at: Dictionary = {}   # HOST: peer -> msec
var _rng := RandomNumberGenerator.new()


## After PetSync.setup(). `host_mode`: 1 host, 0 client.
func setup(p_pets: PetSync, p_building: BuildingController, host_mode: int) -> void:
	pets = p_pets
	building = p_building
	is_host = host_mode == 1
	if not is_host:
		_send(1, &"req_pet_cares", [])
		return
	pets.treated.connect(_on_treated)
	pets.played.connect(_on_played)
	pets.undress = undress_all
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.PET_BOWL_FULL:
				bowls[pos] = true
	building.edit_applied.connect(func(delta: Dictionary) -> void:
		var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
		if int(delta.id) == BlockLibrary.PET_BOWL_FULL:
			bowls[pos] = true
		else:
			bowls.erase(pos))
	_tell_changes()


func _process(delta: float) -> void:
	if pets == null:
		return
	_left -= delta
	if _left > 0.0:
		return
	var passed := CHECK_SECONDS - _left
	_left = CHECK_SECONDS
	if is_host:
		step(passed)
	else:
		for id: String in shown:  # (a pet may appear after what we were told of it)
			_show(id)


## HOST. `delta` seconds pass for every pet whose person is in the world.
func step(delta: float) -> void:
	var rain: bool = raining.is_valid() and raining.call()
	for p: PetSync.Pet in pets.pets.values():
		if p.wild or p.care == null or not p.is_owned() or pets.owner_away(p) or p.brain.machine.state == PetStateMachine.State.LOST:
			continue
		var peer := pets.leader_peer_of(p)
		var person: Node3D = pets.player_for.call(peer) if pets.player_for.is_valid() else null
		var riding: bool = pets.rides.is_valid() and pets.rides.call(p.id) != null
		var apart: bool = not riding and p.bed == null and (person == null or person.global_position.distance_to(p.body.global_position) > NEAR)
		var wet := 1.0
		if p.brain.in_water and not p.species.swims:
			wet = float(PetCare.data().get("swim", 1.0))
		elif rain and not riding and open_sky(p.body.global_position):
			wet = float(PetCare.data().get("rain", 1.0))
		p.care.tick(delta, apart, wet, _cheered(p))
		if p.at_home:
			p.care.settle()
		_flame_step(p, delta)
		if riding:
			continue
		if p.at_home:  # it has all it needs there, and does not go looking for things
			_bowl_step(p, delta)
			continue
		_growl_step(p, peer, delta)
		if not _flames.has(p.id):
			_bowl_step(p, delta)
		if p.care.is_content() and not apart and p.brain.machine.state == PetStateMachine.State.FOLLOWING:
			_kindness_back(p, peer, delta)
	_tell_changes()


## True if nothing solid is over `at` for a good way up.
func open_sky(at: Vector3) -> bool:
	var cell := Vector3i(at.floor())
	for i in range(1, 16):
		if building.block_at(cell + Vector3i(0, i, 0)) != TerrainGenerator.AIR:
			return false
	return true


func _cheered(p: PetSync.Pet) -> bool:
	return pets.pets.values().any(func(q: PetSync.Pet) -> bool:
		return q != p and not q.wild and q.care != null and q.care.level() >= PetCare.BEST_FRIEND and q.care.is_content() \
			and q.body.visible and q.body.global_position.distance_to(p.body.global_position) <= CHEER_REACH)


## S11-5: a wild dog growls when something dark is near it, wherever it is and whatever it was told, and says where.
func _growl_step(p: PetSync.Pet, peer: int, delta: float) -> void:
	_growl_left[p.id] = maxf(float(_growl_left.get(p.id, 0.0)) - delta, 0.0)
	if p.species.id != "wild_dog" or _growl_left[p.id] > 0.0 or not dark_things.is_valid():
		return
	for at: Vector3 in dark_things.call():
		if at.distance_to(p.body.global_position) <= GROWL_REACH:
			_growl_left[p.id] = GROWL_AGAIN
			_event_to(peer, p, "growl", "", CompassMath.direction_key(at - p.body.global_position))
			return


## S11-5: a duskwing on its way to a dark lamp with a flame. Its wings carry it up there: it need only come near.
func _flame_step(p: PetSync.Pet, delta: float) -> void:
	if not _flames.has(p.id):
		return
	var f: Dictionary = _flames[p.id]
	f.left -= delta
	var away := Vector3(f.lamp) + Vector3(0.5, 0, 0.5) - p.body.global_position
	var there := Vector2(away.x, away.z).length() <= FLAME_AT
	if not there and f.left > 0.0 and p.brain.machine.state == PetStateMachine.State.FOLLOWING:
		return
	_flames.erase(p.id)
	p.brain.errand = null
	if there and building.block_at(f.lamp) == TerrainGenerator.AIR and building.world_edit(f.lamp, building.registry.block_id(FLAME)).ok:
		_event_all(p, "flame_set")
		return
	var inv: Inventory = building.inventories.get(f.peer)
	if inv != null:
		inv.add(FLAME, 1)
	_event_to(f.peer, p, "flame_lost")


## A hungry pet goes to a bowl of food near by and empties it.
func _bowl_step(p: PetSync.Pet, delta: float) -> void:
	_errand_left[p.id] = maxf(float(_errand_left.get(p.id, 0.0)) - delta, 0.0)
	if p.brain.errand is Vector3:
		var cell := Vector3i((p.brain.errand as Vector3).floor())
		if _scents.has(p.id):
			return
		if not bowls.has(cell):
			p.brain.errand = null
		elif p.body.global_position.distance_to(p.brain.errand) <= EAT_WITHIN:
			p.brain.errand = null
			if building.world_edit(cell, BlockLibrary.PET_BOWL).ok:
				var closer := p.care.give("food", BOWL_FOOD)
				_event_all(p, "ate")
				_say_closer(p, closer)
		return
	_scents.erase(p.id)
	if p.care.needs.food > BOWL_AT or _errand_left[p.id] > 0.0 or p.brain.is_fetching() or p.brain.machine.state != PetStateMachine.State.FOLLOWING:
		return
	var best_d := BOWL_REACH
	for cell: Vector3i in bowls:
		var at := Vector3(cell) + Vector3(0.5, 0.1, 0.5)
		var d := at.distance_to(p.body.global_position)
		if d < best_d and not pets.pets.values().any(func(q: PetSync.Pet) -> bool: return q.brain != null and q.brain.errand == at):
			best_d = d
			p.brain.start_errand(at)
	if p.brain.errand is Vector3:
		_errand_left[p.id] = BOWL_AGAIN


## What a close pet does of its own accord: brings things, and notices what is hidden.
func _kindness_back(p: PetSync.Pet, peer: int, delta: float) -> void:
	var level := p.care.level()
	if level >= PetCare.GOOD_FRIEND and not p.brain.sitting:
		if not _find_left.has(p.id):
			_find_left[p.id] = _rng.randf_range(FIND_EVERY.x, FIND_EVERY.y)
		_find_left[p.id] -= delta
		if _find_left[p.id] <= 0.0:
			_find_left.erase(p.id)
			var things: Array = (PetCare.data().finds as Dictionary).get(p.species.home_biome, [])
			var inv: Inventory = building.inventories.get(peer)
			if not things.is_empty() and inv != null:
				var item: String = things[_rng.randi() % things.size()]
				if inv.can_add(item, 1):
					inv.add(item, 1)
					_event_to(peer, p, "found", "", item)
	var nose := p.species.id == "wild_dog"
	if (nose or level >= PetCare.CLOSE_FRIEND) and hidden_things.is_valid():
		_notice_left[p.id] = float(_notice_left.get(p.id, 5.0)) - delta
		if _notice_left[p.id] > 0.0:
			return
		_notice_left[p.id] = 5.0
		for h: Dictionary in hidden_things.call(peer):
			var away: Vector3 = (h.at as Vector3) - p.body.global_position
			if away.length() <= (SCENT_REACH if nose else NOTICE_REACH) and not _noticed.has(p.id + h.key):
				_noticed[p.id + h.key] = true
				_notice_left[p.id] = NOTICE_EVERY
				if nose and not p.brain.sitting and not p.brain.is_fetching() and p.brain.errand == null:
					p.brain.start_errand(p.body.global_position + away.limit_length(SCENT_RUN))
					_scents[p.id] = true
				_event_to(peer, p, "scent" if _scents.has(p.id) else "noticed", "", CompassMath.direction_key(away))
				return


# --- What players do --------------------------------------------------------------------------------

## What E would do to pet `p` with `held` in hand: "feed", "brush", "ball", "dress", or "" (PetSync's own: treats, stay
## and follow, comfort).
func action_for(p: PetSync.Pet, held: String) -> String:
	if p == null or p.wild or held == "":
		return ""
	if held == "pet_brush":
		return "brush"
	if held == "play_ball":
		return "ball"
	if PetCare.wear_slot(held) != "":
		return "dress"
	if held == FLAME and p.species.id == "duskwing":
		return "flame"
	if held in p.species.treats:
		return ""
	return "feed" if PetCare.food_value(p.species, held) > 0.0 else ""


## The local player does `what` to pet `id`.
func request(id: String, what: String, item: String = "") -> void:
	if is_host:
		handle_care(BuildingController.LOCAL_PLAYER_ID, id, what, item)
	else:
		_send(1, &"req_pet_care", [id, what, item])


## HOST. Returns the event that came of it (EVENTS), or why nothing did ("no_pet", "too_far", "no_item", "away", "bad").
func handle_care(sender: int, id: Variant, what: Variant, item: Variant = "") -> String:
	if not (id is String and what is String and item is String):
		return "bad"
	var p: PetSync.Pet = pets.pets.get(id)
	if p == null or p.wild or p.care == null:
		return "no_pet"
	var inv: Inventory = building.inventories.get(sender)
	if what == "undress":  # (from the Pets window, wherever it is)
		return _undress(p, sender, item, inv)
	var body: Node3D = pets.player_for.call(sender) if pets.player_for.is_valid() else null
	if body == null or not p.body.visible:
		return "away"
	if (body.global_position + Vector3(0, 1, 0)).distance_to(p.body.global_position) > PetSync.INTERACT_REACH + PetSync.HOST_REACH_SLACK:
		return "too_far"
	if what == "stroke":
		return _stroke(p, sender)
	if inv == null or inv.count(item) < 1 or what != action_for(p, item):
		return "no_item"
	var who := pets._player_name(sender)
	match what:
		"flame":
			return _take_flame(p, sender, inv)
		"feed":
			if p.care.needs.food >= PetCare.PLENTY:
				return _event_to(sender, p, "not_hungry")
			inv.remove(item, 1)
			var liked := PetCare.is_favourite(p.species, item)
			var closer := p.care.give("food", PetCare.food_value(p.species, item), 1.3 if liked else 1.0)
			p.brain.machine.heal(PetBrain.COMFORT_HEAL)
			_event_all(p, "fed_favourite" if liked else "fed", who, item)
			_say_closer(p, closer)
			return "fed_favourite" if liked else "fed"
		"brush":
			if p.care.needs.coat >= PetCare.PLENTY:
				return _event_to(sender, p, "tidy")
			var closer := p.care.give("coat", 1.0)
			_event_all(p, "brushed", who)
			_say_closer(p, closer)
			return "brushed"
		"ball":
			if not pets.throw_ball(p, sender):
				return _event_to(sender, p, "busy")
			var from := body.global_position + Vector3(0, 1.4, 0)
			for peer in pets._clients():
				_send(peer, &"ball_thrown", [p.id, from, p.brain.fetch_target()])
			_show_ball(p, from, p.brain.fetch_target())
			_event_to(sender, p, "ball")
			return "ball"
		"dress":
			return _dress(p, sender, item, inv)
	return "bad"


func _stroke(p: PetSync.Pet, sender: int) -> String:
	var now := Time.get_ticks_msec()
	if now - int(_stroked_at.get(sender, -100000)) < STROKE_GAP * 1000.0:
		return "busy"
	_stroked_at[sender] = now
	var closer := p.care.give("company", PetCare.STROKE)
	if p.brain.machine.state != PetStateMachine.State.FOLLOWING:
		p.brain.machine.heal(PetBrain.COMFORT_HEAL)
	_event_all(p, "stroked", pets._player_name(sender))
	_say_closer(p, closer)
	return "stroked"


func _dress(p: PetSync.Pet, sender: int, item: String, inv: Inventory) -> String:
	if not pets._owns(sender, p):
		return _event_to(sender, p, "not_yours")
	var slot := PetCare.wear_slot(item)
	var old: String = p.care.worn[slot]
	if old == item:
		return _event_to(sender, p, "dressed", "", item)
	var after := inv.duplicate_inventory()
	after.remove(item, 1)
	if old != "" and after.add(old, 1) > 0:
		return _event_to(sender, p, "no_room")
	inv.remove(item, 1)
	if old != "":
		inv.add(old, 1)
	p.care.worn[slot] = item
	_tell_changes()
	return _event_to(sender, p, "dressed", "", item)


func _undress(p: PetSync.Pet, sender: int, slot: String, inv: Inventory) -> String:
	if not pets._owns(sender, p):
		return _event_to(sender, p, "not_yours")
	if not slot in PetCare.SLOTS or p.care.worn[slot] == "":
		return "no_item"
	var item: String = p.care.worn[slot]
	if inv == null or not inv.can_add(item, 1):
		return _event_to(sender, p, "no_room")
	inv.add(item, 1)
	p.care.worn[slot] = ""
	_tell_changes()
	return _event_to(sender, p, "undressed", "", item)


## HOST. PetSync asks before a pet is released: what it wears goes back to `sender`. False if there is no room for it.
## S11-5: `p` takes a torch from `sender` to the nearest dark lamp.
func _take_flame(p: PetSync.Pet, sender: int, inv: Inventory) -> String:
	if _flames.has(p.id) or p.brain.is_fetching() or p.brain.machine.state != PetStateMachine.State.FOLLOWING:
		return _event_to(sender, p, "busy")
	var best: Variant = null
	var best_d := FLAME_REACH
	for lamp: Vector3i in dark_lamps.call() if dark_lamps.is_valid() else []:
		var d := Vector3(lamp).distance_to(p.body.global_position)
		if d < best_d and building.block_at(lamp) == TerrainGenerator.AIR \
				and not _flames.values().any(func(f: Dictionary) -> bool: return f.lamp == lamp):
			best = lamp
			best_d = d
	if best == null:
		return _event_to(sender, p, "flame_none")
	inv.remove(FLAME, 1)
	_scents.erase(p.id)
	p.brain.start_errand(Vector3(best as Vector3i) + Vector3(0.5, 0, 0.5))
	_flames[p.id] = {"lamp": best, "peer": sender, "left": FLAME_FOR}
	return _event_to(sender, p, "flame")


func undress_all(p: PetSync.Pet, sender: int) -> bool:
	for slot in PetCare.SLOTS:
		if p.care != null and p.care.worn[slot] != "" and _undress(p, sender, slot, building.inventories.get(sender)) != "undressed":
			return false
	return true


## The local player puts the food they hold into the bowl at `cell`.
func request_fill(cell: Vector3i, item: String) -> void:
	if is_host:
		handle_fill(BuildingController.LOCAL_PLAYER_ID, cell, item)
	else:
		_send(1, &"req_fill_bowl", [cell.x, cell.y, cell.z, item])


## HOST. Returns "bowl_filled", "bowl_full", "no_bowl", "no_item" or "too_far".
func handle_fill(sender: int, cell: Vector3i, item: String) -> String:
	var body: Node3D = pets.player_for.call(sender) if pets.player_for.is_valid() else null
	if body == null or (body.global_position + Vector3(0, 1, 0)).distance_to(Vector3(cell) + Vector3(0.5, 0.1, 0.5)) > PetSync.INTERACT_REACH + PetSync.HOST_REACH_SLACK:
		return "too_far"
	var id := building.block_at(cell)
	if id == BlockLibrary.PET_BOWL_FULL:
		return "bowl_full"
	if id != BlockLibrary.PET_BOWL:
		return "no_bowl"
	var inv: Inventory = building.inventories.get(sender)
	if inv == null or not PetCare.is_food(item) or inv.count(item) < 1:
		return "no_item"
	if not building.world_edit(cell, BlockLibrary.PET_BOWL_FULL).ok:
		return "no_bowl"
	inv.remove(item, 1)
	return "bowl_filled"


## A treat given the old way (PetSync) is food too, and the best kind.
func _on_treated(p: PetSync.Pet, _sender: int, item: String) -> void:
	if p.care != null:
		_say_closer(p, p.care.give("food", PetCare.food_value(p.species, item), 1.3))
		_tell_changes()


func _on_played(p: PetSync.Pet, peer: int) -> void:
	if p.care != null:
		var closer := p.care.give("company", PetCare.GAME, 1.3)
		_event_all(p, "played", pets._player_name(peer))
		_say_closer(p, closer)


func _say_closer(p: PetSync.Pet, closer: bool) -> void:
	_tell_changes()
	if closer:
		_event_to(pets.leader_peer_of(p), p, "closer", "", "ui.pets.bond.%d" % p.care.level())


# --- Telling everyone ------------------------------------------------------------------------------

## HOST. Tells every client about each pet that looks different from what they were told last.
func _tell_changes() -> void:
	for id: String in shown.keys():
		if not pets.pets.has(id):
			shown.erase(id)
	for p: PetSync.Pet in pets.pets.values():
		if p.wild or p.care == null:
			continue
		var now := p.care.shown()
		if shown.get(p.id) != now:
			shown[p.id] = now
			for peer in pets._clients():
				_send(peer, &"pet_care", [p.id, now])
			_show(p.id)


func _show(id: String) -> void:
	var p: PetSync.Pet = pets.pets.get(id)
	if p != null and p.body != null:
		p.body.show_care(shown[id] if not p.wild else [])  # (one released is wild again)


func _show_ball(p: PetSync.Pet, from: Vector3, to: Vector3) -> void:
	if p.body != null:
		p.body.extras().throw_ball(from, to)


func _event_all(p: PetSync.Pet, kind: String, player := "", item := "") -> String:
	for peer in pets._clients():
		_send(peer, &"care_event", [p.id, kind, player, item])
	return _show_event(p, kind, player, item)


func _event_to(peer: int, p: PetSync.Pet, kind: String, player := "", item := "") -> String:
	if peer == BuildingController.LOCAL_PLAYER_ID and is_host:
		return _show_event(p, kind, player, item)
	_send(peer, &"care_event", [p.id, kind, player, item])
	return kind


func _show_event(p: PetSync.Pet, kind: String, player: String, item: String) -> String:
	if kind in HAPPY and p.body != null:
		p.body.be_happy()
		p.body.extras().hearts()
	if kind == "played" and p.body != null:
		p.body.extras().drop_ball()
	var text := event_text(kind, p.pet_name, player, item, building.registry if building != null else null)
	if text != "":
		pets.message.emit(text)
	return kind


## The words for an event. `item`: an item's id, or for "noticed" and "closer" a string's key.
static func event_text(kind: String, pet_name: String, player: String, item: String, registry: ItemRegistry) -> String:
	if not kind in EVENTS:
		return ""
	var what := item
	if kind in ["noticed", "closer", "growl", "scent"]:
		what = Strings.t(item) if Strings.has(item) else ""
	elif registry != null and registry.has_item(item):
		what = registry.display_name(item)
	var key := "pet.care." + kind
	return Strings.t(key, {"name": pet_name, "player": player, "item": what}) if Strings.has(key) else ""


# --- RPCs ------------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_pet_care(id: Variant, what: Variant, item: Variant) -> void:
	var sender := _sender()
	if sender != 0 and pets != null and item is String and (item as String).length() <= 64:
		handle_care(sender, id, what, item)


@rpc("any_peer", "call_remote", "reliable")
func req_fill_bowl(x: Variant, y: Variant, z: Variant, item: Variant) -> void:
	var sender := _sender()
	if sender == 0 or pets == null or not (x is int and y is int and z is int and item is String):
		return
	handle_fill(sender, Vector3i(x, y, z), item)


@rpc("any_peer", "call_remote", "reliable")
func req_pet_cares() -> void:
	var sender := _sender()
	if sender == 0:
		return
	for id: String in shown:
		_send(sender, &"pet_care", [id, shown[id]])


@rpc("authority", "call_remote", "reliable")
func pet_care(id: Variant, p_shown: Variant) -> void:
	var now := PetCare.clean_shown(p_shown)
	if not id is String or not PetSync.is_valid_pet_id(id) or now.is_empty() or (shown.size() >= PetSync.MAX_PETS and not shown.has(id)):
		return
	shown[id] = now
	if pets != null:
		_show(id)


@rpc("authority", "call_remote", "reliable")
func care_event(id: Variant, kind: Variant, player: Variant, item: Variant) -> void:
	var p: PetSync.Pet = pets.pets.get(id) if pets != null and id is String else null
	if p != null and kind is String and player is String and item is String:
		_show_event(p, kind, (player as String).left(PetSync.MAX_OWNER_NAME), item)


@rpc("authority", "call_remote", "reliable")
func ball_thrown(id: Variant, from: Variant, to: Variant) -> void:
	var p: PetSync.Pet = pets.pets.get(id) if pets != null and id is String else null
	if p != null and from is Vector3 and to is Vector3 and (from as Vector3).is_finite() and (to as Vector3).is_finite():
		_show_ball(p, from, to)


## HOST. Who sent this message, or 0 if they are not in the game (or this is no host).
func _sender() -> int:
	if not is_host:
		return 0
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	return sender if mm != null and mm.players.has(sender) else 0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
