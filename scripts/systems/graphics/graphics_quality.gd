class_name GraphicsQuality
extends RefCounted
## The graphics quality setting (S4-13): Low, Medium or High, saved per player in GameSettings
## (GRAPHICS_QUALITY). Low keeps slower PCs smooth; High adds what a fast PC can afford. Comfort view
## and the field of view are separate settings and are not touched here.
##
##   var p := GraphicsQuality.preset(GraphicsQuality.LOW)
##   GraphicsQuality.apply(GraphicsQuality.current(), {"env": env, "sun": sun, "viewer": viewer,
##       "sky": sky, "water": water_material, "lights": block_lights})
##
## Every target is optional: apply() changes only those it is given.

const LOW := "low"
const MEDIUM := "medium"
const HIGH := "high"
const LEVELS: Array[String] = [LOW, MEDIUM, HIGH]
const DEFAULT := LOW  # (S5-28: safe on any PC; players with a stronger one turn it up)
## The menu's name for each level (keys in data/strings.json).
const LABELS := {LOW: "ui.graphics.low", MEDIUM: "ui.graphics.medium", HIGH: "ui.graphics.high"}

## What each level turns on:
##   shadows          the sun and moon cast shadows
##   shadow_distance  how far from the camera shadows are drawn (blocks)
##   shadow_size      the sun's shadow map (pixels a side)
##   ssao             soft dark corners from the screen. Off at every level: on the family's PC it drew a black shape over
##                    part of the picture for one frame in about a thousand. (The mesher's own corner shading is always on.)
##   view_distance    how far terrain is loaded and drawn (blocks)
##   clouds           clouds drift across the sky
##   water_waves      the water surface moves
##   lights           how many real lights lanterns may use (at most data/lights.json's pool)
##   wildlife         how much of the birds, fish, butterflies and crabs is drawn (S5-9, 0 to 1)
##   rain             raindrops for each block around you (S5-10)
##   shafts           shafts of light for each tree in a wood at golden hour (S5-10)
##   smooth           edges are smoothed (FXAA) (S7-16)
##   glow             a soft glow round lamps, glowcaps and other bright things (S7-16)
##   radiance         the size of the sky reflection map
const PRESETS := {
	LOW: {"shadows": false, "shadow_distance": 0.0, "shadow_size": 1024, "ssao": false, "view_distance": 64,
		"clouds": true, "water_waves": true, "lights": 6, "wildlife": 0.5, "rain": 1, "shafts": 0, "smooth": false, "glow": false, "radiance": Sky.RADIANCE_SIZE_32},
	MEDIUM: {"shadows": true, "shadow_distance": 80.0, "shadow_size": 2048, "ssao": false, "view_distance": 96,
		"clouds": true, "water_waves": true, "lights": 12, "wildlife": 1.0, "rain": 2, "shafts": 1, "smooth": true, "glow": true, "radiance": Sky.RADIANCE_SIZE_64},
	HIGH: {"shadows": true, "shadow_distance": 140.0, "shadow_size": 4096, "ssao": false, "view_distance": 128,
		"clouds": true, "water_waves": true, "lights": 16, "wildlife": 1.0, "rain": 3, "shafts": 2, "smooth": true, "glow": true, "radiance": Sky.RADIANCE_SIZE_128},
}


## `level` if it is one of LEVELS, else DEFAULT.
static func checked(level: Variant) -> String:
	return level if level is String and LEVELS.has(level) else DEFAULT


## The settings of `level` (DEFAULT's if it is not a level).
static func preset(level: Variant) -> Dictionary:
	return PRESETS[checked(level)]


## This player's level: the one they chose, or DEFAULT.
static func current() -> String:
	return checked(GameSettings.get_string(GameSettings.GRAPHICS_QUALITY))


## Saves `level` as this player's setting (ignored if it is not a level).
static func save(level: String) -> void:
	if LEVELS.has(level):
		GameSettings.set_value(GameSettings.GRAPHICS_QUALITY, level)


## Only what is brighter than sunlit snow glows: the bright pixels of lamps, glowcaps and stars, not the sky or the ground.
static func _set_glow(env: Environment, on: bool) -> void:
	env.glow_enabled = on
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.3
	env.glow_hdr_scale = 2.0  # (DayNight sets how strong it is: most in the dark)
	env.glow_strength = 1.0
	env.glow_bloom = 0.0


## Sets `level` on whichever renderer parts `to` has:
##   env: Environment, sun: DirectionalLight3D, moon: DirectionalLight3D, viewer: VoxelViewer,
##   viewport: Viewport, sky: Sky, sky_material: ShaderMaterial (Haven's sky), water and surf: ShaderMaterial, lights: BlockLights
static func apply(level: Variant, to: Dictionary) -> Dictionary:
	var p := preset(level)
	var sun: Variant = to.get("sun")
	if sun is DirectionalLight3D:
		var s := sun as DirectionalLight3D
		s.shadow_enabled = p.shadows
		s.directional_shadow_max_distance = maxf(1.0, p.shadow_distance)
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if p.shadow_distance <= 90.0 \
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	SoftShadow.beside_shadows(p.shadows)
	var moon: Variant = to.get("moon")
	if moon is DirectionalLight3D:
		(moon as DirectionalLight3D).shadow_enabled = false  # moonlight is too faint to be worth it
	var env: Variant = to.get("env")
	if env is Environment:
		(env as Environment).ssao_enabled = p.ssao
		_set_glow(env as Environment, p.glow)
	var viewport: Variant = to.get("viewport")
	if viewport is Viewport:
		(viewport as Viewport).screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.smooth else Viewport.SCREEN_SPACE_AA_DISABLED
	var viewer: Variant = to.get("viewer")
	if viewer != null and is_instance_valid(viewer) and "view_distance" in viewer:
		viewer.view_distance = int(p.view_distance)
	var sky: Variant = to.get("sky")
	if sky is Sky:
		(sky as Sky).radiance_size = p.radiance
	var sky_mat: Variant = to.get("sky_material")
	if sky_mat is ShaderMaterial:
		(sky_mat as ShaderMaterial).set_shader_parameter("clouds_on", p.clouds)
	for key: String in ["water", "surf"]:
		var water: Variant = to.get(key)
		if water is ShaderMaterial:
			(water as ShaderMaterial).set_shader_parameter("waves", 1.0 if p.water_waves else 0.0)
	var lights: Variant = to.get("lights")
	if lights is BlockLights:
		(lights as BlockLights).limit = int(p.lights)
	var wildlife: Variant = to.get("wildlife")
	if wildlife is WildlifeView:
		(wildlife as WildlifeView).amount = float(p.wildlife)
	var weather: Variant = to.get("weather")
	if weather is WeatherView:
		(weather as WeatherView).drops = int(p.rain)
	var shafts: Variant = to.get("shafts")
	if shafts is LightShafts:
		(shafts as LightShafts).per_tree = int(p.shafts)
	if to.get("shadow_atlas", false):
		RenderingServer.directional_shadow_atlas_set_size(int(p.shadow_size), true)
	return p
