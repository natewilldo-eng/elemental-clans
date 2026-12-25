class_name PersonFigure
extends Node3D
## A person built in code from soft-edged boxes (PetShape). The people of the world (NpcBody) and the players
## (PlayerBody) are both one. Its feet are at its origin and it faces -Z. It only draws and moves its limbs.
##
## S5-40: boys and girls, with hair in many styles, a face that blinks, and clothes of several cuts
## (PlayerLook.CHOICES names them). Each limb is one mesh, coloured by its vertices.

const LEATHER := Color(0.33, 0.23, 0.15)
const BRASS := Color(0.86, 0.7, 0.36)
const CREAM := Color(0.93, 0.89, 0.8)
## How much is taken off the edges.
const EDGE := 0.014
const DARK := Color(0.12, 0.1, 0.1)
const EYES := Color(0.33, 0.22, 0.14)
## Seconds between blinks (at least), and how long one takes.
const BLINK_EVERY := 3.2
const BLINK := 0.13

## True while walking (legs and arms swing).
var walking := false
## True while sitting (legs forward).
var sitting := false
## True while hanging from a kite (arms up).
var arms_up := false
## S6-18: true while swinging what is in the right hand.
var swinging := false
## S7-22: true while eating what is in the right hand.
var eating := false
## S8-5: true while singing: the mouth opens and closes, and they sway a little.
var singing := false
## How fast the legs go (1 at a walk).
var pace := 1.0
## What it was last built from.
var look: Dictionary = {}

var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _head: Node3D
var _eyes: Node3D
var _skirt: Node3D
var _anim := 0.0
var _swing := 0.0
var _to_blink := 1.0
var _held: HeldTool
var _held_word := ""
var _swing_at := 0.0
var _chew := 0.0
var _mouth: MeshInstance3D
var _sung := randf() * 10.0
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
	look = p_look
	var girl: bool = look.get("figure") in ["girl", "woman"]
	var outfit: String = look.get("outfit", "shirt")
	for x: float in [-0.11, 0.11]:
		var hip := Node3D.new()  # each leg swings about its top
		hip.position = Vector3(x, 0.8, 0)
		add_child(hip)
		hip.add_child(_part(_leg(look, girl)))
		_legs.append(hip)
	add_child(_part(_torso(look, girl, outfit)))
	_skirt = null
	if outfit == "dress":
		_skirt = _part(_skirt_boxes(look))
		_skirt.position.y = 0.92
		add_child(_skirt)
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * (0.285 if look.get("figure") == "woman" else 0.27 if girl else 0.335 if look.get("figure") == "man" else 0.3), 1.36, 0)
		add_child(shoulder)
		shoulder.add_child(_part(_arm(look, girl, outfit, side)))
		_arms.append(shoulder)
	_held = HeldTool.new()  # in the right hand, the handle pointing forward
	_held.position = Vector3(0, -0.6, 0)
	_held.rotation.x = -PI / 2.0
	_arms[1].add_child(_held)
	_held.show_word(_held_word)
	_mouth = null
	_head = Node3D.new()
	_head.position = Vector3(0, 1.6, 0)
	add_child(_head)
	# (Under a hat the hair lies flat.)
	var covered := wear.any(func(id: String) -> bool: return Accessories.all().get(id, {}).get("slot") == "head")
	_head.add_child(_part(_face(look, girl) + _hair(look, covered)))
	_eyes = _part(_eye_boxes(look, girl))
	_eyes.position.y = 0.02
	_head.add_child(_eyes)
	for id in wear:
		for b: Dictionary in Accessories.boxes_of(id):
			var m := StandardMaterial3D.new()
			m.albedo_color = b.color
			(_head if b.on == "head" else self as Node3D).add_child(_box(b.size, m, b.at))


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
		_legs[i].rotation.x = PI * 0.45 if sitting else swing
		_arms[i].rotation.x = PI * 0.95 if arms_up else (0.7 if sitting else -swing * 0.8)
	if _arms.size() > 1 and not arms_up:
		var reach := _reach_now(delta)
		_arms[1].rotation.x = _arms[1].rotation.x * (1.0 - clampf(reach, 0.0, 1.0 if eating else 0.8)) + reach
		var soon := 1.0 - exp(-delta * 12.0)  # S7-22: in towards the mouth; it has no elbow, so it draws in a little instead
		_arms[1].rotation.z = lerpf(_arms[1].rotation.z, -0.75 if eating else 0.0, soon)
		_arms[1].scale.y = lerpf(_arms[1].scale.y, 0.75 if eating else 1.0, soon)
	if _skirt != null:  # it gives a little with each step, and lies over the knees of someone sitting
		_skirt.scale = Vector3(1.0, 0.5, 1.7) if sitting else Vector3(1.0, 1.0, 1.0 + absf(sin(_anim)) * _swing * 0.35)
		_skirt.position.z = -0.14 if sitting else 0.0
	if singing or _mouth != null:
		_sing(delta)
	_to_blink -= delta
	if _eyes != null:
		_eyes.scale.y = 0.12 if _to_blink < BLINK else 1.0
	if _to_blink <= 0.0:
		_to_blink = BLINK_EVERY + randf() * 2.5


