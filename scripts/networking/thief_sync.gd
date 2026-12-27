class_name ThiefSync
extends Node
## S14-1: the Bell Thief's nights (BellChase). Every few nights (Difficulty.thief_days; never in Peaceful) he comes to a village, if somebody is
## there to chase him. Nights when nobody is there cost nothing, and if he gets away with the bells the villagers hang others: he is only
## back sooner. HOST decides everything: when he comes, where he runs, who has caught him, and what they are given. Saved: when he was last
## out ("thief").
##
##   H -> C   thief_told(what)          "dusk": he may come tonight; "out": he is here; and how it ended (BellChase.OVERS)
##   H -> C   thief_state(state)        BellChase.state(), ten times a second to everybody near
##   H -> C   thief_push(impulse)       a magpie has flown at you
##   H -> C   thief_prize(bell, full)   you helped: the village's thanks are yours (bell: a hand bell too; full: some of it waits for room)
##   C -> H   req_thief_grab()          I lay hold of him
##   C -> H   req_thief_swat(i)         I swing at magpie `i`

signal pushed(impulse: Vector3)
## `what` as in thief_told (every peer).
signal told(what: String)
signal prize(bell: bool, full: bool)

const EVERY := 0.1
const SEEN := 120.0
const NEAR := 75.0
## He comes while somebody is this near the middle of a village; and is told of at dusk this far off.
const COMES := 30.0
const HEARD_OF := 70.0
const PUSH := 4.5
const BELL := "hand_bell"
const THANKS := {"honey_cake": 1, "iron_ingot": 2}
## If he got away, he is back after this many days.
const SOONER := 1.0

var is_host := true
var local_peer := 1
var building: BuildingController
## Callable() -> VillageSync.awake; Callable() -> {peer: Node3D}; Callable() -> float: the time in days.
var awake: Callable
var bodies: Callable
var now: Callable
## HOST. Callable() -> float: how hard; how many days between two visits (0: never). Callable() -> bool: something else is going on.
var hardness: Callable
var thief_days: Callable
var busy: Callable
var transport: Callable

var chase: BellChase = null
## HOST. Somebody called him (/thief): the hour does not matter.
var called := false
## HOST. When he was last out, in days.
var last := -INF

var _since := 0.0
var _tick := 0.0
var _said_on := -1000.0
var _owed: Dictionary = {}  # HOST. peer -> {item: count}: what did not fit into their pack yet
var _silent := 0.0


func _physics_process(delta: float) -> void:
	if is_host:
		_tick += delta
		if _tick >= 1.0:
			_tick = 0.0
			tick()
		if chase != null:
			step(delta)
	elif chase != null:
		_silent += delta
		if _silent > 3.0:
			chase = null


# --- Where things are in a village (every peer) ---------------------------------------------------

## The four homes of the village round `middle` (VillageSync.awake's origin: the paving there; people stand one above it): {roofs, spots, hooks}: where he stands on each ridge, the
## ground before each bell, and [where the bell hangs, which way is out from the wall]. From the blocks as they are now.
static func layout(block_at: Callable, middle: Vector3i) -> Dictionary:
	var origin := middle + Vector3i.UP
	var roofs: Array[Vector3] = []
	var spots: Array[Vector3] = []
	var hooks: Array = []
	for side: Vector2i in Villages.SIDES:
		var out := Vector3i(side.x, 0, side.y)
		var along := Vector3i(side.y, 0, side.x)
		var best := origin + out * (Villages.FRONT + 4)
		var top := -1
		for far in range(Villages.FRONT + 1, Villages.FRONT + 8):
			var cell := origin + out * far
			for up in range(14, 1, -1):
				if BuildingController.is_solid(block_at.call(cell + Vector3i(0, up, 0))):
					if up > top:
						top = up
						best = cell + Vector3i(0, up + 1, 0)
					break
		roofs.append(Vector3(best) + Vector3(0.5, 0, 0.5))
		var spot := origin + out * Villages.RING
		var hook := [Vector3(spot + out) + Vector3(0.5, 2.2, 0.5), -Vector3(out)]
		for way: Vector2i in HANGS:
			var up := way.y
			var wall := origin + out * Villages.RING + along * way.x
			var far := 0
			while far < 6 and not BuildingController.is_solid(block_at.call(wall + Vector3i(0, up, 0))):
				wall += out
				far += 1
			var before := wall - out
			if far > 0 and far < 6 and _open(block_at, before) and _open(block_at, before + Vector3i.UP) and BuildingController.is_solid(block_at.call(before + Vector3i.DOWN)):
				spot = before
				hook = [Vector3(wall) + Vector3(0.5, up + 0.9, 0.5) - Vector3(out) * 0.5, -Vector3(out)]
				break
		spots.append(Vector3(spot) + Vector3(0.5, 0, 0.5))
		hooks.append(hook)
	return {"roofs": roofs, "spots": spots, "hooks": hooks}


