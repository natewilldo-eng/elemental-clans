class_name SpringView
extends Node3D
## S27-4: the spring of Sandhallow as you see and hear it (SpringSync): the lid that can be opened, the shaking before the water comes, the jet over the fountain,
## tall at first; and in the Sink the stone over the way down, with a light in its seam that is not the sun's, and somebody who knocks. Right click. Only looks.

const SEEN := 110.0
const KNOCKS_HEARD := 26.0
const DEEP := Color(0.42, 0.95, 0.85)
const FOAM := Color(0.86, 0.96, 1.0)

var sync: SpringSync
var me: Callable
var swing: Callable
## Madam Gilt is there: the stone is hidden under her sand, as it were.
var quiet: Callable

var _jet := Node3D.new()
var _drops: CPUParticles3D
var _mist: CPUParticles3D
var _rush := AudioStreamPlayer3D.new()
var _rumble := AudioStreamPlayer.new()
var _seam: MeshInstance3D
var _seam_mat := StandardMaterial3D.new()
var _layer := CanvasLayer.new()
var _hint := Label.new()
var _since_open := 99.0
var _next_knock := 9.0
var _knocks := 0
var _knock_in := 0.0
var _flash := 0.0
var _dust_in := 0.0


func setup(p_sync: SpringSync) -> void:
	sync = p_sync
	if not Sandhallow.exists():
		set_process(false)
		set_process_input(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.visible = false
	_rumble.stream = WindSound.make_stream()
	_rumble.pitch_scale = 0.3
	_rumble.volume_db = -60.0
	add_child(_rumble)
	_build_jet()
	_build_seam()
	sync.went_down.connect(func() -> void:
		BlockEffects.sound(self, _seam.position, BlockSfx.pick("break", TerrainGenerator.STONE), 4.0).pitch_scale = 0.45
		for i in 6:
			BlockEffects.burst(self, _seam.position + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0) * 2.6, SandBody.SAND if i % 2 == 0 else DEEP, 14, 5.0, 0.14, 1.4))
	sync.opened.connect(func() -> void:
		_since_open = 0.0
		BlockEffects.burst(self, _jet.position + Vector3(0, 1.2, 0), FOAM, 40, 9.0, 0.16, 1.4))


func _build_jet() -> void:
	var m := Sandhallow.middle(sync.world_seed)
	_jet.position = Vector3(m.x + 0.5, Sandhallow.STREET + 1.9, m.y + 0.5)
	add_child(_jet)
	_drops = CPUParticles3D.new()
	_drops.amount = 260
	_drops.lifetime = 1.5
	_drops.preprocess = 1.5
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drops.emission_sphere_radius = 0.2
	_drops.direction = Vector3.UP
	_drops.spread = 7.0
	_drops.gravity = Vector3(0, -9.8, 0)
	_drops.scale_amount_min = 0.5
	_drops.scale_amount_max = 1.2
	_drops.color = FOAM
	var ball := QuadMesh.new()
	ball.size = Vector2(0.5, 0.75)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = WaterfallEffects._puff_texture()
	mat.albedo_color = Color(0.72, 0.92, 1.0, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.4, 0.5)
	ball.material = mat
	_drops.mesh = ball
	_jet.add_child(_drops)
	_mist = WaterfallEffects._make_mist(Vector3(1.6, 0.2, 1.6), Vector3.ZERO)
	_mist.amount = 26
	_jet.add_child(_mist)
	_rush.stream = WaterfallEffects.make_stream()
	_rush.unit_size = 5.0
	_rush.max_distance = 42.0
	_rush.pitch_scale = 1.25
	_rush.volume_db = -12.0
	_jet.add_child(_rush)


func _build_seam() -> void:
	_seam = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 2.28
	ring.outer_radius = 2.42
	ring.rings = 32
	ring.ring_segments = 6
	_seam.mesh = ring
	_seam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_seam_mat.albedo_color = DEEP
	_seam.material_override = _seam_mat
	_seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seam.scale.y = 0.35
	_seam.position = Sandhallow.seal(sync.world_seed) + Vector3(0, 0.005, 0)
	add_child(_seam)


