class_name PetBody
extends CharacterBody3D
## A pet you see. On the HOST it moves with physics, as PetBrain orders (PetSync passes the orders
## on). On clients it only shows the pose the host sends, smoothed. Its look comes from its PetSpecies
## (data/pets): PetShape builds the parts and PetAnimator moves them. Biscuit is a `cat`.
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
## S5-8: a swimmer in water goes a little faster than it walks; wings let a creature down gently.
const SWIMMER_SCALE := 1.2
const DRIFT_SPEED := 2.5
const WATER_SEARCH := 9

var host_mode := true
## What kind of animal it is (set in setup; a cat if never set).
var species: PetSpecies = PetSpecies.new()
## Which of its species' coats it wears (PetSpecies.coat).
var coat := 0
## "walk", "idle", "sit", "lie", "curl" (asleep in a cat bed) or "away" (see PetBrain.decide).
var pose := "idle"

var _voxel_tool: VoxelTool
## How it looks and moves on screen (S5-7).
var _visual: PetAnimator
var _extras: PetExtras
var _care_shown: Array = []
var _glow_left := 0.0
var _glow_time := 0.0
var _lag := 0.0          # time not animated yet, for creatures further off (NEAR_ENOUGH)
var _wet := false
var _wet_left := 0.0     # until it next feels for water
var _speed := 0.0
var _air_top := 0.0


## HOST. Somebody has just put it where it is (its person came back, the wind brought it over): it did not fall there.
func set_down() -> void:
	velocity = Vector3.ZERO
	_air_top = global_position.y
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
	add_to_group(&"greets")
	collision_layer = PET_LAYER
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var h: float = build().height
	box.size = Vector3(0.36, h, 0.36) * species.size
	box.size.x = minf(box.size.x, WIDEST)
	box.size.z = box.size.x
	shape.shape = box
	shape.position.y = h / 2.0 * species.size
	add_child(shape)
	_build_visual()
	set_physics_process(host_mode)


## S5-14: sits at `seat` in the jeep (JeepSync calls this on every peer, each frame).
func ride(seat: Transform3D) -> void:
	global_position = seat.origin
	rotation.y = seat.basis.get_euler().y
	pose = "sit"
	velocity = Vector3.ZERO
	_speed = 0.0
	_net_pos = seat.origin
	_net_yaw = rotation.y
	_air_top = seat.origin.y


## HOST, S24-4: it swims to `at`, close by, with nothing in its way (FinSync).
func swim_to(at: Vector3, yaw: float, speed: float, delta: float) -> void:
	global_position = at
	rotation.y = lerp_angle(rotation.y, yaw, clampf(4.0 * delta, 0.0, 1.0))
	pose = "walk"
	visible = true
	_speed = speed
	velocity = Vector3.ZERO
	_air_top = at.y


## Every peer, each frame: its person holds on to its fin; it is at `at`, looking where they go.
func pull(at: Transform3D, speed: float) -> void:
	global_transform = at
	pose = "walk"
	visible = true
	_speed = speed
	velocity = Vector3.ZERO
	_net_pos = at.origin
	_net_yaw = at.basis.get_euler().y
	_air_top = at.origin.y


func let_go() -> void:
	rotation = Vector3(0, rotation.y, 0)


var _blanket: MeshInstance3D


## S25-4: a woven blanket on its back, while somebody rides it.
func show_blanket(on: bool) -> void:
	if _blanket == null:
		if not on or _visual == null:
			return
		var s: Vector3 = build().body
		var red := Color(0.68, 0.2, 0.17)
		var shapes := [SoftShape.shape(Vector3(s.x * 1.2, 0.05, s.z * 0.42), Vector3(0, s.y * 0.6, 0.03), red, Vector3.ZERO, SoftShape.CUSHION)]
		for side: float in [-1.0, 1.0]:
			shapes.append(SoftShape.shape(Vector3(0.045, s.y * 0.62, s.z * 0.42), Vector3(side * s.x * 0.6, s.y * 0.32, 0.03), red, Vector3(0, 0, side * 0.08), SoftShape.CUSHION))
			shapes.append(SoftShape.shape(Vector3(0.05, 0.035, s.z * 0.43), Vector3(side * s.x * 0.61, s.y * 0.1, 0.03), Color(0.95, 0.82, 0.5), Vector3.ZERO, SoftShape.CUSHION))
		_blanket = MeshInstance3D.new()
		_blanket.mesh = SoftShape.mesh(shapes)
		_blanket.material_override = PetAnimator._material()
		_visual.body.add_child(_blanket)
	_blanket.visible = on


