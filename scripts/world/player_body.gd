class_name PlayerBody
extends Node3D
## How a player looks to everyone else: a PersonFigure in the colours they chose (PlayerLook), with their name
## above. It works out from how its player moves what its legs and arms do. It stands in player.tscn as "Body",
## its origin at the middle of the player, so that PlayerController can lay it down in a bed.

const MIDDLE := 0.875
## Moving faster than this (m/s) is walking.
const WALKING := 0.6
## A jump further than this in one frame is a return to the spawn, not a step.
const TELEPORT := 4.0

var figure := PersonFigure.new()
## This peer's own player, seen in an outside view (S8-15): no name over it, and HandView makes the sounds of eating.
var own := false
var _tag: Label3D
var _last := Vector3.INF
var _speed := 0.0
var _eat_at := 0.0


func _ready() -> void:
	figure.name = "Figure"
	figure.position.y = -MIDDLE
	add_child(figure)
	var player := get_parent()
	show_as("", PlayerLook.for_id(str(player.name) if player != null else ""))


## Shows the player called `player_name` with `look`, wearing the accessories `wear`.
func show_as(player_name: String, look: Array[int], wear: Array[String] = []) -> void:
	figure.build(PlayerLook.colors(look), wear)
	if _tag == null:
		_tag = PersonFigure.name_tag("", 2.25 - MIDDLE)
		_tag.visibility_range_end = 40.0
		add_child(_tag)
	_tag.text = player_name


func _process(delta: float) -> void:
	var p := get_parent() as PlayerController
	if p == null or not visible or delta <= 0.0:
		return
	var at := p.global_position
	var step := Vector2(at.x - _last.x, at.z - _last.z).length() if _last.is_finite() else 0.0
	_last = at
	# (Positions arrive a few times a second: an average over a few frames keeps the legs even.)
	_speed = lerpf(_speed, step / delta if step < TELEPORT else 0.0, clampf(delta * 8.0, 0.0, 1.0))
	figure.walking = _speed > WALKING and not p.sleeping and not p.gliding
	figure.pace = clampf(_speed / PlayerController.WALK_SPEED, 0.6, 1.7) * 1.5
	figure.arms_up = p.gliding
	figure.sitting = p.seated or p.on_chair
	figure.position.y = -MIDDLE - (0.35 if figure.sitting else 0.0)
	figure.hold(p.held if not p.sleeping and not p.seated and not p.gliding else "")
	figure.swinging = p.digging
	figure.eating = p.eating and Meals.can_eat(p.held)
	var before := _eat_at
	_eat_at = _eat_at + delta if figure.eating else 0.0
	if figure.eating and not own:  # S7-22: heard and seen by those near
		for m: Array in Meals.moments(p.held):
			if before < float(m[0]) and _eat_at >= float(m[0]):
				HandView.bite_effects(p, p.head.global_transform * Vector3(0, -0.12, -0.28), p.held, m[1], -12.0)
		if _eat_at >= Meals.eat_seconds(p.held):
			_eat_at = 0.0
	figure.look_up(p.head.rotation.x if p.head != null and not p.sleeping else 0.0)
	_tag.visible = not p.sleeping and not own
