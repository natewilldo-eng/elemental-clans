class_name PetBody
extends CharacterBody3D
## A pet you see. On the HOST it moves with physics, as PetBrain orders (PetSync passes the orders
## on). On clients it only shows the pose the host sends, smoothed. Built from boxes in code, shaped
## and coloured by its PetSpecies (data/pets): fur and chest colours, ears, tail and size, with legs
## that trot and a tail that sways. Biscuit is a `cat`.
##
## Players pass through it (it is on its own collision layer) and it never blocks a path.

## Emitted on the host when the cat lands after a fall, with the height fallen (blocks).
signal landed(height: float)

const GRAVITY := 20.0
const TURN_SPEED := 8.0
## S4-1: a pet walks up onto anything this high or lower (a bed, a cat bed) and hops only onto
## higher things (full blocks).
const STEP_HEIGHT := 0.55
const STEP_FORWARD := 0.15
const PET_LAYER := 1 << 3
## S4-6: swimming. In water a pet paddles at this share of its speed, floats up to the surface, and
## pushed against a bank it climbs out. How far around it looks for a shore.
const SWIM_SCALE := 0.6
const FLOAT_SPEED := 1.5
const EXIT_SPEED := 6.5
const SHORE_SEARCH := 16
## Its boxes are not drawn beyond this many blocks (S4-7: dozens of creatures made of many small
## boxes were most of what the game drew; far away they are a few pixels anyway).
const DRAW_DISTANCE := 56.0

var host_mode := true
## What kind of animal it is (set in setup; a cat if never set).
var species: PetSpecies = PetSpecies.new()
## Which of its species' coats it wears (PetSpecies.coat).
var coat := 0
## "walk", "idle", "sit", "lie", "curl" (asleep in a cat bed) or "away" (see PetBrain.decide).
var pose := "idle"

var _voxel_tool: VoxelTool
var _visual: Node3D
var _body: MeshInstance3D
var _head: Node3D
var _legs: Array[MeshInstance3D] = []
var _leg_rest: Array[Vector3] = []  # each hip's standing position
var _tail: Node3D
var _ears: Array[MeshInstance3D] = []
var _glow: StandardMaterial3D
var _glow_left := 0.0
var _anim := 0.0
var _speed := 0.0
var _air_top := 0.0
var _was_on_floor := true
var _blocked := false
var _push := Vector3.ZERO  # a gust's push along the ground, fading (ElementSync)
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _has_net := false


## Call before adding to the tree. `terrain` lets the host wait for ground to load (null: never wait).
## `p_species`: its kind (null: a cat).
func setup(p_host_mode: bool, terrain: VoxelTerrain, p_species: PetSpecies = null, p_coat: int = 0) -> void:
	host_mode = p_host_mode
	if p_species != null:
		species = p_species
	coat = p_coat
	if terrain != null:
		_voxel_tool = terrain.get_voxel_tool()
		_voxel_tool.channel = VoxelBuffer.CHANNEL_TYPE


func _ready() -> void:
	collision_layer = PET_LAYER
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var h: float = build().height
	box.size = Vector3(0.36, h, 0.36) * species.size
	shape.shape = box
	shape.position.y = h / 2.0 * species.size
	add_child(shape)
	_build_visual()
	set_physics_process(host_mode)


## HOST. A gust nudges the cat: `impulse` along the ground fades as it slides; its upward part hops it.
func nudge(impulse: Vector3) -> void:
	_push = Vector3(impulse.x, 0, impulse.z)
	if is_on_floor():
		velocity.y = impulse.y


## Standing still on the ground, a body looks at its footing only this often (seconds), not every tick:
## most creatures are at rest most of the time.
const REST_CHECK := 0.25
## Further from the camera than this it is not drawn (_box), so its pose is left as it is.
const ANIMATE_WITHIN := 60.0
var _rest_left := 0.0


