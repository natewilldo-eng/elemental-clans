class_name RaidView
extends Node3D
## S13-4: the Snuffer out in the valley as you see and hear him (RaidSync.raid): the man and his shades, the tap of his pole on the stones
## from far off, what he says, the flash of a raised light; and right click, which raises the light of the player here.

## The tap of his pole can be heard this far.
const HEARD := 75.0
const STEP := 2.6
const HIS_COLOUR := Color(0.86, 0.36, 0.32)

var sync: RaidSync
var bodies: Callable
## Callable() -> bool: the player here carries a light; and the fight in the hall is on, so nothing of this one is shown.
var has_light: Callable
var busy: Callable

var _man: SnufferBody
var _glow: OmniLight3D
var _shades: ShadowView
var _shade_bodies: Array[Node3D] = []
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _act := ""
var _fast := 0.0
var _step_in := 0.0
var _reels := 0
var _called := false
var _near := false
var _glow_was := 1.0
var _flashes: Dictionary = {}  # peer -> OmniLight3D
var _lights_were: Dictionary = {}


func setup(p_sync: RaidSync) -> void:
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
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_shades = ShadowView.new()  # (only for how they look)
	_shades.setup(null, func() -> Camera3D: return get_viewport().get_camera_3d())
	add_child(_shades)
	_shades.set_process(false)


func _me() -> Variant:
	return (bodies.call() as Dictionary).get(sync.local_peer) if bodies.is_valid() else null


func _process(delta: float) -> void:
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_fade(delta)
	var r := sync.raid
	if r == null or busy.is_valid() and busy.call():
		_put_away()
		_hint.visible = false
		return
	if _man == null:
		_make(r)
	_move(r, delta)
	_watch(r)
	_say_hint(r)


func _make(r: NightRaid) -> void:
	_man = SnufferBody.new()
	add_child(_man)
	_man.position = r.pos
	_glow = OmniLight3D.new()  # (one of his stolen lanterns still burns a little: so he can be seen in the dark)
	_glow.light_color = Color(0.75, 0.62, 0.95)
	_glow.light_energy = 1.7
	_glow.omni_range = 9.0
	_glow.position = Vector3(0.35, 1.2, -0.6)
	_man.add_child(_glow)
	_man.light_lanterns(0.3)
	for i in NightRaid.SHADES:
		var s := _shades.make_body()
		s.visible = false
		add_child(s)
		_shade_bodies.append(s)
	_act = ""
	_reels = 0
	_called = false
	_near = false
	_glow_was = 1.0
	_lights_were = {}


func _put_away() -> void:
	if _man == null:
		return
	_shades._motes(_man.position + Vector3(0, 1.2, 0))
	_man.queue_free()
	_man = null
	for s in _shade_bodies:
		s.queue_free()
	_shade_bodies.clear()


func _move(r: NightRaid, delta: float) -> void:
	var before := _man.position
	if before.distance_to(r.pos) > 5.0:  # (through the mist)
		_shades._motes(before + Vector3(0, 1.2, 0))
		_man.position = r.pos
		_shades._motes(r.pos + Vector3(0, 1.2, 0))
	else:
		_man.position = before.lerp(r.pos, 1.0 - exp(-delta * 11.0))
	var moved := _man.position - before
	moved.y = 0.0
	_fast = lerpf(_fast, minf(moved.length() / maxf(delta, 0.001), 10.0), 1.0 - exp(-delta * 8.0))
	var going := _fast > 0.5
	var look := moved
	if r.act in ["raise", "press"]:
		look = r.lamp - _man.position
	elif r.act in ["swing", "reel"]:
		look = _nearest(_man.position) - _man.position
	if look.is_finite() and Vector2(look.x, look.z).length() > 0.005:
		_man.rotation.y = lerp_angle(_man.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-delta * 9.0))
	_man.show_act("walk" if r.act == "run" else r.act, r.act_t, going and r.act != "reel", r.braced() or r.over == "driven")
	_step_in -= delta * _fast
	if going and _step_in <= 0.0 and r.act in ["walk", "charge", "run"]:
		_step_in = STEP
		var tap := BlockEffects.sound(self, r.pos + Vector3(0, 0.5, 0), HeartView.iron(), -4.0)
		tap.unit_size = 14.0
		tap.max_distance = HEARD
	_shades._time += delta
	for i in _shade_bodies.size():
		var s := _shade_bodies[i]
		var there := r.shades[i] != Snuffer.NO_SHADE
		var to := r.shades[i] + Vector3(0, 1.15, 0)
		if there and not s.visible:
			s.position = to
		elif not there and s.visible:
			_shades._motes(s.global_position)
		s.visible = there
		if there:
			s.position = s.position.lerp(to, 1.0 - exp(-delta * 8.0))
			_shades._animate(s, 1.0, i)


func _nearest(at: Vector3) -> Vector3:
	var best := Vector3.INF
	for b: Variant in (bodies.call() as Dictionary).values():
		if is_instance_valid(b) and (not best.is_finite() or (b as Node3D).global_position.distance_to(at) < best.distance_to(at)):
			best = (b as Node3D).global_position
	return best


