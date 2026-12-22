extends Control
## Main menu: Continue (the saved world), Host Game (a new world), Join Game, with name, address
## and port fields. All text comes from data/strings.json. If a saved world exists, Host Game asks
## for a second click first, because the new world will be saved over it.
##
## Command-line shortcuts (after `--`), handy for testing two copies on one PC:
##   --host            host straight away
##   --join=ADDRESS    join straight away
##   --port=N          port for either (default 7777)
##   --name=NAME       display name
##   --world=NAME      save file to use (user://worlds/NAME.json; default "world")
##   --continue        continue the saved world straight away
##   --player-id=ID    play as this player ID instead of the saved one (two copies on one PC
##                     share the saved ID, and a host refuses the same player twice)

var _name_edit: LineEdit
var _address_edit: LineEdit
var _port_edit: LineEdit
var _message: Label
var _continue_button: Button
var _host_button: Button
## True after a first click on Host Game while a save exists.
var _confirm_new := false
## True when the name came from `--name=` (testing two copies on one PC): it is not saved then.
var _name_from_cmdline := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world="):
			MultiplayerManager.world_name = a.trim_prefix("--world=")
		elif a.begins_with("--player-id="):
			GameSettings.override_id = a.trim_prefix("--player-id=")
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

	var remembered := GameSettings.saved_name()
	_name_edit = _field(box, "ui.player_name", remembered if not remembered.is_empty() else Strings.t("ui.default_player_name"))
	_name_edit.max_length = MultiplayerManager.MAX_NAME_LENGTH

	var character := Button.new()
	character.name = "Character"
	character.text = Strings.t("ui.look.button")
	character.pressed.connect(open_character)
	box.add_child(character)

	_continue_button = Button.new()
	_continue_button.text = Strings.t("ui.continue")
	_continue_button.disabled = not WorldSaver.has_save(MultiplayerManager.world_name)
	_continue_button.pressed.connect(_on_continue_pressed)
	box.add_child(_continue_button)

	_host_button = Button.new()
	_host_button.text = Strings.t("ui.host_game")
	_host_button.pressed.connect(_on_host_pressed)
	box.add_child(_host_button)
	# What friends type to join this PC once it hosts (nothing without a network).
	var here := lan_addresses(IP.get_local_addresses())
	if not here.is_empty():
		var lan := Label.new()
		lan.name = "LanAddress"
		lan.text = Strings.t("ui.lan_address", {"address": Strings.t("ui.lan_or").join(here)})
		lan.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lan.add_theme_font_size_override("font_size", 13)
		lan.modulate = Color(1, 1, 1, 0.75)
		box.add_child(lan)

	var where := HBoxContainer.new()
	where.add_theme_constant_override("separation", 10)
	box.add_child(where)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.add_child(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(90, 0)
	where.add_child(right)
	_address_edit = _field(left, "ui.address", "127.0.0.1")
	_port_edit = _field(right, "ui.port", str(MultiplayerManager.DEFAULT_PORT))

	var join_button := Button.new()
	join_button.text = Strings.t("ui.join_game")
	join_button.pressed.connect(_on_join_pressed)
	box.add_child(join_button)

	# S4-15: Peaceful, for new worlds (a world keeps the setting it was made with).
	var peaceful := CheckBox.new()
	peaceful.name = "Peaceful"
	peaceful.text = Strings.t("ui.menu.peaceful")
	peaceful.tooltip_text = Strings.t("ui.menu.peaceful_tip")
	peaceful.button_pressed = GameSettings.get_bool(GameSettings.PEACEFUL_NEW_WORLDS)
	peaceful.toggled.connect(func(on: bool) -> void: GameSettings.set_value(GameSettings.PEACEFUL_NEW_WORLDS, on))
	box.add_child(peaceful)

	var settings := Button.new()
	settings.name = "Settings"
	settings.text = Strings.t("ui.menu.settings")
	settings.pressed.connect(open_settings)
	box.add_child(settings)

	# Break time (S3-15): optional, set by a parent with a PIN.
	var parent_button := Button.new()
	parent_button.text = Strings.t("ui.parent.button")
	parent_button.pressed.connect(open_parent_settings)
	box.add_child(parent_button)

	var quit_button := Button.new()
	quit_button.text = Strings.t("ui.quit")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit_button)


