extends SceneTree

const Settings = preload("res://scripts/control_settings.gd")
const Sailing = preload("res://scripts/sailing.gd")
const Water = preload("res://scripts/water_surface.gd")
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
	game.controls.preference_path = OS.get_temp_dir().path_join("windrush-npc-controls-%d.cfg" % OS.get_process_id())
	game.swell_settings.preference_path = OS.get_temp_dir().path_join("windrush-npc-swell-%d.cfg" % OS.get_process_id())
	game.wind_settings.preference_path = OS.get_temp_dir().path_join("windrush-npc-wind-%d.cfg" % OS.get_process_id())
	game._set_paused(true)
	game.control_menu.tabs.current_tab = 7
	game.control_menu.sailors_slider.value = 0
	check(game.other_sailors.is_empty(), "zero other sailors clears the fleet immediately")
	game.control_menu.sailors_slider.value = 4
	check(game.other_sailors.size() == 4, "location options create exactly four NPC sailors")
	var all_wet := true
	var colours := {}
	for npc in game.other_sailors:
		all_wet = all_wet and npc.spawned and game._npc_water(npc.state.position)
		colours[npc.rider.settings.rig_colour] = true
	check(all_wet and colours.size() > 1, "NPCs spawn on navigable water with distinctive sails")
	var saved := Settings.new()
	saved.load_preferences(game.controls.preference_path)
	check(saved.other_sailors == 4, "sailor count persists with the gameplay settings")
	game.control_menu.tabs.current_tab = 11
	game.control_menu.render_scale_slider.value = 70
	saved.load_preferences(game.controls.preference_path)
	check(is_equal_approx(game.controls.render_scale, 0.7) and is_equal_approx(saved.render_scale, 0.7) and is_equal_approx(root.scaling_3d_scale, 0.7), "graphics resolution updates the viewport and persists")
	game.control_menu._restore()
	check(is_equal_approx(game.controls.render_scale, 1.0) and is_equal_approx(root.scaling_3d_scale, 1.0), "graphics restore defaults returns to full resolution")
	var npc = game.other_sailors[0]
	npc._set_detail(false)
	check(npc.simple_visual.visible and not npc.rider.rig.visible and not npc.rider.rider.visible, "distant NPC uses the simplified rider and rig")
	npc._set_detail(true)
	check(not npc.simple_visual.visible and npc.rider.rig.visible and npc.rider.rider.visible, "nearby NPC restores the detailed rider and rig")
	var before: Vector2 = npc.state.position
	game._physics_process(1.0 / 60.0)
	check(npc.state.position == before, "pausing the simulation also pauses NPCs")
	game.controls.set_other_sailors(1)
	game._refresh_npc_count()
	game.swell_settings.restore_defaults()
	game.wind_settings.restore_defaults()
	game.wind_settings.gusts_enabled = false
	game._refresh_wind()
	game._refresh_swell()
	var wind: Vector2 = game.wind_settings.direction()
	var speed: float = game.wind_settings.speed_mps()
	# Open water provides a deterministic test of the normal reaching cycle.
	var start := Vector2(500, 500)
	npc.spawn_at(start, wind.rotated(deg_to_rad(115.0)), wind, speed, 0.0)
	npc.leg_target = 200.0
	var gybes := 0
	var tacks := 0
	var previous_manoeuvre := ""
	var broad := false
	var altered_course := false
	var planing := false
	var max_distance := 0.0
	var distance_since_turn := 0.0
	var shortest_leg := INF
	var previous_position: Vector2 = npc.state.position
	var previous_side: float = npc.state.sail_side
	for i in range(4200):
		var t := i / 30.0
		npc.sail(1.0 / 30.0, t, wind, wind * speed, game._npc_water, Vector2(-500, -500), 2.0)
		distance_since_turn += previous_position.distance_to(npc.state.position)
		previous_position = npc.state.position
		if npc.state.sail_side != previous_side:
			shortest_leg = minf(shortest_leg, distance_since_turn)
			distance_since_turn = 0.0
			previous_side = npc.state.sail_side
		var current: String = npc.state.manoeuvre if npc.state.manoeuvre_time > 0.0 else ""
		if current != previous_manoeuvre:
			gybes += 1 if current == "GYBE" else 0
			tacks += 1 if current == "TACK" else 0
		previous_manoeuvre = current
		broad = broad or (npc.state.point_of_sail > 105.0 and npc.state.point_of_sail < 135.0)
		altered_course = altered_course or npc.state.point_of_sail < 85.0 or npc.state.point_of_sail > 145.0
		planing = planing or npc.state.planing
		max_distance = maxf(max_distance, npc.state.position.distance_to(start))
	print("Open-water NPC manoeuvres: ", gybes, " gybes, ", tacks, " tacks, maximum distance ", max_distance, ", shortest leg ", shortest_leg)
	check(gybes >= 2 and broad and planing and max_distance > 40.0, "NPC naturally planes and repeats broad reaches with assisted gybes")
	check(shortest_leg >= 200.0, "NPC travels at least 200 metres between open-water manoeuvres")
	check(altered_course and max_distance < 650.0, "NPC varies its course and keeps within its general sailing area")
	game.controls.set_other_sailors(12)
	game._refresh_npc_count()
	check(game.other_sailors.size() == Settings.MAX_OTHER_SAILORS, "maximum fleet count is supported")
	for location in [1, 2]:
		game._change_location(location)
		all_wet = true
		for other in game.other_sailors:
			all_wet = all_wet and other.spawned and game._npc_water(other.state.position)
		check(all_wet, "NPC fleet relocates into safe water on map %d" % location)
	game.controls.set_other_sailors(2)
	game._refresh_npc_count()
	all_wet = true
	for i in range(900):
		game.time += 1.0 / 30.0
		game._update_npcs(1.0 / 30.0)
		for other in game.other_sailors:
			all_wet = all_wet and game._npc_water(other.state.position)
	check(all_wet, "NPC shoreline avoidance keeps sailors inside navigable water")
	game.controls.set_other_sailors(0)
	game._refresh_npc_count()
	check(game.other_sailors.is_empty(), "removing the fleet cleans up all NPC nodes")
	DirAccess.remove_absolute(game.controls.preference_path)
	DirAccess.remove_absolute(game.swell_settings.preference_path)
	DirAccess.remove_absolute(game.wind_settings.preference_path)
	game.queue_free()
	await process_frame
	print("NPC SMOKE RESULT: ", failures, " failures")
	quit(failures)
