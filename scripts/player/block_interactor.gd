class_name BlockInteractor
extends Node3D
## Player-side block input: aims at the block under the crosshair (reach REACH blocks), outlines it,
## breaks it by holding left click (S4-3: for as long as Digging says, cracks spreading over it; with no
## Digging set, one click) and places the block in the selected hotbar slot (the inventory's first
## Inventory.HOTBAR_SIZE slots) with right click. Right click on a workbench opens crafting instead, and right click holding an
## elemental tool uses it (tool_used).
## Keys 1-9 pick the hotbar slot, and the mouse wheel steps through the slots (wrapping round).
## Every change goes through BuildingController.request_edit(); this node never touches voxels
## itself.

## Emitted when the selected hotbar slot changes.
signal selection_changed(index: int)
## Emitted when the player right-clicks a workbench or kiln (the world opens the crafting panel).
signal workbench_used
## Emitted when the player right-clicks either half of a bed (the world lies them down, S3-17).
signal bed_used(cell: Vector3i)
## Emitted when the player right-clicks a chest of the players' own (S5-27).
signal chest_used(cell: Vector3i)
## Emitted when the player right-clicks holding an elemental tool (the world asks ElementSync).
signal tool_used(item: String)
## S6-13: right click with a pack in the hand: put it on.
signal pack_used(slot: int)
## Emitted when the player has eaten up what they hold (S7-5; the world asks FoodSync): right click, held (S7-22).
signal food_used(slot: int, item: String)
## S7-22: one more bite taken of `item` (`how`: as in Meals.moments); and right click on food that would do nothing now.
signal bitten(item: String, how: String)
signal not_hungry
## S7-18: a rowboat in hand, on the water below `cell` (null: no water in reach), facing `yaw`.
## S23-5: a right click with a wind sail in slot `slot`.
signal sail_used(slot: int)
signal boat_used(slot: int, cell: Variant, yaw: float)
## S15-4: a sled in hand, on the ground at the open `cell` (null: nothing in reach).
signal sled_used(slot: int, cell: Variant, yaw: float)
## S24-4: a submarine in hand, on the water at the open `cell` over it (null: none in reach).
signal sub_used(slot: int, cell: Variant, yaw: float)
## S27-2: a sand skiff in hand, as a sled.
signal skiff_used(slot: int, cell: Variant, yaw: float)
## S8-9: a right click with a fishing rod, at the water below `top` (null: none in reach).
signal rod_used(top: Variant)
## S18-2: snow scooped up from `cell` with an empty hand; and a snowball thrown, the one in `slot`.
signal snow_scooped(cell: Vector3i, slot: int)
signal snow_thrown(slot: int)
## S6-8: a right click on a chair, a sign, a tape player or a waystone.
signal furniture_used(cell: Vector3i)
## S6-10: a right click on a present, or on a Christmas tree with something to hang on it.
signal festive_used(cell: Vector3i)
## Emitted when the tool in the player's hand has just worn out (S6-2).
signal tool_worn_out(item: String)
## The player here digs at a block, and `item`, which it gives, does not fit in their pack (S11-1).
signal pack_full(item: String)

## S6-18: a blow landed on the block being dug (not the last one: that breaks it); and something was done with one move of
## the hand (placed, picked).
signal struck(cell: Vector3i, id: int)
signal tapped
## S27-1: a puff of the palm fan has gone at the loose `id` in `cell`.
signal fanned(cell: Vector3i, id: int)

## About how long one swing takes while digging (seconds).
const SWING_SECONDS := 0.36
const REACH := 6.0
## The player's collision capsule, from player.tscn (feet at the body origin).
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.75
## S4-3: after a break, the next one waits at least this long (plants break at once, not one a frame).
const MIN_BREAK_GAP := 0.2

var controller: BuildingController
var camera: Camera3D
var body: Node3D
## This player's inventory (a client's local copy): the hotbar is its first slots.
var inventory: Inventory
var selected := 0
## Block under the crosshair and the empty cell in front of it; has_target is false when none.
var has_target := false
var target := Vector3i.ZERO
var place_cell := Vector3i.ZERO

