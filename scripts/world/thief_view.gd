class_name ThiefView
extends Node3D
## S14-1: the bells of the villages on the walls of their homes, and the night of the Bell Thief as you see and hear it (ThiefSync.chase): the
## man on the roofs, his magpies, the bells that fall, what he says; and left click, which lays hold of him or drives a magpie off.

const HIS_COLOUR := Color(0.98, 0.72, 0.36)
## Bells are drawn this near the camera.
const DRAWN := 110.0
## The four bells of a village make a chord.
const NOTES: Array[float] = [1.0, 1.25, 1.5, 2.0]
const HEARD := 60.0
## A click this near him is meant for him, even if it misses.
const MEANT := 5.5

var sync: ThiefSync
var bodies: Callable
var block_at: Callable
## Callable(): the player's arm swings.
var swing: Callable

var _towns: Dictionary = {}  # village id -> {layout, bells: [{root, bell, rung}], checked}
var _loose: Array[Node3D] = []
var _man: ThiefBody
var _glow: OmniLight3D
var _birds: Array[Dictionary] = []
var _puffs: ShadowView
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _act := ""
var _bells_were: Array[int] = []
var _catches := 0
var _nerve_was := 0
var _look_in := 0.0
var _time := 0.0
var _said := 0
var _job := -1  # (the bells' sound takes a while to make: on a worker thread, as soon as a village is near)
static var _bell_sound: AudioStreamWAV


func setup(p_sync: ThiefSync) -> void:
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
	_hint.visible = false
	_puffs = ShadowView.new()  # (only for its puffs of dark)
	_puffs.setup(null, func() -> Camera3D: return get_viewport().get_camera_3d())
	add_child(_puffs)
	_puffs.set_process(false)


func _me() -> PlayerController:
	return (bodies.call() as Dictionary).get(sync.local_peer) as PlayerController if bodies.is_valid() else null


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 1.0
		_look_round()
	_swing_bells(delta)
	var c := sync.chase
	if c == null:
		_put_away()
		_hint.visible = false
		return
	if _man == null:
		_make(c)
	_move(c, delta)
	_watch(c)
	_say_hint(c)


# --- The bells ------------------------------------------------------------------------------------

## Once a second: bells for the villages near the camera; and where their walls are now.
func _look_round() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not sync.awake.is_valid():
		return
	var all: Dictionary = sync.awake.call()
	for id: String in _towns.keys():
		if not all.has(id) or Vector3(all[id].origin).distance_to(cam.global_position) > DRAWN * 1.2:
			for b: Dictionary in _towns[id].bells:
				(b.root as Node3D).queue_free()
			_towns.erase(id)
	for id: String in all:
		var origin: Vector3i = all[id].origin
		if Vector3(origin).distance_to(cam.global_position) > DRAWN:
			continue
		if not _towns.has(id):
			var bells: Array = []
			for i in BellChase.BELLS:
				var root := Node3D.new()
				var bell := ThiefBody.bell()
				root.add_child(ThiefBody.bracket())
				root.add_child(bell)
				add_child(root)
				bells.append({"root": root, "bell": bell, "rung": 99.0})
			if _bell_sound == null and _job < 0:
				_job = WorkerThreadPool.add_task(func() -> void: ThiefView.bell_sound(), false, "village bells")
			_towns[id] = {"bells": bells, "checked": -99.0}
		var town: Dictionary = _towns[id]
		if _time - float(town.checked) > 12.0 and sync.chase == null:  # (walls come and go)
			town.checked = _time
			var hooks: Array = ThiefSync.layout_of(block_at, all[id]).hooks
			for i in BellChase.BELLS:
				var root: Node3D = town.bells[i].root
				root.position = (hooks[i][0] as Vector3) + (hooks[i][1] as Vector3) * 0.38
				root.rotation.y = atan2(-(hooks[i][1] as Vector3).x, -(hooks[i][1] as Vector3).z)


## Rings bell `i` of village `id`: it swings, and is heard.
func ring(id: String, i: int, loud := 0.0) -> void:
	if not _towns.has(id):
		return
	var b: Dictionary = _towns[id].bells[i]
	b.rung = 0.0
	chime((b.root as Node3D).global_position, NOTES[i], loud)


func _wait() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _exit_tree() -> void:
	_wait()


func chime(at: Vector3, pitch: float, loud: float) -> void:
	_wait()
	var s := BlockEffects.sound(self, at, bell_sound(), loud)
	s.pitch_scale = pitch
	s.unit_size = 12.0
	s.max_distance = HEARD


func _swing_bells(delta: float) -> void:
	for id: String in _towns:
		var mine := sync.chase != null and sync.chase.id == id and sync.chase.over in ["", "gone"]
		for i in BellChase.BELLS:
			var b: Dictionary = _towns[id].bells[i]
			b.rung = float(b.rung) + delta
			var bell: Node3D = b.bell
			bell.visible = not mine or sync.chase.bells[i] == BellChase.HUNG
			var pull := 0.0
			if mine and sync.chase.target == i and sync.chase.act == "take":
				pull = sin(_time * 34.0) * 0.16
			bell.rotation.x = sin(float(b.rung) * 9.0) * 0.55 * exp(-float(b.rung) * 1.1) + pull