## HOST. A gust nudges the cat: `impulse` along the ground fades as it slides; its upward part hops it.
func nudge(impulse: Vector3) -> void:
	_push = Vector3(impulse.x, 0, impulse.z)
	if is_on_floor():
		velocity.y = impulse.y


## Standing still on the ground, a body looks at its footing only this often (seconds), not every tick:
## most creatures are at rest most of the time.
const REST_CHECK := 0.25
## Further from the camera than this it is not drawn (PetAnimator.DRAW_DISTANCE), so its pose is left as it is.
const ANIMATE_WITHIN := 60.0
## Further than this it is animated every third frame: too small to tell.
const NEAR_ENOUGH := 22.0
const WET_CHECK := 0.25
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
	_held = pose == "away" or not _ground_ready()
	if _held:
		velocity = Vector3.ZERO
		return
	_unstick()
	if _lifts > LIFTS and order.target == null and _push == Vector3.ZERO:
		if not test_move(global_transform, Vector3.DOWN * 0.1):
			_held = true  # the land is there but not solid yet (far off): it waits on top of it
			velocity = Vector3.ZERO
			return
		_lifts = 0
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
		var pace := SWIMMER_SCALE if species.swims else SWIM_SCALE
		velocity.x *= pace
		velocity.z *= pace
		# Float up to the surface (its back just under it); climb out where it meets a bank.
		velocity.y = move_toward(velocity.y, FLOAT_SPEED if _water_at(0.45) else -0.5, 10.0 * delta)
		if _blocked or (is_on_wall() and want != Vector3.ZERO):
			velocity.y = EXIT_SPEED * (1.35 if species.swims else 1.0)  # (a swimmer leaps out)
		_air_top = global_position.y  # falling into water never hurts
	elif is_on_floor():
		if _blocked:
			velocity.y = species.jump_velocity  # hop up a block (a cat's 7 clears 1.2 blocks)
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -FASTEST_FALL)
		if species.wings != "":
			velocity.y = maxf(velocity.y, -DRIFT_SPEED)
			_air_top = global_position.y  # never a hard landing
	var fell_from := global_position.y
	move_and_slide()
	if is_on_floor():
		_lifts = 0
	elif velocity.y < -WEDGED and not swimming and fell_from - global_position.y < WEDGED * minf(delta, get_physics_process_delta_time()) * 0.2:  # (S28-5: `delta` may be several ticks, and it is moved by one)
		velocity.y = species.jump_velocity  # caught on the edge of a block, with nothing under it: it hops free
		_air_top = global_position.y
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


## S23-5: a creature never falls faster than this (blocks a second); and one that "falls" this fast and does not move is caught.
const FASTEST_FALL := 45.0
const WEDGED := 5.0
## No creature takes up more room than this, or it gets caught between two blocks as it turns (S28-5).
const WIDEST := 0.86
## How many times it was lifted out of the ground since it last stood on it: after LIFTS, the ground is not solid yet.
const LIFTS := 4
var _lifts := 0


## True if nothing is moving this body: no order to go anywhere, on the ground, not pushed or falling.
func _at_rest(order: Dictionary) -> bool:
	return order.target == null and order.teleport == null and not order.get("place") is Vector3 and pose != "away" \
		and _push == Vector3.ZERO and is_on_floor() and velocity.length_squared() < 0.0001


## True if it stands on the ground and nothing pushes it.
func is_still() -> bool:
	return _push == Vector3.ZERO and (is_on_floor() or _held) and velocity.length_squared() < 0.0001


## It is kept where it is: hidden away, or on land that is not loaded.
var _held := false


