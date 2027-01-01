class_name MapPanel
extends CanvasLayer
## S20-2: M: the map: the land you have seen, drawn on parchment (MapDrawing), what has been built on it, and everything the compass
## can show: the places you have found or heard of, home, waystones, jeeps, boats, sleds, the story, and everybody who is here. Drag to
## move it, the wheel to look closer; a right click puts your flag there, which the compass shows. It only reads (but for the flag).
##
## The land is made a tile at a time on a worker thread, a little ahead of time, and kept in user://maps, so it opens at once.

## Pixels to a block.
const ZOOMS: Array[float] = [0.125, 0.18, 0.25, 0.35, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0]
const FIRST_ZOOM := 5
## Names are written from this zoom on (closer to it always: home, the story, people).
const NAMES_FROM := 0.35
const SIZE := Vector2(1130, 560)
## This near (pixels) the mouse is on a mark.
const NEAR := 12.0
## Before the first tile is made while nobody looks, and between two of them (seconds).
const FIRST_WAIT := 25.0
const IDLE_WAIT := 1.5
## This many tiles at once while somebody looks.
const AT_ONCE := 3
const FOLDER := "user://maps/%d_%d_1"

var sync: MapSync
## What the compass shows, the map shows too.
var bar: CompassBar
## Callable() -> Node3D: the player here, or null.
var me: Callable
## Where the kept tiles are (tests: ""; nothing is kept).
var folder := ""

## The middle of what is shown (x, z), and which of ZOOMS.
var middle := Vector2.ZERO
var zoom := FIRST_ZOOM

var _root: ColorRect
var _view: Control
var _about: Label
var _tint: BiomeTint
var _land: Dictionary = {}  # tile -> Image
var _shown: Dictionary = {}  # tile -> ImageTexture, veiled
var _built: Dictionary = {}  # tile -> ImageTexture
var _stale: Dictionary = {}  # tiles to veil again
var _doing: Dictionary = {}  # task id -> what it makes (_make)
var _wait := FIRST_WAIT
var _built_as_of := []  # (what the buildings were last drawn from)
var _look_again := false
var _marks: Array = []  # marks(), once a frame
var _dragging := false
var _font: Font


func setup(p_sync: MapSync, p_bar: CompassBar, p_me: Callable) -> void:
	sync = p_sync
	bar = p_bar
	me = p_me
	_tint = BiomeTint.new(sync.world_seed)
	folder = FOLDER % [sync.world_seed, TerrainGenerator.version]
	sync.changed.connect(_on_changed)
	_on_changed(sync.seen.keys())


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_font = ThemeDB.fallback_font
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	HavenLook.dress(panel, 12)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_view = Control.new()
	_view.name = "View"
	_view.custom_minimum_size = SIZE
	_view.clip_contents = true
	_view.draw.connect(_draw_map)
	_view.gui_input.connect(_on_view_input)
	column.add_child(_view)
	var below := HBoxContainer.new()
	below.add_theme_constant_override("separation", 8)
	column.add_child(below)
	for b: Array in [["Me", "ui.map.me", to_me], ["Home", "ui.map.home", to_home], ["Closer", "ui.map.closer", change_zoom.bind(1)], ["Farther", "ui.map.farther", change_zoom.bind(-1)]]:
		var button := Button.new()
		button.name = b[0]
		button.text = Strings.t(b[1])
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(b[2])
		below.add_child(button)
	_about = Label.new()
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_about.add_theme_font_size_override("font_size", 14)
	below.add_child(_about)


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open == is_open():
		return
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
		_look_again = true
		to_me()
	_root.visible = open
	_dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func to_me() -> void:
	var body: Variant = me.call() if me.is_valid() else null
	if body is Node3D:
		middle = Vector2((body as Node3D).global_position.x, (body as Node3D).global_position.z)


func to_home() -> void:
	if bar != null and bar.sync.home is Vector3:
		middle = Vector2(bar.sync.home.x, bar.sync.home.z)


