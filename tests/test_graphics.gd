extends "res://tests/base_test.gd"
## S4-13: the graphics pass. The quality setting (Low / Medium / High) and that it reaches the
## renderer, Haven's sky (clouds, the sun's glow, stars), and the biome looks (meadow morning mist,
## crisp Highlands air, the golden grove).


func _with_settings(body: Callable) -> void:
	var saved := GameSettings.path
	GameSettings.path = "user://test_graphics_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	body.call()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = saved


# --- The quality setting ------------------------------------------------------------------------

func test_each_level_says_everything_and_low_is_lightest() -> void:
	var keys: Array = GraphicsQuality.preset(GraphicsQuality.MEDIUM).keys()
	for level: String in GraphicsQuality.LEVELS:
		assert_eq(GraphicsQuality.preset(level).keys(), keys, "%s sets the same things" % level)
	var low := GraphicsQuality.preset(GraphicsQuality.LOW)
	var med := GraphicsQuality.preset(GraphicsQuality.MEDIUM)
	var high := GraphicsQuality.preset(GraphicsQuality.HIGH)
	assert_false(low.shadows, "Low: no shadows")
	assert_false(low.ssao)
	assert_true(low.clouds, "S26-1: two looks at a picture of clouds cost nothing")
	assert_true(low.view_distance < med.view_distance and med.view_distance < high.view_distance)
	assert_true(low.lights < med.lights and med.lights <= high.lights)
	assert_true(med.shadows and high.shadows)
	assert_false(med.ssao or high.ssao, "it makes the picture flash black on some graphics chips")
	assert_eq(med.view_distance, 96, "Medium is today's view")
	assert_eq(GraphicsQuality.checked("ultra"), GraphicsQuality.DEFAULT)
	assert_eq(GraphicsQuality.checked(3), GraphicsQuality.DEFAULT)
	assert_eq(GraphicsQuality.preset("nonsense"), low)


func test_the_level_is_saved_per_player() -> void:
	_with_settings(func() -> void:
		assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW, "Low until chosen")
		GraphicsQuality.save(GraphicsQuality.LOW)
		assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW)
		GraphicsQuality.save("ultra")
		assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW, "not a level: ignored")
		GameSettings.set_value(GameSettings.GRAPHICS_QUALITY, 7)
		assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW, "unreadable: the default"))


func test_the_quality_setting_reaches_the_renderer() -> void:
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	var moon := DirectionalLight3D.new()
	moon.shadow_enabled = true
	var sky := Sky.new()
	var sky_mat := DayNight.make_sky_material()
	var water := BlockLibrary.material(BlockLibrary.Kind.WATER)
	var viewer := VoxelViewer.new()
	var lights := BlockLights.new()
	var to := {"env": env, "sun": sun, "moon": moon, "sky": sky, "sky_material": sky_mat, "water": water,
		"viewer": viewer, "lights": lights}
	GraphicsQuality.apply(GraphicsQuality.LOW, to)
	assert_false(sun.shadow_enabled, "Low: the sun casts no shadow")
	assert_false(moon.shadow_enabled)
	assert_false(env.ssao_enabled)
	assert_eq(viewer.view_distance, 64)
	assert_eq(sky.radiance_size, Sky.RADIANCE_SIZE_32)
	assert_eq(sky_mat.get_shader_parameter("clouds_on"), true)
	assert_eq(water.get_shader_parameter("waves"), 1.0)
	assert_eq(lights.limit, 6)
	GraphicsQuality.apply(GraphicsQuality.HIGH, to)
	assert_true(sun.shadow_enabled)
	assert_near(sun.directional_shadow_max_distance, 140.0)
	assert_false(env.ssao_enabled)
	env.ssao_enabled = true
	assert_eq(viewer.view_distance, 128)
	assert_eq(sky_mat.get_shader_parameter("clouds_on"), true)
	assert_eq(water.get_shader_parameter("waves"), 1.0)
	assert_eq(lights.limit, 16)
	GraphicsQuality.apply(GraphicsQuality.MEDIUM, {"sun": sun})  # only what it is given
	assert_near(sun.directional_shadow_max_distance, 80.0)
	assert_true(env.ssao_enabled, "not given: left alone")
	sun.free()
	moon.free()
	viewer.free()
	lights.free()


