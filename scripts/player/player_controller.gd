class_name PlayerController
extends CharacterBody3D
## The player, seen through their own eyes or from outside (F5, ViewCamera): WASD to move, Shift (or W tapped twice quickly) to sprint, mouse to look, Space
## to jump, Esc to free the
## mouse (click to capture it again).
##
## Holding the Breeze Fan (Air), hold Space while falling to glide: a slow, gentle descent that
## every player sees (the synced `gliding` flag spreads a leaf kite overhead). A gust from someone
## else's fan nudges the player along (push()).
##
## With an updraft from the Updraft Charm (ElementSync, S3-10), holding the fan and Space lifts the
## player: they fly. Without Space, or holding something else, they sink slowly. When it ends they
## drift gently down to the ground (floating_down).
##
## In bed (S3-11, SleepSync) the player lies still on the bed with the view low; moving or jumping
## gets up (wants_to_get_up).
##
## Falls never hurt. A big fall ends in a soft landing: a short stagger (slower for a moment), the
## camera dips and recovers, and a puff of dust and a thud that every player sees and hears.
##
## Comfort view (S3-18, GameSettings.COMFORT_VIEW): the camera only moves when you move it. No sprint
## zoom, no landing dip or stagger, and lying down cuts straight to the pillow view instead of easing
## there. The field of view (GameSettings.FIELD_OF_VIEW) is the player's choice either way.
##
## In multiplayer each peer has one Player node named after its peer id; that peer is its
## authority and moves it, and the MultiplayerSynchronizer copies position and look to the others.
## Copies of other players (remote) only show a body: no camera, input, physics or terrain loading.
##
## Until the terrain below has collision, the player hovers in place instead of falling through
## the world (Voxel Tools builds chunks over several frames after the scene starts).

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
## The group every player is in, on every peer.
const PLAYERS := &"players"
## Two players nearer than INSIDE (blocks, across) are in each other; from APART on they are not any more.
const INSIDE := 0.6
const APART := 0.75
const BODY_HEIGHT := 1.6
## About 1.5 m at the top: over one block, never two (walls of two keep things out; S3-13).
const JUMP_VELOCITY := 5.4
## Landing faster than this (about a 6-block drop) is a "big fall" with a soft landing.
const SOFT_LANDING_SPEED := 11.0
## Landing speed at which the soft landing is strongest (about a 25-block drop).
const HARD_LANDING_SPEED := 22.0
## Movement speed is multiplied by this while staggering.
const STAGGER_SPEED_SCALE := 0.35
## S4-1: landing faster than this (about a 2.5-block drop) dips the view a little, no stagger. Below
## it nothing happens; from SOFT_LANDING_SPEED the full soft landing takes over.
const SMALL_LANDING_SPEED := 7.0
## The deepest small-landing dip, in metres.
const SMALL_DIP := 0.08
## S4-1: walking up onto anything this high or lower (a bed, a cat bed, later slabs and stairs)
## needs no jump. Full blocks (1.0) still do.
const STEP_HEIGHT := 0.55
## How far onto a step the check reaches, so the round bottom of the body stands on it.
const STEP_FORWARD := 0.25
## How fast the view catches up after a step up, in metres per second (the body moves at once).
const STEP_EASE_SPEED := 3.0
## S4-1: a jump still counts this many seconds after walking off an edge.
const COYOTE_SECONDS := 0.12
## S4-1: just walked off something low with ground at most STEP_HEIGHT below: drop onto it at once
## at this speed instead of rolling slowly over the edge (the body is round at the bottom).
const STEP_DOWN_SPEED := 6.0
## S4-2: climbing a ladder: up while walking into it or holding Space, else a slow slide down.
const CLIMB_SPEED := 3.0
const LADDER_SLIDE_SPEED := 1.5
## S4-6: water. Wading (feet in water) slows you; deeper (chest in water) you swim: Space rises, else
## a gentle sink. Pushing against a bank while holding Space climbs out. S12-2: sprinting swims fast, where
## you look: down dives, up comes back, level stays level. How long you can stay under is Breath's.
const WADE_SPEED_SCALE := 0.6
const SWIM_SPEED := 3.0
const SWIM_FAST := 6.0
## S12-3: walking or jumping off something at least this high over water (blocks) turns into a dive, head first. A diver goes deeper than
## somebody who only falls in: the water slows them less.
const DIVE_DROP := 3.0
const DIVE_FARTHEST := 64
const DIVE_DRAG := 8.0
## At the surface looking up or a little down stays at the surface; further down than this (radians) dives.
const DIVE_PITCH := 0.35
const SWIM_RISE_SPEED := 2.5
const SWIM_SINK_SPEED := 0.8
## How quickly the vertical speed eases to swimming speed (m/s per second): falling in is soft.
const WATER_DRAG := 12.0
const WATER_EXIT_SPEED := 6.0
## Heights above the feet: water here means wading (feet) or swimming (chest).
const WADE_HEIGHT := 0.2
const SWIM_HEIGHT := 1.2
## The view tint under water (blue-green; steady, no wobble).
const UNDERWATER_TINT := Color(0.08, 0.32, 0.38, 0.45)
const CAMERA_FOV := 80.0
## How much wider the view gets while sprinting (not in comfort view).
const SPRINT_FOV_EXTRA := 6.0
## A second W press within this many milliseconds of the first starts a sprint until W is let go.
const DOUBLE_TAP_MSEC := 300
const MOUSE_SENSITIVITY := 0.0025
## Through a spyglass.
const GLASS_FOV := 11.0
## Gliding: the fastest fall (m/s) and the speed over the ground.
const GLIDE_FALL_SPEED := 2.5
const GLIDE_SPEED := 7.0
const GLIDE_START_SPEED := 4.0
## Flying on an updraft: rising speed, gentlest sink, speed over the ground, and the highest point.
const FLY_RISE_SPEED := 5.0
const FLOAT_FALL_SPEED := 2.0
const FLY_SPEED := 8.0
const FLY_CEILING := 160.0
## How far below the player to look for ground before gravity is allowed to start.
const GROUND_PROBE := 64.0
## Inside solid blocks this long: lifted out.
const BURIED_SECONDS := 0.4

## Key bindings, registered at startup so the input map lives next to the code that uses it.
const ACTIONS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"jump": KEY_SPACE,
	"sprint": KEY_SHIFT,
}

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## True until ground with collision exists under the spawn point.
var waiting_for_ground := true
## Where respawn() puts the player. The world sets it at spawn.
var spawn_point := Vector3.ZERO
## Which way the player faces after (re)spawning (radians about Y; 0 looks along -Z).
var spawn_yaw := 0.0
## Falling below this height (e.g. after digging through the bottom of the world) respawns.
var void_y := -80.0
## Seconds of stagger left after a soft landing (0 = none).
var stagger := 0.0
## S22-6: Callable(at: Vector3) -> float: how high (y) the lift of light under `at` carries, -INF without one (LightWorks.lift_top).
var lift: Callable
## How fast it does.
var lift_speed := LightWorks.RISE
## Callable() -> bool: true while this player holds something to glide with (the world sets it).
var can_glide: Callable
## True while gliding. Synced to every peer (player.tscn), which shows the kite.
var gliding := false:
	set(v):
		gliding = v
		if _kite != null:
			_kite.visible = v
