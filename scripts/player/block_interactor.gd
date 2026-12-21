class_name BlockInteractor
extends Node3D
## Player-side block input: aims at the block under the crosshair (reach REACH blocks), outlines it,
## breaks it with left click and places the block in the selected hotbar slot (the inventory's first
## Inventory.HOTBAR_SIZE slots) with right click. Right click on a workbench opens crafting instead, and right click holding an
## elemental tool uses it (tool_used).
## Keys 1-9 pick the hotbar slot, and the mouse wheel steps through the slots (wrapping round).
## Every change goes through BuildingController.request_edit(); this node never touches voxels
## itself.

## Emitted when the selected hotbar slot changes.
signal selection_changed(index: int)
## Emitted when the player right-clicks a workbench (the world opens the crafting panel).
signal workbench_used
## Emitted when the player right-clicks either half of a bed (the world lies them down, S3-17).
signal bed_used(cell: Vector3i)
## Emitted when the player right-clicks holding an elemental tool (the world asks ElementSync).
signal tool_used(item: String)

const REACH := 6.0
## The player's collision capsule, from player.tscn (feet at the body origin).
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.75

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
	_outline.top_level = true
	_outline.visible = false
	add_child(_outline)


func _process(_delta: float) -> void:
	var hit := _voxel_tool.raycast(camera.global_position, -camera.global_basis.z, REACH)
	has_target = hit != null
	if has_target:
		target = hit.position
		place_cell = hit.previous_position
		_outline.global_position = Vector3(target) + Vector3(0.5, 0.5, 0.5)
	_outline.visible = has_target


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
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and holding_tool() \
			and not (has_target and (_voxel_tool.get_voxel(target) in [BlockLibrary.WORKBENCH, BlockLibrary.BED, BlockLibrary.BED_HEAD] \
				or BlockLibrary.toggled(_voxel_tool.get_voxel(target)) >= 0)):
		tool_used.emit(selected_item())  # tools work anywhere, even pointing at the sky
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and has_target:
		if event.button_index == MOUSE_BUTTON_LEFT:
			controller.request_edit(target, TerrainGenerator.AIR, camera.global_position)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var id: int = _voxel_tool.get_voxel(target)
			if id == BlockLibrary.WORKBENCH:
				workbench_used.emit()
			elif id == BlockLibrary.BED or id == BlockLibrary.BED_HEAD:
				bed_used.emit(target)
			elif BlockLibrary.toggled(id) >= 0:  # a door or gate opens and shuts (S4-2), like E
				controller.request_toggle(target, camera.global_position)
			else:
				place_selected()
			get_viewport().set_input_as_handled()


## Selects hotbar slot `index` (0-based).
func select(index: int) -> void:
	selected = clampi(index, 0, Inventory.HOTBAR_SIZE - 1)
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


## Places the selected block in front of the targeted face, unless it would trap the player. Items
## that are not blocks (a stick) are not placed.
func place_selected() -> void:
	if not has_target or overlaps_body(place_cell):
		return
	var block_id := controller.registry.block_id(selected_item())
	if block_id < 0:
		return
	controller.request_edit(place_cell, block_id, camera.global_position)


## True if a block at `cell` would intersect the player's body.
func overlaps_body(cell: Vector3i) -> bool:
	var feet := body.global_position
	var player_box := AABB(feet - Vector3(BODY_RADIUS, 0, BODY_RADIUS),
		Vector3(BODY_RADIUS * 2, BODY_HEIGHT, BODY_RADIUS * 2))
	return player_box.intersects(AABB(Vector3(cell), Vector3.ONE))