## Opens this player's settings over the menu: view, music, graphics, memory stones (each saved at once).
func open_settings() -> void:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var shade := _over(panel)
	var title := Label.new()
	title.text = Strings.t("ui.menu.settings")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	# Optional layers can be turned off per player (saved in user://settings.cfg).
	var stones := CheckBox.new()
	stones.text = Strings.t("ui.menu.show_memory_stones")
	stones.button_pressed = GameSettings.get_bool(GameSettings.SHOW_MEMORY_STONES)
	stones.toggled.connect(func(on: bool) -> void: GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, on))
	box.add_child(stones)
	# Comfort view (S3-18): less camera motion, and the field of view (saved per player).
	var comfort := CheckBox.new()
	comfort.name = "ComfortView"
	comfort.text = Strings.t("ui.menu.comfort_view")
	comfort.tooltip_text = Strings.t("ui.menu.comfort_view_tip")
	comfort.button_pressed = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	comfort.toggled.connect(func(on: bool) -> void: GameSettings.set_value(GameSettings.COMFORT_VIEW, on))
	box.add_child(comfort)
	var fov_row := HBoxContainer.new()
	var fov_label := Label.new()
	fov_label.custom_minimum_size = Vector2(170, 0)
	fov_row.add_child(fov_label)
	var fov := HSlider.new()
	fov.name = "FieldOfView"
	fov.min_value = GameSettings.FOV_MIN
	fov.max_value = GameSettings.FOV_MAX
	fov.step = 5.0
	fov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fov.value = GameSettings.get_float(GameSettings.FIELD_OF_VIEW, GameSettings.FOV_MIN, GameSettings.FOV_MAX)
	fov_label.text = Strings.t("ui.menu.field_of_view", {"degrees": int(fov.value)})
	fov.value_changed.connect(func(v: float) -> void:
		fov_label.text = Strings.t("ui.menu.field_of_view", {"degrees": int(v)})
		GameSettings.set_value(GameSettings.FIELD_OF_VIEW, v))
	fov_row.add_child(fov)
	box.add_child(fov_row)
	# Music (S5-22): how loud, down to off (saved per player).
	var music_row := HBoxContainer.new()
	var music_label := Label.new()
	music_label.custom_minimum_size = Vector2(170, 0)
	music_row.add_child(music_label)
	var music := HSlider.new()
	music.name = "MusicVolume"
	music.max_value = 100.0
	music.step = 5.0
	music.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music.value = GameSettings.get_float(GameSettings.MUSIC_VOLUME, 0.0, 1.0) * 100.0
	var say_music := func(v: float) -> void:
		music_label.text = Strings.t("ui.menu.music", {"percent": int(v)}) if v > 0.0 else Strings.t("ui.menu.music_off")
	say_music.call(music.value)
	music.value_changed.connect(func(v: float) -> void:
		say_music.call(v)
		GameSettings.set_value(GameSettings.MUSIC_VOLUME, v / 100.0))
	music_row.add_child(music)
	box.add_child(music_row)
	# Graphics quality (S4-13): Low, Medium or High (saved per player).
	var gfx_row := HBoxContainer.new()
	var gfx_label := Label.new()
	gfx_label.custom_minimum_size = Vector2(170, 0)
	gfx_label.text = Strings.t("ui.menu.graphics")
	gfx_row.add_child(gfx_label)
	var gfx := OptionButton.new()
	gfx.name = "GraphicsQuality"
	gfx.tooltip_text = Strings.t("ui.menu.graphics_tip")
	gfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for level: String in GraphicsQuality.LEVELS:
		gfx.add_item(Strings.t(GraphicsQuality.LABELS[level]))
	gfx.selected = GraphicsQuality.LEVELS.find(GraphicsQuality.current())
	gfx.item_selected.connect(func(i: int) -> void: GraphicsQuality.save(GraphicsQuality.LEVELS[i]))
	gfx_row.add_child(gfx)
	box.add_child(gfx_row)
	var done := Button.new()
	done.name = "Done"
	done.text = Strings.t("ui.look.done")
	done.pressed.connect(shade.queue_free)
	box.add_child(done)


## Opens "Your character" over the menu.
func open_character() -> void:
	var panel := CharacterPanel.new()
	panel.name = "CharacterPanel"
	var shade := _over(panel)
	panel.closed.connect(shade.queue_free)


## Opens the parent settings over the menu (S3-15).
func open_parent_settings() -> void:
	var panel := ParentPanel.new()
	panel.name = "ParentPanel"
	var shade := _over(panel)
	panel.closed.connect(shade.queue_free)


