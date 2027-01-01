class_name HandView
extends Node3D
## S6-18: the player's own arm and what it holds, in front of the camera. While digging it swings in time with it
## (BlockInteractor.swing), so that the last blow lands as the block breaks; each blow knocks chips, crumbs or sparks out of
## the block. It also tells this player's PlayerController what it holds and whether it swings, for the others.
##
## All of it is small and close to the eye, which looks the same as larger and further away but never reaches into a wall.

const SCALE := 0.34
const PLACE := Vector3(0.5, -0.4, -0.76)
## The elbow, out of sight below on the right: the arm always comes from there.
const ELBOW := Vector3(0.72, -1.25, 0.1)
## How the tool leans at rest, and how far a swing turns it from there each way (radians).
const LEAN := Vector3(-0.32, 0.42, -0.1)
## A bucket hangs level under the hand, which is held higher for that (S21-1).
const BUCKET_LEAN := Vector3(0.12, 0.3, 0.0)
const BUCKET_UP := Vector3(-0.03, 0.2, -0.16)
const RAISE := 0.62
const STRIKE := 0.72
## S7-22: where the hand is while eating: just under the mouth.
const AT_MOUTH := Vector3(0.1, -0.3, -0.6)
## One swing when nothing is being dug (seconds).
const ONE_SWING := 0.3
const CHIPS := 9
## A faint light of its own in the dark, so that the hand and what it holds never go pure black. Only things on LAYER take it.
const LAYER := 1 << 19
const OWN_LIGHT := 0.35

var player: PlayerController
var interactor: BlockInteractor
var tool := HeldTool.new()
var _arm := Node3D.new()
var _light := OmniLight3D.new()
var _word := "?"
var _single := -1.0  # 0..1 through one swing, or -1
var _turn := 0.0     # where the swing is: 1 raised, -1 landed, 0 at rest
var _up := 0.0       # 0..1: how far a newly taken thing has come into view
var _bob := 0.0
var _eat := 0.0      # 0..1: how far the hand is up at the mouth
var _nod := 0.0
## S22-2: with a weapon of light: how far a strong swing is gathered, the bow drawn, the shield up (0..1).
var _charge := 0.0
var _draw := 0.0
var _guard := 0.0
var _shield: HeldTool
var _string: Array[MeshInstance3D] = []
var _nock: MeshInstance3D


func setup(p: PlayerController, p_interactor: BlockInteractor) -> void:
	player = p
	interactor = p_interactor
	interactor.struck.connect(_on_struck)
	interactor.fanned.connect(_on_fanned)
	interactor.tapped.connect(swing_once)
	interactor.bitten.connect(_on_bitten)


func _ready() -> void:
	scale = Vector3.ONE * SCALE
	add_child(tool)
	add_child(_arm)
	_light.light_cull_mask = LAYER
	_light.light_color = Color(0.78, 0.84, 1.0)
	_light.light_specular = 0.0
	_light.omni_range = 3.0
	_light.position = Vector3(-1.2, 1.6, 2.0)  # over the shoulder
	_light.light_energy = 0.0
	add_child(_light)
	_dress()
	MultiplayerManager.people_changed.connect(_dress)


## The sleeve and hand of the look this player chose.
func _dress() -> void:
	for c in _arm.get_children():
		c.free()
	var id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var who: Dictionary = MultiplayerManager.people.get(id, {})
	var look: Array[int] = PlayerLook.for_id(str(id))
	if who.has("look"):
		look.assign(who.look)
	var c := PlayerLook.colors(look)
	_arm.add_child(PersonFigure.forearm(c))
	_plain(_arm)


## How strong the hand's own light is with this much light around (Environment.ambient_light_energy).
static func own_light(ambient: float) -> float:
	return OWN_LIGHT * (1.0 - smoothstep(0.2, 0.7, ambient))