## S4-3: how long blocks take to break (null: one click breaks, as before).
var digging: Digging
## True while the left button is held to break.
var breaking := false
## The cell being broken and how far along it is (seconds held).
var dig_cell := Vector3i(0, -10000, 0)
var dig_held := 0.0
## S6-18: how far through a swing the hand is while digging, 0..1 (a blow lands at 1); -1 when not.
var swing := -1.0
## S7-22: how far through eating what is in the hand, 0..1; -1 when not.
var eating := -1.0
## Callable(item) -> bool: would eating it do any good (FoodSync.may_eat)? Unset: always.
var may_eat: Callable
## Callable(cell) -> bool: there is snow to scoop up (SnowSync.can_scoop).
var may_scoop: Callable
var _eat_item := ""
var _eat_slot := -1
var _bites := 0
var _blows := 0
var _since_break := 1.0
var _hand := [-1, "", -1]  # the slot held, what is in it, its uses left
var _cracks: DigCracks
var _voxel_tool: VoxelTool
var _outline: MeshInstance3D


## Call once before adding to the tree.
func setup(p_controller: BuildingController, terrain: VoxelTerrain, p_camera: Camera3D, p_body: Node3D, p_inventory: Inventory) -> void:
	controller = p_controller
	inventory = p_inventory
	camera = p_camera
	body = p_body
	_voxel_tool = terrain.get_voxel_tool()
	_voxel_tool.channel = VoxelBuffer.CHANNEL_TYPE


func _ready() -> void:
	# Twelve edges of a cube slightly larger than a block, drawn as lines.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.05, 0.05, 0.05)
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	var h := 0.505
	for a in [-h, h]:
		for b in [-h, h]:
			for edge in [[Vector3(-h, a, b), Vector3(h, a, b)], [Vector3(a, -h, b), Vector3(a, h, b)], [Vector3(a, b, -h), Vector3(a, b, h)]]:
				lines.surface_add_vertex(edge[0])
				lines.surface_add_vertex(edge[1])
	lines.surface_end()
	_outline = MeshInstance3D.new()
	_outline.mesh = lines
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.top_level = true
	_outline.visible = false
	add_child(_outline)
	_cracks = DigCracks.new()
	add_child(_cracks)
	if inventory != null:
		inventory.changed.connect(_look_at_hand)
	_look_at_hand()


## S6-2: notices when the tool in hand wears out.
func _look_at_hand() -> void:
	if inventory == null:
		return
	if body is PlayerController and selected_item() != Grapple.ITEM:
		(body as PlayerController).let_go()  # S25-1
	var now := [selected, selected_item(), inventory.uses_left(selected)]
	if now[2] == 0 and int(_hand[2]) > 0 and now[0] == _hand[0] and now[1] == _hand[1]:
		tool_worn_out.emit(selected_item())
	_hand = now


## S5-14: no digging or building from the jeep.
func _in_jeep() -> bool:
	return body is PlayerController and (body as PlayerController).riding


var _fans := 0.0
var _pushes := 0.0


## S27-1: the palm fan blows as long as right click is held: a puff at the sand in view, if it is in reach, and now and then a push for whoever stands
## before it.
func fan_step(delta: float, held: bool) -> void:
	_fans = maxf(_fans - delta, 0.0)
	_pushes = maxf(_pushes - delta, 0.0)
	if not held or selected_item() != PalmFan.ITEM or _in_jeep() or _no_aim() or at_something():
		return
	if _pushes <= 0.0:
		_pushes = PalmFan.PUSHES
		tool_used.emit(PalmFan.ITEM)
		tapped.emit()
	if _fans > 0.0:
		return
	_fans = PalmFan.EVERY
	var hit := _voxel_tool.raycast(camera.global_position, -camera.global_basis.z, PalmFan.REACH)
	if hit != null and controller.workable(_voxel_tool.get_voxel(hit.position), PalmFan.ITEM):
		fanned.emit(hit.position, _voxel_tool.get_voxel(hit.position))
		controller.request_work(hit.position, selected, camera.global_position)


