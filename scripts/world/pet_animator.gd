class_name PetAnimator
extends Node3D
## S5-7: how a creature moves on screen: legs in step with its speed, a tail that sways segment by
## segment, twitching ears, a head that turns to look at you, eyes that blink and close, breathing, a
## little hop when happy and shaking off water after a swim. Only looks: PetBrain decides what it does and
## PetBody carries it out. Each peer works this out for itself from the pose and speed, so nothing about it
## is sent. Built from PetShape's parts.

## How far (blocks) it notices someone, and how far it turns its head for them (radians).
const NOTICE := 7.0
const HEAD_YAW := 1.1
const HEAD_PITCH := 0.6
## How long a happy hop and shaking dry last (seconds).
const HAPPY_SECONDS := 0.9
const SHAKE_SECONDS := 0.8
## How quickly it settles from one stance into another (share per second).
const SETTLE := 5.0
const BLINK_SECONDS := 0.14
## Its parts are not drawn beyond this many blocks.
const DRAW_DISTANCE := 56.0
const REST_TAIL := {"long": -0.55, "bushy": -0.6, "short": -0.7, "puff": 0.0, "rudder": 0.12, "fan": -0.1, "fin": 0.16, "fluke": 0.0}
## S5-8: how far off the ground it flies (blocks, before its size), and how quickly its wings beat.
const FLY_HEIGHT := {"fly": 0.8, "hover": 0.55}
const BEAT := {"fly": 13.0, "hover": 21.0}

var species: PetSpecies
var body: MeshInstance3D
var head: Node3D
var eyes: MeshInstance3D
var ears: Array[MeshInstance3D] = []
var legs: Array[MeshInstance3D] = []   # front left, front right, back left, back right: turn at the hip
var shins: Array[MeshInstance3D] = []  # turn at the knee
var tail: Array[MeshInstance3D] = []   # each hangs from the one before
var wings: Array[MeshInstance3D] = []  # left, right (, hind left, hind right)
var _fly := 0.0        # 0 on the ground, 1 in the air: eases in and out
## S6-5: it lacks something: head low and tail still. And what it wears, and the mud on its coat (made when needed).
var low := false
var _low := 0.0
var _worn: Array[MeshInstance3D] = [null, null]
var _worn_ids := ["", ""]
var _mud: MeshInstance3D
## Its own fur material, used while it glows (else it shares one with every creature).
var glow: StandardMaterial3D

static var _fur: WeakRef
var _shared_fur: StandardMaterial3D
var _look: PetShape.Look
var _b: Dictionary
var _shadow: SoftShadow
var _parts: Array[MeshInstance3D] = []
var _leg_rest: Array[Vector3] = []
var _glowing := false
var _time := 0.0
var _step := 0.0       # how far through its stride (radians)
var _stride := 0.0     # 0 standing, 1 in full stride: eases in and out
var _stance := {"sit": 0.0, "lie": 0.0, "curl": 0.0}
var _started := false
var _gaze := Vector2.ZERO  # yaw, pitch of the head
var _next_blink := 2.0
var _happy_left := 0.0
var _shake_left := 0.0
var _was_wet := false


## What a creature does with its body in `pose` at `speed`: {move: "still", "walk", "run", "hop", "waddle",
## "fly", "hover" or "paddle"; stance: "stand", "sit", "lie" or "curl"; eyes: "open", "drowsy" or "shut"; looks: whether
## it looks about; breath: how deep}.
static func choose(pose: String, speed: float, kind: PetSpecies, wet: bool) -> Dictionary:
	var out := {"move": "still", "stance": "stand", "eyes": "open", "looks": true, "breath": 0.012}
	match pose:
		"sit":
			out.stance = "sit"
		"lie":
			out.stance = "lie"
			out.eyes = "drowsy"
			out.breath = 0.03
		"curl":
			out.stance = "curl"
			out.eyes = "shut"
			out.looks = false
			out.breath = 0.045
		_:
			if kind.gait == "flutter":
				out.move = "hover"  # always on the wing, but to rest
			elif wet:
				out.move = "paddle"
			elif kind.gait == "fly" and pose == "walk" and speed > 0.3:
				out.move = "fly" if speed > kind.walk_speed * 0.75 else "waddle"
			elif pose == "walk" and speed > 0.3:
				if kind.gait == "hop" or kind.gait == "waddle":
					out.move = kind.gait
				else:
					out.move = "run" if speed > (kind.walk_speed + kind.run_speed) / 2.0 else "walk"
	return out


