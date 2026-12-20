class_name DebugConsole
extends CanvasLayer
## Press / to type a debug command (Enter runs it, Esc cancels). Output shows on screen for a few
## seconds and is printed to the log. Systems add commands with add_command("name", callable). The
## callable returns the text to show and takes either no arguments or one PackedStringArray with
## the words typed after the command (`/dropnext 123` -> ["123"]).

const SHOW_SECONDS := 8.0

var _commands: Dictionary = {}
var _edit: LineEdit
var _output: Label
var _hide_at := 0.0


## Registers `/name`. `fn` returns the text to show; see the class comment for arguments.
func add_command(command: String, fn: Callable) -> void:
	_commands[command] = fn


## Runs a line such as "/hash". Returns the output (also shown and printed).
func run(line: String) -> String:
	var words := line.strip_edges().trim_prefix("/").split(" ", false)
	var command := words[0].to_lower() if words.size() > 0 else ""
	var args := words.slice(1)
	var out: String
	if _commands.has(command):
		var fn: Callable = _commands[command]
		out = str(fn.call(args) if fn.get_argument_count() > 0 else fn.call())
	else:
		var names := _commands.keys()
		names.sort()
		out = Strings.t("debug.unknown", {"command": command, "commands": ", /".join(names)})
	print("/%s -> %s" % [" ".join(words), out])
	if _output != null:
		_output.text = out
		_output.visible = true
		_hide_at = Time.get_ticks_msec() / 1000.0 + SHOW_SECONDS
	return out


func _ready() -> void:
	layer = 10
	_output = Label.new()
	_output.position = Vector2(12, 12)
	_output.add_theme_font_size_override("font_size", 18)
	_output.add_theme_color_override("font_outline_color", Color.BLACK)
	_output.add_theme_constant_override("outline_size", 4)
	_output.visible = false
	add_child(_output)
	_edit = LineEdit.new()
	_edit.position = Vector2(12, 44)
	_edit.custom_minimum_size = Vector2(320, 0)
	_edit.visible = false
	_edit.text_submitted.connect(_on_submitted)
	add_child(_edit)


func _process(_delta: float) -> void:
	if _output.visible and Time.get_ticks_msec() / 1000.0 > _hide_at:
		_output.visible = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if not _edit.visible and event.keycode == KEY_SLASH:
		_open()
		get_viewport().set_input_as_handled()
	elif _edit.visible and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _open() -> void:
	_edit.visible = true
	_edit.text = "/"
	_edit.grab_focus()
	_edit.caret_column = 1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close() -> void:
	_edit.release_focus()
	_edit.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_submitted(text: String) -> void:
	_close()
	if text.strip_edges() not in ["", "/"]:
		run(text)
