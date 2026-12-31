class_name DivingBell
extends Node
## S24-1: the diving bell between the raft and the square of Bellhaven, for the player here: whoever steps under it is let down, or drawn up.
## Each peer moves its own player, as the winds of the Storm Isles do (StormWinds), and sees the others in it by where they are (DeepView).
## Nothing is sent. Air on the way: Bellhaven.has_air.

## Something to say to the player here: "ui.deep.<what>".
signal told(what: String)

const SPEED := 7.5
## This near to the middle of the bell it takes you.
const TAKES := 0.8
const TELL_AGAIN := 40.0

## Callable() -> PlayerController or null.
var me: Callable
var world_seed := 0

## 1.0 up, -1.0 down, 0.0 standing still; and where the bell has got to.
var going := 0.0
var y := 0.0
var _outside := true
var _was := ""  # where the player was: "", "raft", "city", "sea"
var _told_left := 0.0


func setup(p_seed: int) -> void:
	world_seed = p_seed
	set_physics_process(Bellhaven.exists())


func _physics_process(delta: float) -> void:
	_told_left = maxf(0.0, _told_left - delta)
	var p: PlayerController = me.call() if me.is_valid() else null
	if p != null:
		step(p, delta)


## One step for player `p`.
func step(p: PlayerController, delta: float) -> void:
	var pos := p.global_position
	if going != 0.0:
		if not p.riding or absf(pos.y - y) > 4.0 or Vector2(pos.x, pos.z).distance_to(_flat()) > 4.0:
			going = 0.0  # (they woke in their bed, or went to somebody)
			return
		_carry(p, delta)
		return
	if not Bellhaven.near(world_seed, pos):
		_was = ""
		return
	_say_where(p, pos)
	if p.riding or p.sleeping or p.dazed or p.gliding:
		return
	var low := Bellhaven.bell_down(world_seed).y
	var high := Bellhaven.bell_up(world_seed).y
	var in_it := Vector2(pos.x, pos.z).distance_to(_flat()) < TAKES and _stands(p) and (absf(pos.y - low) < 0.6 or absf(pos.y - high) < 0.6)
	if not in_it:
		_outside = _outside or Vector2(pos.x, pos.z).distance_to(_flat()) > TAKES + 0.7
	elif _outside:
		_outside = false
		going = -1.0 if absf(pos.y - high) < 0.6 else 1.0
		y = pos.y
		p.start_riding(p.rotation.y)


func _carry(p: PlayerController, delta: float) -> void:
	var goal := Bellhaven.bell_up(world_seed).y if going > 0.0 else Bellhaven.bell_down(world_seed).y
	var start := Bellhaven.bell_down(world_seed).y if going > 0.0 else Bellhaven.bell_up(world_seed).y
	var pace := SPEED * clampf(minf(absf(y - start), absf(goal - y)) / 5.0, 0.12, 1.0)  # (gently off, gently down)
	y = move_toward(y, goal, pace * delta)
	var c := _flat()
	p.global_position = Vector3(c.x, y, c.y)
	if absf(y - goal) < 0.02:
		going = 0.0
		p.stop_riding(Vector3(c.x, goal + 0.03, c.y))


func _flat() -> Vector2:
	var c := Bellhaven.bell_down(world_seed)
	return Vector2(c.x, c.z)


func _say_where(p: PlayerController, pos: Vector3) -> void:
	var here := ""
	if Bellhaven.in_dome(world_seed, pos + Vector3(0, 1, 0)):
		here = "city"
	elif Bellhaven.deep_down(world_seed, pos):
		here = "sea"
	elif pos.distance_to(Bellhaven.bell_up(world_seed)) < 8.0 and _stands(p):
		here = "raft"
	if here == "" or here == _was:
		return
	if here != "sea" or _was == "city":
		if _told_left <= 0.0 or _was == "":
			told.emit(here)
			_told_left = TELL_AGAIN
	_was = here


func _stands(p: PlayerController) -> bool:
	return p.is_on_floor()
