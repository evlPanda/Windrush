extends Node3D

const Sailing = preload("res://scripts/sailing.gd")
const Landscape = preload("res://scripts/bay_landscape.gd")
const Windsurfer = preload("res://scripts/windsurfer.gd")
const Wake = preload("res://scripts/wake.gd")
const Hud = preload("res://scripts/hud.gd")
const Settings = preload("res://scripts/control_settings.gd")
const ControlMenu = preload("res://scripts/control_menu.gd")
const Water = preload("res://scripts/water_surface.gd")
const SwellSettings = preload("res://scripts/swell_settings.gd")
const WindSettings = preload("res://scripts/wind_settings.gd")
const TideSettings = preload("res://scripts/tide_settings.gd")
const WindField = preload("res://scripts/wind_field.gd")
const SurfCamera = preload("res://scripts/surf_camera.gd")
const NPCSailor = preload("res://scripts/npc_sailor.gd")
const SolarClock = preload("res://scripts/solar_clock.gd")
const BoardContactAudio = preload("res://scripts/board_contact_audio.gd")
const AmbientAudio = preload("res://scripts/ambient_audio.gd")
const WaveBreakers = preload("res://scripts/wave_breakers.gd")
const Broadwater = preload("res://scripts/broadwater_terrain.gd")
const SAILING_RADIUS := 10000.0
const CAMERA_ZOOM_MIN := 0.65
const CAMERA_ZOOM_MAX := 4.0
const CAMERA_ZOOM_RATE := 1.0

var real_coast := false
var location_index := 0
var sailing := Sailing.new()
var landscape := Landscape.new()
var rider := Windsurfer.new()
var wake := Wake.new()
var wave_breakers := WaveBreakers.new()
var hud := Hud.new()
var controls := Settings.new()
var swell_settings := SwellSettings.new()
var wind_settings := WindSettings.new()
var tide_settings := TideSettings.new()
var wind_field := WindField.new()
var solar_clock := SolarClock.new()
var control_menu := ControlMenu.new()
var camera := Camera3D.new()
var keyboard_trim := 0.0
var active_controller := -1
var paused := false
var time := 0.0
var ambient_audio := AmbientAudio.new()
var board_contact := BoardContactAudio.new()
var camera_target := Vector3.ZERO
var camera_zoom := 1.0
var surf_camera := SurfCamera.new()
var other_sailors: Array[NPCSailor] = []
var npc_retry_time := 0.0


func _ready() -> void:
	controls.load_preferences()
	get_viewport().scaling_3d_scale = controls.render_scale
	swell_settings.load_preferences()
	wind_settings.load_preferences()
	tide_settings.load_preferences()
	Water.reset_tidal_flow(time)
	solar_clock.load_preferences()
	wind_field.configure(wind_settings)
	Water.seabed.set_location(0)
	sailing.set_wind_from(wind_settings.direction())
	sailing.set_wind_speed(wind_settings.speed_mps())
	sailing.reset()
	Water.rebuild(swell_settings.values, wind_settings.direction(), wind_settings.speed_mps())
	sailing.surf_effect_multiplier = swell_settings.values.surf_effect
	landscape.name = "Landscape"
	add_child(landscape)
	wind_field.apply_material(landscape.ocean_material)
	wave_breakers.name = "SpillingCrests"
	wave_breakers.curl_material = landscape.ocean_material
	add_child(wave_breakers)
	wake.name = "Wake"
	add_child(wake)
	rider.settings = controls
	rider.name = "Windsurfer"
	add_child(rider)
	camera.name = "ChaseCamera"
	camera.far = 650.0
	camera.fov = 54.0
	add_child(camera)
	camera.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.state = sailing
	hud.controls = controls
	hud.wind_settings = wind_settings
	control_menu.settings = controls
	control_menu.swell_settings = swell_settings
	control_menu.wind_settings = wind_settings
	control_menu.tide_settings = tide_settings
	control_menu.solar_clock = solar_clock
	ui.add_child(control_menu)
	control_menu.resume_requested.connect(func(): _set_paused(false))
	control_menu.swell_changed.connect(_refresh_swell)
	control_menu.wind_changed.connect(_refresh_wind)
	control_menu.time_changed.connect(_refresh_sun)
	control_menu.location_changed.connect(_change_location)
	control_menu.sailors_changed.connect(_refresh_npc_count)
	control_menu.tide_changed.connect(_refresh_tide)
	control_menu.auto_trim_toggled.connect(_set_auto_trim)
	control_menu.rider_changed.connect(rider.refresh_appearance)
	control_menu.rig_changed.connect(rider.refresh_rig)
	ambient_audio.settings = controls
	ambient_audio.update_state(sailing)
	add_child(ambient_audio)
	add_child(board_contact)
	Input.joy_connection_changed.connect(_on_controller_changed)
	_refresh_sun()
	rider.animate(sailing, time, 1.0)
	_update_camera(0.0, true)
	_refresh_npc_count()


