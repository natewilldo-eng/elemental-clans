class_name TideSync
extends Node
## S24-2: the four places in the sea round Bellhaven and the hammers of its great bell (DeepPlaces). The HOST decides: whether a shell was
## open when it was rung and came next in the tune, where the lantern fish of the kelp forest is, whether the crank was reached, and how the fight for the
## harbour's light goes (CombatSync, wave place DEEP). Saved as "tides". The currents and the bursts everybody works out alone, for their own
## player. When all four hammers are back the bell can be rung.
##
##   C -> H   req_tide()              a guest who is ready asks how things stand
##   C -> H   req_tide_use(what)      a right click (DeepPlaces.thing)
##   H -> C   tide_now(state)         {"won": [...], "rang": bool}
##   H -> C   tide_note(what, n)      "note": shell n rang; "wrong": they all snap shut; "tune": the pearl hums it; "bell": the great bell
##   H -> C   tide_guide(led, shy)    how far the lantern fish has led, and that it was startled; to those near, five a second
##   H -> C   tide_told(what)         "ui.tide.<what>" for this player alone
##
## Debug: /deep 1 to 4 goes to a place; /deep win gives you the hammer of the place you are at; /deep bell all four (host).

## Every peer. The hammer of place `i` is back (`aloud`: just now).
signal won_place(i: int)
signal changed
signal told(what: String)
signal noted(what: String, n: int)

const REACH := 4.6
const SHARE := 60.0
const THANKS := {"sea_glass": 4, "light_shard": 6, "storm_glass": 1}
const THANKS_BELL := {"pearl_lamp": 4, "light_shard": 12}
const GUIDE_EVERY := 0.2
const GUIDE_SEEN := 80.0
## After a wrong note, and while the pearl hums.
const HUSH := 1.4
## The lantern fish goes back to where it began when it has been alone for so long.
const ALONE := 25.0

var building: BuildingController
var combat: CombatSync
## S24-3. Optional.
var salvor: SalvorSync
var world_seed := 0
var is_host := true
var local_peer := 1
var bodies: Callable
var allow: Callable
var transport: Callable
## Callable() -> PlayerController or null: the player here.
var me: Callable
## Callable() -> float: the clock everybody shares, in seconds.
var seconds: Callable

var won: Dictionary = {}  # place -> true
var rang := false
## How many notes of the tune are right. HOST.
var so_far := 0
## Every peer: how far the lantern fish has led, and how long it still flees.
var led := 0.0
var shy := 0.0

var _hush := 0.0
var _since := 0.0
var _was: Dictionary = {}  # HOST. peer -> where they were
var _pace: Dictionary = {}  # HOST. peer -> how fast they swim
var _alone := 0.0
var _told_left: Dictionary = {}  # HOST. peer -> seconds until they are told again that they startled it
var _long := 0.0
var _heard := false
var _thanks := Thanks.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if not is_host:
		_send(1, &"req_tide", [])


func now() -> float:
	return float(seconds.call()) if seconds.is_valid() else 0.0


func state() -> Dictionary:
	return {"won": won.keys(), "rang": rang}


func to_save() -> Dictionary:
	return state()


## Whether the creatures of the deep may be at `at`: in the dark water, not near the city, nor where somebody has something quiet to do.
## Once the harbour burns again they keep to the deeps far away.
func is_wild(at: Vector3) -> bool:
	if salvor != null and salvor.is_on():  # (everywhere but in the city, and not on its very doorstep)
		return Bellhaven.deep_down(world_seed, at) and not Bellhaven.in_dome(world_seed, at) \
			and (at.y > Bellhaven.FLOOR + 7.0 or Vector2(at.x, at.z).distance_to(Bellhaven.center(world_seed)) > 35.5)
	if not Bellhaven.deep_down(world_seed, at) or Vector2(at.x, at.z).distance_to(Bellhaven.center(world_seed)) < 41.0:
		return false
	if fighting():
		return Vector2(at.x, at.z).distance_to(Vector2(DeepPlaces.site(world_seed, DeepPlaces.HARBOUR))) < 34.0
	return not won.has(DeepPlaces.HARBOUR) and not DeepPlaces.at_site(world_seed, at.x, at.z) in [DeepPlaces.SHELLS, DeepPlaces.CHIMNEY]