## Where a head turns to see something at `at` (from the head, in the body's own directions, forward is
## -z): (yaw, pitch) in radians, or null if it is too far off or behind it.
static func gaze_for(at: Vector3) -> Variant:
	if at.length() > NOTICE or at.length() < 0.2:
		return null
	var yaw := atan2(-at.x, -at.z)
	if absf(yaw) > 2.1:
		return null
	return Vector2(clampf(yaw, -HEAD_YAW, HEAD_YAW), clampf(atan2(at.y, Vector2(at.x, at.z).length()), -HEAD_PITCH, HEAD_PITCH))


func setup(p_species: PetSpecies, coat: int) -> void:
	species = p_species
	_look = PetShape.look(species, coat)
	_b = PetShape.build_of(species)
	scale = Vector3.ONE * species.size
	_time = randf() * 20.0  # so a herd does not move as one
	_next_blink = _time + randf_range(0.5, 4.0)
	_shared_fur = _fur.get_ref() if _fur != null else null
	if _shared_fur == null:
		_shared_fur = _material()
		_fur = weakref(_shared_fur)
	glow = _material()
	glow.emission_enabled = true
	glow.emission_energy_multiplier = 0.0
	body = _part(_look.body, self, Vector3(0, _b.body_y, 0.02))
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shadow = SoftShadow.under(float(_b.hip_x) * 2.0 + 0.34, (_b.body as Vector3).z * 1.15 + 0.12)
	add_child(_shadow)
	head = Node3D.new()
	head.position = _b.head_at
	add_child(head)
	_part(_look.head, head, Vector3.ZERO)
	var h: Vector3 = _b.head
	eyes = _part(_look.eyes, head, Vector3(0, h.y * 0.15, -h.z / 2.0 + 0.003))
	_parts.erase(eyes)  # (eyes never glow)
	for i in 2:
		ears.append(_part(_look.ears[i], head, _look.ear_at[i]))
	var leg: float = _b.leg
	var hip_z: Vector2 = _b.hip_z
	for i in 4:
		var rest := Vector3(_b.hip_x * (-1.0 if i % 2 == 0 else 1.0), leg, hip_z.x if i < 2 else hip_z.y)
		_leg_rest.append(rest)
		var thigh := _part(_look.thighs[0 if i < 2 else 1], self, rest)
		legs.append(thigh)
		shins.append(_part(_look.shins[0 if i < 2 else 1], thigh, Vector3(0, -leg / 2.0, 0)))
	var from: Node3D = self
	for m in _look.tail:
		var seg := _part(m, from, _b.tail_at if from == self else Vector3(0, 0, PetShape.tail_length(species)))
		tail.append(seg)
		from = seg
	for i in _look.wings.size():
		var at: Vector3 = _b.get("wing_at", Vector3(0.08, 0.32, -0.06))
		wings.append(_part(_look.wings[i], self, Vector3(at.x * (-1.0 if i % 2 == 0 else 1.0), at.y, at.z + (0.07 if i > 1 else 0.0))))
	if species.wings == "feather":
		for i in 2:
			legs[i].visible = false  # a bird stands on two
	if species.build == "whale":
		for l in legs:
			l.visible = false


static func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	return m


func _part(m: Mesh, parent: Node3D, at: Vector3) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.mesh = m
	p.material_override = _shared_fur
	p.visibility_range_end = DRAW_DISTANCE
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # only the body casts one
	p.position = at
	parent.add_child(p)
	_parts.append(p)
	return p


## Puts on `neck` and `head` (item ids from data/pet_care.json, "" for nothing).
func wear(neck: String, on_head: String) -> void:
	var ids := [neck, on_head]
	for i in 2:
		if ids[i] == _worn_ids[i]:
			continue
		_worn_ids[i] = ids[i]
		if _worn[i] != null:
			_parts.erase(_worn[i])
			_worn[i].queue_free()
			_worn[i] = null
		if PetCare.wear_slot(ids[i]) != PetCare.SLOTS[i]:
			continue
		var s: Vector3 = _b.body
		var h: Vector3 = _b.head
		var unit := Vector3(s.x * 0.64, s.x * 0.56, s.z * 0.36) if i == 0 else Vector3(h.x, h.x, maxf(h.z, h.x * 0.85))
		var boxes: Array = []
		for b: Array in PetCare.data().wear[ids[i]].boxes:
			boxes.append(SoftShape.shape(Vector3(b[0], b[1], b[2]) * unit, Vector3(b[3], b[4], b[5]) * unit, Color(b[6], b[7], b[8]), Vector3.ZERO, SoftShape.DISC if b[0] == b[2] else SoftShape.BALL))
		var part := _part(SoftShape.mesh(boxes), body if i == 0 else head, Vector3(0, s.y * 0.46, -s.z * 0.45) if i == 0 else Vector3(0, h.y / 2.0, 0.0))
		if i == 0:
			part.rotation.x = -0.35  # (as the neck leans)
		if _glowing:
			part.material_override = glow
		_worn[i] = part