## S8-15: no aiming while the player looks at themselves from in front.
func _no_aim() -> bool:
	return body is PlayerController and (body as PlayerController).sees_own_face()


func _process(_delta: float) -> void:
	eat_step(_delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	fan_step(_delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	if _in_jeep() or _no_aim():
		has_target = false
		breaking = false
		_outline.visible = false
		dig_step(_delta)
		return
	var hit := _voxel_tool.raycast(camera.global_position, -camera.global_basis.z, REACH)
	has_target = hit != null
	if has_target:
		target = hit.position
		place_cell = hit.previous_position
		if _voxel_tool.get_voxel(target) == TerrainGenerator.TALL_GRASS:
			place_cell = target  # S5-5: building over tall grass replaces it
		_outline.global_position = Vector3(target) + Vector3(0.5, 0.5, 0.5)
	_outline.visible = has_target
	dig_step(_delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var slot: int = event.physical_keycode - KEY_1
		if slot >= 0 and slot < Inventory.HOTBAR_SIZE:
			select(slot)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		select(scrolled(selected, -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1, Inventory.HOTBAR_SIZE))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and selected_item() == Grapple.ITEM and body is PlayerController and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _in_jeep() and not _no_aim() \
			and (event.button_index == MOUSE_BUTTON_RIGHT and not at_something() or event.button_index == MOUSE_BUTTON_LEFT and (body as PlayerController).hook != Vector3.ZERO):
		if event.pressed:  # S25-1
			if event.button_index == MOUSE_BUTTON_RIGHT:
				(body as PlayerController).throw_hook()
				tapped.emit()
			else:
				(body as PlayerController).let_go()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and selected_item() == PalmFan.ITEM and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not at_something():
		get_viewport().set_input_as_handled()  # (fan_step)
	elif event is InputEventMouseButton and LightWeapons.is_weapon(selected_item()) and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] \
			and (event.button_index == MOUSE_BUTTON_LEFT or fighting() or not at_something()):
		pass  # (CombatView's)
	elif event is InputEventMouseButton and _no_aim() and not Meals.can_eat(selected_item()):
		pass
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == Fishing.ROD and not at_something():
		rod_used.emit(water_top_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, Fishing.reach()))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == Snowballs.ITEM and not at_something():
		snow_thrown.emit(selected)
		tapped.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and _in_jeep():
		pass
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Bucket.is_bucket(selected_item()) and use_bucket():
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and has_target and controller.workable(_voxel_tool.get_voxel(target), selected_item()):
		controller.request_work(target, selected, camera.global_position, Input.is_action_pressed("sprint"))  # S6-21; (Shift: the Earth Staff lowers)
		tapped.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (holding_tool() or holding_pack() or Meals.can_eat(selected_item())) \
			and not at_something():
		if holding_pack():
			pack_used.emit(selected)
		elif Meals.can_eat(selected_item()):
			start_eating()
		else:
			tool_used.emit(selected_item())  # tools work anywhere, even pointing at the sky
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == SailSync.ITEM and not at_something():
		sail_used.emit(selected)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == BoatSync.ITEM:
		boat_used.emit(selected, water_top_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, REACH), camera.global_rotation.y)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == SubSync.SUB:
		sub_used.emit(selected, water_top_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, REACH), camera.global_rotation.y)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == SledSync.SLED and not at_something():
		sled_used.emit(selected, place_cell if has_target else null, camera.global_rotation.y)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and selected_item() == SkiffSync.SKIFF and not at_something():
		skiff_used.emit(selected, place_cell if has_target else null, camera.global_rotation.y)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and place_lily():
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and has_target:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if digging == null:
				controller.request_edit(target, TerrainGenerator.AIR, camera.global_position)
			else:
				breaking = true  # dig_step does the rest while the button stays down
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var id: int = _voxel_tool.get_voxel(target)
			if id in [BlockLibrary.WORKBENCH, BlockLibrary.KILN, BlockLibrary.HEARTH]:  # (each opens crafting)
				workbench_used.emit()
			elif id == BlockLibrary.BED or id == BlockLibrary.BED_HEAD:
				bed_used.emit(target)
			elif BlockLibrary.is_chest(id):
				chest_used.emit(target)
			elif BlockLibrary.is_chair(id) or BlockLibrary.is_sign(id) or BlockLibrary.is_tape_player(id) or BlockLibrary.run_start(id) == BlockLibrary.WINCH or id in [BlockLibrary.WAYSTONE, BlockLibrary.PET_POST, BlockLibrary.WEATHER_VANE, BlockLibrary.WIND_TOWER, BlockLibrary.HARBOUR_BELL, TerrainGenerator.DEEP_DOOR, TerrainGenerator.HEARTSTONE, TerrainGenerator.HEARTSTONE_LIT]:
				furniture_used.emit(target)
			elif FestiveShapes.is_present(id) or ChristmasSync.trimmed(id, selected_item()) >= 0:
				festive_used.emit(target)
			elif BlockLibrary.usable(id):  # a door or gate opens and shuts (S4-2), berries are picked (S5-6), like E
				controller.request_toggle(target, camera.global_position)
			elif selected_item() == "" and may_scoop.is_valid() and may_scoop.call(target):
				snow_scooped.emit(target, selected)
				tapped.emit()
			else:
				place_selected()
			get_viewport().set_input_as_handled()


