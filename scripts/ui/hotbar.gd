class_name Hotbar
extends CanvasLayer
## Crosshair plus a row of hotbar slots at the bottom of the screen. Shows each slot's key, item
## name and how many the inventory holds, and highlights the selected slot. Display only.

const SLOT_SIZE := Vector2(96, 52)
const SELECTED_COLOR := Color(1, 0.92, 0.6)
const NORMAL_COLOR := Color(1, 1, 1, 0.75)

var _interactor: BlockInteractor
var _inventory: Inventory
var _registry: ItemRegistry
var _labels: Array[Label] = []
var _panels: Array[PanelContainer] = []


## Call once before adding to the tree.
func setup(interactor: BlockInteractor, inventory: Inventory, registry: ItemRegistry) -> void:
	_interactor = interactor
	_inventory = inventory
	_registry = registry


func _ready() -> void:
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 28)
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
	add_child(row)
	for i in BlockInteractor.HOTBAR_ITEMS.size():
		var panel := PanelContainer.new()
		panel.custom_minimum_size = SLOT_SIZE
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(label)
		row.add_child(panel)
		_panels.append(panel)
		_labels.append(label)

	_inventory.changed.connect(refresh)
	_interactor.selection_changed.connect(func(_i: int) -> void: refresh())
	refresh()


## Redraws counts and the selection highlight.
func refresh() -> void:
	for i in _labels.size():
		var item: String = BlockInteractor.HOTBAR_ITEMS[i]
		_labels[i].text = "%d  %s\n%d" % [(i + 1) % 10, _registry.display_name(item), _inventory.count(item)]
		_panels[i].modulate = SELECTED_COLOR if i == _interactor.selected else NORMAL_COLOR