## Dabs of mud on its coat, or none.
func set_muddy(on: bool) -> void:
	if on and _mud == null:
		var s: Vector3 = _b.body
		var mud := Color(0.36, 0.25, 0.16)
		var boxes: Array = []
		for at: Vector3 in [Vector3(0.52, -0.1, 0.25), Vector3(0.52, 0.2, -0.2), Vector3(-0.52, 0.05, 0.05), Vector3(-0.52, -0.25, -0.3), Vector3(0.15, 0.52, 0.2), Vector3(-0.2, 0.5, -0.1), Vector3(-0.1, 0.05, 0.52)]:
			var flat := Vector3(0.05, s.y * 0.3, s.z * 0.2) if absf(at.x) > 0.5 else (Vector3(s.x * 0.3, 0.05, s.z * 0.16) if at.y > 0.4 else Vector3(s.x * 0.35, s.y * 0.3, 0.05))
			boxes.append(SoftShape.shape(flat, at * s, mud.lightened(0.1 if at.z > 0.0 else 0.0)))
		_mud = _part(SoftShape.mesh(boxes), body, Vector3.ZERO)
		if _glowing:
			_mud.material_override = glow
	if _mud != null:
		_mud.visible = on


## It is pleased (a treat, a new friend): two little hops and a quick wag. Not if it is resting.
func be_happy() -> void:
	_happy_left = HAPPY_SECONDS


## True while it hops for joy or shakes itself dry.
func is_happy() -> bool:
	return _happy_left > 0.0


func is_shaking() -> bool:
	return _shake_left > 0.0


## Glows in `color` at `strength` (0: not at all).
func set_glow(color: Color, strength: float) -> void:
	glow.emission = color
	glow.emission_energy_multiplier = strength
	if (strength > 0.0) != _glowing:
		_glowing = strength > 0.0
		for p in _parts:
			p.material_override = glow if _glowing else _shared_fur


## Moves everything on by `delta` seconds. `watched`: where someone it can look at is (from this node, in
## the body's own directions), or null.
func animate(delta: float, pose: String, speed: float, wet: bool, watched: Variant) -> void:
	var does := choose(pose, speed, species, wet)
	var move: String = does.move
	_time += delta
	if _was_wet and not wet and does.stance == "stand":
		_shake_left = SHAKE_SECONDS
	_was_wet = wet
	_low = move_toward(_low, 1.0 if low and _happy_left <= 0.0 else 0.0, delta)
	var settle := clampf(SETTLE * delta, 0.0, 1.0) if _started else 1.0
	_started = true
	for s: String in _stance:
		_stance[s] = move_toward(_stance[s], 1.0 if does.stance == s else 0.0, settle)
	var flies := move == "fly" or move == "hover"
	_stride = move_toward(_stride, 0.0 if move == "still" or flies else 1.0, settle * 1.6)
	_fly = move_toward(_fly, 1.0 if flies else 0.0, settle * 0.7)
	var leg: float = _b.leg
	# Quicker steps the faster it goes; short legs step quicker than long ones.
	_step = fposmod(_step + delta * TAU * (2.0 if move == "paddle" else (0.9 + 0.34 * speed) * sqrt(0.17 / leg)), TAU * 2.0)
	var sit: float = smoothstep(0.0, 1.0, _stance.sit)
	var curl: float = smoothstep(0.0, 1.0, _stance.curl)
	var down: float = maxf(smoothstep(0.0, 1.0, _stance.lie), curl)
	var reach := (0.35 if move == "paddle" else clampf(0.25 + speed * 0.09, 0.0, 0.8)) * _stride

	# The whole body: bounding, rolling, hopping for joy, shaking dry.
	var bound := sin(PI * _step / TAU) if _step < TAU else sin(PI * (_step - TAU) / TAU)
	var rise := cos(PI * _step / TAU) if _step < TAU else cos(PI * (_step - TAU) / TAU)  # 1 taking off, -1 landing
	var up := 0.0
	var pitch := 0.0
	var roll := 0.0
	match move:
		"hop":
			up = bound * 0.18 * _stride
			pitch = rise * 0.25 * _stride
		"run":
			up = absf(sin(_step)) * 0.05 * _stride
			pitch = sin(_step) * 0.1 * _stride
		"waddle":
			roll = sin(_step) * 0.12 * _stride
	if _fly > 0.0:
		var high: float = FLY_HEIGHT["hover" if species.gait == "flutter" else "fly"]
		up += smoothstep(0.0, 1.0, _fly) * (high + sin(_time * 2.1) * 0.07)
		pitch -= _fly * clampf(speed * 0.03, 0.0, 0.2)
	if _happy_left > 0.0:
		_happy_left = maxf(_happy_left - delta, 0.0)
		if down < 0.1:
			up += absf(sin(PI * 2.0 * _happy_left / HAPPY_SECONDS)) * 0.14
	var shake := 0.0
	if _shake_left > 0.0:
		_shake_left = maxf(_shake_left - delta, 0.0)
		shake = sin(_shake_left * 48.0) * sin(PI * _shake_left / SHAKE_SECONDS)
		roll += shake * 0.22
	# (Leaning turns it about its feet: lifted a little so no paw goes into the ground.)
	position.y = (up + absf(pitch) * 0.2 - (leg - 0.03) * down) * species.size
	rotation = Vector3(pitch, 0.0, roll)

	body.rotation = Vector3(0.55 * sit, 0.0, shake * 0.15)
	var breath: float = sin(_time * (1.5 if does.stance == "curl" else 2.4)) * float(does.breath)
	body.scale = Vector3(1.0 + breath * 0.6, 1.0 + breath, 1.0)

	_move_legs(move, reach, sit, down, rise, bound, leg)
	_move_tail(move, sit, curl)
	_move_wings()
	_move_head(does, sit, curl, down, breath, shake, watched, delta)