func _sing(delta: float) -> void:
	if _head == null:
		return
	if _mouth == null:
		_mouth = _part([_soft(Vector3(0.075, 0.07, 0.012), Vector3.ZERO, Color(0.32, 0.08, 0.09))])
		_mouth.position = Vector3(0, -0.108, -0.171)
		_head.add_child(_mouth)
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

static func _leg(l: Dictionary, girl: bool) -> Array:
	var w := 0.165 if girl else 0.18
	var boots: Color = l.boots
	return [
		_soft(Vector3(w, 0.4, 0.2), Vector3(0, -0.18, 0), l.trousers),
		_soft(Vector3(w * 0.92, 0.32, 0.18), Vector3(0, -0.46, 0), (l.trousers as Color).darkened(0.05)),
		_soft(Vector3(w + 0.015, 0.17, 0.205), Vector3(0, -0.645, 0), boots),
		_soft(Vector3(w + 0.03, 0.045, 0.22), Vector3(0, -0.565, 0), boots.lightened(0.14)),  # the turned-down top
		_soft(Vector3(w + 0.02, 0.1, 0.29), Vector3(0, -0.73, -0.035), boots),
		_soft(Vector3(w + 0.025, 0.035, 0.3), Vector3(0, -0.783, -0.035), boots.darkened(0.4))]  # sole