## A gust's push along the ground (m/s); it fades at ElementSync.PUSH_DECAY.
var push_velocity := Vector3.ZERO
## S24-2: how the water goes where they are (TideSync, every frame): it carries them while they swim.
var stream := Vector3.ZERO
## S24-4: they hold on to a bellfin, which pulls them (FinSync): always fast, and this much faster than anybody swims.
var towed := false
const TOW := 1.75
## S25-4: how high the back is that they ride on (RideSync sets it on every peer), 0 on foot. A rider is faster, goes up a whole block without a jump,
## climbs snow, ice and rock of the cold land, slides on no ice, wades through no snow, and lands softer.
var astride := 0.0:
	set(v):
		if v != astride:
			astride = v
			_fit_shape()
## S27-4: what it is at home on (PetSpecies.rides): "snow", with claws for walls of ice, or "sand", on long legs that leap far and wade;
## S28-5: or "rock": it climbs stone and giant mushrooms, and swims fast.
var mount := "snow"
## They sit behind a rider (RideSync moves them).
var pillion := false
const RIDE_SAND := 1.25
const RIDE_LEAP := 8.4
const RIDE_SPEED := 7.0
const RIDE_FAST := 11.5
## On snow it is at home.
const RIDE_SNOW := 1.2
const RIDE_JUMP := 7.0
const RIDE_STEP := 1.05
const RIDE_CLIMB := 4.2
const RIDE_SWIM := 4.2
const RIDE_SWIM_FAST := 8.5
const RIDE_SLIDE := 3.0
## How fast it gets going and turns (m/s per second): it is heavy.
const RIDE_GRIP := 26.0
## A landing counts as this much of its speed.
const RIDE_SOFT := 0.55
## From the back up to where the hips of somebody standing on the ground would be.
const HIPS := 0.82
var _claws := false  # it climbs a wall now
## S12-3: on the way down into water, head first. Synced to every peer, which shows it (PlayerBody).
var diving := false
var _plunge := false  # (just dived in, and still going down)
## True while this player has an updraft (set by the host, via set_updraft()).
var updraft_on := false
## Seconds of updraft left, counting down here for the timer (the host decides when it ends).
var updraft_left := 0.0
## True after an updraft ends in the air, until the player is on the ground again.
var floating_down := false
## True while sprinting from a double tap of W (until W is let go).
var tap_sprint := false
var _last_forward_press := -100000
## True while lying in a bed (lie_down() / stand_up()).
## True while lying in a bed (S3-11, S3-17). Synced to every peer (player.tscn), which lays the body
## down along the bed.
var sleeping := false:
	set(v):
		sleeping = v
		_lay_body(v)
## S5-14: true while sitting in the jeep: JeepSync moves this player, who only looks about (and steers).
var riding := false
## True on every peer while this player has a seat in the jeep (JeepSync): the body sits (PlayerBody).
var seated := false
## S6-8: true on every peer while this player sits on a chair (SeatSync), which keeps them there like the jeep does.
var on_chair := false
## How much lower the eyes are on a chair.
const CHAIR_DIP := 0.4
## True while the break screen is up (S3-15): no walking, jumping or looking about.
## Synced to every peer: the host lets nothing hurt them meanwhile, and nobody waits for them to go to bed.
var held_still := false
## S6-18: what is in this player's hand (HeldTool.word), and whether they are swinging it. Synced to every peer (player.tscn),
## which shows it on their body.
var held := ""
var digging := false
## S7-22: eating what is in the hand (synced, for the others to see).
var eating := false
## S22-2: what the hands do with a weapon of light ("guard", "draw" or ""), and whether crystal armour is worn (synced).
var stance := ""
var armored := false
## S24-1: a diving helmet on, under water (BreathWatch). Synced.
var helmeted := false
## S25-1: where the hook of their grappling hook is (Grapple), ZERO without one. Synced, for the others to see (RopeLine).
var hook := Vector3.ZERO
## S25-2: the wind that pushes them now (FrostSync), for whoever hangs on a rope.
var gust := Vector3.ZERO
## S25-3: things that are no blocks but hold a hook, and may move or fall (RimeSync). Callable(eye, way) -> {key, point, normal} or {}; Callable(key) -> where
## it is now, or null; Callable(key, hands) -> where one climbs onto, or null.
var more_holds: Callable
var hold_at: Callable
var hold_onto: Callable
var _hit: Dictionary = {}  # what it was thrown at, or holds in
var _hook_flies := 0.0     # blocks still to fly
var _hangs := false        # it holds
var _rope := 0.0           # how long the rope is
var _over: Array = []      # climbing over an edge: [from, onto, how far (0..1)]
var _line: RopeLine
## S25-1: how they slide on, over ice or after letting go of a rope (across), and whether they are in the air with it.
var _slides := Vector2.ZERO
var _flung := false
## How fast one changes the way one goes (m/s per second) on old ice, on glass ice, and in the air.
const GRIP_ICE := 11.0
const GRIP_GLASS := 5.0
const GRIP_AIR := 5.0
## S9-3: waving, cheering, dancing or pointing (Emotes; "" when not). Synced, for the others to see. _emote_left: seconds.
var emote := ""
var _emote_left := 0.0
var _emotes_done := ""
## S4-15: true while dazed after running out of hearts: no walking or jumping.
var dazed := false
## S4-15: walking speed scale in the dark mist (DarkMist.speed_scale); 1 outside it.
var mist_slow := 1.0
## S7-5: walking speed scale from what this player ate (Meals.speed); 1 without.
var meal_speed := 1.0
## S7-20: walking speed scale of an empty stomach (HungerSync.speed); 1 otherwise.
var hunger_slow := 1.0

## The player pressed a movement key or jump while in bed: they want to get up.
signal wants_to_get_up
## Every landing, with how fast the player was falling (m/s, down). S4-15: high falls cost hearts.
signal landed(fall_speed: float)
## S25-1: their grappling hook "holds", "slips" off glass ice, or finds nothing in reach ("far").
signal hook_told(what: String)