## What has just begun, what is heard of it, and what he says to it.
func _watch(r: NightRaid) -> void:
	var me: Variant = _me()
	if not _near and is_instance_valid(me) and (me as Node3D).global_position.distance_to(r.pos) < 16.0 and r.over == "":
		_near = true
		_taunt("raid.he.seen", 3.5)
	if r.act != _act:
		match r.act:
			"swing":
				_sound(BreezeView.gust(), r.pos, 2.0, 1.5)
			"press":
				_sound(HeartView.iron(), r.pos, -5.0, 1.5)
			"reel":
				_sound(HeartView.iron(), r.pos, -2.0, 1.15)
				_taunt(["heart.he.light", "heart.he.light2"][_reels % 2], 2.4)
				_reels += 1
			"charge":
				_sound(HeartView.iron(), r.pos, 0.0, 1.3)
				_taunt(["heart.he.charge", "heart.he.charge2"][_reels % 2], 2.0)
			"run":
				_taunt("raid.he.%s" % r.over if r.over != "" else "raid.he.dawn", 4.5)
		_act = r.act
	var some := r.shades.any(func(s: Vector3) -> bool: return s != Snuffer.NO_SHADE)
	if some and not _called:
		_called = true
		_taunt("heart.he.shades", 3.0)
	if r.glow < _glow_was:  # (a shade has got to the lamp)
		_sound(BreezeView.gust(), r.lamp, 3.0, 0.7)
		_shades._motes(r.lamp + Vector3(0, 0.8, 0))
	_glow_was = r.glow
	for peer: int in r.lights:
		if float(_lights_were.get(peer, 0.0)) - float(r.lights[peer]) > 0.33:
			_flash(peer)
	_lights_were = r.lights.duplicate()


## Only those who are near enough hear what he says.
func _taunt(key: String, seconds: float) -> void:
	var me: Variant = _me()
	if is_instance_valid(me) and (me as Node3D).global_position.distance_to(sync.raid.pos) < 40.0:
		_his.text = Strings.t("heart.he", {"line": Strings.t(key)})
		_his_left = seconds


func _sound(stream: AudioStream, at: Vector3, loud: float, pitch: float) -> void:
	BlockEffects.sound(self, at + Vector3(0, 1.4, 0), stream, loud).pitch_scale = pitch


## Somebody has raised their light.
func _flash(peer: int) -> void:
	var b: Variant = (bodies.call() as Dictionary).get(peer)
	if not is_instance_valid(b):
		return
	if not _flashes.has(peer):
		var l := OmniLight3D.new()
		l.light_color = HeartView.FLAME
		l.omni_range = 14.0
		add_child(l)
		_flashes[peer] = l
	var light: OmniLight3D = _flashes[peer]
	light.light_energy = 9.0
	light.global_position = (b as Node3D).global_position + (b as Node3D).global_basis * Vector3(0.2, 1.7, -0.7)
	_sound(BreezeView.gust(), light.global_position, -6.0, 1.9)


func _fade(delta: float) -> void:
	for peer: int in _flashes.keys():
		var l: OmniLight3D = _flashes[peer]
		l.light_energy = move_toward(l.light_energy, 0.0, delta * 13.0)
		if l.light_energy <= 0.0:
			l.queue_free()
			_flashes.erase(peer)


## Whether a raised light would do something from where the player here stands.
func in_reach() -> bool:
	var me: Variant = _me()
	var r := sync.raid
	if r == null or r.over != "" or not is_instance_valid(me) or busy.is_valid() and busy.call():
		return false
	var at := (me as Node3D).global_position
	return (r.pos - at).length() < Snuffer.FLARE_FAR + 1.5 or r.shades.any(func(s: Vector3) -> bool: return s != Snuffer.NO_SHADE and s.distance_to(at) < Snuffer.FLARE_FAR)


## The shade that a swing of the player here would reach, or -1.
func shade_in_reach() -> int:
	var me := _me() as PlayerController
	var r := sync.raid
	if r == null or me == null or busy.is_valid() and busy.call():
		return -1
	var eye := me.head.global_position
	var forward := -me.head.global_basis.z
	for i in NightRaid.SHADES:
		var to := r.shades[i] + Vector3(0, 1.0, 0) - eye
		if r.shades[i] != Snuffer.NO_SHADE and to.length() < NightRaid.SWUNG and to.normalized().dot(forward) > 0.75:
			return i
	return -1


func _say_hint(r: NightRaid) -> void:
	var shade := shade_in_reach()
	_hint.visible = shade >= 0 or in_reach()
	if shade >= 0:
		_hint.text = Strings.t("raid.hint.shade")
	elif _hint.visible:
		var key := "raid.hint.flare"
		if not has_light.call():
			key = "raid.hint.none"
		elif float(r.lights.get(sync.local_peer, 1.0)) < Snuffer.FLARE_COSTS:
			key = "heart.say.faint"
		elif r.act in ["swing", "charge"]:
			key = "raid.hint.away"
		elif r.braced():
			key = "raid.hint.braced"
		_hint.text = Strings.t(key)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and shade_in_reach() >= 0:
		sync.request_swing(shade_in_reach())
		get_viewport().set_input_as_handled()  # (a swing, not a dig)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and in_reach():
		sync.request_flare()
		get_viewport().set_input_as_handled()  # (and no torch is set down in the middle of it)
