class_name PersonFigure
extends Node3D
## A person built in code from soft, rounded shapes (SoftShape, S8-17). The people of the world (NpcBody) and the players
## (PlayerBody) are both one. Its feet are at its origin and it faces -Z. It only draws and moves its limbs.
##
## S5-40: boys and girls, with hair in many styles, a face that blinks, and clothes of several cuts
## (PlayerLook.CHOICES names them). Each limb is one mesh, coloured by its vertices.

const LEATHER := Color(0.33, 0.23, 0.15)
const BRASS := Color(0.86, 0.7, 0.36)
const CREAM := Color(0.93, 0.89, 0.8)
const DARK := Color(0.12, 0.1, 0.1)
const EYES := Color(0.33, 0.22, 0.14)
## Seconds between blinks (at least), and how long one takes.
const BLINK_EVERY := 3.2
const BLINK := 0.13

## True while walking (legs and arms swing).
var walking := false
## True while sitting (legs forward).
var sitting := false
## S25-4: true while riding on a back: sitting, with a leg down each side.
var astride := false
## True while hanging from a kite (arms up).
var arms_up := false
## S6-18: true while swinging what is in the right hand.
var swinging := false
## S7-22: true while eating what is in the right hand.
var eating := false
## S22-2: "guard": a shield before them; "draw": the bow drawn; and crystal armour.
var stance := ""
var _shield: HeldTool
var _armor: Node3D
var _stance_up := 0.0
## S8-5: true while singing: the mouth opens and closes, and they sway a little.
var singing := false
## S15-2: true while asleep: the eyes stay shut.
var asleep := false
## How fast the legs go (1 at a walk).
var pace := 1.0
## What it was last built from.
var look: Dictionary = {}

var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _head: Node3D
## S26-1: all from the waist up: it turns against the legs as they walk, and leans into it. Its trunk breathes.
var _upper: Node3D
var _trunk: MeshInstance3D
var _brows: Array[MeshInstance3D] = []
var _brow_at: Array[Vector3] = []
var _smile: MeshInstance3D
var _shadow: SoftShadow
## 1 with the feet on the ground, 0 in the air or in water (the spot under them fades).
var grounded := 1.0
## What the face shows (FaceFeelings), for how long yet, and how long they still talk.
var feeling := ""
var _feels_for := 0.0
var _talks_for := 0.0
var _talked := 0.0
var _face_now := {"up": 0.0, "worry": 0.0, "eyes": 1.0, "smile": 1.0, "tilt": 0.0, "nod": 0.0}
## Where the head turns to look at somebody (yaw, pitch; radians), on top of its own swaying.
var gaze_to := Vector2.ZERO
var _gaze_at := Vector2.ZERO
var _knees: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _eyes: Node3D
var _irises: Node3D
var _gaze := Vector2.ZERO
var _to_glance := 1.0
var _idle := randf() * 10.0
var _skirt: Node3D
var _helmet: MeshInstance3D
var _anim := 0.0
var _swing := 0.0
var _to_blink := 1.0
var _held: HeldTool
var _held_word := ""
var _swing_at := 0.0
var _chew := 0.0
var _mouth: MeshInstance3D
var _sung := randf() * 10.0
## S9-3: what it is doing to say something (Emotes.KINDS, "" for nothing), and how far up it looks, for pointing. `lift` and `sway`
## are for whoever moves the figure: how far off the ground the emote takes it, and how it turns the body.
var emote := ""
var emote_pitch := 0.0
var lift := 0.0
var sway := Vector3.ZERO
var _emote_at := 0.0
var _reach := 0.0  # how far the right arm is out in front (radians)

static var _mat: StandardMaterial3D


## Builds the figure from `p_look`: the colours {skin, hair, tunic, trousers, boots} and, if it has them, eyes and
## cloak; and what it is like (each may be left out): figure ("boy", "girl", "man": broader, "woman"), style (of the hair),
## outfit, beard (one of PlayerLook.CHOICES, or true for a plain one).
## `wear`: the accessories it has on (S5-19: ids, see Accessories).
func build(p_look: Dictionary, wear: Array[String] = []) -> void:
	for c in get_children():
		c.free()
	_legs.clear()
	_arms.clear()
	_knees.clear()
	_elbows.clear()
	_shield = null
	_armor = null
	_helmet = null
	_brows.clear()
	_brow_at.clear()
	look = p_look
	_shadow = SoftShadow.under(0.95, 0.8)
	add_child(_shadow)
	_upper = Node3D.new()
	add_child(_upper)
	var girl: bool = look.get("figure") in ["girl", "woman"]
	var outfit: String = look.get("outfit", "shirt")
	for x: float in [-0.092, 0.092]:
		var hip := Node3D.new()  # each leg swings about its top
		hip.position = Vector3(x, 0.8, 0)
		add_child(hip)
		hip.add_child(_part(_thigh(look)))
		var knee := Node3D.new()
		knee.position.y = KNEE
		hip.add_child(knee)
		knee.add_child(_part(_shin(look)))
		_knees.append(knee)
		_legs.append(hip)
	_trunk = _part(_torso(look, outfit))
	_upper.add_child(_trunk)
	_skirt = null
	if outfit == "dress":
		_skirt = _part(_skirt_boxes(look))
		_skirt.position.y = 0.92
		_upper.add_child(_skirt)
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * float(_build_of(look).out), 1.32, 0)
		_upper.add_child(shoulder)
		shoulder.add_child(_part(_upper_arm(look, outfit)))
		var elbow := Node3D.new()
		elbow.position.y = ELBOW
		shoulder.add_child(elbow)
		elbow.add_child(_part(_lower_arm(look, outfit, side)))
		_elbows.append(elbow)
		_arms.append(shoulder)
	_held = HeldTool.new()  # in the right hand, the handle pointing forward
	_held.position = Vector3(0, -0.6 - ELBOW, 0)
	_held.rotation.x = -PI / 2.0
	_elbows[1].add_child(_held)
	_held.show_word(_held_word)
	_mouth = null
	_head = Node3D.new()
	_head.position = Vector3(0, HEAD_Y, 0)
	_upper.add_child(_head)
	# (Under a hat the hair lies flat.)
	var covered := wear.any(func(id: String) -> bool: return Accessories.slot_of(id) == "head")
	_head.add_child(_part(_face(look, girl) + _hair(look, covered)))
	_eyes = _part(_eye_boxes(look, girl))
	_eyes.position.y = EYES_Y
	_head.add_child(_eyes)
	_irises = _part(_iris_boxes(look))
	_eyes.add_child(_irises)
	_smile = _part(_smile_shapes(look, girl))
	_smile.position = _on_face(look, 0, -0.134, -0.009)
	_head.add_child(_smile)
	for side: float in [-1.0, 1.0]:
		var at := _on_face(look, side * 0.086, 0.076, -0.004)
		var brow := _part([SoftShape.curve(0.086, 0.015 if girl else 0.023, 0.028, -0.014, Vector3.ZERO, (look.hair as Color).darkened(0.2), Vector3(0, _face_turn(look, side * 0.086, 0.076), side * (-0.1 if girl else -0.04)))])
		brow.position = at
		_head.add_child(brow)
		_brows.append(brow)
		_brow_at.append(at)
	for m: MeshInstance3D in [_smile, _brows[0], _brows[1]]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m: MeshInstance3D in [_eyes, _irises]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var boxes: Array = []
	for id in wear:
		boxes.append_array(_fitted(Accessories.boxes_of(id), Accessories.slot_of(id)))
	for on: String in ["head", "body"]:
		var there := _worn(boxes.filter(func(b: Dictionary) -> bool: return b.on == on))
		if not there.is_empty():
			(_head if on == "head" else _upper).add_child(_part(there))


## Turns the head up or down (radians).
func look_up(pitch: float) -> void:
	if _head != null:
		_head.rotation.x = clampf(pitch, -0.9, 0.9)


## Puts what `word` (HeldTool.word) names in the right hand; "" for nothing.
func hold(word: String) -> void:
	if word != _held_word:
		_held_word = word
		if _held != null:
			_held.show_word(word)


## What is in the right hand, or null.
func held_tool() -> HeldTool:
	return _held


