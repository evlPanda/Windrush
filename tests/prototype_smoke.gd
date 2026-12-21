extends SceneTree

const Sailing = preload("res://scripts/sailing.gd")
const SurfCamera = preload("res://scripts/surf_camera.gd")
const Settings = preload("res://scripts/control_settings.gd")
const SwellSettings = preload("res://scripts/swell_settings.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
const WindField = preload("res://scripts/wind_field.gd")
const SolarClock = preload("res://scripts/solar_clock.gd")
const Stance = preload("res://scripts/rider_stance.gd")
const Water = preload("res://scripts/water_surface.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")
const Windsurfer = preload("res://scripts/windsurfer.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ", message)
	else:
		failures += 1
		printerr("FAIL ", message)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func trigger(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_TRIGGER_RIGHT
	event.axis_value = value
	Input.parse_input_event(event)


func joy_button(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

# Keep the established north-wind regression scenarios comparable; wind
# configuration itself is tested through all eight presets in _test_wind.
func _offshore_state() -> Sailing:
	var state := Sailing.new()
	state.set_wind_from(Vector2.UP)
	state.reset()
	return state


func run() -> void:
	var game = load("res://scenes/bay.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.tide_settings.preference_path = OS.get_temp_dir().path_join("windrush-test-tide-%d.cfg" % OS.get_process_id())
	game.tide_settings.mode = 0
	game._refresh_tide()
	game.controls.set_other_sailors(0)
	game._refresh_npc_count()
	game.controls.preference_path = OS.get_temp_dir().path_join("windrush-live-controls-smoke-%d.cfg" % OS.get_process_id())
	game.swell_settings.preference_path = OS.get_temp_dir().path_join("windrush-live-swell-smoke-%d.cfg" % OS.get_process_id())
	game.wind_settings.preference_path = OS.get_temp_dir().path_join("windrush-live-wind-smoke-%d.cfg" % OS.get_process_id())
	game.controls.restore_defaults()
	game.controls.restore_gybe_defaults()
	game.controls.restore_audio_defaults()
	game.controls.restore_rider_defaults()
	game.controls.restore_rig_defaults()
	game.swell_settings.restore_defaults()
	game._refresh_swell()
	_test_solar_clock(game)
	_test_wind(game)
	_test_gusts(game)
	_test_wind_shadows(game)
	# Keep the established handling regressions in steady wind.
	game.wind_settings.gusts_enabled = false
	game.wind_settings.wind_shadows_enabled = false
	game.wind_settings.set_bearing(0.0)
	game._refresh_wind()
	game._reset()
	await frames(3)
	check(game.sailing.speed < 0.20 and game.sailing.trim == 0.0, "rider starts almost stationary with no sail trim")
	check(game.ambient_audio.player.stream is AudioStreamGenerator, "recorded wind and water mixer loads")
	check(absf(angle_difference(game.rider.head.rotation.y, 0.0)) < 0.001, "rider looks along the board heading")
	key(KEY_S, true)
	await frames(58)
	key(KEY_S, false)
	await frames(210)
	var starting_trim: float = game.sailing.trim
	check(game.sailing.ideal_trim > starting_trim + 0.10, "accelerating shifts the optimum toward sheeted-in trim")
	key(KEY_S, true)
	await frames(25)
	key(KEY_S, false)
	await frames(285)
	print("Reached ", game.sailing.speed * Sailing.KNOTS_PER_MPS, " knots, trim ", game.sailing.trim, ", position ", game.sailing.position)
	check(game.sailing.planing and game.sailing.speed > Sailing.WIND_SPEED, "progressive sheet-in brings the rider onto the plane faster than the true wind")
	check(game.sailing.trim > 0.73 and game.sailing.trim < 0.84, "keyboard holds progressive trim")
	check(game.wake.samples.size() > 10, "planing leaves a wake")
	_test_camera_distance(game)
	_test_wave_surface(game)
	_test_wind_swell_shape(game)
	_test_static_island_batches(game)
	key(KEY_W, true)
	await frames(15)
	key(KEY_W, false)
	check(game.sailing.trim < 0.67, "W sheets out")
	var old_heading: float = game.sailing.heading
	key(KEY_LEFT, true)
	await frames(80)
	key(KEY_LEFT, false)
	check(game.sailing.heading > old_heading + 0.5, "relative left steering turns toward the wind")
	key(KEY_R, true)
	await frames(2)
	key(KEY_R, false)
	check(game.sailing.position.distance_to(Sailing.START_POSITION) < 0.1 and game.sailing.trim < 0.05, "R resets prototype")
	key(KEY_DOWN, true)
	await frames(15)
	key(KEY_DOWN, false)
	check(game.sailing.trim > 0.08, "arrow-key sheet control")
	trigger(0.56)
	await frames(35)
	check(absf(game.sailing.trim - 0.56) < 0.05, "simulated analogue trigger controls trim")
	trigger(0.0)
	await frames(35)
	check(game.sailing.trim < 0.05, "released analogue trigger sheets out")
	key(KEY_ESCAPE, true)
	await frames(2)
	key(KEY_ESCAPE, false)
	check(game.paused, "Escape pauses the game")
	check(game.control_menu.visible, "pause opens the control options")
	var pause_position: Vector2 = game.sailing.position
	await frames(30)
	check(game.sailing.position == pause_position, "sailing stops while paused")
	key(KEY_ESCAPE, true)
	await frames(2)
	key(KEY_ESCAPE, false)
	check(not game.paused, "Escape resumes the game")
	check(not game.control_menu.visible, "resume closes the control options")
	_test_control_preferences(game)
	_test_swell_options(game)
	_test_gybe_options(game)
	_test_audio_options(game)
	_test_rider_options(game)
	_test_rig_options(game)
	await _test_auto_trim(game)
	await _test_played_gybe(game)
	_test_apparent_wind()
	_test_wind_speed_scaling()
	_test_planing_transition()
	_test_oversheeting()
	_test_surfing()
	_test_wave_overtaking(game)
	await _test_played_surf(game)
	_test_jump_physics()
	_test_airborne_stance(game)
	_test_jump_animation_sequence(game)
	await _test_played_jump(game)
	await _test_collision_reasons(game)
	var state := _offshore_state()
	state.heading = 0.0
	for i in range(240):
		state.step(1.0 / 60.0, 0.0, 0.8)
	check(state.speed < 0.01 and state.point_of_sail < 1.0, "directly into the wind: no propulsion")
	state.reset()
	for i in range(1200):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	check(state.planing, "beam reach: planing")
	var wiped := false
	for i in range(220):
		state.step(1.0 / 60.0, 1.0, state.ideal_trim)
		if state.wipeout_time > 0.0:
			wiped = true
			break
	check(not wiped, "sustained high-speed carve stays upright")
	state.wipeout("Hit the shoreline")
	check(state.wipeout_reason == "Hit the shoreline", "collision wipeout records the cause")
	var initial_reason := state.wipeout_reason
	state.wipeout("Another cause")
	check(state.wipeout_reason == initial_reason, "wipeout retains its original cause during recovery")
	for i in range(150):
		state.step(1.0 / 60.0, 0.0, 0.0)
	check(state.wipeout_time == 0.0 and state.speed < 0.1, "wipeout recovery")
	check(state.wipeout_reason.is_empty(), "wipeout explanation clears after recovery")
	state.reset()
	state.heading = 0.1
	state.step(1.0 / 60.0, 0.0, 0.55)
	state.heading = 0.3
	state.step(1.0 / 60.0, 0.0, 0.55)
	check(state.sail_side == -1.0 and state.manoeuvre == "TACK", "assisted tack swaps sail side")
	state.heading = -PI + 0.3
	state.step(1.0 / 60.0, 0.0, 0.22)
	check(state.sail_side == 1.0 and state.manoeuvre == "GYBE", "assisted gybe swaps sail side")
	_test_tack_pose(game, 1.0)
	_test_tack_pose(game, -1.0)
	_test_carve_entry(game, 1.0)
	_test_carve_entry(game, -1.0)
	_test_gybe_pose(game, 1.0)
	_test_gybe_pose(game, -1.0)
	_test_loaded_rig(game, 1.0)
	_test_loaded_rig(game, -1.0)
	_test_board_contacts(game)
	_test_spilling_crests(game)
	_test_whitecaps(game)
	_test_shorebreak(game)
	_test_reef(game)
	_test_surface_roughness(game)
	await _test_camera_zoom(game)
	_test_surf_camera(game)
	print("SMOKE RESULT: ", failures, " failures")
	DirAccess.remove_absolute(game.controls.preference_path)
	DirAccess.remove_absolute(game.swell_settings.preference_path)
	DirAccess.remove_absolute(game.wind_settings.preference_path)
	game.queue_free()
	await process_frame
	quit(failures)


func _test_camera_distance(game: Node) -> void:
	game.surf_camera.reset()
	var previous_speed: float = game.sailing.speed
	var forward: Vector2 = game.sailing.forward()
	var right: Vector2 = game.sailing.right()
	game.sailing.speed = 0.0
	game._update_camera(0.0, true)
	var close: Vector3 = game.camera.position - game.rider.position
	var close_distance := close.length()
	game.sailing.speed = 7.0
	game._update_camera(0.0, true)
	var medium_distance: float = game.camera.position.distance_to(game.rider.position)
	game.sailing.speed = 14.0
	game._update_camera(0.0, true)
	var fast: Vector3 = game.camera.position - game.rider.position
	var fast_distance := fast.length()
	check(close_distance < fast_distance * 0.70 and close_distance < medium_distance and medium_distance < fast_distance, "chase camera is closer when slow and pulls back with speed")
	var horizontal := Vector2(fast.x, fast.z)
	check(is_equal_approx(horizontal.dot(forward), -11.2) and is_equal_approx(horizontal.dot(right), 2.65) and is_equal_approx(fast.y, 5.90), "fast chase camera retains the established framing")
	game.sailing.speed = 0.0
	game._update_camera(1.0 / 60.0)
	var blended_distance: float = game.camera.position.distance_to(game.rider.position)
	check(blended_distance < fast_distance and blended_distance > close_distance, "chase camera eases smoothly between speed-dependent positions")
	game.sailing.speed = previous_speed
	game._update_camera(0.0, true)


func _test_camera_zoom(game: Node) -> void:
	game._reset()
	var initial: float = game.camera.position.distance_to(game.rider.position)
	key(KEY_Z, true)
	await frames(75)
	key(KEY_Z, false)
	await frames(30)
	check(is_equal_approx(game.camera_zoom, game.CAMERA_ZOOM_MIN) and game.camera.position.distance_to(game.rider.position) < initial * 0.8, "Z smoothly zooms in to the close camera limit")
	key(KEY_X, true)
	await frames(150)
	key(KEY_X, false)
	await frames(30)
	check(is_equal_approx(game.camera_zoom, game.CAMERA_ZOOM_MAX) and game.camera.position.distance_to(game.rider.position) > initial * 3.5, "X smoothly zooms out to the wide camera limit")
	game._reset()
	check(is_equal_approx(game.camera_zoom, game.CAMERA_ZOOM_MAX), "resetting the rider retains the chosen camera zoom")
	game.camera_zoom = 1.0
	game._update_camera(0.0, true)


func _test_surf_camera(game: Node) -> void:
	var settings := Settings.new()
	var tracking := SurfCamera.new()
	var state := Sailing.new()
	var travel := Vector2.UP * 5.0
	var gradient := Vector2.DOWN * 0.25
	var heading := Vector2(0.8, -0.6)
	state.heading = atan2(-heading.x, -heading.y)
	state.speed = 8.3
	check(tracking.riding_face(state, gradient, travel, settings.surf_camera_values), "surf camera detects riding the moving downhill wave face")
	check(not tracking.riding_face(state, -gradient, travel, settings.surf_camera_values), "surf camera ignores the back of the wave")
	state.heading = PI
	check(not tracking.riding_face(state, gradient, travel, settings.surf_camera_values), "surf camera ignores sailing against the wave")
	state.heading = atan2(-heading.x, -heading.y)
	tracking.update(state, gradient, travel, settings, 0.2)
	check(not tracking.active, "surf camera waits for sustained wave riding")
	tracking.update(state, gradient, travel, settings, 0.2)
	check(tracking.active and tracking.blend > 0.0 and tracking.blend < 1.0, "surf camera engages gradually")
	check(tracking.direction(90.0).dot(Vector2.UP) > 0.999 and tracking.direction(45.0).x < 0.0 and tracking.direction(135.0).x > 0.0, "surf camera is shoreward at 90 degrees and adjustable along the wave")
	tracking.update(state, -gradient, travel, settings, 0.5)
	check(tracking.active, "surf camera holds the angle through brief loss of the wave")
	tracking.update(state, -gradient, travel, settings, 0.6)
	check(not tracking.active, "surf camera releases after leaving the wave")
	game.controls.restore_surf_camera_defaults()
	game.surf_camera.flow = Vector2.UP
	game.surf_camera.blend = 1.0
	game._update_camera(0.0, true)
	var offset: Vector3 = game.camera.position - game.rider.position
	check(absf(offset.x) < 0.01 and absf(offset.z + 12.0) < 0.01 and is_equal_approx(game.camera.fov, 52.0), "game uses the configured shoreward position and surf field of view")
	var menu = game.control_menu
	menu.open()
	menu.tabs.current_tab = 9
	check(menu.tabs.get_tab_title(9) == "Camera" and menu.surf_camera_sliders.size() == Settings.SURF_CAMERA_OPTIONS.size(), "camera options expose all surf tuning parameters")
	menu.surf_camera_sliders["angle"].value = 65
	settings.preference_path = game.controls.preference_path
	settings.load_preferences()
	check(is_equal_approx(settings.surf_camera_values.angle, 65.0), "surf camera settings persist")
	menu._restore()
	check(is_equal_approx(game.controls.surf_camera_values.angle, 90.0), "camera defaults restore independently")
	menu.close()
	game.surf_camera.reset()
	game._update_camera(0.0, true)


func _test_wind_swell_shape(game: Node) -> void:
	var conditions := SwellSettings.default_values()
	var speed := 20.0 / Sailing.KNOTS_PER_MPS
	var swell_direction := Water.SWELL_FLOW
	Water.rebuild(conditions, -swell_direction, speed)
	var following := Water.swell_wind_bias
	var following_extras := Water.swell_profile_extras
	var following_sharpness := Water.wave_shapes[0].z
	var early_break := Water.depth_break_factor(0.68)
	var rounded := Water.limit_swell(0.60, 1.0)
	var spectrum := Water.wave_vectors[0]
	Water.rebuild(conditions, swell_direction, speed)
	var opposing := Water.swell_wind_bias
	var opposing_extras := Water.swell_profile_extras
	var opposing_sharpness := Water.wave_shapes[0].z
	check(following > 0.0 and opposing < 0.0 and Water.wave_vectors[0] == spectrum, "wind direction adjusts the swell profile without redirecting or changing its phase speed")
	check(opposing_extras.x > following_extras.x and opposing_sharpness > following_sharpness and opposing_extras.y > 0.0 and following_extras.y < 0.0, "opposing winds sharpen and hold up crests while following winds pitch them forward")
	check(early_break > Water.depth_break_factor(0.68) and Water.limit_swell(0.60, 1.0) > rounded, "following winds spill earlier and opposing winds support steeper depth-limited crests")
	var derivative_correct := true
	for i in range(20):
		var phase := i * TAU / 20.0
		var slope := (Water.wave_profile(phase + 0.001, opposing_sharpness, opposing_extras) - Water.wave_profile(phase - 0.001, opposing_sharpness, opposing_extras)) / 0.002
		derivative_correct = derivative_correct and absf(slope - Water.wave_profile_slope(phase, opposing_sharpness, opposing_extras)) < 0.001
	check(derivative_correct, "wind-shaped harmonic slopes agree with the physical profile")
	Water.rebuild(conditions, Vector2.RIGHT, speed)
	check(absf(Water.swell_wind_bias) < 0.001, "side-shore wind has no along-swell bias")
	conditions.crest_sharpness = 0.0
	Water.rebuild(conditions, swell_direction, speed)
	check(Water.swell_profile_extras.is_zero_approx() and Water.wave_shapes[0].z == 0.0, "zero crest sharpness still produces sinusoidal swell")
	game._refresh_swell()
	check(game.landscape.ocean_material.get_shader_parameter("swell_profile_extras") == Water.swell_profile_extras and is_equal_approx(float(game.landscape.ocean_material.get_shader_parameter("swell_wind_bias")), Water.swell_wind_bias), "wind-shaped crest parameters are shared with the rendered ocean")


func _test_wave_surface(game: Node) -> void:
	check(ProjectSettings.get_setting("display/window/size/viewport_width") == 1920 and ProjectSettings.get_setting("display/window/size/viewport_height") == 1080, "default resolution is 1920 by 1080")
	check(is_equal_approx(float(ProjectSettings.get_setting("display/window/stretch/scale")), 1.5), "HUD is scaled for HD")
	check(Water.wave_vectors.size() == Water.WAVE_COUNT and Water.wave_shapes.size() == Water.WAVE_COUNT, "ten directional swell and chop components are initialized")
	var dispersion_correct := true
	var directions_correct := true
	for i in range(Water.WAVE_COUNT):
		var wave := Water.wave_vectors[i]
		dispersion_correct = dispersion_correct and absf(wave.w * wave.w - Sailing.GRAVITY * wave.z) < 0.0001
		var flow := Water.SWELL_FLOW if i < Water.SWELL_COUNT else Water.wind_flow
		directions_correct = directions_correct and Vector2(wave.x, wave.y).dot(flow) > 0.998
	check(dispersion_correct, "wave speed follows deep-water gravity-wave dispersion")
	check(directions_correct, "swell enters from the open sea and chop travels with the wind")
	var open_water := Vector2(0.0, 180.0)
	var phase := Water.component_phase(open_water, 0.0, 0)
	var local_velocity := Water.local_swell_velocity(open_water)
	var travelling_phase := Water.component_phase(open_water + local_velocity * 0.1, 0.1, 0)
	check(absf(phase - travelling_phase) < 0.005, "offshore swell component travels at its local finite-depth phase velocity")
	var highest := -INF
	var lowest := INF
	for sample in range(400):
		var height := Water.height(Water.wind_flow * float(sample) * 0.5, 0.0)
		highest = maxf(highest, height)
		lowest = minf(lowest, height)
	check(highest - lowest > 1.6, "interacting waves produce larger variable crests and troughs")
	print("OCEAN TUNING: sampled elevation range ", lowest, " to ", highest, " m")
	var face := Vector2(3.8, 7.2)
	var ahead := Water.swell_height(face + Water.wind_flow * 0.01, 0.0)
	var behind := Water.swell_height(face - Water.wind_flow * 0.01, 0.0)
	var swell := Water.swell_sample(face, 0.0)
	check(absf(swell.gradient.dot(Water.wind_flow) - (ahead - behind) / 0.02) < 0.001, "surfing gradient matches the combined swell profile")
	var material: ShaderMaterial = game.landscape.ocean_material
	check(material.get_shader_parameter("wind_flow") == Water.wind_flow and material.get_shader_parameter("wave_vectors") == Water.wave_vectors and material.get_shader_parameter("wave_shapes") == Water.wave_shapes, "ocean shader and physics share the same wave spectrum")
	check(is_equal_approx(float(material.get_shader_parameter("wave_time")), game.time), "shader and game use the same wave clock")
	var expected_board_height := Water.height(game.sailing.position, game.time) + lerpf(Windsurfer.DISPLACEMENT_RIDE_HEIGHT, Windsurfer.PLANING_RIDE_HEIGHT, game.rider.planing_blend)
	check(is_equal_approx(game.rider.position.y, expected_board_height), "board tracks the swell height")
	var buoy: Node3D = game.landscape.buoy_nodes[0]
	check(is_equal_approx(buoy.position.y, Water.height(Vector2(buoy.position.x, buoy.position.z), game.time) + 0.08), "buoys follow the same wave surface")
	if game.wake.trail.get_surface_count() > 0:
		var arrays: Array = game.wake.trail.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var follows_water := not vertices.is_empty()
		if follows_water:
			for vertex in vertices:
				if absf(vertex.y - Water.height(Vector2(vertex.x, vertex.z), game.time) - 0.07) > 0.001:
					follows_water = false
					break
		check(follows_water, "wake foam sits above the moving wave surface")
	else:
		check(false, "wake foam mesh exists during planing")


func _test_static_island_batches(game: Node) -> void:
	var landscape = game.landscape
	var terrain_materials := [landscape.tree_trunk, landscape.leaf_light, landscape.leaf_dark, landscape.sand, landscape.grass_edge, landscape.grass, landscape.rock]
	var batches := 0
	var triangles := 0
	var rock_normals_correct := false
	for child in landscape.get_children():
		if not child is MeshInstance3D or not child.material_override in terrain_materials:
			continue
		batches += 1
		var arrays: Array = child.mesh.surface_get_arrays(0)
		triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
		if child.material_override == landscape.rock:
			var sphere := SphereMesh.new()
			sphere.radial_segments = 10
			sphere.rings = 5
			var original: PackedVector3Array = sphere.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
			var transformed: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var normal_basis := Basis.from_scale(Vector3(1.9, 1.25, 1.3)).inverse().transposed()
			var valid := true
			for i in range(original.size()):
				valid = valid and transformed[i].distance_to((normal_basis * original[i]).normalized()) < 0.001
			rock_normals_correct = rock_normals_correct or valid
	check(batches == Bathymetry.ISLANDS.size() * 7 and triangles > 17000, "each island uses seven material batches with all terrain and foliage geometry")
	var offshore_valid := true
	for island in Bathymetry.OFFSHORE_ISLANDS:
		var center: Vector2 = island[0]
		var radius: Vector2 = island[1]
		var beach := center + Vector2(radius.x + 12.0, 0)
		offshore_valid = offshore_valid and landscape.hits_land(center) and not landscape.hits_land(beach)
		offshore_valid = offshore_valid and Water.depth(beach) > 0.0 and Water.depth(beach) < 4.0
		offshore_valid = offshore_valid and float(landscape.shore_sample(beach).distance) < 25.0
	check(offshore_valid, "offshore islands have traversable shallow approaches and solid beaches")
	check(rock_normals_correct, "batching preserves the normals of nonuniformly scaled rocks")
	var phase_matches := true
	for point in [Vector2(0, 30), Vector2(15, -8), Vector2(90, -50), Vector2(0, -85)]:
		phase_matches = phase_matches and absf(Water.seabed.phase_delay(point) - Water.seabed.sample(point).x) < 0.0001
	check(phase_matches, "optimized phase-only sampling matches the shared depth field")


func _test_apparent_wind() -> void:
	var state := _offshore_state()
	check(is_equal_approx(state.apparent_wind_speed, Sailing.WIND_SPEED) and is_equal_approx(state.apparent_wind_angle, 90.0), "stationary apparent wind matches true wind")
	state.speed = 25.0 / Sailing.KNOTS_PER_MPS
	state._update_apparent_wind()
	var true_knots := Sailing.WIND_SPEED * Sailing.KNOTS_PER_MPS
	var expected_knots := sqrt(25.0 * 25.0 + true_knots * true_knots)
	var expected_angle := rad_to_deg(atan2(true_knots, 25.0))
	check(is_equal_approx(state.apparent_wind_speed * Sailing.KNOTS_PER_MPS, expected_knots), "25-knot beam reach gives vector-correct apparent wind strength")
	check(is_equal_approx(state.apparent_wind_angle, expected_angle), "25-knot beam reach moves the apparent wind forward")
	check(state.ideal_trim >= 0.99, "fast beam reach at 35 degrees apparent wind calls for full sheet-in")
	# The reported screenshot was a 108-degree true-wind reach at 35 degrees apparent.
	state.heading = -deg_to_rad(108.0)
	state.speed = Sailing.WIND_SPEED * (sin(deg_to_rad(108.0)) / tan(deg_to_rad(35.0)) - cos(deg_to_rad(108.0)))
	state.planing = true
	state.trim = 1.0
	state._update_apparent_wind()
	check(absf(state.apparent_wind_angle - 35.0) < 0.02 and state.ideal_trim >= 0.99, "108-degree true reach accepts full trim at 35-degree apparent wind")
	state.step(1.0 / 60.0, 0.0, 1.0)
	check(state.sail_power >= 0.98, "fully sheeted sail retains its power at the reported reach")
	state.reset()
	for i in range(1200):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	var tuned_speed := state.speed
	check(tuned_speed * Sailing.KNOTS_PER_MPS > 25.0, "well-trimmed beam reach exceeds 25 knots")
	var untrimmed := _offshore_state()
	for i in range(1200):
		untrimmed.step(1.0 / 60.0, 0.0, 0.56)
	check(tuned_speed > untrimmed.speed + 2.0, "holding initial trim loses speed against adapting to apparent wind")
	print("APPARENT WIND TUNING: beam reach with adaptive trim ", tuned_speed * Sailing.KNOTS_PER_MPS, " kn; starting trim held ", untrimmed.speed * Sailing.KNOTS_PER_MPS, " kn")
	state.reset()
	state.heading = PI
	state.speed = Sailing.WIND_SPEED
	state._update_apparent_wind()
	check(state.apparent_wind_speed < 0.001, "dead downwind at true wind speed has zero apparent wind")
	state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	check(state.speed < Sailing.WIND_SPEED, "direct downwind cannot sustain true wind speed")
	state.reset()
	state.heading = -deg_to_rad(110.0)
	for i in range(1500):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	check(state.speed > tuned_speed, "efficient broad reach rewards speed sailing")
	print("APPARENT WIND TUNING: broad reach with adaptive trim ", state.speed * Sailing.KNOTS_PER_MPS, " kn")


func _test_wind_speed_scaling() -> void:
	var previous_peak := 0.0
	var previous_ratio := INF
	var speed_increases := true
	var ratio_decreases := true
	var peaks := {}
	for wind_knots in [17.0, 20.0, 25.0, 30.0, 40.0, 50.0]:
		var peak := 0.0
		for course in [90.0, 110.0, 120.0, 130.0, 140.0]:
			# Establish planing before bearing away, with no wave assistance.
			var state := _offshore_state()
			state.set_wind_speed(wind_knots / Sailing.KNOTS_PER_MPS)
			state.heading = -deg_to_rad(course)
			state.speed = 8.0
			state.planing = true
			state._update_apparent_wind()
			state.trim = state.ideal_trim
			for frame in range(3600):
				state.step(1.0 / 60.0, 0.0, state.ideal_trim)
			peak = maxf(peak, state.speed * Sailing.KNOTS_PER_MPS)
		var ratio: float = peak / wind_knots
		speed_increases = speed_increases and peak > previous_peak
		ratio_decreases = ratio_decreases and ratio < previous_ratio
		peaks[wind_knots] = peak
		previous_peak = peak
		previous_ratio = ratio
		print("WIND SPEED TUNING: ", wind_knots, " kn wind, ", snappedf(peak, 0.1), " kn board, ratio ", snappedf(ratio, 0.01))
	check(peaks[17.0] > 25.0 and peaks[17.0] < 28.0, "17-knot conditions retain established freeride speed")
	check(speed_increases and ratio_decreases, "stronger winds increase speed with diminishing returns")
	check(peaks[25.0] > 30.0 and peaks[25.0] < 36.0 and peaks[50.0] > 35.0 and peaks[50.0] < 43.0, "strong wind freeride speeds stay in a plausible range")


func _test_planing_transition() -> void:
	var state := _offshore_state()
	var default_speed := state.planing_speed()
	check(default_speed * Sailing.KNOTS_PER_MPS > 9.0 and default_speed * Sailing.KNOTS_PER_MPS < 9.5, "88 cm board lift-off is around 9.2 knots")
	check(Sailing.planing_speed_for_width(0.65) > default_speed and Sailing.planing_speed_for_width(1.0) < default_speed, "wider board lowers lift-off speed")
	check(Sailing.planing_speed_for_width(0.88, 105.0) > default_speed, "heavier rider and rig require more lift-off speed")
	var pre_pop_acceleration := 0.0
	var popped := false
	for i in range(600):
		var before := state.speed
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
		if state.planing:
			pre_pop_acceleration = (state.speed - before) * 60.0
			popped = state.planing_pop_time > 0.0
			break
	var before := state.speed
	state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	var after_pop_acceleration := (state.speed - before) * 60.0
	check(popped and after_pop_acceleration > pre_pop_acceleration + 1.0, "lifting onto the plane immediately releases the displacement hump")
	print("PLANING TUNING: entry ", default_speed * Sailing.KNOTS_PER_MPS, " kn; acceleration ", pre_pop_acceleration, " to ", after_pop_acceleration, " m/s²")
	state.speed = default_speed * 0.90
	state.step(1.0 / 60.0, 0.0, 0.0)
	check(state.planing, "board stays on the plane below entry speed")
	state.speed = default_speed * 0.74
	state.step(1.0 / 60.0, 0.0, 0.0)
	check(not state.planing and state.planing_pop_time == 0.0, "board returns to displacement when lift is lost")


func _test_oversheeting() -> void:
	var state := _offshore_state()
	for i in range(1200):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	var original_speed := state.speed
	var never_fell := true
	for i in range(360):
		state.step(1.0 / 60.0, 0.0, 1.0)
		if state.wipeout_time > 0.0:
			never_fell = false
	check(never_fell, "100 percent trim alone never causes a wipeout")
	check(state.speed >= original_speed * 0.98 and state.sail_power >= 0.98, "full sheet-in maintains speed and power on a fast beam reach")
	# On a much broader apparent-wind angle, full sheet-in really is oversheeting.
	state.reset()
	state.heading = -deg_to_rad(150.0)
	for i in range(1200):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	original_speed = state.speed
	for i in range(360):
		state.step(1.0 / 60.0, 0.0, 1.0)
	check(state.speed < original_speed * 0.70 and state.sail_power < 0.30, "oversheeting stalls and depowers the sail")
	print("OVERSHEET TUNING: ", original_speed * Sailing.KNOTS_PER_MPS, " kn reduces to ", state.speed * Sailing.KNOTS_PER_MPS, " kn whilst oversheeted")
	var stalled_speed := state.speed
	for i in range(300):
		state.step(1.0 / 60.0, 0.0, state.ideal_trim)
	check(state.speed > stalled_speed + 1.0 and state.sail_power > 0.85, "easing an oversheeted sail restores power and speed")


func _find_swell_face(time: float, direction: Vector2, downhill: bool) -> Vector2:
	var best := Vector2.ZERO
	var best_slope := -INF
	for x in range(-40, 41, 3):
		for z in range(-40, 41, 3):
			var at := Vector2(x, z)
			var sample := Water.swell_sample(at, time)
			var score: float = sample.gradient.dot(direction) * (-1.0 if downhill else 1.0)
			if score > best_slope:
				best_slope = score
				best = at
	return best


func _test_surfing() -> void:
	var state := _offshore_state()
	state.heading = 0.0
	state.speed = 4.5
	state.position = _find_swell_face(0.0, Water.SWELL_FLOW, true)
	var downhill := Water.swell_sample(state.position, 0.0)
	state.step(1.0 / 60.0, 0.0, 1.0, downhill.gradient, downhill.velocity)
	check(state.wave_acceleration > 1.0 and state.surfing, "descending a face near the swell speed produces surf support")
	var uphill := Water.swell_sample(_find_swell_face(0.0, Water.SWELL_FLOW, false), 0.0)
	state.speed = uphill.velocity.length() + 5.0
	state.step(1.0 / 60.0, 0.0, 1.0, uphill.gradient, uphill.velocity)
	check(state.wave_acceleration < 0.0 and not state.surfing, "climbing the swell slows the board")
	# Equal initial speeds and trim on a close reach; only one board catches the swell.
	var wave := _offshore_state()
	var flat := _offshore_state()
	for board in [wave, flat]:
		board.heading = -deg_to_rad(45.0)
		board.speed = 4.2
		board.position = _find_swell_face(0.0, board.forward(), true)
		board._update_apparent_wind()
		board.trim = board.ideal_trim
	var wave_plane_time := -1.0
	var flat_plane_time := -1.0
	var caught := false
	for i in range(480):
		var time := float(i) / 60.0
		var sample := Water.swell_sample(wave.position, time)
		wave.step(1.0 / 60.0, 0.0, wave.ideal_trim, sample.gradient, sample.velocity)
		flat.step(1.0 / 60.0, 0.0, flat.ideal_trim)
		caught = caught or wave.surfing
		if wave.planing and wave_plane_time < 0.0:
			wave_plane_time = time
		if flat.planing and flat_plane_time < 0.0:
			flat_plane_time = time
	check(caught and wave_plane_time >= 0.0 and (flat_plane_time < 0.0 or wave_plane_time < flat_plane_time), "catching a swell gets onto the plane earlier")
	print("SURF TUNING: wave-assisted plane at ", wave_plane_time, " s; flat water at ", flat_plane_time, " s (-1 = not planing at 8 s)")
	# A moving wave set can be approached at several phases. Each attempt
	# uses identical boards and the same six-second acceleration criteria.
	var depowered_catch := false
	for start_time in [0.0, 0.8, 1.6, 2.4, 3.2, 4.0]:
		for board in [wave, flat]:
			board.reset()
			board.heading = 0.0
			board.speed = 4.5
			board.trim = 1.0
			board.position = _find_swell_face(start_time, Water.SWELL_FLOW, true)
		var highest_wave_speed := 4.5
		for i in range(360):
			var time := float(start_time) + float(i) / 60.0
			var sample := Water.swell_sample(wave.position, time)
			wave.step(1.0 / 60.0, 0.0, 1.0, sample.gradient, sample.velocity)
			flat.step(1.0 / 60.0, 0.0, 1.0)
			highest_wave_speed = maxf(highest_wave_speed, wave.speed)
		if highest_wave_speed > 4.7 and wave.speed > flat.speed + 1.5:
			depowered_catch = true
			break
	check(depowered_catch, "depowered sail can catch and accelerate on the moving swell")


func _test_wave_overtaking(game: Node) -> void:
	var state := Sailing.new()
	state.heading = 0.0
	var gradient := Vector2.UP * 0.35
	var velocity := Vector2.UP * 5.0
	state.speed = 5.0
	state.surf_effect_multiplier = 3.0
	state._update_surfing(gradient, velocity)
	check(is_zero_approx(state.wave_acceleration), "matching the swell speed on its back does not cause uphill braking")
	state.speed = 10.0
	state._update_surfing(gradient, velocity)
	var moving_climb := state.wave_acceleration
	state.surf_effect_multiplier = 1.0
	state._update_surfing(gradient, velocity)
	check(moving_climb < 0.0 and is_equal_approx(state.wave_acceleration, moving_climb), "surf assistance does not amplify uphill braking")
	state._update_surfing(gradient, Vector2.ZERO)
	check(is_equal_approx(moving_climb, state.wave_acceleration * 0.5), "climbing at half the board speed costs half the stationary-slope braking")
	# Reproduce a long, steep swell approached from behind on a broad reach.
	var conditions := SwellSettings.default_values()
	conditions.merge({"swell_height": 2.4, "swell_length": 200.0, "swell_direction": 0.0, "swell_spread": 1.0, "tide": -0.6, "swell_sets": 1.45, "crest_sharpness": 1.2, "surf_effect": 3.0}, true)
	var wind := WindSettings.direction_for_bearing(135.0)
	Water.rebuild(conditions, wind)
	state.position = Vector2(-45.0, 45.0)
	state.set_wind_from(wind)
	state.speed = 10.0
	state.planing = true
	state.surf_effect_multiplier = 3.0
	state._update_apparent_wind()
	state.trim = state.ideal_trim
	var initial_height := Water.swell_height(state.position, 0.0)
	var stayed_planing := true
	var crossed := false
	for i in range(600):
		var time := float(i) / 60.0
		var sample := Water.swell_sample(state.position, time)
		state.step(1.0 / 60.0, 0.0, state.ideal_trim, sample.gradient, sample.velocity)
		stayed_planing = stayed_planing and state.planing
		if sample.gradient.dot(state.forward()) < -0.02 and Water.swell_height(state.position, time) > initial_height + 0.1 and state.speed > sample.velocity.dot(state.forward()):
			crossed = true
			break
	check(crossed and stayed_planing, "board overtakes a steep travelling swell at 19 knots and stays on the plane")
	Water.rebuild(game.swell_settings.values, game.sailing.wind_from)


func _test_played_surf(game: Node) -> void:
	game._reset()
	game.sailing.heading = -deg_to_rad(45.0)
	game.sailing.position = _find_swell_face(game.time, game.sailing.forward(), true)
	game.sailing.speed = 4.2
	game.sailing._update_apparent_wind()
	game.sailing.trim = game.sailing.ideal_trim
	var caught := false
	var reached_plane := false
	for i in range(150):
		game.keyboard_trim = game.sailing.ideal_trim
		await physics_frame
		caught = caught or game.sailing.surfing
		reached_plane = reached_plane or game.sailing.planing
	check(caught and reached_plane, "normal bay gameplay catches the rendered swell and planes")


func _test_collision_reasons(game: Node) -> void:
	game._reset()
	game.sailing.position = Vector2(-166.0, -24.0)
	await frames(2)
	check(game.sailing.wipeout_reason == "Hit the shoreline", "shoreline wipeout identifies the shoreline")
	game._reset()
	var ocean_tiles: Node3D = game.landscape.ocean_tiles
	var original_tiles := ocean_tiles.get_children()
	var buoy_at: Vector3 = game.landscape.buoy_nodes[0].position
	game.sailing.position = Vector2(0.0, 231.0)
	game.sailing.heading = PI
	game.sailing.speed = 12.0
	game.sailing.planing = true
	await frames(2)
	check(game.sailing.wipeout_time == 0.0 and game.sailing.position.y > 231.0, "a planing board sails through the former bay boundary")
	game.sailing.position = Vector2(3500.0, 8000.0)
	await frames(2)
	var offset: Vector2 = game.sailing.position - Vector2(ocean_tiles.position.x, ocean_tiles.position.z)
	check(game.sailing.wipeout_time == 0.0 and absf(offset.x) <= game.landscape.OCEAN_RECENTER_STEP * 0.5 and absf(offset.y) <= game.landscape.OCEAN_RECENTER_STEP * 0.5, "detailed ocean follows the board kilometres offshore")
	check(ocean_tiles.get_child_count() == 9 and ocean_tiles.get_children() == original_tiles, "offshore sailing reuses the same nine ocean tiles")
	check(Vector2(game.landscape.buoy_nodes[0].position.x, game.landscape.buoy_nodes[0].position.z) == Vector2(buoy_at.x, buoy_at.z) and game.landscape.hits_land(Vector2(-166.0, -24.0)), "moving ocean tiles leaves the island and buoy positions fixed")
	check(is_equal_approx(Water.depth(game.sailing.position), Bathymetry.OCEAN_DEPTH) and is_finite(Water.height(game.sailing.position, game.time)), "offshore sailing continues on the travelling swell beyond the seabed grid")
	game.sailing.position = Vector2(0.0, game.SAILING_RADIUS + 1.0)
	await frames(2)
	check(game.sailing.wipeout_reason == "Left the sailing area", "boundary wipeout identifies the sailing area limit")
	game._reset()
	check(ocean_tiles.position.is_zero_approx(), "restarting the session immediately recentres the ocean on the bay")


func _test_control_preferences(game: Node) -> void:
	var preferences := Settings.new()
	check(preferences.assign_key("sheet_in", KEY_F), "sheet-in binding can be reassigned")
	preferences.steer_axis = JOY_AXIS_RIGHT_X
	preferences.trim_axis = JOY_AXIS_TRIGGER_LEFT
	preferences.apply()
	var path := OS.get_temp_dir().path_join("windrush-controls-smoke-%d.cfg" % OS.get_process_id())
	check(preferences.save_preferences(path) == OK, "control preferences save")
	var restored := Settings.new()
	restored.load_preferences(path)
	check(restored.keys["sheet_in"] == KEY_F and restored.steer_axis == JOY_AXIS_RIGHT_X and restored.trim_axis == JOY_AXIS_TRIGGER_LEFT, "custom bindings and axes reload")
	DirAccess.remove_absolute(path)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	check(InputMap.action_has_event("sheet_in", event), "custom keyboard mapping is applied")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = -1.0
	check(InputMap.action_has_event("steer_left", stick), "custom steering stick is applied")
	check(not restored.assign_key("sheet_in", KEY_ESCAPE), "pause key remains accessible")
	var legacy := ConfigFile.new()
	legacy.set_value("keyboard", "steer_left", KEY_A)
	legacy.set_value("keyboard", "steer_right", KEY_D)
	legacy.set_value("keyboard", "sheet_in", KEY_F)
	legacy.save(path)
	var migrated := Settings.new()
	migrated.load_preferences(path)
	check(migrated.keys["steer_left"] == KEY_LEFT and migrated.keys["steer_right"] == KEY_RIGHT and migrated.keys["auto_trim"] == KEY_A and migrated.keys["sheet_in"] == KEY_F, "legacy bindings migrate to arrow steering and A auto trim")
	check(migrated.keys["zoom_in"] == KEY_Z and migrated.keys["zoom_out"] == KEY_X, "older preferences receive the default camera zoom keys")
	legacy.set_value("keyboard", "auto_trim", KEY_A)
	legacy.set_value("keyboard", "steer_left", KEY_Z)
	legacy.set_value("keyboard", "steer_right", KEY_RIGHT)
	legacy.save(path)
	var existing := Settings.new()
	existing.load_preferences(path)
	check(existing.keys["steer_left"] == KEY_Z and existing.keys["zoom_in"] != KEY_Z and existing.keys["zoom_out"] == KEY_X, "camera bindings preserve previously customized sailing keys")
	DirAccess.remove_absolute(path)
	game.controls.restore_defaults()


func _test_swell_options(game: Node) -> void:
	game._set_paused(true)
	var menu = game.control_menu
	check(menu.tabs.get_tab_count() == 12 and menu.tabs.get_tab_title(11) == "Graphics" and menu.tabs.get_tab_title(1) == "Swell" and menu.swell_sliders.size() == SwellSettings.OPTIONS.size(), "options exposes a dedicated swell page")
	menu.tabs.current_tab = 1
	menu.swell_sliders["swell_height"].value = 1.38
	menu.swell_sliders["swell_length"].value = 150.0
	check(is_equal_approx(Water.wave_vectors[0].z, TAU / 150.0), "long ocean swell extends beyond the previous wavelength range")
	menu.swell_sliders["swell_length"].value = 30.0
	check(menu.swell_sliders["swell_direction"].min_value == 0.0 and menu.swell_sliders["swell_direction"].max_value == 359.0, "swell direction covers the full compass")
	menu._change_swell_preset(0)
	check(Vector2(Water.wave_vectors[0].x, Water.wave_vectors[0].y).dot(Vector2.DOWN) > 0.9999, "north swell travels south")
	menu._change_swell_preset(2)
	check(Vector2(Water.wave_vectors[0].x, Water.wave_vectors[0].y).dot(Vector2.LEFT) > 0.9999, "east swell travels west")
	menu.swell_sliders["swell_direction"].value = 195.0
	check(menu.swell_direction_picker.selected == 8 and absf(game.swell_settings.direction_bearing(0) - 195.0) < 0.001, "fine swell bearing selects custom direction")
	menu.swell_sliders["chop_height"].value = 0.0
	menu.swell_sliders["surf_effect"].value = 0.8
	menu.swell_sliders["breaking_crests"].value = 0.55
	menu.swell_sliders["whitecap_density"].value = 1.65
	menu.swell_sliders["shore_breakers"].value = 0.7
	menu.swell_sliders["surface_roughness"].value = 1.35
	var primary := Water.wave_vectors[0]
	var direction := Vector2(primary.x, primary.y)
	check(is_equal_approx(Water.wave_shapes[0].x, 0.69) and is_equal_approx(primary.z, TAU / 30.0), "swell height and wavelength controls regenerate the physical waves")
	check(is_equal_approx(primary.w * primary.w, Sailing.GRAVITY * primary.z) and absf(rad_to_deg(Water.SWELL_FLOW.angle_to(direction)) - 15.0) < 0.001, "swell direction and physical wave velocity follow the controls")
	check(Water.wave_shapes[Water.SWELL_COUNT].x == 0.0 and is_equal_approx(game.sailing.surf_effect_multiplier, 0.8), "chop and surfing assistance are adjustable")
	check(game.landscape.ocean_material.get_shader_parameter("wave_vectors") == Water.wave_vectors and game.landscape.ocean_material.get_shader_parameter("wave_shapes") == Water.wave_shapes, "changing swell options updates the visible ocean")
	var restored := SwellSettings.new()
	restored.load_preferences(game.swell_settings.preference_path)
	check(is_equal_approx(restored.direction_bearing(0), 195.0), "saved swell direction is retained with legacy map-relative offsets")
	check(is_equal_approx(restored.values.swell_height, 1.38) and is_equal_approx(restored.values.surf_effect, 0.8) and is_equal_approx(restored.values.breaking_crests, 0.55) and is_equal_approx(restored.values.whitecap_density, 1.65) and is_equal_approx(restored.values.shore_breakers, 0.7) and is_equal_approx(restored.values.surface_roughness, 1.35), "swell, whitecap, shorebreak and roughness preferences persist and reload")
	menu.swell_sliders["swell_height"].value = 0.0
	check(is_equal_approx(Water.height(Vector2(17, 24), game.time), Water.SEA_LEVEL) and Water.swell_sample(Vector2.ZERO, game.time).gradient.is_zero_approx(), "zero swell and chop produce flat water")
	menu._restore()
	check(game.swell_settings.values == SwellSettings.default_values() and is_equal_approx(Water.wave_shapes[0].x, 0.46) and is_equal_approx(game.sailing.surf_effect_multiplier, 2.0), "restore defaults resets swell settings, physics and rendering")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_gybe_options(game: Node) -> void:
	game._set_paused(true)
	var menu = game.control_menu
	check(menu.tabs.get_tab_title(2) == "Gybe" and menu.gybe_sliders.size() == Settings.GYBE_OPTIONS.size(), "options exposes dedicated gybe tuning")
	menu.tabs.current_tab = 2
	menu.gybe_sliders["entry_angle"].value = 125.0
	menu.gybe_sliders["turn_rate"].value = 0.60
	var state := _offshore_state()
	state.planing = true
	state.speed = 12.0
	state.heading = -deg_to_rad(130.0)
	state.point_of_sail = 130.0
	state.turn_rate = -0.7
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[1].position.x > 0.22, "custom gybe angle enables earlier rear-foot entry")
	menu.gybe_sliders["turn_rate"].value = 0.85
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[1].position.x < -0.15, "custom turn threshold prevents a gentler carve")
	var restored := Settings.new()
	restored.load_preferences(game.controls.preference_path)
	check(is_equal_approx(restored.gybe_values.entry_angle, 125.0) and is_equal_approx(restored.gybe_values.turn_rate, 0.85), "gybe preferences persist and reload")
	var prior_keys: Dictionary = game.controls.keys.duplicate()
	var prior_swell: Dictionary = game.swell_settings.values.duplicate()
	menu._restore()
	check(game.controls.gybe_values == Settings.default_gybe_values() and game.controls.keys == prior_keys and game.swell_settings.values == prior_swell, "gybe reset restores only gybe tuning")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_audio_options(game: Node) -> void:
	game._set_paused(true)
	var menu = game.control_menu
	var ambient = game.ambient_audio
	check(menu.tabs.get_tab_title(3) == "Audio" and menu.audio_sliders.size() == Settings.AUDIO_OPTIONS.size(), "audio options expose sound styles and independent levels")
	check(ambient.paused and (ambient.playback == null or ambient.player.stream_paused), "continuous audio pauses with options")
	menu.tabs.current_tab = 3
	var state := _offshore_state()
	state.speed = 19.0
	state.apparent_wind_speed = 23.0
	state.planing = true
	ambient.update_state(state)
	ambient.gust = 0.0
	ambient.gust_target = 0.0
	ambient.gust_wait = 100.0
	ambient.spray = 0.0
	ambient.spray_target = 0.0
	ambient.spray_wait = 100.0
	ambient.advance_mix(2.0)
	var natural_wind: float = ambient.wind_gain
	var natural_soft: float = ambient.soft_weight
	check(ambient.soft_wind.size() > 22050 * 5 and ambient.blowing_wind.size() > 22050 * 35, "both imported wind recordings load as PCM loops")
	state.apparent_wind_speed = 9.0
	ambient.update_state(state)
	ambient.advance_mix(2.0)
	var low_wind: float = ambient.wind_gain
	var low_whistle: float = ambient.soft_weight
	state.apparent_wind_speed = 31.0
	ambient.update_state(state)
	ambient.advance_mix(2.0)
	check(ambient.wind_gain > natural_wind and natural_wind > low_wind, "wind volume rises with apparent wind at constant board speed")
	check(ambient.soft_weight > natural_soft and natural_soft > low_whistle, "the whistle layer becomes more prominent at higher apparent wind")
	state.apparent_wind_speed = 23.0
	ambient.update_state(state)
	ambient.advance_mix(2.0)
	ambient.soft_position = ambient.soft_wind.size() - 0.5
	ambient.blowing_position = ambient.blowing_wind.size() - 0.5
	ambient.generate_frames(8)
	check(ambient.soft_position < 10.0 and ambient.blowing_position < 10.0, "both recording loops wrap independently")
	ambient.random.seed = 2478
	var first: PackedVector2Array = ambient.generate_frames(22050)
	var next: PackedVector2Array = ambient.generate_frames(22050)
	var peak := 0.0
	for frame in first:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	check(first.size() == 22050 and first != next and peak > 0.01 and peak < 0.9, "mixed recordings and water ambience vary and leave headroom")
	menu.audio_style_picker.select(1)
	menu.audio_style_picker.item_selected.emit(1)
	ambient.advance_mix(2.0)
	check(game.controls.audio_style == "onboard" and ambient.wind_gain > natural_wind and ambient.soft_weight < natural_soft, "onboard mix emphasizes wind buffeting")
	menu.audio_style_picker.select(2)
	menu.audio_style_picker.item_selected.emit(2)
	ambient.advance_mix(2.0)
	check(ambient.wind_gain < natural_wind and ambient.fizz > 0.4, "board and spray mix reduces wind and brightens water")
	menu.audio_sliders["wind_volume"].value = 0.0
	menu.audio_sliders["water_volume"].value = 0.0
	menu.audio_sliders["impact_volume"].value = 0.55
	ambient.advance_mix(4.0)
	check(ambient.wind_gain < 0.001 and ambient.water_gain < 0.001, "wind and water levels can be independently muted")
	var restored := Settings.new()
	restored.load_preferences(game.controls.preference_path)
	check(restored.audio_style == "board_spray" and is_equal_approx(restored.audio_values.impact_volume, 0.55), "audio preferences persist and reload")
	var prior_gybe: Dictionary = game.controls.gybe_values.duplicate()
	menu._restore()
	check(game.controls.audio_style == Settings.DEFAULT_AUDIO_STYLE and game.controls.audio_values == Settings.default_audio_values() and game.controls.gybe_values == prior_gybe, "audio restore defaults leaves gybe tuning intact")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_rider_options(game: Node) -> void:
	game._set_paused(true)
	var menu = game.control_menu
	var rider = game.rider
	check(menu.tabs.get_tab_title(4) == "Rider" and menu.outfit_picker.item_count == 4, "rider options offer four outfits")
	menu.tabs.current_tab = 4
	var outfit_ids := Settings.RIDER_OUTFITS.keys()
	var all_harnesses := true
	for outfit in outfit_ids:
		var index := outfit_ids.find(outfit)
		menu.outfit_picker.select(index)
		menu.outfit_picker.item_selected.emit(index)
		all_harnesses = all_harnesses and rider.harness.visible and rider.harness_lines.size() == 4
		if outfit == "boardshorts":
			check(rider.torso_body.material_override == rider.skin and rider.leg_segments[1].material_override == rider.skin and rider.short_legs[0].visible and not rider.rashguard_graphics.visible, "boardshorts outfit has bare chest and legs with shorts")
		elif outfit == "rashguard_shorts":
			check(rider.torso_body.material_override == rider.rashguard and rider.leg_segments[1].material_override == rider.skin and rider.short_legs[0].visible, "rashguard and boardshorts outfit has bare legs")
		elif outfit == "wetsuit":
			check(rider.torso_body.material_override == rider.wetsuit and rider.arm_segments[0].material_override == rider.wetsuit and rider.leg_segments[1].material_override == rider.wetsuit and not rider.short_legs[0].visible, "full wetsuit covers arms and legs")
	check(all_harnesses, "every outfit keeps the waist harness and lines")
	menu.cap_toggle.button_pressed = false
	check(not rider.surf_cap.visible and rider.uncovered_hair.visible, "surf cap can be removed independently")
	var restored := Settings.new()
	restored.load_preferences(game.controls.preference_path)
	check(restored.rider_outfit == "wetsuit" and not restored.rider_cap, "rider appearance persists and reloads")
	var prior_audio: Dictionary = game.controls.audio_values.duplicate()
	menu._restore()
	check(game.controls.rider_outfit == Settings.DEFAULT_RIDER_OUTFIT and game.controls.rider_cap and rider.surf_cap.visible and game.controls.audio_values == prior_audio, "rider reset restores appearance independently")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_rig_options(game: Node) -> void:
	game._set_paused(true)
	var menu = game.control_menu
	var rider = game.rider
	check(menu.tabs.get_tab_title(5) == "Rig" and menu.rig_type_picker.item_count == 1 and menu.rig_type_picker.get_item_text(0) == "Freeride", "rig options offer the freeride sail")
	check(menu.rig_colour_picker.item_count == 4, "rig options offer four colour schemes")
	var battens := 0
	for child in rider.rig.get_children():
		if child.name.begins_with("Batten"):
			battens += 1
	check(battens == 6, "freeride rig has six battens")
	check(rider.skin.albedo_color == Color("c58a54"), "all exposed skin uses the suntanned colour")
	menu.tabs.current_tab = 5
	var board_colour: Color = rider.hull_material.albedo_color
	var all_colours := true
	var colour_ids := Settings.RIG_COLOURS.keys()
	for colour in colour_ids:
		var index := colour_ids.find(colour)
		menu.rig_colour_picker.select(index)
		menu.rig_colour_picker.item_selected.emit(index)
		var expected: Array = Windsurfer.RIG_PALETTES[colour]
		all_colours = all_colours and rider.rig_primary.albedo_color == expected[0]
		all_colours = all_colours and rider.rig_accent.albedo_color == expected[1]
		all_colours = all_colours and rider.cloth_materials[rider.rig_primary].get_shader_parameter("sail_color") == expected[0]
	check(all_colours and rider.hull_material.albedo_color == board_colour, "colour selection changes the sail cloth and preserves the board graphics")
	var restored := Settings.new()
	restored.load_preferences(game.controls.preference_path)
	check(restored.rig_type == "freeride" and restored.rig_colour == "red", "rig preference persists and reloads")
	var prior_outfit: String = game.controls.rider_outfit
	menu._restore()
	check(game.controls.rig_colour == Settings.DEFAULT_RIG_COLOUR and game.controls.rider_outfit == prior_outfit, "rig reset restores the default colour independently")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_auto_trim(game: Node) -> void:
	game._reset()
	key(KEY_A, true)
	await frames(2)
	key(KEY_A, false)
	check(game.controls.auto_trim_enabled, "A enables auto trim")
	await frames(220)
	check(absf(game.sailing.trim - game.sailing.ideal_trim) < 0.05 and game.sailing.speed > 3.0, "automatic trim follows the apparent wind and sails")
	var previous_trim: float = game.sailing.trim
	key(KEY_A, true)
	await frames(2)
	key(KEY_A, false)
	await frames(8)
	check(not game.controls.auto_trim_enabled and absf(game.sailing.trim - previous_trim) < 0.05, "A returns to manual trim without dropping sail tension")
	joy_button(JOY_BUTTON_A, true)
	await frames(2)
	joy_button(JOY_BUTTON_A, false)
	check(game.controls.auto_trim_enabled, "DualShock Cross enables auto trim")
	joy_button(JOY_BUTTON_A, true)
	await frames(2)
	joy_button(JOY_BUTTON_A, false)
	check(not game.controls.auto_trim_enabled, "DualShock Cross disables auto trim")
	game._reset()


func _test_played_gybe(game: Node) -> void:
	key(KEY_R, true)
	await frames(2)
	key(KEY_R, false)
	key(KEY_S, true)
	await frames(56)
	key(KEY_S, false)
	await frames(235)
	key(KEY_W, true)
	await frames(20)
	key(KEY_W, false)
	key(KEY_RIGHT, true)
	var started := false
	for i in range(245):
		await physics_frame
		if game.sailing.manoeuvre == "GYBE" and game.sailing.manoeuvre_time > 0.0:
			started = true
			break
	check(started and game.rider.running_progress > 0.9, "normal steering through downwind prepares and triggers the gybe")
	await frames(50)
	key(KEY_RIGHT, false)
	await frames(85)
	check(game.sailing.sail_side == -1.0 and game.sailing.manoeuvre_time == 0.0 and game.sailing.wipeout_time == 0.0, "played gybe finishes on the opposite side")


func _test_tack_pose(game: Node, from_side: float) -> void:
	var state := _offshore_state()
	var label := "port-to-starboard" if from_side > 0.0 else "starboard-to-port"
	state.sail_side = from_side
	game.rider.animate(state, 0.0, 1.0)
	var initial_yaw: float = game.rider.torso.rotation.y
	var initial_leading_foot := 0 if game.rider.feet[0].position.z < game.rider.feet[1].position.z else 1
	var rig_inverse: Transform3D = game.rider.rig.transform.affine_inverse()
	var initial_leading_hand := 0 if (rig_inverse * game.rider.hands[0].position).z < (rig_inverse * game.rider.hands[1].position).z else 1
	state.sail_side = -from_side
	state.manoeuvre = "TACK"
	var crossed_ahead := true
	var foot_planted := true
	var previous: Array[Vector3] = Stance.feet(from_side)
	var steps := 140
	for i in range(steps + 1):
		state.manoeuvre_time = Sailing.TACK_DURATION * (1.0 - float(i) / steps)
		game.rider.animate(state, 0.0, 1.0 / 60.0)
		var current: Array[Vector3] = [game.rider.feet[0].position, game.rider.feet[1].position]
		for limb in range(2):
			if current[limb].x * previous[limb].x < 0.0 and current[limb].z > -0.53:
				crossed_ahead = false
		foot_planted = foot_planted and (absf(current[0].y - Stance.DECK_Y) < 0.001 or absf(current[1].y - Stance.DECK_Y) < 0.001)
		previous = current
	var final_leading_foot := 0 if game.rider.feet[0].position.z < game.rider.feet[1].position.z else 1
	rig_inverse = game.rider.rig.transform.affine_inverse()
	var final_leading_hand := 0 if (rig_inverse * game.rider.hands[0].position).z < (rig_inverse * game.rider.hands[1].position).z else 1
	check(crossed_ahead, "%s feet step across ahead of the mast" % label)
	check(foot_planted, "%s tack keeps one foot planted" % label)
	check(initial_leading_foot != final_leading_foot and initial_leading_hand != final_leading_hand, "%s tack swaps leading hand and foot" % label)
	check(is_equal_approx(absf(angle_difference(initial_yaw, game.rider.torso.rotation.y)), PI), "%s tack turns rider to face opposite direction" % label)


func _test_carve_entry(game: Node, from_side: float) -> void:
	var state := _offshore_state()
	state.sail_side = from_side
	state.heading = -from_side * deg_to_rad(120.0)
	state.point_of_sail = 120.0
	state.speed = 12.0
	state.trim = 0.9
	state.planing = true
	game.rider.animate(state, 0.0, 1.0)
	var front := 0 if from_side > 0.0 else 1
	var rear := 1 - front
	var original_front: Vector3 = game.rider.feet[front].position
	state.turn_rate = -from_side * 1.0
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[rear].position.x * from_side < -0.15, "bearing away on a reach keeps rear foot in strap on side %s" % from_side)
	state.heading = -from_side * deg_to_rad(150.0)
	state.point_of_sail = 150.0
	state.turn_rate = -from_side * 0.25
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[rear].position.x * from_side < -0.15, "small deep-reach correction keeps rear foot in strap on side %s" % from_side)
	state.turn_rate = 0.0
	game.rider.animate(state, 0.0, 1.0)
	var straight_roll: float = game.rider.visual.rotation.z
	state.turn_rate = -from_side * 1.0
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[rear].position.x * from_side > 0.22, "planing carve rear foot reaches inside rail on side %s" % from_side)
	check(game.rider.feet[front].position.is_equal_approx(original_front), "planing carve keeps front foot planted on side %s" % from_side)
	check((game.rider.visual.rotation.z - straight_roll) * from_side < -0.45, "planing carve banks toward inside rail on side %s" % from_side)
	state.turn_rate = from_side
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[rear].position.x * from_side < -0.15, "heading up restores normal stance on side %s" % from_side)