## HOST. Carries out one PetBrain.decide() order.
func move_step(order: Dictionary, delta: float) -> void:
	pose = order.pose
	visible = pose != "away"
	if order.teleport != null:
		global_position = order.teleport
		velocity = Vector3.ZERO
		_air_top = global_position.y
		spirit_glow()
	if order.get("place") is Vector3:
		global_position = order.place  # hopping into its bed
		velocity = Vector3.ZERO
		_air_top = global_position.y
	if _at_rest(order):
		_rest_left -= delta
		if _rest_left > 0.0:
			_speed = 0.0
			_blocked = false
			return
		_rest_left = REST_CHECK
	else:
		_rest_left = 0.0
	if pose == "away" or not _ground_ready():
		velocity = Vector3.ZERO
		return
	_unstick()
	var want := Vector3.ZERO
	if order.target != null:
		var to: Vector3 = order.target - global_position
		to.y = 0.0
		if to.length() > 0.05:
			want = to.normalized() * float(order.speed)
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(TURN_SPEED * delta, 0.0, 1.0))
	velocity.x = want.x + _push.x
	velocity.z = want.z + _push.z
	_push = _push.move_toward(Vector3.ZERO, ElementSync.PUSH_DECAY * delta)
	var swimming := in_water()
	if swimming:
		velocity.x *= SWIM_SCALE
		velocity.z *= SWIM_SCALE
		# Float up to the surface (its back just under it); climb out where it meets a bank.
		velocity.y = move_toward(velocity.y, FLOAT_SPEED if _water_at(0.45) else -0.5, 10.0 * delta)
		if _blocked or (is_on_wall() and want != Vector3.ZERO):
			velocity.y = EXIT_SPEED
		_air_top = global_position.y  # falling into water never hurts
	elif is_on_floor():
		if _blocked:
			velocity.y = species.jump_velocity  # hop up a block (a cat's 7 clears 1.2 blocks)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var stepped := false
	if want != Vector3.ZERO and is_on_floor() and is_on_wall() and velocity.y <= 0.0:
		stepped = StepUp.try(self, want * delta, STEP_HEIGHT, STEP_FORWARD) > 0.0
	_speed = Vector2(velocity.x, velocity.z).length()
	# Trying to walk but hardly moving (a step, a wall): hop on the next frame.
	_blocked = not stepped and want != Vector3.ZERO and (is_on_floor() or swimming) and (is_on_wall() or _speed < want.length() * SWIM_SCALE * 0.5)
	# Fall height for PetBrain.on_landed(): from the highest point since leaving the ground.
	if is_on_floor():
		if not _was_on_floor:
			landed.emit(_air_top - global_position.y)
		_air_top = global_position.y
	else:
		_air_top = maxf(_air_top, global_position.y)
	_was_on_floor = is_on_floor()


## True if nothing is moving this body: no order to go anywhere, on the ground, not pushed or falling.
func _at_rest(order: Dictionary) -> bool:
	return order.target == null and order.teleport == null and not order.get("place") is Vector3 and pose != "away" \
		and _push == Vector3.ZERO and is_on_floor() and velocity.length_squared() < 0.0001


## S4-6: true if the pet's body (a little above its feet) is in water.
func in_water() -> bool:
	return _water_at(0.15)


func _water_at(height: float) -> bool:
	return _voxel_tool != null and BlockLibrary.is_water(_voxel_tool.get_voxel(Vector3i((global_position + Vector3(0, height, 0)).floor())))


## S4-6: true if the column at `pos` has water at the height of `pos` (or just under it): somewhere a
## creature should not wander to.
func water_at(pos: Vector3) -> bool:
	if _voxel_tool == null:
		return false
	var cell := Vector3i(pos.floor())
	return BlockLibrary.is_water(_voxel_tool.get_voxel(cell)) or BlockLibrary.is_water(_voxel_tool.get_voxel(cell + Vector3i.DOWN))


## S4-6: a dry spot to swim to, within SHORE_SEARCH blocks: where dry ground meets the water near the
## surface, the one nearest `toward` (its person) if given, else the nearest. Null if none is found.
func shore_toward(toward: Variant = null) -> Variant:
	if _voxel_tool == null:
		return null
	var here := Vector3i(global_position.floor())
	var best: Variant = null
	var best_d := INF
	for dz in range(-SHORE_SEARCH, SHORE_SEARCH + 1, 2):
		for dx in range(-SHORE_SEARCH, SHORE_SEARCH + 1, 2):
			for dy in range(-1, 4):
				var c := here + Vector3i(dx, dy, dz)
				var under := _voxel_tool.get_voxel(c + Vector3i.DOWN)
				if not _is_solid(under) or _voxel_tool.get_voxel(c) != TerrainGenerator.AIR \
						or _voxel_tool.get_voxel(c + Vector3i.UP) != TerrainGenerator.AIR:
					continue
				var spot := Vector3(c) + Vector3(0.5, 0.0, 0.5)
				var d := spot.distance_to(global_position)
				if toward is Vector3:
					d = d * 0.5 + spot.distance_to(toward)
				if d < best_d:
					best_d = d
					best = spot
				break
	return best


