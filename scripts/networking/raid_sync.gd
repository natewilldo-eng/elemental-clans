class_name RaidSync
extends Node
## S13-4: the Snuffer's walks through the silent valley (NightRaid). Every few nights (Difficulty.raid_days; never in Peaceful) he is out, if
## at least one lamp beyond Orsa's burns; whoever is in the valley then can catch him at it. Nights when nobody is there cost nothing.
## HOST decides everything: when he comes, where he walks, whom he reaches, and what those who drive him off are given. Never saved, but for
## when he was last out (StorySync.last_raid).
##
##   H -> C   raid_told(what)         "dusk": he will be out tonight; "out": he is; and how it ended (NightRaid.OVERS)
##   H -> C   raid_state(state)       NightRaid.state(), ten times a second to everybody near
##   H -> C   raid_knock(impulse)     his pole or a shade has reached you
##   H -> C   raid_prize(first, full) you helped: what he dropped is yours (first: his hat too; full: some of it waits until there is room)
##   C -> H   req_raid_flare()        I raise my light
##   C -> H   req_raid_swing(i)       I swing at shade `i`

## The player here is knocked back.
signal knocked(impulse: Vector3)
## `what` as in raid_told (every peer).
signal told(what: String)
## The player here has been given what he dropped.
signal prize(first: bool, full: bool)
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)

const EVERY := 0.1
## Who is this near is told where he is, and counts for him.
const SEEN := 110.0
const NEAR := 60.0
## The lamp he goes for is at least this far from everybody, if there is one: time to run there.
const HEAD_START := 25.0
const DUSK := 19.0
const KEEPSAKE := "snuffer_hat"
const DROPS := {"lantern": 1, "iron_ingot": 2}

var is_host := true
var local_peer := 1
var story: StorySync
var building: BuildingController
var accessories: AccessoryStore
## Callable() -> {peer: Node3D}; Callable(peer) -> String: a player's ID.
var bodies: Callable
var id_for: Callable
## HOST. Callable() -> float: how hard (Snuffer.hard); how many days between two walks (0: never). Callable(peer, half hearts, least left).
var hardness: Callable
var raid_days: Callable
var hurt: Callable
## HOST. Callable(peer) -> bool: they carry something that gives light.
var has_light: Callable
var transport: Callable

var raid: NightRaid = null

## HOST. Somebody called him out (/raid): the hour does not matter.
var called := false

var _since := 0.0
var _tick := 0.0
var _said_on := -1000.0
var _owed: Dictionary = {}  # HOST. peer -> {item: count}: what did not fit into their pack yet
var _silent := 0.0  # CLIENT: how long since the last word of him


func _physics_process(delta: float) -> void:
	if raid == null and not is_host:
		return
	if is_host:
		_tick += delta
		if _tick >= 1.0:
			_tick = 0.0
			tick()
		if raid != null:
			step(delta)
	else:
		_silent += delta
		if _silent > 3.0:  # (they went away, or the host forgot them)
			raid = null


# --- Host -----------------------------------------------------------------------------------------

## The lamps he may go for: id -> where the flame is.
func lamps() -> Dictionary:
	var out := {}
	for id: String in story.lit:
		var cell: Variant = story.cell_of(id) if id != SilentValley.DOORSTEP else null
		if cell != null:
			out[id] = Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	return out


func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


## HOST. Once a second: is it his night, and is anybody there?
func tick() -> void:
	for peer: int in _owed.keys():
		_hand_over(peer)
	if story == null or story.valley.is_empty() or not story.now.is_valid():
		return
	var t := float(story.now.call())
	var hour := fposmod(t, 1.0) * 24.0
	var night := hour >= StorySync.NIGHT_FROM or hour < StorySync.NIGHT_TO
	if raid != null:
		if raid.over == "" and (not night and not called or lamps().get(raid.id) == null):
			raid.leave("dawn")
		return
	var days := float(raid_days.call()) if raid_days.is_valid() else 0.0
	if days <= 0.0 or lamps().is_empty():
		return
	if story.last_raid > t:
		story.last_raid = t  # (somebody has set the clock back)
	# (counted from evening to evening, however late he was out)
	var due := t - story.last_raid >= days - 0.4
	if due and hour >= DUSK and hour < StorySync.NIGHT_FROM and t - _said_on >= days - 0.4:
		_said_on = t
		_tell_all("dusk")
	if due and night:
		begin()


