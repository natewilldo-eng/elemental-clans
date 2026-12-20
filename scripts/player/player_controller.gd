extends CharacterBody3D
## First-person player: WASD to move, mouse to look, Space to jump, Esc to free the mouse
## (click to capture it again).
##
## In multiplayer each peer has one Player node named after its peer id; that peer is its
## authority and moves it, and the MultiplayerSynchronizer copies position and look to the others.
## Copies of other players (remote) only show a body: no camera, input, physics or terrain loading.
##
## Until the terrain below has collision, the player hovers in place instead of falling through
## the world (Voxel Tools builds chunks over several frames after the scene starts).

const WALK_SPEED := 5.0
const JUMP_VELOCITY := 6.5
const MOUSE_SENSITIVITY := 0.0025
## How far below the player to look for ground before gravity is allowed to start.
const GROUND_PROBE := 64.0

## Key bindings, registered at startup so the input map lives next to the code that uses it.
const ACTIONS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"jump": KEY_SPACE,
}

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## True until ground with collision exists under the spawn point.
var waiting_for_ground := true
## Where respawn() puts the player. The world sets it at spawn.
var spawn_point := Vector3.ZERO
## Falling below this height (e.g. after digging through the bottom of the world) respawns.
var void_y := -80.0

@onready var head: Node3D = $Head


## Adds the player's actions to the InputMap unless they already exist (e.g. from project settings).
static func ensure_input_actions() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = ACTIONS[action]
		InputMap.action_add_event(action, ev)


func _enter_tree() -> void:
	# Spawned players are named after their peer id (see PlayerSpawner). A player placed in a scene
	# by hand keeps the default authority (the host), which is right for single player.
	if name.is_valid_int():
		set_multiplayer_authority(name.to_int())


func _ready() -> void:
	if not is_local():
		_become_remote()
		return
	ensure_input_actions()
	$Body.visible = false  # the camera sits inside it
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## True for the player this peer controls.
func is_local() -> bool:
	return is_multiplayer_authority()


## Strips what only the controlling peer needs and gives the body a per-player colour.
func _become_remote() -> void:
	set_process_unhandled_input(false)
	set_physics_process(false)
	$Head/Camera3D.current = false
	$VoxelViewer.queue_free()
	var mat: StandardMaterial3D = $Body.get_surface_override_material(0).duplicate()
	mat.albedo_color = Color.from_hsv(float(absi(hash(name)) % 360) / 360.0, 0.55, 0.9)
	$Body.set_surface_override_material(0, mat)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -PI / 2 + 0.01, PI / 2 - 0.01)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Puts the player back at spawn_point, standing still, waiting for ground as at startup.
func respawn() -> void:
	global_position = spawn_point
	velocity = Vector3.ZERO
	waiting_for_ground = true


## Respawns the player if they have fallen out of the world. Returns true if it did.
func check_out_of_world() -> bool:
	if global_position.y >= void_y:
		return false
	respawn()
	return true


func _physics_process(delta: float) -> void:
	if check_out_of_world():
		return
	if waiting_for_ground:
		waiting_for_ground = not _ground_below()
		return

	# Typing in a text field (e.g. the debug console) must not walk or jump.
	var typing := get_viewport().gui_get_focus_owner() != null
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump") and not typing:
		velocity.y = JUMP_VELOCITY

	var input := Vector2.ZERO if typing else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	move_and_slide()


func _ground_below() -> bool:
	var from := global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_PROBE)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
