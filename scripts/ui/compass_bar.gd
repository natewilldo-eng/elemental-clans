class_name CompassBar
extends CanvasLayer
## The compass bar across the top of the screen (S4-14): the directions, the landmarks this player has
## found (CompassSync), a little house for their home (the bed they last slept in), a dot for each other player in their colour (with their name and distance when
## the dot is near the middle), and a "discovered" line when a landmark is found for the first time.
## It only reads; nothing here changes the game. Where things sit is CompassMath.offset_of.
##
##   var bar := CompassBar.new()
##   bar.setup(compass_sync, players_node, camera_fn)

const WIDTH := 560.0
const HEIGHT := 36.0
const TOP := 8.0
## A dot this near the middle (as a part of the half-width) shows its player's name and distance.
const NAME_NEAR := 0.12
## How long the "discovered" line stays (seconds).
const DISCOVERED_SECONDS := 4.0
const DIRECTIONS := [["dir.short.n", 0.0], ["dir.short.ne", 45.0], ["dir.short.e", 90.0], ["dir.short.se", 135.0],
	["dir.short.s", 180.0], ["dir.short.sw", 225.0], ["dir.short.w", 270.0], ["dir.short.nw", 315.0]]

var sync: CompassSync
## The players' bodies, named by peer id (World.players).
var players: Node
## Optional: Callable() -> Array of Vector3: the jeeps found so far (S5-14).
var jeeps_at: Callable
## The same: the planes (S20-4).
var planes_at: Callable
## Optional: Callable(from: Vector3) -> Array of Vector3: the empty boats near there (S7-18).
var boats_at: Callable
## And the empty submarines (S24-4).
var subs_at: Callable
## And the empty sleds (S15-4).
var sleds_at: Callable
## And the empty sand skiffs (S27-2).
var skiffs_at: Callable
## Optional: the waystones this player's compass is tied to (S7-13).
var waystones: WaystoneSync
## Optional: Callable() -> Vector2 or null: this player's flag on the map (S20-2).
var flag_at: Callable
## Optional (S15-1): an old city that is a town again is called by its own name.
var towns: TownSync
## Optional: Callable() -> Vector3 or null: where the village light this player carries is to go (S7-10).
var lantern_to: Callable
## Optional: Callable() -> Vector3 or null: where the letter with the red ribbon leads (S10-1).
var story_to: Callable
## Optional: Callable() -> String: the words for it (data/strings.json; with "_far" when it is near the middle).
var story_words: Callable
## The same for the second chapter (S20-3), beside the first.
var field_to: Callable
var field_words: Callable
## Callable() -> Camera3D (or null).
var camera: Callable
var _draw_node: Control
var _line: Label
var _line_left := 0.0


func setup(p_sync: CompassSync, p_players: Node, p_camera: Callable) -> void:
	sync = p_sync
	players = p_players
	camera = p_camera
	layer = 3  # behind the screens you open (layer 5)
	_draw_node = Control.new()
	_draw_node.name = "Bar"
	_draw_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_node.draw.connect(_draw_bar)
	add_child(_draw_node)
	_line = Label.new()
	_line.name = "Discovered"
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_line.position = Vector2(-300, TOP + HEIGHT + 22)
	_line.size = Vector2(600, 30)
	_line.add_theme_font_size_override("font_size", 20)
	_line.add_theme_color_override("font_color", Color(1.0, 0.93, 0.7))
	_line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_line.add_theme_constant_override("outline_size", 6)
	_line.visible = false
	add_child(_line)
	if sync != null:
		sync.discovered.connect(show_discovered)


## `s` with its first letter made a capital ("old stone bridge" -> "Old stone bridge").
static func title(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1) if s != "" else s


## Shows "Discovered: <name>" under the bar for a few seconds.
func show_discovered(id: String) -> void:
	var l := Landmarks.find(sync.world_seed, sync.landmarks, id)
	if l.is_empty():
		return
	_line.text = Strings.t("compass.discovered", {"name": title(Landmarks.name_of(sync.world_seed, l))})
	_line.visible = true
	_line.modulate.a = 1.0
	_line_left = DISCOVERED_SECONDS