var _buried := 0.0      # seconds with the feet and head inside solid blocks
var _passing: Array = []  # the players this one is let through (_pass_through_others)
var _fall_speed := 0.0  # downward speed in the last airborne frame
var _was_on_floor := true
var _dip := 0.0         # how far the camera is pushed down by a landing
var _step_ease := 0.0   # how far the view still trails below the head after a step up
var _since_floor := 0.0 # seconds since the player last stood on the floor
var _jumped := false    # jumped since last on the floor (no second jump in the grace time)
## Callable(cell: Vector3i) -> int: the block at a cell (the world gives BuildingController.block_at).
## Optional: without it there are no ladders to climb.
var block_at: Callable
## True while on a ladder (S4-2).
var climbing := false
## S4-6: 0 out of water, 1 wading, 2 swimming; set each physics frame.
var water := 0
var _tint: ColorRect
## Comfort view: no camera motion the player did not make (S3-18). Read from GameSettings.
var comfort := false
## The field of view in degrees. Read from GameSettings.
var base_fov := CAMERA_FOV
## S14-2: Callable() -> bool: they look through a spyglass; and how far it is up at the eye (0 to 1).
var looks_through: Callable
var looking := 0.0
var _kite: Node3D
## S8-15: the outside views (F5); null for other players.
var view: ViewCamera
@onready var head: Node3D = $Head
@onready var _head_height: float = $Head.position.y
@onready var _camera: Camera3D = $Head/Camera3D


## 0 for an ordinary landing, otherwise 0..1: how big a fall landing at `fall_speed` (m/s, down) was.
## True if a jump pressed now leaves the ground: standing on it, or within COYOTE_SECONDS of walking
## off an edge without having jumped since.
static func can_jump(on_floor: bool, since_floor: float, jumped: bool) -> bool:
	return on_floor or (not jumped and since_floor <= COYOTE_SECONDS)


## How far a landing at `fall_speed` dips the view when it is not a soft landing (0 for most).
static func small_dip(fall_speed: float) -> float:
	if fall_speed < SMALL_LANDING_SPEED or fall_speed >= SOFT_LANDING_SPEED:
		return 0.0
	return SMALL_DIP * (0.4 + 0.6 * (fall_speed - SMALL_LANDING_SPEED) / (SOFT_LANDING_SPEED - SMALL_LANDING_SPEED))


static func landing_strength(fall_speed: float) -> float:
	if fall_speed < SOFT_LANDING_SPEED:
		return 0.0
	return clampf((fall_speed - SOFT_LANDING_SPEED) / (HARD_LANDING_SPEED - SOFT_LANDING_SPEED), 0.0, 1.0) * 0.8 + 0.2


## True if a player in this state glides: in the air, holding Space and a glider, and falling (a
## glide starts once the fall is faster than GLIDE_START_SPEED, so an ordinary jump stays a jump).
static func should_glide(on_floor: bool, velocity_y: float, holding_jump: bool, has_glider: bool, already: bool = false) -> bool:
	if on_floor or not holding_jump or not has_glider:
		return false
	return velocity_y < -GLIDE_START_SPEED or (already and velocity_y < 0.0)


## The upward speed while flying or floating down: rise at FLY_RISE_SPEED holding Space and the
## fan on an updraft; otherwise never sink faster than FLOAT_FALL_SPEED. Other players: unchanged.
static func flight_velocity_y(velocity_y: float, holding_jump: bool, has_fan: bool, on_updraft: bool,
		floating: bool, height: float) -> float:
	if on_updraft and has_fan and holding_jump:
		return FLY_RISE_SPEED if height < FLY_CEILING else 0.0
	if on_updraft or floating:
		return maxf(velocity_y, -FLOAT_FALL_SPEED)
	return velocity_y


## S25-4: how much higher the rider is than on foot.
func lifted() -> float:
	return maxf(astride - HIPS + 0.1, 0.0) if astride > 0.0 else 0.0


## A rider is taller, and a little wider.
func _fit_shape() -> void:
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null:
		return
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42 if astride > 0.0 else 0.35
	capsule.height = 1.75 + lifted()
	shape.shape = capsule
	shape.position.y = capsule.height / 2.0


## How much faster a beast goes on `under`. One that leaps keeps its speed in the air.
func _at_home_on(under: int) -> float:
	if mount == "sand":
		_sure = under in [TerrainGenerator.SAND, TerrainGenerator.SHELL_SAND, TerrainGenerator.SANDSTONE] if is_on_floor() else _sure
		return RIDE_SAND if _sure else 1.0
	if mount == "rock":
		return 1.0
	return RIDE_SNOW if under in [TerrainGenerator.SNOW, TerrainGenerator.SOFT_SNOW] else 1.0


var _sure := false


## S25-4: whether claws hold in what is before them along `dir`: the snow, ice and rock of the cold land, and any other snow.
func _claws_hold(dir: Vector3) -> bool:
	if mount == "sand":
		return false
	if not block_at.is_valid() or dir == Vector3.ZERO:
		return false
	for up: float in [0.1, 1.0, 1.9]:
		var there := int(block_at.call(Vector3i((global_position + dir * 0.75 + Vector3(0, up, 0)).floor())))
		if clawed(there) if mount == "snow" else gripped(there):
			return true
	return false


static func clawed(id: int) -> bool:
	return id in [TerrainGenerator.SNOW, TerrainGenerator.SOFT_SNOW, TerrainGenerator.BLUE_ICE, TerrainGenerator.GLASS_ICE, TerrainGenerator.FROST_STONE]


## S28-5: what the soft feet of a lanternewt hold on to: rock, soil and all that grows from it below, but nothing that is built of planks or glass.
static func gripped(id: int) -> bool:
	return id >= TerrainGenerator.DEEP_STONE and id <= TerrainGenerator.GILLS or id >= TerrainGenerator.RING_CRYSTAL and id <= TerrainGenerator.CARVED_DEEP and id != TerrainGenerator.EMBER_FLOW \
		or id in [TerrainGenerator.STONE, TerrainGenerator.DIRT, TerrainGenerator.GRASS, TerrainGenerator.MOSS, TerrainGenerator.COAL_ORE, TerrainGenerator.IRON_ORE, TerrainGenerator.SEA_STONE]


## Lies down on a bed: still, at `at` (SleepSync.lie_point), along `toward_feet` (from the pillow
## to the foot of the bed). The view eases down onto the pillow, looking along the bed and up a little.
func lie_down(at: Vector3, toward_feet: Vector3 = Vector3.ZERO) -> void:
	sleeping = true
	global_position = at
	velocity = Vector3.ZERO
	push_velocity = Vector3.ZERO
	toward_feet.y = 0.0
	if toward_feet.length() > 0.01:
		rotation.y = atan2(-toward_feet.x, -toward_feet.z)  # facing the foot of the bed


## Where the view rests while lying down (Head's local position): over the pillow.
const PILLOW_VIEW := Vector3(0, 0.35, 0.75)
## Looking up a little from the pillow.
const PILLOW_PITCH := 0.45


## Lays the body down along local Z (head end at +Z, the pillow) or stands it up.
func _lay_body(lying: bool) -> void:
	var body := get_node_or_null("Body") as Node3D
	var shape := get_node_or_null("CollisionShape3D") as Node3D
	for n: Node3D in [body, shape]:
		if n == null:
			continue
		n.rotation = Vector3(PI / 2, 0, 0) if lying else Vector3.ZERO
		n.position = Vector3(0, 0.3, 0.05) if lying else Vector3(0, 0.875, 0)