## S8-15: what the player aims at, as a point in the world: on the block in view, else as far as they reach.
func aim_point() -> Vector3:
	var eye := camera.global_position
	var end := eye - camera.global_basis.z * REACH
	if has_target:
		var hit: Variant = AABB(Vector3(target), Vector3.ONE).grow(0.01).intersects_segment(eye, end)
		if hit is Vector3:
			return hit
	return end


## True if a right click on the block in view does something of its own, whatever is in the hand.
func at_something() -> bool:
	if not has_target:
		return false
	var id: int = _voxel_tool.get_voxel(target)
	return id in [BlockLibrary.WORKBENCH, BlockLibrary.KILN, BlockLibrary.HEARTH, BlockLibrary.BED, BlockLibrary.BED_HEAD, BlockLibrary.WAYSTONE, BlockLibrary.PET_POST, BlockLibrary.WEATHER_VANE, BlockLibrary.WIND_TOWER, BlockLibrary.HARBOUR_BELL, TerrainGenerator.HEARTSTONE, TerrainGenerator.HEARTSTONE_LIT] \
		or BlockLibrary.is_chest(id) or BlockLibrary.run_start(id) == BlockLibrary.WINCH or BlockLibrary.is_chair(id) or BlockLibrary.is_sign(id) or BlockLibrary.is_tape_player(id) or FestiveShapes.is_present(id) or BlockLibrary.usable(id)


## S22-2. Callable() -> bool: is something near that has to be fought? (Then a right click is for the shield.) Optional.
var danger: Callable


func fighting() -> bool:
	return danger.is_valid() and bool(danger.call())


## S7-22: begins to eat what is in the hand, if that would do any good.
func start_eating() -> void:
	if may_eat.is_valid() and not may_eat.call(selected_item()):
		not_hungry.emit()
		return
	_eat_item = selected_item()
	_eat_slot = selected
	eating = 0.0
	_bites = 0


## S7-22: one frame of eating. It goes on while right click is `held` and the same food is in the hand, bite by bite, and is
## given up otherwise, with nothing eaten. When it is gone the next one follows, as long as it would do any good.
func eat_step(delta: float, held: bool) -> void:
	if eating < 0.0:
		return
	var p := body as PlayerController
	if not held or selected != _eat_slot or selected_item() != _eat_item or (p != null and (p.riding or p.dazed or p.held_still or p.sleeping)) \
			or (may_eat.is_valid() and not may_eat.call(_eat_item)):
		eating = -1.0
		return
	var whole := Meals.eat_seconds(_eat_item)
	eating += delta / whole
	var all := Meals.moments(_eat_item)
	if _bites < all.size() and eating * whole >= float(all[_bites][0]):
		_bites += 1
		bitten.emit(_eat_item, str(all[_bites - 1][1]))
	if eating >= 1.0:
		food_used.emit(_eat_slot, _eat_item)
		eating = 0.0
		_bites = 0