## Looks closer (1) or farther (-1); what is under `at` (pixels from the middle) stays there.
func change_zoom(by: int, at: Vector2 = Vector2.ZERO) -> void:
	var before := ZOOMS[zoom]
	zoom = clampi(zoom + by, 0, ZOOMS.size() - 1)
	middle += at / before - at / ZOOMS[zoom]


## Where on the view (pixels) the place `at` (x, z) is, and the other way round.
func on_view(at: Vector2) -> Vector2:
	return (at - middle) * ZOOMS[zoom] + _view.size / 2.0


func place_at(pixel: Vector2) -> Vector2:
	return (pixel - _view.size / 2.0) / ZOOMS[zoom] + middle


# --- What is on it ----------------------------------------------------------------------------------

## Everything on the map: [{kind, at: Vector2, text, color, always: bool (its name is always written)}], the most important last.
func marks() -> Array:
	var out: Array = []
	if bar == null:
		return out
	var c := bar.sync
	for l: Dictionary in c.found_landmarks():
		var town := bar.towns.title_of(str(l.id)) if bar.towns != null else ""
		out.append({"kind": kind_of(l) if town == "" else "town", "at": l.center, "text": town if town != "" else CompassBar.title(Landmarks.name_of(c.world_seed, l)),
			"color": Color(0.4, 0.25, 0.12), "always": town != ""})
	for id: String in c.my_rumors:
		var l := Landmarks.find(c.world_seed, c.landmarks, id)
		out.append({"kind": "rumor", "at": c.my_rumors[id], "text": Strings.t("compass.rumor", {"name": Landmarks.name_of(c.world_seed, l)}), "color": Color(0.42, 0.28, 0.6), "always": true})
	var here: Variant = me.call() if me.is_valid() else null
	var from: Vector3 = (here as Node3D).global_position if here is Node3D else Vector3.ZERO
	for things: Array in [["jeep", bar.jeeps_at.call() if bar.jeeps_at.is_valid() else [], Color(0.2, 0.4, 0.6)],
			["plane", bar.planes_at.call() if bar.planes_at.is_valid() else [], Color(0.72, 0.32, 0.1)], ["boat", bar.boats_at.call(from) if bar.boats_at.is_valid() else [], Color(0.5, 0.33, 0.16)],
			["sled", bar.sleds_at.call(from) if bar.sleds_at.is_valid() else [], Color(0.7, 0.2, 0.16)], ["sub", bar.subs_at.call(from) if bar.subs_at.is_valid() else [], Color(0.12, 0.45, 0.47)],
			["skiff", bar.skiffs_at.call(from) if bar.skiffs_at.is_valid() else [], Color(0.72, 0.5, 0.16)]]:
		for at: Vector3 in things[1]:
			out.append({"kind": things[0], "at": Vector2(at.x, at.z), "text": Strings.t("compass.%s" % things[0]), "color": things[2], "always": false})
	for cell: Vector3i in (bar.waystones.mine if bar.waystones != null else [] as Array[Vector3i]):
		out.append({"kind": "waystone", "at": Vector2(cell.x + 0.5, cell.z + 0.5), "text": bar.waystones.title_of(cell), "color": Color(0.16, 0.42, 0.55), "always": true})
	var lantern: Variant = bar.lantern_to.call() if bar.lantern_to.is_valid() else null
	if lantern is Vector3:
		out.append({"kind": "story", "at": Vector2(lantern.x, lantern.z), "text": Strings.t("compass.lantern"), "color": Color(0.75, 0.5, 0.05), "always": true})
	var story: Variant = bar.story_to.call() if bar.story_to.is_valid() else null
	if story is Vector3:
		out.append({"kind": "story", "at": Vector2(story.x, story.z), "text": Strings.t(str(bar.story_words.call()) if bar.story_words.is_valid() else "compass.story"),
			"color": Color(0.75, 0.13, 0.1), "always": true})
	var field: Variant = bar.field_to.call() if bar.field_to.is_valid() else null  # S20-3
	if field is Vector3:
		out.append({"kind": "story", "at": Vector2(field.x, field.z), "text": Strings.t(str(bar.field_words.call())), "color": Color(0.72, 0.42, 0.05), "always": true})
	if c.home is Vector3:
		out.append({"kind": "home", "at": Vector2(c.home.x, c.home.z), "text": Strings.t("compass.home"), "color": Color(0.13, 0.45, 0.2), "always": true})
	if sync.flag is Vector2:
		out.append({"kind": "flag", "at": sync.flag, "text": Strings.t("compass.flag"), "color": Color(0.8, 0.2, 0.45), "always": true})
	for body: Node in (bar.players.get_children() if bar.players != null else []):
		var peer := int(str(body.name)) if str(body.name).is_valid_int() else 0
		if peer != c.local_peer and c.roster.has(peer) and body is Node3D:
			var pos := (body as Node3D).global_position
			out.append({"kind": "player", "at": Vector2(pos.x, pos.z), "text": c.roster[peer].name, "color": c.roster[peer].color, "always": true})
	return out


