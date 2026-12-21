extends SceneTree

const Terrain = preload("res://scripts/broadwater_terrain.gd")
const Water = preload("res://scripts/water_surface.gd")
const Sailing = preload("res://scripts/sailing.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	print("PASS " if condition else "FAIL ", message)
	if not condition:
		failures += 1


func run() -> void:
	var game = load("res://scenes/bay.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.tide_settings.preference_path = OS.get_temp_dir().path_join("windrush-test-tide-%d.cfg" % OS.get_process_id())
	game.tide_settings.mode = 0
	game._refresh_tide()
	game.controls.set_other_sailors(0)
	game._refresh_npc_count()
	game.controls.preference_path = OS.get_temp_dir().path_join("windrush-broadwater-controls.cfg")
	game.swell_settings.preference_path = OS.get_temp_dir().path_join("windrush-broadwater-swell-%d.cfg" % OS.get_process_id())
	game.wind_settings.preference_path = OS.get_temp_dir().path_join("windrush-broadwater-wind-%d.cfg" % OS.get_process_id())
	game.swell_settings.restore_defaults()
	game.wind_settings.restore_defaults()
	game.solar_clock.local_seconds = Time.get_unix_time_from_datetime_string("2026-06-21T11:48:00")
	game.solar_clock.rate_index = 0
	game._set_paused(true)
	var started := Time.get_ticks_msec()
	game.control_menu.location_picker.select(1)
	game.control_menu.location_picker.item_selected.emit(1)
	print("Broadwater loaded in ", Time.get_ticks_msec() - started, " ms")
	check(game.real_coast and Water.seabed.real_coast, "location menu activates the real coastline")
	var broadwater_sun: Vector3 = game.landscape.sun_direction
	check(broadwater_sun.distance_to(game.solar_clock.sun_direction(1)) < 0.00001, "Broadwater uses its actual latitude and longitude for the sun")
	check(is_equal_approx(game.wind_settings.bearing, 45.0) and game.sailing.wind_from.distance_to(Vector2(1, -1).normalized()) < 0.001, "Broadwater starts with a true northeast wind")
	check(is_equal_approx(game.sailing.wind_speed * Sailing.KNOTS_PER_MPS, 17.0), "Broadwater defaults to exactly 17 knots")
	check(game.landscape.get_node_or_null("BroadwaterTerrain") != null, "survey-derived terrain mesh is present")
	check(Terrain.texture != null and Terrain.heights.size() == Terrain.GRID_WIDTH * Terrain.GRID_HEIGHT, "packed elevation raster loads at full game resolution")
	check(game.sailing.position == Vector2(-1610.0, 565.0) and not game.landscape.hits_land(Terrain.START), "rider spawns just offshore from the Tourist Park")
	check(Water.depth(Terrain.START) > 0.4 and Water.depth(Terrain.START) < 6.0, "lagoon depth is navigable")
	check(game.landscape.hits_land(Vector2(-3500, 0)), "mainland terrain blocks sailing")
	check(Water.depth(Vector2(3000, 800)) > 15.0, "offshore shelf reaches deeper water")
	check(Water.nominal_swell_velocity.x < 0.0, "ocean swell travels west toward the Gold Coast")
	check(is_equal_approx(game.control_menu.swell_sliders["swell_direction"].value, 90.0), "Broadwater defaults to an easterly swell bearing")
	check(game.landscape.ocean_material.get_shader_parameter("terrain_field") == Terrain.texture, "ocean renderer shares the surveyed elevation texture")
	check(is_equal_approx(Water.depth(Terrain.START), -Terrain.elevation(Terrain.START)), "gameplay depth matches terrain")
	game.swell_settings.set_value("tide", 0.8)
	game._refresh_swell()
	check(absf(Water.depth(Terrain.START) + Terrain.elevation(Terrain.START) - 0.8) < 0.001, "tide changes depth on the map")
	game._reset()
	game._set_paused(false)
	game.controls.auto_trim_enabled = true
	for i in range(240):
		await physics_frame
	check(game.sailing.position.distance_to(Terrain.START) > 1.0, "rider sails on the new map")
	check(game.sailing.wipeout_time == 0, "normal starting run stays clear of land")
	game._set_paused(true)
	game.control_menu.wind_speed_slider.value = 24.0
	game.control_menu.wind_slider.value = 52.0
	game.control_menu.location_picker.select(0)
	game.control_menu.location_picker.item_selected.emit(0)
	check(not game.real_coast and not Water.seabed.real_coast, "original bay can be selected again")
	check(game.sailing.position == Sailing.START_POSITION and game.landscape.get_node_or_null("BroadwaterTerrain") == null, "original starting location and scenery restored")
	check(is_equal_approx(game.sailing.wind_speed, Sailing.WIND_SPEED) and game.wind_settings.bearing == WindSettings.DEFAULT_BEARING, "original bay retains its own wind settings")
	game.control_menu.location_picker.select(1)
	game.control_menu.location_picker.item_selected.emit(1)
	check(is_equal_approx(game.wind_settings.speed_knots, 24.0) and is_equal_approx(game.wind_settings.bearing, 52.0), "each location remembers its own wind preferences")
	game.control_menu.tabs.current_tab = 6
	game.control_menu._restore()
	check(is_equal_approx(game.wind_settings.speed_knots, 17.0) and is_equal_approx(game.wind_settings.bearing, 45.0), "Broadwater wind restore uses 17 knots NE")
	var old_swell: Dictionary = game.swell_settings.values.duplicate()
	check(not Terrain.contains(Vector2(-1900, -7000)), "Broadwater retains its original sailing bounds")
	game.control_menu.location_picker.select(2)
	game.control_menu.location_picker.item_selected.emit(2)
	check(game.landscape.get_node_or_null("ShearwaterTerrain") != null and game.landscape.get_node_or_null("BroadwaterTerrain") == null, "Shearwater is a separately selectable map")
	check(game.landscape.sun_direction.distance_to(game.solar_clock.sun_direction(2)) < 0.00001 and game.landscape.sun_direction.distance_to(broadwater_sun) > 0.0001 and game.solar_clock.date().hour == 11, "Shearwater preserves the local time and uses its own solar coordinates")
	var scenery = game.landscape.get_node("ShearwaterTerrain/ShearwaterScenery")
	check(scenery.road_polygon_count > 150 and scenery.house_count > 1000, "Shearwater real street polygons and residential buildings are present")
	check(scenery.mangrove_count > 500 and scenery.island_tree_count > 1000, "Crab Island mangroves and South Stradbroke woodland are dense")
	# The dummy headless renderer does not retain MultiMesh transforms.
	# Check source placement records and the instance count separately.
	var street_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(scenery.STREET_DATA))
	var park_clear := true
	var near_park := 0
	for house in street_data.houses:
		var point := Vector2(house[0], house[1])
		park_clear = park_clear and not scenery.PARK.grow(8.0).has_point(point)
		if Rect2(-2600, -5000, 450, 800).has_point(point):
			near_park += 1
	check(park_clear and near_park > 50, "houses line the nearby streets while the rigging park stays open")
	check(scenery.get_node_or_null("ShearwaterParkShadeTrees") != null, "the waterfront park has scattered shade trees")
	var towers := ["BroadwaterTower", "BayviewTower", "LeewardTower", "LesColonnades"]
	var present := true
	for tower_name in towers:
		present = present and scenery.get_node_or_null(tower_name) != null
	check(present and scenery.get_node("BroadwaterTower").scale.y > 100.0, "the four Bayview Harbour towers form the southern skyline")
	check(Terrain.heights.size() == Terrain.GRID_WIDTH * Terrain.SHEARWATER_GRID_HEIGHT and Terrain.contains(Vector2(-1900, -7000)) and Terrain.contains(Vector2(0, 1000)) and not Terrain.contains(Vector2(0, 2000)), "Shearwater uses the extended ten kilometre survey and separate sailing bounds")
	check(game.sailing.position == Terrain.SHEARWATER_START and not game.landscape.hits_land(Terrain.SHEARWATER_START), "Shearwater starts just off the park foreshore")
	check(game.sailing.forward().x > 0.99, "Shearwater starts sailing out from the western shore")
	check(is_equal_approx(game.wind_settings.bearing, 180.0) and game.sailing.wind_from.distance_to(Vector2.DOWN) < 0.001 and is_equal_approx(game.sailing.wind_speed * Sailing.KNOTS_PER_MPS, 20.0), "Shearwater defaults to a true 20-knot southerly")
	var lee := Vector2(-1900, -5850)
	check(game.wind_settings.wind_shadows_enabled and Water.depth(lee) > 0.3 and game.wind_field.shelter_at(lee) > 0.25 and game.wind_field.shelter_at(Vector2(2000, -5850)) < 0.02, "Shearwater mangroves shelter the water downwind while exposed ocean stays windy")
	check(is_equal_approx(game.swell_settings.values.swell_height, 1.0) and Water.nominal_swell_velocity.y < 0.0 and absf(Water.nominal_swell_velocity.x) < 0.1, "Shearwater defaults to one metre swell travelling north")
	check(is_equal_approx(game.control_menu.swell_sliders["swell_direction"].value, 180.0), "Shearwater starts with swell from south on the compass")
	game.control_menu._change_swell_preset(0)
	check(Vector2(Water.wave_vectors[0].x, Water.wave_vectors[0].y).dot(Vector2.DOWN) > 0.9999, "Shearwater can reverse swell to a northerly")
	game.control_menu._change_swell_preset(4)
	check(Water.swell_gain(Water.seabed.sample(Vector2(-1800, -4625))) > 0.4, "southerly wind swell develops across the lagoon fetch")
	check(game.landscape.ocean_material.get_shader_parameter("terrain_origin") == Terrain.SHEARWATER_ORIGIN and game.landscape.ocean_material.get_shader_parameter("coastal_center") == Water.seabed.center, "Shearwater water and terrain share the northern coordinate grid")
	game._set_paused(false)
	for i in range(240):
		await physics_frame
	check(game.sailing.position.x > Terrain.SHEARWATER_START.x + 3.0 and game.sailing.wipeout_time == 0, "Shearwater rider sails east away from the park")
	game._set_paused(true)
	game.control_menu.wind_speed_slider.value = 25.0
	game.control_menu.swell_sliders["swell_height"].value = 1.24
	game.control_menu.location_picker.select(1)
	game.control_menu.location_picker.item_selected.emit(1)
	check(game.sailing.position == Terrain.START and game.swell_settings.values == old_swell and game.wind_settings.bearing == 45.0, "returning to Broadwater restores its separate terrain and conditions")
	game.control_menu.location_picker.select(2)
	game.control_menu.location_picker.item_selected.emit(2)
	check(is_equal_approx(game.wind_settings.speed_knots, 25.0) and is_equal_approx(game.swell_settings.values.swell_height, 1.24), "Shearwater remembers its own wind and swell settings")
	game.control_menu.tabs.current_tab = 1
	game.control_menu._restore()
	check(is_equal_approx(game.swell_settings.values.swell_height, 1.0), "Shearwater swell restore returns to 1 metre")
	DirAccess.remove_absolute(game.swell_settings.preference_path)
	DirAccess.remove_absolute(game.wind_settings.preference_path)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