## S22-2: shows crystal armour over what they wear, or takes it off.
## S24-1: a diving helmet over the head: brass, round, with a pane before the face.
func put_helmet(on: bool) -> void:
	if on == (_helmet != null and _helmet.visible):
		return
	if _helmet == null:
		_helmet = _part([_soft(Vector3(0.62, 0.62, 0.62), Vector3(0, 0.02, 0), Color(0.74, 0.57, 0.3)), _soft(Vector3(0.66, 0.12, 0.6), Vector3(0, -0.25, 0), Color(0.5, 0.38, 0.2)),
			_soft(Vector3(0.36, 0.34, 0.1), Vector3(0, 0.03, -0.28), Color(0.5, 0.38, 0.2)), _soft(Vector3(0.28, 0.26, 0.1), Vector3(0, 0.03, -0.31), Color(0.62, 0.92, 0.95)),
			_soft(Vector3(0.1, 0.18, 0.18), Vector3(0.3, 0.03, 0), Color(0.5, 0.38, 0.2)), _soft(Vector3(0.1, 0.18, 0.18), Vector3(-0.3, 0.03, 0), Color(0.5, 0.38, 0.2))])
		_head.add_child(_helmet)
	_helmet.visible = on


func arm(on: bool) -> void:
	if on == (_armor != null and is_instance_valid(_armor)):
		return
	if not on:
		_armor.queue_free()
		_armor = null
		return
	var gold := HeldTool.GOLD
	var light := HeldTool.LIGHT.darkened(0.1)
	var out := [SoftShape.shape(Vector3(0.4, 0.36, 0.06), Vector3(0, 1.2, -0.15), light, Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.75), SoftShape.shape(Vector3(0.42, 0.05, 0.34), Vector3(0, 1.0, 0), gold, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.38, 0.4, 0.05), Vector3(0, 1.2, 0.15), light.darkened(0.1), Vector3.ZERO, SoftShape.BLOCK), SoftShape.shape(Vector3.ONE * 0.09, Vector3(0, 1.24, -0.19), Color(1, 0.98, 0.85))]
	for side: float in [-1.0, 1.0]:
		out.append(SoftShape.shape(Vector3(0.2, 0.13, 0.24), Vector3(side * 0.27, 1.38, 0), light, Vector3(0, 0, -side * 0.35), SoftShape.BALL))
		out.append(SoftShape.shape(Vector3(0.07, 0.2, 0.09), Vector3(side * 0.31, 1.47, 0), light.lightened(0.3), Vector3(0, 0, -side * 0.5), SoftShape.BLOCK, 0.1, 1.0))
	_armor = _part(out)
	_upper.add_child(_armor)


## The left arm with the shield, or both with the bow.
func _pose_stance(delta: float) -> void:
	_stance_up = move_toward(_stance_up, 1.0 if stance != "" else 0.0, delta * 7.0)
	if stance == "guard" and _shield == null and not _elbows.is_empty():
		_shield = HeldTool.new()
		_shield.position = Vector3(0, -0.52 - ELBOW, -0.1)
		_shield.rotation.x = -PI / 2.0
		_elbows[0].add_child(_shield)
		_shield.show_word(LightWeapons.SHIELD)
	if _shield != null and is_instance_valid(_shield):
		_shield.visible = stance == "guard"
	if _stance_up > 0.0 and _arms.size() > 1:
		_arms[0].rotation.x = lerpf(_arms[0].rotation.x, 1.45, _stance_up)
		_elbows[0].rotation.x *= 1.0 - _stance_up
		if stance == "draw":
			_arms[1].rotation.x = lerpf(_arms[1].rotation.x, 1.5, _stance_up)


## The angle of the right arm while it holds or swings something; its other movements are added to it.
func _reach_now(delta: float) -> float:
	_swing_at = fmod(_swing_at + delta / BlockInteractor.SWING_SECONDS, 1.0) if swinging else 0.0
	var want := 1.15 + HeldTool.swing(_swing_at) * 0.75 if swinging else (0.5 if _held != null and _held.item != "" else 0.0)
	_chew = _chew + delta if eating else 0.0
	if eating:
		want = 1.82 + Meals.nod(_held.item, fmod(_chew, Meals.eat_seconds(_held.item))) * 0.22 if _held != null else 1.82  # up at the mouth
	_reach = lerpf(_reach, want, 1.0 - exp(-delta * (30.0 if swinging else 14.0 if eating else 10.0)))
	return _reach


func _process(delta: float) -> void:
	_anim += delta * 7.0 * pace
	_swing = move_toward(_swing, 0.5 if walking and not sitting else 0.0, delta * 4.0)  # (it settles, never snaps)
	for i in _legs.size():
		var swing := sin(_anim + i * PI) * _swing
		_legs[i].rotation.x = (PI * 0.3 if astride else PI * 0.45) if sitting else swing
		_legs[i].rotation.z = (-0.62 if _legs[i].position.x < 0.0 else 0.62) if astride else 0.0
		# The knee gives as the leg comes forward, the elbow a little all the time (S8-17).
		_knees[i].rotation.x = -PI * 0.45 if sitting else -(0.06 + maxf(0.0, cos(_anim + i * PI)) * _swing * 1.5)
		_elbows[i].rotation.x = 0.0 if arms_up else 0.55 if sitting else 0.14 + _swing * 0.7
		_arms[i].rotation.x = PI * 0.95 if arms_up else (0.7 if sitting else -swing * 0.8)
	if _arms.size() > 1 and not arms_up:
		var reach := _reach_now(delta)
		_elbows[1].rotation.x *= 1.0 - clampf(reach * 2.0, 0.0, 1.0)  # (held out straight, as the tools expect)
		_arms[1].rotation.x = _arms[1].rotation.x * (1.0 - clampf(reach, 0.0, 1.0 if eating else 0.8)) + reach
		var soon := 1.0 - exp(-delta * 12.0)  # S7-22: in towards the mouth; it has no elbow, so it draws in a little instead
		_arms[1].rotation.z = lerpf(_arms[1].rotation.z, -0.75 if eating else SPLAY, soon)
		_arms[1].scale.y = lerpf(_arms[1].scale.y, 0.75 if eating else 1.0, soon)
	if not _arms.is_empty():
		_arms[0].rotation.z = -SPLAY
	_carry(delta)
	_pose_stance(delta)
	_pose_emote(delta)
	if _skirt != null:  # it gives a little with each step, and lies over the knees of someone sitting
		_skirt.scale = Vector3(1.0, 0.5, 1.7) if sitting else Vector3(1.0, 1.0, 1.0 + absf(sin(_anim)) * _swing * 0.35)
		_skirt.position.z = -0.14 if sitting else 0.0
	if singing or _mouth != null:
		_sing(delta)
	_to_blink -= delta
	if _eyes != null:
		_eyes.scale.y = 0.12 if _to_blink < BLINK or asleep else float(_face_now.eyes)
	if _to_blink <= 0.0:
		_to_blink = BLINK_EVERY + randf() * 2.5
	_show_face(delta)
	if _irises != null:
		_look_about(delta)


## S26-1: how the body carries itself: it sinks a little at each long step (the foot on the ground stays there), the shoulders turn against the
## hips, it leans into a run, and standing still it breathes and shifts its weight.
func _carry(_delta: float) -> void:
	if _upper == null:
		return
	var stride := sin(_anim)
	var down := 0.8 * (1.0 - cos(stride * _swing)) * 0.75
	for l in _legs:
		l.position.y = 0.8 - down
	var breath := sin(_idle * 1.7)
	var rest := 0.0 if sitting or asleep or _swing > 0.05 else 1.0
	var turn := Vector3(-0.07 * _swing * clampf(pace, 0.0, 2.5), stride * _swing * 0.24, cos(_anim) * _swing * 0.05 + sin(_idle * 0.43) * 0.014 * rest)
	_upper.rotation = turn
	_upper.position = WAIST - Basis.from_euler(turn) * WAIST - Vector3(0, down, 0)
	_trunk.scale = Vector3(1.0 + breath * 0.004, 1.0, 1.0 + breath * 0.014)
	for a in _arms:
		a.position.y = 1.32 + breath * 0.004
	_shadow.show_part(grounded if not asleep and not sitting else 0.0)


## S26-1: they say something for `seconds`, and feel so about it.
func speak(p_feeling: String, seconds: float) -> void:
	_talks_for = seconds
	_talked = randf() * 5.0
	feel(p_feeling, seconds + FaceFeelings.LINGERS)