## Where a bell may hang: so far to the side of the door, and so high: on the wall, or (a home on stilts) at the edge of its floor. (Main thread only.)
const HANGS: Array[Vector2i] = [Vector2i(3, 1), Vector2i(-3, 1), Vector2i(2, 1), Vector2i(-2, 1), Vector2i(4, 1), Vector2i(-4, 1),
	Vector2i(3, 2), Vector2i(-3, 2), Vector2i(2, 2), Vector2i(-2, 2)]


static func _open(block_at: Callable, cell: Vector3i) -> bool:
	return BlockLibrary.walk_through(block_at.call(cell))


# --- Host -----------------------------------------------------------------------------------------

func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


## The village (its id) whose middle is nearest to somebody, no more than `reach` away, or "".
func _village_near(reach: float) -> String:
	var best := ""
	var least := reach
	var all: Dictionary = awake.call()
	for id: String in all:
		for at: Vector3 in _people().values():
			var far := at.distance_to(Vector3(all[id].origin))
			if far < least:
				least = far
				best = id
	return best


## HOST. Once a second: is it his night, and is anybody there?
func tick() -> void:
	for peer: int in _owed.keys():
		_hand_over(peer)
	if not now.is_valid():
		return
	var t := float(now.call())
	var hour := fposmod(t, 1.0) * 24.0
	var night := hour >= StorySync.NIGHT_FROM or hour < StorySync.NIGHT_TO
	if chase != null:
		if chase.over == "" and not night and not called:
			chase.leave("dawn")
		return
	var days := float(thief_days.call()) if thief_days.is_valid() else 0.0
	if days <= 0.0:
		return
	if not is_finite(last):
		last = t - days + 1.0  # (a world he has not been to: tomorrow, so that he and the Snuffer are not out on the same night)
	if last > t:
		last = t  # (somebody has set the clock back)
	var due := t - last >= days - 0.4
	if due and hour >= RaidSync.DUSK and hour < StorySync.NIGHT_FROM and t - _said_on >= 0.5 and _village_near(HEARD_OF) != "":
		_said_on = t
		_tell_all("dusk")
	if due and night and not (busy.is_valid() and busy.call()):
		begin()


## HOST. He is on a roof of the village somebody is in. `p_called`: /thief, so he stays whatever the hour.
func begin(p_called := false) -> bool:
	var id := _village_near(COMES)
	if chase != null or id == "":
		return false
	var origin: Vector3i = awake.call()[id].origin
	var there := {}
	var all := _people()
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(Vector3(origin)) < NEAR:
			there[peer] = all[peer]
	var l := layout(building.block_at, origin)
	var c := BellChase.new()
	c.floor_at = func(at: Vector3, reach: int) -> float: return RaidSync.ground(building, at, reach)
	c.hard = hardness.call() if hardness.is_valid() else 1.0
	c.begin(id, Vector3(origin) + Vector3(0.5, 1, 0.5), l.roofs, l.spots, there)
	chase = c
	called = p_called
	last = float(now.call()) if now.is_valid() else 0.0
	_tell_all("out")
	return true


## HOST.
func step(delta: float) -> void:
	var people := {}
	var all := _people()
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(chase.middle) < NEAR:
			people[peer] = all[peer]
	var was := chase.over
	chase.step(delta, people)
	for hit: Array in chase.hits:
		var impulse := (hit[1] as Vector3) * PUSH
		if hit[0] == local_peer:
			pushed.emit(impulse)
		else:
			_send(hit[0], &"thief_push", [impulse])
	chase.hits.clear()
	chase.saved.clear()
	if chase.over != was:
		_ended()
	_since += delta
	if _since >= EVERY or chase.gone:
		_since = 0.0
		for peer: int in all:
			if peer != local_peer and (all[peer] as Vector3).distance_to(chase.middle) < SEEN:
				_send(peer, &"thief_state", [chase.state()])
	if chase.gone:
		chase = null


