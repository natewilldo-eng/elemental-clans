class_name Hotbar
extends CanvasLayer
## Crosshair plus the hotbar at the bottom of the screen: the inventory's first
## Inventory.HOTBAR_SIZE slots, with their number keys, and the selected slot highlighted.
## The selected item's name shows just above the row. Display only (rearrange slots in the
## InventoryScreen).

var _interactor: BlockInteractor
var _inventory: Inventory
var _registry: ItemRegistry
var _slots: Array[SlotView] = []
var _name: Label
var _crosshair := Label.new()


## Call once before adding to the tree.
func setup(interactor: BlockInteractor, inventory: Inventory, registry: ItemRegistry) -> void:
	_interactor = interactor
	_inventory = inventory
	_registry = registry


func _ready() -> void:
	var crosshair := _crosshair
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 28)
	crosshair.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))  # (else it is lost on snow)
	crosshair.add_theme_constant_override("outline_size", 5)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(crosshair)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.position.y -= 16
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_name.add_theme_constant_override("outline_size", 4)
	_name.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_name.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_name.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_name.position.y -= 16 + SlotView.SIZE.y + 6
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	for i in Inventory.HOTBAR_SIZE:
		var s := SlotView.new(i, false)
		row.add_child(s)
		_slots.append(s)

	_inventory.changed.connect(refresh)
	_interactor.selection_changed.connect(func(_i: int) -> void: refresh())
	refresh()


## S8-15: from behind, the crosshair stands on what the player's eyes aim at; from in front there is none.
func _process(_delta: float) -> void:
	var p := _interactor.body as PlayerController
	_crosshair.visible = p == null or not p.sees_own_face()
	var at := _crosshair.get_viewport_rect().size * 0.5
	if p != null and not p.sees_from_eyes() and _crosshair.visible:
		var aim := _interactor.aim_point()
		if not p.view.is_position_behind(aim):
			at = p.view.unproject_position(aim)
	_crosshair.position = at - _crosshair.size * 0.5


## Redraws the slots and the selection highlight.
func refresh() -> void:
	for i in _slots.size():
		_slots[i].show_slot(_inventory.slot(i), _registry, str(i + 1))
		_slots[i].set_mark("selected" if i == _interactor.selected else "")
	_name.text = selected_name(_inventory.slot(_interactor.selected), _registry)


## The name shown above the hotbar for the selected slot ("" when it is empty).
static func selected_name(slot: Dictionary, registry: ItemRegistry) -> String:
	return registry.display_name(str(slot.item)) if not slot.is_empty() else ""