func fighting() -> bool:
	return combat != null and combat.waves.get("spire") == CombatSync.DEEP


# --- What the places go by (pure functions) -------------------------------------------------------------

## The tune of the shells: which comes when.
static func tune(p_seed: int) -> Array[int]:
	return StoneSong.tune("bellhaven %d" % p_seed)


## Who comes in wave `k` (from 0) to put the harbour's light out.
static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(people, 1, 6) - 1
	for i in mini(2 + k + more, 7):
		out.append(CrystalFight.LURELING)
	@warning_ignore("integer_division")
	for i in mini((k + 1) / 2 + more / 2, 4):
		out.append(CrystalFight.CLAWBACK)
	return out


## Who comes out of the dark in the open sea.
static func pack(people: int, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = [CrystalFight.LURELING]
	for i in clampi(people, 1, 3) - 1 + rng.randi_range(0, 1):
		out.append(CrystalFight.LURELING)
	return out


# --- The water ----------------------------------------------------------------------------------------

## How the water goes at `at` (blocks a second).
func stream_at(at: Vector3) -> Vector3:
	if not Bellhaven.deep_down(world_seed, at) or Bellhaven.in_dome(world_seed, at + Vector3.UP):
		return Vector3.ZERO
	var out := Vector3.ZERO
	if not won.has(DeepPlaces.KELP):
		out += DeepPlaces.current(world_seed, now(), at, DeepPlaces.guide_at(world_seed, led))
	if not won.has(DeepPlaces.CHIMNEY) or DeepPlaces.in_vent(world_seed, at) >= 0:  # (afterwards the bursts are there to play in)
		out += DeepPlaces.rush(world_seed, now(), at)
	if salvor != null:
		out += salvor.pull_at(at)
	return out


func _physics_process(_delta: float) -> void:
	if building == null or not Bellhaven.exists():
		return
	var p: PlayerController = me.call() if me.is_valid() else null
	if p != null:
		p.stream = stream_at(p.global_position) if not p.riding and not p.sleeping else Vector3.ZERO


# --- Host ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if building == null or not Bellhaven.exists():
		return
	_hush = maxf(_hush - delta, 0.0)
	if not is_host:
		shy = maxf(shy - delta, 0.0)
		return
	_since += delta
	if _since >= GUIDE_EVERY:
		lead(_since)
		_thanks.tick()
		_since = 0.0


func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


## HOST. The lantern fish of the kelp forest: on while somebody follows gently, away from whoever darts at it, back when it is left alone.
func lead(delta: float) -> void:
	if won.has(DeepPlaces.KELP):
		return
	if _long <= 0.0:
		_long = DeepPlaces.path_long(world_seed)
	var at := DeepPlaces.guide_at(world_seed, led)
	var people := _people()
	var near := false
	var seen := false
	for peer: int in people:
		var p: Vector3 = people[peer]
		var v := (p - (_was.get(peer, p) as Vector3)).length() / maxf(delta, 0.01)
		_was[peer] = p
		_pace[peer] = lerpf(float(_pace.get(peer, 0.0)), v, 0.5)
		_told_left[peer] = maxf(float(_told_left.get(peer, 0.0)) - delta, 0.0)
		var d := p.distance_to(at)
		seen = seen or d < 30.0
		if Bellhaven.in_dome(world_seed, p):
			continue
		near = near or d < DeepPlaces.LEADS
		if d < DeepPlaces.SCARES and float(_pace[peer]) > DeepPlaces.HASTE and float(_pace[peer]) < 14.0 and shy <= 0.0 and led > 1.0:
			shy = DeepPlaces.FLEE_SECONDS
			if _told_left[peer] <= 0.0:
				_told_left[peer] = 12.0
				_tell(peer, "shy")
	for peer: int in _was.keys():
		if not people.has(peer):
			for d: Dictionary in [_was, _pace, _told_left]:
				d.erase(peer)
	_alone = 0.0 if seen else _alone + delta
	if shy > 0.0:
		shy = maxf(shy - delta, 0.0)
		led = maxf(led - DeepPlaces.FLEES * delta, 0.0)
	elif near:
		led += DeepPlaces.LEAD_SPEED * delta
	elif _alone > ALONE:
		led = maxf(led - DeepPlaces.FLEES * delta, 0.0)
	if led >= _long:
		led = _long
		win(DeepPlaces.KELP)
	for peer: int in people:
		if peer != local_peer and (people[peer] as Vector3).distance_to(at) < GUIDE_SEEN:
			_send(peer, &"tide_guide", [led, shy])


func request_use(what: String) -> void:
	if is_host:
		handle_use(local_peer, what)
	else:
		_send(1, &"req_tide_use", [what])


## HOST. Returns "" or why not.
func handle_use(peer: int, what: Variant) -> String:
	var at: Variant = DeepPlaces.thing(world_seed, what) if what is String and Bellhaven.exists() else null
	if at == null:
		return "malformed"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(at) > REACH + 1.0:
		return "too_far"
	match what as String:
		"pearl":
			if _hush > 0.0:
				return "busy"
			so_far = 0
			_hush = StoneSong.BEAT * DeepPlaces.LENGTH
			_note("tune", 0)
		"crank":
			if won.has(DeepPlaces.CHIMNEY):
				return "done"
			win(DeepPlaces.CHIMNEY)
		"harbour":
			if won.has(DeepPlaces.HARBOUR):
				if salvor == null or not rang:
					return "done"
				if salvor.begin() != "":
					return "busy"
				return ""
			if not combat.waves.is_empty():
				return "busy"
			if combat.begin_waves(CombatSync.DEEP):
				_say_near(at, "lit")
			else:
				win(DeepPlaces.HARBOUR)  # (Peaceful)
		"great":
			if won.size() < DeepPlaces.COUNT:
				_tell(peer, "no_hammers")
				return "no_hammers"
			if _hush > 0.0:
				return "busy"
			_hush = 5.0
			_note("bell", 0)
			if not rang:
				rang = true
				_tell_state()
				_thank(at, THANKS_BELL)
				_say_near(at, "rang")
		_:
			return _ring(at, (what as String).right(1).to_int())
	return ""


## HOST. Shell `n` is rung.
func _ring(at: Vector3, n: int) -> String:
	if _hush > 0.0:
		return "busy"
	if not DeepPlaces.rings(n, now(), 0.35):
		return "shut"
	if won.has(DeepPlaces.SHELLS):
		_note("note", n)  # (to play on, for ever after)
		return ""
	var notes := tune(world_seed)
	if notes[so_far] == n:
		so_far += 1
		_note("note", n)
		if so_far >= notes.size():
			win(DeepPlaces.SHELLS)
		return ""
	so_far = 0
	_hush = HUSH
	_note("wrong", n)
	_say_near(at, "wrong")
	return "wrong"


## HOST. The fight at the harbour is over.
func fought(won_it: bool) -> void:
	if won_it:
		win(DeepPlaces.HARBOUR)
	else:
		_say_near(DeepPlaces.spot(world_seed, DeepPlaces.HARBOUR), "went_out")


## HOST. The hammer of place `i` is found: back to the bell with it, and thanks for everybody there.
func win(i: int) -> void:
	if not is_host or won.has(i) or i < 0 or i >= DeepPlaces.COUNT:
		return
	_win(i)
	_tell_state()
	_thank(DeepPlaces.spot(world_seed, i), THANKS)


func _thank(at: Vector3, things: Dictionary) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			var g := _thanks.give(peer, things, "")
			if g.ok and g.full:
				_tell(peer, "full")


func _note(what: String, n: int) -> void:
	_tell_all(&"tide_note", [what, n])
	noted.emit(what, n)


func _say_near(at: Vector3, what: String) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			_tell(peer, what)


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"tide_told", [what])


