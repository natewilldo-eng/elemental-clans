class_name PetStateMachine
extends RefCounted
## Authoritative pet state machine. Runs on the HOST only. Pure logic: no scenes, no networking.
##
## HARD RULE: a pet can never permanently die or be permanently lost.
##   * There is no "dead" state. Health is floored at MIN_HEALTH.
##   * Every state has a route back to FOLLOWING that needs NO player action
##     (timed "spirit return"), plus faster player-driven routes:
##       INJURED -> heal()     -> RECOVERING -> FOLLOWING
##       LOST    -> retrieve() -> RECOVERING -> FOLLOWING
##       INJURED / LOST -> (spirit_return_seconds elapse) -> RECOVERING -> FOLLOWING
##   * Loading a corrupt or unknown save always yields a valid, recoverable pet.
##
## Drive time by calling tick(delta) from the host game loop.
## Replicate to clients by sending to_dict(); clients never mutate this object.

signal state_changed(old_state: int, new_state: int)
## Fired when the timed recovery kicks in. from_lost is true if the pet was LOST.
signal spirit_returned(from_lost: bool)
## Fired when the pet returns to FOLLOWING from any other state.
signal recovered()

enum State { FOLLOWING, INJURED, LOST, RECOVERING }

const FORMAT_VERSION := 1
const DEFAULT_MAX_HEALTH := 20.0
const MIN_HEALTH := 1.0
## Health fraction at or below which a pet becomes INJURED.
const INJURY_THRESHOLD := 0.3
## Healing an INJURED pet to this fraction moves it to RECOVERING (must be > INJURY_THRESHOLD).
const HEAL_RECOVERY_THRESHOLD := 0.5

var max_health: float = DEFAULT_MAX_HEALTH
var health: float = DEFAULT_MAX_HEALTH
var state: State = State.FOLLOWING
var time_in_state: float = 0.0

## Health regained per second while RECOVERING.
var regen_per_second: float = 0.5
## Seconds before an INJURED or LOST pet returns on its own.
var spirit_return_seconds: float = 300.0


func _init(p_max_health: float = DEFAULT_MAX_HEALTH) -> void:
	max_health = maxf(p_max_health, MIN_HEALTH + 1.0)
	health = max_health


# --- Events (called by host-side game code) -------------------------------------------

## Pet takes damage. Health never drops below MIN_HEALTH. Ignored while LOST (pet is away).
func apply_damage(amount: float) -> void:
	if amount <= 0.0 or is_nan(amount) or state == State.LOST:
		return
	health = maxf(health - amount, MIN_HEALTH)
	if state != State.INJURED and health <= max_health * INJURY_THRESHOLD:
		_enter(State.INJURED)


## Pet wanders off / gets separated. Always recoverable.
func mark_lost() -> void:
	if state != State.LOST:
		_enter(State.LOST)


## Player heals the pet (food, bed, tool). Ignored while LOST.
func heal(amount: float) -> void:
	if amount <= 0.0 or is_nan(amount) or state == State.LOST:
		return
	health = minf(health + amount, max_health)
	if state == State.INJURED and health >= max_health * HEAL_RECOVERY_THRESHOLD:
		_enter(State.RECOVERING)
	elif state == State.RECOVERING and health >= max_health:
		_enter(State.FOLLOWING)


## Player finds the lost pet.
func retrieve() -> void:
	if state == State.LOST:
		_enter(State.RECOVERING)


## Advance time. delta is seconds of game time.
func tick(delta: float) -> void:
	if delta <= 0.0 or is_nan(delta):
		return
	time_in_state += delta
	match state:
		State.INJURED, State.LOST:
			if time_in_state >= spirit_return_seconds:
				var was_lost := state == State.LOST
				_enter(State.RECOVERING)
				spirit_returned.emit(was_lost)
		State.RECOVERING:
			health = minf(health + regen_per_second * delta, max_health)
			if health >= max_health:
				_enter(State.FOLLOWING)


## Catch-up helper (e.g. world was saved while the host was offline). Steps in small increments
## so every state transition fires in order.
func advance(total_seconds: float, step: float = 1.0) -> void:
	var remaining := total_seconds
	while remaining > 0.0:
		var dt := minf(step, remaining)
		tick(dt)
		remaining -= dt


## Upper bound (seconds) for the pet to be FOLLOWING again with zero player help,
## when ticked in steps of 1 second or less.
func worst_case_recovery_seconds() -> float:
	var regen := maxf(regen_per_second, 0.0001)
	return spirit_return_seconds + (max_health - MIN_HEALTH) / regen + 3.0


## True if all invariants hold. Used by tests and by host-side sanity checks.
func is_valid() -> bool:
	if is_nan(health) or is_nan(max_health) or is_nan(time_in_state):
		return false
	if health < MIN_HEALTH or health > max_health:
		return false
	return int(state) >= 0 and int(state) < State.size()


# --- Serialization ----------------------------------------------------------------------

static func state_name(s: int) -> String:
	return String(State.keys()[s]).to_lower()


## Returns -1 for an unknown name.
static func state_from_name(n: String) -> int:
	var idx := State.keys().find(n.to_upper())
	return idx


func to_dict() -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"max_health": max_health,
		"health": health,
		"state": state_name(state),
		"time_in_state": time_in_state,
	}


## Bring older save dictionaries up to FORMAT_VERSION. Add a step here whenever the format changes.
static func migrate(d: Dictionary) -> Dictionary:
	var data := d.duplicate(true)
	var version := 0
	if data.get("format_version") is int or data.get("format_version") is float:
		version = int(data["format_version"])
	if version < 1:
		# v0 -> v1: no field changes, just stamp the version.
		data["format_version"] = 1
	elif version > FORMAT_VERSION:
		push_warning("PetStateMachine: save is from a newer version (%d); loading best-effort." % version)
	return data


## Always returns a valid, recoverable pet, even from garbage input.
static func from_dict(d: Dictionary) -> PetStateMachine:
	var data := migrate(d)
	var max_h := maxf(_num(data.get("max_health"), DEFAULT_MAX_HEALTH), MIN_HEALTH + 1.0)
	var pet := PetStateMachine.new(max_h)
	pet.health = clampf(_num(data.get("health"), max_h), MIN_HEALTH, max_h)
	var s := state_from_name(str(data.get("state", "")))
	if s == -1:
		s = State.RECOVERING # unknown state: the safe, gentle default
	pet.state = s as State
	pet.time_in_state = maxf(_num(data.get("time_in_state"), 0.0), 0.0)
	if pet.state == State.FOLLOWING and pet.health <= max_h * INJURY_THRESHOLD:
		pet.state = State.INJURED
	if pet.state == State.RECOVERING:
		pet.health = maxf(pet.health, max_h * HEAL_RECOVERY_THRESHOLD)
	return pet


static func _num(v: Variant, default_value: float) -> float:
	if v is float or v is int:
		var f := float(v)
		if is_nan(f) or is_inf(f):
			return default_value
		return f
	return default_value


# --- Internals --------------------------------------------------------------------------

func _enter(new_state: State) -> void:
	var old := state
	state = new_state
	time_in_state = 0.0
	if new_state == State.RECOVERING:
		# Gentle floor so a recovering pet is never at death's door.
		health = maxf(health, max_health * HEAL_RECOVERY_THRESHOLD)
	elif new_state == State.FOLLOWING:
		health = max_health
	state_changed.emit(old, new_state)
	if new_state == State.FOLLOWING and old != State.FOLLOWING:
		recovered.emit()