## S4-3: one frame of holding to break. While `breaking` and the button is down, the time on the
## block under the crosshair adds up (starting again on a new block); once it reaches
## Digging.seconds_for, the break is asked for. Letting go or looking away stops it.
func dig_step(delta: float) -> void:
	_since_break += delta
	if breaking and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		breaking = false
	if not breaking or not has_target or digging == null:
		_stop_digging()
		return
	if target != dig_cell:
		dig_cell = target
		dig_held = 0.0
		_blows = 0
		var lost := controller.no_room_for(_voxel_tool.get_voxel(target), inventory)
		if lost != "":
			pack_full.emit(lost)
	var need := digging.slot_seconds(_voxel_tool.get_voxel(target), inventory, selected)
	dig_held += delta
	if dig_held >= need and _since_break >= MIN_BREAK_GAP:
		controller.request_edit(target, TerrainGenerator.AIR, camera.global_position, selected)
		_since_break = 0.0
		dig_held = 0.0
		_blows = 0
		if need < SWING_SECONDS * 0.5:
			tapped.emit()
		_cracks.show_progress(target, 0.0)
		return
	_cracks.show_progress(target, dig_held / need if need > 0.0 else 0.0)
	if need < SWING_SECONDS * 0.5:
		swing = -1.0
		return
	var turns := minf(dig_held / need, 1.0) * swings_for(need)
	swing = turns - floorf(turns)
	if int(turns) > _blows and int(turns) < swings_for(need):
		_blows = int(turns)
		struck.emit(target, _voxel_tool.get_voxel(target))


## How many swings a block that takes `need` seconds gets: whole ones, so that the last lands as it breaks.
static func swings_for(need: float) -> int:
	return maxi(roundi(need / SWING_SECONDS), 1)


func _stop_digging() -> void:
	swing = -1.0
	_blows = 0
	dig_held = 0.0
	dig_cell = Vector3i(0, -10000, 0)
	if _cracks != null:
		_cracks.show_progress(Vector3i.ZERO, 0.0)


## Selects hotbar slot `index` (0-based).
func select(index: int) -> void:
	selected = clampi(index, 0, Inventory.HOTBAR_SIZE - 1)
	_look_at_hand()
	selection_changed.emit(selected)


## The slot `steps` away from `index` in a hotbar of `count` slots, wrapping round (wheel down = +1).
static func scrolled(index: int, steps: int, count: int) -> int:
	return posmod(index + steps, count)


## The item in the selected hotbar slot, or "" if it is empty.
func selected_item() -> String:
	return str(inventory.slot(selected).get("item", "")) if inventory != null else ""


## True if the selected hotbar slot holds an elemental tool.
func holding_tool() -> bool:
	return controller.registry.tool_kind(selected_item()) != ""


## True if the selected hotbar slot holds a pack that can be worn.
func holding_pack() -> bool:
	return controller.registry.room(selected_item()) > 0


## Places the selected block in front of the targeted face, unless it would trap the player. Items
## that are not blocks (a stick) are not placed.
func place_selected() -> void:
	if not has_target:
		return
	var block_id := controller.registry.block_id(selected_item())
	var other := other_half(controller.block_at(target), block_id, target, place_cell)
	if overlaps_body(target if other >= 0 else place_cell) or block_id < 0:
		return
	if other >= 0:
		controller.request_edit(target, other, camera.global_position)
		tapped.emit()
		return
	if BlockLibrary.TOP_SLABS.has(block_id) and aims_high(controller.block_at(target), target, place_cell, camera.global_position, -camera.global_basis.z):
		block_id = BlockLibrary.TOP_SLABS[block_id]
	controller.request_edit(place_cell, block_id, camera.global_position)
	tapped.emit()


## S11-2: holding slab `id` and pointing at the flat side of a slab of that kind (block `there` at `at`, looked at from cell `from`):
## the slab that fills the rest of its cell. -1 for anything else.
static func other_half(there: int, id: int, at: Vector3i, from: Vector3i) -> int:
	if BlockLibrary.TOP_SLABS.has(id):
		if there == id and from == at + Vector3i.UP:
			return BlockLibrary.TOP_SLABS[id]
		if there == int(BlockLibrary.TOP_SLABS[id]) and from == at + Vector3i.DOWN:
			return id
	return -1


