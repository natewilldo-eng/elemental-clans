class_name PetBrain
extends RefCounted
## HOST ONLY. What the cat wants to do each moment, on top of PetStateMachine (health and the
## states that always lead back to FOLLOWING). Pure logic: the pet's body (PetBody) does the moving.
##
##   FOLLOWING   walks after its person (see decide's `leader`), running when far behind. Told to
##               stay, it sits and stays put, and is never counted as lost. If it cannot get anywhere
##               (stuck behind a wall), it hops to just behind its person. More than LOST_DISTANCE
##               from every player for LOST_AFTER seconds, it wanders off: LOST.
##   INJURED     (a long fall) lies down where it is. Comforting it (interact) heals it.
##   LOST        is away: not in the world. After PetStateMachine.spirit_return_seconds it comes home
##               as a spirit light and rests (RECOVERING), then follows again. Never permanent.
##   RECOVERING  rests where it is until healed, then follows.
##
## decide() returns {pose, target, speed, teleport, hidden}: see its comment.

const FOLLOW_DISTANCE := 3.5
const RUN_DISTANCE := 8.0
## A little faster than a walking player (5) and a sprinting one (8), so it keeps up on open ground.
const WALK_SPEED := 5.5
const RUN_SPEED := 9.0
const LOST_DISTANCE := 40.0
const LOST_AFTER := 6.0
## Seconds of trying to walk while hardly moving (STUCK_MOVE blocks) before it hops to its person.
const STUCK_AFTER := 4.0
const STUCK_MOVE := 1.0
## Falls longer than this hurt; each further block costs FALL_DAMAGE_PER_BLOCK.
const SAFE_FALL := 5.0
const FALL_DAMAGE_PER_BLOCK := 2.5
## Health one comfort gives.
const COMFORT_HEAL := 4.0
## A lost cat comes home after this long (the state machine's spirit return).
const SPIRIT_RETURN_SECONDS := 90.0

## Emitted when something a player should hear about happens: "injured", "lost", "spirit_return",
## "recovering" (healed enough to get up), "recovered" (following again).
signal event(kind: String)

var machine: PetStateMachine
## Where the cat rests after coming back: its bed, or the spawn meadow.
var home := Vector3.ZERO
## Told to stay.
var sitting := false
## Walking and running speeds (its species'; a cat's by default).
var walk_speed := WALK_SPEED
var run_speed := RUN_SPEED

var _far_for := 0.0
var _stuck_for := 0.0
var _stuck_from := Vector3.INF
var _returning := false


func _init(p_machine: PetStateMachine = null) -> void:
	machine = p_machine if p_machine != null else PetStateMachine.new()
	machine.spirit_return_seconds = SPIRIT_RETURN_SECONDS
	machine.state_changed.connect(_on_state_changed)
	# A lost cat comes home; an injured one just gets up where it lay ("recovering" says so).
	machine.spirit_returned.connect(func(from_lost: bool) -> void:
		if from_lost:
			_returning = true
			event.emit("spirit_return"))


## One step of `dt` seconds. `pos`: where the cat is. `players`: every player's position. `leader`:
## the position of the player it follows (the host, or whoever last asked it to stay or come), or
## null to follow the nearest player. It is only lost when every player is far away.
## Returns:
##   pose      "walk", "idle", "sit", "lie" (injured or resting), or "away" (lost: not shown)
##   target    where to walk (Vector3), or null to stand still
##   speed     walking speed (blocks per second)
##   teleport  a position to appear at now (coming home, or catching up), or null
func decide(pos: Vector3, players: Array, dt: float, leader: Variant = null) -> Dictionary:
	machine.tick(dt)
	var out := {"pose": "idle", "target": null, "speed": 0.0, "teleport": null}
	if _returning:
		_returning = false
		out.teleport = home
	match machine.state:
		PetStateMachine.State.LOST:
			out.pose = "away"
			return out
		PetStateMachine.State.INJURED, PetStateMachine.State.RECOVERING:
			out.pose = "lie"
			_reset_follow()
			return out
	if sitting:
		out.pose = "sit"
		_reset_follow()
		return out
	var nearest: Variant = _nearest(pos, players)
	if nearest == null:
		return out
	var target: Vector3 = leader if leader is Vector3 else nearest
	var d := _flat_distance(pos, target)
	if _flat_distance(pos, nearest) > LOST_DISTANCE:
		_far_for += dt
		if _far_for >= LOST_AFTER:
			_reset_follow()
			machine.mark_lost()
			out.pose = "away"
		return out
	_far_for = 0.0
	if d <= FOLLOW_DISTANCE:
		_reset_follow()
		return out
	if _stuck_from == Vector3.INF or pos.distance_to(_stuck_from) > STUCK_MOVE:
		_stuck_from = pos
		_stuck_for = 0.0
	else:
		_stuck_for += dt
	if _stuck_for >= STUCK_AFTER and d > FOLLOW_DISTANCE + 2.0:
		var back := (pos - target)
		back.y = 0.0
		back = back.normalized() * 1.5 if back.length() > 0.01 else Vector3(0, 0, 1.5)
		out.teleport = target + back + Vector3(0, 0.5, 0)
		_reset_follow()
		return out
	out.pose = "walk"
	out.target = target
	out.speed = run_speed if d > RUN_DISTANCE else walk_speed
	return out


## The cat landed after falling `height` blocks.
func on_landed(height: float) -> void:
	if height > SAFE_FALL:
		machine.apply_damage((height - SAFE_FALL) * FALL_DAMAGE_PER_BLOCK)


## A player pressed E on the cat. Returns what happened: "stay", "follow", "comfort", or "" (nothing:
## it is away).
func interact() -> String:
	match machine.state:
		PetStateMachine.State.INJURED, PetStateMachine.State.RECOVERING:
			machine.heal(COMFORT_HEAL)
			return "comfort"
		PetStateMachine.State.FOLLOWING:
			sitting = not sitting
			return "stay" if sitting else "follow"
	return ""


## The cat's state as a lower-case name ("following", "injured", "lost", "recovering").
func state_name() -> String:
	return PetStateMachine.state_name(machine.state)


func _on_state_changed(old_state: int, new_state: int) -> void:
	match new_state:
		PetStateMachine.State.INJURED:
			sitting = false
			event.emit("injured")
		PetStateMachine.State.LOST:
			sitting = false
			event.emit("lost")
		PetStateMachine.State.RECOVERING:
			if old_state == PetStateMachine.State.INJURED:
				event.emit("recovering")
		PetStateMachine.State.FOLLOWING:
			event.emit("recovered")


func _reset_follow() -> void:
	_far_for = 0.0
	_stuck_for = 0.0
	_stuck_from = Vector3.INF


static func _nearest(pos: Vector3, players: Array) -> Variant:
	var best: Variant = null
	var best_d := INF
	for p: Vector3 in players:
		var d := _flat_distance(pos, p)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