func _test_gybe_pose(game: Node, from_side: float) -> void:
	var label := "port-to-starboard" if from_side > 0.0 else "starboard-to-port"
	var state := _offshore_state()
	state.sail_side = from_side
	state.trim = 0.30
	game.rider.animate(state, 0.0, 1.0)
	var initial_leading_foot := 0 if game.rider.feet[0].position.z < game.rider.feet[1].position.z else 1
	var inverse: Transform3D = game.rider.rig.transform.affine_inverse()
	var initial_leading_hand := 0 if (inverse * game.rider.hands[0].position).z < (inverse * game.rider.hands[1].position).z else 1
	state.point_of_sail = 175.0
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.feet[0].position.z > 0.45 and game.rider.feet[1].position.z > 0.45, "%s gybe prepares with both feet aft" % label)
	state.sail_side = -from_side
	state.manoeuvre = "GYBE"
	var all_feet_aft := true
	var body_aft := true
	var foot_planted := true
	var forward_crossing := false
	var rear_crossing := false
	var release_pose := false
	var previous_clew: Vector3 = game.rider.rig.transform * Vector3(0.0, 1.08, 2.08)
	var steps := 140
	for i in range(steps + 1):
		var progress := float(i) / steps
		state.manoeuvre_time = Sailing.GYBE_DURATION * (1.0 - progress)
		state.point_of_sail = lerpf(175.0, 115.0, progress)
		game.rider.animate(state, 0.0, 1.0 / 60.0)
		var current: Array[Vector3] = [game.rider.feet[0].position, game.rider.feet[1].position]
		all_feet_aft = all_feet_aft and current[0].z > -0.50 and current[1].z > -0.50
		body_aft = body_aft and game.rider.hip.position.z > -0.50 and game.rider.head.position.z > -0.50
		foot_planted = foot_planted and (absf(current[0].y - Stance.DECK_Y) < 0.001 or absf(current[1].y - Stance.DECK_Y) < 0.001)
		var clew: Vector3 = game.rider.rig.transform * Vector3(0.0, 1.08, 2.08)
		if clew.x * previous_clew.x < 0.0:
			if clew.z < -0.75:
				forward_crossing = true
			else:
				rear_crossing = true
		previous_clew = clew
		if progress > 0.48 and progress < 0.70:
			inverse = game.rider.rig.transform.affine_inverse()
			var mast_hand: Vector3 = inverse * game.rider.hands[initial_leading_hand].position
			var released_hand: Vector3 = game.rider.hands[1 - initial_leading_hand].position
			if absf(mast_hand.z) < 0.08 and released_hand.distance_to(game.rider.torso.position) < 0.56:
				release_pose = true
	var final_leading_foot := 0 if game.rider.feet[0].position.z < game.rider.feet[1].position.z else 1
	inverse = game.rider.rig.transform.affine_inverse()
	var final_leading_hand := 0 if (inverse * game.rider.hands[0].position).z < (inverse * game.rider.hands[1].position).z else 1
	check(all_feet_aft and body_aft, "%s gybe rider stays behind the mast" % label)
	check(foot_planted, "%s gybe changes feet one at a time" % label)
	check(forward_crossing and not rear_crossing, "%s gybe sweeps clew across the bow only" % label)
	check(release_pose, "%s gybe releases rear hand while front hand guides mast" % label)
	check(final_leading_foot != initial_leading_foot and final_leading_hand != initial_leading_hand, "%s gybe regrips with the opposite leading hand and foot" % label)


