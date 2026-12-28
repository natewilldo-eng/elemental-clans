class_name SettingsWindow
extends CanvasLayer
## S5-25: this player's settings in a world (F2; F2 or Esc closes): SettingsPanel, and the way back to the main menu.

signal changed(key: String)
signal leave_pressed
signal switch_pressed
signal difficulty_chosen(level: String)
signal snow_chosen(always: bool)

## Optional: Callable() -> bool: true while it may not open (the break screen is up).
var blocked: Callable
## This player is a guest in the world (S6-11).
var guest := false
## Optional (whoever hosts): Callable() -> String: how hard the dangers of the world are (S6-22).
var difficulty: Callable
## Optional (whoever hosts): Callable() -> bool: snow falls all year here (S18-4).
var snow_always: Callable
var panel: SettingsPanel
var _root: ColorRect


func _ready() -> void:
	layer = 6
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)


func is_open() -> bool:
	return _root.visible


func set_open(on: bool) -> void:
	if on == is_open() or (on and blocked.is_valid() and blocked.call()):
		return
	if panel != null:
		panel.get_parent().queue_free()
		panel = null
	if on:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(center)
		panel = SettingsPanel.new()
		panel.in_world = true
		panel.guest = guest
		panel.difficulty = difficulty.call() if difficulty.is_valid() else ""
		panel.difficulty_chosen.connect(difficulty_chosen.emit)
		panel.snow_always = snow_always.call() if snow_always.is_valid() else null
		panel.snow_chosen.connect(snow_chosen.emit)
		panel.switch_pressed.connect(switch_pressed.emit)
		panel.changed.connect(changed.emit)
		panel.leave_pressed.connect(leave_pressed.emit)
		panel.closed.connect(set_open.bind(false))
		center.add_child(panel)
	_root.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_F2 or (is_open() and key == KEY_ESCAPE):
		set_open(not is_open())
		get_viewport().set_input_as_handled()
