class_name FishingSync
extends Node
## S8-9: fishing. Right click with a rod casts the float onto water; after a while it dips, and a right click just then
## brings in the catch. The HOST decides when something bites and what it is; everybody sees the lines (FishingView).
##
##   C -> H   req_cast(top)            cast onto the water under the open cell `top`
##   C -> H   req_reel()               pull it in
##   H -> C   line_out(peer, at)       `peer`'s float lies at `at`
##   H -> C   line_bite(peer)          something bites, for Fishing.open_for() seconds
##   H -> C   line_in(peer, item)      `peer` has it in again, with `item` on it ("": nothing)
##   H -> C   fishing_told(what)       a message (TOLD)

signal told(text: String)
## Every peer: `peer` cast, something bites, or the line is in again.
signal cast(peer: int, at: Vector3)
signal bites(peer: int)
signal reeled(peer: int, item: String)

## Where the water's surface is in its cell, from the open cell above it.
const SURFACE := -0.12
## Further than this from the float (blocks beyond Fishing.reach) and the line comes in.
const SLACK := 5.0
## The host allows this much longer for a click to arrive.
const GRACE := 0.45
const GAP := 300
const TOLD := {"cast": "fishing.cast", "small": "fishing.small", "far": "fishing.far", "early": "fishing.early", "away": "fishing.away", "no_space": "fishing.no_space"}

var building: BuildingController
var is_host := true
var local_peer := BuildingController.LOCAL_PLAYER_ID
## HOST. Callable() -> {peer: Node3D}.
var bodies: Callable
## HOST. Callable() -> float: the hour; Callable() -> bool: does it rain?
var hour: Callable
var raining: Callable
var transport: Callable
var rng := RandomNumberGenerator.new()
## Every peer: peer -> {at: Vector3}; on the HOST also next: seconds until a bite, open: seconds left of one.
var lines: Dictionary = {}
var _last: Dictionary = {}
var _knows_how := false  # this player was told what to wait for


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1


func _process(delta: float) -> void:
	if is_host and building != null:
		tick(delta)


## True while this player's float is out.
func is_out() -> bool:
	return lines.has(local_peer)


## This player clicked with the rod; `top`: the open cell over the water they look at, or null.
func use(top: Variant) -> void:
	if is_out():
		if is_host:
			handle_reel(local_peer)
		else:
			_send(1, &"req_reel", [])
	elif top is Vector3i:
		if is_host:
			handle_cast(local_peer, top)
		else:
			_send(1, &"req_cast", [top])
	else:
		told.emit(Strings.t("fishing.hint"))


## HOST. Returns "" or why not.
func handle_cast(peer: int, top: Variant) -> String:
	var body := _body(peer)
	if not top is Vector3i or body == null or lines.has(peer) or not _too_soon_over(peer):
		return "malformed"
	var inv: Inventory = building.inventories.get(peer)
	if inv == null or inv.count(Fishing.ROD) == 0:
		return "no_rod"
	var at := Vector3(top) + Vector3(0.5, SURFACE, 0.5)
	if body.global_position.distance_to(at) > Fishing.reach() + 3.0:
		return _tell(peer, "far")
	if not Fishing.enough_water(building.block_at, top):
		return _tell(peer, "small")
	lines[peer] = {"at": at, "next": _wait(), "open": 0.0}
	_all(&"line_out", [peer, at])
	_is_out(peer, at)
	return ""


## HOST. Returns what is on the line, or why there is nothing.
func handle_reel(peer: int) -> String:
	if not lines.has(peer) or not _too_soon_over(peer):
		return "malformed"
	var line: Dictionary = lines[peer]
	if float(line.open) <= 0.0:
		_in(peer, "")
		return _tell(peer, "early")
	var at: Vector3 = line.at
	var dark := hour.is_valid() and LanternWalk.is_dark(hour.call())
	var item := Fishing.pick(Fishing.is_sea(building.edit_log.world_seed, floori(at.x), floori(at.z)), dark, rng.randf())
	var inv: Inventory = building.inventories.get(peer)
	if inv == null or inv.add(item, 1) != 0:
		_in(peer, "")
		return _tell(peer, "no_space")
	_in(peer, item)
	return item


