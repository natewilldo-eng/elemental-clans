extends Control
## Main menu: Host Game / Join Game with name, address and port fields. All text comes from
## data/strings.json.
##
## Command-line shortcuts (after `--`), handy for testing two copies on one PC:
##   --host            host straight away
##   --join=ADDRESS    join straight away
##   --port=N          port for either (default 7777)
##   --name=NAME       display name

var _name_edit: LineEdit
var _address_edit: LineEdit
var _port_edit: LineEdit
var _message: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_message.text = MultiplayerManager.menu_message
	MultiplayerManager.menu_message = ""
	_run_command_line.call_deferred(OS.get_cmdline_user_args())


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.14, 0.18)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var title := Label.new()
	title.text = Strings.t("ui.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	# Errors and status, right under the title so they are never off screen.
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	box.add_child(_message)

	_name_edit = _field(box, "ui.player_name", Strings.t("ui.default_player_name"))
	_name_edit.max_length = MultiplayerManager.MAX_NAME_LENGTH

	var host_button := Button.new()
	host_button.text = Strings.t("ui.host_game")
	host_button.pressed.connect(_on_host_pressed)
	box.add_child(host_button)

	_address_edit = _field(box, "ui.address", "127.0.0.1")
	_port_edit = _field(box, "ui.port", str(MultiplayerManager.DEFAULT_PORT))

	var join_button := Button.new()
	join_button.text = Strings.t("ui.join_game")
	join_button.pressed.connect(_on_join_pressed)
	box.add_child(join_button)

	var quit_button := Button.new()
	quit_button.text = Strings.t("ui.quit")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit_button)


func _field(parent: Node, label_key: String, value: String) -> LineEdit:
	var label := Label.new()
	label.text = Strings.t(label_key)
	parent.add_child(label)
	var edit := LineEdit.new()
	edit.text = value
	parent.add_child(edit)
	return edit


## Parses the port field. Returns -1 if it is not a whole number from 1 to 65535.
static func parse_port(text: String) -> int:
	var s := text.strip_edges()
	if not s.is_valid_int():
		return -1
	var p := s.to_int()
	return p if p >= 1 and p <= 65535 else -1


func _on_host_pressed() -> void:
	var port := parse_port(_port_edit.text)
	if port < 0:
		_message.text = Strings.t("net.bad_port")
		return
	if MultiplayerManager.host(port, _name_edit.text) != OK:
		_message.text = Strings.t("net.host_failed", {"port": port})


func _on_join_pressed() -> void:
	var port := parse_port(_port_edit.text)
	var address := _address_edit.text.strip_edges()
	if port < 0:
		_message.text = Strings.t("net.bad_port")
		return
	if address.is_empty():
		_message.text = Strings.t("net.bad_address")
		return
	if MultiplayerManager.join(address, port, _name_edit.text) != OK:
		_message.text = Strings.t("net.join_failed", {"address": address, "port": port})
		return
	_message.text = Strings.t("ui.connecting", {"address": address, "port": port})


func _run_command_line(args: PackedStringArray) -> void:
	var action := ""
	for a in args:
		if a == "--host":
			action = "host"
		elif a.begins_with("--join="):
			action = "join"
			_address_edit.text = a.trim_prefix("--join=")
		elif a.begins_with("--port="):
			_port_edit.text = a.trim_prefix("--port=")
		elif a.begins_with("--name="):
			_name_edit.text = a.trim_prefix("--name=")
	# Only the first menu of a run follows the command line, not a return after leaving a game.
	if action == "" or MultiplayerManager.get_meta("cmdline_used", false):
		return
	MultiplayerManager.set_meta("cmdline_used", true)
	if action == "host":
		_on_host_pressed()
	else:
		_on_join_pressed()