static func _torso(l: Dictionary, girl: bool, outfit: String) -> Array:
	var top: Color = l.tunic
	var low: Color = l.trousers
	var w := 0.44 if l.get("figure") == "woman" else 0.41 if girl else 0.53 if l.get("figure") == "man" else 0.46
	var out := [
		_soft(Vector3(w, 0.36, 0.26), Vector3(0, 1.22, 0), top),
		_soft(Vector3(w * (0.95 if girl else 0.985), 0.26, 0.252), Vector3(0, 0.98, 0), top),
		_soft(Vector3(w * 0.98, 0.14, 0.25), Vector3(0, 0.83, 0), low),
		_soft(Vector3(0.15, 0.12, 0.15), Vector3(0, 1.42, 0), (l.skin as Color).darkened(0.08)),  # neck
		_soft(Vector3(0.25, 0.05, 0.22), Vector3(0, 1.395, 0), top.lightened(0.22))]  # collar
	var belt := true
	match outfit:
		"tunic":
			out.append(_soft(Vector3(w + 0.03, 0.17, 0.285), Vector3(0, 0.79, 0), top.darkened(0.06)))
			out.append(_soft(Vector3(w + 0.04, 0.035, 0.295), Vector3(0, 0.715, 0), top.lightened(0.25)))
			out.append(_soft(Vector3(0.09, 0.14, 0.012), Vector3(0, 1.32, -0.131), CREAM))
		"overalls":
			belt = false
			out.append(_soft(Vector3(w + 0.015, 0.16, 0.268), Vector3(0, 0.92, 0), low))
			out.append(_soft(Vector3(w * 0.66, 0.24, 0.02), Vector3(0, 1.1, -0.128), low))
			out.append(_soft(Vector3(w * 0.36, 0.09, 0.012), Vector3(0, 1.1, -0.139), low.lightened(0.12)))  # pocket
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.055, 0.4, 0.274), Vector3(side * w * 0.27, 1.22, 0), low))
				out.append(_soft(Vector3(0.035, 0.035, 0.012), Vector3(side * w * 0.27, 1.2, -0.141), BRASS))
		"jacket":
			out.append(_soft(Vector3(0.13, 0.44, 0.012), Vector3(0, 1.17, -0.13), CREAM))  # the shirt under it
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.06, 0.24, 0.016), Vector3(side * 0.09, 1.27, -0.133), top.darkened(0.25), Vector3(0, 0, side * -0.22)))
				out.append(_soft(Vector3(0.1, 0.075, 0.014), Vector3(side * w * 0.32, 1.02, -0.13), top.darkened(0.14)))
			out.append(_soft(Vector3(w + 0.02, 0.1, 0.275), Vector3(0, 0.83, 0), top.darkened(0.1)))
		"hoodie":  # open over a shirt with a snowman on it
			belt = false
			var shirt := Color(0.12, 0.4, 0.27)
			out.append(_soft(Vector3(w * 0.56, 0.56, 0.012), Vector3(0, 1.1, -0.131), shirt))
			out.append(_soft(Vector3(0.16, 0.04, 0.04), Vector3(0, 1.39, -0.105), shirt.lightened(0.12)))
			for ball: Array in [[0.12, 1.06], [0.085, 1.15]]:
				out.append(_soft(Vector3(ball[0], ball[0] * 0.85, 0.012), Vector3(0, ball[1], -0.138), Color(0.97, 0.98, 1.0)))
			out.append(_soft(Vector3(0.1, 0.02, 0.014), Vector3(0, 1.112, -0.143), Color(0.82, 0.2, 0.2)))  # scarf
			out.append(_soft(Vector3(0.08, 0.035, 0.014), Vector3(0, 1.2, -0.14), Color(0.82, 0.2, 0.2)))  # hat
			out.append(_soft(Vector3(0.022, 0.022, 0.014), Vector3(0.04, 1.225, -0.14), Color.WHITE))
			out.append(_soft(Vector3(0.035, 0.014, 0.012), Vector3(0.012, 1.145, -0.147), Color(0.95, 0.55, 0.15)))  # nose
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.012, 0.012, 0.01), Vector3(side * 0.02, 1.165, -0.145), DARK))
				out.append(_soft(Vector3(0.03, 0.58, 0.016), Vector3(side * w * 0.29, 1.1, -0.135), top.darkened(0.22)))  # zip
				out.append(_soft(Vector3(0.018, 0.16, 0.014), Vector3(side * w * 0.2, 1.3, -0.142), CREAM))  # cord
			out.append(_soft(Vector3(w + 0.015, 0.07, 0.272), Vector3(0, 0.83, 0.004), top.darkened(0.12)))
			out.append(_soft(Vector3(0.36, 0.16, 0.13), Vector3(0, 1.37, 0.16), top.darkened(0.08)))  # the hood, down
		"fluffy":  # a soft, thick coat
			belt = false
			for i in 4:
				out.append(_soft(Vector3(w + (0.07 if i % 2 == 0 else 0.055), 0.155, 0.33), Vector3(0, 1.31 - i * 0.14, 0), top if i % 2 == 0 else top.darkened(0.05), Vector3.ZERO, 0.035))
			out.append(_soft(Vector3(0.36, 0.11, 0.31), Vector3(0, 1.405, 0.01), top.lightened(0.25), Vector3.ZERO, 0.035))
			out.append(_soft(Vector3(0.035, 0.54, 0.014), Vector3(0, 1.09, -0.166), top.darkened(0.2)))
		"blouse":  # a soft top with a wide neck that falls in folds, over a dark one
			belt = false
			var skin: Color = l.skin
			out.remove_at(out.size() - 1)  # (no collar)
			out.append(_soft(Vector3(w * 0.72, 0.055, 0.268), Vector3(0, 1.375, 0), skin))
			out.append(_soft(Vector3(w * 0.6, 0.05, 0.012), Vector3(0, 1.335, -0.131), skin))
			for side: float in [-1.0, 1.0]:
				out.append(_soft(Vector3(0.028, 0.07, 0.276), Vector3(side * w * 0.3, 1.37, 0), DARK))
				out.append(_soft(Vector3(w * 0.46, 0.05, 0.026), Vector3(side * w * 0.22, 1.29, -0.136), top.lightened(0.08), Vector3(0, 0, side * 0.24)))
				out.append(_soft(Vector3(w * 0.42, 0.035, 0.02), Vector3(side * w * 0.2, 1.225, -0.134), top.darkened(0.12), Vector3(0, 0, side * 0.2)))
			out.append(_soft(Vector3(w + 0.025, 0.09, 0.275), Vector3(0, 0.86, 0), top.darkened(0.08)))
		"dress":
			belt = false
			out.append(_soft(Vector3(w + 0.01, 0.07, 0.27), Vector3(0, 0.93, 0), top.lightened(0.3)))  # sash
			out.append(_soft(Vector3(0.12, 0.09, 0.03), Vector3(0, 0.93, 0.14), top.lightened(0.3)))
			out.append(_soft(Vector3(w * 0.7, 0.03, 0.012), Vector3(0, 1.3, -0.131), top.lightened(0.22)))
		_:
			out.append(_soft(Vector3(0.05, 0.4, 0.012), Vector3(0, 1.17, -0.13), top.lightened(0.14)))
			for y: float in [1.06, 1.17, 1.28]:
				out.append(_soft(Vector3(0.022, 0.022, 0.01), Vector3(0, y, -0.138), CREAM))
	if belt:
		out.append(_soft(Vector3(w + 0.02, 0.06, 0.275), Vector3(0, 0.895, 0), LEATHER))
		out.append(_soft(Vector3(0.07, 0.055, 0.02), Vector3(0, 0.895, -0.138), BRASS))
	if l.has("cloak"):
		var cloak: Color = l.cloak
		out.append(_soft(Vector3(w + 0.1, 0.09, 0.32), Vector3(0, 1.385, 0.015), cloak))
		out.append(_soft(Vector3(w + 0.04, 0.42, 0.05), Vector3(0, 1.16, 0.165), cloak))
		out.append(_soft(Vector3(w + 0.1, 0.42, 0.055), Vector3(0, 0.78, 0.185), cloak.darkened(0.06)))
		out.append(_soft(Vector3(0.055, 0.055, 0.025), Vector3(0, 1.375, -0.15), BRASS))
	return out


