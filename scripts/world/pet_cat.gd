class_name PetCat
extends CharacterBody3D
## The cat you see. On the HOST it moves with physics, as PetBrain orders (PetSync passes the
## orders on). On clients it only shows the pose the host sends, smoothed. Built from boxes in code:
## a ginger cat with a cream chest, legs that trot, and a tail that sways.
##
## Players pass through it (it is on its own collision layer) and it never blocks a path.

## Emitted on the host when the cat lands after a fall, with the height fallen (blocks).
signal landed(height: float)

const GRAVITY := 20.0
## Clears a one-block step: 7² / (2 × 20) ≈ 1.2 blocks.
const JUMP_VELOCITY := 7.0
const TURN_SPEED := 8.0
const PET_LAYER := 1 << 3

var host_mode := true
## "walk", "idle", "sit", "lie" or "away" (see PetBrain.decide).
var pose := "idle"

var _voxel_tool: VoxelTool
var _visual: Node3D
var _body: MeshInstance3D
var _head: Node3D
var _legs: Array[MeshInstance3D] = []
var _leg_rest: Array[Vector3] = []  # each hip's standing position
var _tail: Node3D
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
func setup(p_host_mode: bool, terrain: VoxelTerrain) -> void:
	host_mode = p_host_mode
	if terrain != null:
		_voxel_tool = terrain.get_voxel_tool()
		_voxel_tool.channel = VoxelBuffer.CHANNEL_TYPE


func _ready() -> void:
	collision_layer = PET_LAYER
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.36, 0.42, 0.36)
	shape.shape = box
	shape.position.y = 0.21
	add_child(shape)
	_build_visual()
	set_physics_process(host_mode)


## HOST. A gust nudges the cat: `impulse` along the ground fades as it slides; its upward part hops it.
func nudge(impulse: Vector3) -> void:
	_push = Vector3(impulse.x, 0, impulse.z)
	if is_on_floor():
		velocity.y = impulse.y


## HOST. Carries out one PetBrain.decide() order.
func move_step(order: Dictionary, delta: float) -> void:
	pose = order.pose
	visible = pose != "away"
	if order.teleport != null:
		global_position = order.teleport
		velocity = Vector3.ZERO
		_air_top = global_position.y
		spirit_glow()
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
	if is_on_floor():
		if _blocked:
			velocity.y = JUMP_VELOCITY  # hop up a block
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	_speed = Vector2(velocity.x, velocity.z).length()
	# Trying to walk but hardly moving (a step, a wall): hop on the next frame.
	_blocked = want != Vector3.ZERO and is_on_floor() and (is_on_wall() or _speed < want.length() * 0.5)
	# Fall height for PetBrain.on_landed(): from the highest point since leaving the ground.
	if is_on_floor():
		if not _was_on_floor:
			landed.emit(_air_top - global_position.y)
		_air_top = global_position.y
	else:
		_air_top = maxf(_air_top, global_position.y)
	_was_on_floor = is_on_floor()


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
	_animate(delta)


## Inside a solid block (it fell in before the ground's collision loaded, or someone built on it):
## step up onto the top of it.
func _unstick() -> void:
	if _voxel_tool == null:
		return
	var cell := Vector3i(global_position.floor())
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


## Whether the cat cannot stand inside block `id` (plants, beds and lanterns it can).
static func _is_solid(id: int) -> bool:
	return id != TerrainGenerator.AIR and not id in BlockLibrary.PLANTS and not BlockLibrary.SMALL.has(id)

func _ground_ready() -> bool:
	if _voxel_tool == null:
		return true
	return _voxel_tool.is_area_editable(AABB(global_position - Vector3(1, 3, 1), Vector3(2, 4, 2)))


