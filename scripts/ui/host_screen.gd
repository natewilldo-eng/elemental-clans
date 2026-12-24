class_name HostScreen
extends CanvasLayer
## S5-20: what a parent sees who keeps a world open without playing in it: how to join, who is playing and the
## time each has left, and, once the PIN is typed, the buttons to approve a task, end a break or give more time.
## The world runs behind it but nothing of it is drawn. The window asks for attention when a task is waiting.

signal save_pressed
signal parent_pressed
## Save and go back to the main menu.
signal leave_pressed

## The buttons lock again after this long without being used (seconds).
const LOCK_AFTER := 300.0

var timer: BreakTime
var sync: ParentSync
var addresses: PackedStringArray = []
var times := PlayerTimes.new()

var _nobody: Label
var _pin: LineEdit
var _unlock: Button
var _note: Label
var _leave: Button
var _sure_left := 0.0
var _unlocked_left := 0.0
var _phases: Dictionary = {}  # peer -> the phase it was last seen in


func setup(p_timer: BreakTime, p_sync: ParentSync, p_addresses: PackedStringArray) -> void:
	timer = p_timer
	sync = p_sync
	addresses = p_addresses


func _ready() -> void:
	layer = 1  # under the parent settings and the save message
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.14, 0.18)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.theme = HavenLook.night()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	_label(box, Strings.t("ui.keep.title"), 32)
	_label(box, Strings.t("ui.keep.how"), 15)
	if not addresses.is_empty():
		_label(box, Strings.t("ui.keep.address", {"address": Strings.t("ui.lan_or").join(addresses)}), 15)
	box.add_child(HSeparator.new())
	_label(box, Strings.t("ui.parent.now_playing"), 20)
	_nobody = _label(box, Strings.t("ui.keep.nobody"), 16)
	_nobody.modulate = Color(1, 1, 1, 0.65)
	times.name = "Times"
	times.sync = sync
	times.can_act = false
	times.add_theme_constant_override("separation", 6)
	times.acted.connect(func() -> void: _unlocked_left = LOCK_AFTER)
	box.add_child(times)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_pin = LineEdit.new()
	_pin.name = "Pin"
	_pin.secret = true
	_pin.max_length = BreakTime.MAX_PIN_LENGTH
	_pin.placeholder_text = Strings.t("ui.break.pin")
	_pin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pin.text_submitted.connect(func(_t: String) -> void: toggle_lock())
	row.add_child(_pin)
	_unlock = Button.new()
	_unlock.name = "Unlock"
	_unlock.pressed.connect(toggle_lock)
	row.add_child(_unlock)
	_note = _label(box, "", 15)
	_note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	box.add_child(HSeparator.new())
	_button(box, "Parent", "ui.parent.button_world").pressed.connect(func() -> void: parent_pressed.emit())
	_button(box, "Save", "ui.keep.save").pressed.connect(func() -> void: save_pressed.emit())
	_leave = _button(box, "Leave", "ui.keep.leave")
	_leave.pressed.connect(_on_leave)
	refresh()


## Types the PIN in (what is in the field), or locks the buttons again.
func toggle_lock() -> void:
	if times.can_act:
		lock()
		return
	var typed := _pin.text
	_pin.text = ""
	if timer.locked_for() > 0:
		_note.text = Strings.t("ui.break.locked", {"seconds": timer.locked_for()})
	elif timer.check_pin(typed):
		_note.text = ""
		_unlocked_left = LOCK_AFTER
		times.can_act = true
		refresh()
	else:
		_note.text = Strings.t("ui.break.wrong_pin")


func lock() -> void:
	times.can_act = false
	_note.text = ""
	refresh()


## Shows everything as it is now.
func refresh() -> void:
	times.refresh()
	_nobody.visible = times.get_child_count() == 0
	_pin.visible = timer.has_pin() and not times.can_act
	_unlock.visible = timer.has_pin()
	_unlock.text = Strings.t("ui.keep.lock" if times.can_act else "ui.keep.unlock")
	if not timer.has_pin():
		_note.text = Strings.t("ui.keep.no_pin")
	elif _note.text == Strings.t("ui.keep.no_pin"):
		_note.text = ""


func _process(delta: float) -> void:
	if times.can_act:
		_unlocked_left -= delta
		if _unlocked_left <= 0.0:
			lock()
	if _sure_left > 0.0:
		_sure_left -= delta
		if _sure_left <= 0.0:
			_leave.text = Strings.t("ui.keep.leave")
	refresh()
	if waiting_task() and DisplayServer.get_name() != "headless":
		DisplayServer.window_request_attention()


## True once each time a task starts to wait for a parent.
func waiting_task() -> bool:
	var found := false
	for peer: int in sync.clocks:
		var clock: BreakTime = sync.clocks[peer]
		var now := clock.phase() if clock.enabled else "off"
		if now == "task" and _phases.get(peer) != "task":
			found = true
		_phases[peer] = now
	for peer: int in _phases.keys():
		if not sync.clocks.has(peer):
			_phases.erase(peer)
	return found


## Leaving ends the game for everyone in it: asked twice while someone is.
func _on_leave() -> void:
	if not sync.clocks.is_empty() and _sure_left <= 0.0:
		_sure_left = 8.0
		_leave.text = Strings.t("ui.keep.leave_sure", {"n": sync.clocks.size()})
		return
	leave_pressed.emit()


func _label(parent: Node, text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	parent.add_child(l)
	return l


func _button(parent: Node, p_name: String, key: String) -> Button:
	var b := Button.new()
	b.name = p_name
	b.text = Strings.t(key)
	parent.add_child(b)
	return b