## The skirt of a dress, down from the waist.
static func _skirt_boxes(l: Dictionary) -> Array:
	var c: Color = l.tunic
	return [
		_soft(Vector3(0.45, 0.16, 0.31), Vector3(0, -0.07, 0), c),
		_soft(Vector3(0.5, 0.15, 0.37), Vector3(0, -0.19, 0), c.darkened(0.03)),
		_soft(Vector3(0.55, 0.13, 0.43), Vector3(0, -0.3, 0), c.darkened(0.06)),
		_soft(Vector3(0.56, 0.035, 0.44), Vector3(0, -0.36, 0), c.lightened(0.3))]


static func _arm(l: Dictionary, girl: bool, outfit: String, side: float) -> Array:
	var w := 0.115 if girl else 0.14
	var top: Color = l.tunic
	var skin: Color = l.skin
	var out := [_soft(Vector3(w + 0.03, 0.17, 0.175), Vector3(0, -0.06, 0), top)]
	if outfit == "dress":  # short sleeves
		out.append(_soft(Vector3(w + 0.035, 0.03, 0.18), Vector3(0, -0.145, 0), top.lightened(0.22)))
		out.append(_soft(Vector3(w * 0.9, 0.42, 0.125), Vector3(0, -0.34, 0), skin))
	elif outfit == "blouse":  # short sleeves, and a watch
		out.append(_soft(Vector3(w + 0.045, 0.08, 0.19), Vector3(0, -0.12, 0), top.darkened(0.06)))
		out.append(_soft(Vector3(w * 0.9, 0.42, 0.125), Vector3(0, -0.34, 0), skin))
		if side < 0.0:
			out.append(_soft(Vector3(w * 0.9 + 0.02, 0.035, 0.145), Vector3(0, -0.52, 0), BRASS))
			out.append(_soft(Vector3(0.016, 0.05, 0.055), Vector3(side * (w * 0.45 + 0.012), -0.52, 0), CREAM))
	elif outfit == "fluffy":
		for i in 4:
			out.append(_soft(Vector3(w + (0.06 if i % 2 == 0 else 0.045), 0.145, 0.195), Vector3(0, -0.08 - i * 0.13, 0), top if i % 2 == 0 else top.darkened(0.05), Vector3.ZERO, 0.03))
	else:
		out.append(_soft(Vector3(w, 0.4, 0.15), Vector3(0, -0.32, 0), top))
		out.append(_soft(Vector3(w + 0.015, 0.05, 0.165), Vector3(0, -0.52, 0), top.lightened(0.22) if outfit != "jacket" else top.darkened(0.2)))
	out.append(_soft(Vector3(w * 0.85, 0.12, 0.125), Vector3(0, -0.6, 0), skin))
	out.append(_soft(Vector3(0.035, 0.075, 0.045), Vector3(side * -w * 0.42, -0.585, -0.06), skin))  # thumb
	return out


