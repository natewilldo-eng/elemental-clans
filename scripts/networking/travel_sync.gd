class_name TravelSync
extends Node
## S5-35: going to another player, or bringing them to you. The HOST decides. The host's own player just does it;
## everyone else asks first, and the player they ask says yes or no.
##
##   C -> H   req_travel(to, kind)      kind "go" (me to them) or "bring" (them to me)
##   H -> C   asked(from, name, kind)   somebody asks you (name ""), nobody does any more
##   C -> H   answer(from, yes)
##   H -> C   go_to(at, yaw)            stand there now
##   H -> C   told(key, name)           what became of it (strings travel.<key>)
##
## You arrive on firm ground beside them. Pets that follow you catch up by themselves (PetBrain). Only who is asked
## can answer, a question lapses after ASK_SECONDS, and after a no the same question has to wait NO_SECONDS.

## On this peer: stand at `at`, facing `yaw`.
signal go(at: Vector3, yaw: float)
signal message(text: String)
## On this peer: somebody asks (or, with name "", the question is over).
signal question(from: int, name: String, kind: String)

const KINDS: Array[String] = ["go", "bring"]
const ASK_SECONDS := 30.0
const NO_SECONDS := 20.0

var is_host := true
var local_peer := 1
## HOST. As in PlaceSync.
var player_for: Callable
var block_at: Callable
## HOST. Callable(Vector3) -> Variant: PlaceSync.safe_spot, for where there is no firm ground beside them.
var safe_spot: Callable
## HOST. Callable(peer) -> bool: asleep or in a daze, so not to be moved.
var resting: Callable
## HOST. The JeepFleet, or null: who is moved gets out first.
var jeeps: JeepFleet
## Optional (tests).
var transport: Callable
var players_info: Callable

## HOST. asker -> {to, kind, left}: one question each.
var asks: Dictionary = {}
## On this peer: who is asking now: {from, name, kind}, or {}.
var asking: Dictionary = {}
var _refused: Dictionary = {}  # HOST. [asker, asked] -> seconds until they may ask again


func setup(host_mode: int) -> void:
	is_host = host_mode == 1


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if is_host and mm != null:
		mm.peer_left.connect(forget)


func _process(delta: float) -> void:
	if is_host:
		tick(delta)


## The local player wants to go to `to` ("go") or have them come ("bring").
func request(to: int, kind: String) -> void:
	if is_host:
		handle_request(local_peer, to, kind)
	else:
		_send(1, &"req_travel", [to, kind])


## The local player answers whoever asks them now.
func reply(yes: bool) -> void:
	if asking.is_empty():
		return
	var from: int = asking.from
	receive_question(0, "", "")
	if is_host:
		handle_answer(local_peer, from, yes)
	else:
		_send(1, &"answer", [from, yes])


# --- Host -----------------------------------------------------------------------------------------

## HOST. Returns "moved", "asked", or why not (also told to `sender`).
func handle_request(sender: int, to: Variant, kind: Variant) -> String:
	if not (to is int and kind is String and kind in KINDS) or to == sender or not _here(sender):
		return "bad"
	if not _here(to):
		return _tell(sender, "gone", to)
	if sender == 1:
		return _travel(sender, to, kind)
	if _refused.has([sender, to]):
		return _tell(sender, "wait", to)
	for other: int in asks:
		if int(asks[other].to) == to and other != sender:
			return _tell(sender, "busy", to)  # one question at a time
	if asks.has(sender):
		if asks[sender].to == to and asks[sender].kind == kind:
			return "asked"
		_drop(sender)
	asks[sender] = {"to": to, "kind": kind, "left": ASK_SECONDS}
	_to(to, &"asked", [sender, _name(sender), kind])
	return _tell(sender, "asked", to)


## HOST. `sender` answers `from`.
func handle_answer(sender: int, from: Variant, yes: Variant) -> String:
	if not (from is int and yes is bool) or not asks.has(from) or int(asks[from].to) != sender:
		return "bad"
	var kind: String = asks[from].kind
	asks.erase(from)
	if not yes:
		_refused[[from, sender]] = NO_SECONDS
		return _tell(from, "no", sender)
	return _travel(from, sender, kind)


## HOST. Counts the questions down.
func tick(delta: float) -> void:
	for from: int in asks.keys():
		asks[from].left -= delta
		if asks[from].left <= 0.0:
			_tell(from, "no_answer", asks[from].to)
			_drop(from)
	for pair: Array in _refused.keys():
		_refused[pair] -= delta
		if _refused[pair] <= 0.0:
			_refused.erase(pair)


## HOST. `peer` left: questions from and to them are over.
func forget(peer: int) -> void:
	for from: int in asks.keys():
		if from == peer:
			_drop(from)
		elif int(asks[from].to) == peer:
			_tell(from, "gone", peer)
			asks.erase(from)
	for pair: Array in _refused.keys():
		if peer in pair:
			_refused.erase(pair)


func _drop(from: int) -> void:
	var to: int = asks[from].to
	asks.erase(from)
	_to(to, &"asked", [0, "", ""])


