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
var _emote := ""
var _pointer: MeshInstance3D
var _pointer_left := 0.0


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
	if p == null or delta <= 0.0:
		return
	if p.emote != _emote:  # (also while this player looks out of their own eyes: what they point at shines for them too)
		_emote = p.emote
		_start_emote(p, Emotes.kind_of(_emote))
	_fade_pointer(delta)
	if not visible:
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
	figure.emote_pitch = p.head.rotation.x if p.head != null else 0.0
	figure.position.y = -MIDDLE - (0.35 if figure.sitting else 0.0) + figure.lift
	figure.rotation = figure.sway
	figure.hold(p.held if not p.sleeping and not p.seated and not p.gliding and figure.emote == "" else "")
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


## S9-3: they wave, cheer, dance or point. Villagers near wave back at a wave, pets hop at a cheer or a dance, and what is pointed at
## shines for a moment. Every peer sees to that for itself.
func _start_emote(p: PlayerController, kind: String) -> void:
	figure.start_emote(kind)
	if kind == "":
		return
	if kind == "point":
		_point_at(p)
	for n in get_tree().get_nodes_in_group(&"greets"):
		var there := n as Node3D
		if there == null or not there.is_visible_in_tree() or there.global_position.distance_to(p.global_position) > Emotes.WAVE_BACK:
			continue
		if there is NpcBody and kind == "wave":
			(there as NpcBody).wave_back(p.global_position)
		elif there is PetBody and kind in ["cheer", "dance"]:
			(there as PetBody).be_happy()


func _point_at(p: PlayerController) -> void:
	if p.head == null:
		return
	var from := p.head.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - p.head.global_basis.z.normalized() * Emotes.POINT_FAR)
	query.exclude = [p.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	if _pointer == null:
		_pointer = MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.26
		ring.outer_radius = 0.34
		ring.rings = 24
		ring.ring_segments = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.78, 0.25)
		mat.disable_fog = true
		ring.material = mat
		_pointer.mesh = ring
		_pointer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pointer.top_level = true
		p.add_child(_pointer)  # (not to this body: in first person that is hidden, and the ring with it)
	var out: Vector3 = hit.normal
	_pointer.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, out)) if out.y > -0.999 else Basis.IDENTITY, (hit.position as Vector3) + out * 0.06)
	_pointer_left = Emotes.SECONDS.point


func _fade_pointer(delta: float) -> void:
	if _pointer == null:
		return
	_pointer_left -= delta
	_pointer.visible = _pointer_left > 0.0
	var mat := (_pointer.mesh as TorusMesh).material as StandardMaterial3D
	mat.albedo_color.a = clampf(_pointer_left * 2.0, 0.0, 0.95)
	_pointer.scale = Vector3.ONE * (1.0 + 0.15 * sin(_pointer_left * 6.0))