func _tell_state() -> void:
	_tell_all(&"tide_now", [state()])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- Every peer ---------------------------------------------------------------------------------------

func _win(i: int, aloud := true) -> void:
	if won.has(i):
		return
	won[i] = true
	if aloud:
		won_place.emit(i)


## Can `what` be used now?
func in_use(what: String) -> bool:
	match what:
		"pearl":
			return not won.has(DeepPlaces.SHELLS)
		"crank":
			return not won.has(DeepPlaces.CHIMNEY)
		"harbour":
			return (not won.has(DeepPlaces.HARBOUR) or rang and salvor != null) and combat.waves.is_empty()
	return true


## What the goal card says at `at`.
func goals_at(at: Vector3) -> Dictionary:
	if rang and salvor != null and not salvor.beaten and Bellhaven.exists() and Bellhaven.deep_down(world_seed, at):
		return {"title": Strings.t("salvor.goal.title"), "lines": [{"text": Strings.t("salvor.goal.call"), "done": false}, {"text": Strings.t("salvor.goal.ready"), "done": false}]}
	if not Bellhaven.exists() or rang or not Bellhaven.deep_down(world_seed, at):
		return {}
	var i := DeepPlaces.at_site(world_seed, at.x, at.z, 24.0)
	if i < 0 and not won.has(DeepPlaces.KELP) and at.distance_to(DeepPlaces.guide_at(world_seed, led)) < 22.0 and not Bellhaven.in_dome(world_seed, at):
		i = DeepPlaces.KELP
	if i >= 0 and not won.has(i):
		return {"title": Strings.t("tide.goal.title_%d" % i), "lines": [{"text": Strings.t("tide.goal.do_%d" % i), "done": false}]}
	var lines: Array = []
	for k in DeepPlaces.COUNT:
		lines.append({"text": Strings.t("tide.goal.hammer_%d" % k), "done": won.has(k)})
	if won.size() == DeepPlaces.COUNT:
		lines = [{"text": Strings.t("tide.goal.ring"), "done": false}]
	return {"title": Strings.t("tide.goal.title"), "lines": lines}


