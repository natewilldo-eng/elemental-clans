class_name ParentWindow
extends CanvasLayer
## S5-18: the parent settings in a world this PC hosts (F4, or the button beside Save): the ParentPanel,
## which asks for the PIN each time it is opened, with a list of who is playing.

signal closed

var timer: BreakTime
var sync: ParentSync
var panel: ParentPanel
## Nobody plays on this PC (S5-20): the mouse always stays free.
var mouse_free := false
var _root: Control


func setup(p_timer: BreakTime, p_sync: ParentSync) -> void:
	timer = p_timer
	sync = p_sync


func _ready() -> void:
	layer = 31  # over the break screen too
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.55)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)


func is_open() -> bool:
	return _root.visible


func set_open(on: bool) -> void:
	if on == is_open():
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
		panel = ParentPanel.new()
		panel.timer = timer
		panel.sync = sync
		panel.closed.connect(set_open.bind(false))
		center.add_child(panel)
	_root.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or mouse_free else Input.MOUSE_MODE_CAPTURED
	if not on:
		closed.emit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_F4 and not (event as InputEventKey).alt_pressed or (is_open() and key == KEY_ESCAPE):
		set_open(not is_open())
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and (event is InputEventKey or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
