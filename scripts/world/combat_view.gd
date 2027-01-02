class_name CombatView
extends Node3D
## S22-2: what every peer sees and hears of the fights on Lightspire (CombatSync): the crystal creatures (CrystalBody), arrows of light and
## the glow where they struck, shards flying, the drums; and what the player here does with a weapon of light in hand:
##   blade: left click swings; held on, it gathers light, and letting go is a strong swing. Right click holds up the shield, if there is one.
##   bow:   right click draws, letting go looses.
##   Q:     a quick step the way one is going (or back).

const GOLD := Color(1.0, 0.86, 0.5)
const VIOLET := Color(0.55, 0.32, 0.9)
const STUCK_MOST := 24
const LAMPS := 4
const DRUMS_NEAR := 32.0

var sync: CombatSync
var interactor: BlockInteractor
var player: PlayerController
var hand: HandView
## Callable(text: String): something for the player here to read.
var say: Callable
## S27-3: may the player here fight while they ride?
var rides_free: Callable
## Callable(text: String): how to answer what is happening now: at once, where say waits its turn.
var hint: Callable

var _bodies: Dictionary = {}   # id -> CrystalBody
var _arrows: Dictionary = {}   # id -> {node, vel, t}
var _stuck: Array = []         # [node, seconds left]
var _lamps: Array[OmniLight3D] = []
var _drums := AudioStreamPlayer.new()
var _loud := 0.0
var _pressed := -1.0  # how long the left button has been held with the blade
var _drawing := -1.0
var _guarding := false
var _ready_rang := false
var _told: Dictionary = {}
var _task := -1
var _rings: Array = []  # [node, seconds left, how long in all, what falls (or null), where]
var _drinks := 0  # the Nightglass that is drinking, and light that runs to it
var _sip := 0.0

static var _arrow_mesh: ArrayMesh


func setup(p_sync: CombatSync) -> void:
	sync = p_sync
	sync.happened.connect(_on_events)
	sync.arrow_flies.connect(_on_arrow)
	sync.knocked.connect(func(_i: Vector3, _h: int) -> void: _let_go())
	sync.waves_changed.connect(_on_waves)
	_task = WorkerThreadPool.add_task(CombatSfx.warm, false, "combat sounds")
	_drums.volume_db = -60.0
	add_child(_drums)
	for i in LAMPS:
		var l := OmniLight3D.new()
		l.light_color = GOLD
		l.omni_range = 9.0
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		_lamps.append(l)


## S27-5: a big one made before it is needed (building it took 150 ms, just as its fight began): GiltView.
var spare: CrystalBody


func _exit_tree() -> void:
	if spare != null:
		spare.free()
		spare = null
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _item() -> String:
	return interactor.selected_item() if interactor != null and is_instance_valid(interactor) else ""


## May the player here fight now?
func _able() -> bool:
	return player != null and is_instance_valid(player) and not (player.riding and not (rides_free.is_valid() and rides_free.call()) or player.dazed or player.sleeping or player.held_still or player.gliding or player.sees_own_face()) \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hand.put_away


func _has(item: String) -> bool:
	return interactor.inventory != null and interactor.inventory.count(item) > 0


func _forward() -> Vector3:
	return -interactor.camera.global_basis.z


func _unhandled_input(event: InputEvent) -> void:
	if sync == null or interactor == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q and _able() and get_viewport().gui_get_focus_owner() == null:
		_step_aside()
		return
	if not event is InputEventMouseButton or not LightWeapons.is_weapon(_item()):
		return
	var click := event as InputEventMouseButton
	if click.button_index == MOUSE_BUTTON_LEFT and click.pressed and _able() and LightWeapons.is_blade(_item()):
		_swing(false)
		_pressed = 0.0
		_ready_rang = false
	elif click.button_index == MOUSE_BUTTON_RIGHT and click.pressed and _able():
		if interactor.at_something() and not interactor.fighting():
			return
		if _item() == LightWeapons.BOW:
			if _has(LightWeapons.ARROW):
				_drawing = 0.0
				BlockEffects.sound(self, interactor.camera.global_position, CombatSfx.pick("draw"), -16.0)
			else:
				_say("ui.combat.no_arrows")
		elif _has(LightWeapons.SHIELD) and not sync.shield_broken:
			_guard(true)