func _test_loaded_rig(game: Node, sailing_side: float) -> void:
	var state := _offshore_state()
	state.sail_side = sailing_side
	state.heading = -sailing_side * deg_to_rad(110.0)
	state.point_of_sail = 110.0
	state.apparent_wind_angle = 35.0
	state.apparent_wind_speed = 22.0
	state.planing = true
	state.speed = 14.0
	state.trim = 1.0
	state.ideal_trim = 1.0
	state.sail_power = 1.0
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.harness_blend > 0.95 and game.rider.hip.position.x * sailing_side < -0.60, "powered planing hangs outboard in the harness on side %s" % sailing_side)
	var front := 0 if sailing_side > 0.0 else 1
	var rear := 1 - front
	var front_thigh: Vector3 = game.rider.leg_segments[front * 2].transform.basis.y.normalized()
	var front_shin: Vector3 = game.rider.leg_segments[front * 2 + 1].transform.basis.y.normalized()
	var rear_thigh: Vector3 = game.rider.leg_segments[rear * 2].transform.basis.y.normalized()
	var rear_shin: Vector3 = game.rider.leg_segments[rear * 2 + 1].transform.basis.y.normalized()
	check(front_thigh.dot(front_shin) > 0.97 and front_thigh.dot(front_shin) > rear_thigh.dot(rear_shin), "harness stance extends front leg with soft rear knee on side %s" % sailing_side)
	check(game.rider.hands[front].scale.y < 0.10, "hooked rider rests a relaxed palm on boom on side %s" % sailing_side)
	check(game.rider.sail_twist * sailing_side > 0.40 and game.rider.sail_draft * sailing_side > 0.08, "loaded sail opens and fills to leeward on side %s" % sailing_side)
	var hook: Vector3 = game.rider.harness.transform * Vector3(0, -0.015, -0.265)
	var line_index := 0 if sailing_side > 0.0 else 2
	var line: MeshInstance3D = game.rider.harness_lines[line_index]
	var endpoint := line.position + line.transform.basis.y * 0.5
	check(endpoint.distance_to(hook) < 0.001, "working harness line connects boom to hook on side %s" % sailing_side)
	check(absf(angle_difference(game.rider.rig.rotation.y, sailing_side * deg_to_rad(18.0))) < deg_to_rad(2.0), "sheeted rig follows apparent wind on side %s" % sailing_side)
	state.manoeuvre = "GYBE"
	state.manoeuvre_time = Sailing.GYBE_DURATION
	state.sail_side = -sailing_side
	game.rider.animate(state, 0.0, 1.0)
	check(game.rider.harness_blend == 0.0, "rider unhooks for gybe on side %s" % sailing_side)