## Gets out of bed (nothing happens if not in bed).
func stand_up() -> void:
	sleeping = false
	if head != null:
		head.position = Vector3(0, _head_height, 0)
		head.rotation.x = 0.0


## S5-14: sits in the jeep, which faces `yaw`. Looking about stays free.
func start_riding(yaw: float) -> void:
	riding = true
	rotation.y = yaw
	velocity = Vector3.ZERO
	push_velocity = Vector3.ZERO
	gliding = false
	floating_down = false
	stagger = 0.0


## Gets out of the jeep, standing at `at`.
func stop_riding(at: Vector3) -> void:
	riding = false
	global_position = at
	velocity = Vector3.ZERO
	_fall_speed = 0.0
	_was_on_floor = true
	waiting_for_ground = true  # (never through land that has not loaded yet)


## What the driver presses: [throttle (-1..1, 1 forwards), steer (-1..1, 1 right), brake (Space)]. Nothing
## while typing, on the break screen or with a screen open.
func drive_keys() -> Array:
	if held_still or dazed or get_viewport().gui_get_focus_owner() != null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return [0.0, 0.0, false]
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return [-signf(v.y) if absf(v.y) > 0.1 else 0.0, signf(v.x) if absf(v.x) > 0.1 else 0.0, Input.is_action_pressed("jump")]


## What the pilot presses (S20-4): [throttle (-1..1), steer (-1..1, 1 right), climb (-1..1: Shift, Space)]. Nothing as for drive_keys().
func fly_keys() -> Array:
	var keys := drive_keys()
	if held_still or dazed or get_viewport().gui_get_focus_owner() != null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return [0.0, 0.0, 0.0]
	return [keys[0], keys[1], (1.0 if keys[2] else 0.0) - (1.0 if Input.is_action_pressed("sprint") else 0.0)]


## The host started (`seconds` > 0) or ended (0) this player's updraft. Ending it in the air lets
## them drift down gently.
func set_updraft(seconds: float) -> void:
	if seconds > 0.0:
		updraft_on = true
		updraft_left = seconds
		floating_down = false
	else:
		floating_down = updraft_on and not is_on_floor()
		updraft_on = false
		updraft_left = 0.0


## W (move_forward) went down at `now_msec`: a second press soon after the first starts a sprint.
func forward_pressed(now_msec: int) -> void:
	tap_sprint = now_msec - _last_forward_press <= DOUBLE_TAP_MSEC
	_last_forward_press = now_msec


## W was let go: a double-tap sprint ends.
func forward_released() -> void:
	tap_sprint = false


## The field of view to ease towards: `base` (wider while sprinting, unless in comfort view).
static func target_fov(base: float, sprinting: bool, staggering: bool, p_comfort: bool) -> float:
	return base + SPRINT_FOV_EXTRA if sprinting and not staggering and not p_comfort else base


## Reads the comfort view and field of view settings and applies them at once.
func apply_view_settings() -> void:
	comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	base_fov = GameSettings.get_float(GameSettings.FIELD_OF_VIEW, GameSettings.FOV_MIN, GameSettings.FOV_MAX)
	if _camera != null:
		_camera.fov = base_fov


## Raises the spyglass to the eye or takes it down. True while the view is its business.
func look_through(delta: float) -> bool:
	var up: bool = looks_through.is_valid() and looks_through.call() and not sleeping and not dazed
	if not up and looking <= 0.0:
		return false
	looking = move_toward(looking, 1.0 if up else 0.0, delta * 5.0)
	_camera.fov = lerpf(base_fov, GLASS_FOV, smoothstep(0.0, 1.0, looking))
	return true


## Ground speed for the given state.
static func move_speed(sprinting: bool, staggering: bool) -> float:
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	return speed * STAGGER_SPEED_SCALE if staggering else speed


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
	add_to_group(PLAYERS)
	_kite = _make_kite()
	add_child(_kite)
	if DisplayServer.get_name() != "headless":
		_line = RopeLine.new(self)
		add_child(_line)
	if not is_local():
		_become_remote()
		return
	ensure_input_actions()
	apply_view_settings()
	collision_mask |= JeepBody.LAYER  # bumps into the jeep
	platform_floor_layers = JeepBody.LAYER  # carried along by a jeep or a boat, never by another player
	# Walking down onto something half a block lower keeps the feet on it instead of a tiny fall.
	floor_snap_length = STEP_HEIGHT
	($Body as PlayerBody).own = true
	show_own_body(false)  # the camera sits inside it
	_dress()
	MultiplayerManager.people_changed.connect(_dress)
	view = ViewCamera.new()
	view.name = "ViewCamera"
	view.setup(self, _camera)
	add_child(view)
	view.show_view(ViewCamera.remembered(int(GameSettings.get_float(GameSettings.CAMERA_VIEW))), false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## S8-15: this player's own figure, seen only from outside.
func show_own_body(on: bool) -> void:
	($Body as Node3D).visible = on


## True while this player sees through their own eyes (ViewCamera).
func sees_from_eyes() -> bool:
	return view == null or view.mode == ViewCamera.EYES


## True while they look at themselves from in front: nothing can be aimed at.
func sees_own_face() -> bool:
	return view != null and view.mode == ViewCamera.FRONT


## True for the player this peer controls.
func is_local() -> bool:
	return is_multiplayer_authority()


## Strips what only the controlling peer needs and dresses the body as its player chose.
func _become_remote() -> void:
	set_process_unhandled_input(false)
	set_physics_process(false)
	$Head/Camera3D.free()  # (only switched off, the engine could give us yet another player's view instead of our own)
	_camera = null
	$VoxelViewer.queue_free()
	_dress()
	MultiplayerManager.people_changed.connect(_dress)


## Shows this player's name and look, once the host has told us (MultiplayerManager.people).
func _dress() -> void:
	var who: Dictionary = MultiplayerManager.people.get(get_multiplayer_authority(), {})
	if not who.is_empty():
		($Body as PlayerBody).show_as(who.name, who.look, who.wear)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_forward") and not event.is_echo() and get_viewport().gui_get_focus_owner() == null:
		forward_pressed(Time.get_ticks_msec())
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not sleeping:
		var turn := MOUSE_SENSITIVITY * lerpf(1.0, GLASS_FOV / base_fov, looking)
		rotate_y(-event.relative.x * turn)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * turn, -PI / 2 + 0.01, PI / 2 - 0.01)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5 and view != null:
		view.show_view(ViewCamera.next(view.mode))
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif grabs_mouse(event) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## True for a click that takes the mouse back into the game. Never the wheel: open screens stop clicks,
## but wheel turns pass through them, and scrolling the recipe book must not grab the mouse.
static func grabs_mouse(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]


## A gust nudges the player: `impulse` along the ground fades as they slide, its upward part lifts them.
func push(impulse: Vector3) -> void:
	push_velocity = Vector3(impulse.x, 0, impulse.z)
	velocity.y = maxf(velocity.y, impulse.y)
	waiting_for_ground = false