## S6-18: the right hand and sleeve as the player sees their own: the hand at the origin, the arm down from it (HandView).
static func forearm(l: Dictionary) -> MeshInstance3D:
	var girl: bool = l.get("figure") in ["girl", "woman"]
	var w := 0.13 if girl else 0.15
	var skin: Color = l.skin
	var top: Color = l.tunic
	var bare: bool = l.get("outfit") in ["dress", "blouse"]
	return _part([
		_soft(Vector3(w, 0.16, w), Vector3(0, -0.02, 0), skin, Vector3.ZERO, 0.03),
		_soft(Vector3(0.05, 0.12, 0.06), Vector3(-w * 0.52, 0.0, -0.03), skin.darkened(0.05), Vector3(0.3, 0, 0.2), 0.02),  # thumb
		_soft(Vector3(w + 0.03, 0.06, w + 0.03), Vector3(0, -0.13, 0), skin if bare else top.lightened(0.22), Vector3.ZERO, 0.02),
		_soft(Vector3(w + 0.01, 1.3, w + 0.01), Vector3(0, -0.8, 0), skin if bare else top, Vector3.ZERO, 0.03)])


static func _face(l: Dictionary, girl: bool) -> Array:
	var skin: Color = l.skin
	var hair: Color = l.hair
	var out := [
		_soft(Vector3(0.36, 0.36, 0.34), Vector3.ZERO, skin, Vector3.ZERO, 0.03),
		_soft(Vector3(0.05, 0.06, 0.04), Vector3(0, -0.035, -0.178), skin.darkened(0.07)),  # nose
		_soft(Vector3(0.1 if girl else 0.12, 0.022, 0.012), Vector3(0, -0.105, -0.168), skin.lerp(Color(0.72, 0.2, 0.22), 0.5 if girl else 0.38))]
	for side: float in [-1.0, 1.0]:
		out.append(_soft(Vector3(0.04, 0.09, 0.07), Vector3(side * 0.185, -0.01, 0.01), skin.darkened(0.05)))  # ear
		out.append(_soft(Vector3(0.06, 0.035, 0.01), Vector3(side * 0.118, -0.06, -0.168), skin.lerp(Color(0.95, 0.42, 0.4), 0.28)))  # cheek
		out.append(_soft(Vector3(0.085, 0.018 if girl else 0.026, 0.014), Vector3(side * 0.085, 0.088, -0.17), hair.darkened(0.25), Vector3(0, 0, side * (-0.05 if girl else 0.0))))
	var lips := skin.lerp(Color(0.72, 0.2, 0.22), 0.5 if girl else 0.38)
	for side: float in [-1.0, 1.0]:
		out.append(_soft(Vector3(0.026, 0.022, 0.012), Vector3(side * (0.058 if girl else 0.068), -0.094, -0.168), lips, Vector3(0, 0, side * 0.7)))
	if l.get("outfit") == "blouse":  # earrings: a blue stone and a gold drop
		for side: float in [-1.0, 1.0]:
			out.append(_soft(Vector3(0.022, 0.024, 0.024), Vector3(side * 0.226, -0.075, -0.05), Color(0.25, 0.62, 0.66)))
			out.append(_soft(Vector3(0.014, 0.08, 0.026), Vector3(side * 0.226, -0.135, -0.05), BRASS))
	var beard: Variant = l.get("beard", false)
	if beard is String:
		out.append_array(_beard(beard, hair, skin))
	elif beard:
		out.append(_soft(Vector3(0.33, 0.12, 0.08), Vector3(0, -0.175, -0.15), hair))
		out.append(_soft(Vector3(0.15, 0.026, 0.02), Vector3(0, -0.08, -0.176), hair))
		for side: float in [-1.0, 1.0]:
			out.append(_soft(Vector3(0.04, 0.24, 0.14), Vector3(side * 0.175, -0.07, -0.09), hair))
	return out