## True if it is kept where it is, whatever it would like to do.
func is_held() -> bool:
	return _held


## S4-6: true if the pet's body (a little above its feet) is in water.
func in_water() -> bool:
	return _water_at(0.15)


func _water_at(height: float) -> bool:
	return _voxel_tool != null and BlockLibrary.is_water(_voxel_tool.get_voxel(Vector3i((global_position + Vector3(0, height, 0)).floor())))


## HOST. Whether a pet could stand about at `pos`: room for it, and ground no more than two blocks down
## or one up. True before the world is known.
func stands_at(pos: Vector3) -> bool:
	if _voxel_tool == null:
		return true
	var cell := Vector3i((pos + Vector3(0, 0.1, 0)).floor())
	for dy: int in [0, 1, -1, -2]:
		var c := cell + Vector3i(0, dy, 0)
		if _is_solid(_voxel_tool.get_voxel(c + Vector3i.DOWN)) and not _is_solid(_voxel_tool.get_voxel(c)) and not BlockLibrary.is_water(_voxel_tool.get_voxel(c)):
			return true
	return false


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
	# All of it is copied at once: asking the land for each block took 20 ms (S6-25).
	var corner := here + Vector3i(-SHORE_SEARCH, -2, -SHORE_SEARCH)
	var size := Vector3i(SHORE_SEARCH * 2 + 1, 7, SHORE_SEARCH * 2 + 1)
	if not _voxel_tool.is_area_editable(AABB(corner, size)):
		return null  # (copying land that is not loaded has it made first, here and now: up to 180 ms, S18-1)
	var near := VoxelBuffer.new()
	near.create(size.x, size.y, size.z)
	_voxel_tool.copy(corner, near, 1 << VoxelBuffer.CHANNEL_TYPE)
	var best: Variant = null
	var best_d := INF
	for dz in range(-SHORE_SEARCH, SHORE_SEARCH + 1, 2):
		for dx in range(-SHORE_SEARCH, SHORE_SEARCH + 1, 2):
			for dy in range(-1, 4):
				var c := here + Vector3i(dx, dy, dz)
				var i := c - corner
				if near.get_voxel(i.x, i.y, i.z, VoxelBuffer.CHANNEL_TYPE) != TerrainGenerator.AIR \
						or near.get_voxel(i.x, i.y + 1, i.z, VoxelBuffer.CHANNEL_TYPE) != TerrainGenerator.AIR \
						or not _is_solid(near.get_voxel(i.x, i.y - 1, i.z, VoxelBuffer.CHANNEL_TYPE)):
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


## S5-8: the open water nearest to `to`, within WATER_SEARCH blocks of here (its surface cell's middle), or
## null. Open: nothing over it up to the creature's own height, so it can jump in.
func water_near(to: Vector3) -> Variant:
	if _voxel_tool == null:
		return null
	var here := Vector3i(global_position.floor())
	if not _voxel_tool.is_area_editable(AABB(here - Vector3i(WATER_SEARCH, 8, WATER_SEARCH), Vector3i(WATER_SEARCH * 2 + 1, 10, WATER_SEARCH * 2 + 1))):
		return null
	var best: Variant = null
	var best_d := INF
	for dz in range(-WATER_SEARCH, WATER_SEARCH + 1):
		for dx in range(-WATER_SEARCH, WATER_SEARCH + 1):
			for dy in range(1, -9, -1):
				var c := here + Vector3i(dx, dy, dz)
				var id := _voxel_tool.get_voxel(c)
				if BlockLibrary.is_water(id):
					var spot := Vector3(c) + Vector3(0.5, 0.5, 0.5)
					if spot.distance_to(to) < best_d:
						best_d = spot.distance_to(to)
						best = spot
					break
				if _is_solid(id):
					break  # land, or a roof over whatever is below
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
	_lag += delta
	var cam := get_viewport().get_camera_3d()
	var away := cam.global_position.distance_to(global_position) if cam != null else 0.0
	if _glow_left <= 0.0:
		if away > ANIMATE_WITHIN:
			_lag = 0.0
			return
		if away > NEAR_ENOUGH and (Engine.get_process_frames() + get_index()) % 3 != 0:
			return
	_animate(_lag, to_local(cam.global_position) if cam != null and away < PetAnimator.NOTICE else null)
	_lag = 0.0


