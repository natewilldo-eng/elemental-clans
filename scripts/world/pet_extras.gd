class_name PetExtras
extends Node3D
## S6-5: the small things seen around a pet, on every peer: a bubble with what it would like, hearts when somebody is
## kind to it, and the ball thrown for it. Only looks. Made the first time a pet needs it (PetBody.extras).

## How near the camera the bubble shows (blocks), and how high over the pet.
const BUBBLE_WITHIN := 9.0
const BUBBLE_UP := 0.42
const HEART_SECONDS := 1.5
const FLIGHT := 0.7
const BALL := 0.17
const BALL_FOR := 16.0

var body: PetBody
var want := ""

var _bubble: Node3D
var _icon: Sprite3D
var _ball: MeshInstance3D
var _ball_from := Vector3.ZERO
var _ball_to := Vector3.ZERO
var _ball_age := 0.0
var _held := false
var _time := 0.0

static var _back: ImageTexture
static var _registry: ItemRegistry


## Shows the bubble for `need` ("food", "company", "coat"), or none ("").
func show_want(need: String) -> void:
	if need == want and (_bubble != null or need == ""):
		return
	want = need
	if need == "":
		if _bubble != null:
			_bubble.visible = false
		return
	if _bubble == null:
		_bubble = Node3D.new()
		add_child(_bubble)
		_bubble.add_child(_sprite(_cloud(), 0.0075, 0))
		_icon = _sprite(null, 0.0052, 1)
		_bubble.add_child(_icon)
	_icon.texture = _picture(need)


func _picture(need: String) -> Texture2D:
	if _registry == null:
		_registry = ItemRegistry.load_file()
	match need:
		"food":
			var loved := PetCare.favourites(body.species)
			return ItemIcons.icon_for(loved[0] if not loved.is_empty() else "pet_biscuit", _registry)
		"coat":
			return ItemIcons.icon_for("pet_brush", _registry)
	return ItemIcons.heart()


static func _sprite(picture: Texture2D, pixel: float, order: int) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = picture
	s.pixel_size = pixel
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.render_priority = order
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


## The pale round the picture sits on, with a little tail.
static func _cloud() -> ImageTexture:
	if _back == null:
		var img := Image.create(48, 56, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in 56:
			for x in 48:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(24, 23)) - 21.0
				d = minf(d, absf(x + 0.5 - 24.0) - (54.0 - y) * 0.4 if y > 40 and y < 54 else 99.0)
				if d < 0.0:
					img.set_pixel(x, y, Color(0.45, 0.42, 0.38, 0.9) if d > -2.0 else Color(1.0, 0.985, 0.94, 0.93))
		_back = ImageTexture.create_from_image(img)
	return _back


## A few hearts rise from it.
func hearts() -> void:
	if not is_inside_tree():
		return
	for i in 3:
		var s := _sprite(ItemIcons.heart(), 0.0034, 2)
		add_child(s)
		s.position = Vector3(randf_range(-0.25, 0.25), body.species.size * 0.45, randf_range(-0.25, 0.25))
		var rise := s.create_tween().set_parallel()
		rise.tween_property(s, "position:y", s.position.y + 0.6, HEART_SECONDS).set_delay(i * 0.18)
		rise.tween_property(s, "modulate:a", 0.0, HEART_SECONDS).set_delay(i * 0.18).set_ease(Tween.EASE_IN)
		rise.chain().tween_callback(s.queue_free)


## A ball flies from `from` to `to` (world), waits there for the pet, and comes back in its mouth.
func throw_ball(from: Vector3, to: Vector3) -> void:
	drop_ball()
	_ball = MeshInstance3D.new()
	_ball.mesh = SoftShape.mesh([SoftShape.shape(Vector3.ONE * BALL, Vector3.ZERO, Color(0.88, 0.34, 0.26)),
		SoftShape.shape(Vector3(BALL * 1.06, BALL * 0.24, BALL * 1.06), Vector3.ZERO, Color(0.97, 0.9, 0.7), Vector3.ZERO, SoftShape.DISC)])
	_ball.material_override = PetAnimator._material()
	_ball.top_level = true
	add_child(_ball)
	_ball.global_position = from
	_ball_from = from
	_ball_to = to + Vector3(0, BALL / 2.0, 0)
	_ball_age = 0.0
	_held = false


func drop_ball() -> void:
	if _ball != null:
		_ball.queue_free()
	_ball = null


func has_ball() -> bool:
	return _ball != null


func _process(delta: float) -> void:
	_time += delta
	var cam := get_viewport().get_camera_3d()
	if _bubble != null and want != "":
		_bubble.visible = body.pose != "away" and cam != null and cam.global_position.distance_to(global_position) < BUBBLE_WITHIN
		_bubble.position.y = float(body.build().head_at.y) * body.species.size + BUBBLE_UP + sin(_time * 2.0) * 0.03
	if _ball == null:
		return
	_ball_age += delta
	if _held:
		_ball.global_transform = body.mouth()
	elif _ball_age < FLIGHT:
		var t := _ball_age / FLIGHT
		_ball.global_position = _ball_from.lerp(_ball_to, t) + Vector3(0, sin(t * PI) * 1.3, 0)
		_ball.rotation.x += delta * 9.0
	else:
		_ball.global_position = _ball_to
		_held = body.global_position.distance_to(_ball_to) < PetBrain.FETCH_REACH + 0.35
	if _ball_age > BALL_FOR:
		drop_ball()