## HOST. Time goes by.
func tick(delta: float) -> void:
	for peer: int in lines.keys():
		var line: Dictionary = lines[peer]
		var body := _body(peer)
		if body == null or body.global_position.distance_to(line.at) > Fishing.reach() + SLACK or not _holds_rod(peer, body) \
				or not BlockLibrary.is_water(building.block_at(Vector3i((line.at as Vector3).floor()))):
			_in(peer, "")
			continue
		if float(line.open) > 0.0:
			line.open = float(line.open) - delta
			if float(line.open) <= 0.0:
				line.next = _wait()
				_tell(peer, "away")
			continue
		line.next = float(line.next) - delta
		if float(line.next) <= 0.0:
			line.open = Fishing.open_for() + (GRACE if peer != BuildingController.LOCAL_PLAYER_ID else 0.0)
			_all(&"line_bite", [peer])
			bites.emit(peer)


func _wait() -> float:
	return Fishing.wait(rng.randf(), raining.is_valid() and raining.call())


func _holds_rod(peer: int, body: Node3D) -> bool:
	if body is PlayerController and (body as PlayerController).held.trim_suffix(HeldTool.ENCHANTED) != Fishing.ROD:
		return false
	var inv: Inventory = building.inventories.get(peer)
	return inv != null and inv.count(Fishing.ROD) > 0


func _is_out(peer: int, at: Vector3) -> void:
	cast.emit(peer, at)
	if peer == local_peer and not _knows_how:
		_knows_how = true
		show_told("cast")


func _in(peer: int, item: String) -> void:
	lines.erase(peer)
	_all(&"line_in", [peer, item])
	reeled.emit(peer, item)
	if peer == local_peer:
		_say_catch(item)


func _too_soon_over(peer: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(peer, -100000)) < GAP:
		return false
	_last[peer] = now
	return true


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var b: Variant = all.get(peer)
	return b if is_instance_valid(b) else null


func _say_catch(item: String) -> void:
	if item != "":
		told.emit(Strings.t("fishing.caught", {"item": building.registry.display_name(item)}))


func _tell(peer: int, what: String) -> String:
	if peer == BuildingController.LOCAL_PLAYER_ID and not transport.is_valid():
		show_told(what)
	else:
		_send(peer, &"fishing_told", [what])
	return what


func show_told(what: Variant) -> void:
	if what is String and TOLD.has(what):
		told.emit(Strings.t(TOLD[what]))


func _all(method: StringName, args: Array) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, method, args)


func receive_out(peer: Variant, at: Variant) -> void:
	if peer is int and at is Vector3 and (at as Vector3).is_finite():
		lines[peer] = {"at": at}
		_is_out(peer, at)


func receive_bite(peer: Variant) -> void:
	if peer is int and lines.has(peer):
		bites.emit(peer)


func receive_in(peer: Variant, item: Variant) -> void:
	if peer is int and item is String and lines.has(peer) and (item == "" or building.registry.has_item(item)):
		lines.erase(peer)
		reeled.emit(peer, item)
		if peer == local_peer:
			_say_catch(item)


@rpc("any_peer", "call_remote", "reliable")
func req_cast(top: Variant) -> void:
	if is_host and building != null:
		handle_cast(multiplayer.get_remote_sender_id(), top)


@rpc("any_peer", "call_remote", "reliable")
func req_reel() -> void:
	if is_host and building != null:
		handle_reel(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func line_out(peer: Variant, at: Variant) -> void:
	receive_out(peer, at)


@rpc("authority", "call_remote", "reliable")
func line_bite(peer: Variant) -> void:
	receive_bite(peer)


@rpc("authority", "call_remote", "reliable")
func line_in(peer: Variant, item: Variant) -> void:
	receive_in(peer, item)


@rpc("authority", "call_remote", "reliable")
func fishing_told(what: Variant) -> void:
	show_told(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
