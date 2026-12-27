class_name ShipView
extends Node3D
## S14-2: the Mist Captain's night as you see and hear it (ShipSync.fight): the ship, the hands of mist, the balls of fog, what he says, the
## great beam turning; and the mouse: right click held in the lamp room turns the beam to where you look, left click swats.

const HIS_COLOUR := Color(0.62, 0.86, 0.95)
const HEARD := 220.0
const STEERS := 0.07

var sync: ShipSync
var bodies: Callable
## Callable(): the player's arm swings.
var swing: Callable

var _body: ShipBody
var _hands: Array[Node3D] = []
var _balls: Array[Node3D] = []
var _light: LighthouseLight
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _act := ""
var _hands_were: Array[int] = []
var _balls_were: Array[Vector3] = []
var _hull_was := 1.0
var _flame_was := 1.0
var _said := 0
var _steering := false
var _steer_in := 0.0
var _hiss_in := 0.0
var _time := 0.0
var _blow := 0.0  # the pitch at which the horn is to sound as soon as it is made, or 0
var _job := -1  # (the horn takes a while to make: on a worker thread)
static var _horn: AudioStreamWAV


func setup(p_sync: ShipSync) -> void:
	sync = p_sync
	_layer.layer = 4
	add_child(_layer)
	for l: Label in [_his, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_layer.add_child(l)
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 216  # (under the card with the news)
	_his.add_theme_color_override("font_color", HIS_COLOUR)
	_his.visible = false
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.visible = false


func _me() -> PlayerController:
	return (bodies.call() as Dictionary).get(sync.local_peer) as PlayerController if bodies.is_valid() else null


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	var f := sync.fight
	if f == null:
		_put_away()
		return
	if _body == null:
		_make(f)
	_move(f, delta)
	_turn_lamp(f, delta)
	_watch(f, delta)
	_steer(f, delta)
	_say_hint(f)


func _make(f: MistShip) -> void:
	_body = ShipBody.new()
	add_child(_body)
	_body.position = f.ship()
	for i in MistShip.HANDS:
		var h := ShipBody.hand()
		h.visible = false
		add_child(h)
		_hands.append(h)
	for i in MistShip.SHOTS:
		var b := ShipBody.ball()
		b.visible = false
		add_child(b)
		_balls.append(b)
	_act = ""
	_hands_were = f.hands_at.duplicate()
	_balls_were = f.balls.duplicate()
	_hull_was = f.hull
	_flame_was = f.flame
	if _horn == null and _job < 0:
		_job = WorkerThreadPool.add_task(func() -> void: ShipView.horn(), false, "ship's horn")


func _put_away() -> void:
	_hint.visible = false
	_steering = false
	if _light != null and is_instance_valid(_light):
		_light.held = Vector3.ZERO
		_light.power = 1.0
	_light = null
	if _body == null:
		return
	_body.queue_free()
	_body = null
	for n: Node3D in _hands + _balls:
		n.queue_free()
	_hands.clear()
	_balls.clear()


func _wait() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _exit_tree() -> void:
	_wait()


func _move(f: MistShip, delta: float) -> void:
	var to := f.ship()
	var before := _body.position
	_body.position = to if before.distance_to(to) > 14.0 else before.lerp(to, 1.0 - exp(-delta * 8.0))
	# Broadside to the lamp, the bow the way it sails; away: its stern to it.
	var out := Vector3(sin(f.angle), 0, cos(f.angle))
	var moved := _body.position - before
	var along := Vector3(out.z, 0, -out.x)
	if moved.length() > 0.001 and moved.length() < 5.0:
		_body.set_meta("way", lerpf(float(_body.get_meta("way", 1.0)), signf(moved.dot(along)), 1.0 - exp(-delta * 2.5)))
	var way: float = _body.get_meta("way", 1.0)
	var face := (along * way - out * (1.0 - absf(way) + 0.12)).normalized() if f.act != "away" else out
	_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-delta * 3.0))
	_body.show_act(f.act, f.act_t, f.hull, f.lit, delta)
	_body.captain.rotation.y = lerp_angle(_body.captain.rotation.y, atan2(out.x, out.z) - _body.rotation.y, 1.0 - exp(-delta * 4.0))  # (he looks at the lamp)
	for i in _hands.size():
		var there := f.hands_at[i] != MistShip.NONE
		var h := _hands[i]
		if there and not h.visible:
			h.position = f.hands[i]
		h.visible = there
		if there:
			h.position = h.position.lerp(f.hands[i], 1.0 - exp(-delta * 11.0))
			var way_in := f.lamp - h.position
			h.rotation = Vector3(-0.5 if f.hands_at[i] >= MistShip.IN else 0.0, atan2(-way_in.x, -way_in.z), sin(_time * 5.0 + i) * 0.2)
			h.scale = Vector3.ONE * (1.0 + 0.1 * sin(_time * 6.0 + i * 2.0))
	for i in _balls.size():
		var flies := f.balls[i] != MistShip.NOWHERE
		if flies and not _balls[i].visible:
			_balls[i].position = f.balls[i]
		_balls[i].visible = flies
		if flies:
			_balls[i].position = _balls[i].position.lerp(f.balls[i], 1.0 - exp(-delta * 14.0))
			_balls[i].rotation.z = _time * 4.0


func _turn_lamp(f: MistShip, delta: float) -> void:
	_light = sync.structures.light_of(f.key)
	if _light == null:
		return
	if f.over != "":
		_light.held = Vector3.ZERO
		_light.power = 1.0
		return
	_light.held = f.beam if _light.held == Vector3.ZERO else _light.held.slerp(f.beam, 1.0 - exp(-delta * 16.0)).normalized()
	_light.power = f.power() * (0.45 + 0.55 * f.flame) * (0.85 + 0.15 * sin(_time * 23.0) if f.hands_at.has(MistShip.ON) else 1.0)


