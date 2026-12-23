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
##   --keep            keep the saved world (or a new one) open without playing (S5-20)
##   --player-id=ID    play as this player ID instead of the saved one (two copies on one PC
##                     share the saved ID, and a host refuses the same player twice)

var _name_edit: LineEdit
var _address_edit: LineEdit
var _port_edit: LineEdit
var _message: Label
var _games_box: VBoxContainer
var lan: LanGames
var _continue_button: Button
var _host_button: Button
## True after a first click on Host Game while a save exists.
var _confirm_new := false
## True when the name came from `--name=` (testing two copies on one PC): it is not saved then.
var _name_from_cmdline := false
## Asking the host for a newer game, while that lasts (S5-37).
var updates: UpdateClient


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world="):
			MultiplayerManager.world_name = a.trim_prefix("--world=")
		elif a.begins_with("--player-id="):
			GameSettings.override_id = a.trim_prefix("--player-id=")
	_build()
	_after_update()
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
	var keep := Button.new()
	keep.name = "Keep"
	keep.text = Strings.t("ui.menu.keep")
	keep.tooltip_text = Strings.t("ui.menu.keep_tip")
	keep.pressed.connect(_on_keep_pressed)
	box.add_child(keep)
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

	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 10)
	box.add_child(both)
	var settings := Button.new()
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.name = "Settings"
	settings.text = Strings.t("ui.menu.settings")
	settings.pressed.connect(open_settings)
	both.add_child(settings)

	# Break time (S3-15): optional, set by a parent with a PIN.
	var parent_button := Button.new()
	parent_button.text = Strings.t("ui.parent.button")
	parent_button.pressed.connect(open_parent_settings)
	parent_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(parent_button)

	var quit_button := Button.new()
	quit_button.text = Strings.t("ui.quit")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit_button)
	_build_games()


## The games being hosted on the home network (S5-25), beside the menu: click one to join it.
func _build_games() -> void:
	var panel := PanelContainer.new()
	panel.name = "Games"
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position.x -= 24
	panel.custom_minimum_size = Vector2(300, 0)
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.15, 0.18, 0.23)
	look.set_corner_radius_all(8)
	look.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", look)
	add_child(panel)
	_games_box = VBoxContainer.new()
	_games_box.add_theme_constant_override("separation", 8)
	panel.add_child(_games_box)
	lan = LanGames.new()
	lan.name = "LanGames"
	lan.found_changed.connect(show_games)
	add_child(lan)
	show_games()


## Shows `lan.games` as they are now.
func show_games() -> void:
	for c in _games_box.get_children():
		_games_box.remove_child(c)
		c.queue_free()
	var title := Label.new()
	title.text = Strings.t("ui.lan.title")
	_games_box.add_child(title)
	if lan.games.is_empty():
		var none := Label.new()
		none.text = Strings.t("ui.lan.none")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_font_size_override("font_size", 13)
		none.modulate = Color(1, 1, 1, 0.65)
		_games_box.add_child(none)
	for key: String in lan.games:
		var g: Dictionary = lan.games[key]
		var b := Button.new()
		b.clip_text = true
		b.text = Strings.t("ui.lan.game", {"name": g.name, "count": g.players})
		if int(g.protocol) != MultiplayerManager.PROTOCOL_VERSION:
			b.text = Strings.t("ui.lan.other_version", {"name": g.name})
			b.disabled = GameUpdate.build() == 0  # (a package can ask the host for its version)
		elif int(g.players) >= int(g.max):
			b.text = Strings.t("ui.lan.full", {"name": g.name})
			b.disabled = true
		b.pressed.connect(join_game.bind(str(g.address), int(g.port)))
		_games_box.add_child(b)


## Joins the game at `address` (a click in the list).
func join_game(address: String, port: int) -> void:
	_address_edit.text = address
	_port_edit.text = str(port)
	_on_join_pressed()


## Opens this player's settings over the menu.
func open_settings() -> void:
	var panel := SettingsPanel.new()
	var shade := _over(panel)
	panel.closed.connect(shade.queue_free)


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