## No shadows from what only this player sees; and the hand's own light falls on it.
func _plain(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(c as GeometryInstance3D).layers = 1 | LAYER
		_plain(c)


## S22-2: what the hands do with a weapon of light: `charge` and `draw` 0..1, is the shield up, and what it can still take (0..1).
func fight(charge: float, draw: float, guard: bool, power: float, delta: float) -> void:
	_charge = charge
	_draw = lerpf(_draw, draw, 1.0 - exp(-delta * (30.0 if draw <= 0.0 else 18.0)))
	_guard = move_toward(_guard, 1.0 if guard else 0.0, delta * 9.0)
	if _shield == null and guard:
		_shield = HeldTool.new()
		get_parent().add_child(_shield)
		_shield.scale = Vector3.ONE * SCALE * 0.95
		_shield.show_word(LightWeapons.SHIELD)
		_plain(_shield)
	if _shield != null:
		var u := smoothstep(0.0, 1.0, _guard)
		_shield.visible = _guard > 0.01 and visible
		_shield.position = Vector3(-0.42, -0.95, -0.7).lerp(Vector3(-0.27, -0.33, -0.86), u) * SCALE + Vector3(0, (power - 1.0) * 0.03 * u, 0)
		_shield.rotation = Vector3(-0.1, 0.25, 0.3).lerp(Vector3(0.05, 0.3, 0.1), u)


## The bow's string, and the arrow on it.
func _string_bow() -> void:
	var bow := tool.item == LightWeapons.BOW
	if _nock == null:
		if not bow:
			return
		_nock = CombatView.make_arrow()
		add_child(_nock)
		for i in 2:
			var s := MeshInstance3D.new()
			var m := BoxMesh.new()
			m.size = Vector3(0.0035, 1.0, 0.0035)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(1.0, 0.95, 0.8)
			m.material = mat
			s.mesh = m
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(s)
			_string.append(s)
	var back := Vector3(0, 0, HeldTool.BOW_TIP.z + 0.42 * _draw)
	for i in 2:
		_string[i].visible = bow
		var tip := HeldTool.BOW_TIP * Vector3(1, 1 - 2 * i, 1)
		_string[i].position = (tip + back) / 2.0
		_string[i].basis = Basis(Quaternion(Vector3.UP, (tip - back).normalized())) * Basis.from_scale(Vector3(1, tip.distance_to(back), 1))
	_nock.visible = bow and _draw > 0.03
	_nock.position = back + Vector3(0.035, 0, 0)
	_nock.rotation = Vector3(-PI / 2.0, 0, 0)


## One swing: something was placed, a plant picked, a gloomwisp driven off.
func swing_once() -> void:
	if _single < 0.0 or _single > 0.6:
		_single = 0.35  # (from nearly raised: it answers at once)


## S13-1: nothing in the hand for now, whatever the hotbar says.
var put_away := false
## S27-3: may the player here fight while they ride (CombatView)?
var rides_free: Callable


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		swing_once()


func _process(delta: float) -> void:
	if player == null or interactor == null:
		return
	var at_work := not (put_away or player.sleeping or (player.riding and interactor.selected_item() != Fishing.ROD and not (rides_free.is_valid() and bool(rides_free.call()))) or player.gliding or player.diving or player.dazed or player.held_still)
	visible = at_work and player.looking < 0.2 and player.sees_from_eyes()  # (S8-15: from outside it is the figure that holds it)
	var env := get_world_3d().environment
	_light.light_energy = own_light(env.ambient_light_energy) if env != null else 0.0
	var item := interactor.selected_item()
	var word := HeldTool.word(item, not interactor.inventory.enchantments(interactor.selected).is_empty() if interactor.inventory != null else false)
	if item == Grapple.ITEM and player.hook != Vector3.ZERO:  # (S25-1: it is out there, at the end of the rope)
		word = ""
	if word != _word:
		_word = word
		tool.show_word(word)
		_plain(tool)
		_up = 0.0
		player.held = word if tool.item != "" else ""
	if put_away:
		player.held = ""
		_word = "-"  # (shown again afterwards)
	_up = move_toward(_up, 1.0, delta * 5.0)
	if _single >= 0.0:
		_single += delta / ONE_SWING
		if _single >= 1.0:
			_single = -1.0
	var at := interactor.swing if interactor.swing >= 0.0 else _single
	player.digging = at >= 0.0 and at_work
	var want := HeldTool.swing(at) if at >= 0.0 else _charge * 1.15
	_turn = lerpf(_turn, want, 1.0 - exp(-delta * (38.0 if at >= 0.0 else 12.0)))
	var eats := interactor.eating >= 0.0 and at_work
	player.eating = eats
	_eat = move_toward(_eat, 1.0 if eats else 0.0, delta * 6.0)
	var at_food := interactor.eating * Meals.eat_seconds(tool.item) if eats else 0.0
	_nod = Meals.nod(tool.item, at_food) if eats else 0.0
	tool.scale = Vector3.ONE * lerpf(tool.scale.x, Meals.left(tool.item, at_food) if eats else 1.0, 1.0 - exp(-delta * 18.0))  # (less of it with each bite)
	_string_bow()
	pose(_turn, smoothstep(0.0, 1.0, _up), _walk_bob(delta), smoothstep(0.0, 1.0, _eat))


## Puts the arm where it belongs: `turn` as in HeldTool.swing, `up` 0..1 into view, `bob` for walking, `eat` 0..1 up at the mouth.
func pose(turn: float, up: float, bob: Vector3, eat: float = 0.0) -> void:
	var raised := maxf(turn, 0.0)
	var landed := maxf(-turn, 0.0)
	var hand := PLACE + Vector3(0, (up - 1.0) * 0.5, 0) + bob + Vector3(0.02, 0.02, -0.14) * raised + Vector3(-0.3, 0.06, -0.14) * landed
	var hangs := Bucket.is_bucket(tool.item)
	if hangs:
		hand += BUCKET_UP
	var bow := tool.item == LightWeapons.BOW
	if bow:
		hand = hand.lerp(Vector3(0.16, -0.16, -0.92), _draw)
	if eat > 0.0:  # up to the mouth, and a nod towards it with each bite
		hand = hand.lerp(AT_MOUTH + Vector3(0, _nod * (0.02 if player != null and player.comfort else 0.06), 0), eat)
	position = hand * SCALE
	var lean := BUCKET_LEAN if hangs else Vector3(-0.1, 0.35, -0.35).lerp(Vector3(-0.2, 0.1, -0.12), _draw) if bow else LEAN if HeldTool.has_shape(tool.item) else Vector3(0.0, 0.25, 0.0)
	rotation = Vector3(lean.x + raised * RAISE - landed * STRIKE, lean.y, lean.z + landed * 0.18) + Vector3(0.2 + _nod * (0.35 if Meals.is_drink(tool.item) else 0.1), -0.1, 0.12) * eat
	var up_arm := (hand - ELBOW).normalized()
	var side := up_arm.cross(Vector3.BACK).normalized()
	_arm.basis = Basis.from_euler(rotation).inverse() * Basis(side, up_arm, side.cross(up_arm))


## The arm sways a little with each step (not in comfort view).
func _walk_bob(delta: float) -> Vector3:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if player.comfort or not player.is_on_floor() or speed < 0.5:
		_bob = move_toward(_bob, roundf(_bob / PI) * PI, delta * 6.0)
	else:
		_bob += delta * minf(speed, 8.0) * 1.5
	return Vector3(sin(_bob) * 0.018, -absf(sin(_bob)) * 0.022, 0.0)


## S7-22: a bite, a chew or a swallow, and crumbs with a bite.
func _on_bitten(food: String, how: String) -> void:
	var cam := interactor.camera.global_transform
	bite_effects(interactor.controller, cam * Vector3(0.05, -0.16, -0.5), food, how, -9.0)


## One of Meals.moments (`how`) of `food` at `at`, seen and heard.
static func bite_effects(parent: Node, at: Vector3, food: String, how: String, loud: float) -> void:
	BlockEffects.sound(parent, at, EatingSfx.pick(how, Meals.feel(food)), loud)
	if how == "bite":
		BlockEffects.burst(parent, at, Meals.look(food).color, 6, 0.9, 0.018, 0.03)


## S27-1: loose sand or snow flies up under the palm fan, and away.
func _on_fanned(cell: Vector3i, id: int) -> void:
	var ahead := -interactor.camera.global_basis.z
	var color: Color = BlockLibrary.COLORS.get(id, Color(0.9, 0.8, 0.6))
	var at := Vector3(cell) + Vector3(0.5, 0.8, 0.5)
	var p := BlockEffects.burst(interactor.controller, at, color.lightened(0.2), 16, 5.5, 0.07, 0.9)
	p.direction = (Vector3(ahead.x, 0, ahead.z).normalized() + Vector3.UP * 0.7).normalized()
	BlockEffects.sound(interactor.controller, at, BlockSfx.pick("break", id), -14.0)


## A blow landed on block `id` in `cell`: chips of wood, crumbs of earth, or sparks from stone, and a soft knock.
func _on_struck(cell: Vector3i, id: int) -> void:
	var eye := interactor.camera.global_position
	var ahead := -interactor.camera.global_basis.z
	var hit: Variant = AABB(Vector3(cell), Vector3.ONE).grow(0.02).intersects_segment(eye, eye + ahead * (BlockInteractor.REACH + 1.0))
	var at: Vector3 = hit if hit is Vector3 else Vector3(cell) + Vector3.ONE * 0.5
	var color: Color = BlockLibrary.COLORS.get(id, Color(0.6, 0.6, 0.6))
	color.a = 1.0
	var kind: String = interactor.digging.entry(id)[1] if interactor.digging != null else ""
	var world := interactor.controller
	var out := (Vector3.UP * 0.6 - ahead).normalized()  # back towards whoever struck
	at -= ahead * 0.08
	BlockEffects.burst(world, at, color.lightened(0.25), CHIPS, 2.6, 0.065, 0.05).direction = out
	if kind == "pick" and interactor.digging.fits(id, interactor.selected_item()):
		BlockEffects.burst(world, at, Color(1.0, 0.82, 0.4), 7, 4.0, 0.03, 0.03, true).direction = out
	BlockEffects.sound(world, at, BlockSfx.pick("place", id), -13.0)