## The face shows `p_feeling` for `seconds`.
func feel(p_feeling: String, seconds: float) -> void:
	feeling = p_feeling
	_feels_for = seconds


func _show_face(delta: float) -> void:
	_feels_for -= delta
	if _feels_for <= 0.0:
		feeling = ""
	var to := FaceFeelings.of("cheerful" if emote in ["cheer", "dance"] else "warm" if emote == "wave" else feeling)
	var soon := 1.0 - exp(-delta * 7.0)
	for part in FaceFeelings.PARTS:
		_face_now[part] = lerpf(_face_now[part], to[part], soon)
	for i in _brows.size():
		_brows[i].position = _brow_at[i] + Vector3(0, _face_now.up, 0)
		_brows[i].rotation.z = float(_face_now.worry) * (1.0 if i == 0 else -1.0)
	_talks_for -= delta
	var talks := _talks_for > 0.0 and not singing
	if talks:
		_talked += delta
		_open_mouth()
		_mouth.visible = true
		_mouth.scale = Vector3(0.85, 0.16 + 0.75 * FaceFeelings.talk(_talked), 1.0)
	elif _mouth != null and not singing:
		_mouth.visible = false
	if _smile != null:
		_smile.visible = not talks and not singing
		var s: float = _face_now.smile
		_smile.scale = Vector3(lerpf(0.85, 1.12, clampf(s / 1.6, 0.0, 1.0)), s if absf(s) > 0.3 else 0.3, 1.0)
	_gaze_at = _gaze_at.lerp(gaze_to, 1.0 - exp(-delta * 5.0))
	if _head != null and not singing:
		_head.rotation.z = lerpf(_head.rotation.z, _face_now.tilt, soon)


## Starts `kind` from the beginning.
func start_emote(kind: String) -> void:
	emote = kind
	_emote_at = 0.0


func _pose_emote(delta: float) -> void:
	for e in _elbows:
		e.rotation.z = 0.0
	lift = 0.0
	sway = Vector3.ZERO
	if emote == "" or _arms.size() < 2:
		return
	_emote_at += delta
	var on := Emotes.weight(emote, _emote_at)
	if _emote_at >= float(Emotes.SECONDS.get(emote, 0.0)):
		emote = ""
		return
	var p := Emotes.pose(emote, _emote_at, emote_pitch)
	var arms: Array = [p.left, p.right]
	for i in 2:
		_arms[i].rotation = _arms[i].rotation.lerp(arms[i], on)
		_elbows[i].rotation = _elbows[i].rotation.lerp(p.elbows[i], on)
		if not sitting:
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, p.legs[i], on)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, p.knees[i], on)
	if not sitting:
		lift = float(p.up) * on
		sway = p.sway if emote == "dance" else (p.sway as Vector3) * on


## The eyes glance here and there, and the head sways a very little: never quite still.
func _look_about(delta: float) -> void:
	_to_glance -= delta
	if _to_glance <= 0.0:
		_to_glance = 1.2 + randf() * 3.0
		_gaze = Vector2(randf_range(-1.0, 1.0) * 0.011, randf_range(-0.5, 0.5) * 0.008) if randf() < 0.6 else Vector2.ZERO
	var soon := 1.0 - exp(-delta * 22.0)
	_irises.position.x = lerpf(_irises.position.x, _gaze.x, soon)
	_irises.position.y = lerpf(_irises.position.y, _gaze.y, soon)
	_idle += delta
	_head.rotation.y = sin(_idle * 0.6) * 0.05 + _gaze_at.x - (_upper.rotation.y if _upper != null else 0.0)
	_head.position.y = HEAD_Y + sin(_idle * 1.7) * 0.003 - absf(sin(_talked * 2.3)) * 0.012 * float(_face_now.nod) * (1.0 if _talks_for > 0.0 else 0.0)


func _open_mouth() -> void:
	if _mouth == null:
		_mouth = _part([_soft(Vector3(0.07, 0.07, 0.03), Vector3.ZERO, Color(0.32, 0.08, 0.09)), _soft(Vector3(0.045, 0.025, 0.026), Vector3(0, -0.018, -0.005), Color(0.8, 0.38, 0.38))])
		_mouth.position = _on_face(look, 0, -0.134, -0.008)
		_mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_head.add_child(_mouth)


func _sing(delta: float) -> void:
	if _head == null:
		return
	if not singing:  # (it only sways back)
		_head.rotation.z = lerpf(_head.rotation.z, 0.0, 1.0 - exp(-delta * 5.0))
		return
	_open_mouth()
	_sung += delta
	_mouth.visible = singing
	_mouth.scale.y = 0.35 + 0.65 * absf(sin(_sung * 2.1) * cos(_sung * 0.77))
	_head.rotation.z = lerpf(_head.rotation.z, sin(_sung * 1.4) * 0.07 if singing else 0.0, 1.0 - exp(-delta * 5.0))


## A floating name, `height` above the feet.
static func name_tag(text: String, height: float) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, height, 0)
	tag.pixel_size = 0.004
	tag.outline_size = 8
	tag.modulate = Color(1, 0.97, 0.85)
	return tag


# --- What it is made of -----------------------------------------------------------------------------

## How wide each figure is at the shoulders, the waist and the hips; how thick its arms are; how far out they hang.
const BUILDS := {
	"boy": {"chest": 0.43, "waist": 0.38, "hips": 0.36, "arm": 0.125, "leg": 0.17, "out": 0.222, "jaw": Vector3(0.325, 0.27, 0.31)},
	"girl": {"chest": 0.37, "waist": 0.3, "hips": 0.35, "arm": 0.1, "leg": 0.155, "out": 0.19, "jaw": Vector3(0.295, 0.27, 0.3)},
	"man": {"chest": 0.51, "waist": 0.46, "hips": 0.42, "arm": 0.148, "leg": 0.185, "out": 0.268, "jaw": Vector3(0.35, 0.29, 0.32)},
	"woman": {"chest": 0.4, "waist": 0.31, "hips": 0.395, "arm": 0.107, "leg": 0.165, "out": 0.204, "jaw": Vector3(0.3, 0.275, 0.3)},
}
const KNEE := -0.37
const HEAD_Y := 1.645
## What the upper body turns about.
const WAIST := Vector3(0, 0.88, 0)
const ELBOW := -0.28
## How far the arms stand off the body (radians).
const SPLAY := 0.11
## The head: its upper part, and where the lower one (BUILDS.jaw) and the eyes sit on it.
const SKULL := Vector3(0.39, 0.37, 0.375)
const SKULL_AT := Vector3(0, 0.03, 0)
const SKULL_KIND := Vector2(0.88, 0.85)
const JAW_AT := Vector3(0, -0.075, -0.025)
const EYES_Y := -0.012
const EYES_X := 0.083


static func _build_of(l: Dictionary) -> Dictionary:
	return BUILDS.get(l.get("figure", "boy"), BUILDS.boy)


static func _thigh(l: Dictionary) -> Array:
	var w: float = _build_of(l).leg
	return [_soft(Vector3(w, 0.5, w * 1.12), Vector3(0, -0.17, 0), l.trousers, Vector3.ZERO, SoftShape.PILL if l.get("outfit") != "dress" else Vector2(0.9, 1.0), 1.0, 0.8)]


## From the knee down, with the boot.
static func _shin(l: Dictionary) -> Array:
	var w: float = _build_of(l).leg
	var boots: Color = l.boots
	return [
		_soft(Vector3(w * 0.84, 0.34, w * 0.95), Vector3(0, -0.1, 0), (l.trousers as Color).darkened(0.03), Vector3.ZERO, SoftShape.PILL),
		_soft(Vector3(w * 0.92, 0.26, w * 1.02), Vector3(0, -0.285, 0.003), boots, Vector3.ZERO, SoftShape.PILL, 1.0, 0.9),
		_soft(Vector3(w * 1.04, 0.055, w * 1.15), Vector3(0, -0.185, 0.002), boots.lightened(0.16), Vector3.ZERO, SoftShape.PILL),  # the turned-down top
		_soft(Vector3(w * 0.98, 0.15, 0.27), Vector3(0, -0.362, -0.045), boots, Vector3.ZERO, Vector2(0.8, 0.85)),
		_soft(Vector3(w * 1.02, 0.036, 0.29), Vector3(0, -0.412, -0.045), boots.darkened(0.45), Vector3.ZERO, Vector2(0.4, 0.85))]  # sole