func _ended() -> void:
	if chase.over == "driven":
		for peer: int in chase.helped:
			_give(peer)
	elif chase.over == "gone" and thief_days.is_valid():
		last -= maxf(float(thief_days.call()) - SOONER, 0.0)
	_tell_all(chase.over)


## What `peer` is owed, as far as there is room. True: that is all of it.
func _hand_over(peer: int) -> bool:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null:
		_owed.erase(peer)
		return true
	var left := {}
	for item: String in _owed.get(peer, {}):
		var over := inv.add(item, int(_owed[peer][item]))
		if over > 0:
			left[item] = over
	if left.is_empty():
		_owed.erase(peer)
	else:
		_owed[peer] = left
	return left.is_empty()


## The village's thanks for `peer`; and a bell of their own, if they carry none.
func _give(peer: int) -> void:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null:
		return
	var owed: Dictionary = _owed.get(peer, {})
	var bell := inv.count(BELL) == 0 and not owed.has(BELL)
	if bell:
		owed[BELL] = 1
	for item: String in THANKS:
		owed[item] = int(owed.get(item, 0)) + int(THANKS[item])
	_owed[peer] = owed
	var full := not _hand_over(peer)
	if peer == local_peer:
		prize.emit(bell, full)
	else:
		_send(peer, &"thief_prize", [bell, full])


## HOST.
func handle_grab(peer: int) -> bool:
	var at: Variant = _people().get(peer)
	return chase != null and at != null and chase.grab(peer, at)


## HOST.
func handle_swat(peer: int, i: int) -> bool:
	var at: Variant = _people().get(peer)
	return chase != null and at != null and chase.swat(peer, i, at)


func to_save() -> Dictionary:
	return {"last": last} if is_finite(last) else {}


func load_saved(d: Variant) -> void:
	if d is Dictionary and (d.get("last") is float or d.get("last") is int) and is_finite(float(d.last)):
		last = float(d.last)


# --- Every peer -----------------------------------------------------------------------------------

func request_grab() -> void:
	if is_host:
		handle_grab(local_peer)
	else:
		_send(1, &"req_thief_grab", [])


func request_swat(i: int) -> void:
	if is_host:
		handle_swat(local_peer, i)
	else:
		_send(1, &"req_thief_swat", [i])


## Where the compass leads while he is about, for a player at `at`, or null.
func goal(at: Vector3) -> Variant:
	return chase.pos + Vector3(0, 1.0, 0) if chase != null and chase.over == "" and at.distance_to(chase.middle) < SEEN else null


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if goal(at) == null:
		return {}
	return {"title": Strings.t("thief.goal.title"), "lines": [{"text": Strings.t("thief.goal.catch", {"done": chase.full - chase.nerve, "all": chase.full}), "done": false},
		{"text": Strings.t("thief.goal.bells", {"n": chase.in_sack(), "all": BellChase.BELLS}), "done": false}]}


func _tell_all(what: String) -> void:
	for peer: int in _people():
		if peer != local_peer:
			_send(peer, &"thief_told", [what])
	told.emit(what)


@rpc("any_peer", "call_remote", "reliable")
func req_thief_grab() -> void:
	if is_host:
		handle_grab(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_thief_swat(i: Variant) -> void:
	if is_host and i is int:
		handle_swat(multiplayer.get_remote_sender_id(), i)


@rpc("authority", "call_remote", "reliable")
func thief_told(what: Variant) -> void:
	if what is String and what != "" and (what in ["dusk", "out"] or BellChase.OVERS.has(what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func thief_prize(bell: Variant, full: Variant) -> void:
	if bell is bool and full is bool:
		prize.emit(bell, full)


@rpc("authority", "call_remote", "reliable")
func thief_push(impulse: Variant) -> void:
	if impulse is Vector3 and (impulse as Vector3).is_finite():
		pushed.emit((impulse as Vector3).limit_length(12.0))


@rpc("authority", "call_remote", "unreliable_ordered")
func thief_state(d: Variant) -> void:
	receive_state(d)


func receive_state(d: Variant) -> void:
	var c := chase if chase != null else BellChase.new()
	if c.take(d):
		chase = null if c.gone else c
		_silent = 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