func _input(event: InputEvent) -> void:
	if paused and control_menu.capture_binding(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		_set_paused(not paused)
		get_viewport().set_input_as_handled()
		return
	if paused:
		return
	if event.is_action_pressed("auto_trim"):
		if event is InputEventJoypadButton:
			active_controller = event.device
		elif event is InputEventKey:
			active_controller = -1
		_set_auto_trim(not controls.auto_trim_enabled)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.20 and (event.axis == controls.steer_axis or event.axis == controls.trim_axis):
			active_controller = event.device
	elif event is InputEventJoypadButton and event.pressed:
		active_controller = event.device
	elif event is InputEventKey and event.pressed:
		if event.is_action("steer_left") or event.is_action("steer_right") or event.is_action("sheet_in") or event.is_action("sheet_out"):
			if active_controller >= 0:
				keyboard_trim = sailing.trim
			active_controller = -1


func _on_controller_changed(device: int, connected: bool) -> void:
	if not connected and device == active_controller:
		keyboard_trim = sailing.trim
		active_controller = -1


func _physics_process(delta: float) -> void:
	if paused:
		return
	if Input.is_action_just_pressed("restart"):
		_reset()
	var previous_time := time
	time += delta
	tide_settings.advance(delta)
	_refresh_tide()
	if solar_clock.advance(delta):
		_refresh_sun()
	sailing.apply_local_wind(wind_field.sample(sailing.position, time))
	hud.wind_shelter = wind_field.shelter_at(sailing.position)
	var steering := Input.get_axis("steer_left", "steer_right")
	var requested_trim := _read_trim(delta)
	var previous_position := sailing.position
	var was_planing := sailing.planing
	var was_wiped_out := sailing.wipeout_time > 0.0
	if Input.is_action_just_pressed("jump"):
		sailing.queue_pop()
	var launched := _try_wave_jump(previous_time)
	var previous_water := Water.height(previous_position, previous_time) if sailing.airborne else 0.0
	var swell := Water.swell_sample(sailing.position, time)
	sailing.step(delta, steering, requested_trim, swell.gradient, swell.velocity)
	if sailing.airborne:
		var contact_water := Water.height(sailing.position, time)
		sailing.update_landing(contact_water, (contact_water - previous_water) / delta)
	_check_barrel()
	var hit_shore := landscape.hits_land(sailing.position)
	var outside := not Broadwater.contains(sailing.position, 12.0) if real_coast else sailing.position.length() > SAILING_RADIUS
	if hit_shore or outside:
		sailing.position = previous_position
		sailing.speed = 0.0
		sailing.wipeout("Hit the shoreline" if hit_shore else "Left the sailing area")
		# Recover facing open water after reaching shore or the play area boundary.
		if real_coast:
			var map_center := Broadwater.origin + Broadwater.size * 0.5
			var heading := (map_center - previous_position).normalized() if outside else _deeper_water_direction(previous_position)
			if not heading.is_zero_approx():
				sailing.heading = atan2(-heading.x, -heading.y)
		else:
			sailing.heading = PI / 2.0 - previous_position.angle()
	if sailing.wipeout_time > 0.0 and not was_wiped_out:
		_vibrate(0.7, 0.9, 0.40)
	elif sailing.landing_impact > 0.0:
		_vibrate(sailing.landing_impact * 0.8, sailing.landing_impact * 0.5, 0.20)
	elif launched:
		_vibrate(0.35, 0.15, 0.12)
	elif sailing.planing and not was_planing:
		_vibrate(0.55, 0.30, 0.27)
	board_contact.volume_multiplier = controls.audio_values.impact_volume
	var impact := board_contact.update_contact(sailing, time, delta)
	rider.contact_bounce = maxf(rider.contact_bounce, impact * 0.085)
	rider.animate(sailing, time, delta)
	landscape.follow_ocean(sailing.position)
	landscape.animate(time)
	wave_breakers.update_breakers(sailing.position, sailing.forward(), time, delta, swell_settings.values.breaking_crests, landscape.hits_land, swell_settings.values.shore_breakers, landscape.shore_sample)
	landscape.refresh_barrels(time)
	wake.update_wake(sailing, delta, time)
	_update_npcs(delta)
	ambient_audio.update_state(sailing)
	surf_camera.update(sailing, swell.gradient, swell.velocity, controls, delta)
	_update_camera(delta)


func _npc_water(at: Vector2) -> bool:
	var within_bounds := Broadwater.contains(at, 12.0) if real_coast else at.length_squared() < SAILING_RADIUS * SAILING_RADIUS
	return within_bounds and Water.depth(at) > 0.30


func _spawn_npc(npc: NPCSailor, index: int, distant: bool = false) -> void:
	var wind := wind_settings.direction()
	var base_angle := float(index) * 2.399963
	var first_side := 1.0 if index % 2 == 0 else -1.0
	var radii := [190.0, 250.0, 320.0, 140.0, 90.0] if distant else [45.0, 75.0, 110.0, 160.0, 220.0]
	for radius in radii:
		for i in range(16):
			var direction := sailing.forward().rotated(base_angle + i * TAU / 16.0)
			var at := sailing.position + direction * float(radius)
			if not _npc_water(at):
				continue
			var separated := true
			for other in other_sailors:
				if other != npc and other.spawned and other.state.position.distance_squared_to(at) < 18.0 * 18.0:
					separated = false
					break
			if not separated:
				continue
			for side in [first_side, -first_side]:
				var heading := wind.rotated(deg_to_rad(float(side) * 115.0))
				if _npc_water(at + heading * 12.0) and _npc_water(at + heading * 30.0):
					npc.spawn_at(at, heading, wind, wind_settings.speed_mps(), time)
					npc.illuminate(landscape.water_light)
					return
	npc.spawned = false
	npc.rider.spray.emitting = false
	npc.hide()


func _refresh_npc_count() -> void:
	while other_sailors.size() > controls.other_sailors:
		var npc: NPCSailor = other_sailors.pop_back()
		remove_child(npc)
		npc.queue_free()
	while other_sailors.size() < controls.other_sailors:
		var npc := NPCSailor.new()
		var index := other_sailors.size()
		npc.name = "OtherSailor%d" % (index + 1)
		npc.configure(index, controls.rig_colour)
		add_child(npc)
		other_sailors.append(npc)
		_spawn_npc(npc, index)


func _relocate_npcs() -> void:
	for npc in other_sailors:
		npc.spawned = false
		npc.hide()
	_refresh_npc_count()
	for index in range(other_sailors.size()):
		if not other_sailors[index].spawned:
			_spawn_npc(other_sailors[index], index)


func _update_npcs(delta: float) -> void:
	npc_retry_time -= delta
	var reposition := npc_retry_time <= 0.0
	if reposition:
		npc_retry_time = 2.0
	var wind := wind_settings.direction()
	for index in range(other_sailors.size()):
		var npc := other_sailors[index]
		# Keep company in the general area during long sessions. Relocate
		# only after a sailor has left the nearby sailing area.
		if reposition and (not npc.spawned or npc.state.position.distance_squared_to(sailing.position) > 750.0 * 750.0):
			_spawn_npc(npc, index, true)
		if npc.spawned:
			npc.state.apply_current(tide_settings.velocity_at(npc.state.position, Water.depth(npc.state.position)))
			npc.sail(delta, time, wind, wind_field.sample(npc.state.position, time), _npc_water, sailing.position, sailing.surf_effect_multiplier)


func _check_barrel() -> void:
	sailing.barreling = false
	if sailing.airborne or sailing.wipeout_time > 0.0 or not Water.barrel_field.active:
		return
	var roof := wave_breakers.coastal_lips.barrel_sample(sailing.position, time)
	if not is_finite(roof.x):
		return
	sailing.barreling = roof.x > 1.0 and sailing.planing
	# A collapsing jet on the board causes a wipeout. Leave room to ride
	# the open pocket and its shoulder without triggering on nearby foam.
	if roof.y > 0.80 and roof.x < 0.65 and sailing.planing:
		sailing.wipeout("Caught by breaking lip")


func _deeper_water_direction(at: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var depth := -INF
	for i in range(8):
		var direction := Vector2.UP.rotated(i * TAU / 8.0)
		var candidate := at + direction * 25.0
		if not Broadwater.contains(candidate, 12.0):
			continue
		var candidate_depth := Water.depth(candidate)
		if candidate_depth > depth:
			depth = candidate_depth
			best = direction
	return best


func _change_location(index: int) -> void:
	location_index = index
	real_coast = index > 0
	Water.seabed.set_location(index)
	wind_settings.set_location(index)
	tide_settings.set_location(index)
	Water.reset_tidal_flow(time)
	wind_field.configure(wind_settings)
	swell_settings.set_location(index)
	sailing.set_wind_from(wind_settings.direction())
	sailing.set_wind_speed(wind_settings.speed_mps())
	Water.rebuild(swell_settings.values, wind_settings.direction(), wind_settings.speed_mps())
	landscape.set_location(index)
	_refresh_sun()
	camera.far = 3800.0 if real_coast else 650.0
	hud.location = ["W I N D R U S H", "GOLD COAST BROADWATER", "SHEARWATER"][index]
	_refresh_swell()
	_reset()


func _try_wave_jump(wave_time: float) -> bool:
	if not sailing.planing or sailing.airborne or sailing.speed < Sailing.MIN_JUMP_SPEED or sailing.jump_cooldown > 0.0:
		return false
	# Follow the relative motion of the actual ramp through time. Sampling
	# across about a board length filters out the tiny visual wind ripples.
	var interval := clampf(1.5 / sailing.speed, 0.09, 0.23)
	var travel := sailing.ground_velocity() * interval
	var center := Water.swell_height(sailing.position, wave_time)
	var behind := Water.swell_height(sailing.position - travel, wave_time - interval)
	var ahead := Water.swell_height(sailing.position + travel, wave_time + interval)
	return sailing.try_launch(Water.height(sailing.position, wave_time), (center - behind) / interval, (ahead - center) / interval, interval)


func _process(_delta: float) -> void:
	hud.paused = paused
	hud.controller = active_controller >= 0
	hud.queue_redraw()


func _set_paused(value: bool) -> void:
	paused = value
	ambient_audio.pause(paused)
	board_contact.pause(paused)
	if paused:
		control_menu.open()
	else:
		control_menu.close()


func _refresh_sun() -> void:
	landscape.set_sun(solar_clock.sun_direction(location_index))
	var illumination := landscape.water_light
	wake.foam_material.albedo_color = illumination
	wave_breakers.set_illumination(illumination)
	for npc in other_sailors:
		npc.illuminate(illumination)
	var spray_mesh := rider.spray.mesh as PrimitiveMesh
	var spray_material := spray_mesh.material as StandardMaterial3D
	spray_material.albedo_color = Color("d9f9f3") * illumination


func _refresh_tide() -> void:
	var current := tide_settings.velocity_at(sailing.position, Water.depth(sailing.position))
	sailing.apply_current(current)
	Water.set_tidal_flow(current, time)


func _refresh_wind() -> void:
	var mean_changed := not wind_field.mean_from.is_equal_approx(wind_settings.direction()) or not is_equal_approx(wind_field.mean_speed, wind_settings.speed_mps())
	wind_field.configure(wind_settings)
	if mean_changed:
		sailing.set_wind_from(wind_settings.direction())
		sailing.set_wind_speed(wind_settings.speed_mps())
		_refresh_swell()
	else:
		sailing.apply_local_wind(wind_field.sample(sailing.position, time))
		wind_field.apply_material(landscape.ocean_material)
	hud.wind_shelter = wind_field.shelter_at(sailing.position)
	ambient_audio.update_state(sailing)


func _refresh_swell() -> void:
	Water.rebuild(swell_settings.values, wind_settings.direction(), wind_settings.speed_mps())
	wave_breakers.reset()
	sailing.surf_effect_multiplier = swell_settings.values.surf_effect
	landscape.refresh_water()
	wind_field.apply_material(landscape.ocean_material)
	landscape.animate(time)
	rider.animate(sailing, time, 1.0)
	wake.update_wake(sailing, 0.0, time)


func _read_trim(delta: float) -> float:
	if controls.auto_trim_enabled:
		return sailing.ideal_trim
	var keyboard_change := Input.get_action_strength("sheet_in") - Input.get_action_strength("sheet_out")
	if keyboard_change != 0.0:
		if active_controller >= 0:
			keyboard_trim = sailing.trim
		active_controller = -1
		keyboard_trim = clampf(keyboard_trim + keyboard_change * delta * 0.58, 0.0, 1.0)
	if active_controller >= 0:
		return clampf(Input.get_joy_axis(active_controller, controls.trim_axis), 0.0, 1.0)
	return keyboard_trim


func _set_auto_trim(enabled: bool) -> void:
	controls.auto_trim_enabled = enabled
	keyboard_trim = sailing.trim
	control_menu.auto_trim_toggle.set_pressed_no_signal(enabled)
	controls.save_preferences()


func _update_camera(delta: float, snap: bool = false) -> void:
	var zoom_input := Input.get_axis("zoom_in", "zoom_out")
	camera_zoom = clampf(camera_zoom * exp(zoom_input * CAMERA_ZOOM_RATE * delta), CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	var forward := Vector3(sailing.forward().x, 0, sailing.forward().y)
	var right := Vector3(sailing.right().x, 0, sailing.right().y)
	var ratio := clampf(sailing.speed / 14.0, 0.0, 1.0)
	# At low speed frame the rider and sail more closely. Pull the camera
	# back and look further ahead as the board accelerates onto the plane.
	var pullback := smoothstep(0.0, 14.0, sailing.speed)
	var offset := -forward * lerpf(6.0, 11.2, pullback) + right * lerpf(1.65, 2.65, pullback) + Vector3.UP * lerpf(3.65, 5.90, pullback)
	var look_offset := forward * lerpf(1.10, 4.0, pullback) + Vector3.UP * lerpf(1.75, 1.40, pullback)
	var lift_off := sailing.planing_pop_time / Sailing.PLANING_POP_DURATION
	var planing_fov := 3.0 if sailing.planing else 0.0
	var desired_fov := 54.0 + ratio * 10.0 + planing_fov + lift_off * 2.0
	var surf_blend := smoothstep(0.0, 1.0, surf_camera.blend)
	if surf_blend > 0.0:
		var options := controls.surf_camera_values
		var radial := surf_camera.direction(options.angle) * float(options.distance)
		var chase_radial := Vector2(offset.x, offset.z)
		# Orbit around the rider instead of cutting straight through them
		# when the camera swings from the chase view to the wave face.
		var orbit := chase_radial.slerp(radial, surf_blend)
		offset = Vector3(orbit.x, lerpf(offset.y, options.height, surf_blend), orbit.y)
		look_offset = look_offset.lerp(forward * float(options.look_ahead) + Vector3.UP * 1.45, surf_blend)
		desired_fov = lerpf(desired_fov, float(options.fov), surf_blend)
	var destination := rider.position + offset * camera_zoom
	var target := rider.position + look_offset * camera_zoom
	var blend := 1.0 if snap else 1.0 - exp(-delta * 5.0)
	camera.position = camera.position.lerp(destination, blend)
	# Large crest faces can overtake either camera view. Keep the lens
	# above the actual water even when the chase camera is zoomed in.
	var water_height := Water.height(Vector2(camera.position.x, camera.position.z), time)
	camera.position.y = maxf(camera.position.y, water_height + 0.55)
	camera_target = camera_target.lerp(target, blend)
	camera.fov = lerpf(camera.fov, desired_fov, 1.0 if snap else 1.0 - exp(-delta * 3.6))
	camera.look_at(camera_target, Vector3.UP)


func _vibrate(weak: float, strong: float, duration: float) -> void:
	if active_controller >= 0 and active_controller in Input.get_connected_joypads():
		Input.start_joy_vibration(active_controller, weak, strong, duration)


func _reset() -> void:
	# Start on a beam reach to the configured mean wind; gusts resume on
	# the next physics tick at the selected launch point.
	sailing.set_wind_from(wind_settings.direction())
	sailing.set_wind_speed(wind_settings.speed_mps())
	sailing.reset()
	surf_camera.reset()
	if real_coast:
		sailing.position = Broadwater.start_position
		if landscape.hits_land(sailing.position):
			sailing.position = Broadwater.start_position + Vector2(30.0, 20.0)
		if location_index == 2 and sailing.forward().x < 0.0:
			# The park lies on the western shore; launch the beam reach east.
			sailing.heading = wrapf(sailing.heading + PI, -PI, PI)
			sailing.set_wind_from(sailing.wind_from)
	_refresh_tide()
	landscape.animate(time)
	landscape.follow_ocean(sailing.position)
	ambient_audio.update_state(sailing)
	keyboard_trim = 0.0
	wake.reset()
	wave_breakers.reset()
	landscape.refresh_barrels(time)
	board_contact.reset()
	rider.contact_bounce = 0.0
	rider.animate(sailing, time, 1.0)
	_update_camera(0.0, true)
	_relocate_npcs()