func _test_board_contacts(game: Node) -> void:
	var contact = game.board_contact
	check(contact.samples.size() == 6 and contact.samples[0].data.size() > 500, "original board impact sounds contain synthesized PCM")
	var state := _offshore_state()
	state.planing = true
	state.speed = 15.0
	state.heading = -deg_to_rad(115.0)
	contact.reset()
	contact.random.seed = 4123
	var count := 0
	for i in range(360):
		state.position += state.forward() * state.speed / 60.0
		if contact.update_contact(state, float(i) / 60.0, 1.0 / 60.0) > 0.0:
			count += 1
	check(count >= 10 and count <= 80, "planing through chop produces repeated board contacts")
	var flat := SwellSettings.default_values()
	flat.swell_height = 0.0
	flat.chop_height = 0.0
	Water.rebuild(flat)
	contact.reset()
	var flat_count := 0
	for i in range(180):
		state.position += state.forward() * state.speed / 60.0
		if contact.update_contact(state, float(i) / 60.0, 1.0 / 60.0) > 0.0:
			flat_count += 1
	check(flat_count == 0, "no board impacts on flat water")
	Water.rebuild(game.swell_settings.values)
	state.planing = false
	check(contact.update_contact(state, 0.0, 1.0) == 0.0, "displacement sailing has no planing slaps")