## HOST. He sets out, if somebody is in the valley to see it. `p_called`: /raid, so he stays whatever the hour.
func begin(p_called := false) -> bool:
	var there := {}
	var all := _people()
	for peer: int in all:
		var at: Vector3 = all[peer]
		if SilentValley.inside(Vector2(at.x, at.z), story.valley.center) > 0.2 and at.y > TerrainGenerator.SEA_LEVEL - 4:
			there[peer] = at
	if raid != null or there.is_empty():
		return false
	var burning := lamps()
	var best := ""
	var least := INF
	for id: String in burning:
		var near := INF
		for at: Vector3 in there.values():
			near = minf(near, at.distance_to(burning[id]))
		var cost := near + (100.0 if near < HEAD_START else 0.0)
		if cost < least:
			least = cost
			best = id
	if best == "":
		return false
	var r := NightRaid.new()
	r.floor_at = floor_at
	r.hard = hardness.call() if hardness.is_valid() else 1.0
	if not r.begin(best, burning[best], there):
		return false
	raid = r
	called = p_called
	story.last_raid = float(story.now.call())
	_tell_all("out")
	return true


## HOST. The ground to stand on at `at`, no more than `reach` blocks up or down from there; or NAN.
func floor_at(at: Vector3, reach: int) -> float:
	return ground(building, at, reach)


## The same for anybody who walks over the land (S14-1).
static func ground(blocks: BuildingController, at: Vector3, reach: int) -> float:
	var c := Vector3i(at.floor())
	for k in reach * 2 + 1:
		@warning_ignore("integer_division")
		var cell := c + Vector3i(0, (k + 1) / 2 * (1 if k % 2 == 1 else -1), 0)
		var under := blocks.block_at(cell + Vector3i.DOWN)
		if BuildingController.is_solid(under) and not BlockLibrary.is_leaves(under) and _is_free(blocks, cell) and _is_free(blocks, cell + Vector3i.UP):
			return float(cell.y)
	return NAN


static func _is_free(blocks: BuildingController, cell: Vector3i) -> bool:
	var id := blocks.block_at(cell)
	return not BlockLibrary.is_water(id) and (BlockLibrary.walk_through(id) or BlockLibrary.is_leaves(id))


## HOST.
func step(delta: float) -> void:
	var people := {}
	var carry := {}
	var all := _people()
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(raid.pos) < NEAR:
			people[peer] = all[peer]
			carry[peer] = not has_light.is_valid() or bool(has_light.call(peer))
	var was := raid.over
	raid.step(delta, people, carry)
	for hit: Array in raid.hits:
		_knock(hit)
	raid.hits.clear()
	if raid.over != was:
		_ended()
	_since += delta
	if _since >= EVERY or raid.gone:
		_since = 0.0
		for peer: int in all:
			if peer != local_peer and (all[peer] as Vector3).distance_to(raid.pos) < SEEN:
				_send(peer, &"raid_state", [raid.state()])
	if raid.gone:
		raid = null


func _ended() -> void:
	if raid.over == "out":
		story.put_out(raid.id, true)
	elif raid.over == "driven":
		for peer: int in raid.helped:
			_give(peer)
	_tell_all(raid.over)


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