## Puts the player back at spawn_point (or `at`, e.g. their bed: S4-15), standing still, waiting for
## ground as at startup.
func respawn(at: Variant = null) -> void:
	sleeping = false
	riding = false
	let_go(false)
	global_position = at if at is Vector3 else spawn_point
	rotation.y = spawn_yaw
	if head != null:
		head.rotation.x = 0.0
	velocity = Vector3.ZERO
	push_velocity = Vector3.ZERO
	gliding = false
	diving = false
	waiting_for_ground = true
	_fall_speed = 0.0  # a respawn is not a landing
	_was_on_floor = true
	stagger = 0.0


## Respawns the player if they have fallen out of the world. Returns true if it did.
func check_out_of_world() -> bool:
	if global_position.y >= void_y:
		return false
	respawn()
	return true


## Does `kind` (Emotes.KINDS), if this player is up and about. From a seat all but the dance.
func start_emote(kind: String) -> void:
	if not kind in Emotes.KINDS or sleeping or gliding or dazed or held_still or ((riding or astride > 0.0) and kind == "dance"):
		return
	_emotes_done = Emotes.again(_emotes_done, kind)
	emote = _emotes_done
	_emote_left = Emotes.SECONDS[kind]


func stop_emote() -> void:
	emote = ""
	_emote_left = 0.0


## It is over after a while, and at once when they walk off, work, eat, fall asleep or are knocked about.
func _go_on_with_emote(delta: float) -> void:
	_emote_left -= delta
	var busy := digging or eating or sleeping or gliding or diving or dazed or held_still or climbing or water == 2
	if _emote_left <= 0.0 or busy or (not riding and Vector2(velocity.x, velocity.z).length() > 0.5):
		stop_emote()


func _physics_process(delta: float) -> void:
	if emote != "":
		_go_on_with_emote(delta)
	if hook != Vector3.ZERO and (riding or sleeping or dazed or held_still):
		let_go(false)
	if riding:  # (JeepSync moves them)
		velocity = Vector3.ZERO
		_fall_speed = 0.0
		_camera.fov = move_toward(_camera.fov, base_fov, delta * 40.0)
		head.position.y = _head_height - (CHAIR_DIP if on_chair else 0.0)
		_show_underwater(false)
		return
	if check_out_of_world():
		return
	if waiting_for_ground:
		waiting_for_ground = not _ground_below()
		return
	if _lift_out_of_the_earth(delta):
		return

	# Typing in a text field (e.g. the debug console) must not walk or jump.
	var typing := held_still or dazed or get_viewport().gui_get_focus_owner() != null
	if sleeping:
		velocity = Vector3.ZERO
		# Ease the view down onto the pillow (gently: no sudden jump).
		if comfort:
			head.position = PILLOW_VIEW  # a clean cut, no drifting camera
			head.rotation.x = PILLOW_PITCH
		else:
			head.position = head.position.move_toward(PILLOW_VIEW, delta * 1.5)
			head.rotation.x = move_toward(head.rotation.x, PILLOW_PITCH, delta * 0.8)
		if not typing and (Input.is_action_just_pressed("jump") or Input.get_vector("move_left", "move_right", "move_forward", "move_back") != Vector2.ZERO):
			stand_up()
			wants_to_get_up.emit()
		return
	water = water_level()
	if hook != Vector3.ZERO and _on_the_rope(delta, typing):
		return
	if is_on_floor():
		_since_floor = 0.0
		_jumped = false
	else:
		_since_floor += delta
		if water == 0:  # in water, swimming speeds take over from gravity (below)
			velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and not typing and can_jump(is_on_floor(), _since_floor, _jumped):
		velocity.y = (RIDE_LEAP if mount == "sand" else RIDE_JUMP) if astride > 0.0 else JUMP_VELOCITY
		_jumped = true

	var input := Vector2.ZERO if typing else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	if tap_sprint and (typing or not Input.is_action_pressed("move_forward")):
		forward_released()
	# Sprint only forwards-ish, like most first-person games.
	var sprinting := not typing and (Input.is_action_pressed("sprint") or tap_sprint) and input.y < -0.1
	stagger = maxf(stagger - delta, 0.0)
	var speed := move_speed(sprinting, stagger > 0.0) * mist_slow * meal_speed * hunger_slow
	if astride > 0.0:
		speed = (RIDE_FAST if sprinting else RIDE_SPEED) * _at_home_on(_under_foot()) * meal_speed
	var glide := astride <= 0.0 and should_glide(is_on_floor(), velocity.y, not typing and Input.is_action_pressed("jump"),
		can_glide.is_valid() and can_glide.call(), gliding)
	updraft_left = maxf(updraft_left - delta, 0.0)
	if floating_down and is_on_floor():
		floating_down = false
	var flying := updraft_on or floating_down
	if flying:
		glide = not is_on_floor() or velocity.y > 0.0  # the kite shows while in the air
	if glide != gliding:
		gliding = glide
	if flying:
		var held: bool = can_glide.is_valid() and can_glide.call()
		velocity.y = flight_velocity_y(velocity.y, not typing and Input.is_action_pressed("jump"), held,
			updraft_on, floating_down, global_position.y)
		if not is_on_floor():
			speed = FLY_SPEED
	elif gliding:
		velocity.y = maxf(velocity.y, -GLIDE_FALL_SPEED)
		speed = GLIDE_SPEED
	var lifted: float = lift.call(global_position) if lift.is_valid() and water < 2 and not flying else -INF
	if lifted > -INF:
		if not typing and Input.is_action_pressed("jump"):
			velocity.y = move_toward(velocity.y, minf(lift_speed, maxf(lifted - 1.9 - global_position.y, 0.0) * 4.0), 50.0 * delta) if lift_speed > LightWorks.RISE \
				else LightWorks.RISE if global_position.y < lifted - 1.9 else 0.0
			_jumped = true
		elif not is_on_floor():
			velocity.y = maxf(velocity.y, -FLOAT_FALL_SPEED)
	_go_on_diving(dir != Vector3.ZERO and not flying and lifted == -INF)
	if water > 0 and astride > 0.0:  # it swims with its back out of the water, and climbs out by itself
		speed = (RIDE_SWIM_FAST if mount == "rock" else RIDE_SWIM) if water == 2 or not is_on_floor() else speed * (1.0 if mount == "sand" else 0.8)
		if water == 2:
			velocity.y = move_toward(velocity.y, SWIM_RISE_SPEED, WATER_DRAG * delta)
		elif not is_on_floor():
			velocity.y = move_toward(velocity.y, -0.4, WATER_DRAG * delta)
		if is_on_wall() and dir != Vector3.ZERO:
			velocity.y = WATER_EXIT_SPEED
	elif water == 2 and not flying:
		var rise := not typing and Input.is_action_pressed("jump")
		var swim := swim_velocity(sprinting or towed, head.rotation.x, true) * (TOW if towed else 1.0)
		velocity.y = move_toward(velocity.y, maxf(SWIM_RISE_SPEED, swim.y) if rise else swim.y, (DIVE_DRAG if _plunge else WATER_DRAG) * delta)
		speed = swim.x
		gliding = false
		_plunge = _plunge and not rise and velocity.y < minf(swim.y, -SWIM_SINK_SPEED) - 0.1
		if rise and is_on_wall() and dir != Vector3.ZERO:
			velocity.y = WATER_EXIT_SPEED  # up onto the bank
	elif water == 1 and not flying and lifted == -INF:
		var swim := swim_velocity(sprinting or towed, head.rotation.x, false) * (TOW if towed else 1.0)
		speed = swim.x if (sprinting or towed) and not is_on_floor() else speed * WADE_SPEED_SCALE
		if not is_on_floor():  # at the surface: Space treads water (head above it), else a gentle sink
			var tread := not typing and Input.is_action_pressed("jump")
			velocity.y = move_toward(velocity.y, 0.0 if tread else swim.y, WATER_DRAG * delta)
			if tread and is_on_wall() and dir != Vector3.ZERO:
				velocity.y = WATER_EXIT_SPEED  # up onto the bank
	if water > 0:
		_fall_speed = 0.0  # landing in water never hurts
	climbing = not flying and astride <= 0.0 and on_ladder()
	if astride > 0.0:
		_claws = water == 0 and is_on_wall() and dir != Vector3.ZERO and (_claws_hold(dir) or dir.dot(get_wall_normal()) < -0.2 and _claws_hold(-get_wall_normal()))
		if _claws:
			velocity.y = maxf(velocity.y, RIDE_CLIMB)
		elif water == 0 and velocity.y < -RIDE_SLIDE and _claws_hold(-transform.basis.z):  # (it holds on to the wall before it, and slides down)
			velocity.y = move_toward(velocity.y, -RIDE_SLIDE, delta * 60.0)
	elif is_on_floor() and _under_foot() == TerrainGenerator.SOFT_SNOW:
		speed *= 0.6
	if climbing:
		# (Vines are climbed only by walking into their wall, so walking along under them stays a walk.)
		var up := not typing and (Input.is_action_pressed("jump") or (input.y < -0.1 and (_on_ladder_block or is_on_wall())))
		velocity.y = CLIMB_SPEED if up else maxf(velocity.y - gravity * delta, -LADDER_SLIDE_SPEED)
	_slide_on(Vector2(dir.x, dir.z) * speed, flying, delta)
	velocity.x = _slides.x + push_velocity.x
	velocity.z = _slides.y + push_velocity.z
	push_velocity = push_velocity.move_toward(Vector3.ZERO, ElementSync.PUSH_DECAY * delta)
	if not is_on_floor() and water == 0:
		_fall_speed = maxf(-velocity.y, 0.0)
	var walk := Vector3(velocity.x, 0.0, velocity.z) * delta
	_pass_through_others()
	var carried := stream if water > 0 and not flying else Vector3.ZERO
	velocity += carried
	move_and_slide()
	velocity -= carried
	var going := _slides
	if is_on_wall():
		_slides = _slides.limit_length(Vector2(velocity.x, velocity.z).length())
	if is_on_floor():
		velocity.y = 0.0
	# Walking into something low: step up onto it (S4-1). Not while flying, gliding or rising.
	if dir != Vector3.ZERO and is_on_floor() and is_on_wall() and velocity.y <= 0.0 and not flying and not gliding:
		var high := RIDE_STEP if astride > 0.0 else STEP_HEIGHT
		var rose := StepUp.try(self, walk, high, STEP_FORWARD)
		_step_ease = minf(_step_ease + rose, high)
		if rose > 0.0 and astride > 0.0:
			_slides = going  # (it does not break its stride)
	elif not is_on_floor() and _since_floor < 0.25 and not _jumped and velocity.y <= 0.0 and not flying and not gliding and not climbing and water == 0 \
			and _ground_within((RIDE_STEP if astride > 0.0 else STEP_HEIGHT) + 0.1):
		velocity.y = minf(velocity.y, -STEP_DOWN_SPEED * (2.0 if astride > 0.0 else 1.0))
	if is_on_floor() and not _was_on_floor:
		on_landed(_fall_speed)
	_was_on_floor = is_on_floor()

	if not look_through(delta):
		_camera.fov = move_toward(_camera.fov, target_fov(base_fov, sprinting, stagger > 0.0, comfort), delta * 40.0)
	_dip = move_toward(_dip, 0.0, delta * 1.5)
	_step_ease = move_toward(_step_ease, 0.0, delta * STEP_EASE_SPEED * (2.5 if astride > 0.0 else 1.0))
	head.position.y = _head_height - _dip - _step_ease + lifted()
	_show_underwater(_camera_in_water())