## Something flat on the front of the chest.
static func _on_front(w: float, h: float, x: float, y: float, color: Color, turn := 0.0, out := 0.0) -> Dictionary:
	return _soft(Vector3(w, h, 0.03), Vector3(x, y, -0.116 - out), color, Vector3(0, 0, turn), SoftShape.BLOCK)


## A band round the body.
static func _band(w: float, h: float, d: float, y: float, color: Color) -> Dictionary:
	return _soft(Vector3(w, h, d), Vector3(0, y, 0), color, Vector3.ZERO, Vector2(0.5, 0.7))


static func _torso(l: Dictionary, outfit: String) -> Array:
	var b := _build_of(l)
	var top: Color = l.tunic
	var low: Color = l.trousers
	var skin: Color = l.skin
	var w: float = b.chest
	var waist: float = b.waist
	var hips: float = b.hips
	var out := [
		_soft(Vector3(w, 0.44, 0.255), Vector3(0, 1.19, 0), top, Vector3.ZERO, Vector2(0.85, 0.75), 1.0, waist / w),
		_soft(Vector3(w * 0.74, 0.12, 0.19), Vector3(0, 1.36, 0.005), top),  # up to the neck
		_soft(Vector3(float(b.out) * 2.0 + 0.03, 0.15, 0.2), Vector3(0, 1.318, 0), top, Vector3.ZERO, Vector2(0.95, 0.9)),  # one line from shoulder to shoulder
		_soft(Vector3(maxf(waist, hips), 0.4, 0.25), Vector3(0, 0.99, 0), top, Vector3.ZERO, Vector2(0.6, 0.75), waist / maxf(waist, hips), hips / maxf(waist, hips)),
		_soft(Vector3(hips * 0.97, 0.24, 0.232), Vector3(0, 0.8, 0), low if outfit != "dress" else top, Vector3.ZERO, Vector2(0.6, 0.75)),
		_soft(Vector3(0.125, 0.2, 0.125), Vector3(0, 1.43, 0.005), skin.darkened(0.06), Vector3.ZERO, SoftShape.PILL),  # neck
		_soft(Vector3(0.175, 0.055, 0.17), Vector3(0, 1.402, 0), top.lightened(0.2), Vector3.ZERO, SoftShape.PILL)]  # collar
	var belt := true
	match outfit:
		"tunic":
			out.append(_soft(Vector3(hips + 0.07, 0.24, 0.31), Vector3(0, 0.79, 0), top.darkened(0.05), Vector3.ZERO, Vector2(0.45, 0.8), 0.85, 1.0))
			out.append(_band(hips + 0.08, 0.035, 0.32, 0.69, top.lightened(0.25)))
			out.append(_on_front(0.075, 0.14, 0, 1.31, CREAM))
			for y: float in [1.28, 1.33]:
				out.append(_on_front(0.085, 0.01, 0, y, LEATHER, 0.35, 0.008))
		"overalls":
			belt = false
			out.append(_band(maxf(waist, hips) + 0.02, 0.19, 0.27, 0.91, low))
			out.append(_on_front(w * 0.62, 0.27, 0, 1.09, low))
			out.append(_on_front(w * 0.34, 0.09, 0, 1.1, low.lightened(0.12), 0.0, 0.01))  # pocket
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.05, 0.42, 0.275), Vector3(side * w * 0.25, 1.21, 0), low, Vector3(0, 0, side * -0.06), Vector2(0.7, 0.5)))
				out.append(_soft(Vector3.ONE * 0.034, Vector3(side * w * 0.25, 1.2, -0.138), BRASS))
		"jacket":
			out.append(_on_front(0.13, 0.44, 0, 1.16, CREAM))  # the shirt under it
			for side: float in [-1.0, 1.0]:
				out.append(_on_front(0.06, 0.25, side * 0.082, 1.26, top.darkened(0.25), side * -0.24, 0.006))
				out.append(_on_front(0.095, 0.07, side * w * 0.29, 1.0, top.darkened(0.14)))
			out.append(_band(maxf(waist, hips) + 0.03, 0.1, 0.275, 0.83, top.darkened(0.1)))
		"hoodie":  # open over a shirt with a snowman on it
			belt = false
			var shirt := Color(0.12, 0.4, 0.27)
			out.append(_on_front(w * 0.54, 0.56, 0, 1.1, shirt))
			for ball: Array in [[0.115, 1.06], [0.082, 1.15]]:
				out.append(_soft(Vector3(ball[0], ball[0] * 0.92, 0.03), Vector3(0, ball[1], -0.125), Color(0.97, 0.98, 1.0)))
			out.append(_soft(Vector3(0.095, 0.022, 0.03), Vector3(0, 1.112, -0.132), Color(0.82, 0.2, 0.2)))  # scarf
			out.append(_soft(Vector3(0.075, 0.045, 0.03), Vector3(0, 1.195, -0.13), Color(0.82, 0.2, 0.2), Vector3(0, 0, -0.15), SoftShape.PILL, 0.5, 1.0))  # hat
			out.append(_soft(Vector3.ONE * 0.022, Vector3(0.01, 1.222, -0.138), Color.WHITE))
			out.append(_soft(Vector3(0.035, 0.014, 0.02), Vector3(0.012, 1.145, -0.141), Color(0.95, 0.55, 0.15)))  # nose
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3.ONE * 0.013, Vector3(side * 0.018, 1.163, -0.139), DARK))
				out.append(_on_front(0.03, 0.58, side * w * 0.28, 1.09, top.darkened(0.2), 0.0, 0.002))  # zip
				out.append(_soft(Vector3(0.016, 0.17, 0.02), Vector3(side * w * 0.19, 1.29, -0.135), CREAM, Vector3.ZERO, SoftShape.PILL))  # cord
			out.append(_band(maxf(waist, hips) + 0.025, 0.08, 0.272, 0.83, top.darkened(0.12)))
			out.append(_soft(Vector3(0.36, 0.19, 0.17), Vector3(0, 1.38, 0.13), top.darkened(0.06)))  # the hood, down
			out.append(_soft(Vector3(0.3, 0.08, 0.2), Vector3(0, 1.415, 0.05), top.darkened(0.14)))
		"fluffy":  # a soft, thick coat
			belt = false
			for i in 4:
				out.append(_soft(Vector3((w if i < 2 else maxf(waist, hips)) + 0.07, 0.19, 0.33), Vector3(0, 1.3 - i * 0.135, 0), top if i % 2 == 0 else top.darkened(0.04), Vector3.ZERO, Vector2(0.85, 0.75)))
			out.append(_soft(Vector3(0.33, 0.13, 0.3), Vector3(0, 1.4, 0.01), top.lightened(0.25)))
			out.append(_soft(Vector3(0.03, 0.52, 0.03), Vector3(0, 1.09, -0.157), top.darkened(0.2), Vector3.ZERO, SoftShape.PILL))
		"blouse":  # a soft top with a wide neck that falls in folds, over a dark one
			belt = false
			out.remove_at(out.size() - 1)  # (no collar)
			out.append(_soft(Vector3(w * 0.66, 0.1, 0.225), Vector3(0, 1.375, -0.005), skin))
			out.append(_soft(Vector3(w * 0.52, 0.12, 0.05), Vector3(0, 1.33, -0.095), skin))
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.026, 0.09, 0.24), Vector3(side * w * 0.3, 1.375, 0), DARK))
			for i in 3:
				out.append(SoftShape.curve(w * (0.86 - i * 0.1), 0.05 - i * 0.008, 0.05, 0.075 - i * 0.02, Vector3(0, 1.265 - i * 0.052, -0.108), top.lightened(0.08) if i % 2 == 0 else top.darkened(0.08)))
			out.append(_band(maxf(waist, hips) + 0.02, 0.1, 0.27, 0.86, top.darkened(0.08)))
		"dress":
			belt = false
			out.append(_band(waist + 0.07, 0.085, 0.31, 0.965, top.lightened(0.3)))  # sash
			for side: float in [-1.0, 1.0]:  # tied in a bow at the back
				out.append(_soft(Vector3(0.11, 0.08, 0.04), Vector3(side * 0.05, 0.97, 0.162), top.lightened(0.3), Vector3(0, 0, side * 0.35)))
			out.append(SoftShape.curve(w * 0.62, 0.028, 0.04, 0.03, Vector3(0, 1.29, -0.112), top.lightened(0.24)))
		_:
			out.append(_on_front(0.05, 0.42, 0, 1.15, top.lightened(0.14)))
			for side: float in [-1.0, 1.0]:  # the points of the collar
				out.append(_on_front(0.07, 0.035, side * 0.038, 1.372, top.lightened(0.24), side * 0.6, 0.0))
			for y: float in [1.03, 1.13, 1.23, 1.32]:
				out.append(_soft(Vector3(0.022, 0.022, 0.014), Vector3(0, y, -0.132), CREAM))
	if belt:
		var round_it := (hips + 0.045 if outfit != "tunic" else hips + 0.03)
		out.append(_band(round_it, 0.055, 0.285, 0.89, LEATHER))
		out.append(_soft(Vector3(0.07, 0.056, 0.025), Vector3(0, 0.89, -0.14), BRASS, Vector3.ZERO, SoftShape.BLOCK))
	if l.has("cloak"):
		var cloak: Color = l.cloak
		out.append(_soft(Vector3(w + 0.1, 0.15, 0.32), Vector3(0, 1.36, 0.015), cloak, Vector3.ZERO, Vector2(0.9, 0.85)))
		out.append(_soft(Vector3(w + 0.16, 0.86, 0.09), Vector3(0, 0.98, 0.165), cloak, Vector3(-0.05, 0, 0), Vector2(0.4, 0.8), 0.74, 1.0))
		out.append(_soft(Vector3(0.055, 0.055, 0.03), Vector3(0, 1.36, -0.145), BRASS))
	return out


