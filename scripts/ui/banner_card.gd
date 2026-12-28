class_name BannerCard
extends CanvasLayer
## S11-1: the big moments (a place made whole, a badge, a prize, somebody coming home), under the compass, one after another: none
## is lost because another came at the same time. While a window is open they wait. Small news stays with InteractPrompt.

const SECONDS := 5.0
const LETTERS_A_SECOND := 13.0
const FADE := 0.4
const TOP := 84.0
const WIDTH := 560.0
## With this many waiting, more are dropped (nobody reads that far).
const MOST := 12

## Callable() -> bool: whether something covers the world now. Unset: never.
var covered: Callable

var _waiting: Array[String] = []
var _panel: PanelContainer
var _text: Label
var _quiet: Dictionary = {}  # text -> true: without the chime
var _task := -1
var _made: Array = []  # its chime, made on a worker thread
var _left := 0.0
var _sound: AudioStreamPlayer


func _ready() -> void:
	layer = 4
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	var style := HavenLook.box(Color(HavenLook.PAPER, 0.96), 14, 8, HavenLook.GOLD, 3)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 8
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	_text = Label.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.custom_minimum_size.x = WIDTH
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 21)
	_text.add_theme_font_override("font", HavenLook.heading())
	_text.add_theme_color_override("font_color", HavenLook.INK)
	_panel.add_child(_text)
	if DisplayServer.get_name() != "headless":
		var out := _made
		_task = WorkerThreadPool.add_task(func() -> void: out.append(BlockSfx.make_chime()), false, "chime")
	_sound = AudioStreamPlayer.new()
	_sound.volume_db = -10.0
	add_child(_sound)


## Shows `text` once those before it have been seen. The same words are not said twice in a row.
## `chime`: with its sound (not where the place itself has one).
func announce(text: String, chime := true) -> void:
	if text == "" or _waiting.size() >= MOST or text in _waiting or (_left > 0.0 and _text.text == text):
		return
	_waiting.append(text)
	_quiet[text] = not chime


func _process(delta: float) -> void:
	step(delta, covered.is_valid() and bool(covered.call()))


func step(delta: float, hidden: bool) -> void:
	_panel.visible = _left > 0.0 and not hidden
	if hidden:
		return
	if _left > 0.0:
		_left -= delta
		_panel.modulate.a = clampf(_left / FADE, 0.0, 1.0)
		_panel.visible = _left > 0.0
	elif not _waiting.is_empty():
		_text.text = _waiting.pop_front()
		_left = maxf(SECONDS, _text.text.length() / LETTERS_A_SECOND)
		_panel.modulate.a = 1.0
		_panel.reset_size()
		_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		var size := _panel.get_combined_minimum_size()
		_panel.offset_left = -size.x / 2.0
		_panel.offset_right = size.x / 2.0
		_panel.offset_top = TOP
		_panel.offset_bottom = TOP + size.y
		_panel.visible = true
		var quiet: bool = _quiet.get(_text.text, false)
		_quiet.erase(_text.text)
		if not quiet and is_inside_tree() and DisplayServer.get_name() != "headless":
			_end_task()
			_sound.stream = _made[0] if not _made.is_empty() else BlockSfx.chime()
			_sound.play()


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _exit_tree() -> void:
	_end_task()


## What is shown now ("": nothing).
func showing() -> String:
	return _text.text if _left > 0.0 else ""