# --- The grappling hook (S25-1) -----------------------------------------------------------------

## Throws it where they look.
func throw_hook() -> void:
	if riding or sleeping or dazed or held_still or not block_at.is_valid() or not _over.is_empty():
		return
	if astride > 0.0:
		hook_told.emit("astride")
		return
	var eye := head.global_position
	var hit := Grapple.aim(block_at, eye, -head.global_basis.z)
	var more: Dictionary = more_holds.call(eye, -head.global_basis.z) if more_holds.is_valid() else {}
	if not more.is_empty() and (hit.is_empty() or eye.distance_to(more.point) < eye.distance_to(hit.point) + 1.0):
		hit = more
	if hit.is_empty():
		hook_told.emit("far")
		return
	var swinging := _hangs
	let_go(false)
	if swinging:  # (thrown anew from the rope: they fly on until it holds)
		_flung = true
		_slides = Vector2(velocity.x, velocity.z)
	_hit = hit
	_hook_flies = eye.distance_to(hit.point)
	hook = eye
	_rope = Grapple.LONGEST
	BlockEffects.sound(self, eye, BlockSfx.pick("place", TerrainGenerator.LOG), -8.0)


## Lets go of the rope. `hop`: with a little jump, for whoever hangs on it.
func let_go(hop := true) -> void:
	if _hangs and hop and not is_on_floor():
		_flung = true
		_slides = Vector2(velocity.x, velocity.z)
		velocity.y = maxf(velocity.y, minf(velocity.y + 2.0, JUMP_VELOCITY))
	hook = Vector3.ZERO
	_hangs = false
	_hit = {}
	_over = []


## True while the hook holds and they hang on it, or climb over an edge.
func is_hanging() -> bool:
	return _hangs and not is_on_floor() or not _over.is_empty()


## Whether their hook holds in something, and in which block.
func is_holding() -> bool:
	return _hangs and not _hit.is_empty()


## What the hook holds in that is no block (RimeSync), or [].
func hook_key() -> Array:
	return _hit.get("key", [])


func _hook_holds() -> bool:
	return hold_at.call(_hit.key) != null if _hit.has("key") else Grapple.holds(int(block_at.call(_hit.cell)))


func hook_cell() -> Vector3i:
	return _hit.get("cell", Vector3i.ZERO)