## The skirt of a dress, down from the waist.
static func _skirt_boxes(l: Dictionary) -> Array:
	var c: Color = l.tunic
	var w: float = _build_of(l).waist
	var out := [_soft(Vector3(0.52, 0.44, 0.44), Vector3(0, -0.15, 0), c, Vector3.ZERO, Vector2(0.32, 1.0), (w + 0.04) / 0.52, 1.0)]
	for i in 10:  # folds
		var a := TAU * i / 10.0
		out.append(_soft(Vector3(0.09, 0.36, 0.06), Vector3(sin(a) * 0.205, -0.17, cos(a) * 0.17), c.darkened(0.045), Vector3(-cos(a) * 0.2, 0, sin(a) * 0.24), SoftShape.PILL, 0.35, 1.0))
	out.append(_soft(Vector3(0.545, 0.034, 0.465), Vector3(0, -0.352, 0), c.lightened(0.3), Vector3.ZERO, SoftShape.PILL))
	return out


## From the shoulder to the elbow.
static func _upper_arm(l: Dictionary, outfit: String) -> Array:
	var w: float = _build_of(l).arm
	var top: Color = l.tunic
	if outfit in ["dress", "blouse"]:  # short sleeves
		return [
			_soft(Vector3(w * 0.9, 0.38, w * 0.95), Vector3(0, -0.15, 0), l.skin, Vector3.ZERO, SoftShape.PILL, 1.0, 0.85),
			_soft(Vector3(w * 1.4, 0.2, w * 1.55), Vector3(0, -0.055, 0), top, Vector3.ZERO, Vector2(0.9, 1.0)),
			_soft(Vector3(w * 1.2, 0.03, w * 1.35), Vector3(0, -0.13, 0), top.lightened(0.22) if outfit == "dress" else top.darkened(0.08), Vector3.ZERO, SoftShape.PILL)]
	if outfit == "fluffy":
		return [
			_soft(Vector3(w + 0.075, 0.2, w + 0.085), Vector3(0, -0.05, 0), top),
			_soft(Vector3(w + 0.06, 0.18, w + 0.07), Vector3(0, -0.18, 0), top.darkened(0.04)),
			_soft(Vector3(w + 0.05, 0.15, w + 0.06), Vector3(0, -0.29, 0), top)]
	return [
		_soft(Vector3(w * 1.1, 0.16, w * 1.25), Vector3(0, -0.045, 0), top),
		_soft(Vector3(w * 1.05, 0.38, w * 1.1), Vector3(0, -0.17, 0), top, Vector3.ZERO, SoftShape.PILL, 1.0, 0.92)]


## From the elbow down, with the hand. `side`: -1 left, 1 right.
static func _lower_arm(l: Dictionary, outfit: String, side: float) -> Array:
	var w: float = _build_of(l).arm
	var top: Color = l.tunic
	var skin: Color = l.skin
	var out := []
	if outfit in ["dress", "blouse"]:
		out.append(_soft(Vector3(w * 0.84, 0.32, w * 0.9), Vector3(0, -0.1, 0), skin, Vector3.ZERO, SoftShape.PILL, 1.0, 0.72))
		if outfit == "blouse" and side < 0.0:  # a watch
			out.append(_soft(Vector3(w * 0.8, 0.032, w * 0.86), Vector3(0, -0.215, 0), BRASS, Vector3.ZERO, SoftShape.PILL))
			out.append(_soft(Vector3(0.02, 0.045, 0.048), Vector3(side * w * 0.38, -0.215, 0), CREAM))
	elif outfit == "fluffy":
		out.append(_soft(Vector3(w + 0.05, 0.17, w + 0.06), Vector3(0, -0.05, 0), top.darkened(0.04)))
		out.append(_soft(Vector3(w + 0.045, 0.15, w + 0.055), Vector3(0, -0.165, 0), top))
	else:
		out.append(_soft(Vector3(w, 0.32, w * 1.05), Vector3(0, -0.1, 0), top, Vector3.ZERO, SoftShape.PILL, 0.96, 0.88))
		out.append(_soft(Vector3(w * 1.06, 0.05, w * 1.12), Vector3(0, -0.225, 0), top.lightened(0.22) if outfit != "jacket" else top.darkened(0.2), Vector3.ZERO, SoftShape.PILL))
	out.append_array(_hand(skin, side, w / 0.125))
	return out


## A hand hanging down, its palm towards the body.
static func _hand(skin: Color, side: float, big: float) -> Array:
	var out := [_soft(Vector3(0.056, 0.115, 0.092) * big, Vector3(0, -0.283, 0), skin, Vector3.ZERO, Vector2(0.8, 0.8))]
	for i in 4:
		var long: float = [0.062, 0.076, 0.072, 0.054][i]
		out.append(_soft(Vector3(0.028, long, 0.026) * big, Vector3(side * -0.006, -0.283 - (0.045 + long * 0.36) * big, (i - 1.5) * 0.0215 * big), skin.darkened(0.02), Vector3(0, 0, side * -0.16), SoftShape.PILL))
	out.append(_soft(Vector3(0.03, 0.075, 0.03) * big, Vector3(side * -0.012, -0.287, -0.053 * big), skin, Vector3(0.45, 0, 0), SoftShape.PILL))  # thumb
	return out


## S6-18: the right hand and sleeve as the player sees their own: the hand at the origin, the arm down from it (HandView).
static func forearm(l: Dictionary) -> MeshInstance3D:
	var w: float = _build_of(l).arm * 1.18
	var skin: Color = l.skin
	var top: Color = l.tunic
	var bare: bool = l.get("outfit") in ["dress", "blouse"]
	var out := [_soft(Vector3(w * 0.95, 0.17, w * 0.9), Vector3(0, -0.025, 0.01), skin, Vector3.ZERO, Vector2(0.75, 0.75))]
	for i in 4:  # the fingers, closed round what it holds
		out.append(_soft(Vector3(0.036, 0.085, 0.06), Vector3((i - 1.5) * w * 0.23, 0.03 - absf(i - 1.4) * 0.006, -w * 0.4), skin.lightened(0.02), Vector3(-0.25, 0, 0), SoftShape.PILL))
	out.append(_soft(Vector3(0.045, 0.115, 0.05), Vector3(-w * 0.5, 0.0, -0.02), skin.darkened(0.03), Vector3(0.35, 0, -0.25), SoftShape.PILL))  # thumb
	out.append(_soft(Vector3(w * 1.12, 0.06, w * 1.12), Vector3(0, -0.13, 0), skin if bare else top.lightened(0.22), Vector3.ZERO, SoftShape.PILL))
	out.append(_soft(Vector3(w * 1.05, 1.5, w * 1.05), Vector3(0, -0.85, 0), skin if bare else top, Vector3.ZERO, Vector2(0.25, 1.0)))
	return _part(out)