func _test_spilling_crests(game: Node) -> void:
	var effect = game.wave_breakers
	var small := SwellSettings.default_values()
	small.swell_height = 0.20
	Water.rebuild(small)
	effect.reset()
	effect.random.seed = 18324
	for i in range(120):
		effect.update_breakers(Vector2(0, 30), Vector2.RIGHT, float(i) / 30.0, 1.0 / 30.0, 1.0, game.landscape.hits_land)
	check(effect.breakers.is_empty() and effect.remnants.is_empty(), "small swell does not spawn spilling crests")
	var large := SwellSettings.default_values()
	large.swell_height = 2.0
	large.swell_length = 16.0
	Water.rebuild(large)
	effect.reset()
	effect.random.seed = 18324
	var found_breaker := false
	var found_remnant := false
	var raised_lip := false
	var indexed_foam := false
	var within_limits := true
	for i in range(240):
		var time := float(i) / 30.0
		effect.update_breakers(Vector2(0, 30), Vector2.RIGHT, time, 1.0 / 30.0, 1.0, game.landscape.hits_land)
		found_breaker = found_breaker or not effect.breakers.is_empty()
		found_remnant = found_remnant or not effect.remnants.is_empty()
		within_limits = within_limits and effect.breakers.size() <= effect.MAX_BREAKERS and effect.remnants.size() <= effect.MAX_REMNANTS
		if not raised_lip and effect.surface.get_surface_count() > 0:
			var foam_arrays: Array = effect.surface.surface_get_arrays(0)
			var vertices: PackedVector3Array = foam_arrays[Mesh.ARRAY_VERTEX]
			indexed_foam = indexed_foam or (foam_arrays[Mesh.ARRAY_INDEX].size() > vertices.size() and foam_arrays[Mesh.ARRAY_TEX_UV2].size() == vertices.size())
			for vertex in vertices:
				if vertex.y > 0.18:
					raised_lip = true
					break
	check(found_breaker and raised_lip, "steep large swell creates elevated spilling foam lips above the GPU-sampled surface")
	check(effect.material.get_shader_parameter("wave_vectors") == Water.wave_vectors and effect.material.get_shader_parameter("coastal_field") == Water.seabed.texture, "foam shader follows the shared wave and depth field")
	check(indexed_foam, "foam patches reuse indexed vertices and carry their GPU advection velocities")
	check(found_remnant and within_limits, "breakers leave drifting foam with bounded visual effects")
	effect.update_breakers(Vector2(0, 30), Vector2.RIGHT, 8.0, 1.0 / 30.0, 0.0, game.landscape.hits_land)
	check(effect.breakers.is_empty() and effect.remnants.is_empty() and effect.surface.get_surface_count() == 0, "zero spilling crests removes breaker effects")
	Water.rebuild(game.swell_settings.values)
	effect.reset()