## Puts `panel` in the middle of the screen with the menu darkened behind it. Returns what to free after.
func _over(panel: Control) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var solid := StyleBoxFlat.new()  # (or the menu shows through it)
	solid.bg_color = Color(0.15, 0.18, 0.23)
	solid.set_corner_radius_all(8)
	solid.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", solid)
	center.add_child(panel)
	return shade


func _field(parent: Node, label_key: String, value: String) -> LineEdit:
	var label := Label.new()
	label.text = Strings.t(label_key)
	parent.add_child(label)
	var edit := LineEdit.new()
	edit.text = value
	parent.add_child(edit)
	return edit


## The home-network addresses among `all` (IPv4, the private ranges), the likeliest first; two at most.
static func lan_addresses(all: PackedStringArray) -> PackedStringArray:
	var ranked: Array = [[], [], []]
	for a in all:
		var parts := a.split(".")
		if parts.size() != 4:
			continue
		if a.begins_with("192.168."):
			ranked[0].append(a)
		elif a.begins_with("10."):
			ranked[1].append(a)
		elif parts[0] == "172" and parts[1].to_int() >= 16 and parts[1].to_int() <= 31:
			ranked[2].append(a)
	return PackedStringArray((ranked[0] + ranked[1] + ranked[2]).slice(0, 2))


## Parses the port field. Returns -1 if it is not a whole number from 1 to 65535.
static func parse_port(text: String) -> int:
	var s := text.strip_edges()
	if not s.is_valid_int():
		return -1
	var p := s.to_int()
	return p if p >= 1 and p <= 65535 else -1


## Player-facing message for a failed WorldSave.load() (error "not_found", "corrupt",
## "newer_version" or anything else).
static func load_error_message(error: String) -> String:
	var key := "save." + error
	return Strings.t(key) if Strings.has(key) else Strings.t("save.load_failed", {"error": error})


func _on_continue_pressed() -> void:
	var port := parse_port(_port_edit.text)
	if port < 0:
		_message.text = Strings.t("net.bad_port")
		return
	var save := WorldSave.load(WorldSaver.path_for(MultiplayerManager.world_name))
	if not save.ok:
		_message.text = load_error_message(str(save.error))
		return
	_remember_name()
	if MultiplayerManager.host(port, _name_edit.text, 0, save) != OK:
		_message.text = Strings.t("net.host_failed", {"port": port})


## Hosts a new world. `confirmed` skips the "replace your saved world?" step.
func _on_host_pressed(confirmed: bool = false) -> void:
	var port := parse_port(_port_edit.text)
	if port < 0:
		_message.text = Strings.t("net.bad_port")
		return
	if WorldSaver.has_save(MultiplayerManager.world_name) and not (confirmed or _confirm_new):
		_confirm_new = true
		_host_button.text = Strings.t("ui.confirm_new_world")
		_message.text = Strings.t("save.new_world_warning")
		return
	_remember_name()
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
	_remember_name()
	if MultiplayerManager.join(address, port, _name_edit.text) != OK:
		_message.text = Strings.t("net.join_failed", {"address": address, "port": port})
		return
	_message.text = Strings.t("ui.connecting", {"address": address, "port": port})


## Keeps the typed name for next time (not one given on the command line).
func _remember_name() -> void:
	if not _name_from_cmdline:
		GameSettings.save_name(_name_edit.text.strip_escapes())


func _run_command_line(args: PackedStringArray) -> void:
	var action := ""
	for a in args:
		if a == "--host":
			action = "host"
		elif a == "--continue":
			action = "continue"
		elif a.begins_with("--join="):
			action = "join"
			_address_edit.text = a.trim_prefix("--join=")
		elif a.begins_with("--port="):
			_port_edit.text = a.trim_prefix("--port=")
		elif a.begins_with("--name="):
			_name_edit.text = a.trim_prefix("--name=")
			_name_from_cmdline = true
	# Only the first menu of a run follows the command line, not a return after leaving a game.
	if action == "" or MultiplayerManager.get_meta("cmdline_used", false):
		return
	MultiplayerManager.set_meta("cmdline_used", true)
	match action:
		"host": _on_host_pressed(true)  # a deliberate flag: no confirmation step
		"continue": _on_continue_pressed()
		_: _on_join_pressed()
