class_name DayNight
extends Node
## Runs the day/night cycle: moves the sun and moon, and blends the sky, fog, ambient light and stars
## between the looks in data/day_night.json (via DayClock).
##
## The HOST owns the time. A client asks for it once its world is ready (request_hour); the host
## answers and then re-sends it every sync_seconds to every client that asked, so every player,
## late joiners included, sees the same time of day. Between syncs each peer just runs the clock.
##
## Debug: /time [hour] (host only) shows or sets the time for everyone.

## Emitted when the time is set from outside the normal flow (host /time, or a sync from the host).
signal hour_set(hour: float)

## Host: peers that asked for the time and get every sync.
var listeners: Dictionary = {}
## Tests: Callable(peer_id: int, method: StringName, args: Array) used instead of the network.
var test_transport: Callable
var clock: DayClock
var is_host := true
## Optional: Callable() -> float, how much the local player stands in the Ancient Grove (0..1, as
## TerrainGenerator.grove_weight). The look fades towards the grove look (DayClock.grove) by it.
var grove_weight: Callable
## How much of the grove look is showing now (follows grove_weight over grove.fade_seconds).
var grove_amount := 0.0

var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _since_sync := 0.0
var _since_grove_check := 0.0
var _grove_target := 0.0

static var _stars: ImageTexture


## Call before adding to the tree. `sun` is the scene's DirectionalLight3D; a moon light is added.
func setup(p_clock: DayClock, env: Environment, sun: DirectionalLight3D, host_mode: bool) -> void:
	clock = p_clock
	_env = env
	_sun = sun
	is_host = host_mode
	if env != null:
		# Fog fades distant land into the air colour, but must not paint over the sky itself (it
		# would hide the sky gradient, the sun and the stars).
		env.fog_sky_affect = 0.15
	if env != null and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		_sky = env.sky.sky_material
		_sky.sky_cover = star_texture()
		_sky.ground_bottom_color = Color(0.08, 0.07, 0.06)


func _ready() -> void:
	if _sun != null:
		_moon = DirectionalLight3D.new()
		_moon.name = "Moon"
		_moon.light_color = Color(0.62, 0.7, 0.95)
		_moon.shadow_enabled = false
		add_child(_moon)  # a 3D node under a plain Node sits in world space
	if is_host:
		multiplayer.peer_disconnected.connect(func(id: int) -> void: listeners.erase(id))
	else:
		_send(1, &"request_hour", [])
	apply()


func _process(delta: float) -> void:
	clock.advance(delta)
	_follow_grove(delta)
	apply()
	if is_host and not listeners.is_empty():
		_since_sync += delta
		if _since_sync >= clock.sync_seconds:
			_since_sync = 0.0
			for id: int in listeners:
				_send(id, &"sync_hour", [clock.hour])


## Moves grove_amount towards where the player stands (checked a few times a second).
func _follow_grove(delta: float) -> void:
	if not grove_weight.is_valid():
		return
	_since_grove_check += delta
	if _since_grove_check >= 0.25:
		_since_grove_check = 0.0
		_grove_target = clampf(grove_weight.call(), 0.0, 1.0)
	var fade: float = clock.grove.get("fade_seconds", 3.0)
	grove_amount = move_toward(grove_amount, _grove_target, delta / fade)


## The hour's look with the grove look blended in by `amount` (0..1): green, misty light. The
## grove fog is scaled by the hour's ambient light, so grove nights stay dark.
static func with_grove(look: Dictionary, grove: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0 or grove.is_empty():
		return look
	var out := look.duplicate()
	var a := clampf(amount, 0.0, 1.0)
	var tint: Color = grove.light_tint
	var m: float = grove.mix * a
	var fog: Color = (grove.fog_color as Color) * clampf(float(look.ambient), 0.15, 1.0)
	fog.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(fog, a)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), float(grove.fog_density)), a)
	out.sun_color = (look.sun_color as Color).lerp((look.sun_color as Color) * tint, m)
	out.sky_horizon = (look.sky_horizon as Color).lerp(out.fog_color, m)
	return out


## Draws the current hour: sun and moon direction and strength, sky colours, stars, fog, ambient.
func apply() -> void:
	PetBody.night = PetBody.night_from_hour(clock.hour)  # night-glowing creatures shine with it
	var look := with_grove(clock.sample(clock.hour), clock.grove, grove_amount)
	var to_sun := DayClock.sun_direction(clock.hour)
	if _sun != null:
		_sun.light_color = look.sun_color
		_sun.light_energy = look.sun_energy
		_sun.visible = look.sun_energy > 0.01
		_aim(_sun, to_sun)
	if _moon != null and _moon.is_inside_tree():
		_moon.light_energy = look.moon_energy
		_moon.visible = look.moon_energy > 0.01
		_aim(_moon, -to_sun)
	if _sky != null:
		_sky.sky_top_color = look.sky_top
		_sky.sky_horizon_color = look.sky_horizon
		_sky.ground_horizon_color = (look.sky_horizon as Color).darkened(0.35)
		_sky.sky_cover_modulate = Color(1, 1, 1, look.stars)
	if _env != null:
		_env.fog_light_color = look.fog_color
		_env.fog_density = look.fog_density
		_env.ambient_light_energy = look.ambient


## HOST. Sets the time for everyone (the /time command). Time only goes forward: an earlier hour is
## that hour tomorrow.
func set_hour(h: float) -> void:
	var wrapped := DayClock.wrap_hour(h)
	if wrapped < clock.hour:
		clock.day += 1
	clock.hour = wrapped
	apply()
	hour_set.emit(clock.hour)
	for id: int in listeners:
		_send(id, &"sync_hour", [clock.hour])


## HOST. A client asked for the time: remember it and answer. Returns the hour sent.
func handle_request(sender: int) -> float:
	listeners[sender] = true
	_send(sender, &"sync_hour", [clock.hour])
	return clock.hour


## CLIENT. Takes the host's time.
func receive_hour(h: Variant) -> void:
	if not (h is float or h is int):
		return
	clock.hour = DayClock.wrap_hour(float(h))
	apply()
	hour_set.emit(clock.hour)


@rpc("any_peer", "call_remote", "reliable")
func request_hour() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func sync_hour(h: Variant) -> void:
	if not is_host:
		receive_hour(h)


## "HH:MM" for an hour of the day, e.g. 18.5 -> "18:30".
static func format_hour(h: float) -> String:
	var minutes := int(floorf(DayClock.wrap_hour(h) * 60.0 + 0.5)) % (24 * 60)
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


## A 1024x512 night-sky panorama of small stars, made once in code (no image asset).
static func star_texture() -> ImageTexture:
	if _stars != null:
		return _stars
	var img := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(1400):
		var x := rng.randi_range(0, 1023)
		var y := rng.randi_range(0, 300)  # upper sky only; the horizon stays clear
		var b := rng.randf_range(0.35, 1.0) * (1.0 - float(y) / 360.0)
		img.set_pixel(x, y, Color(b, b, b * 1.05, 1.0))
	_stars = ImageTexture.create_from_image(img)
	return _stars


func _aim(light: DirectionalLight3D, towards: Vector3) -> void:
	# A DirectionalLight3D shines along its -Z axis, i.e. away from where the light comes from.
	light.basis = Basis.looking_at(-towards, Vector3.UP)


func _send(peer: int, method: StringName, args: Array) -> void:
	if test_transport.is_valid():
		test_transport.call(peer, method, args)
		return
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer:
		return  # offline (e.g. world.tscn opened from the editor): nobody to tell
	callv("rpc_id", [peer, method] + args)