## Keeps this PC's world open for others, without playing in it (S5-20): the saved one, or a new one if there is none.
func _on_keep_pressed() -> void:
	if WorldSaver.has_save(MultiplayerManager.world_name):
		_on_continue_pressed(true)
	else:
		_on_host_pressed(true, true)


func _on_continue_pressed(keeping: bool = false) -> void:
	var port := parse_port(_port_edit.text)
	if port < 0:
		_message.text = Strings.t("net.bad_port")
		return
	var save := WorldSave.load(WorldSaver.path_for(MultiplayerManager.world_name))
	if not save.ok:
		_message.text = load_error_message(str(save.error))
		return
	_remember_name()
	if MultiplayerManager.host(port, _name_edit.text, 0, save, keeping) != OK:
		_message.text = Strings.t("net.host_failed", {"port": port})


## Hosts a new world. `confirmed` skips the "replace your saved world?" step.
func _on_host_pressed(confirmed: bool = false, keeping: bool = false) -> void:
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
	if MultiplayerManager.host(port, _name_edit.text, MultiplayerManager.DEFAULT_WORLD_SEED, {}, keeping) != OK:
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
	if GameUpdate.build() == 0:
		_join_now(address, port)
		return
	# S5-37: first ask whether the host has a newer game to hand on.
	if updates != null:
		return  # (already asking)
	_message.text = Strings.t("update.asking")
	updates = UpdateClient.new()
	updates.name = "UpdateClient"
	updates.key = GameUpdate.public_key()
	updates.dir = GameUpdate.folder()
	add_child(updates)
	updates.answered.connect(func(m: Dictionary) -> void:
		var what := GameUpdate.advice(m, GameUpdate.build())
		if what == "update":
			_message.text = ""
			_offer_update(m, address, port)
			return
		_forget_updates()
		if what == "zip" and int(m.protocol) != MultiplayerManager.PROTOCOL_VERSION:
			_message.text = Strings.t("update.needs_zip")
			return
		_join_now(address, port))
	updates.ask(address, port)


func _forget_updates() -> void:
	if updates != null:
		updates.queue_free()
		updates = null


## Offers the host's newer game `m`; then fetches it and starts again with it, or joins as it is.
func _offer_update(m: Dictionary, address: String, port: int) -> void:
	var panel := UpdatePanel.new()
	panel.name = "UpdatePanel"
	var shade := _over(panel)
	updates.progress.connect(panel.show_progress)
	updates.fetched.connect(func(ok: bool) -> void:
		if not ok:
			panel.show_failed()
			return
		panel.show_restarting()
		var args := GameUpdate.restart_args(GameUpdate.folder(), int(m.build), address, port, _name_edit.text.strip_escapes(),
			RenderingServer.get_current_rendering_driver_name(), OS.get_cmdline_user_args())
		if OS.create_process(OS.get_executable_path(), args) > 0:
			get_tree().quit()
		else:
			panel.show_failed())
	panel.wanted.connect(updates.fetch)
	panel.refused.connect(func() -> void:
		shade.queue_free()
		_forget_updates()
		if int(m.protocol) == MultiplayerManager.PROTOCOL_VERSION:
			_join_now(address, port)
		else:
			_message.text = Strings.t("update.needed"))


## Started from a fresh update: once it has run a moment, it takes the old one's place. Else: clears up after one.
func _after_update() -> void:
	var mine := GameUpdate.build()
	if mine == 0 or MultiplayerManager.has_meta("update_seen"):
		return
	MultiplayerManager.set_meta("update_seen", true)
	if "--updated=%d" % mine in OS.get_cmdline_user_args():
		MultiplayerManager.add_child(UpdateFinisher.new())
	else:
		GameUpdate.tidy(GameUpdate.folder(), mine)


func _join_now(address: String, port: int) -> void:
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
		elif a == "--keep":
			action = "keep"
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
		"keep": _on_keep_pressed()
		_: _on_join_pressed()
