class_name Hearts
extends RefCounted
## Health, kept simple (S4-15): the rules, as pure functions. HealthSync (host) keeps the numbers.
##
## A player has MAX points, shown as MAX / 2 hearts (a point is half a heart). They refill one point
## every REFILL_SECONDS once nothing has hurt them for REFILL_DELAY seconds. Running out is never
## death: a short daze, then waking at your bed (or the spawn) with full hearts and nothing lost.

## Points when full (5 hearts).
const MAX := 10
## Seconds without harm before hearts start to refill.
const REFILL_DELAY := 6.0
## Seconds per point refilled.
const REFILL_SECONDS := 4.0
## Seconds of daze after running out, before waking.
const DAZE_SECONDS := 3.0

## Landing faster than this (m/s down, about a 30-block drop) costs hearts. Everything below lands
## softly, as before (PlayerController.SOFT_LANDING_SPEED and the S3 stagger).
const FALL_HURT_SPEED := 24.0
## Points the smallest hurting fall costs (one heart).
const FALL_MIN_POINTS := 2
## Each this many m/s faster costs one more point.
const FALL_SPEED_PER_POINT := 3.0
## The most one fall costs (3 hearts): a single fall from full hearts never knocks you out.
const FALL_MAX_POINTS := 6
## Reported landing speeds above this are not believed (clamped).
const FALL_SPEED_LIMIT := 80.0


## Points lost landing at `fall_speed` (m/s, down). 0 for every ordinary or soft landing.
static func fall_points(fall_speed: float) -> int:
	if not (fall_speed >= FALL_HURT_SPEED):  # (NaN too)
		return 0
	var extra := int(floor((minf(fall_speed, FALL_SPEED_LIMIT) - FALL_HURT_SPEED) / FALL_SPEED_PER_POINT))
	return mini(FALL_MIN_POINTS + extra, FALL_MAX_POINTS)


## Points after `seconds` more of refilling, given how long it has been since the last harm
## (`since_hurt`, before these seconds) and the fraction of a point already built up (`carry`).
## `speed`: times as fast (Difficulty). Returns [points, carry].
static func refill(points: int, since_hurt: float, seconds: float, carry: float, speed: float = 1.0) -> Array:
	if points >= MAX or points <= 0:
		return [clampi(points, 0, MAX), 0.0]
	var useful := minf(seconds, since_hurt + seconds - REFILL_DELAY)
	if useful <= 0.0:
		return [points, carry]
	carry += useful / REFILL_SECONDS * speed
	var whole := int(floor(carry))
	return [mini(points + whole, MAX), carry - whole if points + whole < MAX else 0.0]
