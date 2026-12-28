class_name ParentSync
extends Node
## S5-18: the host's parent controls for everyone in its game. While break time is on in the host's parent
## settings, the host keeps a clock (BreakTime.for_guest) for each guest and tells them when they are on a
## break or have a task to do; their break screen (BreakScreen) shows that instead of anything set on their
## own PC. Off: guests keep their own PC's settings, as before.
## Everyone takes a break together: when the host's own play time is up, the break starts for every guest too,
## however long they have been in (except one still playing on time earned with a task).
##
##   C -> H   req_parent_state()              the guest's world is ready
##   H -> C   parent_state(state)             when it changes and every RESEND seconds (see state_of)
##   C -> H   req_break_entry(proof, code)    what was typed: proof of the PIN and the code's hash, never the PIN
##   H -> C   break_entry_result(result, locked)   "", "wrong" or "locked", and for how many seconds
##   H -> C   parent_prize(error, item, count)     a finished task's prize (RewardSync.give_prize)
## The world adds this node (named "ParentSync") from its first frame and calls attach() later.

## Guest: the host's word changed (see `state`).
signal state_changed
signal entry_answered(result: String, locked: int)
signal prize_given(error: String, item: String, count: int)

const RESEND := 10.0
const SAVE_EVERY := 30.0
const REWARD_RETRY := 20.0

var is_host := true
## HOST. The host's own settings (the same object its break screen uses).
var rules: BreakTime
var rewards: RewardSync
## HOST. False when the host keeps the world open without playing (S5-20).
var host_plays := true
## HOST. peer -> BreakTime, of the guests whose world is ready.
var clocks: Dictionary = {}
## GUEST. What the host last said ({} until it has): {on, phase, left, task, number, total, codes, salt, nonce}.
var state: Dictionary = {}
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable(peer) -> String: that player's ID.
var player_id_for: Callable

var _ids: Dictionary = {}  # peer -> player ID, also for the last save, when everyone has just left
var _nonces: Dictionary = {}
var _told: Dictionary = {}  # peer -> what it was last told that matters, to tell it when that changes
var _since_told: Dictionary = {}
var _prize_wait: Dictionary = {}
var _save_left := SAVE_EVERY
var _shared_break := 0  # HOST: when the host's last break that everyone was sent on ends
var _left := 0.0


func attach(p_rules: BreakTime, p_rewards: RewardSync, host_mode: int = -1) -> void:
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	rules = p_rules
	rewards = p_rewards
	if is_host:
		_shared_break = rules.break_until if rules != null else 0  # (one from an earlier session is only the host's)
		if not multiplayer.peer_disconnected.is_connected(forget):
			multiplayer.peer_disconnected.connect(forget)
	else:
		_send(1, &"req_parent_state", [])


## GUEST. True while the host's controls hold here.
func governs() -> bool:
	return not is_host and state.get("on") == true


## GUEST. Seconds left of the break (counted down here between messages).
func break_left() -> int:
	return maxi(ceili(_left), 0)


## GUEST. Sends what was typed on the break screen: `pin` or an unlock `code`.
func submit(pin: String, code: String) -> void:
	var salt := str(state.get("salt", ""))
	_send(1, &"req_break_entry", [BreakTime.prove(BreakTime.hash_pin(pin, salt), str(state.get("nonce", ""))), BreakTime.hash_code(code, salt)])


## HOST. A guest left: what it had done so far is kept under its player ID.
func forget(peer: int) -> void:
	if clocks.has(peer):
		(clocks[peer] as BreakTime).save()
		for d: Dictionary in [clocks, _ids, _nonces, _told, _since_told, _prize_wait]:
			d.erase(peer)


## HOST. `peer`'s world is ready.
func handle_ready(peer: int) -> void:
	_ids.erase(peer)
	_ids[peer] = _player_id(peer)
	clocks[peer] = BreakTime.for_guest(rules, _ids[peer])
	if rules.note_person(_ids[peer], name_of(peer)):
		rules.save()
	_tell(peer)


## HOST. `peer` typed something. Returns "", "wrong" or "locked".
func handle_entry(peer: int, proof: Variant, code: Variant, now: int = -1) -> String:
	if not clocks.has(peer) or not proof is String or not code is String:
		return "wrong"
	var clock: BreakTime = clocks[peer]
	var result := clock.enter_proof(proof, _nonces.get(peer, ""), code, now)
	if result == "":
		clock.save()
	_send(peer, &"break_entry_result", [result, clock.locked_for(now)])
	_tell(peer)  # (with a new nonce: the last one is spent)
	return result


