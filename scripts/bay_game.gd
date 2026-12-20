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
const BoardContactAudio = preload("res://scripts/board_contact_audio.gd")
const AmbientAudio = preload("res://scripts/ambient_audio.gd")
const WaveBreakers = preload("res://scripts/wave_breakers.gd")
const SAILING_RADIUS := 10000.0

var sailing := Sailing.new()
var landscape := Landscape.new()
var rider := Windsurfer.new()
var wake := Wake.new()
var wave_breakers := WaveBreakers.new()
var hud := Hud.new()
var controls := Settings.new()
var swell_settings := SwellSettings.new()
var wind_settings := WindSettings.new()
var control_menu := ControlMenu.new()
var camera := Camera3D.new()
var keyboard_trim := 0.0
var active_controller := -1
var paused := false
var time := 0.0
var ambient_audio := AmbientAudio.new()
var board_contact := BoardContactAudio.new()
var camera_target := Vector3.ZERO


func _ready() -> void:
	controls.load_preferences()
	swell_settings.load_preferences()
	wind_settings.load_preferences()
	sailing.set_wind_from(wind_settings.direction())
	sailing.reset()
	Water.rebuild(swell_settings.values, sailing.wind_from)
	sailing.surf_effect_multiplier = swell_settings.values.surf_effect
	landscape.name = "Landscape"
	add_child(landscape)
	wave_breakers.name = "SpillingCrests"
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
	control_menu.settings = controls
	control_menu.swell_settings = swell_settings
	control_menu.wind_settings = wind_settings
	ui.add_child(control_menu)
	control_menu.resume_requested.connect(func(): _set_paused(false))
	control_menu.swell_changed.connect(_refresh_swell)
	control_menu.wind_changed.connect(_refresh_wind)
	control_menu.auto_trim_toggled.connect(_set_auto_trim)
	control_menu.rider_changed.connect(rider.refresh_appearance)
	control_menu.rig_changed.connect(rider.refresh_rig)
	ambient_audio.settings = controls
	ambient_audio.update_state(sailing)
	add_child(ambient_audio)
	add_child(board_contact)
	Input.joy_connection_changed.connect(_on_controller_changed)
	rider.animate(sailing, time, 1.0)
	_update_camera(0.0, true)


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
	var hit_shore := landscape.hits_land(sailing.position)
	if hit_shore or sailing.position.length() > SAILING_RADIUS:
		sailing.position = previous_position
		sailing.speed = 0.0
		sailing.wipeout("Hit the shoreline" if hit_shore else "Left the sailing area")
		# Recover facing open water after reaching shore or the play area boundary.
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
	wake.update_wake(sailing, delta, time)
	ambient_audio.update_state(sailing)
	_update_camera(delta)


func _try_wave_jump(wave_time: float) -> bool:
	if not sailing.planing or sailing.airborne or sailing.speed < Sailing.MIN_JUMP_SPEED or sailing.jump_cooldown > 0.0:
		return false
	# Follow the relative motion of the actual ramp through time. Sampling
	# across about a board length filters out the tiny visual wind ripples.
	var interval := clampf(1.5 / sailing.speed, 0.09, 0.23)
	var travel := sailing.forward() * sailing.speed * interval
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


func _refresh_wind() -> void:
	sailing.set_wind_from(wind_settings.direction())
	_refresh_swell()
	ambient_audio.update_state(sailing)


func _refresh_swell() -> void:
	Water.rebuild(swell_settings.values, sailing.wind_from)
	wave_breakers.reset()
	sailing.surf_effect_multiplier = swell_settings.values.surf_effect
	landscape.refresh_water()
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
	var forward := Vector3(sailing.forward().x, 0, sailing.forward().y)
	var right := Vector3(sailing.right().x, 0, sailing.right().y)
	var ratio := clampf(sailing.speed / 14.0, 0.0, 1.0)
	# At low speed frame the rider and sail more closely. Pull the camera
	# back and look further ahead as the board accelerates onto the plane.
	var pullback := smoothstep(0.0, 14.0, sailing.speed)
	var destination := rider.position - forward * lerpf(6.0, 11.2, pullback) + right * lerpf(1.65, 2.65, pullback) + Vector3.UP * lerpf(3.65, 5.90, pullback)
	var target := rider.position + forward * lerpf(1.10, 4.0, pullback) + Vector3.UP * lerpf(1.75, 1.40, pullback)
	var blend := 1.0 if snap else 1.0 - exp(-delta * 5.0)
	camera.position = camera.position.lerp(destination, blend)
	camera_target = camera_target.lerp(target, blend)
	var lift_off := sailing.planing_pop_time / Sailing.PLANING_POP_DURATION
	var planing_fov := 3.0 if sailing.planing else 0.0
	camera.fov = lerpf(camera.fov, 54.0 + ratio * 10.0 + planing_fov + lift_off * 2.0, 1.0 if snap else 1.0 - exp(-delta * 3.6))
	camera.look_at(camera_target, Vector3.UP)


func _vibrate(weak: float, strong: float, duration: float) -> void:
	if active_controller >= 0 and active_controller in Input.get_connected_joypads():
		Input.start_joy_vibration(active_controller, weak, strong, duration)


func _reset() -> void:
	sailing.reset()
	landscape.follow_ocean(sailing.position)
	ambient_audio.update_state(sailing)
	keyboard_trim = 0.0
	wake.reset()
	wave_breakers.reset()
	board_contact.reset()
	rider.contact_bounce = 0.0
	rider.animate(sailing, time, 1.0)
	_update_camera(0.0, true)
