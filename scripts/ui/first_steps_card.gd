class_name FirstStepsCard
extends CanvasLayer
## S6-14: a small card in the corner with the next of a new player's first steps (FirstSteps). H puts it away, the settings
## (F2) bring it back. How far they are is this player's own (GameSettings), the same in every world.

const CHECK_SECONDS := 0.5
## How long a finished step, and the last words, stay.
const TICK_SECONDS := 1.6
const LAST_SECONDS := 14.0

## Which step is shown: a number, FirstSteps.UNDECIDED or FirstSteps.DONE.
var step := FirstSteps.UNDECIDED

var _booklet: BookletSync
var _pack: Inventory
var _body: Node3D
var _card: PanelContainer
var _title: Label
var _text: Label
var _opened: Dictionary = {}
var _walked := 0.0
var _last := Vector3.INF
var _since := 0.0
var _pause := 0.0  # the step just done is still shown
var _shown := true

const DONE_MARK := "\u2713 "


func setup(booklet: BookletSync, pack: Inventory, body: Node3D) -> void:
	_booklet = booklet
	_pack = pack
	_body = body


func _ready() -> void:
	layer = 3
	step = int(GameSettings.get_float(GameSettings.FIRST_STEPS))
	_shown = GameSettings.get_bool(GameSettings.SHOW_FIRST_STEPS)
	_card = PanelContainer.new()
	_card.position = Vector2(16, 56)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.93, 0.87, 0.73, 0.94)
	style.border_color = Color(0.45, 0.29, 0.17)
	style.border_width_left = 5
	style.set_corner_radius_all(5)
	style.set_content_margin_all(12)
	_card.add_theme_stylebox_override("panel", style)
	add_child(_card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	_title = _label(column, 16, Color(0.6, 0.38, 0.08))
	_title.add_theme_font_override("font", HavenLook.heading())
	_text = _label(column, 17, Color(0.25, 0.18, 0.11))
	_text.custom_minimum_size = Vector2(290, 0)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(column, 13, Color(0.25, 0.18, 0.11, 0.6)).text = Strings.t("first.hide")
	show_step()


func _label(into: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	into.add_child(l)
	return l


func is_showing() -> bool:
	return _card.visible


## S13-1: out of the way for now (the story's last scene).
var put_away := false


func _process(delta: float) -> void:
	if step >= FirstSteps.DONE:
		_pause -= delta
		_card.visible = _shown and _pause > 0.0
		return
	if _body != null and is_instance_valid(_body):
		var at := _body.global_position
		if _last.is_finite() and at.distance_to(_last) < 3.0:  # (not being put somewhere)
			_walked += Vector2(at.x - _last.x, at.z - _last.z).length()
		_last = at
	visible = not put_away
	if _card.size.y > _card.get_combined_minimum_size().y:  # (the words know their height only once they are laid out)
		_card.reset_size()
	for p in get_tree().get_nodes_in_group(&"ui_panel"):
		if p.is_open():
			_opened[str(p.name)] = true
			visible = false  # (it would show through the panel)
	_pause -= delta
	_since += delta
	if _since >= CHECK_SECONDS and _pause <= 0.0:
		_since = 0.0
		check()


## Looks whether the step shown is done, and goes on to the next.
func check() -> void:
	if step == FirstSteps.UNDECIDED:
		if _booklet.known():
			_go_to(FirstSteps.start(_booklet.mine))
		return
	var all := FirstSteps.steps()
	if _title.text.begins_with(DONE_MARK):
		_go_to(step + 1 if step + 1 < all.size() else FirstSteps.DONE)
		if step == FirstSteps.DONE:
			_pause = LAST_SECONDS
	elif FirstSteps.is_done(all[step], _booklet.mine, _walked, _pack, _opened):
		_title.text = DONE_MARK + _title.text
		_pause = TICK_SECONDS


func _go_to(to: int) -> void:
	step = to
	GameSettings.set_value(GameSettings.FIRST_STEPS, float(step))
	show_step()


## Puts the step's words on the card.
func show_step() -> void:
	var all := FirstSteps.steps()
	_card.visible = _shown and step >= 0 and step < all.size()
	if step >= 0 and step < all.size():
		_title.text = Strings.t("first.title", {"n": step + 1, "all": all.size()})
		_text.text = Strings.t(str(all[step].words))
	else:
		_title.text = Strings.t("first.done_title")
		_text.text = Strings.t("first.done")
	_card.reset_size()


## The setting was changed (F2, or H). Turned on again after the last step, they begin anew.
func set_shown(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	_pause = 0.0
	if on and step >= FirstSteps.DONE:
		_opened.clear()
		_walked = 0.0
		_go_to(0)  # (what is in the booklet already is ticked off as they go)
	else:
		show_step()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H and _card.visible:
		GameSettings.set_value(GameSettings.SHOW_FIRST_STEPS, false)
		set_shown(false)
		get_viewport().set_input_as_handled()
