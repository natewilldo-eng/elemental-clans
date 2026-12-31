class_name ViewCamera
extends Camera3D
## S8-15: the views F5 goes through: the player's own eyes, from behind over the shoulder, and from in front, looking back at
## them. Only what this player sees: Head/Camera3D stays where the eyes are, and all aiming goes on from there. In an
## outside view this camera is the current one, the player's own figure is shown, and the camera comes closer when land or a
## building is in the way.

enum {EYES, BEHIND, FRONT}

## How far off the camera is, on foot and in something that is ridden.
const DISTANCE := 3.6
const RIDE_DISTANCE := 5.5
## Where it looks from, seen from the eyes: over the right shoulder, so that the player's head never hides what they aim at.
const SHOULDER := Vector3(0.65, 0.3, 0)
const RIDE_ABOVE := Vector3(0, 0.9, 0)
## Room kept to walls.
const ROOM := 0.12
const WALL_GAP := 0.15
## How quickly it goes back out when the way is free again (metres per second). It comes in at once.
const EASE_OUT := 5.0
## Nearer to the head than this the figure is hidden: the camera would be inside it.
const TOO_NEAR := 0.75
## In bed: from above the foot of the bed.
const BED_PITCH := -0.7

signal changed(mode: int)

var mode := EYES
var player: PlayerController
var eyes: Camera3D
var _off := DISTANCE  # how far off it is now


func setup(p: PlayerController, p_eyes: Camera3D) -> void:
	player = p
	eyes = p_eyes
	top_level = true
	process_priority = 100  # after everything that moves the player


## The view after `from`.
static func next(from: int) -> int:
	return posmod(from + 1, 3)


## What is remembered for the next time: never the view from in front, in which nothing can be dug or built.
static func remembered(m: int) -> int:
	return BEHIND if m == BEHIND else EYES


## Goes to view `m`; `keep`: and remembers it.
func show_view(m: int, keep: bool = true) -> void:
	mode = clampi(m, EYES, FRONT)
	if mode == EYES:
		eyes.current = true
		player.show_own_body(false)
	else:
		_off = 0.0 if not is_inside_tree() else _wanted()
		current = true
		follow(0.0)
	if keep:
		GameSettings.set_value(GameSettings.CAMERA_VIEW, float(remembered(mode)))
	changed.emit(mode)


func _wanted() -> float:
	return RIDE_DISTANCE if player.riding and not player.on_chair or player.astride > 0.0 else DISTANCE


func _process(delta: float) -> void:
	if mode != EYES and player != null:
		follow(delta)


## Puts the camera where it belongs.
func follow(delta: float) -> void:
	fov = eyes.fov
	far = eyes.far
	var from := eyes.global_position
	var basis_now := eyes.global_basis.orthonormalized()
	var aside := Vector3.ZERO
	if player.sleeping:
		from = player.global_position + Vector3(0, 0.6, 0)
		basis_now = Basis(Vector3.UP, player.global_rotation.y + PI) * Basis(Vector3.RIGHT, BED_PITCH)
	else:
		if mode == FRONT:  # looking back at the player
			basis_now = basis_now * Basis(Vector3.UP, PI)
		if player.riding and not player.on_chair:
			aside = RIDE_ABOVE
		elif mode == BEHIND:
			aside = basis_now * SHOULDER
	if aside != Vector3.ZERO:
		from += aside.normalized() * _free(from, aside.normalized(), aside.length())
	var back := basis_now.z
	var free := _free(from, back, _wanted())
	_off = minf(free, _off + EASE_OUT * delta)
	global_transform = Transform3D(basis_now, from + back * _off)
	player.show_own_body(global_position.distance_to(eyes.global_position) > TOO_NEAR)


## How far the camera can go from `from` along `way`, up to `most`: land and buildings stop it; people, pets, jeeps and boats do not.
func _free(from: Vector3, way: Vector3, most: float) -> float:
	var free := most
	var side := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(way)
	for o: Vector3 in [Vector3.ZERO, side * ROOM, -side * ROOM, up * ROOM, -up * ROOM]:
		free = minf(free, _ray(from + o, way, most + WALL_GAP) - WALL_GAP)
	return maxf(free, 0.0)


func _ray(from: Vector3, way: Vector3, most: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + way * most)
	query.collision_mask &= ~(JeepBody.LAYER | PetBody.PET_LAYER)
	var passed: Array[RID] = [player.get_rid()]
	for i in 8:
		query.exclude = passed
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return most
		if not hit.collider is CharacterBody3D:
			return from.distance_to(hit.position)
		passed.append(hit.rid)
	return most