## HOST. Moves `asker` to `other` ("go") or the other way round.
func _travel(asker: int, other: int, kind: String) -> String:
	var who := asker if kind == "go" else other
	var to := other if kind == "go" else asker
	if not (_here(who) and _here(to)):
		return _tell(asker, "gone", other)
	for peer: int in [who, asker]:
		if resting.is_valid() and resting.call(peer):
			return _tell(asker, "resting", peer)
	var body := player_for.call(to) as Node3D
	var at: Variant = spot_beside(body.global_position, jeeps != null and (jeeps.is_riding(to) or jeeps.is_afloat(to)))
	if at == null:
		return _tell(asker, "no_room", to)
	var way := body.global_position - (at as Vector3)
	way.y = 0.0
	move(who, at, atan2(-way.x, -way.z) if way.length() > 0.1 else body.global_rotation.y)  # facing them
	_tell(who, "arrived", to)
	_tell(to, "came", who)
	return "moved"


## HOST. `who` gets out of whatever they sit in, and stands at `at`.
func move(who: int, at: Vector3, yaw: float) -> void:
	if jeeps != null:
		for j in jeeps.jeeps + (jeeps.others.jeeps if jeeps.others != null else [] as Array[JeepSync]):
			j.get_out(who)
		if jeeps.boats != null:
			jeeps.boats.get_out(who)
		if jeeps.sleds != null:
			jeeps.sleds.get_out(who)
		if jeeps.skiffs != null:
			jeeps.skiffs.get_out(who)
		if jeeps.subs != null:
			jeeps.subs.get_out(who)
		if jeeps.sleigh != null:
			jeeps.sleigh.get_out(who)
	_to(who, &"go_to", [at, yaw])


## HOST. Firm ground beside `pos` with room to stand, or else as PlaceSync.safe_spot (the ground below someone who
## glides, the water by a swimmer), or null. `wide`: further off, clear of the jeep they sit in.
func spot_beside(pos: Vector3, wide: bool = false) -> Variant:
	var cell := Vector3i((pos + Vector3(0, 0.05, 0)).floor())
	for far: int in ([3, 4] if wide else [1]):
		for up: int in ([0, 1, -1, -2] if wide else [0, 1, -1]):
			for d: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]:
				var at := cell + d * far + Vector3i(0, up, 0)
				if _open(at) and _open(at + Vector3i.UP) and BuildingController.is_solid(block_at.call(at + Vector3i.DOWN)):
					return Vector3(at) + Vector3(0.5, 0.05, 0.5)
	return safe_spot.call(pos) if safe_spot.is_valid() else null


func _open(cell: Vector3i) -> bool:
	var id: int = block_at.call(cell)
	return BlockLibrary.walk_through(id) and not BlockLibrary.is_water(id)


func _here(peer: int) -> bool:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	return body is Node3D and is_instance_valid(body) and (body as Node3D).is_inside_tree()


## HOST. Tells `peer` what became of it. Returns `key`.
func _tell(peer: int, key: String, about: int) -> String:
	_to(peer, &"told", [key, _name(about)])
	return key


func _name(peer: int) -> String:
	var info: Dictionary = {}
	if players_info.is_valid():
		info = players_info.call()
	elif is_inside_tree():
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			info = mm.players
	var entry: Variant = info.get(peer)
	return str(entry.get("name", "")) if entry is Dictionary else ""


func _to(peer: int, method: StringName, args: Array) -> void:
	if peer != local_peer:
		_send(peer, method, args)
		return
	match method:
		&"asked": receive_question(args[0], args[1], args[2])
		&"go_to": receive_go(args[0], args[1])
		&"told": receive_told(args[0], args[1])


# --- On every peer --------------------------------------------------------------------------------

func receive_question(from: Variant, who: Variant, kind: Variant) -> void:
	if not (from is int and who is String and kind is String):
		return
	asking = {"from": from, "name": who, "kind": kind} if from != 0 and kind in KINDS else {}
	question.emit(from if not asking.is_empty() else 0, who if not asking.is_empty() else "", kind)


func receive_go(at: Variant, yaw: Variant) -> void:
	if at is Vector3 and (at as Vector3).is_finite() and yaw is float and is_finite(yaw):
		go.emit(at, yaw)


func receive_told(key: Variant, who: Variant) -> void:
	if key is String and who is String:
		var line := "travel." + str(key)
		if Strings.has(line):
			message.emit(Strings.t(line, {"name": who}))


@rpc("any_peer", "call_remote", "reliable")
func req_travel(to: Variant, kind: Variant) -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id(), to, kind)


@rpc("any_peer", "call_remote", "reliable")
func answer(from: Variant, yes: Variant) -> void:
	if is_host:
		handle_answer(multiplayer.get_remote_sender_id(), from, yes)


@rpc("authority", "call_remote", "reliable")
func asked(from: Variant, who: Variant, kind: Variant) -> void:
	receive_question(from, who, kind)


@rpc("authority", "call_remote", "reliable")
func go_to(at: Variant, yaw: Variant) -> void:
	receive_go(at, yaw)


@rpc("authority", "call_remote", "reliable")
func told(key: Variant, who: Variant) -> void:
	receive_told(key, who)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