## Where the face is at x, y (from the head's middle), `out` in front of the skin.
static func _on_face(l: Dictionary, x: float, y: float, out := 0.0) -> Vector3:
	var jaw: Vector3 = _build_of(l).jaw
	var z := minf(SKULL_AT.z - SoftShape.front(SKULL, SKULL_KIND, x, y - SKULL_AT.y), JAW_AT.z - SoftShape.front(jaw, SoftShape.BALL, x, y - JAW_AT.y))
	return Vector3(x, y, z - out)


## How far the face turns to the side there.
static func _face_turn(l: Dictionary, x: float, y: float) -> float:
	return -atan2(_on_face(l, x + 0.012, y).z - _on_face(l, x - 0.012, y).z, 0.024)


## The closed mouth, about its own middle.
static func _smile_shapes(l: Dictionary, girl: bool) -> Array:
	var lips := (l.skin as Color).lerp(Color(0.72, 0.2, 0.22), 0.55 if girl else 0.36)
	var out := [SoftShape.curve(0.085 if girl else 0.1, 0.014, 0.03, 0.02, Vector3.ZERO, lips.darkened(0.12))]
	if girl:
		out.append(SoftShape.curve(0.05, 0.017, 0.03, 0.008, Vector3(0, -0.011, 0), lips.lightened(0.05)))
	return out


static func _face(l: Dictionary, girl: bool) -> Array:
	var skin: Color = l.skin
	var hair: Color = l.hair
	var out := [
		_soft(SKULL, SKULL_AT, skin, Vector3.ZERO, SKULL_KIND),
		_soft(_build_of(l).jaw, JAW_AT, skin),
		_soft(Vector3(0.046, 0.042, 0.05) * (1.0 if girl else 1.2), _on_face(l, 0, -0.07, 0.008), skin.lerp(Color(0.9, 0.45, 0.4), 0.07)),  # nose
		_soft(Vector3(0.03, 0.085, 0.03), _on_face(l, 0, -0.04, -0.006), skin, Vector3(-0.12, 0, 0), SoftShape.BALL, 0.7, 1.0)]
	for side: float in [-1.0, 1.0]:
		var cheek := Vector2(side * 0.115, -0.078)
		out.append(_soft(Vector3(0.04, 0.09, 0.06), Vector3(side * 0.193, -0.025, 0.015), skin.darkened(0.03), Vector3(0, side * 0.35, side * -0.12)))  # ear
		out.append(_soft(Vector3(0.018, 0.05, 0.03), Vector3(side * 0.207, -0.022, -0.002), skin.lerp(Color(0.8, 0.35, 0.3), 0.22), Vector3(0, side * 0.35, 0)))
		out.append(_soft(Vector3(0.066, 0.044, 0.02), _on_face(l, cheek.x, cheek.y, -0.0075), skin.lerp(Color(0.96, 0.42, 0.4), 0.2 if girl else 0.12), Vector3(0, _face_turn(l, cheek.x, cheek.y), 0)))
		# The lid over each eye, which takes the stare out of it.
		var lid := _on_face(l, side * EYES_X, EYES_Y + 0.05)
		out.append(SoftShape.curve(0.108, 0.026, 0.05, -0.03, lid + Vector3(0, 0.006, 0.012), skin.lerp(Color(0.75, 0.38, 0.34), 0.13), Vector3(0, _face_turn(l, side * EYES_X, EYES_Y) * 0.8, 0)))
	if l.get("outfit") == "blouse":  # earrings: a blue stone and a gold drop
		for side: float in [-1.0, 1.0]:
			out.append(_soft(Vector3.ONE * 0.024, Vector3(side * 0.205, -0.08, 0.0), Color(0.25, 0.62, 0.66)))
			out.append(_soft(Vector3(0.018, 0.07, 0.024), Vector3(side * 0.205, -0.125, 0.0), BRASS, Vector3.ZERO, SoftShape.BALL, 0.5, 1.0))
	var beard: Variant = l.get("beard", false)
	out.append_array(_beard(beard if beard is String else "plain" if beard else "none", hair, skin, _build_of(l).jaw))
	return out


## Where the lower face is, `a` round from the front (radians, + to the right), at height y.
static func _round_jaw(jaw: Vector3, a: float, y: float) -> Vector3:
	var low := sqrt(maxf(0.0, 1.0 - pow((y - JAW_AT.y) / jaw.y * 2.0, 2.0)))
	var up := sqrt(maxf(0.0, 1.0 - pow((y - SKULL_AT.y) / SKULL.y * 2.0, 2.0)))
	var on_jaw := Vector3(sin(a) * jaw.x / 2.0 * low, y, JAW_AT.z - cos(a) * jaw.z / 2.0 * low)
	var on_skull := Vector3(sin(a) * SKULL.x / 2.0 * up, y, -cos(a) * SKULL.z / 2.0 * up)
	return on_jaw if Vector2(on_jaw.x, on_jaw.z).length() > Vector2(on_skull.x, on_skull.z).length() else on_skull


## A beard of one of the kinds in PlayerLook.CHOICES ("plain": as some villagers have) on a face with such a `jaw`:
## tufts, one beside the other, from ear to ear, lowest under the mouth.
static func _beard(kind: String, hair: Color, skin: Color, jaw: Vector3 = BUILDS.man.jaw) -> Array:
	var out := []
	if kind == "none":
		return out
	var stubble := kind == "short"  # a few days of it
	var own := skin.lerp(hair, 0.55) if stubble else hair
	var chin := hair.lerp(Color(0.74, 0.72, 0.69), 0.72) if kind == "greying" else own
	var lip := own.lerp(chin, 0.45)
	var front := _round_jaw(jaw, 0.0, -0.107).z
	for side: float in [-1.0, 1.0]:  # the moustache
		out.append(_soft(Vector3(0.066, 0.026, 0.018 if stubble else 0.034), Vector3(side * 0.03, -0.107, front - 0.001), lip, Vector3(0, side * 0.25, side * -0.3)))
		if kind != "moustache":
			var corner := _round_jaw(jaw, side * 0.44, -0.137)
			out.append(_soft(Vector3(0.026, 0.06, 0.018 if stubble else 0.034), corner, lip.lerp(chin, 0.5), Vector3(0, side * -0.44, side * 0.25)))
	if kind == "moustache":
		return out
	var deep := 0.02 if stubble else 0.058
	var mixed := 0.015 if stubble else 0.05  # how much one tuft differs from the next
	for side: float in [-1.0, 1.0]:  # sideburns, up to the hair
		out.append(_soft(Vector3(0.085, 0.17, 0.02 if stubble else 0.032), _round_jaw(jaw, side * 1.38, 0.01), own, Vector3(0, side * -1.38, 0), SoftShape.PILL))
	for i in 15:
		var t := (i - 7) / 7.0
		var a := t * 1.62
		var far := absf(t)
		var y := lerpf(-0.182, -0.015, pow(far, 1.7))
		var c := chin.lerp(own, smoothstep(0.35, 0.95, far))
		var long := lerpf(0.095, 0.115, far) * (0.8 if stubble else 1.0)
		out.append(_soft(Vector3(0.1 if stubble else 0.078, long, deep * lerpf(1.0, 0.6, far)), _round_jaw(jaw, a, y) + Vector3(0, -0.012, 0), c.lightened(mixed) if i % 2 == 0 else c.darkened(mixed), Vector3(0.12, -a, 0), Vector2(0.9, 1.0), 1.0, 0.95 if stubble else 0.6))
	if not stubble:
		for i in 7:  # and longer ones under the chin
			var t := (i - 3) / 3.0
			out.append(_soft(Vector3(0.072, 0.13 - absf(t) * 0.03, 0.07), Vector3(t * 0.1, -0.205 + absf(t) * 0.022, JAW_AT.z - 0.105 + absf(t) * 0.035), chin.lightened(0.03) if i % 2 == 0 else chin.darkened(0.07), Vector3(0.18, t * -0.6, t * -0.25), Vector2(0.9, 1.0), 1.0, 0.35))
	return out


