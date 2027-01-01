class_name StormWinds
extends Node
## S23-2: the winds of the Storm Isles, for the player here: a river of wind carries whoever steps into it to the next isle; whoever falls off
## an isle is caught and set down on it again, unhurt; and the storm holds everybody back from the Eye. Each peer moves its own player, as an
## updraft does, and the others see them glide. The HOST brings the pets after them. Nothing is sent.

## Something to say to the player here: "ui.storm.<what>".
signal told(what: String)

const SPEED := 17.0
const HOME_SPEED := 24.0
const CATCH_SPEED := 30.0
const SEA_SPEED := 36.0
## This near to where a wind begins (over the ground, and up or down) it takes you.
const TAKES := 2.1
const TAKES_UP := 3.0
## So far under the grass of an isle whoever fell off it is caught.
const FALLEN := 24.0
const TELL_AGAIN := 25.0
const PETS_EVERY := 0.7

## Callable() -> PlayerController or null.
var me: Callable
## Callable() -> bool: does the great spire burn? (Until then the storm lets nobody near.)
var open: Callable
## Callable() -> bool: has the player here been to the isles? (Then a wind goes up to them from Lightspire's first camp, too.)
var been: Callable
## S23-3. Callable(at) -> Vector3: the gust that blows there now (the Bellows). Optional.
var gale: Callable
## HOST. Callable() -> {peer: Node3D}, and the pets. Optional.
var bodies: Callable
var pets: PetSync
var world_seed := 0
var is_host := true

## What carries the player here now: {points, at (blocks along it), speed, to}, or {}.
var ride: Dictionary = {}
var _isle: Dictionary = {}  # the isle they last stood on
var _where := Vector3.ZERO  # (where the wind put them last: if they are not there somebody else has taken them)
var _told_left := 0.0
var _pets_left := 0.0
var _arrived := false
var _outside := true


func setup(p_seed: int, host: bool) -> void:
	world_seed = p_seed
	is_host = host
	set_physics_process(StormIsles.exists())


func _physics_process(delta: float) -> void:
	_told_left = maxf(0.0, _told_left - delta)
	if is_host and pets != null:
		_pets_left -= delta
		if _pets_left <= 0.0:
			_pets_left = PETS_EVERY
			bring_pets()
	var p: PlayerController = me.call() if me.is_valid() else null
	if p != null:
		step(p, delta)


## One step for player `p`.
func step(p: PlayerController, delta: float) -> void:
	var pos := p.global_position
	if not ride.is_empty():
		if not p.riding or pos.distance_to(_where) > 4.0:
			ride = {}  # (they woke in their bed, or went to somebody)
			return
		_carry(p, delta)
		return
	if p.riding or p.sleeping or p.dazed:
		_isle = {}
		if p.riding:
			_warn(pos)
		return
	if not StormIsles.here(world_seed, pos) and _isle.is_empty():
		_arrived = false
		var up := StormIsles.up_lane(world_seed) if been.is_valid() and been.call() else {}
		var back := sea_lane(1)
		var cold := cold_lane(pos)
		if not cold.is_empty():  # S25-1: from the raft to Hoarfell, and back
			if _outside:
				begin(p, cold.points, SEA_SPEED, StormIsles.SEA)
			return
		if not back.is_empty() and _begins(back, pos):  # S24-1: from the raft over Bellhaven
			if _outside:
				begin(p, back.points, SEA_SPEED, StormIsles.LANDING)
		elif up.is_empty() or not _begins(up, pos):
			_outside = true
		elif _outside:
			begin(p, up.points, HOME_SPEED, StormIsles.LANDING, true)
		return
	var over := StormIsles.at(world_seed, floori(pos.x), floori(pos.z))
	if p.is_on_floor() and not over.is_empty() and pos.y > float(over.level) - 12.0:
		_isle = over
		if not _arrived:
			_arrived = true
			told.emit("arrived" if over.id != StormIsles.EYE or StormIsles.calm_on.has(StormIsles.EYE) else "at_eye")
	if not _isle.is_empty() and Vector2(pos.x, pos.z).distance_to(StormIsles.center(world_seed)) > StormIsles.REACH:
		_isle = {}  # (gliding off on purpose: down to the sea with you)
		return
	if not _isle.is_empty() and not p.is_on_floor() and pos.y < float(_isle.level) - FALLEN:
		_catch(p)
		return
	var shove := StormIsles.push(world_seed, pos, _is_open())
	if shove != Vector3.ZERO:
		p.push_velocity = shove * 0.6
		_warn(pos)
	if gale.is_valid() and not p.gliding:
		var blows: Vector3 = gale.call(pos)
		if blows != Vector3.ZERO:
			p.push_velocity = blows
	var lane := lane_at(pos)
	if lane.is_empty():
		_outside = true
	elif _outside:
		begin(p, lane.points, HOME_SPEED if lane.to == StormIsles.HOME else SEA_SPEED if lane.to == StormIsles.SEA else SPEED, lane.to)


## The wind that begins at `pos`, or {}.
func lane_at(pos: Vector3) -> Dictionary:
	for l: Dictionary in StormIsles.lanes(world_seed):
		if _begins(l, pos) and (StormIsles.eye_open or not l.has("eye")):
			return l
	var down := sea_lane(0)
	return down if not down.is_empty() and _begins(down, pos) else {}


## S24-1: the wind down to the raft over Bellhaven (0), or up from it (1): once the storm is over. Else {}.
func sea_lane(i: int) -> Dictionary:
	return Bellhaven.lanes(world_seed)[i] if Bellhaven.exists() and StormIsles.calm_on.has(StormIsles.EYE) else {}