func _process(delta: float) -> void:
	if _line_left > 0.0:
		_line_left -= delta
		_line.modulate.a = clampf(_line_left / 0.6, 0.0, 1.0)
		if _line_left <= 0.0:
			_line.visible = false
	if _draw_node != null:
		_draw_node.queue_redraw()


## What the bar shows from `from` facing along `forward`: [{kind: "dir" | "landmark" | "home" | "waystone" | "player",
## at: -1..1, text: String, color: Color, near: bool (a player's dot near the middle)}].
func marks(from: Vector3, forward: Vector3) -> Array:
	var out: Array = []
	var facing := CompassMath.bearing(forward)
	for d: Array in DIRECTIONS:
		var at := CompassMath.offset(facing, deg_to_rad(float(d[1])))
		if at != INF:
			out.append({"kind": "dir", "at": at, "text": Strings.t(str(d[0])), "color": Color.WHITE, "near": false})
	if sync == null:
		return out
	for l: Dictionary in sync.found_landmarks():
		var c: Vector2 = l.center
		var at := CompassMath.offset_of(from, forward, Vector3(c.x, from.y, c.y))
		if at != INF:
			var town := towns.title_of(str(l.id)) if towns != null else ""
			out.append({"kind": "landmark", "at": at, "text": town if town != "" else title(Landmarks.name_of(sync.world_seed, l)), "color": Color(1.0, 0.9, 0.6), "near": false})
	for id: String in sync.my_rumors:  # S12-4: only heard of
		var to: Vector2 = sync.my_rumors[id]
		var at := CompassMath.offset_of(from, forward, Vector3(to.x, from.y, to.y))
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			var called := Landmarks.name_of(sync.world_seed, Landmarks.find(sync.world_seed, sync.landmarks, id))
			out.append({"kind": "landmark", "at": at, "color": Color(0.8, 0.76, 0.9), "near": near,
				"text": Strings.t("compass.rumor_far" if near else "compass.rumor", {"name": called, "distance": roundi(from.distance_to(Vector3(to.x, from.y, to.y)))})})
	if sync.home is Vector3:
		var bed: Vector3 = sync.home
		var at := CompassMath.offset_of(from, forward, bed)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "home", "at": at, "color": Color(0.65, 0.95, 0.7), "near": near,
				"text": Strings.t("compass.home_far", {"distance": roundi(Vector2(bed.x - from.x, bed.z - from.z).length())}) if near else Strings.t("compass.home")})
	for car: Vector3 in (jeeps_at.call() if jeeps_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, car)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(0.75, 0.9, 1.0), "near": near,
				"text": Strings.t("compass.jeep_far", {"distance": roundi(Vector2(car.x - from.x, car.z - from.z).length())}) if near else Strings.t("compass.jeep")})
	for plane: Vector3 in (planes_at.call() if planes_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, plane)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(1.0, 0.8, 0.45), "near": near,
				"text": Strings.t("compass.plane_far", {"distance": roundi(Vector2(plane.x - from.x, plane.z - from.z).length())}) if near else Strings.t("compass.plane")})
	for boat: Vector3 in (boats_at.call(from) if boats_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, boat)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(0.85, 0.7, 0.5), "near": near,
				"text": Strings.t("compass.boat_far", {"distance": roundi(Vector2(boat.x - from.x, boat.z - from.z).length())}) if near else Strings.t("compass.boat")})
	for sub: Vector3 in (subs_at.call(from) if subs_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, sub)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(0.3, 0.72, 0.72), "near": near,
				"text": Strings.t("compass.sub_far", {"distance": roundi(Vector2(sub.x - from.x, sub.z - from.z).length())}) if near else Strings.t("compass.sub")})
	for skiff: Vector3 in (skiffs_at.call(from) if skiffs_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, skiff)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(0.93, 0.76, 0.45), "near": near,
				"text": Strings.t("compass.skiff_far", {"distance": roundi(Vector2(skiff.x - from.x, skiff.z - from.z).length())}) if near else Strings.t("compass.skiff")})
	for sled: Vector3 in (sleds_at.call(from) if sleds_at.is_valid() else []):
		var at := CompassMath.offset_of(from, forward, sled)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(0.95, 0.45, 0.4), "near": near,
				"text": Strings.t("compass.sled_far", {"distance": roundi(Vector2(sled.x - from.x, sled.z - from.z).length())}) if near else Strings.t("compass.sled")})
	for cell: Vector3i in (waystones.mine if waystones != null else [] as Array[Vector3i]):
		var at := CompassMath.offset_of(from, forward, Vector3(cell) + Vector3(0.5, 0.5, 0.5))
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			var called := waystones.title_of(cell)
			out.append({"kind": "waystone", "at": at, "color": Color(0.68, 0.92, 1.0), "near": near,
				"text": Strings.t("compass.waystone_far", {"name": called, "distance": roundi(Vector2(cell.x + 0.5 - from.x, cell.z + 0.5 - from.z).length())}) if near else called})
	var flag: Variant = flag_at.call() if flag_at.is_valid() else null
	if flag is Vector2:
		var at := CompassMath.offset_of(from, forward, Vector3(flag.x, from.y, flag.y))
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(1.0, 0.55, 0.75), "near": near,
				"text": Strings.t("compass.flag_far", {"distance": roundi(Vector2(flag.x - from.x, flag.y - from.z).length())}) if near else Strings.t("compass.flag")})
	var next: Variant = lantern_to.call() if lantern_to.is_valid() else null
	if next is Vector3:
		var at := CompassMath.offset_of(from, forward, next)
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(1.0, 0.86, 0.45), "near": near,
				"text": Strings.t("compass.lantern_far", {"distance": roundi(Vector2(next.x - from.x, next.z - from.z).length())}) if near else Strings.t("compass.lantern")})
	var called_to: Variant = story_to.call() if story_to.is_valid() else null
	if called_to is Vector3:
		var at := CompassMath.offset_of(from, forward, called_to)
		var words := str(story_words.call()) if story_words.is_valid() else "compass.story"
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(1.0, 0.45, 0.4), "near": near,
				"text": Strings.t(words + "_far", {"distance": roundi(Vector2(called_to.x - from.x, called_to.z - from.z).length())}) if near else Strings.t(words)})
	called_to = field_to.call() if field_to.is_valid() else null
	if called_to is Vector3:
		var at := CompassMath.offset_of(from, forward, called_to)
		var words := str(field_words.call())
		if at != INF:
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "landmark", "at": at, "color": Color(1.0, 0.78, 0.3), "near": near,
				"text": Strings.t(words + "_far", {"distance": roundi(Vector2(called_to.x - from.x, called_to.z - from.z).length())}) if near else Strings.t(words)})
	if players != null:
		for body: Node in players.get_children():
			var peer := int(str(body.name)) if str(body.name).is_valid_int() else 0
			if peer == sync.local_peer or not sync.roster.has(peer) or not body is Node3D:
				continue
			var pos := (body as Node3D).global_position
			var at := CompassMath.offset_of(from, forward, pos)
			if at == INF:
				continue
			var r: Dictionary = sync.roster[peer]
			var dist := roundi(Vector2(pos.x - from.x, pos.z - from.z).length())
			var near := absf(at) <= NAME_NEAR
			out.append({"kind": "player", "at": at, "color": r.color, "near": near,
				"text": Strings.t("compass.player", {"name": r.name, "distance": dist}) if near else ""})
	return out