## A beard of one of the kinds in PlayerLook.CHOICES.
static func _beard(kind: String, hair: Color, skin: Color) -> Array:
	var out := []
	if kind == "none":
		return out
	var grey := kind == "greying"
	var lip := hair.lerp(Color(0.62, 0.6, 0.57), 0.3) if grey else hair
	var chin := hair.lerp(Color(0.8, 0.79, 0.76), 0.82) if grey else hair
	var cheeks := hair.lerp(Color(0.62, 0.6, 0.57), 0.45) if grey else hair
	if kind == "short":  # a few days of it
		lip = skin.lerp(hair, 0.5)
		chin = lip
		cheeks = lip
	var deep := 0.02 if kind == "short" else 0.05
	for side: float in [-1.0, 1.0]:
		out.append(_soft(Vector3(0.085, 0.032, deep * 0.6 + 0.012), Vector3(side * 0.04, -0.078, -0.172), lip, Vector3(0, 0, side * -0.18)))
	if kind == "moustache":
		return out
	out.append(_soft(Vector3(0.3, 0.075, deep + 0.03), Vector3(0, -0.155, -0.165), chin))
	for side: float in [-1.0, 1.0]:
		out.append(_soft(Vector3(0.05, 0.1, deep + 0.02), Vector3(side * 0.115, -0.12, -0.162), cheeks if grey else chin))
		out.append(_soft(Vector3(0.024 + deep * 0.4, 0.24, 0.17), Vector3(side * 0.178, -0.075, -0.085), cheeks))
	if kind != "short":
		out.append(_soft(Vector3(0.27, 0.09, 0.1), Vector3(0, -0.215, -0.14), chin))
		out.append(_soft(Vector3(0.16, 0.05, 0.08), Vector3(0, -0.27, -0.14), chin.lightened(0.06)))
	return out


## Both eyes, measured from their own height (they close about it).
static func _eye_boxes(l: Dictionary, girl: bool) -> Array:
	var iris: Color = l.get("eyes", EYES)
	var out := []
	for side: float in [-1.0, 1.0]:
		out.append(_soft(Vector3(0.082, 0.078, 0.012), Vector3(side * 0.085, 0, -0.168), Color(0.97, 0.97, 0.95)))
		out.append(_soft(Vector3(0.05, 0.066, 0.012), Vector3(side * 0.08, -0.002, -0.173), iris))
		out.append(_soft(Vector3(0.026, 0.038, 0.012), Vector3(side * 0.08, -0.002, -0.177), DARK))
		out.append(_soft(Vector3(0.014, 0.016, 0.01), Vector3(side * 0.08 - 0.012, 0.016, -0.182), Color.WHITE))
		if girl:
			out.append(_soft(Vector3(0.094, 0.014, 0.016), Vector3(side * 0.088, 0.043, -0.171), DARK))
			out.append(_soft(Vector3(0.024, 0.014, 0.014), Vector3(side * 0.137, 0.05, -0.168), DARK, Vector3(0, 0, side * 0.6)))
	return out