## What he has dropped, for `peer`; and his hat, the first time.
func _give(peer: int) -> void:
	if building.inventories.get(peer) == null:
		return
	var owed: Dictionary = _owed.get(peer, {})
	for item: String in DROPS:
		owed[item] = int(owed.get(item, 0)) + int(DROPS[item])
	_owed[peer] = owed
	var full := not _hand_over(peer)
	var id: String = id_for.call(peer) if id_for.is_valid() else ""
	var first := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
	if first:
		keepsake_given.emit(peer)
	if peer == local_peer:
		prize.emit(first, full)
	else:
		_send(peer, &"raid_prize", [first, full])


func _knock(hit: Array) -> void:
	var peer: int = hit[0]
	var impulse := (hit[1] as Vector3) * float(HeartSync.KNOCK[hit[2]]) + Vector3(0, 0.0 if hit[2] == "shade" else 2.5, 0)
	if hit[2] == "pole" and hurt.is_valid():
		hurt.call(peer, HeartSync.POLE_HURTS, HeartSync.LEAST_LEFT)
	if peer == local_peer:
		knocked.emit(impulse)
	else:
		_send(peer, &"raid_knock", [impulse])


## HOST.
func handle_flare(peer: int) -> bool:
	var at: Variant = _people().get(peer)
	return raid != null and at != null and raid.flare(peer, at)


## HOST.
func handle_swing(peer: int, i: int) -> bool:
	var at: Variant = _people().get(peer)
	return raid != null and at != null and raid.swing(peer, i, at)


# --- Every peer -----------------------------------------------------------------------------------

func request_flare() -> void:
	if is_host:
		handle_flare(local_peer)
	else:
		_send(1, &"req_raid_flare", [])


func request_swing(i: int) -> void:
	if is_host:
		handle_swing(local_peer, i)
	else:
		_send(1, &"req_raid_swing", [i])


## Where the compass leads while he is out, for a player at `at`: the lamp he is after, or null.
func goal(at: Vector3) -> Variant:
	return raid.lamp + Vector3(0, 0.5, 0) if raid != null and raid.over == "" and at.distance_to(raid.lamp) < SilentValley.RADIUS else null


## For the card of what is to do here (PlaceGoals.at).
func goals_at(at: Vector3) -> Dictionary:
	if goal(at) == null:
		return {}
	return {"title": Strings.t("raid.goal.title"), "lines": [{"text": Strings.t("raid.goal.lamp", {"lamp": Strings.t("heart.answer.%s" % raid.id.get_file())}), "done": false},
		{"text": Strings.t("raid.goal.nerve", {"done": raid.full - raid.nerve, "all": raid.full}), "done": false},
		{"text": Strings.t("raid.goal.glow", {"left": roundi(raid.glow / NightRaid.DIMS), "all": 3}), "done": false}]}


func _tell_all(what: String) -> void:
	for peer in story._others():
		_send(peer, &"raid_told", [what])
	told.emit(what)


@rpc("any_peer", "call_remote", "reliable")
func req_raid_flare() -> void:
	if is_host:
		handle_flare(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_raid_swing(i: Variant) -> void:
	if is_host and i is int:
		handle_swing(multiplayer.get_remote_sender_id(), i)


@rpc("authority", "call_remote", "reliable")
func raid_told(what: Variant) -> void:
	if what is String and what != "" and (what in ["dusk", "out"] or NightRaid.OVERS.has(what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func raid_prize(first: Variant, full: Variant) -> void:
	if first is bool and full is bool:
		prize.emit(first, full)


@rpc("authority", "call_remote", "reliable")
func raid_knock(impulse: Variant) -> void:
	if impulse is Vector3 and (impulse as Vector3).is_finite():
		knocked.emit((impulse as Vector3).limit_length(12.0))


@rpc("authority", "call_remote", "unreliable_ordered")
func raid_state(d: Variant) -> void:
	receive_state(d)


func receive_state(d: Variant) -> void:
	var r := raid if raid != null else NightRaid.new()
	if r.take(d):
		raid = null if r.gone else r
		_silent = 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