func _move_legs(move: String, reach: float, sit: float, down: float, rise: float, bound: float, leg: float) -> void:
	for i in 4:
		var front := i < 2
		var swing := 0.0
		var bend := 0.0
		if move == "hop":
			# Pushing off behind, tucked in the air, landing with everything reaching forward.
			swing = (-rise * (0.45 if front else 0.95) + (0.15 if front else 0.0)) * _stride
			bend = -bound * 0.9 * _stride
		elif reach > 0.0:
			# Walking, diagonal pairs swing together; running, the front pair and then the back pair.
			var phase := 0.0 if i % 3 == 0 else PI
			if move == "run":
				phase = (0.0 if front else PI) + (0.5 if i % 2 == 1 else 0.0)
			swing = sin(_step + phase) * reach
			bend = -maxf(cos(_step + phase), 0.0) * reach * 1.3  # the paw lifts as it swings forward
		var at := _leg_rest[i]
		var turn := swing
		var tall := 1.0
		if sit > 0.0:
			if front:  # straight and planted, reaching up to the raised chest
				at = at.lerp(_leg_rest[i] + Vector3(0, leg * 0.76, -0.03), sit)
				tall = lerpf(1.0, 1.75, sit)
			else:      # folded forward under the haunches, flat on the ground
				at = at.lerp(Vector3(_leg_rest[i].x * 1.4, leg * 0.3, _leg_rest[i].z * 0.6), sit)
				turn = lerpf(turn, 1.45, sit)
		turn += _fly * 1.0  # trailing behind in the air
		if down > 0.0 and species.build == "newt":  # its legs stay out beside it
			at = at.lerp(Vector3(_leg_rest[i].x * 1.15, leg, _leg_rest[i].z), down)
			turn = lerpf(turn, 0.0, down)
			bend = lerpf(bend, 0.0, down)
		elif down > 0.0:  # tucked under, only the paws showing
			at = at.lerp(Vector3(_leg_rest[i].x * 1.1, leg + 0.0, _leg_rest[i].z), down)
			turn = lerpf(turn, 1.5 if front else 1.35, down)
			bend = lerpf(bend, 0.0, down)
		legs[i].position = at
		legs[i].rotation.x = turn
		legs[i].scale = Vector3(1, tall, 1)
		shins[i].rotation.x = bend


