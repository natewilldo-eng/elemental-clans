class_name SavePanel
extends CanvasLayer
## Host's Save button (top right). It shows while the mouse is free (press Esc), so it never gets
## in the way of building. Also shows a short message after every save, autosaves included.

const MESSAGE_SECONDS := 4.0

## The parent settings were asked for (F4, or the button under Save).
signal parent_pressed

## False: only the messages.
var buttons := true

var _saver: WorldSaver
var _parent: Button
var _button: Button
var _message: Label
var _hide_at := 0.0


func setup(saver: WorldSaver) -> void:
	_saver = saver


func _ready() -> void:
	layer = 5
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.position = Vector2(-12, 12)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.theme = HavenLook.night()
	add_child(box)
	_button = Button.new()
	_button.text = Strings.t("ui.save")
	_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_button.pressed.connect(func() -> void: _saver.save_now())
	box.add_child(_button)
	_parent = Button.new()
	_parent.text = Strings.t("ui.parent.button_world")
	_parent.size_flags_horizontal = Control.SIZE_SHRINK_END
	_parent.pressed.connect(func() -> void: parent_pressed.emit())
	box.add_child(_parent)
	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 4)
	box.add_child(_message)
	_saver.saved.connect(func(r: Dictionary) -> void:
		show_message(Strings.t("save.saved") if r.ok else Strings.t("save.failed", {"error": r.error})))


## Shows `text` under the button for `seconds`.
func show_message(text: String, seconds: float = MESSAGE_SECONDS) -> void:
	if _message == null:
		await ready
	_message.text = text
	_hide_at = Time.get_ticks_msec() / 1000.0 + seconds


func _process(_delta: float) -> void:
	_button.visible = buttons and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	_parent.visible = _button.visible
	if _message.text != "" and Time.get_ticks_msec() / 1000.0 > _hide_at:
		_message.text = ""
