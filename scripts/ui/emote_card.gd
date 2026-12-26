class_name EmoteCard
extends CanvasLayer
## S9-3: G: a small card over the hotbar with what your player can do (Emotes): the number keys choose while it is up. It
## goes away by itself, and nothing else stops meanwhile: you can walk on with it open.

const UP_SECONDS := 6.0

## Callable() -> PlayerController: this peer's own player, or null.
var player: Callable
var _card: PanelContainer
var _left := 0.0


func _ready() -> void:
	layer = 4
	_card = TravelPanel._box(12)
	_card.name = "Card"
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_bottom = -168
	_card.offset_top = -168
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	var words := PackedStringArray()
	for i in Emotes.KINDS.size():
		words.append("%d  %s" % [i + 1, Strings.t("emote.%s" % Emotes.KINDS[i])])
	for line: Array in [["     ".join(words), 19], [Strings.t("emote.hint"), 13]]:
		var l := TravelPanel._label(line[0], line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(l)


func is_up() -> bool:
	return _card.visible


func show_card(on: bool) -> void:
	_card.visible = on
	_left = UP_SECONDS if on else 0.0


func _process(delta: float) -> void:
	if _card.visible:
		_left -= delta
		if _left <= 0.0:
			show_card(false)


# (_input, not _unhandled_input: the number keys belong to the card before the hotbar while it is up.)
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or get_viewport().gui_get_focus_owner() != null:
		return
	var slot: int = event.physical_keycode - KEY_1
	if event.keycode == KEY_G and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		show_card(not is_up())
	elif is_up() and slot >= 0 and slot < Emotes.KINDS.size():
		var p: Variant = player.call() if player.is_valid() else null
		show_card(false)
		if p is PlayerController:
			(p as PlayerController).start_emote(Emotes.KINDS[slot])
	else:
		return
	get_viewport().set_input_as_handled()