## How things stand, from the host or from the save. Anything odd in it is left out.
func receive(d: Variant, aloud := true) -> void:
	if not d is Dictionary:
		return
	for i: int in StormSync._numbers(d.get("won"), 0, DeepPlaces.COUNT):
		_win(i, aloud)
	rang = d.get("rang") is bool and d.rang and won.size() == DeepPlaces.COUNT
	changed.emit()


# --- Messages -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_tide() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"tide_now", [state()])


@rpc("any_peer", "call_remote", "reliable")
func req_tide_use(what: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender, what)


@rpc("authority", "call_remote", "reliable")
func tide_now(d: Variant) -> void:
	receive(d, _heard)  # (what was won before they came is no news)
	_heard = true


@rpc("authority", "call_remote", "reliable")
func tide_note(what: Variant, n: Variant) -> void:
	if what is String and what in ["note", "wrong", "tune", "bell"] and n is int and n >= 0 and n < 5:
		noted.emit(what, n)


@rpc("authority", "call_remote", "unreliable_ordered")
func tide_guide(p_led: Variant, p_shy: Variant) -> void:
	if p_led is float and is_finite(p_led) and p_shy is float and is_finite(p_shy):
		led = clampf(p_led, 0.0, 1000.0)
		shy = clampf(p_shy, 0.0, 10.0)


@rpc("authority", "call_remote", "reliable")
func tide_told(what: Variant) -> void:
	if what is String and Strings.has("ui.tide.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
