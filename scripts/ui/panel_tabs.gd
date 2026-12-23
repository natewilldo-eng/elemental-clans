class_name PanelTabs
extends CanvasLayer
## S6-14: one menu for all the panels: while one of them is open, a row of tabs over it leads to the others. E is all
## anybody has to remember; the keys on the tabs go straight there, as before.

## [node name of the panel, its key, words]. "Recipes" is the inventory screen, at its recipe book.
const TABS := [["InventoryScreen", "E", "tab.things"], ["Recipes", "C", "tab.recipes"], ["PetsPanel", "P", "tab.pets"], ["BookletPanel", "B", "tab.booklet"],
	["VersesPanel", "V", "tab.verses"], ["WardrobePanel", "O", "tab.outfit"], ["TravelPanel", "T", "tab.players"], ["SettingsWindow", "F2", "tab.settings"]]

## name -> the tab's button.
var buttons: Dictionary = {}

var _panels: Dictionary = {}  # name -> panel (in the group "ui_panel", with is_open and set_open)
var _row: PanelContainer


## Adds `panel`; its node name says which tab it is.
func add_panel(panel: Node) -> void:
	_panels[str(panel.name)] = panel


func _ready() -> void:
	layer = 8  # over the panels
	_row = PanelContainer.new()
	_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.position.y = 3
	_row.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.17, 0.13, 0.97)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(3)
	_row.add_theme_stylebox_override("panel", style)
	add_child(_row)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	_row.add_child(line)
	for t: Array in TABS:
		var b := Button.new()
		b.text = "%s  (%s)" % [Strings.t(t[2]), t[1]]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE  # (Space and Tab belong to the game)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(choose.bind(t[0]))
		line.add_child(b)
		buttons[t[0]] = b


## Goes to the panel behind the tab `tab`.
func choose(tab: String) -> void:
	var panel: Node = _panels.get("InventoryScreen" if tab == "Recipes" else tab)
	if panel == null:
		return
	if tab == "Recipes":
		(panel as InventoryScreen).open_crafting()
	elif not panel.is_open():
		panel.set_open(true)
	refresh()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	var open := ""
	for n: String in _panels:
		if is_instance_valid(_panels[n]) and _panels[n].is_open():
			open = n
	_row.visible = open != ""
	if open != "":
		for tab: String in buttons:
			(buttons[tab] as Button).set_pressed_no_signal(tab == open)
