class_name CharacterPanel
extends PanelContainer
## The main menu's "Your character": a boy or a girl, hair, eyes, outfit and all their colours, and the figure
## turning slowly beside them. Every choice is saved at once (PlayerLook); others see it in the next world joined.

signal closed

var look: Array[int] = PlayerLook.saved()
var _figure := PersonFigure.new()
## The looks before the last changes, for Undo: the button of a whole other character is easily pressed for its coat.
var _before: Array = []
var _undo: Button
var _swatches: Dictionary = {}  # part -> Array[Button] (colours)
var _names: Dictionary = {}  # part -> Label (what is chosen)
## The two columns, top to bottom.
const COLUMNS := [["figure", "style", "beard", "hair", "eyes", "skin"], ["outfit", "tunic", "trousers", "boots"]]


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var title := Label.new()
	title.text = Strings.t("ui.look.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	row.add_child(make_stage(_figure))
	for column: Array in COLUMNS:
		var parts := VBoxContainer.new()
		parts.add_theme_constant_override("separation", 6)
		row.add_child(parts)
		for part: String in column:
			_add_part(parts, part)
	var whole := Label.new()
	whole.text = Strings.t("ui.look.whole")
	whole.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(whole)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	for id: String in PlayerLook.READY:
		var one := Button.new()
		one.name = "Ready" + id.capitalize()
		one.text = _named("ui.look.ready.", id)
		one.pressed.connect(func() -> void:
			_change_to(PlayerLook.ready_made(id)))
		buttons.add_child(one)
	var surprise := Button.new()
	surprise.name = "Surprise"
	surprise.text = Strings.t("ui.look.surprise")
	surprise.pressed.connect(func() -> void:
		var other := PlayerLook.for_id(str(randi()))
		if randi() % 3 == 0:
			other = PlayerLook.turned_into(other, PlayerLook.CHOICES.figure.find("man"))
			other[PlayerLook.PARTS.find("beard")] = randi() % PlayerLook.options("beard")
		_change_to(other))
	buttons.add_child(surprise)
	_undo = Button.new()
	_undo.name = "Undo"
	_undo.text = Strings.t("ui.look.undo")
	_undo.pressed.connect(undo)
	buttons.add_child(_undo)
	var done := Button.new()
	done.name = "Done"
	done.text = Strings.t("ui.look.done")
	done.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(done)
	_show()


func _add_part(parts: VBoxContainer, part: String) -> void:
	var i := PlayerLook.PARTS.find(part)
	var label := Label.new()
	label.text = Strings.t(PlayerLook.LABELS[part])
	parts.add_child(label)
	var line := HBoxContainer.new()
	line.name = part.capitalize()
	parts.add_child(line)
	if PlayerLook.CHOICES.has(part):  # one at a time, with a button for the one before and the one after
		for step: int in [-1, 1]:
			var b := Button.new()
			b.name = "Before" if step < 0 else "After"
			b.text = "<" if step < 0 else ">"
			b.custom_minimum_size = Vector2(34, 30)
			b.pressed.connect(func() -> void: choose(i, posmod(look[i] + step, PlayerLook.options(part))))
			line.add_child(b)
			if step < 0:
				_names[part] = Label.new()
				_names[part].custom_minimum_size = Vector2(170, 0)
				_names[part].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				line.add_child(_names[part])
		return
	_swatches[part] = []
	for k in PlayerLook.options(part):
		var b := Button.new()
		b.custom_minimum_size = Vector2(28, 28)
		b.pressed.connect(choose.bind(i, k))
		line.add_child(b)
		(_swatches[part] as Array).append(b)


## Picks number `k` for part number `i`.
func choose(i: int, k: int) -> void:
	var other := PlayerLook.turned_into(look, k) if PlayerLook.PARTS[i] == "figure" else look.duplicate()
	other[i] = k
	_change_to(other)


## Back to the look before the last change.
func undo() -> void:
	if not _before.is_empty():
		look = _before.pop_back()
		_changed()


func _change_to(other: Array[int]) -> void:
	if other != look:
		_before.append(look)
		look = other
		_changed()


func _changed() -> void:
	PlayerLook.save(look)
	_show()


func _show() -> void:
	_undo.disabled = _before.is_empty()
	_figure.build(PlayerLook.colors(look))
	for i in PlayerLook.PARTS.size():
		var part := PlayerLook.PARTS[i]
		if _names.has(part):
			var choice := "ui.look.%s.%s" % [part, PlayerLook.CHOICES[part][look[i]]]
			(_names[part] as Label).text = Strings.t(choice)
			continue
		for k in (_swatches[part] as Array).size():
			var plain := _swatch(PlayerLook.COLORS[part][k], k == look[i])
			for state: String in ["normal", "hover", "pressed"]:
				(_swatches[part][k] as Button).add_theme_stylebox_override(state, plain)


static func _named(prefix: String, id: String) -> String:
	return Strings.t(prefix + id)


static func _swatch(color: Color, chosen: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(6)
	s.set_border_width_all(4 if chosen else 1)
	s.border_color = Color(1, 0.95, 0.75) if chosen else Color(0, 0, 0, 0.4)
	return s


## A little stage with `figure` walking on the spot (the wardrobe uses it too).
static func make_stage(figure: PersonFigure) -> Control:
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(220, 360)
	frame.stretch = true
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	frame.add_child(view)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.15, -3.1)
	cam.rotation.y = PI  # (figures face -Z)
	cam.fov = 42.0
	view.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, PI - 0.6, 0)
	sun.light_energy = 1.1
	view.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.6
	view.add_child(env)
	figure.walking = true
	figure.pace = 0.7
	view.add_child(figure)
	return frame


func _process(delta: float) -> void:
	_figure.rotation.y = fposmod(_figure.rotation.y + delta * 0.7, TAU)