func test_the_dark_is_never_pure_black_outside() -> void:
	assert_near(DayNight.night_floor(1.0, 0.0), 0.0, 0.0001, "by day the sky lights everything")
	assert_near(DayNight.night_floor(0.18, 0.0), 0.5, 0.0001)
	assert_near(DayNight.night_floor(0.18, 1.0), 0.0, 0.0001, "catacombs and dark mist stay dark")
	assert_near(HandView.own_light(1.0), 0.0, 0.0001)
	assert_near(HandView.own_light(0.16), HandView.OWN_LIGHT, 0.0001, "what you hold shows in the dark")


func test_smooth_edges_and_glow_come_with_medium() -> void:
	var env := Environment.new()
	var view := SubViewport.new()
	GraphicsQuality.apply(GraphicsQuality.LOW, {"env": env, "viewport": view})
	assert_false(env.glow_enabled)
	assert_eq(view.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	for level: String in [GraphicsQuality.MEDIUM, GraphicsQuality.HIGH]:
		GraphicsQuality.apply(level, {"env": env, "viewport": view})
		assert_true(env.glow_enabled)
		assert_eq(view.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	GraphicsQuality.apply(GraphicsQuality.LOW, {"env": env, "viewport": view})
	assert_false(env.glow_enabled, "and go with it")
	assert_eq(view.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	assert_true(DayNight.glow_for(0.18) > 5.0 * DayNight.glow_for(0.7), "lamps glow in the dark, hardly by day")
	assert_near(DayNight.white_for(0.18), 1.0, 0.0001, "nights are as bright as they were")
	assert_true(DayNight.white_for(0.7) > 1.5)
	view.free()


func test_low_uses_fewer_lantern_lights() -> void:
	var lights := BlockLights.new()
	var data := BlockLightData.load_file(ItemRegistry.load_file())
	var at: Array = [Vector3(0.5, 11.5, 0.5)]
	lights.setup(data, null, Callable(), func() -> float: return 23.0, func() -> Variant: return at[0])
	host.add_child(lights)
	for i in 30:
		lights.chooser.put(Vector3i(i * 2, 10, 0), BlockLibrary.LANTERN)
	lights.refresh()
	assert_eq(lights.lit_cells().size(), data.pool)
	GraphicsQuality.apply(GraphicsQuality.LOW, {"lights": lights})
	lights.refresh()
	assert_eq(lights.lit_cells().size(), 6, "Low: six real lights")
	assert_true(lights.lit_cells().has(Vector3i(0, 10, 0)), "still the nearest")
	lights.free()


func test_the_menu_offers_the_three_levels() -> void:
	_with_settings(func() -> void:
		GraphicsQuality.save(GraphicsQuality.HIGH)
		var menu: Node = load("res://scenes/ui/main_menu.tscn").instantiate()
		host.add_child(menu)
		menu.open_settings()
		var pick := menu.find_child("GraphicsQuality", true, false) as OptionButton
		assert_true(pick != null, "a Graphics choice in the menu")
		assert_eq(pick.item_count, 3)
		assert_eq(pick.selected, 2, "shows the saved level")
		pick.select(0)
		pick.item_selected.emit(0)
		assert_eq(GraphicsQuality.current(), GraphicsQuality.LOW, "choosing saves it")
		menu.free())


# --- The sky ------------------------------------------------------------------------------------

func test_the_sky_glows_at_sunset_and_shows_stars_at_night() -> void:
	var clock := DayClock.load_default()
	var mat := DayNight.make_sky_material()
	assert_true(mat.get_shader_parameter("cloud_noise") != null, "clouds are drawn from a made texture")
	assert_true(mat.get_shader_parameter("stars") != null)
	DayNight.sky_shader_look(mat, clock.sample(12.0), DayClock.sun_direction(12.0), Vector2.ZERO)
	var noon_glow: float = mat.get_shader_parameter("glow_amount")
	assert_near(float(mat.get_shader_parameter("stars_amount")), 0.0, 0.001, "no stars at noon")
	DayNight.sky_shader_look(mat, clock.sample(18.1), DayClock.sun_direction(18.1), Vector2(0.3, 0.1))
	var sunset_glow: float = mat.get_shader_parameter("glow_amount")
	assert_true(sunset_glow > noon_glow + 0.3, "a warm glow round the low sun (%.2f vs %.2f)" % [sunset_glow, noon_glow])
	var glow: Color = mat.get_shader_parameter("glow_color")
	assert_true(glow.r > glow.b, "warm")
	assert_eq(mat.get_shader_parameter("cloud_drift"), Vector2(0.3, 0.1), "the clouds drift")
	DayNight.sky_shader_look(mat, clock.sample(23.0), DayClock.sun_direction(23.0), Vector2.ZERO)
	assert_near(float(mat.get_shader_parameter("stars_amount")), 1.0, 0.001, "stars at night")
	assert_near(float(mat.get_shader_parameter("glow_amount")), 0.0, 0.001, "no sun, no glow")
	var night_cloud: Color = mat.get_shader_parameter("cloud_color")
	assert_true(night_cloud.get_luminance() < 0.3, "clouds are dark at night")
	assert_eq(mat.get_shader_parameter("below"), clock.sample(23.0).fog_color, "below the horizon: the fog colour")


func test_day_night_drives_the_sky_shader() -> void:
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = DayNight.make_sky_material()
	var dn := DayNight.new()
	var clock := DayClock.load_default()
	clock.hour = 23.0
	dn.setup(clock, env, null, true)
	dn.apply()
	var mat: ShaderMaterial = env.sky.sky_material
	assert_near(float(mat.get_shader_parameter("stars_amount")), 1.0, 0.001)
	dn.free()


# --- Biome looks --------------------------------------------------------------------------------

func test_meadow_mornings_are_misty() -> void:
	var c := DayClock.load_default()
	var mist := c.morning_mist
	assert_near(DayNight.mist_at(mist, 12.0), 0.0, 0.001, "no mist at noon")
	assert_near(DayNight.mist_at(mist, 2.0), 0.0, 0.001, "nor at night")
	assert_near(DayNight.mist_at(mist, float(mist.peak)), 1.0, 0.001)
	assert_near(DayNight.mist_at(mist, float(mist.gone)), 0.0, 0.001, "gone in the morning")
	var h: float = mist.peak
	var plain := c.sample(h)
	var meadow := DayNight.look_at(c, h, 0.0, 0.0)
	assert_true(float(meadow.fog_density) > float(plain.fog_density) * 2.0, "thick morning fog in the meadow")
	var grove := DayNight.look_at(c, h, 1.0, 0.0)
	assert_true(float(grove.fog_density) <= float(c.grove.fog_density) + 0.0001, "the grove keeps its own air")
	assert_eq(DayNight.look_at(c, 12.0, 0.0, 0.0), DayNight.look_at(c, 12.0, 0.0, 0.0))
	assert_near(float(DayNight.look_at(c, 12.0, 0.0, 0.0).fog_density), float(c.sample(12.0).fog_density), 0.00001,
		"the meadow at noon is as before")


func test_the_highlands_air_is_crisp_and_the_grove_light_golden() -> void:
	var c := DayClock.load_default()
	var noon := c.sample(12.0)
	var high := DayNight.look_at(c, 12.0, 0.0, 1.0)
	assert_true(float(high.fog_density) < float(noon.fog_density), "thinner fog up high")
	var mist_high := DayNight.look_at(c, float(c.morning_mist.peak), 0.0, 1.0)
	assert_true(float(mist_high.fog_density) <= float(c.sample(float(c.morning_mist.peak)).fog_density),
		"no meadow mist in the Highlands")
	var tint: Color = c.grove.light_tint
	assert_true(tint.r > tint.b and tint.g > tint.b, "golden light in the grove (%s)" % tint)


func test_bad_biome_settings_fall_back_to_defaults() -> void:
	var c := DayClock.from_settings({"highlands": {"fog_color": 5, "mix": 9}, "morning_mist": {"from": 9, "peak": 6, "gone": 7}})
	assert_eq(c.highlands.fog_color, Color(DayClock.HIGHLANDS_DEFAULTS.fog_color))
	assert_near(c.highlands.mix, 1.0, 0.001, "mix is at most 1")
	assert_near(c.morning_mist.peak, DayClock.MIST_DEFAULTS.peak, 0.001, "out of order: the defaults")


func test_the_axe_has_a_blade() -> void:
	# The axe icon used to be a disc on a stick: the head now reaches well out from the handle.
	var img := ItemIcons.image_for("stone_axe", ItemRegistry.load_file())
	var grey := 0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.5 and absf(p.r - p.b) < 0.05 and p.r > 0.4:
				grey += 1
	assert_true(grey > 70, "a big stone head (%d pixels)" % grey)