func _swing(strong: bool) -> void:
	if _guarding:
		_guard(false)
	sync.request_swing(_forward(), strong)
	hand.swing_once()
	BlockEffects.sound(self, interactor.camera.global_position + _forward(), CombatSfx.pick("strong" if strong else "swing"), -11.0)


func _guard(up: bool) -> void:
	if up != _guarding:
		_guarding = up
		sync.request_guard(up)


func _let_go() -> void:
	_drawing = -1.0
	_pressed = -1.0


func _step_aside() -> void:
	if not ((player.is_on_floor() or player.water_level() == 2) and sync.request_step()):  # (a swimmer can too: S24-3)
		return
	var keys := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if keys.length() < 0.2:
		keys = Vector2(0, 1)
	var way := (player.global_basis * Vector3(keys.x, 0, keys.y)).normalized()
	player.push(way * LightWeapons.num("step", "push") + Vector3(0, 2.2, 0))
	BlockEffects.sound(self, player.global_position, CombatSfx.pick("step"), -10.0)


func _say(key: String) -> void:
	if say.is_valid():
		say.call(Strings.t(key))


## What the player here holds and does, for their own view and for the others to see.
func _hands(delta: float) -> void:
	if player == null or not is_instance_valid(player) or hand == null or not is_instance_valid(hand):
		return
	var item := _item()
	if LightWeapons.is_weapon(item) and not _told.has(item):
		_told[item] = true
		_say("ui.combat.how_%s" % item)
	var left := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var able := _able()
	var hold := LightWeapons.num("blade", "hold")
	if _pressed >= 0.0:
		_pressed += delta
		if _pressed >= hold and not _ready_rang and left:
			_ready_rang = true
			BlockEffects.sound(self, interactor.camera.global_position, CombatSfx.pick("glance"), -20.0)
		if not left or not able or not LightWeapons.is_blade(item):
			if _pressed >= hold and able and LightWeapons.is_blade(item):
				_swing(true)
			_pressed = -1.0
	if _drawing >= 0.0:
		_drawing += delta
		if not able or item != LightWeapons.BOW:
			_drawing = -1.0
		elif not right:
			var power := LightWeapons.drawn(_drawing)
			if power >= LightWeapons.num("bow", "least"):
				sync.request_loose(_forward(), power)
				BlockEffects.sound(self, interactor.camera.global_position, CombatSfx.pick("loose"), -9.0)
			_drawing = -1.0
	if _guarding and (not right or not able or sync.shield_broken or not (LightWeapons.is_blade(item) or item == LightWeapons.SHIELD)):
		_guard(false)
	player.stance = "guard" if _guarding else "draw" if _drawing >= 0.0 else ""
	player.armored = _has(LightWeapons.ARMOR)
	hand.fight(clampf((_pressed - 0.2) / maxf(hold - 0.2, 0.05), 0.0, 1.0) if _pressed >= 0.0 else 0.0, LightWeapons.drawn(_drawing) if _drawing >= 0.0 else 0.0,
		_guarding, sync.shield, delta)