func _draw_bar() -> void:
	var cam: Variant = camera.call() if camera.is_valid() else null
	if not cam is Camera3D:
		return
	var c := cam as Camera3D
	var forward := -c.global_basis.z
	var view := _draw_node.get_viewport_rect().size
	var left := (view.x - WIDTH) * 0.5
	var mid := view.x * 0.5
	var font := ThemeDB.fallback_font
	_draw_node.draw_style_box(HavenLook.slot(""), Rect2(left, TOP, WIDTH, HEIGHT))
	_draw_node.draw_line(Vector2(mid, TOP + HEIGHT - 6), Vector2(mid, TOP + HEIGHT), HavenLook.GOLD, 2.0)
	# Small ticks every 15 degrees.
	var facing := CompassMath.bearing(forward)
	for i in 24:
		var at := CompassMath.offset(facing, deg_to_rad(i * 15.0))
		if at != INF and i % 3 != 0:
			var x := mid + at * WIDTH * 0.5
			_draw_node.draw_line(Vector2(x, TOP + HEIGHT - 7), Vector2(x, TOP + HEIGHT - 2), Color(1, 1, 1, 0.35), 1.0)
	var all := marks(c.global_position, forward)
	# Names nearest the middle first; a name that would overlap one already drawn is left out (its
	# diamond still shows). Home comes before any of them, then the player's own waystones.
	var rank := {"home": 0, "waystone": 1}
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if rank.get(a.kind, 2) != rank.get(b.kind, 2):
			return rank.get(a.kind, 2) < rank.get(b.kind, 2)
		return absf(float(a.at)) < absf(float(b.at)))
	var taken: Array[Rect2] = []
	for m: Dictionary in all:
		var x := mid + float(m.at) * WIDTH * 0.5
		var fade := 1.0 - smoothstep(0.75, 1.0, absf(float(m.at)))  # soft at the ends
		match m.kind:
			"dir":
				var size := 16 if (m.text as String).length() == 1 else 12
				var w := font.get_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				_draw_node.draw_string(font, Vector2(x - w * 0.5, TOP + HEIGHT - 6), m.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
					Color(HavenLook.CREAM, 0.95 * fade))
			"landmark", "home", "waystone":
				var col: Color = m.color
				col.a = fade
				var pts := PackedVector2Array([Vector2(x, TOP + 3 + 3), Vector2(x + 4, TOP + 3 + 7), Vector2(x, TOP + 3 + 11), Vector2(x - 4, TOP + 3 + 7)])
				if m.kind == "home":  # a roof on a wall
					pts = PackedVector2Array([Vector2(x, TOP + 3 + 1), Vector2(x + 7, TOP + 3 + 7), Vector2(x + 4.5, TOP + 3 + 7), Vector2(x + 4.5, TOP + 3 + 12),
						Vector2(x - 4.5, TOP + 3 + 12), Vector2(x - 4.5, TOP + 3 + 7), Vector2(x - 7, TOP + 3 + 7)])
				elif m.kind == "waystone":  # a standing stone on its foot
					pts = PackedVector2Array([Vector2(x - 2, TOP + 3 + 1), Vector2(x + 2, TOP + 3 + 1), Vector2(x + 3, TOP + 3 + 9), Vector2(x + 5, TOP + 3 + 9),
						Vector2(x + 5, TOP + 3 + 12), Vector2(x - 5, TOP + 3 + 12), Vector2(x - 5, TOP + 3 + 9), Vector2(x - 3, TOP + 3 + 9)])
				_draw_node.draw_colored_polygon(pts, col)
				var w := font.get_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				var box := Rect2(x - w * 0.5 - 4, TOP + HEIGHT, w + 8, 14)
				if not taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
					taken.append(box)
					_label(font, Vector2(x - w * 0.5, TOP + HEIGHT + 12), m.text, 11, Color(col.r, col.g, col.b, 0.95 * fade))
			"player":
				var col: Color = m.color
				col.a = fade
				_draw_node.draw_circle(Vector2(x, TOP + HEIGHT * 0.5), 5.5, Color(0, 0, 0, 0.6 * fade))
				_draw_node.draw_circle(Vector2(x, TOP + HEIGHT * 0.5), 4.5, col)
				if m.near:
					var w := font.get_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
					_label(font, Vector2(x - w * 0.5, TOP + HEIGHT + 26), m.text, 13, col)


## Text under the bar, with a dark outline so it reads against a bright sky.
func _label(font: Font, at: Vector2, text: String, size: int, color: Color) -> void:
	_draw_node.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.7 * color.a))
	_draw_node.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
