class_name NpcBody
extends PersonFigure
## How an NPC looks: a PersonFigure in its own colours, with a name tag above. Moved by NpcSync; this node only draws and animates.
## It has no collision: players and the cat walk through it.

## The look of one NPC, as PersonFigure.build() takes it.
const LOOKS := {
	"wren_ellory": {"skin": Color(0.94, 0.78, 0.64), "hair": Color(0.45, 0.25, 0.12), "tunic": Color(0.85, 0.72, 0.45),
		"cloak": Color(0.27, 0.45, 0.3), "trousers": Color(0.35, 0.3, 0.25), "boots": Color(0.25, 0.18, 0.12),
		"eyes": Color(0.27, 0.5, 0.3), "figure": "girl", "style": "braids", "outfit": "tunic"},
}
const DEFAULT_LOOK := {"skin": Color(0.9, 0.75, 0.6), "hair": Color(0.3, 0.2, 0.1), "tunic": Color(0.6, 0.6, 0.7),
	"cloak": Color(0.35, 0.35, 0.5), "trousers": Color(0.3, 0.3, 0.3), "boots": Color(0.2, 0.15, 0.1)}
const TURN_SPEED := 6.0
## S15-2: seconds to lie down in bed, or get up; how far a sleeper's head sinks who has none (radians).
const LIE_SECONDS := 0.9
const NOD := -0.42
## Lying: how far the back is over the bed. Sitting up in it: how far down the feet would be, and how far towards the pillow.
const BACK := 0.16
const SIT_DOWN := -0.68
const SIT_BACK := 0.45

## The way it should face (flat); it turns towards it smoothly.
var facing := Vector3.BACK
## S6-9: they are hoping for a hand with something: a mark over their head.
var asking := false:
	set(on):
		asking = on
		if on and _mark == null:
			_mark = name_tag("!", 2.62)
			_mark.pixel_size = 0.008
			_mark.modulate = Color(1.0, 0.82, 0.3)
			_mark.visibility_range_end = 40.0
			add_child(_mark)
		if _mark != null:
			_mark.visible = on

## S15-2: the bed they are in ([where they lie, towards their feet]), or [].
var bed: Array = []

var _mark: Label3D
var _tag: Label3D
var _stood := Vector3.ZERO  # beside the bed
var _stood_yaw := 0.0
var _down := 0.0  # 0 on their feet, 1 in bed
var _up := 0.0  # 1 sitting up in it
var _in: Array = []  # the bed they are in or are getting out of
var _breath := randf() * 6.0
var _wave_in := -1.0
var _wave_to := Vector3.ZERO


## Builds the figure for NPC `npc_id`, labelled `display_name` (and `role` under it). `own_look`: its colours, if
## they are not in LOOKS (villagers). Call before adding to the tree.
func setup(npc_id: String, display_name: String, own_look: Dictionary = {}, role: String = "") -> void:
	var look: Dictionary = own_look if not own_look.is_empty() else LOOKS.get(npc_id, DEFAULT_LOOK)
	var wear: Array[String] = []
	wear.assign(look.get("wear", []))
	build(look, wear)
	scale = Vector3.ONE * float(look.get("tall", 1.0))
	var tall_hat := 0.0  # (the name goes above it)
	for id in wear:
		for b: Dictionary in Accessories.boxes_of(id):
			if b.on == "head" and b.at.y + b.size.y * 0.5 > 0.45:
				tall_hat = 0.2
	add_to_group(&"greets")
	_tag = name_tag(display_name if role == "" else "%s\n%s" % [display_name, role], 2.15 + tall_hat)
	_tag.visibility_range_end = 24.0 if role != "" else 0.0
	add_child(_tag)


## S15-2: `sleeps`: their eyes are shut; `p_bed`: the bed they are in, asleep or sitting up because somebody has woken them, or [].
func rest(sleeps: bool, p_bed: Array) -> void:
	asleep = sleeps
	bed = p_bed
	_stood = position
	if not bed.is_empty():
		_in = bed
		if not is_inside_tree():
			_down = 1.0
	if _down > 0.0 and not _in.is_empty():
		_lie()


## Where to look for them: the middle of their chest.
func chest() -> Vector3:
	return global_transform * Vector3(0, 1.2, 0)