func _process(delta: float) -> void:
	if sync == null:
		return
	_hands(delta)
	for id: int in _bodies.keys():
		if not sync.shown.has(id):
			(_bodies[id] as Node3D).queue_free()
			_bodies.erase(id)
	for id: int in sync.shown:
		var first := not _bodies.has(id)
		if first:
			var b: CrystalBody = spare if spare != null and spare.kind == sync.shown[id].kind else BorerBody.new() if sync.shown[id].kind in Borer.KINDS else GledeBody.new() if sync.shown[id].kind in Lampeater.KINDS else GaleBody.new() if sync.shown[id].kind == GaleWalker.KIND else SalvorBody.new() if sync.shown[id].kind in [Salvor.KIND, Salvor.CLAMP, Salvor.KEG] else RimeBody.new() if sync.shown[id].kind in [Rimewarden.KIND, Rimewarden.GIANT] else SandBody.new() if sync.shown[id].kind in SandFoes.KINDS else DeepBody.new() if sync.shown[id].kind in DeepFoes.KINDS else FrostBody.new() if sync.shown[id].kind in FrostFoes.KINDS else SeaBody.new() if sync.shown[id].kind in [CrystalFight.LURELING, CrystalFight.CLAWBACK] else StormBody.new() if sync.shown[id].kind in [CrystalFight.BOLTLING, CrystalFight.SQUALL] else CrystalBody.new()
			if b == spare:
				spare = null
			else:
				b.build(sync.shown[id].kind)
			add_child(b)
			if b is GledeBody:
				b.add_to_group("glede")
			if b.kind == Salvor.KIND:
				b.add_to_group("salvor_crab")
			_bodies[id] = b
		if _bodies[id] is BorerBody:
			(_bodies[id] as BorerBody).stage = int(sync.waves.get("wave", 0))
		(_bodies[id] as CrystalBody).show_state(sync.shown[id], delta, first)
	_fly(delta)
	_beat(delta)
	_warn_rings(delta)
	if _drinks != 0:
		_sip -= delta
		if not sync.shown.has(_drinks) or sync.shown[_drinks].act != "drink":
			_drinks = 0
		elif _sip <= 0.0:
			_sip = 0.22
			BlockEffects.burst(self, (sync.shown[_drinks].pos as Vector3) + Vector3(0, 2.4, 0), GOLD, 14, 7.0, 0.07, 0.9, true)


## `falls`: a splinter that comes down in it.
func _add_ring(at: Vector3, reach: float, seconds: float, falls: bool) -> void:
	var r := CrystalBody.ring(reach)
	add_child(r)
	r.position = at + Vector3(0, 0.14 + 0.01 * (_rings.size() % 6), 0)
	var glass: MeshInstance3D = null
	if falls:
		glass = MeshInstance3D.new()
		glass.mesh = CrystalBody.shard(1.9, 0.55, 0.7)
		glass.material_override = BorerBody.rubble() if sync.waves.get("spire") == CombatSync.GILT else CrystalBody._material() if sync.waves.get("spire") != CombatSync.RIME else RimeBody.splinter()
		glass.rotation.x = PI
		add_child(glass)
		glass.position = at + Vector3(0, 22, 0)
	_rings.append([r, seconds, seconds, glass, at])


func _warn_rings(delta: float) -> void:
	for r: Array in _rings.duplicate():
		r[1] -= delta
		var u := 1.0 - clampf(float(r[1]) / float(r[2]), 0.0, 1.0)
		var mat := (r[0] as MeshInstance3D).material_override as StandardMaterial3D
		mat.albedo_color.a = smoothstep(0.0, 0.15, u) * (0.75 + 0.25 * sin(u * 40.0) if u > 0.6 else 0.75)
		if r[3] != null:
			(r[3] as Node3D).position = (r[4] as Vector3) + Vector3(0, 1.6 + 20.0 * (1.0 - u * u), 0)
		if r[1] <= 0.0:
			(r[0] as Node3D).queue_free()
			if r[3] != null:
				(r[3] as Node3D).queue_free()
			_rings.erase(r)


## The first time each thing happens, how to answer it.
func _teach(what: String) -> void:
	if not _told.has(what):
		_told[what] = true
		var text := Strings.t("ui.combat.how_%s" % what)
		if hint.is_valid():
			hint.call(text)
		elif say.is_valid():
			say.call(text)