func _test_whitecaps(game: Node) -> void:
	var texture: Texture2D = Water.WHITEWATER_PATTERN
	check(texture.get_size() == Vector2(2048, 2048) and texture.get_image().has_mipmaps(), "whitewater uses a high-resolution mipmapped texture")
	check(game.landscape.ocean_material.get_shader_parameter("whitewater_pattern") == texture and game.wave_breakers.material.get_shader_parameter("whitewater_pattern") == texture, "ocean and spilling foam share detailed whitewater")
	var gentle := Water.wind_whitecap_activity(9.0, 0.15, 1.0)
	var moderate := Water.wind_whitecap_activity(15.0, 0.15, 1.0)
	var fresh := Water.wind_whitecap_activity(17.5, 0.15, 1.0)
	check(gentle > 0.0 and gentle < moderate and moderate < fresh and fresh > 0.95, "wind-driven whitecaps increase from gentle to fresh breezes")
	check(Water.wind_whitecap_activity(0.0, 0.15, 1.0) == 0.0 and Water.wind_whitecap_activity(17.5, 0.0, 1.0) == 0.0, "calm wind or zero chop suppresses wind whitecaps")
	var original: Dictionary = game.swell_settings.values.duplicate()
	game.swell_settings.set_value("whitecap_density", 2.0)
	game._refresh_swell()
	check(Water.whitecap_activity > 1.9 and is_equal_approx(float(game.landscape.ocean_material.get_shader_parameter("whitecap_activity")), Water.whitecap_activity), "wind whitecap density reaches the ocean shader")
	game.swell_settings.set_value("whitecap_density", 0.0)
	game._refresh_swell()
	check(Water.whitecap_activity == 0.0 and float(game.landscape.ocean_material.get_shader_parameter("whitecap_activity")) == 0.0, "zero whitecap density disables wind foam")
	game.swell_settings.values = original
	game._refresh_swell()


func _test_shorebreak(game: Node) -> void:
	var effect = game.wave_breakers
	var landscape = game.landscape
	var offshore: Dictionary = landscape.shore_sample(Vector2(0, 130))
	var near: Dictionary = landscape.shore_sample(Vector2(90, -50))
	check(offshore.depth > near.depth and near.distance > 0.0 and near.distance < 25.0, "shoaling depth decreases towards the beach")
	effect.reset()
	effect.random.seed = 18324
	for i in range(90):
		effect.update_breakers(Vector2(0, 130), Vector2.RIGHT, float(i) / 30.0, 1.0 / 30.0, 0.0, landscape.hits_land, 1.0, landscape.shore_sample)
	check(effect.breakers.is_empty() and effect.curl_surface.get_surface_count() == 0, "shorebreak stays within the coastal zone")
	effect.reset()
	effect.random.seed = 18324
	var curled := false
	var whitewater := false
	for i in range(240):
		effect.update_breakers(Vector2(90, -50), Vector2.RIGHT, float(i) / 30.0, 1.0 / 30.0, 0.0, landscape.hits_land, 1.0, landscape.shore_sample)
		whitewater = whitewater or not effect.remnants.is_empty()
		if not curled and effect.curl_surface.get_surface_count() > 0:
			for link in effect.coastal_lips.links:
				var profile: PackedVector3Array = effect.coastal_lips.profiles[link.x]
				var flow: Vector2 = effect.coastal_lips.columns[link.x].velocity.normalized()
				for row in range(4, profile.size() - 1):
					var advance := profile[row] - profile[row + 1]
					curled = curled or Vector2(advance.x, advance.z).dot(flow) > 0.06
	check(curled, "shorebreak mesh has a genuine overhanging curl")
	check(whitewater, "shorebreak sheds lingering foam as the curl collapses")
	effect.update_breakers(Vector2(90, -50), Vector2.RIGHT, 9.0, 1.0 / 30.0, 0.0, landscape.hits_land, 0.0, landscape.shore_sample)
	check(effect.curl_surface.get_surface_count() == 0 and effect.breakers.is_empty(), "zero shorebreak removes curved wave geometry")
	effect.reset()


func _test_surface_roughness(game: Node) -> void:
	var original: Dictionary = game.swell_settings.values.duplicate()
	game.swell_settings.set_value("surface_roughness", 1.65)
	game._refresh_swell()
	check(is_equal_approx(Water.surface_roughness, 1.65) and is_equal_approx(float(game.landscape.ocean_material.get_shader_parameter("ripple_strength")), 1.65), "surface roughness controls multi-scale wind ripples")
	game.swell_settings.set_value("chop_height", 0.0)
	game._refresh_swell()
	check(is_equal_approx(Water.surface_roughness, 0.0), "zero chop removes fine wind ripple roughness")
	game.swell_settings.values = original
	game._refresh_swell()


func _test_reef(game: Node) -> void:
	var reef := Bathymetry.REEF_CENTER
	var channel := Vector2(45.0, -65.0)
	var offshore := Vector2(0.0, 70.0)
	var lagoon := Vector2(0.0, -45.0)
	check(Water.depth(reef) < 1.5 and Water.depth(channel) > 2.5 and Water.depth(lagoon) > Water.depth(reef) + 0.5, "shallow reef has a deeper lagoon and return channel")
	var shelf_slope := (Water.depth(Vector2(0.0, -50.0)) - Water.depth(Vector2(0.0, -80.0))) / 30.0
	check(shelf_slope > 0.03 and shelf_slope < 0.04 and Water.depth(offshore) < 5.0, "bay has a gentle shallow coastal shelf instead of a steep beach drop")
	var closest_break := INF
	for along in [-40.0, -20.0, 0.0, 20.0, 40.0]:
		var crest: Vector2 = reef + Bathymetry.REEF_AXIS * float(along)
		closest_break = minf(closest_break, game.landscape.shore_sample(crest).distance)
	check(closest_break > 60.0, "surfable reef crest stays more than 60 metres from the nearest land")
	var effect = game.wave_breakers
	effect.reset()
	effect.random.seed = 911
	var offshore_curl := false
	var longest_line := 0.0
	for i in range(240):
		effect.update_breakers(reef, Vector2.UP, float(i) / 30.0, 1.0 / 30.0, 0.0, game.landscape.hits_land, 1.0, game.landscape.shore_sample)
		longest_line = maxf(longest_line, effect.coastal_lips.longest_line)
		if effect.curl_surface.get_surface_count() > 0:
			for link in effect.coastal_lips.links:
				var column: Vector2 = effect.coastal_lips.columns[link.x].at
				if game.landscape.shore_sample(column).distance > 55.0:
					offshore_curl = true
	check(offshore_curl, "curling surf waves form well offshore on the actual reef")
	check(longest_line > 8.0, "adjacent breaking crest sections connect into a continuous lip")
	effect.reset()
	var reef_velocity := Water.local_swell_velocity(reef)
	check(reef_velocity.length() < Water.local_swell_velocity(offshore).length() * 0.8, "swell slows over the shallow reef")
	check(absf(reef_velocity.normalized().dot(Vector2.RIGHT)) > 0.1, "reef refracts the incoming wavefront")
	var exit_point := Vector2(0, -270)
	var exit_velocity := Water.local_swell_velocity(exit_point)
	check(exit_velocity.dot(Water.nominal_swell_velocity) > 0.0 and Water.local_swell_wavelength(exit_point) > 10.0, "coastal field exit preserves forward swell and avoids artificial phase compression")
	check(game.landscape.ocean_material.get_shader_parameter("coastal_field") == Water.seabed.texture, "rendering and gameplay share the coastal field")
	var before := Water.depth(reef)
	var surface_before := Water.sea_level
	var original: Dictionary = game.swell_settings.values.duplicate()
	game.swell_settings.set_value("tide", 0.8)
	game._refresh_swell()
	check(absf(Water.depth(reef) - before - 0.8) < 0.01 and absf(Water.sea_level - surface_before - 0.8) < 0.01, "tide raises the sea surface and underwater depth together")
	game.swell_settings.set_value("tide", 0.0)
	game.swell_settings.set_value("swell_height", 2.4)
	game.swell_settings.set_value("swell_length", 40.0)
	game._refresh_swell()
	var incoming_gain := Water.swell_gain(Water.seabed.sample(offshore))
	var lagoon_gain := Water.swell_gain(Water.seabed.sample(lagoon))
	check(lagoon_gain < incoming_gain * 0.7, "large surf dissipates energy across the reef into the lagoon")
	var limited := true
	for i in range(40):
		var x := -30.0 + i * 1.5
		var point := reef + Bathymetry.REEF_AXIS * x
		for frame in range(20):
			var elevation := Water.swell_height(point, frame * 0.2)
			limited = limited and elevation <= Water.depth(point) * 0.68 + 0.001 and elevation >= -Water.depth(point) * 0.58 - 0.001
	check(limited, "combined large-wave sets cannot exceed the shallow-water crest and trough limits")
	# Trace a full-sized plunging wave on the same offshore reef.
	var barrel_line := 0.0
	var cavity := false
	var material_matches := false
	var advects := false
	var subdivided := false
	var normals_valid := false
	var unique_pairs := true
	var shoaled_curl := false
	for i in range(240):
		var sample_time := float(i) / 60.0
		effect.update_breakers(reef, Vector2.UP, sample_time, 1.0 / 60.0, 0.0, game.landscape.hits_land, 1.0, game.landscape.shore_sample)
		game.landscape.refresh_barrels(sample_time)
		var lips = effect.coastal_lips
		barrel_line = maxf(barrel_line, lips.longest_barrel)
		if not Water.barrel_field.active:
			continue
		material_matches = material_matches or (effect.curl_mesh.material_override == game.landscape.ocean_material and game.landscape.ocean_material.get_shader_parameter("barrel_enabled") and game.landscape.ocean_material.get_shader_parameter("barrel_field") == Water.barrel_field.texture)
		if not subdivided and lips.mesh_profiles.size() > lips.profiles.size() and effect.curl_surface.get_surface_count() > 0:
			subdivided = true
			var arrays: Array = effect.curl_surface.surface_get_arrays(0)
			var mesh_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			normals_valid = mesh_normals.size() == arrays[Mesh.ARRAY_VERTEX].size()
			for normal in mesh_normals:
				normals_valid = normals_valid and normal.is_finite() and absf(normal.length() - 1.0) < 0.02
		var starts := {}
		var ends := {}
		for link in lips.links:
			unique_pairs = unique_pairs and not starts.has(link.x) and not ends.has(link.y)
			starts[link.x] = true
			ends[link.y] = true
		if not shoaled_curl:
			for column in lips.live_columns:
				if column.plunge < 0.5:
					continue
				var at: Vector2 = column.at
				var flow: Vector2 = column.velocity.normalized()
				var raw := maxf(0.0, Water.raw_swell_height(at, sample_time))
				var original_height := maxf(column.crest_y - Water.base_height(at + flow * float(column.face_length), sample_time), clampf(raw * 1.6, 0.40, 3.5) * float(column.strength))
				shoaled_curl = shoaled_curl or float(column.height) > original_height + 0.05
		if cavity:
			continue
		for link in lips.links:
			var a: Dictionary = lips.live_columns[link.x]
			var b: Dictionary = lips.live_columns[link.y]
			if minf(a.plunge, b.plunge) < 0.35:
				continue
			var center: Vector2 = a.at.lerp(b.at, 0.5)
			var flow: Vector2 = (a.velocity + b.velocity).normalized()
			for fraction in [0.45, 0.65, 0.85, 1.05]:
				var point := center + flow * lerpf(a.span, b.span, 0.5) * float(fraction)
				var roof: Vector2 = lips.barrel_sample(point, sample_time)
				var depression := Water.barrel_drawdown(point, sample_time)
				if is_finite(roof.x) and roof.x > 1.0 and depression > 0.25:
					cavity = absf(Water.base_height(point, sample_time) - Water.height(point, sample_time) - depression) < 0.001
					var field = Water.barrel_field
					var step_time := 0.01
					var now := field.sample(point, field.stamp_time)
					var shifted := field.sample(point + field.velocity * step_time, field.stamp_time + step_time)
					advects = absf(now - shifted) < 0.001
					break
			if cavity:
				break
	check(shoaled_curl, "plunging curl grows with the locally shoaled crest-to-trough height")
	check(barrel_line > 5.0, "large swell peels into a connected plunging barrel on the reef")
	check(cavity, "overturning crest has a metre of open air above the shared depressed surfing face")
	check(advects, "barrel face moves with the crest between mesh updates")
	check(material_matches, "barrel and ocean share the water material and physics deformation texture")
	check(subdivided and normals_valid, "plunging lips have interpolated subdivisions and unit vertex normals")
	check(unique_pairs, "adjacent crest transects match one-to-one without branching triangles")
	game.swell_settings.set_value("plunging_breakers", 0.0)
	game._refresh_swell()
	for i in range(60):
		effect.update_breakers(reef, Vector2.UP, float(i) / 60.0, 1.0 / 60.0, 0.0, game.landscape.hits_land, 1.0, game.landscape.shore_sample)
		game.landscape.refresh_barrels(float(i) / 60.0)
	check(not Water.barrel_field.active and not game.landscape.ocean_material.get_shader_parameter("barrel_enabled"), "zero plunging barrels removes the local face deformation")
	game.swell_settings.values = original
	game._refresh_swell()