func _animate(delta: float) -> void:
	_anim += delta * (4.0 + _speed * 2.0)
	var walking := pose == "walk" and _speed > 0.3
	var sitting := pose == "sit"
	for i in _legs.size():
		var phase := 0.0 if i % 3 == 0 else PI  # diagonal pairs move together
		var leg := _legs[i]
		leg.visible = pose != "lie"
		leg.position = _leg_rest[i]
		leg.scale = Vector3.ONE
		leg.rotation.x = sin(_anim + phase) * 0.6 if walking else 0.0
		if sitting and i < 2:
			# Front legs: straight and planted, reaching up to the raised chest.
			leg.position = _leg_rest[i] + Vector3(0, 0.13, -0.03)
			leg.scale = Vector3(1, 1.75, 1)
		elif sitting:
			# Back legs: folded forward under the haunches, flat on the ground.
			leg.position = Vector3(_leg_rest[i].x * 1.4, 0.05, 0.12)
			leg.rotation.x = 1.45
	if sitting:
		# Tail: flat on the ground, curled round beside the cat towards its front paws.
		_tail.position = Vector3(0.12, 0.02, 0.2)
		_tail.rotation = Vector3(0.7, 2.75, sin(_anim * 0.3) * 0.05)
	else:
		_tail.position = Vector3(0, 0.32, 0.25)
		_tail.rotation = Vector3(0, 0, sin(_anim * 0.5) * (0.15 if walking else 0.35))
	match pose:
		"sit":
			_visual.position.y = 0.0
			_body.rotation.x = 0.55  # sitting up on its haunches
			_head.position = Vector3(0, 0.5, -0.2)
		"lie":
			_visual.position.y = -0.14
			_body.rotation.x = 0.0
			_head.position = Vector3(0, 0.3, -0.27)
		_:
			_visual.position.y = 0.0
			_body.rotation.x = 0.0
			_head.position = Vector3(0, 0.36, -0.27)
	if _glow_left > 0.0:
		_glow_left -= delta
		_glow.emission_energy_multiplier = maxf(_glow_left, 0.0) * 1.5
	else:
		_glow.emission_energy_multiplier = 0.0


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.86, 0.5, 0.22)  # ginger
	_glow = fur
	fur.emission_enabled = true
	fur.emission = Color(1.0, 0.9, 0.6)
	fur.emission_energy_multiplier = 0.0
	var cream := StandardMaterial3D.new()
	cream.albedo_color = Color(0.96, 0.88, 0.74)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.15, 0.12, 0.1)
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.9, 0.55, 0.55)

	_body = _box(Vector3(0.26, 0.2, 0.46), fur, Vector3(0, 0.26, 0.02))
	_visual.add_child(_body)
	var chest := _box(Vector3(0.2, 0.12, 0.05), cream, Vector3(0, -0.02, -0.22))
	_body.add_child(chest)
	_head = Node3D.new()
	_visual.add_child(_head)
	_head.add_child(_box(Vector3(0.22, 0.18, 0.18), fur, Vector3.ZERO))
	_head.add_child(_box(Vector3(0.1, 0.06, 0.04), cream, Vector3(0, -0.04, -0.1)))  # muzzle
	_head.add_child(_box(Vector3(0.03, 0.025, 0.02), pink, Vector3(0, -0.015, -0.122)))  # nose
	for x in [-0.055, 0.055]:
		_head.add_child(_box(Vector3(0.035, 0.035, 0.02), dark, Vector3(x, 0.03, -0.092)))  # eyes
		_head.add_child(_box(Vector3(0.06, 0.07, 0.03), fur, Vector3(x * 1.4, 0.12, 0.0)))  # ears
	for p in [Vector3(-0.08, 0.16, -0.17), Vector3(0.08, 0.16, -0.17), Vector3(-0.08, 0.16, 0.19), Vector3(0.08, 0.16, 0.19)]:
		var leg := _box(Vector3(0.07, 0.17, 0.07), fur, Vector3(0, -0.085, 0))
		var hip := MeshInstance3D.new()  # the leg swings about its top
		hip.position = p
		_leg_rest.append(p)
		hip.add_child(leg)
		_visual.add_child(hip)
		_legs.append(hip)
		leg.add_child(_box(Vector3(0.075, 0.03, 0.08), cream, Vector3(0, -0.085, -0.005)))  # paws
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.32, 0.25)
	_visual.add_child(_tail)
	# Starts at the rump and rises up behind (a negative tilt about x lifts the far end).
	var tail := _box(Vector3(0.05, 0.05, 0.3), fur, Vector3(0, 0.097, 0.115))
	tail.rotation.x = -0.7
	_tail.add_child(tail)


static func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m