## Drums, as long as one of them is near.
func _beat(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var on := cam != null and sync.danger(cam.global_position, DRUMS_NEAR)
	_loud = move_toward(_loud, 1.0 if on else 0.0, delta * (0.9 if on else 0.35))
	if _loud > 0.0 and not _drums.playing and (_task < 0 or WorkerThreadPool.is_task_completed(_task)):
		_drums.stream = CombatSfx.pick("drums")
		_drums.play()
	elif _loud <= 0.0 and _drums.playing:
		_drums.stop()
	_drums.volume_db = linear_to_db(maxf(_loud, 0.001)) - 13.0


static func arrow_mesh() -> ArrayMesh:
	if _arrow_mesh == null:
		_arrow_mesh = CrystalBody.shard(0.75, 0.07, 0.75, true)
	return _arrow_mesh


static func make_arrow() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = arrow_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _on_arrow(id: int, from: Vector3, vel: Vector3, by: int) -> void:
	var n := make_arrow()
	add_child(n)
	# (one's own seems to come from the bow, a little below the eye)
	n.position = from + (vel.normalized() * 0.8 + Vector3(0, -0.22, 0) if by == sync.local_peer else Vector3.ZERO)
	_arrows[id] = {"node": n, "vel": vel, "t": 0.0}
	_point(n, vel)
	if by != sync.local_peer:
		BlockEffects.sound(self, from, CombatSfx.pick("loose"), -8.0)


static func _point(n: Node3D, vel: Vector3) -> void:
	var way := vel.normalized()
	n.basis = Basis(Quaternion(Vector3.UP, way)) if way.y > -0.999 else Basis(Vector3.RIGHT, PI)


func _fly(delta: float) -> void:
	for id: int in _arrows.keys():
		var a: Dictionary = _arrows[id]
		a.t += delta
		a.vel = LightWeapons.fall(a.vel, delta)
		var n: Node3D = a.node
		n.position += (a.vel as Vector3) * delta
		_point(n, a.vel)
		if a.t > CrystalFight.ARROW_LIFE + 1.0:
			n.queue_free()
			_arrows.erase(id)
	for s: Array in _stuck.duplicate():
		s[1] -= delta
		if s[1] <= 0.0:
			(s[0] as Node3D).queue_free()
			_stuck.erase(s)
	# The nearest few of them light up what is round them.
	var cam := get_viewport().get_camera_3d()
	var near := _stuck.duplicate()
	if cam != null and near.size() > LAMPS:
		var at := cam.global_position
		near.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Node3D).position.distance_squared_to(at) < (b[0] as Node3D).position.distance_squared_to(at))
	for i in LAMPS:
		_lamps[i].visible = i < near.size()
		if _lamps[i].visible:
			_lamps[i].position = (near[i][0] as Node3D).position + Vector3(0, 0.4, 0)
			_lamps[i].light_energy = 1.5 * clampf(float(near[i][1]) / 3.0, 0.0, 1.0)


## S28-4. Optional.
var glede: GledeView
var _wave := ""


func _on_waves() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var now := "" if sync.waves.is_empty() else "%d %d" % [sync.waves.spire, sync.waves.wave]
	if now == _wave or cam == null:
		return
	_wave = now
	if now == "" or not say.is_valid() or cam.global_position.distance_to(sync.heart_of(sync.waves.spire)) > CombatSync.SEEN:
		return
	if sync.waves.spire == CombatSync.SALVAGE:
		if int(sync.waves.wave) < Salvor.WAVES:
			say.call(Strings.t("ui.salvor.wave_%d" % int(sync.waves.wave)))
	elif sync.waves.spire == CombatSync.GLEDE:
		if int(sync.waves.wave) < Lampeater.WAVES:
			say.call(Strings.t("ui.glede.wave_%d" % int(sync.waves.wave)))
	elif sync.waves.spire == CombatSync.GILT:
		if int(sync.waves.wave) < Borer.WAVES:
			say.call(Strings.t("ui.gilt.wave_%d" % int(sync.waves.wave)))
	elif sync.waves.spire == CombatSync.RIME:
		if int(sync.waves.wave) < Rimewarden.WAVES:
			say.call(Strings.t("ui.rime.wave_%d" % int(sync.waves.wave)))
	elif sync.waves.spire == CombatSync.EYE:
		if int(sync.waves.wave) < GaleWalker.STAGES:
			say.call(Strings.t("ui.storm.walker_%d" % int(sync.waves.wave)))
	elif sync.waves.spire == Lightspire.GREAT:
		say.call(Strings.t("ui.combat.great_%d" % clampi(int(sync.waves.wave), 0, CrystalFight.GREAT_WAVES - 1)))
	elif int(sync.waves.wave) < int(sync.waves.of):
		say.call(Strings.t("ui.tide.wave" if sync.waves.spire == CombatSync.DEEP else "ui.combat.wave", {"n": int(sync.waves.wave) + 1, "all": sync.waves.of}))


