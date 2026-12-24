class_name DialogueBox
extends CanvasLayer
## Speech from NPCs, in a panel above the hotbar: the speaker's name and their line. While the host
## is still making the line it shows the name and a "thinking" mark. A line stays for a few seconds
## (longer lines longer), then fades.

const BASE_SECONDS := 5.0
const SECONDS_PER_CHAR := 0.05
const WIDTH := 640.0

var _npc: NpcSync
var _panel: PanelContainer
var _name: Label
var _line: Label
var _left := 0.0
## The key of the NPC whose line is awaited, or "".
var waiting_for := ""


## Call once before adding to the tree.
func setup(npc: NpcSync) -> void:
	_npc = npc


func _ready() -> void:
	layer = 4
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	_panel.position.y -= 140  # above the hotbar and the hints
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	HavenLook.dress(_panel, 4)
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	_name = Label.new()
	_name.add_theme_color_override("font_color", HavenLook.TITLE)
	column.add_child(_name)
	_line = Label.new()
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(_line)
	_npc.talk_started.connect(show_waiting)
	_npc.line_received.connect(show_line)


## The player asked `display_name` something: show them thinking until the line comes.
func show_waiting(key: String, display_name: String) -> void:
	waiting_for = key
	_name.text = display_name
	_line.text = Strings.t("ui.dialogue.thinking")
	_left = 30.0  # the host answers well before this, or the AI has given up and the script spoke
	_panel.visible = true


## `display_name` says `line`.
func show_line(key: String, display_name: String, line: String) -> void:
	if key == waiting_for:
		waiting_for = ""
	_name.text = display_name
	_line.text = line
	_left = seconds_for(line)
	_panel.visible = true


## How long a line stays up.
static func seconds_for(line: String) -> float:
	return BASE_SECONDS + line.length() * SECONDS_PER_CHAR


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	_left -= delta
	_panel.modulate.a = clampf(_left, 0.0, 1.0)
	if _left <= 0.0:
		_panel.visible = false
		waiting_for = ""