## One frame with the hook out. True: the rope moves them, false: they walk, jump or fall as ever.
func _on_the_rope(delta: float, typing: bool) -> bool:
	if not _over.is_empty():
		_climb_over(delta)
		return true
	if _hit.has("key"):
		var now_at: Variant = hold_at.call(_hit.key)
		if now_at is Vector3:
			_hit.point = now_at
			if _hangs:
				hook = hook.lerp(now_at, 1.0 - exp(-delta * 18.0))
	if not _hangs:
		var left: float = hook.distance_to(_hit.point)
		hook = hook.move_toward(_hit.point, Grapple.FLY * delta)
		if left > Grapple.FLY * delta:
			return false
		var id := int(block_at.call(_hit.cell)) if _hit.has("cell") else TerrainGenerator.BLUE_ICE
		BlockEffects.sound(self, hook, BlockSfx.pick("place", id), 2.0)
		BlockEffects.burst(self, hook, Color(0.9, 0.95, 1.0), 8, 2.0, 0.06)
		if not _hook_holds():
			var stopped := _hit.has("cell") and Grapple.stops(id)
			let_go(false)
			hook_told.emit("slips" if stopped else "far")
			return false
		_hangs = true
		_rope = minf((global_position + Vector3(0, Grapple.HANDS, 0)).distance_to(hook), Grapple.LONGEST)
		hook_told.emit("holds")
	if not _hook_holds():  # (somebody dug it out)
		let_go()
		return false
	var hands := global_position + Vector3(0, Grapple.HANDS, 0)
	var far := hands.distance_to(hook)
	var pull := 0.0 if typing else (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("sprint") else 0.0)
	if _line != null:
		_line.length = _rope
	if pull <= 0.0 and (is_on_floor() or water > 0):
		if far > Grapple.LONGEST:
			let_go(false)
		_rope = maxf(far, 2.0)
		return false
	if pull > 0.0:
		var onto: Variant = hold_onto.call(_hit.key, hands) if _hit.has("key") else Grapple.ledge(block_at, _hit, hands)
		if onto != null:
			_over = [global_position, onto, 0.0]
			return true
	var input := Vector2.ZERO if typing else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var lean := (transform.basis * Vector3(input.x, 0.0, input.y)).limit_length(1.0)
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = 0.0
	velocity.y -= gravity * delta
	velocity += gust * 1.6 * delta
	var now := Grapple.swing(hands, velocity, hook, _rope, lean, pull, delta)
	velocity = now[0]
	_rope = now[1]
	gliding = false
	diving = false
	floating_down = false
	push_velocity = Vector3.ZERO
	stagger = 0.0
	_pass_through_others()
	move_and_slide()
	# (held up by a brow of rock: the rope is as long as it is)
	_rope = maxf(_rope, (global_position + Vector3(0, Grapple.HANDS, 0)).distance_to(hook) - 0.5)
	_fall_speed = 0.0
	_was_on_floor = is_on_floor()
	_since_floor = 0.0 if is_on_floor() else 1.0
	_jumped = true
	_slides = Vector2(velocity.x, velocity.z)
	if not look_through(delta):
		_camera.fov = move_toward(_camera.fov, base_fov, delta * 40.0)
	_dip = move_toward(_dip, 0.0, delta * 1.5)
	_step_ease = move_toward(_step_ease, 0.0, delta * STEP_EASE_SPEED)
	head.position.y = _head_height - _dip - _step_ease
	_show_underwater(_camera_in_water())
	return true


## Up along the edge, and then over it.
func _climb_over(delta: float) -> void:
	var from: Vector3 = _over[0]
	var onto: Vector3 = _over[1]
	_over[2] = minf(float(_over[2]) + delta / 0.38, 1.0)
	var t: float = _over[2]
	var up := smoothstep(0.0, 0.65, t)
	var across := smoothstep(0.45, 1.0, t)
	global_position = Vector3(lerpf(from.x, onto.x, across), lerpf(from.y, onto.y, up), lerpf(from.z, onto.z, across))
	velocity = Vector3.ZERO
	_fall_speed = 0.0
	if t < 1.0:
		return
	let_go(false)
	_slides = Vector2.ZERO
	_was_on_floor = true
	waiting_for_ground = not _ground_below()  # (it may not have loaded yet up here)


## S25-1: which way they really go who want to go at `want` (across): at once as a rule, but on ice, and in the air after a swing, only little by little.
func _slide_on(want: Vector2, flying: bool, delta: float) -> void:
	var grip := INF
	if water > 0 or flying or gliding or climbing:
		_flung = false
	elif astride > 0.0:
		grip = RIDE_GRIP
		_flung = false
	elif is_on_floor():
		var id := _under_foot()
		grip = GRIP_ICE if id == TerrainGenerator.BLUE_ICE else GRIP_GLASS if id == TerrainGenerator.GLASS_ICE else INF
		_flung = grip < INF  # (who jumps from ice flies on)
	elif _flung:
		grip = GRIP_AIR
	_slides = want if grip == INF else _slides.move_toward(want, grip * delta)


func _under_foot() -> int:
	return int(block_at.call(_cell_at(-0.1))) if block_at.is_valid() else TerrainGenerator.AIR


## S8-16: whoever stands inside this player (put down on the same spot by a sleigh, a boat or a journey) is let through
## until they are apart. Pushed out of each other, two players would throw each other high into the air.
func _pass_through_others() -> void:
	for node in get_tree().get_nodes_in_group(PLAYERS):
		var other := node as PlayerController
		if other == null or other == self:
			continue
		var off := other.global_position - global_position
		var passing := other in _passing
		var inside := Vector2(off.x, off.z).length() < (APART if passing else INSIDE) and absf(off.y) < BODY_HEIGHT
		if inside and not passing:
			_passing.append(other)
			add_collision_exception_with(other)
		elif passing and not inside:
			_passing.erase(other)
			remove_collision_exception_with(other)
	_passing = _passing.filter(func(p: Variant) -> bool: return is_instance_valid(p))


## Called when the player touches ground after being airborne, `fall_speed` m/s downwards.
## Returns the landing strength (0 = an ordinary landing, nothing happens).
func on_landed(fall_speed: float) -> float:
	_fall_speed = 0.0
	if astride > 0.0:
		fall_speed *= RIDE_SOFT
	var under := _under_foot()
	if under == TerrainGenerator.SOFT_SNOW or under >= TerrainGenerator.CAP_BLUE and under <= TerrainGenerator.CAP_AMBER:  # S25-1: deep and soft; S28-1: so are mushrooms
		fall_speed = minf(fall_speed, SMALL_LANDING_SPEED)
	landed.emit(fall_speed)
	var strength := landing_strength(fall_speed)
	if strength <= 0.0:
		if not comfort:  # a drop of a few blocks: a small give in the knees
			_dip = maxf(_dip, small_dip(fall_speed))
		return 0.0
	if not comfort:  # comfort view: the dust and the thud, but no dip and no stagger
		stagger = 0.25 + 0.45 * strength
		_dip = 0.15 + 0.35 * strength
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer:
		landing_effect(strength)
	else:
		landing_effect.rpc(strength)
	return strength