## Beating in the air; at rest a bird's are folded along its sides and a moth's lie back, half open.
func _move_wings() -> void:
	var beat := sin(_time * float(BEAT["hover" if species.gait == "flutter" else "fly"]))
	var fold := 1.0 - smoothstep(0.0, 1.0, _fly)
	for i in wings.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		if species.wings == "flipper":  # slow strokes; along its sides at rest
			wings[i].rotation = Vector3(0.0, -side * (0.25 + fold * 0.6), side * (-0.25 + sin(_time * 2.6) * 0.38 * (1.0 - fold)))
		elif species.wings == "moth":
			var lift := lerpf(0.35 + sin(_time * 1.3) * 0.12, 0.25 + beat * 0.85, 1.0 - fold)
			wings[i].rotation = Vector3(0.0, -side * fold * 0.55, side * lift)
		else:
			wings[i].rotation = Vector3(fold * 1.35, -side * fold * 1.4, side * (0.1 + beat * 0.65) * (1.0 - fold))


func _move_tail(move: String, sit: float, curl: float) -> void:
	if species.tail == "fluke":  # up and down, as a whale swims
		for i in tail.size():
			tail[i].rotation = Vector3(sin(_time * (7.0 if _happy_left > 0.0 else 2.6) - i * 0.9) * 0.3 * (1.0 - 0.8 * curl) + 0.15 * _low, 0.5 * curl, 0.0)
		return
	var rest: float = REST_TAIL.get(species.tail, -0.55)
	var playful := species.temperament == "playful"
	var happy := _happy_left > 0.0
	var quick := 11.0 if happy else (6.0 if playful else 1.7)
	var wide := 0.5 if happy else (0.4 if playful else 0.22)
	if move != "still":
		quick = 6.0
		wide = 0.14
	wide *= 1.0 - 0.85 * curl
	wide *= 1.0 - 0.8 * _low
	rest = lerpf(rest, 0.5, _low)  # (hanging)
	var wrap := maxf(sit, curl)
	var at: Vector3 = _b.tail_at - Vector3(0, 0.02, 0.035)  # (set into the rump)
	at = at.lerp(Vector3(0.05, 0.05, at.z * 0.85), wrap)
	tail[0].position = at
	for i in tail.size():
		var sway := sin(_time * quick - i * 0.8) * wide * (0.6 + i * 0.35)
		# Standing: up behind and curling at the tip. Sitting: along the ground, round beside it.
		var lift := rest if i == 0 else (-0.32 if species.tail == "long" else 0.18)
		if move == "run":
			lift *= 0.35  # streaming out behind
		var round_it := (0.75 if i == 0 else 0.95) if tail.size() > 1 else 0.3
		tail[i].rotation = Vector3(lift * (1.0 - wrap), sway + round_it * wrap, 0.0)


func _move_head(does: Dictionary, sit: float, curl: float, down: float, breath: float, shake: float, watched: Variant, delta: float) -> void:
	var at: Vector3 = _b.head_at
	at += Vector3(0, 0.14, 0.07) * sit + Vector3(0, -0.06, 0) * down + Vector3(0.06, -0.05, 0.0) * curl
	at.y += breath * 0.3 + sin(_step * 2.0) * 0.008 * _stride
	at += Vector3(0, -0.05, -0.02) * _low * (1.0 - down)
	head.position = at
	# It looks at whoever is near, most of the time, and about it otherwise.
	var want := Vector2(sin(_time * 0.6) * 0.35, sin(_time * 0.37) * 0.08) if does.looks and _stride < 0.5 else Vector2.ZERO
	if does.looks and watched is Vector3 and sin(_time * 0.31) > -0.7:
		var seen: Variant = gaze_for((watched as Vector3) / species.size - at)
		if seen is Vector2:
			want = (seen as Vector2) * (0.5 if _stride > 0.5 else 1.0)
	want = want.lerp(Vector2(0.5, -0.15), curl)
	_gaze = _gaze.lerp(want, clampf(5.0 * delta, 0.0, 1.0))
	head.rotation = Vector3(_gaze.y - 0.32 * _low * (1.0 - down), _gaze.x, shake * 0.35)
	for i in ears.size():
		# A flick now and then, each ear in its own time; swept back at a run, flapping when it shakes.
		var twitch := maxf(sin(_time * 1.9 + i * 2.2) - 0.86, 0.0) * 7.0 * sin(_time * 26.0) * 0.3
		ears[i].rotation = Vector3((0.45 if does.move == "run" else 0.0) + (0.25 if species.ears == "long" else 0.0) + twitch,
			0.0, shake * 0.6)
	# Eyes: open, blinking every few seconds; half shut resting; shut asleep.
	var open: float = {"open": 1.0, "drowsy": 0.35, "shut": 0.0}[does.eyes]
	if _time > _next_blink:
		open = 0.0
		if _time > _next_blink + BLINK_SECONDS:
			_next_blink = _time + randf_range(2.0, 6.0)
	eyes.scale.y = maxf(open, 0.14)