## S9-7: whether a slab put in cell `place`, against block `id` at `at`, goes in the upper half: under a block it does, on top
## of one it does not, and against its side it goes by which half the player looks at (from `eye` along `forward`).
static func aims_high(id: int, at: Vector3i, place: Vector3i, eye: Vector3, forward: Vector3) -> bool:
	if place.y != at.y:
		return place.y < at.y
	var parts := BlockLibrary.boxes(id)
	if parts.is_empty():
		parts.append(AABB(Vector3.ZERO, Vector3.ONE))
	var best := INF
	var high := false
	for part in parts:
		var met: Variant = AABB(part.position + Vector3(at), part.size).intersects_ray(eye, forward)
		if met == null or eye.distance_to(met) >= best:
			continue
		best = eye.distance_to(met)
		var y: float = (met as Vector3).y - at.y
		high = y > 0.5 if absf(y - 0.5) > 0.01 else part.get_center().y > 0.5  # on the edge: beside the slab it belongs to
	return high


## S21-1: fills the bucket in hand at the water in view, or pours it out. False if there is nothing to do that with here.
func use_bucket() -> bool:
	var at: Variant = null
	if selected_item() == Bucket.EMPTY and has_target and controller.block_at(target) == BlockLibrary.FOUNTAIN:
		at = target
	elif selected_item() == Bucket.EMPTY:
		at = Bucket.water_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, REACH)
	elif has_target and not at_something():
		var id := controller.block_at(target)
		at = target if Farming.is_farmland(id) or Farming.is_crop(id) else place_cell
		if BlockLibrary.is_water(controller.block_at(place_cell)):  # (water in front of it: into the open place before that)
			at = Bucket.water_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, REACH, true)
	if at == null:
		return false
	var there := controller.block_at(at)
	controller.request_work(at, selected, camera.global_position)
	if is_inside_tree() and (BlockLibrary.is_water(there) and not Bucket.takes(there) or there == BlockLibrary.FOUNTAIN):  # (nothing changes there, so BlockEffects is silent)
		BlockEffects.sound(self, Vector3(at) + Vector3.ONE * 0.5, FishingView.splash(), -10.0)
	tapped.emit()
	return true


## S5-6: holding water lilies and looking at water, lays one on it (aiming looks past water, so this
## finds its surface). False if that is not what the player is doing.
func place_lily() -> bool:
	if controller.registry.block_id(selected_item()) != TerrainGenerator.WATER_LILY:
		return false
	var cell: Variant = water_top_in_view(controller.block_at, camera.global_position, -camera.global_basis.z, REACH)
	if cell == null:
		return false
	controller.request_edit(cell, TerrainGenerator.WATER_LILY, camera.global_position)
	return true


## The open cell on top of the first water met looking from `eye` along `forward` within `reach`, or
## null (none, something in the way, or no open air over it).
static func water_top_in_view(block_at: Callable, eye: Vector3, forward: Vector3, reach: float) -> Variant:
	var last := Vector3i(eye.floor()) + Vector3i(0, 1000, 0)
	for i in ceili(reach / 0.05) + 1:
		var cell := Vector3i((eye + forward * (i * 0.05)).floor())
		if cell == last:
			continue
		last = cell
		var id: int = block_at.call(cell)
		if BlockLibrary.is_water(id):
			var above := cell + Vector3i.UP
			return above if int(block_at.call(above)) == TerrainGenerator.AIR else null
		if not BlockLibrary.walk_through(id):
			return null
	return null


## True if a block at `cell` would intersect the player's body.
func overlaps_body(cell: Vector3i) -> bool:
	var feet := body.global_position
	var player_box := AABB(feet - Vector3(BODY_RADIUS, 0, BODY_RADIUS),
		Vector3(BODY_RADIUS * 2, BODY_HEIGHT, BODY_RADIUS * 2))
	return player_box.intersects(AABB(Vector3(cell), Vector3.ONE))