## Is the player here down on the ground, not among the Storm Isles?
func cam_low() -> bool:
	return player == null or not is_instance_valid(player) or not StormIsles.here(sync.world_seed, player.global_position)


func _on_events(events: Array) -> void:
	if sync.waves.is_empty() and not _told.has("pack") and events.any(func(e: Array) -> bool: return e[0] == "rise"):
		_told["pack"] = true
		_say("ui.under.pack" if player != null and is_instance_valid(player) and player.global_position.y < Underhaven.FROM else "ui.dune.pack" if player != null and is_instance_valid(player) and Sandhallow.near(sync.world_seed, player.global_position) else "ui.frost.pack" if player != null and is_instance_valid(player) and Hoarfell.near(sync.world_seed, player.global_position) else "ui.tide.pack" if player != null and is_instance_valid(player) and Bellhaven.deep_down(sync.world_seed, player.global_position) else "ui.combat.pack" if cam_low() else "ui.storm.pack")
	for e: Array in events:
		var at: Vector3 = e[2]
		var b: CrystalBody = _bodies.get(e[1])
		match str(e[0]):
			"rise":
				BlockEffects.burst(self, at, CrystalBody.EDGE, 14, 3.0, 0.09, 0.4)
				BlockEffects.sound(self, at, CombatSfx.pick("rise"), -6.0)
			"aim":
				BlockEffects.sound(self, at, CombatSfx.pick("charge" if b != null and b.kind in [CrystalFight.LANCER, NightGlass.KIND, GaleWalker.KIND, Salvor.KIND, Salvor.CLAMP, Rimewarden.KIND, Borer.KIND] else "warn"), -4.0)
				if b != null and b.kind == Borer.KIND:
					if int(sync.waves.get("wave", 0)) == 1:
						_add_ring(at, Borer.BURSTS, CrystalFight.num(Borer.KIND, "burst"), false)
						_teach("burst")
					else:
						_teach("charge")
			"bursts":
				for k in 4:
					BlockEffects.burst(self, at + Vector3(0, 0.4 + k, 0), SandBody.SAND, 90, 15.0, 0.22, 0.8)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 8.0).pitch_scale = 0.7
			"reaches", "sips", "jams", "gathers", "falls", "dazzled":
				BlockEffects.sound(self, at, CombatSfx.pick({"reaches": "charge", "sips": "gulp", "jams": "crack", "gathers": "rise", "falls": "boom", "dazzled": "parry"}[e[0]]), 5.0).pitch_scale = 0.7
				if e[0] in ["jams", "falls", "dazzled"]:
					BlockEffects.burst(self, at, GOLD, 120, 12.0, 0.14, 1.0, true)
				_teach(e[0])
			"hooks", "bounces", "spills":
				BlockEffects.burst(self, at, GOLD if e[0] == "spills" else SalvorBody.FIRE, 60 if e[0] == "spills" else 26, 7.0, 0.1, 0.5, true)
				BlockEffects.sound(self, at, CombatSfx.pick("glance" if e[0] == "hooks" else "boom" if e[0] == "bounces" else "parry"), 4.0)
			"flashes":
				for k in 3:
					BlockEffects.burst(self, at, GOLD, 90, 20.0 + 6.0 * k, 0.2, 0.9, true)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 10.0).pitch_scale = 0.6
				if glede != null:
					glede.flash(player == null or not is_instance_valid(player) or sync.wall(at, player.global_position + Vector3(0, 0.9, 0)) != null)
			"darkens":
				BlockEffects.sound(self, at, CombatSfx.pick("gulp"), 7.0).pitch_scale = 0.5
			"topples":
				BlockEffects.sound(self, at, CombatSfx.pick("crack"), 9.0).pitch_scale = 0.55
				_teach("column")
			"shakes":
				BlockEffects.burst(self, at, SandBody.SAND, 60, 7.0, 0.14, 1.0)
				BlockEffects.sound(self, at, CombatSfx.pick("rise"), 7.0).pitch_scale = 0.5
				_teach("shakes")
			"sucks", "gasps":
				BlockEffects.sound(self, at, CombatSfx.pick("gulp" if e[0] == "sucks" else "charge"), 8.0).pitch_scale = 0.5
				_teach(e[0])
			"bites":
				BlockEffects.burst(self, at, SandBody.SAND, 70, 13.0, 0.16, 0.9)
				BlockEffects.sound(self, at, CombatSfx.pick("broken"), 7.0).pitch_scale = 0.6
			"chokes":
				BlockEffects.burst(self, at, SalvorBody.FIRE, 90, 12.0, 0.16, 0.9, true)
				BlockEffects.burst(self, at, StormBody.CLOUD, 60, 7.0, 0.2, 1.0)
				BlockEffects.sound(self, at, CombatSfx.pick("crack"), 7.0).pitch_scale = 0.7
				_teach("chokes")
			"gears":
				BlockEffects.burst(self, at, SandBody.SAND, 26, 6.0, 0.1, 0.9)
				BlockEffects.sound(self, at, CombatSfx.pick("step"), 3.0)
			"spring":
				BlockEffects.burst(self, at + Vector3(0, 0.4, 0), FrostBody.SNOW, 44, 6.0, 0.12, 0.8)
				BlockEffects.sound(self, at, CombatSfx.pick("rise"), 4.0).pitch_scale = 1.5
			"cutting":
				BlockEffects.sound(self, at, CombatSfx.pick("warn"), 3.0).pitch_scale = 1.6
			"snip":
				BlockEffects.burst(self, at, FrostBody.ICE, 16, 4.0, 0.06, 0.5)
				BlockEffects.sound(self, at, CombatSfx.pick("broken"), 3.0)
			"jump":
				_add_ring(at, NightGlass.RING, NightGlass.JUMP, false)
				BlockEffects.sound(self, at, CombatSfx.pick("charge"), 0.0)
				_teach("jump")
			"land":
				for r: Array in _rings:
					if r[3] == null:
						r[1] = 0.0
				BlockEffects.burst(self, at + Vector3(0, 0.3, 0), CrystalBody.EDGE, 50, 9.0, 0.16, 1.0)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 5.0)
				_teach("stormwright" if b != null and b.kind == GaleWalker.KIND else "salvor" if b != null and b.kind == Salvor.KIND else "hoargiant" if b != null and b.kind == Rimewarden.GIANT else "nightglass")
			"gale":
				BlockEffects.sound(self, at, CombatSfx.pick("charge"), 4.0)
				_teach("gale")
			"blow":
				for k in 3:
					BlockEffects.burst(self, at + Vector3(0, 0.6 + k * 0.7, 0), StormBody.CLOUD, 60, 17.0, 0.1, 0.8, true)
				BlockEffects.sound(self, at, CombatSfx.pick("strong"), 8.0)
			"rod":
				BlockEffects.sound(self, at + Vector3(0, 3, 0), CombatSfx.pick("rise"), 4.0)
				_teach("rod")
			"heave":
				BlockEffects.burst(self, at + Vector3(0, 0.6, 0), StormBody.CLOUD, 50, 13.0, 0.1, 0.8, true)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 1.0).pitch_scale = 1.3
				if b == null or not b is RimeBody:
					_teach("clamp")
			"slams":
				_add_ring(at, Rimewarden.SLAM_WIDE, Rimewarden.SLAM, false)
			"sweep":
				_add_ring(at, Rimewarden.SWEEP_WIDE, Rimewarden.SWEEP, false)
				_teach("sweep")
			"nova":
				_add_ring(at, Rimewarden.NOVA_WIDE, Rimewarden.NOVA, false)
			"lance", "cracks", "surge", "breath", "topple", "fling":
				_teach(e[0])
			"whirl", "hook", "swallow":
				BlockEffects.sound(self, at, CombatSfx.pick("charge" if e[0] == "hook" else "gulp" if e[0] == "swallow" else "rise"), 5.0)
				_teach(e[0])
			"toss":
				BlockEffects.sound(self, at, CombatSfx.pick("loose"), 4.0).pitch_scale = 0.6
				_teach("keg" if not sync.waves.get("spire") == CombatSync.GILT else "powder")
			"batted":
				BlockEffects.burst(self, at + Vector3(0, 0.5, 0), GOLD, 14, 5.0, 0.06, 0.2, true)
				BlockEffects.sound(self, at, CombatSfx.pick("block"), 2.0)
			"keg":
				BlockEffects.burst(self, at, SalvorBody.FIRE, 60, 12.0, 0.16, 0.8, true)
				BlockEffects.burst(self, at, StormBody.CLOUD, 50, 8.0, 0.14, 0.9, true)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 6.0)
			"throw":
				for k in 4:
					BlockEffects.burst(self, at + Vector3(0, 1.0 + k * 2.0, 0), StormBody.CLOUD, 50, 18.0, 0.12, 0.8, true)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 8.0)
			"hooked", "hook_miss":
				BlockEffects.burst(self, at, GOLD, 16, 5.0, 0.06, 0.3, true)
				BlockEffects.sound(self, at, CombatSfx.pick("parry"), 2.0).pitch_scale = 0.6
			"gust":
				BlockEffects.burst(self, at, StormBody.CLOUD, 34, 11.0, 0.08, 0.3, true)
				BlockEffects.sound(self, at, CombatSfx.pick("strong"), 2.0)
			"mark":
				_add_ring(at, NightGlass.DROP_RING, NightGlass.FALL, true)
				_teach("icefall" if sync.waves.get("spire") == CombatSync.RIME else "stones" if sync.waves.get("spire") == CombatSync.GILT else "rain")
			"burst":
				BlockEffects.burst(self, at + Vector3(0, 0.3, 0), CrystalBody.EDGE if sync.waves.get("spire") != CombatSync.GILT else SandBody.UMBER, 18, 5.0, 0.1, 0.8)
				BlockEffects.sound(self, at, CombatSfx.pick("shatter"), -6.0)
			"call":
				BlockEffects.sound(self, at, CombatSfx.pick("rise"), 2.0)
			"drink":
				_drinks = e[1]
				BlockEffects.sound(self, at + Vector3(0, 2, 0), CombatSfx.pick("gulp"), 3.0)
				_teach("drink")
			"spill", "pulse":
				var storms := b != null and b.kind == GaleWalker.KIND
				var iron := b != null and b.kind == Salvor.KIND
				BlockEffects.burst(self, at, StormBody.SPARK if storms else SalvorBody.FIRE if iron else GOLD if e[0] == "spill" else VIOLET, 90, 13.0, 0.12, 1.0, true)
				BlockEffects.sound(self, at, CombatSfx.pick("parry" if e[0] == "spill" else "boom"), 4.0)
				if e[0] == "spill":
					_teach("struck_rod" if storms else "iron_open" if iron else "spill")
			"crack":
				BlockEffects.burst(self, at, CrystalBody.EDGE, 80, 10.0, 0.2, 0.9)
				BlockEffects.burst(self, at, GOLD, 60, 8.0, 0.08, 0.9, true)
				BlockEffects.sound(self, at, CombatSfx.pick("crack"), 4.0)
			"struck":
				if b != null:
					b.struck()
				BlockEffects.burst(self, at, GOLD, 12, 4.5, 0.05, 0.15, true)
				BlockEffects.sound(self, at, CombatSfx.pick("strike"), -4.0)
			"glance":
				if b != null and b.kind == Rimewarden.GIANT:
					_teach("ice")
				if b is GledeBody:
					_teach("glede_%d" % int(sync.waves.get("wave", 0)))
				if b != null and b.kind == Borer.KIND:
					_teach("borer_%d" % int(sync.waves.get("wave", 0)))
				if b != null and b.kind in [CrystalFight.WARDEN, CrystalFight.SQUALL, CrystalFight.CLAWBACK, Salvor.CLAMP]:
					_teach(b.kind)
				BlockEffects.burst(self, at, Color(0.8, 0.75, 1.0), 6, 3.0, 0.035, 0.1, true)
				BlockEffects.sound(self, at, CombatSfx.pick("glance"), -4.0)
			"block", "broken", "parry":
				BlockEffects.burst(self, at + Vector3(0, 1.0, 0), GOLD, 26 if e[0] == "parry" else 12, 5.0, 0.05, 0.3, true)
				BlockEffects.sound(self, at, CombatSfx.pick(e[0]), -1.0)
			"erupt":
				BlockEffects.burst(self, at + Vector3(0, 0.4, 0), SandBody.SAND, 90, 11.0, 0.16, 0.7)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 4.0).pitch_scale = 0.9
			"smoulder":
				_add_ring(at, DeepFoes.BURSTS, DeepFoes.SMOULDERS, false)
				BlockEffects.burst(self, at + Vector3(0, 0.3, 0), DeepBody.HEAT, 30, 2.0, 0.09, 1.1, true)
				_teach("smoulder")
			"flare":
				BlockEffects.burst(self, at + Vector3(0, 0.4, 0), DeepBody.HEAT, 80, 10.0, 0.16, 0.6, true)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 1.0).pitch_scale = 1.3
			"bared":
				BlockEffects.burst(self, at + Vector3(0, 0.3, 0), SandBody.SAND, 50, 5.0, 0.12, 1.0)
				BlockEffects.sound(self, at, CombatSfx.pick("step"), 4.0)
			"melt":
				BlockEffects.burst(self, at, SandBody.PALE, 24, 1.6, 0.09, 1.0)
				BlockEffects.sound(self, at, CombatSfx.pick("step"), 0.0).pitch_scale = 1.5
			"shatter":
				BlockEffects.burst(self, at, FrostBody.ICE if b is RimeBody else BorerBody.LAMPLIGHT if b is BorerBody and b.kind == Borer.LAMP else BorerBody.BRASS if b is BorerBody else SandBody.color_of(b.kind) if b != null and b.kind in SandFoes.KINDS else DeepBody.color_of(b.kind) if b != null and b.kind in DeepFoes.KINDS else FrostBody.color_of(b.kind) if b != null and b.kind in FrostFoes.KINDS else StormBody.color_of(b.kind) if b != null else CrystalBody.EDGE, 26, 5.5, 0.12, 0.35)
				BlockEffects.burst(self, at, GOLD, 16, 4.0, 0.05, 0.25, true)
				BlockEffects.sound(self, at, CombatSfx.pick("shatter"), 0.0)
				if b != null and b.kind == Rimewarden.GIANT:
					BlockEffects.burst(self, at, FrostBody.ICE, 200, 15.0, 0.34, 1.0)
					BlockEffects.burst(self, at, FrostBody.SNOW, 160, 12.0, 0.2, 1.0)
					BlockEffects.sound(self, at, CombatSfx.pick("crack"), 8.0)
				if b != null and b.kind == Borer.KIND:
					BlockEffects.burst(self, at, BorerBody.BRASS, 160, 15.0, 0.3, 1.0)
					BlockEffects.burst(self, at, SalvorBody.FIRE, 120, 13.0, 0.18, 1.0, true)
					BlockEffects.sound(self, at, CombatSfx.pick("boom"), 8.0)
				if b is GledeBody:
					BlockEffects.burst(self, at, GOLD, 200, 16.0, 0.14, 1.0, true)
					BlockEffects.burst(self, at, SalvorBody.FIRE, 120, 12.0, 0.2, 1.0, true)
					BlockEffects.sound(self, at, CombatSfx.pick("crack"), 8.0)
				if b != null and b.kind == NightGlass.KIND:
					BlockEffects.burst(self, at, GOLD, 220, 17.0, 0.14, 1.0, true)
					BlockEffects.burst(self, at, CrystalBody.EDGE, 120, 13.0, 0.26, 1.0)
					BlockEffects.sound(self, at, CombatSfx.pick("crack"), 6.0)
					_say("ui.combat.great_won")
			"arrow", "missed":
				_end_arrow(e[1], at, e[0] == "arrow")


func _end_arrow(id: int, at: Vector3, sticks: bool) -> void:
	if not _arrows.has(id):
		return
	var a: Dictionary = _arrows[id]
	_arrows.erase(id)
	var n: Node3D = a.node
	if not sticks:
		n.queue_free()
		return
	n.position = at - (a.vel as Vector3).normalized() * 0.5
	_stuck.append([n, LightWeapons.num("bow", "glows")])
	if _stuck.size() > STUCK_MOST:
		(_stuck.pop_front()[0] as Node3D).queue_free()
	BlockEffects.sound(self, at, CombatSfx.pick("stick"), -8.0)