## The whites of the eyes and the lids, measured from the eyes' own height (they close about it).
static func _eye_boxes(l: Dictionary, girl: bool) -> Array:
	var out := []
	for side: float in [-1.0, 1.0]:
		var x := side * EYES_X
		var turn := _face_turn(l, x, EYES_Y) * 0.8
		var at := _on_face(l, x, EYES_Y) - Vector3(0, EYES_Y, 0)
		var size := Vector3(0.1, 0.112, 0.05) if girl else Vector3(0.096, 0.1, 0.05)
		out.append(_soft(size, at + Vector3(0, 0, 0.014), Color(0.98, 0.98, 0.97), Vector3(0, turn, 0), Vector2(0.95, 0.95)))
		out.append(SoftShape.curve(size.x * 1.08, 0.015 if girl else 0.011, 0.04, -size.y * 0.3, at + Vector3(side * 0.001, size.y * 0.49, 0.008), DARK if girl else DARK.lerp(l.skin, 0.25), Vector3(0, turn, 0)))
		if girl:  # lashes
			for i in 2:
				out.append(_soft(Vector3(0.034, 0.009, 0.012), at + Vector3(side * (0.055 - i * 0.004), 0.026 + i * 0.013, 0.006), DARK, Vector3(0, turn, side * (0.45 + i * 0.25))))
	return _finest(out)


## What the eyes look with: they turn a little inside them.
static func _iris_boxes(l: Dictionary) -> Array:
	var iris: Color = l.get("eyes", EYES)
	var out := []
	for side: float in [-1.0, 1.0]:
		var x := side * (EYES_X - 0.004)
		var turn := Vector3(0, _face_turn(l, x, EYES_Y) * 0.7, 0)
		var at := _on_face(l, x, EYES_Y) - Vector3(0, EYES_Y, 0)
		out.append(_soft(Vector3(0.07, 0.084, 0.034), at + Vector3(0, 0, 0.0025), iris.darkened(0.35), turn))
		out.append(_soft(Vector3(0.06, 0.072, 0.034), at + Vector3(0, -0.003, 0.0005), iris.lightened(0.08), turn))
		out.append(_soft(Vector3(0.034, 0.043, 0.024), at + Vector3(0, 0, -0.0075), Color(0.05, 0.04, 0.05), turn))
		out.append(_soft(Vector3(0.023, 0.026, 0.012), at + Vector3(-0.014, 0.018, -0.0155), Color.WHITE))
		out.append(_soft(Vector3(0.011, 0.012, 0.01), at + Vector3(0.013, -0.017, -0.0145), Color(1, 1, 1).lerp(iris, 0.2)))
	return _finest(out)


static func _finest(shapes: Array) -> Array:
	for s: Dictionary in shapes:
		if maxf(s.size.x, s.size.y) > 0.03 and s.size.z > 0.02:
			s["detail"] = SoftShape.FINEST
	return shapes


## A lock of hair: broad at the top, running to a point. `turn`: how it leans to the side, and forward.
static func _lock(at: Vector3, wide: float, long: float, color: Color, side_turn := 0.0, tip := 0.0, deep := 0.07) -> Dictionary:
	return _soft(Vector3(wide, long, deep), at, color, Vector3(tip, 0, side_turn), Vector2(0.9, 1.0), 1.0, 0.3)