## Dust and a thud at this player's feet, on every peer.
@rpc("authority", "call_local", "unreliable")
func landing_effect(strength: float) -> void:
	if not is_inside_tree():
		return
	var feet := global_position + Vector3(0, 0.1, 0)
	BlockEffects.burst(self, feet, Color(0.78, 0.72, 0.6), int(8 + 16 * strength), 2.0 + 2.0 * strength, 0.09)
	BlockEffects.sound(self, feet, BlockSfx.pick("land"), linear_to_db(0.6 + 0.4 * strength))


## A kite of woven leaves held overhead while gliding (hidden otherwise).
func _make_kite() -> Node3D:
	var kite := Node3D.new()
	kite.position = Vector3(0, 2.25, 0)
	kite.visible = gliding
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.42, 0.62, 0.3)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.36, 0.2)
	for side in [-1, 1]:
		var wing := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(0.9, 0.03, 0.6)
		m.material = leaf
		wing.mesh = m
		wing.position = Vector3(0.45 * side, 0, 0)
		wing.rotation.z = -0.18 * side  # a shallow V
		kite.add_child(wing)
	var spar := MeshInstance3D.new()
	var s := BoxMesh.new()
	s.size = Vector3(0.05, 0.6, 0.05)
	s.material = wood
	spar.mesh = s
	spar.position = Vector3(0, -0.3, 0)
	kite.add_child(spar)
	return kite


## S12-3: a dive begins on the way down from high enough over water, going somewhere; it ends in the water, or on anything else.
func _go_on_diving(moving: bool) -> void:
	if diving:
		if water > 0:
			_plunge = true
		diving = water == 0 and not (is_on_floor() or gliding or climbing or floating_down or updraft_on or dazed)
	elif moving and astride <= 0.0 and water == 0 and velocity.y < -1.0 and not (is_on_floor() or gliding or climbing) and block_at.is_valid():
		diving = drop_to_water(global_position, block_at) >= DIVE_DROP
	if water == 0 and is_on_floor():
		_plunge = false


## How far below `at` there is water with nothing in between, or -1.
static func drop_to_water(at: Vector3, p_block_at: Callable) -> float:
	var cell := Vector3i(at.floor())
	for i in DIVE_FARTHEST:
		var id := int(p_block_at.call(cell))
		if BlockLibrary.is_water(id):
			return at.y - (cell.y + 1)
		if not BlockLibrary.walk_through(id):
			return -1.0
		cell.y -= 1
	return -1.0


## S12-2: how fast a swimmer goes across (x) and up (y), looking `pitch` up (radians); `deep`: the chest is under too.
static func swim_velocity(fast: bool, pitch: float, deep: bool) -> Vector2:
	if not fast:
		return Vector2(SWIM_SPEED, -SWIM_SINK_SPEED)
	if not deep and pitch > -DIVE_PITCH:
		return Vector2(SWIM_FAST, 0.0)
	return Vector2(maxf(cos(pitch), 0.25), sin(pitch)) * SWIM_FAST


## S4-6: how deep the player is in water: 0 not at all, 1 wading (feet), 2 swimming (chest).
func water_level() -> int:
	if not block_at.is_valid():
		return 0
	if _water_at(SWIM_HEIGHT):
		return 2
	return 1 if _water_at(WADE_HEIGHT) else 0


func _water_at(height: float) -> bool:
	return BlockLibrary.is_water(int(block_at.call(Vector3i((global_position + Vector3(0, height, 0)).floor()))))


func _camera_in_water() -> bool:
	if not block_at.is_valid() or _camera == null:
		return false
	var at := _camera.global_position if sees_from_eyes() else view.global_position
	return BlockLibrary.is_water(int(block_at.call(Vector3i(at.floor()))))


## Tints the whole view blue-green while the eyes are under water (made on first use).
func _show_underwater(under: bool) -> void:
	if _tint == null:
		if not under:
			return
		var layer := CanvasLayer.new()
		layer.layer = -1  # under the HUD
		_tint = ColorRect.new()
		_tint.color = UNDERWATER_TINT
		_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_tint)
		add_child(layer)
	_tint.visible = under


var _on_ladder_block := false  # what on_ladder() last found was a ladder, not vines


## True if a ladder or vines (S5-6) are where the player's feet or chest are.
func on_ladder() -> bool:
	_on_ladder_block = false
	if not block_at.is_valid():
		return false
	var vines := false
	for h in [0.2, 1.2]:
		var id := int(block_at.call(Vector3i((global_position + Vector3(0, h, 0)).floor())))
		if BlockLibrary.is_ladder(id):
			_on_ladder_block = true
			return true
		vines = vines or BlockLibrary.is_vine(id)
	return vines


## True if there is something to stand on straight below the feet within `distance`.
func _ground_within(distance: float) -> bool:
	var from := global_position + Vector3(0, 0.05, 0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (distance + 0.05))
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## (From a little above the feet: someone standing is often a hair under the surface, and a ray that
## starts there never meets it.)
## Only land counts. The jeep, a pet that has just caught up and another player are all there before the
## ground has loaded; and so may be land further down, under blocks that have not.
func _ground_below() -> bool:
	var from := global_position + Vector3.UP * 0.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (GROUND_PROBE + 0.2))
	query.collision_mask &= ~(JeepBody.LAYER | PetBody.PET_LAYER)
	var passed: Array[RID] = [get_rid()]
	for i in 8:
		query.exclude = passed
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		if hit.collider is CharacterBody3D:
			passed.append(hit.rid)
			continue
		if block_at.is_valid():
			for y in range(floori(from.y), floori(float(hit.position.y) + 0.1), -1):
				if _is_earth(Vector3i(floori(from.x), y, floori(from.z))):
					return false
		return true
	return false


## True for a whole, solid block (as the world has it, loaded or not).
func _is_earth(cell: Vector3i) -> bool:
	var id: int = block_at.call(cell)
	return not BlockLibrary.walk_through(id) and BlockLibrary.boxes(id).is_empty()


## Nobody stays inside the earth: with solid blocks at both feet and head for BURIED_SECONDS, the player is put in
## the first gap above. Returns true if it did.
func _lift_out_of_the_earth(delta: float) -> bool:
	if not block_at.is_valid() or sleeping or not _is_earth(_cell_at(0.3)) or not _is_earth(_cell_at(1.4)):
		_buried = 0.0
		return false
	_buried += delta
	if _buried < BURIED_SECONDS:
		return false
	_buried = 0.0
	var at := _cell_at(0.3)
	for i in 400:
		if not _is_earth(at) and not _is_earth(at + Vector3i.UP):
			respawn(Vector3(global_position.x, at.y + 0.05, global_position.z))
			return true
		at += Vector3i.UP
	respawn()
	return true


func _cell_at(height: float) -> Vector3i:
	return Vector3i((global_position + Vector3.UP * height).floor())
