extends SceneTree

const Tide = preload("res://scripts/tide_settings.gd")
const Sailing = preload("res://scripts/sailing.gd")
const Water = preload("res://scripts/water_surface.gd")
const Terrain = preload("res://scripts/broadwater_terrain.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	print("PASS " if condition else "FAIL ", message)
	if not condition:
		failures += 1


func run() -> void:
	var tide := Tide.new()
	tide.location_index = 2
	tide.restore_defaults()
	var point := Terrain.SHEARWATER_START + Vector2(400, 50)
	var ebb := tide.velocity_at(point, 4.0)
	check(tide.mode == 2 and is_equal_approx(ebb.length() * Sailing.KNOTS_PER_MPS, 3.0) and ebb.y > 0.0, "Shearwater defaults to a 3-knot southward ebb in the channel")
	tide.peak_knots = 6.0
	ebb = tide.velocity_at(point, 5.0)
	tide.mode = 1
	var flood := tide.velocity_at(point, 5.0)
	check(flood.is_equal_approx(-ebb) and flood.y < 0.0 and is_equal_approx(flood.length() * Sailing.KNOTS_PER_MPS, 6.0), "6-knot channel flow reverses between flood and ebb")
	check(tide.velocity_at(point, 0.3).length() < flood.length() * 0.15 and tide.velocity_at(Vector2(2000, point.y), 20.0).length() < 0.01, "shallow margins and open ocean have weaker tidal streams")
	tide.mode = 3
	tide.phase = 0.0
	tide.period_minutes = 5.0
	check(is_zero_approx(tide.flow_fraction()), "automatic tide begins at slack water")
	tide.advance(75.0)
	check(is_equal_approx(tide.flow_fraction(), 1.0), "quarter cycle reaches maximum flood")
	tide.advance(150.0)
	check(is_equal_approx(tide.flow_fraction(), -1.0), "three-quarter cycle reaches maximum ebb")

	var state := Sailing.new()
	state.set_wind_speed(0.0)
	state.apply_current(Vector2.DOWN * 2.0)
	var start := state.position
	for i in range(60):
		state.step(1.0 / 60.0, 0.0, 0.0)
	check(state.speed < 0.01 and state.position.distance_to(start + Vector2.DOWN * 2.0) < 0.01, "unpowered board drifts two metres with the current while retaining zero water speed")
	check(state.apparent_wind.distance_to(Vector2.DOWN * 2.0) < 0.01, "current produces apparent wind even while drifting")
	state.speed = 10.0
	var through_water := state.speed
	state.apply_current(state.forward() * 2.0)
	check(is_equal_approx(state.ground_velocity().length(), 12.0) and state.speed == through_water, "following current adds to GPS speed without changing planing speed through water")
	state.apply_current(-state.forward() * 2.0)
	check(is_equal_approx(state.ground_velocity().length(), 8.0), "opposing current subtracts from GPS speed")

	var game = load("res://scenes/bay.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.controls.preference_path = OS.get_temp_dir().path_join("windrush-tide-controls-%d.cfg" % OS.get_process_id())
	game.tide_settings.preference_path = OS.get_temp_dir().path_join("windrush-tide-smoke-%d.cfg" % OS.get_process_id())
	game.wind_settings.preference_path = OS.get_temp_dir().path_join("windrush-tide-wind-%d.cfg" % OS.get_process_id())
	game.swell_settings.preference_path = OS.get_temp_dir().path_join("windrush-tide-swell-%d.cfg" % OS.get_process_id())
	game._set_paused(true)
	game._change_location(2)
	game.control_menu.tabs.current_tab = 10
	game.control_menu._refresh()
	check(game.control_menu.tabs.get_tab_title(10) == "Tide" and game.control_menu.tide_sliders["peak"].max_value == 6.0, "Tide options expose the six-knot peak setting")
	game.control_menu.tide_sliders["peak"].value = 6.0
	var saved := Tide.new()
	saved.location_index = 2
	saved.preference_path = game.tide_settings.preference_path
	saved.load_preferences()
	check(saved.mode == 2 and is_equal_approx(saved.peak_knots, 6.0), "Shearwater tide preferences save independently")
	var launch: Vector2 = game.sailing.position
	check(game.sailing.water_current.y > 0.0, "outgoing tide flows south at the Shearwater launch")
	game._set_paused(false)
	for i in range(60):
		await physics_frame
	check(game.sailing.position.y > launch.y and game.sailing.water_current.y > 0.0, "live Shearwater board drifts down the channel")
	check(game.landscape.ocean_material.get_shader_parameter("tidal_displacement").distance_to(Water.tidal_offset(game.time)) < 0.0001, "rendered water phase follows the same tidal advection as physics")
	var npc_current := false
	for npc in game.other_sailors:
		npc_current = npc_current or npc.state.water_current.length() > 0.1
	check(npc_current, "other sailors experience the same tidal stream")
	game._set_paused(true)
	var swell_dir := Water.SWELL_FLOW
	Water.reset_tidal_flow(0.0)
	var offshore := Vector2(-1500, -4700)
	var slack_velocity := Water.local_swell_velocity(offshore)
	Water.set_tidal_flow(-swell_dir * 2.0, 0.0)
	var against_velocity := Water.local_swell_velocity(offshore)
	var against_gain := Water.tidal_wave_gain(Water.wave_vectors[0])
	var phase_before := Water.component_phase(offshore, 0.0, 0)
	var phase_after := Water.component_phase(offshore + against_velocity * 0.05, 0.05, 0)
	check(against_velocity.length() < slack_velocity.length() and absf(phase_after - phase_before) < 0.005, "opposing tide slows the travelling wave without a discontinuity")
	Water.set_tidal_flow(swell_dir * 2.0, 0.05)
	check(against_gain > 1.0 and Water.tidal_wave_gain(Water.wave_vectors[0]) < 1.0, "opposing current builds steeper swell and following current eases it")
	Water.reset_tidal_flow(game.time)
	for file in [game.controls.preference_path, game.tide_settings.preference_path, game.wind_settings.preference_path, game.swell_settings.preference_path]:
		DirAccess.remove_absolute(file)
	game.queue_free()
	await process_frame
	print("TIDE SMOKE RESULT: ", failures, " failures")
	quit(failures)