## Moves its parts on by `delta` seconds. `watched`: where the player at this screen is, from here in its own
## directions, if near enough to look at (each player sees it look at them), or null.
func _animate(delta: float, watched: Variant = null) -> void:
	_wet_left -= delta
	if _wet_left <= 0.0:
		_wet_left = WET_CHECK
		_wet = in_water()
	_visual.animate(delta, pose, _speed, _wet, watched)
	_glow_time += delta
	if _glow_left > 0.0:
		_glow_left -= delta
		_visual.set_glow(Color(1.0, 0.9, 0.6), maxf(_glow_left, 0.0) * 1.5)
	elif species.glows:
		_visual.set_glow(species.glow_color, (lerpf(0.3, 1.0, night) if species.has_crystals else 0.3 if global_position.y < Underhaven.FROM else night) * NIGHT_GLOW * (0.85 + 0.15 * sin(_glow_time * 0.8)))
	else:
		_visual.set_glow(Color.BLACK, 0.0)


## S6-5: what is seen of how it is looked after (PetCare.shown, or [] for none): a bubble with its wish, a muddy
## coat, drooping when it lacks something, and what it wears.
func show_care(shown: Array) -> void:
	_care_shown = shown
	var some := shown.size() == 7
	var want: String = shown[3] if some else ""
	if want != "" or _extras != null:
		extras().show_want(want)
	if _visual != null:
		_visual.low = want == "food" or want == "company"
		_visual.set_muddy(some and int(shown[2]) <= 2)
		_visual.wear(str(shown[5]) if some else "", str(shown[6]) if some else "")


## The bubble, hearts and ball around it (made when first wanted).
func extras() -> PetExtras:
	if _extras == null:
		_extras = PetExtras.new()
		_extras.body = self
		add_child(_extras)
	return _extras


## Where something it carries in its mouth is (world).
func mouth() -> Transform3D:
	var h := _visual.head.global_transform
	return Transform3D(h.basis.orthonormalized(), h * Vector3(0, -float(build().head.y) * 0.3, -float(build().head.z) * 0.5 - float(build().muzzle.z) - 0.05))


## It shows it is pleased: a little hop and a quick wag (PetSync calls this on every peer).
func be_happy() -> void:
	if _visual != null:
		_visual.be_happy()


## Inside a solid block (it fell in before the ground's collision loaded, or someone built on it),
## or down inside a bed or lantern (it arrived before the bed's collision loaded, and physics does not
## push it back up): step up onto the top of it.
func _unstick() -> void:
	if _voxel_tool == null:
		return
	var cell := Vector3i(global_position.floor())
	var top := small_top(_voxel_tool.get_voxel(cell), global_position - Vector3(cell), build().height * species.size)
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
		_lifts += 1
		global_position.y = cell.y + 0.01
		velocity.y = 0.0
		_air_top = global_position.y


## If `local` (a position inside a cell, 0..1) is down inside one of block `id`'s boxes (a bed, a
## lantern, a slab or stair: BlockLibrary.boxes), the height of that box's top in the cell; else 0.
## A box high enough for a creature `tall` to stand under (a slab in the upper half, S9-7) does not count.
static func small_top(id: int, local: Vector3, tall: float = INF) -> float:
	var top := 0.0
	for box in BlockLibrary.boxes(id):
		if local.y >= box.end.y - 0.02 or local.x < box.position.x or local.x > box.end.x \
				or local.z < box.position.z or local.z > box.end.z \
				or box.position.y >= maxf(local.y, top) + tall - 0.02:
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


## This body's proportions (PetShape.BUILDS).
func build() -> Dictionary:
	return PetShape.build_of(species)


func _build_visual() -> void:
	_visual = PetAnimator.new()
	if not _care_shown.is_empty():
		show_care.call_deferred(_care_shown)  # (told before it was seen)
	_visual.setup(species, coat)
	add_child(_visual)