## The hair, in the head's own measure. `covered`: what stands up on top is left out (under a hat).
static func _hair(l: Dictionary, covered: bool) -> Array:
	var c: Color = l.hair
	var light := c.lightened(0.07)
	var tie: Color = (l.tunic as Color).lightened(0.15)
	var out := [
		_soft(Vector3(0.4, 0.1, 0.39), Vector3(0, 0.17, 0.015), c),
		_soft(Vector3(0.4, 0.27, 0.09), Vector3(0, 0.045, 0.165), c)]
	var top := []
	var sides := func(width: float, long: float, deep: float, y: float, z: float) -> void:
		for side: float in [-1.0, 1.0]:
			out.append(_soft(Vector3(width, long, deep), Vector3(side * 0.188, y, z), c))
	match str(l.get("style", "short")):
		"tousled":
			sides.call(0.035, 0.13, 0.28, 0.1, 0.05)
			out.append(_soft(Vector3(0.17, 0.08, 0.05), Vector3(-0.09, 0.135, -0.175), light, Vector3(0, 0, 0.25)))
			out.append(_soft(Vector3(0.17, 0.075, 0.05), Vector3(0.08, 0.14, -0.178), c, Vector3(0, 0, -0.3)))
			for t: Array in [[-0.11, 0.08, 0.35], [0.03, -0.02, -0.25], [0.12, 0.1, -0.4], [-0.03, 0.14, 0.2], [-0.1, -0.1, 0.4], [0.11, -0.11, -0.3]]:
				top.append(_soft(Vector3(0.14, 0.1, 0.15), Vector3(t[0], 0.225, t[1]), light if t[2] > 0.0 else c, Vector3(0.2, 0, t[2])))
		"curly":
			sides.call(0.05, 0.17, 0.3, 0.08, 0.05)
			for x: float in [-0.13, 0.0, 0.13]:
				out.append(_soft(Vector3(0.12, 0.09, 0.07), Vector3(x, 0.14, -0.172), light if x == 0.0 else c, Vector3(0, 0, x * 2.0)))
				out.append(_soft(Vector3(0.13, 0.13, 0.08), Vector3(x, 0.0, 0.2), light if x == 0.0 else c, Vector3(0, 0, 0.4)))
				for z: float in [-0.12, 0.02, 0.15]:
					top.append(_soft(Vector3(0.14, 0.11, 0.14), Vector3(x, 0.225, z), light if (x == 0.0) != (z == 0.02) else c, Vector3(0.3, 0.5, 0.2)))
		"swept":
			sides.call(0.035, 0.13, 0.28, 0.1, 0.05)
			out.append(_soft(Vector3(0.27, 0.085, 0.055), Vector3(0.05, 0.14, -0.178), light, Vector3(0, 0, -0.2)))
			out.append(_soft(Vector3(0.1, 0.06, 0.05), Vector3(-0.14, 0.15, -0.172), c, Vector3(0, 0, 0.3)))
			top.append(_soft(Vector3(0.3, 0.07, 0.36), Vector3(0.04, 0.235, 0.0), light, Vector3(0, 0, -0.08)))
		"bob":
			sides.call(0.06, 0.34, 0.3, 0.0, 0.05)
			out.append(_soft(Vector3(0.43, 0.37, 0.1), Vector3(0, -0.02, 0.175), c))
			out.append(_soft(Vector3(0.37, 0.085, 0.05), Vector3(0, 0.13, -0.175), light))
		"side_bob":  # short, parted on one side and brushed over to the other, longer there
			out.append(_soft(Vector3(0.055, 0.3, 0.3), Vector3(0.193, 0.02, 0.06), c))
			out.append(_soft(Vector3(0.05, 0.13, 0.07), Vector3(0.19, -0.04, -0.11), light))
			out.append(_soft(Vector3(0.04, 0.19, 0.22), Vector3(-0.188, 0.07, 0.085), c))
			out.append(_soft(Vector3(0.42, 0.33, 0.1), Vector3(0, -0.005, 0.175), c))
			out.append(_soft(Vector3(0.28, 0.095, 0.06), Vector3(0.07, 0.145, -0.176), light, Vector3(0, 0, -0.26)))
			out.append(_soft(Vector3(0.12, 0.07, 0.05), Vector3(-0.135, 0.155, -0.172), c, Vector3(0, 0, 0.35)))
			top.append(_soft(Vector3(0.34, 0.085, 0.36), Vector3(0.02, 0.235, 0.01), light, Vector3(0, 0, -0.07)))
			top.append(_soft(Vector3(0.2, 0.06, 0.24), Vector3(0.06, 0.28, 0.02), c, Vector3(0, 0, -0.12)))
		"long":
			sides.call(0.055, 0.4, 0.22, -0.03, 0.07)
			out.append(_soft(Vector3(0.42, 0.48, 0.09), Vector3(0, -0.12, 0.185), c))
			out.append(_soft(Vector3(0.35, 0.24, 0.07), Vector3(0, -0.44, 0.19), light))
			out.append(_soft(Vector3(0.21, 0.08, 0.05), Vector3(-0.08, 0.14, -0.175), light, Vector3(0, 0, 0.22)))
			out.append(_soft(Vector3(0.17, 0.075, 0.05), Vector3(0.1, 0.145, -0.173), c, Vector3(0, 0, -0.28)))
		"ponytail":
			sides.call(0.035, 0.2, 0.26, 0.07, 0.06)
			out.append(_soft(Vector3(0.22, 0.075, 0.05), Vector3(0.07, 0.14, -0.175), light, Vector3(0, 0, -0.2)))
			out.append(_soft(Vector3(0.14, 0.065, 0.05), Vector3(-0.12, 0.148, -0.173), c, Vector3(0, 0, 0.25)))
			out.append(_soft(Vector3(0.1, 0.09, 0.07), Vector3(0, 0.1, 0.235), tie))
			out.append(_soft(Vector3(0.14, 0.24, 0.11), Vector3(0, -0.02, 0.29), c, Vector3(-0.2, 0, 0)))
			out.append(_soft(Vector3(0.1, 0.2, 0.08), Vector3(0, -0.2, 0.31), light, Vector3(0.05, 0, 0)))
		"braids":
			sides.call(0.05, 0.28, 0.24, 0.03, 0.03)
			out.append(_soft(Vector3(0.18, 0.07, 0.05), Vector3(-0.09, 0.145, -0.174), light, Vector3(0, 0, 0.2)))
			out.append(_soft(Vector3(0.18, 0.07, 0.05), Vector3(0.09, 0.145, -0.174), light, Vector3(0, 0, -0.2)))
			for side: float in [-1.0, 1.0]:
				for i in 4:
					out.append(_soft(Vector3(0.085 - i * 0.006, 0.09, 0.075), Vector3(side * (0.2 - i * 0.012), -0.13 - i * 0.075, -0.07 - mini(i, 2) * 0.045), light if i % 2 == 0 else c, Vector3(0, 0, side * (0.25 if i % 2 == 0 else -0.25))))
				out.append(_soft(Vector3(0.07, 0.035, 0.07), Vector3(side * 0.16, -0.405, -0.16), tie))
				out.append(_soft(Vector3(0.055, 0.06, 0.055), Vector3(side * 0.16, -0.45, -0.16), c))
		"bun":
			sides.call(0.035, 0.2, 0.24, 0.07, 0.06)
			out.append(_soft(Vector3(0.36, 0.055, 0.05), Vector3(0, 0.15, -0.173), light))
			top.append(_soft(Vector3(0.12, 0.05, 0.12), Vector3(0, 0.235, 0.07), tie))
			top.append(_soft(Vector3(0.18, 0.14, 0.18), Vector3(0, 0.31, 0.07), light))
		_:
			sides.call(0.03, 0.11, 0.26, 0.11, 0.05)
			out.append(_soft(Vector3(0.36, 0.055, 0.045), Vector3(0, 0.15, -0.172), light))
	return out if covered else out + top


## A box of PetShape with only its very edges taken off (metres), so that limbs meet without gaps.
static func _soft(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, edge := EDGE) -> Dictionary:
	var b := PetShape.box(size, at, color, turn)
	b["cut"] = edge
	return b


static func _part(boxes: Array) -> MeshInstance3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.95
	var m := MeshInstance3D.new()
	m.mesh = PetShape.mesh(boxes)
	m.material_override = _mat
	return m


static func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m