## HOST. What guest `peer` is told.
func state_of(peer: int, now: int = -1) -> Dictionary:
	var c: BreakTime = clocks[peer]
	if not c.enabled:
		return {"on": false}
	var ph := c.phase(now)
	var out := {"on": true, "phase": ph, "left": c.break_left(now), "salt": c.salt(), "nonce": _nonces.get(peer, "")}
	var tasks := c.mine
	if ph == "task" and c.task_next < tasks.size():
		out.merge({"task": c.task, "number": c.task_next + 1, "total": tasks.size(), "codes": not (tasks[c.task_next].codes as Array).is_empty(),
			"minutes": int(tasks[c.task_next].minutes), "prize": str(tasks[c.task_next].get("prize", ""))})
	return out


## HOST. After the parent changed something: everyone follows at once.
func refresh() -> void:
	if is_host:
		tick(0.0)


func _process(delta: float) -> void:
	if is_host:
		if rules != null:
			tick(delta)
	else:
		_left -= delta


## HOST. Runs every guest's clock.
func tick(delta: float, now: int = -1) -> void:
	_break_together(now)
	for peer: int in clocks:
		var c: BreakTime = clocks[peer]
		c.follow_rules()
		c.tick(delta, now)
		_since_told[peer] = float(_since_told.get(peer, 0.0)) + delta
		if _gist(c, now) != _told.get(peer) or float(_since_told[peer]) >= RESEND:
			_tell(peer, now)
		_hand_out(peer, c, delta)
	_save_left -= delta
	if _save_left <= 0.0:
		_save_left = SAVE_EVERY
		save_all()


## The host's break has just started: every guest's does too.
func _break_together(now: int) -> void:
	if not host_plays or rules.phase(now) != "break" or rules.break_until == _shared_break:
		return
	_shared_break = rules.break_until
	for peer: int in clocks:
		var c: BreakTime = clocks[peer]
		c.follow_rules()
		if c.phase(now) == "play" and c.allowed == 0 and c.played >= 0.0:
			c.start_break(now)
			c.break_until = rules.break_until


func save_all() -> void:
	if rules == null or clocks.is_empty():
		return
	for peer: int in clocks:
		rules.guests[_player_id(peer)] = (clocks[peer] as BreakTime).progress()
	rules.save()


func _exit_tree() -> void:
	if is_host:
		save_all()


## A finished task's prize, once they are playing again (tried again while their pack is full).
func _hand_out(peer: int, c: BreakTime, delta: float) -> void:
	if rewards == null or c.rewards_waiting <= 0 or c.phase() != "play":
		return
	_prize_wait[peer] = float(_prize_wait.get(peer, 0.0)) - delta
	if float(_prize_wait[peer]) > 0.0:
		return
	_prize_wait[peer] = REWARD_RETRY
	var error := rewards.give_prize(peer, c.next_prize())
	if error == "":
		c.reward_given()
		_prize_wait[peer] = 1.0
		_send(peer, &"parent_prize", ["", rewards.last_prize.item, rewards.last_prize.count])
	elif error == "no_space":
		_send(peer, &"parent_prize", [error, "", 0])


static func _gist(c: BreakTime, now: int) -> Array:
	return [c.enabled, c.phase(now), c.break_until, c.task_next, c.task, c.mine.size()]


func _tell(peer: int, now: int = -1) -> void:
	_nonces[peer] = Crypto.new().generate_random_bytes(12).hex_encode()
	_since_told[peer] = 0.0
	_told[peer] = _gist(clocks[peer], now)
	_send(peer, &"parent_state", [state_of(peer, now)])


# --- RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func req_parent_state() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and rules != null and _is_joined(sender):
		handle_ready(sender)


@rpc("any_peer", "call_remote", "reliable")
func req_break_entry(proof: Variant, code: Variant) -> void:
	if is_host:
		handle_entry(multiplayer.get_remote_sender_id(), proof, code)


@rpc("authority", "call_remote", "reliable")
func parent_state(p_state: Variant) -> void:
	if is_host or not p_state is Dictionary:
		return
	var s: Dictionary = p_state
	if not s.get("on") is bool or (s.on and not s.get("phase") in ["play", "break", "task"]):
		return
	state = s
	_left = float(JsonUtil.int_or(s.get("left"), 0))
	state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func break_entry_result(result: Variant, locked: Variant) -> void:
	entry_answered.emit(str(result), JsonUtil.int_or(locked, 0))


@rpc("authority", "call_remote", "reliable")
func parent_prize(error: Variant, item: Variant, count: Variant) -> void:
	prize_given.emit(str(error), str(item), JsonUtil.int_or(count, 1))


# --- Internals ---

func _player_id(peer: int) -> String:
	if _ids.has(peer):
		return _ids[peer]
	if player_id_for.is_valid():
		return str(player_id_for.call(peer))
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(peer):
		return str(mm.players[peer].get("id", str(peer)))
	return str(peer)


## The name to show the parent for `peer`.
func name_of(peer: int) -> String:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return str(mm.players[peer].get("name", peer)) if mm != null and mm.players.has(peer) else str(peer)


func _is_joined(id: int) -> bool:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm != null and mm.players.has(id)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	else:
		callv(&"rpc_id", [peer, method] + args)
