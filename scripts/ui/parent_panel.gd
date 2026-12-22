class_name ParentPanel
extends PanelContainer
## Parent settings (S3-15), opened from the main menu. The first time, a parent chooses a PIN; after
## that the PIN opens the settings: break time on or off, how long play lasts before a break, how
## long the break is, and an optional real-world task to do after each break. Every change is kept at
## once: there is no Save to forget. Kept on this computer
## only (BreakTime, user://parent.cfg).

signal closed

var timer: BreakTime
var _pin := ""  # the PIN that opened the settings, until the panel closes
var _box: VBoxContainer
var _note: Label


func _ready() -> void:
	timer = BreakTime.load_saved()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.18, 0.24)
	style.border_color = Color(0.45, 0.52, 0.66)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(420, 0)
	_box.add_theme_constant_override("separation", 10)
	margin.add_child(_box)
	_show_start()


## The first view: choose a PIN, or enter it.
func _show_start() -> void:
	_clear()
	_heading("ui.parent.title")
	if not timer.has_pin():
		_text("ui.parent.choose_pin")
		var a := _pin_field("ui.parent.new_pin")
		var b := _pin_field("ui.parent.repeat_pin")
		_buttons({"ui.parent.save_pin": func() -> void:
			if a.text != b.text:
				_note.text = Strings.t("ui.parent.pins_differ")
				return
			var error: String = timer.set_pin(a.text)
			if error != "":
				_note.text = Strings.t("ui.parent.pin_digits")
				return
			timer.save()
			_pin = a.text
			_show_settings()})
	else:
		_text("ui.parent.enter_pin")
		var field := _pin_field("ui.break.pin")
		var open := func() -> void:
			if timer.locked_for() > 0:
				_note.text = Strings.t("ui.break.locked", {"seconds": timer.locked_for()})
			elif timer.check_pin(field.text):
				_pin = field.text
				_show_settings()
			else:
				field.text = ""
				_note.text = Strings.t("ui.break.wrong_pin")
		field.text_submitted.connect(func(_t: String) -> void: open.call())
		_buttons({"ui.parent.open": open})
	_footer()


## The settings themselves (after the PIN).
func _show_settings() -> void:
	_clear()
	_heading("ui.parent.title")
	var on := CheckBox.new()
	on.text = Strings.t("ui.parent.enabled")
	on.button_pressed = timer.enabled
	_box.add_child(on)
	var limit := _choice("ui.parent.limit", BreakTime.LIMIT_CHOICES, timer.limit_minutes)
	var brk := _choice("ui.parent.break", BreakTime.BREAK_CHOICES, timer.break_minutes)
	_text("ui.parent.task")
	var task := LineEdit.new()
	task.max_length = BreakTime.MAX_TASK_LENGTH
	task.placeholder_text = Strings.t("ui.parent.task_example")
	task.text = timer.task
	_box.add_child(task)
	var status := Label.new()
	status.modulate = Color(1, 1, 1, 0.7)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = Strings.t("ui.parent.status", {"minutes": int(timer.played / 60.0), "approved": timer.tasks_approved})
	_box.add_child(status)
	var keep := func(_changed: Variant = null) -> void:
		var error: String = timer.configure(_pin, on.button_pressed, BreakTime.LIMIT_CHOICES[limit.selected],
			BreakTime.BREAK_CHOICES[brk.selected], task.text)
		if error != "":
			_note.text = Strings.t("ui.break.wrong_pin")
			return
		timer.save()
		_note.text = Strings.t("ui.parent.now_on" if timer.enabled else "ui.parent.now_off")
	on.toggled.connect(keep)
	limit.item_selected.connect(keep)
	brk.item_selected.connect(keep)
	task.text_changed.connect(keep)
	_footer()
	_note.text = Strings.t("ui.parent.now_on" if timer.enabled else "ui.parent.now_off")


func _footer() -> void:
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_box.add_child(_note)
	var privacy := Label.new()
	privacy.text = Strings.t("ui.parent.privacy")
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy.modulate = Color(1, 1, 1, 0.55)
	_box.add_child(privacy)
	var close := Button.new()
	close.text = Strings.t("ui.parent.close")
	close.pressed.connect(func() -> void:
		_pin = ""
		closed.emit())
	_box.add_child(close)


func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _heading(key: String) -> void:
	var l := Label.new()
	l.text = Strings.t(key)
	l.add_theme_font_size_override("font_size", 24)
	_box.add_child(l)


func _text(key: String) -> void:
	var l := Label.new()
	l.text = Strings.t(key)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)


func _pin_field(placeholder_key: String) -> LineEdit:
	var e := LineEdit.new()
	e.secret = true
	e.max_length = BreakTime.MAX_PIN_LENGTH
	e.placeholder_text = Strings.t(placeholder_key)
	_box.add_child(e)
	return e


func _choice(label_key: String, minutes: Array, current: int) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Strings.t(label_key)
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	var o := OptionButton.new()
	for m: int in minutes:
		o.add_item(minutes_text(m))
	o.selected = maxi(minutes.find(current), 0)
	row.add_child(o)
	_box.add_child(row)
	return o


func _buttons(actions: Dictionary) -> void:
	for key: String in actions:
		var b := Button.new()
		b.text = Strings.t(key)
		b.pressed.connect(actions[key])
		_box.add_child(b)


## "45 minutes", "1 hour", "1 hour 30 minutes", "2 hours".
static func minutes_text(m: int) -> String:
	if m < 60:
		return Strings.t("ui.parent.minutes", {"n": m})
	var h := m / 60
	var text := Strings.t("ui.parent.hour" if h == 1 else "ui.parent.hours", {"n": h})
	if m % 60 != 0:
		text += " " + Strings.t("ui.parent.minutes", {"n": m % 60})
	return text
