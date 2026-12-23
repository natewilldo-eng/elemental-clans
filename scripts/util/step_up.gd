class_name StepUp
## S4-1: walking up onto something low (a bed, a cat bed, later slabs and stairs) without jumping.
## Shared by players (PlayerController) and pets (PetBody). Full blocks are never stepped up: only
## rises up to `max_height`, which callers keep below one block.
##
## The check, all with test_move (nothing moves unless every part passes):
## 1. lift the body by `max_height` (room above?),
## 2. move it forward by the walk direction, at least `min_forward` (clear of the obstacle now?),
## 3. drop it back down (is there ground to stand on, higher than now?).
## If so, the body is put there and the rise is returned.

## How far above the floor counts as a step at all (smaller rises are just bumps the shape slides over).
const MIN_RISE := 0.05


## Tries to step `body` up while walking by `motion` (horizontal; its length is this frame's walk).
## `min_forward` moves the probe far enough onto the step for a rounded shape to stand on it.
## Returns how far the body rose (0.0 if it did not step).
static func try(body: CharacterBody3D, motion: Vector3, max_height: float, min_forward: float) -> float:
	motion.y = 0.0
	if motion.length() < 0.0001 or max_height <= 0.0:
		return 0.0
	var forward := motion.normalized() * maxf(motion.length(), min_forward)
	var t := body.global_transform
	var up := Vector3(0.0, max_height, 0.0)
	if body.test_move(t, up):
		return 0.0  # no room above
	t.origin += up
	if body.test_move(t, forward):
		return 0.0  # still blocked up there: a wall or a full block
	t.origin += forward
	var hit := KinematicCollision3D.new()
	if not body.test_move(t, -up, hit):
		return 0.0  # nothing to stand on: that is a drop, not a step
	t.origin += hit.get_travel()
	var rise := t.origin.y - body.global_position.y
	if rise < MIN_RISE:
		return 0.0
	body.global_position = t.origin
	return rise