## A small village bell, made in code: the note, the notes over it, and a slow beat between two of them.
static func bell_sound() -> AudioStreamWAV:
	if _bell_sound == null:
		var raw := PackedFloat32Array()
		var rate := PlaceSounds.MIX_RATE
		raw.resize(int(2.6 * rate))
		var parts: Array[Vector3] = [Vector3(262, 0.22, 1.1), Vector3(523.3, 0.42, 1.5), Vector3(525.2, 0.2, 1.6), Vector3(627, 0.2, 2.4),
			Vector3(784, 0.16, 2.9), Vector3(1046, 0.2, 3.4), Vector3(1570, 0.1, 5.5), Vector3(2110, 0.07, 8.0), Vector3(2790, 0.05, 12.0)]
		var long := float(raw.size()) / rate
		for i in raw.size():
			var at := float(i) / rate
			var v := 0.0
			for p in parts:
				v += sin(TAU * p.x * at) * p.y * exp(-at * p.z)
			raw[i] = v * 0.62 * minf(at * 700.0, 1.0) * clampf((long - at) * 4.0, 0.0, 1.0)
		_bell_sound = PlaceSounds._loop(raw, raw.size(), 0)
		_bell_sound.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return _bell_sound


# --- The chase ------------------------------------------------------------------------------------

func _make(c: BellChase) -> void:
	_man = ThiefBody.new()
	add_child(_man)
	_man.position = c.pos
	_glow = OmniLight3D.new()  # (his own dark lantern: so he can be seen on the roofs)
	_glow.light_color = Color(1.0, 0.78, 0.5)
	_glow.light_energy = 1.6
	_glow.omni_range = 7.0
	_glow.position = Vector3(0.2, 1.3, -0.7)
	_man.add_child(_glow)
	for i in BellChase.BIRDS:
		var b := ThiefBody.bird()
		var bell := ThiefBody.bell()
		bell.position = Vector3(0, -0.05, -0.3)
		bell.visible = false
		(b.root as Node3D).add_child(bell)
		(b.root as Node3D).scale = Vector3.ONE * 1.25
		(b.root as Node3D).position = c.birds[i]
		b.bell = bell
		add_child(b.root)
		_birds.append(b)
	for i in BellChase.BELLS:
		var root := Node3D.new()
		var bell := ThiefBody.bell()
		bell.position.y = 0.42
		root.add_child(bell)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.82, 0.4)
		light.omni_range = 5.0
		light.light_energy = 1.8
		light.position.y = 0.8
		root.add_child(light)
		root.visible = false
		add_child(root)
		_loose.append(root)
	_act = ""
	_bells_were = c.bells.duplicate()
	_nerve_was = c.nerve
	_catches = 0


func _put_away() -> void:
	if _man == null:
		return
	_puffs._motes(_man.position + Vector3(0, 1.0, 0))
	_man.queue_free()
	_man = null
	for b in _birds:
		(b.root as Node3D).queue_free()
	_birds.clear()
	for l in _loose:
		l.queue_free()
	_loose.clear()


func _move(c: BellChase, delta: float) -> void:
	var before := _man.position
	_man.position = c.pos if before.distance_to(c.pos) > 9.0 else before.lerp(c.pos, 1.0 - exp(-delta * 16.0))
	var moved := _man.position - before
	moved.y = 0.0
	var look := moved
	if c.act == "take" or c.act == "perch" and c.act_t > 0.45:  # (he looks at the bell he is after: whoever watches him knows)
		look = _hook(c, c.target if c.act == "take" else _next_guess(c)) - _man.position
	if Vector2(look.x, look.z).length() > 0.005:
		_man.rotation.y = lerp_angle(_man.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-delta * 12.0))
	_man.show_act(c.act, c.act_t, c.act in ["dash", "flee", "run"], c.in_sack(), delta)
	_man.reaching = c.act == "take"
	for i in _birds.size():
		var root: Node3D = _birds[i].root
		var was := root.position
		root.position = was.lerp(c.birds[i], 1.0 - exp(-delta * 9.0))
		var way := root.position - was
		if Vector2(way.x, way.z).length() > 0.004:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-delta * 8.0))
		var beat := sin(_time * 17.0 + i * 2.0) * 0.75 + 0.1
		(_birds[i].wings[0] as Node3D).rotation.z = -beat
		(_birds[i].wings[1] as Node3D).rotation.z = beat
		(_birds[i].bell as Node3D).visible = c.beaks[i] >= 0
	for i in _loose.size():
		var there := c.bells[i] == BellChase.LOOSE
		var root := _loose[i]
		if there and not root.visible:
			root.position = _man.position + Vector3(0, 1.3, 0)
		root.visible = there
		if there:
			root.position = root.position.lerp(c.fallen[i], 1.0 - exp(-delta * 8.0))
			root.rotation = Vector3(0, _time * 2.0, sin(_time * 7.0) * 0.12)