## What has just begun, what is heard of it, and what he says to it.
func _watch(f: MistShip, delta: float) -> void:
	for i in MistShip.HANDS:
		if f.hands_at[i] == _hands_were[i]:
			continue
		if f.hands_at[i] == MistShip.NONE and _hands_were[i] >= MistShip.CLIMB and f.over == "":
			_burst(_hands[i].position)
		elif f.hands_at[i] == MistShip.IN:
			_sound(BreezeView.gust(), f.hands[i], -2.0, 0.8)
	_hands_were = f.hands_at.duplicate()
	for i in MistShip.SHOTS:
		if (f.balls[i] == MistShip.NOWHERE) == (_balls_were[i] == MistShip.NOWHERE):
			continue
		if f.balls[i] != MistShip.NOWHERE:
			_sound(BreezeView.gust(), f.balls[i], 6.0, 0.55)
		elif f.over == "":
			_burst(_balls[i].position)
	_balls_were = f.balls.duplicate()
	if f.lit:
		_hiss_in -= delta
		if _hiss_in <= 0.0:
			_hiss_in = 0.55
			_sound(BreezeView.gust(), _body.position, 7.0, 2.1)
	if _flame_was > 0.5 and f.flame <= 0.5 and f.over == "":
		_taunt("ship.he.low", 3.0)
	_flame_was = f.flame
	if _blow > 0.0 and _horn != null:
		_sound(_horn, f.ship(), 10.0, _blow)
		_blow = 0.0
	if f.act == _act:
		return
	var first := _act == ""
	_act = f.act
	match f.act:
		"sail":
			_blow = 1.0
			if first:
				_taunt("ship.he.seen", 4.5)
			else:
				_said += 1
				_taunt(["ship.he.back", "ship.he.back2"][_said % 2], 3.0)
		"hide":
			_taunt(["ship.he.hide", "ship.he.hide2"][_said % 2], 2.6)
		"wreck", "away":
			_taunt("ship.he.%s" % f.over, 6.0)
			_blow = 0.8 if f.act == "wreck" else 1.0


## A hand or a ball of fog that comes apart.
func _burst(at: Vector3) -> void:
	var p := ShipBody._burning(MistBanks._soft())
	p.amount = 14
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 0.95
	p.emission_box_extents = Vector3.ONE * 0.3
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.7
	p.position = at
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	_sound(BreezeView.gust(), at, 2.0, 1.6)


func _sound(stream: AudioStream, at: Vector3, loud: float, pitch: float) -> void:
	var s := BlockEffects.sound(self, at, stream, loud)
	s.pitch_scale = pitch
	s.unit_size = 14.0
	s.max_distance = HEARD


## His ship's horn, made in code: two low notes a little out of tune, that swell and die away.
static func horn() -> AudioStreamWAV:
	if _horn == null:
		var raw := PackedFloat32Array()
		var rate := PlaceSounds.MIX_RATE
		raw.resize(int(3.0 * rate))
		for i in raw.size():
			var at := float(i) / rate
			var swell := minf(at * 2.2, 1.0) * clampf((3.0 - at) * 0.9, 0.0, 1.0)
			var v := 0.0
			for k in range(1, 6):
				v += (sin(TAU * 73.0 * k * at) + 0.8 * sin(TAU * 87.4 * k * at)) / (k * 1.35)
			raw[i] = v * 0.24 * swell * (0.92 + 0.08 * sin(at * 31.0))
		var made := PlaceSounds._loop(raw, raw.size(), 0)
		made.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_horn = made
	return _horn


func _taunt(key: String, seconds: float) -> void:
	var me := _me()
	if me != null and me.global_position.distance_to(sync.fight.lamp) < 90.0:
		_his.text = Strings.t("thief.he", {"line": Strings.t(key)})
		_his_left = seconds


# --- The mouse ------------------------------------------------------------------------------------

## Whether the player here is up in the lamp room while he is about.
func is_up() -> bool:
	var me := _me()
	return me != null and sync.fight != null and sync.fight.over == "" and sync.fight.is_up(me.global_position)


## While the button is down, the beam goes to where they look: to what they see there, not only the same way, for the lamp is not in their eye.
func _steer(f: MistShip, delta: float) -> void:
	if _steering and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not is_up()):
		_steering = false
	_steer_in -= delta
	if _steering and _steer_in <= 0.0:
		_steer_in = STEERS
		sync.request_steer(aim(f))


func aim(f: MistShip) -> Vector3:
	var me := _me()
	return (me.head.global_position - me.head.global_basis.z * f.dist - f.lamp).normalized()


func reached() -> int:
	var me := _me()
	return -1 if me == null or sync.fight == null or sync.fight.over != "" else sync.fight.aimed_at(me.global_position, -me.head.global_basis.z)


func _say_hint(f: MistShip) -> void:
	var key := ""
	if f.over == "":
		if reached() >= 0:
			key = "ship.hint.swat"
		elif is_up() and f.keeper == 0:
			key = "ship.hint.steer"
		elif is_up() and f.keeper != sync.local_peer and f.hands_at.any(func(h: int) -> bool: return h >= MistShip.CLIMB):
			key = "ship.hint.guard"
	_hint.visible = key != ""
	if key != "":
		_hint.text = Strings.t(key)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	if not is_up() and reached() < 0:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if not is_up():
			return
		_steering = true
		_steer_in = 0.0
	else:
		var i := reached()
		if i >= 0:
			sync.request_swat(i)
		if swing.is_valid():
			swing.call()
	get_viewport().set_input_as_handled()  # (nobody digs up the lamp room, or builds in it, in the heat of it)