func _lie() -> void:
	var feet: Vector3 = _in[1]
	var yaw := atan2(-feet.x, -feet.z)
	var turned := Basis(Vector3.UP, yaw)
	var up := smoothstep(0.0, 1.0, _up)
	var lying := (_in[0] as Vector3) + turned * Vector3(0, BACK, -0.825)
	var sitting_up := (_in[0] as Vector3) + turned * Vector3(0, SIT_DOWN, SIT_BACK)
	var there := Quaternion(turned * Basis(Vector3.RIGHT, PI * 0.5 * (1.0 - up)))
	# Round the hips, so that the feet do not swing through the bed.
	var hips_down := lying + turned * Vector3(0, 0, 0.8)
	var hips_up := sitting_up + Vector3(0, 0.8, 0)
	var at := hips_down.lerp(hips_up, up) - there * Vector3(0, 0.8, 0)
	var t := smoothstep(0.0, 1.0, _down)
	position = _stood.lerp(at, t) + Vector3(0, sin(t * PI) * 0.25, 0)
	quaternion = Quaternion(Vector3.UP, _stood_yaw).slerp(there, t)


## S9-3: somebody at `from` waves: they look round and wave back, unless they are walking somewhere or singing.
func wave_back(from: Vector3) -> void:
	if walking or singing or asleep or _down > 0.0 or emote != "" or _wave_in >= 0.0:
		return
	_wave_in = Emotes.WAVE_BACK_AFTER
	_wave_to = from


## S26-1: further off than NEAR_ENOUGH every third picture shows a new step, and beyond STILL none.
const NEAR_ENOUGH := 26.0
const STILL := 90.0
var _lag := 0.0


## S26-1: they look at whoever comes this near and is not behind them (each player sees them look at them).
const NOTICES := 4.5


## How far the head turns (yaw, pitch) to look at `eye`; not at all if that is behind them.
func _at_eye(eye: Vector3) -> Vector2:
	var to := to_local(eye) - Vector3(0, HEAD_Y, 0)
	var yaw := atan2(-to.x, -to.z)
	return Vector2(clampf(yaw, -0.85, 0.85), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.35, 0.35)) if absf(yaw) < 1.5 else Vector2.ZERO


func _process(delta: float) -> void:
	_lag += delta
	var cam := get_viewport().get_camera_3d()
	var away := cam.global_position.distance_to(global_position) if cam != null else 0.0
	if away > NEAR_ENOUGH and (away > STILL or (Engine.get_process_frames() + get_index()) % 3 != 0):
		return
	delta = minf(_lag, 0.25)
	_lag = 0.0
	super(delta)
	_breath += delta
	_down = move_toward(_down, 0.0 if bed.is_empty() else 1.0, delta / LIE_SECONDS)
	_up = move_toward(_up, 1.0 if not bed.is_empty() and not asleep else 0.0, delta / 0.5)
	gaze_to = _at_eye(cam.global_position) if cam != null and not asleep and not singing and _down <= 0.0 and away < NOTICES else Vector2.ZERO
	_head.rotation.x = lerpf(_head.rotation.x, (NOD + sin(_breath * 1.1) * 0.05) * (1.0 - _down) if asleep else gaze_to.y, 1.0 - exp(-delta * 3.0))
	if _tag != null:
		_tag.visible = _down < 0.5 or _up > 0.5
	if _down > 0.0:
		var out := smoothstep(0.0, 1.0, _up)
		for i in _legs.size():  # (sitting up, the legs stay flat on the bed)
			_legs[i].rotation.x = PI * 0.5 * out
			_knees[i].rotation.x = 0.0
			_arms[i].rotation.x = lerpf(0.0, 0.5, out)
			_elbows[i].rotation.x = 0.3
		if _down >= 1.0 and _up <= 0.0:
			_arms[0].rotation.x = 0.12 + sin(_breath * 1.1) * 0.03
			_arms[1].rotation.x = 0.12 + sin(_breath * 1.1) * 0.03
		return
	_in = []
	_stood_yaw = rotation.y
	rotation.x = 0.0
	rotation.z = 0.0
	if _wave_in >= 0.0:
		_wave_in -= delta
		if _wave_in < 0.0 and not walking:
			start_emote("wave")
	if emote == "wave" and not walking:  # (turned to them only while it lasts)
		rotation.y = lerp_angle(rotation.y, atan2(global_position.x - _wave_to.x, global_position.z - _wave_to.z), clampf(TURN_SPEED * delta, 0.0, 1.0))
	elif facing.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), clampf(TURN_SPEED * delta, 0.0, 1.0))

