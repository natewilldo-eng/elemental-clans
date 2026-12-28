class_name SettingsPanel
extends PanelContainer
## This player's own settings: memory stones, comfort view, field of view, music, graphics. Each is saved as it is
## changed (GameSettings) and told by `changed`, so that a running world can follow at once (S5-25). Shown over the
## main menu and, in a world, by SettingsWindow.

signal changed(key: String)
signal closed
## "Save and leave" was pressed (only in a world).
signal leave_pressed
## "I have played here on another computer" was pressed (only for a guest in a world, S6-11).
signal switch_pressed

## True in a world: with a way back to the main menu.
var in_world := false
var guest := false
## S6-22: how hard the dangers of the world are, for whoever hosts it ("": not shown), and the choice of another.
var difficulty := ""
signal difficulty_chosen(level: String)
## S18-4: whether snow falls all year in this world (a bool; null: not this player's to say), and the host's choice.
var snow_always: Variant = null
signal snow_chosen(always: bool)


func _ready() -> void:
	name = "SettingsPanel"
	HavenLook.dress(self, 20)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var title := Label.new()
	title.text = Strings.t("ui.menu.settings")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	_slider(box, "MusicVolume", 0.0, 100.0, GameSettings.get_float(GameSettings.MUSIC_VOLUME, 0.0, 1.0) * 100.0,
		func(v: float) -> String: return Strings.t("ui.menu.music", {"percent": int(v)}) if v > 0.0 else Strings.t("ui.menu.music_off"),
		func(v: float) -> void: _change(GameSettings.MUSIC_VOLUME, v / 100.0))
	# Graphics quality (S4-13): Low, Medium or High.
	var row := HBoxContainer.new()
	var label := Label.new()
	label.custom_minimum_size = Vector2(170, 0)
	label.text = Strings.t("ui.menu.graphics")
	row.add_child(label)
	var gfx := OptionButton.new()
	gfx.name = "GraphicsQuality"
	gfx.tooltip_text = Strings.t("ui.menu.graphics_tip")
	gfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for level: String in GraphicsQuality.LEVELS:
		gfx.add_item(Strings.t(GraphicsQuality.LABELS[level]))
	gfx.selected = GraphicsQuality.LEVELS.find(GraphicsQuality.current())
	gfx.item_selected.connect(func(i: int) -> void:
		GraphicsQuality.save(GraphicsQuality.LEVELS[i])
		changed.emit(GameSettings.GRAPHICS_QUALITY))
	row.add_child(gfx)
	box.add_child(row)
	_slider(box, "FieldOfView", GameSettings.FOV_MIN, GameSettings.FOV_MAX, GameSettings.get_float(GameSettings.FIELD_OF_VIEW, GameSettings.FOV_MIN, GameSettings.FOV_MAX),
		func(v: float) -> String: return Strings.t("ui.menu.field_of_view", {"degrees": int(v)}),
		func(v: float) -> void: _change(GameSettings.FIELD_OF_VIEW, v))
	_tick(box, "ComfortView", "ui.menu.comfort_view", GameSettings.COMFORT_VIEW).tooltip_text = Strings.t("ui.menu.comfort_view_tip")
	_tick(box, "FirstSteps", "ui.menu.first_steps", GameSettings.SHOW_FIRST_STEPS).tooltip_text = Strings.t("ui.menu.first_steps_tip")
	_tick(box, "SoftDark", "ui.menu.soft_dark", GameSettings.SOFT_DARK).tooltip_text = Strings.t("ui.menu.soft_dark_tip")
	_tick(box, "GuidingBreeze", "ui.menu.breeze", GameSettings.GUIDING_BREEZE).tooltip_text = Strings.t("ui.menu.breeze_tip")
	_tick(box, "MemoryStones", "ui.menu.show_memory_stones", GameSettings.SHOW_MEMORY_STONES)
	if difficulty != "":
		var hard := HBoxContainer.new()
		var hard_label := Label.new()
		hard_label.custom_minimum_size = Vector2(170, 0)
		hard_label.text = Strings.t("difficulty.this_world")
		hard.add_child(hard_label)
		hard.add_child(Difficulty.button(difficulty, func(level: String) -> void: difficulty_chosen.emit(level)))
		box.add_child(hard)
	if snow_always is bool:
		var snow_row := HBoxContainer.new()
		var snow_label := Label.new()
		snow_label.custom_minimum_size = Vector2(170, 0)
		snow_label.text = Strings.t("snow.this_world")
		snow_row.add_child(snow_label)
		var pick := OptionButton.new()
		pick.name = "Snow"
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = Strings.t("snow.tip")
		pick.add_item(Strings.t("snow.in_winter"))
		pick.add_item(Strings.t("snow.all_year"))
		pick.selected = 1 if snow_always else 0
		pick.item_selected.connect(func(i: int) -> void: snow_chosen.emit(i == 1))
		snow_row.add_child(pick)
		box.add_child(snow_row)
	if in_world:
		var hint := Label.new()
		hint.name = "ViewHint"
		hint.text = Strings.t("ui.settings.view_hint") + "\n" + Strings.t("ui.settings.emote_hint")
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(hint)
	var done := Button.new()
	done.name = "Done"
	done.text = Strings.t("ui.look.done")
	done.pressed.connect(func() -> void: closed.emit())
	box.add_child(done)
	if in_world and guest:
		var switch := Button.new()
		switch.name = "Switch"
		switch.text = Strings.t("ui.settings.switch")
		switch.pressed.connect(func() -> void: switch_pressed.emit())
		box.add_child(switch)
	if in_world:
		var leave := Button.new()
		leave.name = "Leave"
		leave.text = Strings.t("ui.settings.leave")
		leave.pressed.connect(func() -> void: leave_pressed.emit())
		box.add_child(leave)


func _change(key: String, value: Variant) -> void:
	GameSettings.set_value(key, value)
	changed.emit(key)


func _tick(box: Control, p_name: String, text_key: String, key: String) -> CheckBox:
	var c := CheckBox.new()
	c.name = p_name
	c.text = Strings.t(text_key)
	c.button_pressed = GameSettings.get_bool(key)
	c.toggled.connect(func(on: bool) -> void: _change(key, on))
	box.add_child(c)
	return c


func _slider(box: Control, p_name: String, lo: float, hi: float, value: float, say: Callable, to: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.custom_minimum_size = Vector2(170, 0)
	label.text = say.call(value)
	row.add_child(label)
	var s := HSlider.new()
	s.name = p_name
	s.min_value = lo
	s.max_value = hi
	s.step = 5.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float) -> void:
		label.text = say.call(v)
		to.call(v))
	row.add_child(s)
	box.add_child(row)