## The hair, in the head's own measure. `covered`: what stands up on top is left out (under a hat).
static func _hair(l: Dictionary, covered: bool) -> Array:
	var c: Color = l.hair
	var light := c.lightened(0.09)
	var dark := c.darkened(0.1)
	var tie: Color = (l.tunic as Color).lightened(0.15)
	var out := [
		_soft(Vector3(0.43, 0.34, 0.41), Vector3(0, 0.09, 0.035), c, Vector3.ZERO, Vector2(0.9, 0.9)),  # the crown
		_soft(Vector3(0.405, 0.33, 0.2), Vector3(0, 0.0, 0.11), c)]  # the back of the head
	var top := []
	var both := func(size: Vector3, at: Vector3, color: Color, lean: float, bottom := 0.5) -> void:
		for side: float in [-1.0, 1.0]:
			out.append(_soft(size, Vector3(at.x * side, at.y, at.z), color, Vector3(0, 0, lean * side), Vector2(0.9, 1.0), 1.0, bottom))
	match str(l.get("style", "short")):
		"tousled":
			both.call(Vector3(0.05, 0.16, 0.14), Vector3(0.195, 0.05, -0.03), c, 0.0)
			for t: Array in [[-0.13, 0.13, 0.5], [-0.06, 0.125, 0.25], [0.01, 0.135, -0.3], [0.08, 0.125, 0.35], [0.14, 0.13, -0.35]]:
				out.append(_lock(Vector3(t[0], t[1], -0.165), 0.1, 0.13, light if t[2] > 0.3 else c, t[2], 0.35))
			for t: Array in [[-0.12, -0.06, 0.9], [-0.04, -0.09, 0.4], [0.05, -0.08, -0.45], [0.12, -0.05, -0.9], [-0.1, 0.07, 0.8], [0.0, 0.04, 0.15], [0.1, 0.08, -0.75], [-0.05, 0.15, 0.4], [0.06, 0.16, -0.4]]:
				top.append(_soft(Vector3(0.12, 0.17, 0.1), Vector3(t[0], 0.215 - absf(t[0]) * 0.25, t[1]), light if t[2] > 0.0 else c, Vector3(0.35, 0, t[2]), SoftShape.BALL, 0.3, 1.0))
		"curly":
			for i in 26:  # curls all over, from the forehead round to the neck
				var a := i * 2.399963
				var up := 1.0 - i / 25.0 * 1.25
				var r := sqrt(maxf(0.0, 1.0 - up * up))
				var at := Vector3(sin(a) * r * 0.2, 0.08 + up * 0.165, 0.025 + cos(a) * r * 0.2)
				if at.z < -0.03 and at.y < 0.12:
					continue
				(top if at.y > 0.2 else out).append(_soft(Vector3.ONE * (0.125 if i % 3 else 0.14), at, light if i % 3 == 0 else c if i % 3 == 1 else dark))
			for x: float in [-0.13, -0.045, 0.045, 0.13]:
				out.append(_soft(Vector3(0.1, 0.09, 0.08), Vector3(x, 0.15 - absf(x) * 0.12, -0.15 + absf(x) * 0.22), light if x > 0.0 else c))
		"swept":
			both.call(Vector3(0.045, 0.15, 0.15), Vector3(0.196, 0.055, -0.02), dark, 0.0)
			for i in 4:  # a wave, up from the parting and over
				out.append(_soft(Vector3(0.2, 0.085, 0.11), Vector3(-0.08 + i * 0.062, 0.165 + sin(i * 1.0) * 0.025, -0.145 + i * 0.012), light if i % 2 == 0 else c, Vector3(0.2, 0, 0.35 - i * 0.28)))
			for i in 3:
				top.append(_soft(Vector3(0.17, 0.1, 0.33), Vector3(-0.09 + i * 0.09, 0.225 - absf(i - 1.0) * 0.02, -0.01), light if i == 1 else c, Vector3(0.12, 0, 0.3 - i * 0.35)))
		"bob":
			both.call(Vector3(0.09, 0.38, 0.23), Vector3(0.185, -0.03, 0.03), c, 0.05, 0.9)
			out.append(_soft(Vector3(0.44, 0.4, 0.22), Vector3(0, -0.035, 0.12), c, Vector3.ZERO, Vector2(0.75, 0.9)))
			both.call(Vector3(0.07, 0.24, 0.09), Vector3(0.18, 0.0, -0.1), light, 0.12, 0.5)
			for i in 5:
				out.append(_lock(Vector3((i - 2) * 0.068, 0.125, -0.166 + absf(i - 2.0) * 0.012), 0.1, 0.13, light if i % 2 == 0 else c, (i - 2) * 0.06, 0.3))
		"side_bob":  # short, parted on one side and brushed over to the other, longer there
			out.append(_soft(Vector3(0.42, 0.35, 0.2), Vector3(0, -0.01, 0.12), c, Vector3.ZERO, Vector2(0.8, 0.9)))
			out.append(_soft(Vector3(0.09, 0.32, 0.22), Vector3(0.185, 0.0, 0.03), c, Vector3(0, 0, 0.05), SoftShape.BALL, 1.0, 0.7))
			out.append(_lock(Vector3(0.18, 0.005, -0.1), 0.08, 0.25, light, 0.2, 0.0, 0.09))
			out.append(_soft(Vector3(0.06, 0.22, 0.2), Vector3(-0.19, 0.045, 0.03), dark))
			for i in 4:
				out.append(_soft(Vector3(0.21, 0.08, 0.1), Vector3(-0.06 + i * 0.062, 0.178 - i * i * 0.007, -0.145 + i * 0.016), light if i % 2 == 0 else c, Vector3(0.2, 0, -0.1 - i * 0.24)))
			out.append(_lock(Vector3(-0.14, 0.13, -0.13), 0.08, 0.14, c, -0.45, 0.3))
			for i in 3:
				top.append(_soft(Vector3(0.24, 0.11, 0.32), Vector3(-0.05 + i * 0.06, 0.235 - i * 0.012, 0.0), c if i == 1 else light, Vector3(0.05, 0, -0.1 - i * 0.2)))
		"long":
			out.append(_soft(Vector3(0.43, 0.72, 0.17), Vector3(0, -0.19, 0.135), c, Vector3.ZERO, Vector2(0.75, 0.9), 1.0, 0.72))
			for i in 4:  # it falls in waves
				out.append(_soft(Vector3(0.12, 0.5, 0.09), Vector3((i - 1.5) * 0.095, -0.28 - (0.03 if i in [1, 2] else 0.0), 0.185), light if i % 2 == 0 else dark, Vector3(0, 0, (i - 1.5) * 0.06), Vector2(0.9, 1.0), 1.0, 0.45))
			both.call(Vector3(0.08, 0.46, 0.17), Vector3(0.192, -0.09, 0.03), c, -0.03, 0.6)
			both.call(Vector3(0.06, 0.36, 0.08), Vector3(0.186, -0.05, -0.075), light, 0.05, 0.4)
			for side: float in [-1.0, 1.0]:  # parted in the middle
				out.append(_soft(Vector3(0.2, 0.085, 0.09), Vector3(side * 0.09, 0.15, -0.143), light, Vector3(0.2, side * -0.35, side * -0.5)))
				out.append(_soft(Vector3(0.09, 0.17, 0.08), Vector3(side * 0.17, 0.085, -0.1), c, Vector3(0, side * -0.4, side * 0.12)))
		"ponytail":
			both.call(Vector3(0.05, 0.2, 0.2), Vector3(0.194, 0.05, 0.02), c, 0.0)
			both.call(Vector3(0.03, 0.2, 0.035), Vector3(0.186, 0.0, -0.075), light, 0.08, 0.3)
			for i in 3:
				out.append(_soft(Vector3(0.21, 0.08, 0.09), Vector3(0.09 - i * 0.075, 0.16 - absf(i - 1.0) * 0.012, -0.145), light if i % 2 == 0 else c, Vector3(0.2, 0, -0.45 + i * 0.35)))
			out.append(_soft(Vector3(0.09, 0.09, 0.07), Vector3(0, 0.13, 0.235), tie, Vector3(0.4, 0, 0)))
			out.append(_soft(Vector3(0.15, 0.22, 0.15), Vector3(0, 0.07, 0.3), c, Vector3(-0.5, 0, 0)))
			out.append(_soft(Vector3(0.13, 0.36, 0.12), Vector3(0, -0.1, 0.33), light, Vector3(-0.05, 0, 0), SoftShape.BALL, 1.0, 0.45))
			out.append(_soft(Vector3(0.1, 0.3, 0.09), Vector3(0.025, -0.1, 0.345), c, Vector3(0.05, 0, 0.12), SoftShape.BALL, 1.0, 0.35))
		"braids":
			both.call(Vector3(0.06, 0.26, 0.22), Vector3(0.192, 0.03, 0.02), c, 0.0, 0.8)
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.2, 0.085, 0.09), Vector3(side * 0.09, 0.15, -0.143), light, Vector3(0.2, side * -0.35, side * -0.5)))
				out.append(_soft(Vector3(0.09, 0.17, 0.08), Vector3(side * 0.17, 0.085, -0.095), c, Vector3(0, side * -0.4, side * 0.12)))
				for i in 5:
					for half: float in [-1.0, 1.0]:
						out.append(_soft(Vector3(0.058, 0.095, 0.062) * (1.0 - i * 0.05), Vector3(side * (0.19 - i * 0.008) + half * 0.017, -0.105 - i * 0.062, -0.06 - mini(i, 2) * 0.042), light if half > 0.0 else c, Vector3(0, 0, half * 0.5)))
				out.append(_soft(Vector3(0.056, 0.03, 0.056), Vector3(side * 0.155, -0.405, -0.147), tie))
				out.append(_soft(Vector3(0.056, 0.09, 0.056), Vector3(side * 0.155, -0.455, -0.147), c, Vector3.ZERO, SoftShape.BALL, 1.0, 0.4))
		"bun":
			both.call(Vector3(0.05, 0.2, 0.2), Vector3(0.194, 0.05, 0.02), c, 0.0)
			both.call(Vector3(0.026, 0.19, 0.03), Vector3(0.186, 0.0, -0.08), light, 0.1, 0.3)
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.21, 0.08, 0.09), Vector3(side * 0.085, 0.158, -0.143), light if side > 0.0 else c, Vector3(0.2, 0, side * -0.4)))
			top.append(_soft(Vector3(0.14, 0.05, 0.14), Vector3(0, 0.24, 0.07), tie))
			top.append(_soft(Vector3(0.17, 0.13, 0.17), Vector3(0, 0.29, 0.075), light))
			top.append(_soft(Vector3(0.17, 0.055, 0.12), Vector3(0, 0.292, 0.075), c, Vector3(0, 0.5, 0.45)))
		_:
			both.call(Vector3(0.045, 0.14, 0.15), Vector3(0.196, 0.06, -0.02), c, 0.0)
			for i in 5:
				out.append(_soft(Vector3(0.1, 0.1, 0.09), Vector3((i - 2) * 0.066, 0.158 - absf(i - 2.0) * 0.008, -0.148 + absf(i - 2.0) * 0.014), light if i % 2 == 0 else c, Vector3(0.3, 0, 0.35), SoftShape.BALL, 1.0, 0.45))
			for i in 3:
				top.append(_soft(Vector3(0.17, 0.09, 0.3), Vector3((i - 1) * 0.09, 0.215 - absf(i - 1.0) * 0.022, 0.0), light if i == 1 else c, Vector3(0.1, 0, (1 - i) * 0.35)))
	return out if covered else out + top


## `boxes`, worn in `slot`, as they sit on a round head: hats lower, and a little wider for the hair; glasses before the eyes.
static func _fitted(boxes: Array, slot: String) -> Array:
	if not slot in ["head", "face"]:
		return boxes
	var glasses := slot == "face"
	var band := not glasses and boxes.any(func(b: Dictionary) -> bool: return _is_band(b))  # (ears on a band stand on top of the hair)
	return boxes.map(func(b: Dictionary) -> Dictionary:
		var fits := b.duplicate()
		var wide := Vector3(1.0, 1.0, 1.0) if band or glasses else Vector3(1.07, 1.0, 1.07)
		fits.size = b.size * wide
		fits.at = b.at * wide - Vector3(0, 0.012 if band else 0.03 if glasses else 0.06, 0)
		return fits)


static func _is_band(b: Dictionary) -> bool:
	return b.on == "head" and b.size.x > 0.42 and b.size.z < 0.1 and b.size.y < 0.1


## What is worn, in the same soft shapes: hats round, the rest with softened edges.
static func _worn(boxes: Array) -> Array:
	return boxes.map(func(b: Dictionary) -> Dictionary:
		var size: Vector3 = b.size
		if _is_band(b):  # over the top of the head, from ear to ear
			return SoftShape.curve(0.47, 0.035, 0.05, -0.2, Vector3(0, 0.272, b.at.z + 0.01), b.color)
		var hat: bool = b.on == "head" and minf(size.x, size.z) > 0.3
		var thin := minf(size.x, minf(size.y, size.z)) < 0.03
		return _soft(size, b.at, b.color, Vector3.ZERO, Vector2(0.35 if size.y < 0.08 else 0.45, 0.85) if hat else SoftShape.BLOCK if thin else Vector2(0.5, 0.5)))


static func _soft(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _part(shapes: Array) -> MeshInstance3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.75
		_mat.metallic_specular = 0.25
		_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP  # light goes softly round
		_mat.rim_enabled = true
		_mat.rim = 0.16
		_mat.rim_tint = 0.6
	var m := MeshInstance3D.new()
	m.mesh = SoftShape.mesh(shapes)
	m.material_override = _mat
	return m