## S25-1: the wind between the raft over Bellhaven and Hoarfell that begins at `pos`, once the Salvor is beaten; S27-1: and the one between Hoarfell and
## Sandhallow, once the beacon burns. Else {}.
func cold_lane(pos: Vector3) -> Dictionary:
	if Hoarfell.exists() and Bellhaven.freed:
		for l: Dictionary in Hoarfell.lanes(world_seed):
			if _begins(l, pos):
				return l
	if Sandhallow.exists() and Hoarfell.calm:
		for l: Dictionary in Sandhallow.lanes(world_seed):
			if _begins(l, pos):
				return l
	return {}


static func _begins(lane: Dictionary, pos: Vector3) -> bool:
	var from: Vector3 = lane.points[0]
	return absf(pos.y + 1.0 - from.y) < TAKES_UP and Vector2(pos.x - from.x, pos.z - from.z).length() < TAKES


func begin(p: PlayerController, points: PackedVector3Array, speed: float, to: int, up := false) -> void:
	var way := points[points.size() - 1] - points[0]
	ride = {"points": points, "at": 0.0, "speed": speed, "to": to, "up": up, "long": length_of(points)}
	p.start_riding(p.rotation.y if to == StormIsles.EYE else atan2(-way.x, -way.z))
	p.gliding = true
	_where = p.global_position
	_outside = false


static func length_of(points: PackedVector3Array) -> float:
	var out := 0.0
	for i in points.size() - 1:
		out += points[i].distance_to(points[i + 1])
	return out


## The place `at` blocks along `points`.
static func along(points: PackedVector3Array, at: float) -> Vector3:
	for i in points.size() - 1:
		var d := points[i].distance_to(points[i + 1])
		if at <= d:
			return points[i].lerp(points[i + 1], at / maxf(d, 0.001))
		at -= d
	return points[points.size() - 1]


func _carry(p: PlayerController, delta: float) -> void:
	var left: float = float(ride.long) - float(ride.at)
	var pace := float(ride.speed) * clampf(minf(float(ride.at) + 2.0, left * 0.6 + 2.0) / 8.0, 0.3, 1.0)  # (gently off, gently down)
	ride.at = float(ride.at) + pace * delta
	var goal := along(ride.points, ride.at)
	# (from where they stepped in, onto the middle of it)
	p.global_position = goal if left < 3.0 else p.global_position.move_toward(goal, pace * delta * 1.6)
	_where = p.global_position
	p.gliding = true
	if float(ride.at) < float(ride.long):
		return
	var to: int = ride.to
	var up: bool = ride.up
	ride = {}
	if up:  # (the rest of the way is longer than anybody wants to watch)
		p.respawn(StormIsles.camp_spot(world_seed))
		return
	if to == StormIsles.HOME:
		p.respawn(Lightspire.camp_spot(world_seed, 0))
		_isle = {}
		told.emit("home")
		return
	if to == StormIsles.SEA:
		_isle = {}
	p.stop_riding(goal)
	p.gliding = false


## The wind has whoever fell off `_isle`: out from under it, up, and back onto it.
func _catch(p: PlayerController) -> void:
	var pos := p.global_position
	var off := Vector2(pos.x, pos.z) - Vector2(_isle.at)
	var out := (off.normalized() if off.length() > 0.1 else Vector2.RIGHT) * (float(_isle.radius) * float(_isle.long) + 10.0)
	var side := Vector3(_isle.at.x + out.x, float(_isle.level) + 4.0, _isle.at.y + out.y)
	var goal := StormIsles.back_on(world_seed, _isle)
	var points := PackedVector3Array()
	for i in StormIsles.LANE_STEPS + 1:
		points.append(pos.bezier_interpolate(Vector3(side.x, pos.y - 2.0, side.z), side + Vector3.UP * 22.0, goal, float(i) / StormIsles.LANE_STEPS))
	begin(p, points, CATCH_SPEED, StormIsles.EYE)
	told.emit("caught")


func _is_open() -> bool:
	return not open.is_valid() or open.call()


func _warn(pos: Vector3) -> void:
	if _told_left <= 0.0 and StormIsles.push(world_seed, pos, _is_open()).length() > 8.0:
		_told_left = TELL_AGAIN
		told.emit("eye" if _is_open() else "shut")


## HOST. Pets that follow somebody up here come over with them, and are never left on another isle or fall into the sea.
func bring_pets() -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for p: PetSync.Pet in pets.pets.values():
		if p.wild or p.at_home or p.waiting or p.brain.sitting or p.brain.machine.state == PetStateMachine.State.LOST:
			continue
		var body: Variant = all.get(pets.leader_peer_of(p))
		if not body is PlayerController or not is_instance_valid(body):
			continue
		var who := body as PlayerController
		var at := who.global_position
		if Hoarfell.near(world_seed, at) or Sandhallow.near(world_seed, at):  # S25-1: up a cliff after them, once they stand on something
			var off := p.body.global_position - at
			if who.hook == Vector3.ZERO and not who.riding and not who.gliding and Grapple.stops(pets.building.block_at(Vector3i((at - Vector3(0, 0.3, 0)).floor()))) \
					and (absf(off.y) > 6.0 or Vector2(off.x, off.z).length() > 30.0):
				pets.bring_beside(p, at)
			continue
		# (while the wind carries their person too: they would think they are lost)
		if not StormIsles.here(world_seed, at) or who.riding and not who.gliding or not who.gliding and StormIsles.at(world_seed, floori(at.x), floori(at.z)).is_empty():
			continue
		var pet_at := p.body.global_position
		if at.y - pet_at.y > 14.0 or Vector2(at.x - pet_at.x, at.z - pet_at.z).length() > 30.0:
			pets.bring_beside(p, at)
