class_name PlayerBody
extends Node3D
## How a player looks to everyone else: a PersonFigure in the colours they chose (PlayerLook), with their name
## above. It works out from how its player moves what its legs and arms do. It stands in player.tscn as "Body",
## its origin at the middle of the player, so that PlayerController can lay it down in a bed.

const MIDDLE := 0.875
## Moving faster than this (m/s) is walking.
const WALKING := 0.6
## S12-3: coming into the water faster than this (m/s, down) makes a splash; swimming faster than this lies down flat.
const SPLASH := 5.0
const SWIMS_FLAT := 3.6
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
var _lean := 0.0  # how far the figure lies forward (radians): diving, or swimming fast
var _wet := false
var _deep := false
var _was := Vector3.INF
var _was_y := 0.0
var _rising := 0.0  # how fast it goes up or down (m/s)
var _sinking := 0.0  # how fast it goes down (m/s)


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
	_into_water(p, delta)
	if not visible:
		return
	var at := p.global_position
	var step := Vector2(at.x - _last.x, at.z - _last.z).length() if _last.is_finite() else 0.0
	var up := absf(at.y - _was_y) / delta if _last.is_finite() else 0.0
	_was_y = at.y
	_rising = lerpf(_rising, up, clampf(delta * 12.0, 0.0, 1.0))
	figure.grounded = 1.0 - clampf((_rising - 1.5) / 2.5, 0.0, 1.0) if not _deep and not p.riding and not p.gliding and p.astride <= 0.0 else 0.0
	_last = at
	# (Positions arrive a few times a second: an average over a few frames keeps the legs even.)
	_speed = lerpf(_speed, step / delta if step < TELEPORT else 0.0, clampf(delta * 8.0, 0.0, 1.0))
	figure.walking = _speed > WALKING and not p.pillion and p.astride <= 0.0 and not p.sleeping and not p.gliding
	figure.pace = clampf(_speed / PlayerController.WALK_SPEED, 0.6, 1.7) * 1.5
	_lie_forward(p, delta)
	figure.arms_up = p.gliding or _lean > 0.8
	figure.astride = p.astride > 0.0 or p.pillion
	figure.sitting = p.seated or p.on_chair or figure.astride
	if _tag != null:
		_tag.position.y = 2.25 - MIDDLE + p.lifted()
	figure.emote_pitch = p.head.rotation.x if p.head != null else 0.0
	figure.position.y = -MIDDLE - (0.35 if figure.sitting and not figure.astride else 0.0) + figure.lift + (p.lifted() - 0.02 if figure.astride else 0.0)
	figure.rotation = figure.sway - Vector3(_lean, 0, 0)
	if _lean > 0.01:  # (round the middle of the body)
		figure.position = Basis.from_euler(figure.rotation) * Vector3(0, figure.position.y, 0)
	else:
		figure.position.x = 0.0
		figure.position.z = 0.0
	figure.hold(p.held if _lean < 0.8 and not p.sleeping and not p.seated and not p.gliding and figure.emote == "" else "")
	figure.swinging = p.digging
	figure.stance = p.stance if LightWeapons.is_weapon(p.held) else ""
	figure.arm(p.armored)
	figure.put_helmet(p.helmeted)
	figure.eating = p.eating and Meals.can_eat(p.held)
	var before := _eat_at
	_eat_at = _eat_at + delta if figure.eating else 0.0
	if figure.eating and not own:  # S7-22: heard and seen by those near
		for m: Array in Meals.moments(p.held):
			if before < float(m[0]) and _eat_at >= float(m[0]):
				HandView.bite_effects(p, p.head.global_transform * Vector3(0, -0.12, -0.28), p.held, m[1], -12.0)
		if _eat_at >= Meals.eat_seconds(p.held):
			_eat_at = 0.0
	figure.look_up(p.head.rotation.x if p.head != null and not p.sleeping and _lean < 0.8 else 0.0)
	_tag.visible = not p.sleeping and not own


## S12-3: whoever comes down fast into water makes a splash, higher the faster; seen and heard by everybody near.
func _into_water(p: PlayerController, delta: float) -> void:
	if not p.block_at.is_valid():
		return
	var at := p.global_position
	var step := _was.y - at.y if _was.is_finite() and _was.distance_to(at) < TELEPORT else 0.0
	_was = at
	_sinking = maxf(lerpf(_sinking, step / delta, clampf(delta * 12.0, 0.0, 1.0)), 0.0)
	var wet := BlockLibrary.is_water(int(p.block_at.call(Vector3i((at + Vector3(0, 0.6, 0)).floor()))))
	if wet and not _wet and _sinking > SPLASH and not p.riding and is_inside_tree():
		var top := Vector3(at.x, floorf(at.y + 0.6) + 1.0, at.z)
		var how := clampf((_sinking - SPLASH) / 14.0, 0.0, 1.0)
		BlockEffects.sound(p, top, FishingView.splash(), lerpf(-9.0, 1.0, how)).pitch_scale = lerpf(0.95, 0.6, how)
		BlockEffects.burst(p, top, Color(0.78, 0.9, 0.98), int(lerpf(18.0, 60.0, how)), lerpf(3.0, 8.0, how), 0.07, 0.35)
	_wet = wet
	_deep = wet and BlockLibrary.is_water(int(p.block_at.call(Vector3i((at + Vector3(0, PlayerController.SWIM_HEIGHT, 0)).floor()))))


func _lie_forward(p: PlayerController, delta: float) -> void:
	var to := 0.0
	if p.diving:
		to = clampf(PI * 0.5 + _sinking * 0.09, PI * 0.5, PI * 0.9)
	elif _deep and p.astride <= 0.0 and not p.riding and not p.sleeping and maxf(_speed, _sinking) > SWIMS_FLAT:
		to = PI * 0.5 - (p.head.rotation.x if p.head != null else 0.0) * 0.9
	_lean = lerpf(_lean, to, 1.0 - exp(-delta * 7.0))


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