func _test_solar_clock(game: Node) -> void:
	var clock := SolarClock.new()
	var summer := Time.get_unix_time_from_datetime_string("2026-12-21T11:44:00")
	var winter := Time.get_unix_time_from_datetime_string("2026-06-21T11:48:00")
	for map in [1, 2]:
		clock.local_seconds = summer
		var direction := clock.sun_direction(map)
		check(absf(rad_to_deg(asin(direction.y)) - 85.4) < 0.2 and direction.z < 0.0, "Gold Coast summer solar noon is high in the northern sky")
		clock.local_seconds = winter
		direction = clock.sun_direction(map)
		check(absf(rad_to_deg(asin(direction.y)) - 38.6) < 0.2 and direction.z < 0.0, "Gold Coast winter solar noon is low in the northern sky")
	clock.local_seconds = Time.get_unix_time_from_datetime_string("2026-12-21T04:48:00")
	var sunrise := clock.sun_direction(1)
	clock.local_seconds = Time.get_unix_time_from_datetime_string("2026-12-21T18:41:00")
	var sunset := clock.sun_direction(1)
	check(sunrise.x > 0.85 and sunrise.z > 0.4 and absf(sunrise.y) < 0.02 and sunset.x < -0.85 and sunset.z > 0.4 and absf(sunset.y) < 0.02, "December sunrise and sunset match southeast and southwest horizon bearings")
	clock.local_seconds = Time.get_unix_time_from_datetime_string("2024-02-29T23:59:00")
	clock.rate_index = 3
	check(clock.advance(0.5) and clock.date().month == 3 and clock.date().day == 1 and clock.date().hour == 0, "accelerated clock crosses midnight and leap day correctly")
	clock.local_seconds = Time.get_unix_time_from_datetime_string("2024-02-29T14:00:00")
	clock.set_part("year", 2025)
	check(clock.date().day == 28, "editing a leap-year date clamps to a valid calendar day")
	game.solar_clock.preference_path = OS.get_temp_dir().path_join("windrush-time-smoke-%d.cfg" % OS.get_process_id())
	game.solar_clock.local_seconds = summer
	game.solar_clock.rate_index = 0
	game._refresh_sun()
	game._set_paused(true)
	var menu = game.control_menu
	menu.tabs.current_tab = 8
	check(menu.tabs.get_tab_title(8) == "Time" and menu.date_fields.size() == 5 and menu.time_slider.value == 704.0, "time options expose date, time and clock speed")
	var sun = game.landscape.sun
	var ocean: ShaderMaterial = game.landscape.ocean_material
	var expected: Vector3 = game.solar_clock.sun_direction(0)
	check(sun.global_transform.basis.z.distance_to(expected) < 0.001 and ocean.get_shader_parameter("sun_direction").distance_to(expected) < 0.001 and sun.shadow_enabled, "sky light, water reflections and shadows share the calculated solar vector")
	menu.time_slider.value = 0.0
	check(not sun.visible and not sun.shadow_enabled and is_zero_approx(ocean.get_shader_parameter("sun_strength")) and game.landscape.water_light.r < 0.12, "midnight removes sunlight and darkens sea and foam")
	menu.time_slider.value = 840.0
	check(sun.visible and sun.shadow_enabled and game.landscape.sun_direction.x < -0.4 and game.landscape.water_light.r > 0.9, "scrubbing to afternoon restores westward sunlight")
	menu._change_clock_rate(2)
	var saved := SolarClock.new()
	saved.preference_path = game.solar_clock.preference_path
	saved.load_preferences()
	check(saved.date().hour == 14 and saved.rate_index == 2, "date, time and clock speed preferences persist")
	menu._restore()
	check(game.solar_clock.date().hour == 14 and game.solar_clock.rate_index == 0, "time defaults restore fixed afternoon light")
	DirAccess.remove_absolute(game.solar_clock.preference_path)
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_wind(game: Node) -> void:
	var defaults := WindSettings.new()
	check(defaults.nearest_preset() == 7 and defaults.direction().distance_to(Vector2(-1, -1).normalized()) < 0.001, "starboard cross-offshore is the default wind from northwest")
	var fresh := Sailing.new()
	check(fresh.wind_from.distance_to(defaults.direction()) < 0.001 and absf(fresh.point_of_sail - 90.0) < 0.001, "new rider starts across the default cross-offshore wind")
	game.wind_settings.restore_defaults()
	game._refresh_wind()
	game._set_paused(true)
	var menu = game.control_menu
	menu.tabs.current_tab = 6
	check(menu.tabs.get_tab_title(6) == "Wind" and menu.wind_picker.item_count == 8, "wind options offer all eight shore-relative presets")
	var swell_vectors := Water.wave_vectors.duplicate()
	var heading: float = game.sailing.heading
	var speed: float = game.sailing.speed
	var directions_correct := true
	for i in range(8):
		menu._change_wind_preset(i)
		var expected := WindSettings.direction_for_bearing(i * 45.0)
		var chop := Water.wave_vectors[Water.SWELL_COUNT]
		directions_correct = directions_correct and game.sailing.wind_from.distance_to(expected) < 0.001
		directions_correct = directions_correct and Vector2(chop.x, chop.y).dot(-expected) > 0.998
		directions_correct = directions_correct and game.landscape.ocean_material.get_shader_parameter("wind_flow").distance_to(-expected) < 0.001
		for j in range(Water.SWELL_COUNT):
			directions_correct = directions_correct and Water.wave_vectors[j].is_equal_approx(swell_vectors[j])
	check(directions_correct, "all presets rotate true wind, chop and surface shading independently of groundswell")
	check(game.sailing.heading == heading and game.sailing.speed == speed and game.sailing.manoeuvre.is_empty(), "changing wind preserves heading and momentum without a false manoeuvre")
	menu.wind_slider.value = 307.0
	var expected := WindSettings.direction_for_bearing(307.0)
	check(game.sailing.wind_from.distance_to(expected) < 0.001 and menu.wind_picker.selected == 7 and game.sailing.apparent_wind.distance_to(expected * Sailing.WIND_SPEED + game.sailing.forward() * speed) < 0.001, "fine wind bearing immediately updates apparent wind")
	var restored := WindSettings.new()
	restored.preference_path = game.wind_settings.preference_path
	restored.load_preferences()
	check(is_equal_approx(restored.bearing, 307.0), "custom wind direction persists")
	check(menu.wind_speed_slider.min_value == 10.0 and menu.wind_speed_slider.max_value == 50.0, "wind speed slider spans 10–50 knots")
	menu.wind_speed_slider.value = 10.0
	var light_whitecaps := Water.whitecap_activity
	check(is_equal_approx(game.sailing.wind_speed * Sailing.KNOTS_PER_MPS, 10.0), "light wind updates the actual sailing model")
	menu.wind_speed_slider.value = 50.0
	check(is_equal_approx(game.sailing.wind_speed * Sailing.KNOTS_PER_MPS, 50.0) and game.sailing.apparent_wind.distance_to(expected * game.sailing.wind_speed + game.sailing.forward() * speed) < 0.001, "50-knot wind feeds vector-correct apparent wind")
	check(Water.whitecap_activity > light_whitecaps and game.landscape.ocean_material.get_shader_parameter("whitecap_activity") == Water.whitecap_activity, "higher wind speed increases rendered whitecaps")
	restored.load_preferences()
	check(is_equal_approx(restored.speed_knots, 50.0), "wind speed preference persists")
	menu._restore()
	check(game.wind_settings.bearing == WindSettings.DEFAULT_BEARING and menu.wind_picker.selected == 7 and is_equal_approx(game.wind_settings.speed_mps(), Sailing.WIND_SPEED), "restore wind defaults returns to starboard cross-offshore")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_wind_shadows(game: Node) -> void:
	var settings := WindSettings.new()
	settings.gusts_enabled = false
	settings.set_speed(20.0)
	settings.set_bearing(270.0)
	var field := WindField.new()
	field.configure(settings)
	var lee := Vector2(-70, 0)
	var windward := Vector2(-280, 0)
	var sheltered := field.sample(lee, 0.0).length()
	var exposed := field.sample(windward, 0.0).length()
	check(sheltered < exposed * 0.90 and is_equal_approx(exposed, settings.speed_mps()), "island reduces wind on the lee side")
	check(field.sample(Vector2(500, 500), 0.0).length() > sheltered, "sheltered wind recovers offshore")
	settings.set_bearing(90.0)
	field.configure(settings)
	check(field.sample(lee, 0.0).length() > sheltered, "wind shadow changes sides with the wind")
	settings.wind_shadows_enabled = false
	field.configure(settings)
	check(field.sample(lee, 0.0).is_equal_approx(settings.direction() * settings.speed_mps()), "disabling shadows restores the full mean wind")
	var menu = game.control_menu
	menu.tabs.current_tab = 6
	menu.shadow_toggle.button_pressed = true
	menu.shadow_slider.value = 65.0
	check(game.wind_field.shadows_enabled and is_equal_approx(game.wind_field.shadow_strength, 0.65) and game.landscape.ocean_material.get_shader_parameter("wind_shadow_field") == game.wind_field.shadow.texture, "wind shadow settings update gameplay and the shared water shader")
	var saved := WindSettings.new()
	saved.preference_path = game.wind_settings.preference_path
	saved.load_preferences()
	check(saved.wind_shadows_enabled and saved.shadow_strength == 65.0, "wind shadow preferences persist")
	menu.shadow_toggle.button_pressed = false
	check(not game.wind_field.shadows_enabled and not game.landscape.ocean_material.get_shader_parameter("wind_shadows_enabled"), "wind shadow toggle disables shelter shading")
	menu._restore()
	game._set_paused(false)