## CLIENT. The host's latest pose; drawn smoothly in _process.
func show_pose(pos: Vector3, yaw: float, p_pose: String, speed: float) -> void:
	if not _has_net or pos.distance_to(global_position) > 6.0:
		global_position = pos  # first sight, or a teleport: jump straight there
		rotation.y = yaw
	if p_pose != "away" and pose == "away":
		spirit_glow()
	_net_pos = pos
	_net_yaw = yaw
	_has_net = true
	pose = p_pose
	_speed = speed
	visible = pose != "away"


## A soft light that fades over a few seconds: the cat has come home.
func spirit_glow() -> void:
	_glow_left = 3.0


func _process(delta: float) -> void:
	if not host_mode and _has_net:
		global_position = global_position.lerp(_net_pos, clampf(12.0 * delta, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(12.0 * delta, 0.0, 1.0))
	if _glow_left > 0.0 or not _far_from_camera():
		_animate(delta)


func _far_from_camera() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_squared_to(global_position) > ANIMATE_WITHIN * ANIMATE_WITHIN


## Inside a solid block (it fell in before the ground's collision loaded, or someone built on it),
## or down inside a bed or lantern (it arrived before the bed's collision loaded, and physics does not
## push it back up): step up onto the top of it.
func _unstick() -> void:
	if _voxel_tool == null:
		return
	var cell := Vector3i(global_position.floor())
	var top := small_top(_voxel_tool.get_voxel(cell), global_position - Vector3(cell))
	if top > 0.0:
		global_position.y = cell.y + top + 0.01
		velocity.y = 0.0
		_air_top = global_position.y
		return
	var lifted := false
	for i in 64:
		if not _is_solid(_voxel_tool.get_voxel(cell)):
			break
		cell.y += 1
		lifted = true
	if lifted:
		global_position.y = cell.y + 0.01
		velocity.y = 0.0
		_air_top = global_position.y


## If `local` (a position inside a cell, 0..1) is down inside one of block `id`'s boxes (a bed, a
## lantern, a slab or stair: BlockLibrary.boxes), the height of that box's top in the cell; else 0.
static func small_top(id: int, local: Vector3) -> float:
	var top := 0.0
	for box in BlockLibrary.boxes(id):
		if local.y >= box.end.y - 0.02 or local.x < box.position.x or local.x > box.end.x \
				or local.z < box.position.z or local.z > box.end.z:
			continue
		top = maxf(top, box.end.y)
	return top


## Whether the cat cannot stand inside block `id` (water, torches, plants, beds, lanterns, slabs, stairs, doors and
## the like it can: they fill only part of their cell).
static func _is_solid(id: int) -> bool:
	return not BlockLibrary.walk_through(id) and BlockLibrary.boxes(id).is_empty()

func _ground_ready() -> bool:
	if _voxel_tool == null:
		return true
	return _voxel_tool.is_area_editable(AABB(global_position - Vector3(1, 3, 1), Vector3(2, 4, 2)))


## Body proportions for each PetSpecies.build (blocks, before species.size): body box and its centre,
## head box and where it sits standing, leg length and width, the hips' x and z (front, back),
## muzzle box, where the tail starts, and the collision box height.
const BUILDS := {
	"slim": {"body": Vector3(0.26, 0.2, 0.46), "body_y": 0.26, "head": Vector3(0.22, 0.18, 0.18), "head_at": Vector3(0, 0.36, -0.27),
		"leg": 0.17, "leg_w": 0.07, "hip_x": 0.08, "hip_z": Vector2(-0.17, 0.19), "muzzle": Vector3(0.1, 0.06, 0.04),
		"tail_at": Vector3(0, 0.32, 0.25), "height": 0.42},
	"round": {"body": Vector3(0.34, 0.28, 0.38), "body_y": 0.24, "head": Vector3(0.24, 0.2, 0.18), "head_at": Vector3(0, 0.36, -0.23),
		"leg": 0.1, "leg_w": 0.08, "hip_x": 0.1, "hip_z": Vector2(-0.12, 0.12), "muzzle": Vector3(0.08, 0.04, 0.03),
		"tail_at": Vector3(0, 0.28, 0.2), "height": 0.44},
	"compact": {"body": Vector3(0.2, 0.2, 0.32), "body_y": 0.21, "head": Vector3(0.18, 0.16, 0.17), "head_at": Vector3(0, 0.34, -0.19),
		"leg": 0.11, "leg_w": 0.06, "hip_x": 0.06, "hip_z": Vector2(-0.11, 0.12), "muzzle": Vector3(0.08, 0.05, 0.04),
		"tail_at": Vector3(0, 0.24, 0.17), "height": 0.4},
	"sturdy": {"body": Vector3(0.3, 0.24, 0.56), "body_y": 0.35, "head": Vector3(0.22, 0.2, 0.2), "head_at": Vector3(0, 0.5, -0.34),
		"leg": 0.24, "leg_w": 0.08, "hip_x": 0.1, "hip_z": Vector2(-0.2, 0.22), "muzzle": Vector3(0.12, 0.09, 0.12),
		"tail_at": Vector3(0, 0.43, 0.3), "height": 0.6},
}

## How bright night-glowing species shine at full night (PetSpecies.glow).
const NIGHT_GLOW := 0.3
## 0 by day, 1 at night: set by the world from the time of day; night-glowing species shine with it.
static var night := 0.0


## How much it is night at `hour`: 0 from 7:00 to 18:00, 1 from 20:00 to 5:00, easing between.
static func night_from_hour(hour: float) -> float:
	if hour >= 20.0 or hour <= 5.0:
		return 1.0
	if hour >= 18.0:
		return (hour - 18.0) / 2.0
	if hour < 7.0:
		return (7.0 - hour) / 2.0
	return 0.0


## This body's proportions (BUILDS).
func build() -> Dictionary:
	return BUILDS.get(species.build, BUILDS.slim)


func _animate(delta: float) -> void:
	var b := build()
	_anim += delta * (4.0 + _speed * 2.0)
	var walking := pose == "walk" and _speed > 0.3
	var sitting := pose == "sit"
	var leg_len: float = b.leg
	for i in _legs.size():
		var phase := 0.0 if i % 3 == 0 else PI  # diagonal pairs move together
		if species.gait == "hop":
			phase = 0.0 if i < 2 else 0.6  # front pair, then back pair, together
		var leg := _legs[i]
		leg.visible = pose != "lie" and pose != "curl"
		leg.position = _leg_rest[i]
		leg.scale = Vector3.ONE
		leg.rotation.x = sin(_anim + phase) * 0.6 if walking else 0.0
		if sitting and i < 2:
			# Front legs: straight and planted, reaching up to the raised chest.
			leg.position = _leg_rest[i] + Vector3(0, leg_len * 0.76, -0.03)
			leg.scale = Vector3(1, 1.75, 1)
		elif sitting:
			# Back legs: folded forward under the haunches, flat on the ground.
			leg.position = Vector3(_leg_rest[i].x * 1.4, leg_len * 0.3, _leg_rest[i].z * 0.6)
			leg.rotation.x = 1.45
	var tail_at: Vector3 = b.tail_at
	if pose == "curl":
		# Curled up: the tail wrapped round its front, nearly still.
		_tail.position = Vector3(0.14, 0.04, tail_at.z * 0.5)
		_tail.rotation = Vector3(0.0, 2.4, sin(_anim * 0.2) * 0.03)
	elif sitting:
		# Tail: flat on the ground, curled round beside it towards its front paws.
		_tail.position = Vector3(0.12, 0.02, tail_at.z * 0.8)
		_tail.rotation = Vector3(0.7, 2.75, sin(_anim * 0.3) * 0.05)
	else:
		_tail.position = tail_at
		var wag := 0.15 if walking else 0.35
		if species.temperament == "playful" and not walking:
			wag = 0.6  # a happy wag
		_tail.rotation = Vector3(0, 0, sin(_anim * (1.4 if species.temperament == "playful" else 0.5)) * wag)
	var head_at: Vector3 = b.head_at
	_visual.rotation.z = 0.0
	_head.rotation.y = 0.0
	match pose:
		"sit":
			_visual.position.y = 0.0
			_body.rotation.x = 0.55  # sitting up on its haunches
			_head.position = head_at + Vector3(0, 0.14, 0.07)
		"lie":
			_visual.position.y = -(leg_len - 0.03) * species.size
			_body.rotation.x = 0.0
			_head.position = head_at + Vector3(0, -0.06, 0)
		"curl":
			_visual.position.y = -(leg_len - 0.03) * species.size
			_body.rotation.x = 0.0
			_head.position = head_at + Vector3(0.06, -0.1, -0.02)  # tucked down onto its paws
			_head.rotation.y = 0.5
		_:
			_body.rotation.x = 0.0
			_head.position = head_at
			_visual.position.y = 0.0
			if walking and species.gait == "hop":
				_visual.position.y = absf(sin(_anim * 0.5)) * 0.18 * species.size  # bounding along
				_body.rotation.x = -cos(_anim * 0.5) * 0.25
			elif walking and species.gait == "waddle":
				_visual.rotation.z = sin(_anim * 0.5) * 0.12  # rolling side to side
			elif not walking and pose == "idle":
				_head.rotation.y = sin(_anim * 0.15) * 0.35  # looking about
	for e: MeshInstance3D in _ears:
		var twitch := sin(_anim * 0.9 + e.position.x * 40.0)
		e.rotation.x = (twitch * 0.15 if twitch > 0.85 else 0.0) + (0.25 if species.ears == "long" else 0.0)
	if _glow_left > 0.0:
		_glow_left -= delta
		_glow.emission = Color(1.0, 0.9, 0.6)
		_glow.emission_energy_multiplier = maxf(_glow_left, 0.0) * 1.5
	elif species.glows:
		_glow.emission = species.glow_color
		_glow.emission_energy_multiplier = night * NIGHT_GLOW * (0.85 + 0.15 * sin(_anim * 0.2))
	else:
		_glow.emission_energy_multiplier = 0.0


func _build_visual() -> void:
	var b := build()
	_visual = Node3D.new()
	add_child(_visual)
	_visual.scale = Vector3.ONE * species.size
	var fur := StandardMaterial3D.new()
	var colors := species.coat(coat)
	fur.albedo_color = colors.fur
	_glow = fur
	fur.emission_enabled = true
	fur.emission = Color(1.0, 0.9, 0.6)
	fur.emission_energy_multiplier = 0.0
	var cream := StandardMaterial3D.new()
	cream.albedo_color = colors.chest
	var dark := StandardMaterial3D.new()
	dark.albedo_color = colors.eyes
	var pink := StandardMaterial3D.new()
	pink.albedo_color = species.nose

	var body_size: Vector3 = b.body
	_body = _box(body_size, fur, Vector3(0, b.body_y, 0.02))
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_visual.add_child(_body)
	var chest := _box(Vector3(body_size.x * 0.77, body_size.y * 0.6, 0.05), cream, Vector3(0, -body_size.y * 0.1, -body_size.z / 2.0 + 0.01))
	_body.add_child(chest)
	if species.mane:
		# A fluffy ruff over the shoulders and up the neck.
		_body.add_child(_box(Vector3(body_size.x * 1.18, body_size.y * 1.12, body_size.z * 0.34), cream, Vector3(0, 0.03, -body_size.z * 0.3)))
		_body.add_child(_box(Vector3(body_size.x * 0.5, 0.06, body_size.z * 0.5), cream, Vector3(0, body_size.y / 2.0 + 0.04, -body_size.z * 0.1)))
	if species.build == "round":
		# A soft mossy tuft on its back.
		_body.add_child(_box(Vector3(body_size.x * 0.6, 0.06, body_size.z * 0.5), cream, Vector3(0, body_size.y / 2.0 + 0.02, 0.02)))
	_head = Node3D.new()
	_head.position = b.head_at
	_visual.add_child(_head)
	var head: Vector3 = b.head
	var muzzle: Vector3 = b.muzzle
	_head.add_child(_box(head, fur, Vector3.ZERO))
	var muzzle_z := -head.z / 2.0 - muzzle.z / 2.0 + 0.01
	_head.add_child(_box(muzzle, cream, Vector3(0, -head.y * 0.22, muzzle_z)))
	_head.add_child(_box(Vector3(0.03, 0.025, 0.02), pink, Vector3(0, -head.y * 0.22 + muzzle.y * 0.4, muzzle_z - muzzle.z / 2.0 - 0.002)))  # nose
	for side in [-1.0, 1.0]:
		var x: float = side * head.x * 0.25
		_head.add_child(_box(Vector3(0.035, 0.035, 0.02), dark, Vector3(x, head.y * 0.17, -head.z / 2.0 - 0.002)))  # eyes
		var ear := _ear(side * head.x * 0.25, head, fur)
		_ears.append(ear)
		_head.add_child(ear)
	var leg_len: float = b.leg
	var leg_w: float = b.leg_w
	var hip_z: Vector2 = b.hip_z
	for p in [Vector3(-b.hip_x, leg_len - 0.01, hip_z.x), Vector3(b.hip_x, leg_len - 0.01, hip_z.x),
			Vector3(-b.hip_x, leg_len - 0.01, hip_z.y), Vector3(b.hip_x, leg_len - 0.01, hip_z.y)]:
		var leg := _box(Vector3(leg_w, leg_len, leg_w), fur, Vector3(0, -leg_len / 2.0, 0))
		var hip := MeshInstance3D.new()  # the leg swings about its top
		hip.position = p
		_leg_rest.append(p)
		hip.add_child(leg)
		_visual.add_child(hip)
		_legs.append(hip)
		leg.add_child(_box(Vector3(leg_w + 0.005, 0.03, leg_w + 0.01), cream, Vector3(0, -leg_len / 2.0, -0.005)))  # paws
	_tail = Node3D.new()
	_tail.position = b.tail_at
	_visual.add_child(_tail)
	_tail.add_child(_tail_mesh(fur))


## One ear at `x` (left or right of a head of size `head`), in the species' shape.
func _ear(x: float, head: Vector3, fur: Material) -> MeshInstance3D:
	var top := head.y / 2.0
	match species.ears:
		"floppy":
			# Hanging down beside the head.
			var e := _box(Vector3(0.04, 0.12, 0.07), fur, Vector3(x * 2.1, top - 0.08, 0.0))
			e.rotation.z = signf(x) * 0.25
			return e
		"round":
			return _box(Vector3(0.06, 0.05, 0.03), fur, Vector3(x * 1.5, top + 0.02, 0.0))
		"long":
			# Tall, upright and leaning back a little: they twitch now and then.
			return _box(Vector3(0.045, 0.2, 0.025), fur, Vector3(x * 1.1, top + 0.09, 0.02))
		"horns":
			# A short horn curving back, with a small ear poking out sideways beneath it.
			var horn_mat := StandardMaterial3D.new()
			horn_mat.albedo_color = species.horn_color
			var h := _box(Vector3(0.035, 0.11, 0.035), horn_mat, Vector3(x * 1.2, top + 0.045, 0.02))
			h.rotation.x = 0.55
			h.add_child(_box(Vector3(0.03, 0.06, 0.03), horn_mat, Vector3(0, 0.06, 0.025)))  # the tip, curving further back
			h.get_child(0).rotation.x = 0.5
			var ear := _box(Vector3(0.07, 0.03, 0.04), fur, Vector3(signf(x) * 0.05, -0.06, 0.0))
			ear.rotation.z = signf(x) * -0.3
			h.add_child(ear)
			return h
	return _box(Vector3(0.06, 0.07, 0.03), fur, Vector3(x * 1.4, top + 0.03, 0.0))  # pointed


## The tail, in the species' shape. It starts at the rump and rises up behind (a negative tilt
## about x lifts the far end).
func _tail_mesh(fur: Material) -> MeshInstance3D:
	var t: MeshInstance3D
	match species.tail:
		"short":
			t = _box(Vector3(0.05, 0.05, 0.12), fur, Vector3(0, 0.04, 0.05))
		"bushy":
			t = _box(Vector3(0.1, 0.1, 0.28), fur, Vector3(0, 0.09, 0.11))
		"puff":
			t = _box(Vector3(0.09, 0.09, 0.08), fur, Vector3(0, 0.0, 0.03))
			t.rotation.x = 0.0
			return t
		_:
			t = _box(Vector3(0.05, 0.05, 0.3), fur, Vector3(0, 0.097, 0.115))
	t.rotation.x = -0.7
	return t


static func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.visibility_range_end = DRAW_DISTANCE
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # only the body casts one (see _build_visual)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m