## The picture for landmark `l`.
static func kind_of(l: Dictionary) -> String:
	var key := str(l.name_key)
	for k: Array in [["village", "town"], ["city_heart", "city"], ["lighthouse", "tower"], ["watchtower", "tower"], ["cave", "cave"], ["grotto", "cave"], ["catacombs", "cave"],
			["maze", "maze"], ["falls", "falls"], ["glade", "tree"], ["grove", "tree"]]:
		if key.contains(k[0]):
			return k[1]
	return "ruin"


# --- Drawing ----------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sync == null:
		return
	_work(delta)
	if is_open():
		_marks = marks()
		_view.queue_redraw()
		_say_what_is_there()


func _draw_map() -> void:
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), MapDrawing.PAPER)
	var scale := ZOOMS[zoom]
	var a := MapDrawing.tile_of(place_at(Vector2.ZERO))
	var b := MapDrawing.tile_of(place_at(_view.size))
	var side := MapDrawing.TILE * scale
	for z in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var t := Vector2i(x, z)
			var box := Rect2(on_view(Vector2(t * MapDrawing.TILE)), Vector2.ONE * side)
			if _shown.has(t):
				_view.draw_texture_rect_region(_shown[t], box, Rect2(1, 1, MapDrawing.SIDE, MapDrawing.SIDE), Color.WHITE, false, false)
			if _built.has(t):
				_view.draw_texture_rect(_built[t], box, false)
	var taken: Array[Rect2] = []
	var all := _marks.duplicate()
	for m: Dictionary in all:
		_draw_mark(m, on_view(m.at))
	all.reverse()  # (names of the most important first)
	for m: Dictionary in all:
		if m.always or scale >= NAMES_FROM:
			_write(m.text, on_view(m.at) + Vector2(0, 19), m.color, taken)
	var here: Variant = me.call() if me.is_valid() else null
	if here is Node3D:
		var way := -(here as Node3D).global_basis.z
		var turn := atan2(way.x, -way.z)
		var at := on_view(Vector2((here as Node3D).global_position.x, (here as Node3D).global_position.z))
		var arrow := PackedVector2Array()
		for p: Vector2 in [Vector2(0, -12), Vector2(8, 9), Vector2(0, 4), Vector2(-8, 9)]:
			arrow.append(at + p.rotated(turn))
		_view.draw_colored_polygon(arrow, Color(0.85, 0.16, 0.1))
		arrow.append(arrow[0])
		_view.draw_polyline(arrow, HavenLook.PAGE, 1.5, true)
	_draw_rose()