func _test_gusts(game: Node) -> void:
	var settings := WindSettings.new()
	settings.wind_shadows_enabled = false
	game.wind_settings.wind_shadows_enabled = false
	game._refresh_wind()
	settings.set_speed(20.0)
	settings.set_bearing(180.0)
	var field := WindField.new()
	field.configure(settings)
	var low := INF
	var high := -INF
	var total := 0.0
	var direction_shift := 0.0
	for i in range(10000):
		var point := Vector2(i % 100 * 21.0, float(i) / 100.0 * 21.0)
		var local_wind := field.sample(point, 10.0)
		var knots := local_wind.length() * WindSettings.KNOTS_PER_MPS
		low = minf(low, knots)
		high = maxf(high, knots)
		total += knots
		direction_shift = maxf(direction_shift, absf(rad_to_deg(settings.direction().angle_to(local_wind))))
	check(low >= 16.39 and low < 18.0 and high > 24.0 and high <= 26.01, "20-knot mean produces bounded gusts and lulls")
	check(absf(total / 10000.0 - 20.0) < 0.5, "default gust field retains approximately the configured mean wind")
	check(direction_shift > 4.0 and direction_shift <= 8.01, "gusts produce bounded directional shifts")
	var sample_point := Vector2(72, 123)
	var shifted_point := sample_point + field.flow * field.mean_speed * 5.0
	check(field.patch(sample_point, 10.0).distance_to(field.patch(shifted_point, 15.0)) < 0.001, "wind patches travel downwind at the mean speed")
	var state := Sailing.new()
	state.manoeuvre = "GYBE"
	state.manoeuvre_time = 0.8
	state.speed = 10.0
	var wind := field.sample(sample_point, 10.0)
	state.apply_local_wind(wind)
	check(state.manoeuvre == "GYBE" and state.manoeuvre_time == 0.8 and state.apparent_wind.distance_to(wind + state.forward() * state.speed) < 0.001, "local wind feeds apparent wind without restarting a manoeuvre")
	game._set_paused(true)
	var menu = game.control_menu
	menu.tabs.current_tab = 6
	check(menu.gust_sliders.size() == 5 and menu.gust_toggle.button_pressed, "wind settings expose enabled gusts and five tuning controls")
	menu.gust_sliders.strength.value = 45.0
	var material: ShaderMaterial = game.landscape.ocean_material
	check(is_equal_approx(game.wind_field.strength, 0.45) and is_equal_approx(material.get_shader_parameter("gust_amounts").x, 0.45), "gust strength updates physics and visible wind patches")
	menu.gust_toggle.button_pressed = false
	check(not game.wind_field.enabled and not material.get_shader_parameter("gusts_enabled") and game.wind_field.sample(sample_point, 10.0).is_equal_approx(game.wind_settings.direction() * game.wind_settings.speed_mps()), "disabled gusts restore steady wind and remove gust shading")
	var restored := WindSettings.new()
	restored.preference_path = game.wind_settings.preference_path
	restored.load_preferences()
	check(not restored.gusts_enabled and restored.gust_values.strength == 45.0, "gust preferences persist")
	menu._restore()
	check(game.wind_settings.gusts_enabled and game.wind_settings.gust_values == WindSettings.default_gusts(), "restore defaults resets gust options")
	menu.tabs.current_tab = 0
	game._set_paused(false)


func _test_jump_physics() -> void:
	var state := _offshore_state()
	state.speed = 10.0
	state.planing = true
	state.queue_pop()
	check(not state.try_launch(0.0, 0.0, 0.0, 0.15), "jump input cannot launch the board on flat water")
	state.planing = false
	check(not state.try_launch(0.0, 3.5, 1.0, 0.15), "displacement sailing cannot jump")
	state.planing = true
	state.pop_buffer = 0.0
	check(not state.try_launch(0.0, 2.0, 1.0, 0.15), "moderate wave ramp awaits a timed pop")
	state.queue_pop()
	check(state.try_launch(0.0, 2.0, 1.0, 0.15) and state.airborne and not state.planing, "timed pop launches from a real rising ramp")
	var velocity := state.vertical_speed
	state.step(0.1, 0.0, 0.6, Vector2(100, 100), Vector2(0, 8))
	var gravity_with_lift := Sailing.GRAVITY - state.air_lift_acceleration
	check(absf(state.air_y - (velocity * 0.1 - 0.5 * gravity_with_lift * 0.01)) < 0.001 and absf(state.vertical_speed - (velocity - gravity_with_lift * 0.1)) < 0.001, "airborne board follows gravity and aerodynamic lift without wave propulsion")
	check(state.air_lift_acceleration > 0.0, "wind under the tilted board and rig contributes upward force")
	check(state.wave_acceleration == 0.0 and not state.surfing, "board no longer receives surf support in the air")
	for i in range(180):
		state.step(1.0 / 60.0, 0.0, 0.6)
		state.update_landing(0.0, 0.0)
		if not state.airborne:
			break
	check(not state.airborne and state.planing and state.speed > 7.0 and state.jump_peak > 0.4 and state.landing_impact > 0.0, "landing returns to water with forward speed and records the impact")
	check(not state.try_launch(0.0, 4.0, 1.0, 0.15), "landing cooldown prevents repeated immediate jumps")
	state.reset()
	state.speed = 10.0
	state.planing = true
	check(state.try_launch(0.0, 4.0, 1.0, 0.15), "steep falling-away wave face can launch naturally")
	state.reset()
	check(not state.airborne and state.vertical_speed == 0.0 and state.jump_peak == 0.0, "reset clears the jump state")


func _test_airborne_stance(game: Node) -> void:
	for sailing_side in [-1.0, 1.0]:
		var state := _offshore_state()
		state.heading = -sailing_side * PI / 2.0
		state.set_wind_from(Vector2.UP)
		state.speed = 12.0
		state.planing = true
		state.trim = 0.8
		state.sail_power = 0.8
		game.rider.animate(state, 0.0, 1.0)
		var ground_hip_y: float = game.rider.hip.position.y
		state.queue_pop()
		state.try_launch(0.0, 4.0, 1.0, 0.15)
		state.jump_time = 0.4
		state.jump_height = 1.0
		state.vertical_speed = 1.0
		state.step(0.1, 0.0, 0.0)
		game.rider.animate(state, 0.4, 1.0)
		var tucked_hip: Vector3 = game.rider.visual.basis * game.rider.hip.position
		var mast_basis: Basis = game.rider.visual.basis * game.rider.rig.basis
		var mast_angles := mast_basis.get_euler()
		check(state.trim > 0.95 and absf(angle_difference(mast_angles.y, 0.0)) < 0.20 and mast_angles.x > 0.15 and absf(mast_angles.z - state.jump_rig_lean()) < 0.05 and mast_basis.y.dot(Vector3.UP) < 0.65 and mast_basis.x.y * state.sail_side > 0.75, "midair rig is sheeted in and laid over to direct lift upwards on side %s" % sailing_side)
		check(game.rider.visual.rotation.z * -state.sail_side > 0.40 and state.air_lift_acceleration > 0.3, "windward rail rises and wind supports both board and sail on side %s" % sailing_side)
		var feet := Stance.feet(state.sail_side)
		var deck_center: Vector3 = game.rider.visual.basis * ((feet[0] + feet[1]) * 0.5)
		var torso_up: Vector3 = game.rider.visual.basis * game.rider.torso.basis.y
		var knee_bends := true
		var hanging_arms := true
		for i in range(2):
			var thigh: Vector3 = game.rider.leg_segments[i * 2].basis.y
			var shin: Vector3 = game.rider.leg_segments[i * 2 + 1].basis.y
			knee_bends = knee_bends and thigh.angle_to(shin) > deg_to_rad(25.0) and absf(thigh.length() - 0.36) < 0.02 and absf(shin.length() - 0.34) < 0.02
			var upper_arm: Vector3 = game.rider.arm_segments[i * 2].basis.y
			var forearm: Vector3 = game.rider.arm_segments[i * 2 + 1].basis.y
			var hand_reach := (upper_arm + forearm).length()
			hanging_arms = hanging_arms and hand_reach > 0.53 and hand_reach < 0.62 and absf(upper_arm.length() - 0.32) < 0.02 and absf(forearm.length() - 0.30) < 0.02
		check(tucked_hip.x * -state.sail_side > 0.58 and game.rider.hip.position.y < ground_hip_y - 0.10 and torso_up.dot(Vector3.UP) > 0.35 and torso_up.x * -state.sail_side > 0.75 and game.rider.harness_blend == 0.0 and game.rider.feet[0].position.distance_to(feet[0]) < 0.01 and game.rider.feet[1].position.distance_to(feet[1]) < 0.01 and knee_bends, "seated tuck reclines beneath the rig with bent knees and both feet strapped on side %s" % sailing_side)
		check(tucked_hip.y < deck_center.y - 0.06 and tucked_hip.y > deck_center.y - 0.20, "full tuck hangs the hips just below the deck on side %s" % sailing_side)
		check(hanging_arms, "rider hangs underneath the boom with nearly extended, natural-length arms on side %s" % sailing_side)
		state.vertical_speed = -3.0
		state.jump_height = 0.12
		game.rider.animate(state, 0.7, 1.0)
		var extending_hip: Vector3 = game.rider.visual.basis * game.rider.hip.position
		var landing_mast: Basis = game.rider.visual.basis * game.rider.rig.basis
		check(extending_hip.y > tucked_hip.y + 0.10 and game.rider.visual.rotation.x > 0.10 and absf(landing_mast.get_euler().y) < 0.45 and landing_mast.y.dot(Vector3.UP) > 0.85, "landing extends the legs, lowers the tail and raises the sail on side %s" % sailing_side)
	game._reset()


func _test_jump_animation_sequence(game: Node) -> void:
	for sailing_side in [-1.0, 1.0]:
		var state := _offshore_state()
		state.heading = -sailing_side * PI / 2.0
		state.set_wind_from(Vector2.UP)
		state.speed = 12.0
		state.planing = true
		state.trim = 0.95
		state.sail_power = 0.95
		game.rider.animate(state, 0.0, 1.0)
		state.queue_pop()
		state.try_launch(0.0, 4.0, 1.0, 0.15)
		var limb_lengths := true
		var outboard := true
		var mast_controlled := true
		var head_clear := true
		for i in range(180):
			state.step(1.0 / 60.0, 0.0, 0.65)
			state.update_landing(0.0, 0.0)
			game.rider.animate(state, float(i) / 60.0, 1.0 / 60.0)
			if not state.airborne:
				break
			for segment in game.rider.leg_segments:
				limb_lengths = limb_lengths and segment.basis.y.length() < 0.46
			for segment in game.rider.arm_segments:
				limb_lengths = limb_lengths and segment.basis.y.length() < 0.46
			var body_position: Vector3 = game.rider.visual.basis * game.rider.hip.position
			var mast_up: Vector3 = game.rider.visual.basis * game.rider.rig.basis.y
			var rig_local_head: Vector3 = game.rider.rig.transform.affine_inverse() * game.rider.head.position
			# The head including its cap fits within a 0.32 m radius.
			head_clear = head_clear and rig_local_head.x * -state.sail_side > 0.32
			outboard = outboard and body_position.x * -state.sail_side > 0.26
			mast_controlled = mast_controlled and mast_up.dot(Vector3.UP) > 0.40 and mast_up.x * -state.sail_side > 0.0
		check(limb_lengths and outboard and mast_controlled and not state.airborne, "full jump sequence retains limb proportions and an outboard hanging rider on side %s" % sailing_side)
		check(head_clear, "head and cap remain clear of the sail through the entire jump on side %s" % sailing_side)
	game._reset()


func _find_pop_ramp(time: float, speed: float) -> Vector2:
	var interval := clampf(1.5 / speed, 0.09, 0.23)
	var travel := Vector2.DOWN * speed * interval
	var best := Vector2.INF
	var score := -INF
	for x in range(-30, 31, 3):
		for z in range(10, 76, 3):
			var at := Vector2(x, z)
			var center := Water.swell_height(at, time)
			var rise := (center - Water.swell_height(at - travel, time - interval)) / interval
			var following := (Water.swell_height(at + travel, time + interval) - center) / interval
			var curvature := (following - rise) / interval
			if rise > 1.45 and rise < 2.8 and curvature < -2.5 and rise > score:
				best = at
				score = rise
	return best


func _test_played_jump(game: Node) -> void:
	game._reset()
	game.sailing.heading = PI
	game.sailing.speed = 10.0
	game.sailing.planing = true
	var at := _find_pop_ramp(game.time, game.sailing.speed)
	check(at.is_finite(), "wave field contains a ramp suitable for a manual pop")
	if not at.is_finite():
		game._reset()
		return
	game.sailing.position = at
	game.sailing._update_apparent_wind()
	game.keyboard_trim = game.sailing.ideal_trim
	game.sailing.trim = game.keyboard_trim
	game.wake.update_wake(game.sailing, 0.1, game.time)
	game.sailing.position -= game.sailing.forward() * 0.8
	game.wake.update_wake(game.sailing, 0.1, game.time)
	game.sailing.position = at
	key(KEY_SPACE, true)
	await frames(2)
	key(KEY_SPACE, false)
	var launched: bool = game.sailing.airborne
	check(launched, "Space pops the board off the actual travelling wave in bay gameplay")
	var peak := 0.0
	var no_contact := true
	var landed := false
	var wake_count: int = game.wake.samples.size()
	for i in range(180):
		await physics_frame
		if game.sailing.airborne:
			peak = maxf(peak, game.sailing.jump_height)
			no_contact = no_contact and not game.rider.spray.emitting and game.ambient_audio.airborne and game.wake.samples.size() <= wake_count
		else:
			landed = game.sailing.landing_time > 0.0 and game.sailing.wipeout_time == 0.0
			break
	check(launched and peak > 0.2 and no_contact, "flight lifts the rider and suspends wake, water spray and contact audio")
	check(landed, "gameplay jump lands onto the moving water")
	await frames(10)
	var gap := false
	for sample in game.wake.samples:
		gap = gap or sample.get("break_before", false)
	check(gap, "landing starts a new wake segment without a trail across the jump")
	game._reset()
	check(not game.sailing.airborne and game.sailing.jump_height == 0.0, "rider reset clears flight and landing")