func _process(delta: float) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	visible = p != null and Sandhallow.near(sync.world_seed, p.global_position, SEEN)
	_hint.visible = false
	if not visible:
		_rush.stop()
		_rumble.stop()
		return
	_since_open += delta
	var near := clampf(1.0 - p.global_position.distance_to(_jet.position) / 70.0, 0.0, 1.0)
	_shake(delta, near)
	var tall := 1.0 - smoothstep(3.0, 9.0, _since_open)
	_jet.visible = sync.runs
	_drops.emitting = sync.runs
	_mist.emitting = sync.runs
	_drops.initial_velocity_min = lerpf(5.2, 15.0, tall)
	_drops.initial_velocity_max = lerpf(6.8, 18.0, tall)
	_drops.scale_amount_max = lerpf(1.2, 2.8, tall)
	if sync.runs and not _rush.playing:
		_rush.play()
	_knock(delta, p)
	var what := aimed()
	if what != "":
		_hint.text = Strings.t("spring.hint.%s" % what)
		_hint.visible = true


## Before the water comes: a deep rumble, and dust out of the lid's seams.
func _shake(delta: float, near: float) -> void:
	var on := sync.rising >= 0.0
	_rumble.volume_db = move_toward(_rumble.volume_db, lerpf(-34.0, -6.0, near) if on else -60.0, delta * (70.0 if on else 30.0))
	if _rumble.volume_db > -55.0 and not _rumble.playing:
		_rumble.play()
	elif _rumble.volume_db <= -55.0 and _rumble.playing:
		_rumble.stop()
	_dust_in -= delta
	if on and _dust_in <= 0.0:
		_dust_in = 0.35
		var a := randf() * TAU
		BlockEffects.burst(self, _jet.position + Vector3(cos(a) * 1.9, 0.6, sin(a) * 1.9), SandBody.SAND if sync.rising > 2.5 else FOAM, 8, 3.0, 0.1, 0.8)


func _knock(delta: float, p: PlayerController) -> void:
	_seam.visible = sync.runs and not sync.below and not (quiet.is_valid() and bool(quiet.call()))
	_flash = move_toward(_flash, 0.0, delta * 1.6)
	_seam_mat.albedo_color = DEEP * (0.5 + 0.15 * sin(Time.get_ticks_msec() * 0.0012) + 0.7 * _flash)
	if not _seam.visible or p.global_position.distance_to(_seam.position) > KNOCKS_HEARD:
		return
	_next_knock -= delta
	if _next_knock <= 0.0:
		_next_knock = randf_range(14.0, 30.0)
		_knocks = 3
		_knock_in = 0.0
	if _knocks > 0:
		_knock_in -= delta
		if _knock_in <= 0.0:
			_knock_in = 0.42
			_knocks -= 1
			_flash = 1.0
			BlockEffects.sound(self, _seam.position, BlockSfx.pick("land", TerrainGenerator.STONE), 2.0).pitch_scale = 0.5


## What a right click would do: "open" (the lid), "knock" (the stone), or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or not visible or p.hook != Vector3.ZERO:
		return ""
	var eye := p.head.global_position
	var way := -p.head.global_basis.z
	var lid := SandTrials.lid(sync.world_seed)
	if sync.use_now() == "open" and lid.distance_to(eye) < SpringSync.REACH and (lid - eye).normalized().dot(way) > 0.75:
		return "open"
	if _seam.visible and way.y < -0.1:
		var at := eye + way * ((eye.y - _seam.position.y) / -way.y)
		if at.distance_to(_seam.position) < 2.6 and at.distance_to(eye) < 5.5:
			return "knock"
	return ""


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var what := aimed()
	if what == "":
		return
	if what == "open":
		sync.request_use()
	else:
		BlockEffects.sound(self, _seam.position, BlockSfx.pick("land", TerrainGenerator.STONE), 0.0).pitch_scale = 0.8
		_next_knock = 1.6  # (and somebody answers)
		sync.told.emit("knock")
		sync.request_knock()
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