## North, and how far a hundred blocks (or more) are.
func _draw_rose() -> void:
	var at := Vector2(_view.size.x - 44, 50)
	_view.draw_circle(at, 26, Color(MapDrawing.PAPER, 0.75))
	_view.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -20), at + Vector2(6, 0), at + Vector2(-6, 0)]), HavenLook.WARN)
	_view.draw_colored_polygon(PackedVector2Array([at + Vector2(0, 20), at + Vector2(-6, 0), at + Vector2(6, 0)]), HavenLook.INK)
	_view.draw_string(_font, at + Vector2(-5, -22), Strings.t("dir.short.n"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HavenLook.INK)
	var blocks := 100
	while blocks * ZOOMS[zoom] < 70.0:
		blocks *= 2 if blocks != 200 else 5
	var end := Vector2(_view.size.x - 20, _view.size.y - 16)
	var start := end - Vector2(blocks * ZOOMS[zoom], 0)
	_view.draw_rect(Rect2(start + Vector2(-8, -20), end - start + Vector2(16, 28)), Color(MapDrawing.PAPER, 0.75))
	_view.draw_line(start, end, HavenLook.INK, 2.0)
	for p: Vector2 in [start, end]:
		_view.draw_line(p + Vector2(0, -5), p + Vector2(0, 3), HavenLook.INK, 2.0)
	_view.draw_string(_font, start + Vector2(4, -5), Strings.t("ui.map.blocks", {"n": blocks}), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HavenLook.INK)


## `text` under a mark, unless another name is there already.
func _write(text: String, at: Vector2, color: Color, taken: Array[Rect2]) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var box := Rect2(at.x - w / 2.0 - 3, at.y - 11, w + 6, 15)
	if not Rect2(Vector2.ZERO, _view.size).intersects(box) or taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
		return
	taken.append(box)
	_view.draw_string_outline(_font, box.position + Vector2(3, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(MapDrawing.PAPER, 0.9))
	_view.draw_string(_font, box.position + Vector2(3, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color.darkened(0.25))


func _draw_mark(m: Dictionary, at: Vector2) -> void:
	if not Rect2(Vector2.ONE * -20, _view.size + Vector2.ONE * 40).has_point(at):
		return
	var c: Color = m.color
	var shapes: Array = []  # outlines of ink-filled polygons, about the middle
	match m.kind:
		"home", "town":
			shapes = [[Vector2(0, -9), Vector2(9, -1), Vector2(6, -1), Vector2(6, 7), Vector2(-6, 7), Vector2(-6, -1), Vector2(-9, -1)]]
			if m.kind == "town":
				shapes.append([Vector2(11, -3), Vector2(16, 2), Vector2(14, 2), Vector2(14, 7), Vector2(8, 7), Vector2(8, 2), Vector2(6, 2)])
		"city":
			shapes = [[Vector2(-9, -8), Vector2(9, -8), Vector2(9, -5), Vector2(-9, -5)], [Vector2(-7, -4), Vector2(-4, -4), Vector2(-4, 7), Vector2(-7, 7)],
				[Vector2(-1.5, -4), Vector2(1.5, -4), Vector2(1.5, 7), Vector2(-1.5, 7)], [Vector2(4, -4), Vector2(7, -4), Vector2(7, 7), Vector2(4, 7)]]
		"tower":
			shapes = [[Vector2(0, -11), Vector2(6, -5), Vector2(4, -5), Vector2(5, 8), Vector2(-5, 8), Vector2(-4, -5), Vector2(-6, -5)]]
		"cave":
			shapes = [[Vector2(-9, 7), Vector2(-9, 0), Vector2(-5, -6), Vector2(0, -8), Vector2(5, -6), Vector2(9, 0), Vector2(9, 7), Vector2(4, 7), Vector2(4, 2), Vector2(0, -2),
				Vector2(-4, 2), Vector2(-4, 7)]]
		"maze":
			for r: float in [9.0, 5.0]:
				_view.draw_rect(Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0), c, false, 2.0)
		"falls":
			for x: float in [-5.0, 0.0, 5.0]:
				_view.draw_line(at + Vector2(x, -8), at + Vector2(x, 7 - absf(x) * 0.4), Color(0.16, 0.38, 0.6), 2.5)
		"tree":
			shapes = [[Vector2(0, -10), Vector2(8, 3), Vector2(1.5, 3), Vector2(1.5, 8), Vector2(-1.5, 8), Vector2(-1.5, 3), Vector2(-8, 3)]]
			c = Color(0.13, 0.36, 0.2)
		"waystone":
			shapes = [[Vector2(-4, -9), Vector2(4, -9), Vector2(5, 5), Vector2(8, 5), Vector2(8, 8), Vector2(-8, 8), Vector2(-8, 5), Vector2(-5, 5)]]
		"flag":
			shapes = [[Vector2(-1, -12), Vector2(11, -7), Vector2(1, -3), Vector2(1, 0), Vector2(-1, 0)]]
		"rumor":
			_view.draw_circle(at, 9, Color(HavenLook.PAGE, 0.9))
			_view.draw_string(_font, at + Vector2(-4, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, c)
		"story":
			shapes = [[Vector2(0, -10), Vector2(3, -3), Vector2(10, -3), Vector2(4.5, 1.5), Vector2(7, 9), Vector2(0, 4.5), Vector2(-7, 9), Vector2(-4.5, 1.5), Vector2(-10, -3), Vector2(-3, -3)]]
		"player":
			_view.draw_circle(at, 8, HavenLook.INK)
			_view.draw_circle(at, 6, c)
		"jeep":
			shapes = [[Vector2(-9, -1), Vector2(-5, -6), Vector2(4, -6), Vector2(6, -1), Vector2(9, 0), Vector2(9, 4), Vector2(-9, 4)]]
		"plane":
			shapes = [[Vector2(-1.5, -9), Vector2(1.5, -9), Vector2(1.5, 8), Vector2(-1.5, 8)], [Vector2(-11, -4), Vector2(11, -4), Vector2(11, 0), Vector2(-11, 0)],
				[Vector2(-4, 5), Vector2(4, 5), Vector2(4, 8), Vector2(-4, 8)]]
		"sub":
			shapes = [[Vector2(-9, 0), Vector2(-6, -4), Vector2(6, -4), Vector2(9, 0), Vector2(6, 4), Vector2(-6, 4)], [Vector2(-1, -8), Vector2(3, -8), Vector2(3, -4), Vector2(-1, -4)]]
		"skiff":
			shapes = [[Vector2(-9, 2), Vector2(9, 2), Vector2(6, 6), Vector2(-6, 6)], [Vector2(-1, -9), Vector2(7, 0), Vector2(-1, 0)]]
		"boat", "sled":
			shapes = [[Vector2(-9, -2), Vector2(9, -2), Vector2(6, 4), Vector2(-6, 4)]]
		_:
			shapes = [[Vector2(-7, 7), Vector2(-7, -5), Vector2(-3, -8), Vector2(-3, 1), Vector2(3, 1), Vector2(3, -4), Vector2(7, -6), Vector2(7, 7)]]
	for edge: bool in [true, false]:  # (all the pale edges first, so that thin parts stay dark)
		for s: Array in shapes:
			var points := PackedVector2Array()
			for p: Vector2 in s:
				points.append(at + p)
			if edge:
				points.append(points[0])
				_view.draw_polyline(points, Color(HavenLook.PAGE, 0.95), 3.0, true)
			else:
				_view.draw_colored_polygon(points, c)


## Under the map: what the mouse is on, or how to use it.
func _say_what_is_there() -> void:
	var mouse := _view.get_local_mouse_position()
	var best := NEAR
	var found := {}
	for m: Dictionary in _marks:
		var d := on_view(m.at).distance_to(mouse)
		if d <= best:
			best = d
			found = m
	if found.is_empty():
		_about.text = Strings.t("ui.map.drawing" if _shown.size() < sync.seen.size() else "ui.map.hint")
		return
	var here: Variant = me.call() if me.is_valid() else null
	var from := Vector2((here as Node3D).global_position.x, (here as Node3D).global_position.z) if here is Node3D else middle
	var to: Vector2 = found.at - from
	_about.text = Strings.t("ui.map.there", {"name": found.text, "distance": roundi(to.length()), "direction": Strings.t(CompassMath.direction_key(Vector3(to.x, 0, to.y)))})


# --- Making it --------------------------------------------------------------------------------------

func _on_changed(tiles: Array) -> void:
	for t: Vector2i in tiles:
		for z in range(-1, 2):
			for x in range(-1, 2):
				if sync.seen.has(t + Vector2i(x, z)):
					_stale[t + Vector2i(x, z)] = true


func _work(delta: float) -> void:
	for task: int in _doing.keys():
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_take_in(_doing[task])
			_doing.erase(task)
	_wait -= delta
	if _doing.size() >= AT_ONCE or (not is_open() and (_wait > 0.0 or not _doing.is_empty())):
		return
	_wait = IDLE_WAIT
	if _look_again and is_open():
		_look_again = false
		var now := [sync.building.edit_log.seq, sync.seen.hash()]
		if now == _built_as_of:
			return
		_built_as_of = now
		var edits := {}
		for chunk: Vector3i in sync.building.edit_log.chunk_keys():
			edits.merge(sync.building.edit_log.chunk_edits(chunk))
		_start({"built": edits, "seen": sync.seen.duplicate(), "seed": sync.world_seed})
		return
	var t: Variant = _next()
	if t != null:
		_stale.erase(t)
		_start({"tile": t, "land": _land.get(t), "seen": sync.seen.duplicate(), "seed": sync.world_seed, "tint": _tint, "folder": folder})


## The stale tile nearest to what is looked at, or null.
func _next() -> Variant:
	var best: Variant = null
	var least := INF
	var at := middle
	if not is_open():
		var body: Variant = me.call() if me.is_valid() else null
		at = Vector2((body as Node3D).global_position.x, (body as Node3D).global_position.z) if body is Node3D else Vector2.ZERO
	for t: Vector2i in _stale:
		if _doing.values().any(func(w: Dictionary) -> bool: return w.get("tile") == t):
			continue  # (being made; again after that)
		var d := ((Vector2(t) + Vector2.ONE * 0.5) * MapDrawing.TILE).distance_squared_to(at)
		if d < least:
			least = d
			best = t
	return best


func _start(what: Dictionary) -> void:
	_doing[WorkerThreadPool.add_task(_make.bind(what), false, "map")] = what


## On a worker thread. The results go into `what`.
static func _make(what: Dictionary) -> void:
	if what.has("built"):
		what.pictures = MapDrawing.built(what.seed, what.built, what.seen)
		return
	var t: Vector2i = what.tile
	if what.land == null and what.folder != "":
		var path := "%s/%d_%d.png" % [what.folder, t.x, t.y]
		if FileAccess.file_exists(path):
			var kept := Image.load_from_file(ProjectSettings.globalize_path(path))
			if kept != null and kept.get_size() == Vector2i.ONE * (MapDrawing.SIDE + 2):
				kept.convert(Image.FORMAT_RGBA8)
				what.land = kept
	if what.land == null:
		what.land = MapDrawing.land(what.seed, t, what.tint)
		if what.folder != "" and DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(what.folder)) == OK:
			(what.land as Image).save_png("%s/%d_%d.png" % [what.folder, t.x, t.y])
	what.picture = MapDrawing.veiled(what.land, t, what.seen)


func _take_in(what: Dictionary) -> void:
	if what.has("pictures"):
		_built = {}
		for t: Vector2i in what.pictures:
			_built[t] = ImageTexture.create_from_image(what.pictures[t])
	elif what.has("picture"):
		_land[what.tile] = what.land
		_shown[what.tile] = ImageTexture.create_from_image(what.picture)


func _exit_tree() -> void:
	for task: int in _doing:
		WorkerThreadPool.wait_for_task_completion(task)
	_doing = {}


# --- Mouse and keys ---------------------------------------------------------------------------------

func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _dragging:
		middle -= (event as InputEventMouseMotion).relative / ZOOMS[zoom]
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		match click.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = click.pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if click.pressed:
					change_zoom(1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else -1, click.position - _view.size / 2.0)
			MOUSE_BUTTON_RIGHT:
				if click.pressed:
					put_flag(click.position)


## The flag goes to pixel `pixel` of the view, or away if it is there already.
func put_flag(pixel: Vector2) -> void:
	var there: bool = sync.flag is Vector2 and on_view(sync.flag).distance_to(pixel) <= NEAR
	sync.request_flag(null if there else place_at(pixel))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.keycode == KEY_M:
		set_open(not is_open())
	elif is_open() and event.keycode == KEY_ESCAPE:
		set_open(false)
	else:
		return
	get_viewport().set_input_as_handled()