func _hook(c: BellChase, i: int) -> Vector3:
	return (_towns[c.id].bells[i].root as Node3D).position if _towns.has(c.id) else c.middle


## The bell he will most likely go for next: the one that hangs farthest from everybody (as BellChase._next).
func _next_guess(c: BellChase) -> int:
	var best := c.target
	var most := -INF
	for i in BellChase.BELLS:
		if c.bells[i] != BellChase.HUNG:
			continue
		var at := _hook(c, i)
		var near := 20.0
		for b: Variant in (bodies.call() as Dictionary).values():
			if is_instance_valid(b):
				near = minf(near, (b as Node3D).global_position.distance_to(at))
		var free := near - c.pos.distance_to(at) * 0.35
		if free > most:
			most = free
			best = i
	return best


## What has just begun, what is heard of it, and what he says to it.
func _watch(c: BellChase) -> void:
	for i in BellChase.BELLS:
		if c.bells[i] == _bells_were[i]:
			continue
		match c.bells[i]:
			BellChase.LOOSE:
				chime(c.fallen[i] + Vector3(0, 0.5, 0), NOTES[i] * 1.03, 2.0)
			BellChase.HUNG:
				if c.over == "":
					ring(c.id, i, 3.0)
			BellChase.SACK:
				chime(c.pos + Vector3(0, 1, 0), NOTES[i] * 0.97, -9.0)
	_bells_were = c.bells.duplicate()
	if c.nerve < _nerve_was:
		_nerve_was = c.nerve
		BlockEffects.sound(self, c.pos + Vector3(0, 1.2, 0), BreezeView.gust(), 1.0).pitch_scale = 1.7
		if c.nerve > 0:
			_taunt(["thief.he.caught", "thief.he.caught2", "thief.he.caught3"][_catches % 3], 2.2)
		_catches += 1
	if c.act != _act:
		var first := _act == ""
		_act = c.act
		match c.act:
			"perch":
				if first:
					_taunt("thief.he.seen", 4.0)
				elif c.in_sack() > 0 and _his_left < 0.0:
					_said += 1
					_taunt(["thief.he.roof", "thief.he.roof2", "thief.he.roof3"][_said % 3], 2.4)
			"leap":
				BlockEffects.sound(self, c.pos + Vector3(0, 1, 0), BreezeView.gust(), -3.0).pitch_scale = 1.5
			"flee":
				_taunt("thief.he.flee", 3.5)
			"run":
				_taunt("thief.he.%s" % c.over, 4.5)
				if c.over == "driven":
					_ring_all(c.id)


## All four, one after another, twice: they are home.
func _ring_all(id: String) -> void:
	for k in 8:
		get_tree().create_timer(0.5 + k * 0.42).timeout.connect(func() -> void: ring(id, [3, 2, 1, 0][k % 4], 4.0))


func _taunt(key: String, seconds: float) -> void:
	var me := _me()
	if me != null and me.global_position.distance_to(sync.chase.pos) < 55.0:
		_his.text = Strings.t("thief.he", {"line": Strings.t(key)})
		_his_left = seconds


# --- Left click -----------------------------------------------------------------------------------

## The magpie a swing of the player here would reach, or -1: one that has a bell, or comes at them.
func bird_in_reach() -> int:
	var me := _me()
	var c := sync.chase
	if c == null or me == null or c.over != "":
		return -1
	var eye := me.head.global_position
	for i in BellChase.BIRDS:
		var to := c.birds[i] - eye
		if to.length() < BellChase.SWUNG - 0.4 and to.normalized().dot(-me.head.global_basis.z) > 0.6:
			return i
	return -1


func thief_in_reach() -> bool:
	var me := _me()
	return me != null and sync.chase != null and sync.chase.can_grab(me.global_position)


func _say_hint(c: BellChase) -> void:
	var me := _me()
	var key := ""
	if thief_in_reach():
		key = "thief.hint.grab"
	elif bird_in_reach() >= 0:
		key = "thief.hint.bird"
	elif me != null and range(BellChase.BELLS).any(func(i: int) -> bool: return c.bells[i] == BellChase.LOOSE and c.fallen[i].distance_to(me.global_position) < 16.0):
		key = "thief.hint.bell"
	_hint.visible = key != ""
	if key != "":
		_hint.text = Strings.t(key)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var me := _me()
	var c := sync.chase
	if c == null or me == null or c.over != "":
		return
	var bird := bird_in_reach()
	if thief_in_reach():
		sync.request_grab()
	elif bird >= 0:
		sync.request_swat(bird)
	elif c.pos.distance_to(me.global_position) > MEANT:
		return
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()  # (nobody digs up the village in the heat of it)
